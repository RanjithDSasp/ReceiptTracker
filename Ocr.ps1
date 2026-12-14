Add-Type -AssemblyName System.Runtime.WindowsRuntime
Add-Type -AssemblyName System.Drawing
$null = [Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime]
$null = [Windows.Graphics.Imaging.BitmapDecoder,Windows.Graphics.Imaging,ContentType=WindowsRuntime]
$null = [Windows.Storage.Streams.InMemoryRandomAccessStream,Windows.Storage.Streams,ContentType=WindowsRuntime]
$engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
if (!$engine) { throw "Install Windows English OCR." }
$asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and $_.GetGenericArguments().Count -eq 1
} | Select-Object -First 1
function Wait-WinOperation($op,[type]$type) {
    $asTask.MakeGenericMethod($type).Invoke($null,@($op)).GetAwaiter().GetResult()
}
function Get-ScanRows($path,$contrast,$scale=1) {
    $img = [Drawing.Bitmap]::FromFile($path)
    $stream = [IO.MemoryStream]::new()
    try {
        if ($img.Width -gt $img.Height) { $img.RotateFlip([Drawing.RotateFlipType]::Rotate90FlipNone) }
        # Crop the background around the paper in centered photos.
        $x = [int]($img.Width * 0.18)
        $crop = $img.Clone([Drawing.Rectangle]::new($x,0,$img.Width-2*$x,$img.Height),[Drawing.Imaging.PixelFormat]::Format32bppArgb)
        if ($contrast) {
            $factor=$contrast
            $adj=[Drawing.Imaging.ImageAttributes]::new()
            $mx=[Drawing.Imaging.ColorMatrix]::new()
            $mx.Matrix00=$mx.Matrix11=$mx.Matrix22=4
            $mx.Matrix40=$mx.Matrix41=$mx.Matrix42= -1*$factor
            $adj.SetColorMatrix($mx)
            $g=[Drawing.Graphics]::FromImage($crop)
            $g.DrawImage($img,[Drawing.Rectangle]::new(0,0,$crop.Width,$crop.Height),$x,0,$crop.Width,$crop.Height,[Drawing.GraphicsUnit]::Pixel,$adj)
            $g.Dispose();$adj.Dispose()
        }
        if ($scale -ne 1) {
            $small=[Drawing.Bitmap]::new($crop,[int]($crop.Width*$scale),[int]($crop.Height*$scale))
            $crop.Dispose()
            $crop=$small
        }
        $crop.Save($stream,[Drawing.Imaging.ImageFormat]::Bmp)
        $stream.Position=0
        $random = [IO.WindowsRuntimeStreamExtensions]::AsRandomAccessStream($stream)
        $decoder = Wait-WinOperation ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($random)) ([Windows.Graphics.Imaging.BitmapDecoder])
        $bmp = Wait-WinOperation ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
        $result = Wait-WinOperation ($engine.RecognizeAsync($bmp)) ([Windows.Media.Ocr.OcrResult])
        $words = foreach ($line in $result.Lines) {
            foreach ($word in $line.Words) {
                $r=$word.BoundingRect
                [pscustomobject]@{x=$r.X;y=$r.Y+$r.Height/2;h=$r.Height;value=$word.Text}
            }
        }
        $row=@()
        # If a price drifts into a department header, the first product below
        # supplies the other end of the baseline. Align up to the next section.
        $headers=@($words | Where-Object {$_.value -match '^(DAIRY|GROCERY|MEAT|PRODUCE|SUBTOTAL)$'} | Sort-Object y)
        for ($hi=0;$hi -lt $headers.Count-1;$hi++) {
            $head=$headers[$hi]
            $endY=$headers[$hi+1].y
            $near=@($words | Where-Object {$_.y -gt $head.y -and $_.y -lt $endY -and $_.y -lt $head.y+2*$head.h})
            $price=$near | Where-Object {$_.x -gt $head.x+8*$head.h -and $_.value -match '^\$\d+' -and $_.y-$head.y -lt 0.7*$_.h} | Sort-Object y | Select-Object -First 1
            $label=$near | Where-Object {[math]::Abs($_.x-$head.x) -lt $head.h -and $_.value -match '^[A-Z]' -and $_.y-$head.y -gt 0.75*$head.h} | Sort-Object y | Select-Object -First 1
            if (!$price -or !$label) {continue}
            $tilt=($label.y-$price.y)/($price.x-$label.x)
            if ($tilt -lt 0.015 -or $tilt -gt 0.085) {continue}
            foreach ($w in $words) {
                if ($w.y -gt $head.y -and $w.y -lt $endY) {$w.y+=($w.x-$label.x)*$tilt}
            }
        }
        # On long, angled Target photos the right column can drift a full row.
        # Estimate the slope at each item using aligned code and charge columns.
        if ($words.value -match '^(APPAREL|ELECTRONICS|TARGET|STATIONERY)$') {
            $codes=@($words | Where-Object {$_.value -match '^\d{2}[\dA-Z]\d{6}$'} | Sort-Object y)
            if ($codes.Count -ge 4) {
                $span=$codes[-1].y-$codes[0].y
                $unit=($codes | Measure-Object h -Average).Average
                $prices=@($words | Where-Object {
                    $_.value -match '^\$\d+\.\d\d$' -and $_.x -gt $codes[0].x+17*$unit -and
                    $_.y -ge $codes[0].y-1.6*$unit -and $_.y -le $codes[-1].y+1.6*$unit
                } | Sort-Object y)
                if ($prices.Count -eq $codes.Count -and $span -gt 0) {
                    $slopes=@(for ($i=0;$i -lt $codes.Count;$i++){
                        ($prices[$i].y-$codes[$i].y)/($prices[$i].x-$codes[$i].x)
                    })
                    $bad=@($slopes | Where-Object {[math]::Abs($_) -gt 0.09})
                    for ($i=1;$i -lt $slopes.Count;$i++){
                        if ([math]::Abs($slopes[$i]-$slopes[$i-1]) -gt 0.02){$bad+=1}
                    }
                    if (!$bad.Count) {
                        $anchors=@($codes | ForEach-Object {$_.y})
                        foreach ($word in $words) {
                            if ($word.y -lt $anchors[0]-2*$unit -or $word.y -gt $anchors[-1]+4*$unit){continue}
                            $i=0
                            while ($i+1 -lt $anchors.Count -and $anchors[$i+1] -le $word.y){$i++}
                            $word.y=$word.y-($word.x-$codes[$i].x)*$slopes[$i]
                        }
                    }
                }
            }
        }

        foreach ($word in ($words | Sort-Object y)) {
            if ($row.Count -and $word.y-$row[0].y -gt 0.65*$word.h) {
                [pscustomobject]@{y=$row[0].y;h=$row[0].h;line=(($row | Sort-Object x).value -join ' ')}
                $row=@()
            }
            $row+=$word
        }
        if ($row.Count) { [pscustomobject]@{y=$row[0].y;h=$row[0].h;line=(($row | Sort-Object x).value -join ' ')} }
    } finally {
        foreach ($obj in @($bmp,$random,$crop,$stream,$img)) { if ($obj) { $obj.Dispose() } }
    }
}

function Repair-SplitProducts($path,$base,$alt) {
    # In a tilted image, the price can land on the next printed line.
    # Never consume a continuation that has its own different product code.
    $shifted=@{}
    $shiftPattern='^((?!.*\b(?:PRICE|OFF|SAVE|SVNGS|TAX|TOTAL|SUBTOTAL|DISCOUNT|COUPON)\b)[A-Z][A-Z ,/-]*(?:\d{1,2}\s*PK)?)[ ]+(\$\d+\.\s*\d\d\s*[TF]*)$'
    $small=$null
    for ($i=0;$i -lt $base.Count;$i++) {
        $r=$base[$i]
        if ($r.line -match '^SUB\s*TOTAL\b') {break}
        $next=if ($i+1 -lt $base.Count) {$base[$i+1]}
        # Join a split UPC only when the parts form a full 12-digit code.
        $r.line=$r.line -replace '^([A-Z][A-Z /-]+)\s+(\d{2})\s+(\d{10})(?=\s|$)','$1 $2$3'
        $r.line=$r.line -replace '^(\d+\s*@\s*)[I1]O/\$[I1]O[.,]OO$','$1 10/$$10.00'
        # A tilted price column often lands on headings and wrapped labels.
        # Require a nearby second displaced price before reassigning a charge.
        if ($next -and $r.line -match '^[A-Z].*\s\d{12}$' -and
            $next.y-$r.y -lt 2*$r.h -and $next.line -match $shiftPattern) {
            $tail=$Matches[1].Trim()
            $charge=$Matches[2]
            foreach ($j in (($i-5)..($i+5))) {
                if ($j -lt 0 -or $j+1 -ge $base.Count -or $j -eq $i) {continue}
                if ($shifted.ContainsKey($j) -or ($base[$j+1].y-$base[$j].y -lt 2*$base[$j].h -and $base[$j].line -match '^[A-Z].*\s\d{12}$' -and
                    $base[$j+1].line -match $shiftPattern)) {
                    $r.line+=' '+$charge
                    $next.line=$tail
                    $shifted[$i]=$true
                    break
                }
            }
        }
        if ($r.line -match '^FOOD DONATION$' -and $next -and $next.line -match '^BAG (17806\s+\$\d+\.\d\d\s*F?)$') {
            $r.line+=' '+$Matches[1]
            $next.line=''
        }
        # An unreadable produce code can swallow a whole line. Require the
        # same printed label, same height and a unique alternate PLU and price.
        if ($r.line -match '^([A-Z][A-Z /-]+?)\s+(\d{2,3}[A-Z/]{1,2})(?:\s|$)') {
            $label=$Matches[1]
            $prefix=($Matches[2] -replace '\D','')
            $found=@(foreach($v in $alt){
                if ([math]::Abs($v.y-$r.y) -gt 0.65*$r.h){continue}
                if ($v.line -match "^$([regex]::Escape($label))\s+'?(\d{4})\s+\D?(\d{1,3})\s*\.\s*(\d\d)[, ]*F?$" -and $Matches[1].StartsWith($prefix)) {
                    "$label $($Matches[1]) " + '$'+$Matches[2]+'.'+$Matches[3]
                }
            })
            $found=@($found | Select-Object -Unique)
            if ($found.Count -eq 1) {$r.line=$found[0]}
        }
        if ($r.line -match '^[A-Z].*\s+\d{4,12}\s+\$\d+\.?$') {
            foreach ($v in $alt) {
                if ([math]::Abs($v.y-$r.y) -lt $r.h*0.5) {$v.line=$v.line -replace '(\d\d)\)\s*F$','$1 F'}
            }
        }
        if ($r.line -match '^FOOD\s+DON[A-Z\] ]*.*\b17806\b') {
            $amount=Get-Amount $r.line
            if ($next -and $next.line -match '^BAG(?:\s+17806)?(?:\s+\$\d+\s*\.\s*\d\d)?\s*F?$') {
                $other=Get-Amount $next.line
                if (!$amount -or !$other -or $amount -eq $other) {
                    if (!$amount) {$amount=$other}
                    $next.line=''
                }
            }
            $r.line='FOOD DONATION 17806'
            if ($amount) {$r.line+=' $'+([decimal]$amount/100).ToString('0.00',[cultureinfo]::InvariantCulture)}
        }
        if ($r.line -notmatch '^.+?\s+(\d{12})(?:\s+\$(\d{1,3})\.?)?$') {continue}
        $partial=$Matches[2]
        $code=$Matches[1]
        $votes=@(foreach ($v in $alt) {
            if ([math]::Abs($v.y-$r.y) -le $r.h*0.48 -and $v.line -match '\b(\d{12})\b') {$Matches[1]}
        })
        if ($votes.Count -ge 2 -and @($votes | Select-Object -Unique).Count -eq 1 -and $votes[0] -ne $code) {
            $different=@(0..11 | Where-Object {$code[$_] -ne $votes[0][$_]})
            if ($different.Count -eq 1) {
                $r.line=$r.line.Replace($code,$votes[0])
                $code=$votes[0]
            }
        }
        if (!$partial -and $next -and $next.line -match '^\$(\d{1,3})[., ]+\s*(\d\d)\s*F?$' -and ($next.y-$r.y) -lt 1.3*$r.h) {
            $r.line+=' $'+$Matches[1]+'.'+$Matches[2]
            $next.line=''
            continue
        }
        if ($next -and $next.line -match '^\d+\s*@?\s*\$\d+\.\d\d') {continue}
        if ($null -eq $small) {
            try {$small=@(Get-ScanRows $path 0 0.6)} catch {$small=@()}
        }
        # Smaller renders sometimes confuse a single barcode digit with a slash.
        # Require row alignment, the other eleven digits and any known dollars.
        $prices=@(foreach ($v in $small) {
            if ([math]::Abs($v.y/0.6-$r.y) -ge 0.8*$r.h) {continue}
            # Use an isolated cents fragment only when two aligned full-size
            # reads give the same dollar part for exactly the same barcode.
            if ($v.line -match ("\b"+$code+'\s+(\d\d)\s*F?$')) {
                $tail=$Matches[1]
                $parts=@(foreach ($a in $alt) {
                    if ([math]::Abs($a.y-$r.y) -lt 0.6*$r.h -and $a.line -match ("\b"+$code+'\s+\$(\d{1,3})[.,]?$')) {$Matches[1]}
                })
                if ($parts.Count -ge 2 -and @($parts | Select-Object -Unique).Count -eq 1 -and (!$partial -or $partial -eq $parts[0])) {
                    $parts[0]+'.'+$tail
                }
                continue
            }
            if ($v.line -notmatch '(?:^|\s)([\d/]{12})\s+\$(\d{1,3})[.,]\s*(\d\d)\s*F?$') {continue}
            $candidate=$Matches[1]
            $dollars=$Matches[2]
            $cents=$Matches[3]
            if ($partial -and $partial -ne $dollars) {continue}
            if ($candidate -ne $code) {
                if (($candidate -replace '\d','') -ne '/') {continue}
                $pos=$candidate.IndexOf('/')
                if ($candidate.Remove($pos,1) -ne $code.Remove($pos,1)) {continue}
            }
            "$dollars.$cents"
        })
        if ($prices.Count -eq 1) {
            $r.line=($r.line -replace '\s+\$\d+\.?$','')+' $'+$prices[0]
        }
    }
    # Accept a corrected subtotal only with two agreeing OCR passes and a
    # matching printed total, on receipts without a separate tax line.
    if (!($base.line -match '\bTAX\b')) {
        $totals=@($base.line -match '^TOTAL\s+\$')
        $subs=@($base | Where-Object {$_.line -match '^SUBTOTAL\s+\$'})
        if ($totals.Count -eq 1 -and $subs.Count -eq 1) {
            $total=Get-Amount $totals[0]
            $confirm=@($alt.line -match '^SUBTOTAL\s+\$' | Where-Object {(Get-Amount $_) -eq $total})
            if ($total -and $confirm.Count -ge 2) {$subs[0].line=$confirm[0]}
        }
    }
}

function Read-ReceiptLines($path,[switch]$Enhanced) {
    $base=@(Get-ScanRows $path 0)
    if (!$Enhanced) {return $base.line}
    # Recheck unreadable price columns at two contrast levels, only for a draft.
    # A light photo may lose both item names and prices. Prefer a more legible
    # complete pass; keep the other passes available for missing prices.
    $alt=@()
    try {
        $high=@(Get-ScanRows $path 2.7)
        $pattern='\d{4,14}\s+\$?\d+\.\s*\d\d\b'
        if (@($high.line -match $pattern).Count -gt (@($base.line -match $pattern).Count+2) -and
            ($high.line -match '^SUBTOTAL') -and ($high.line -match '^TOTAL\s') -and
            (Get-PrintedDate $high.line)) {
            $alt=$base
            $base=$high
        } else {$alt=$high}
    } catch { $alt=@() }
    foreach($level in 2.2,1.9) {
        try {$alt+=@(Get-ScanRows $path $level)} catch {continue}
    }
    # Decimal commas are common OCR substitutions. Normalize before comparing
    # prices. Keep dollar amounts already read in full on the primary pass.
    foreach ($row in ($base+$alt)) {
        $row.line=$row.line -replace '(?<=\d)\s*,\s*(?=\d{2,3}\b)','.'
    }
    Repair-SplitProducts $path $base $alt
    $previous=$lastCharge=$extraWeights=$weightScan=$null
    foreach($row in $base){
        # Recover missing multi-buy lines only when two contrast scans agree
        # and the quantity times price equals the preceding charge.
        if ($previous -and $row.y-$previous.y -gt 1.7*$previous.h) {
            $counted=@($alt | Where-Object {
                $_.y -gt $previous.y+0.7*$previous.h -and $_.y -lt $row.y-0.7*$row.h -and
                $_.line -match '^\d{1,2}\s*@?\s*\$\d+\.\d\d$'
            } | Group-Object line | Where-Object Count -ge 2)
            if ($counted.Count -eq 1 -and $counted[0].Name -match '^(\d+)\s*@?\s*\$(\d+)\.(\d\d)$') {
                $expected=[int]$Matches[1]*(100*[int]$Matches[2]+[int]$Matches[3])
                if ($expected -eq $lastCharge) {$counted[0].Name}
            }
        }
        $previous=$row
        $line=$row.line
        # Rebuild damaged product rows only when aligned alternate reads agree
        # on the label, code and price and the original has the same label or code.
        $line=$line -replace '^(BANANAS(?: YELLOW)?)\s+401\s+1\b','$1 4011'
        if ($line -match '^([A-Z][A-Z /-]+|\d{4,14})\s+\$\d+\s+\d\d\s*F?$') {
            $fragment=$Matches[1].Trim()
            $matchesAtY=@(foreach ($v in $alt) {
                if ([math]::Abs($v.y-$row.y) -gt $row.h*0.55){continue}
                if ($v.line -match '^([A-Z][A-Z /-]+?)\s+(\d{4,14})\s+\$(\d+)[. ]+\s*(\d\d)\s*F?$' -and
                    ($Matches[1] -eq $fragment -or $Matches[2] -eq $fragment)) {
                    "$($Matches[1]) $($Matches[2]) " + '$' + "$($Matches[3]).$($Matches[4])"
                }
            })
            if ($matchesAtY.Count -ge 2 -and @($matchesAtY | Select-Object -Unique).Count -eq 1) {$line=$matchesAtY[0]}
        }
        if ($line -match '^(.+?\s+\d{4,14}[A-Z]{0,2}\b(?:\s+F\b)?)\s*' -and $line -notmatch '\s\$?\d+\s*\.\s*\d\d\s*[FRXYT]*$'){
            $prefix=$Matches[1]
            $prices=foreach($v in $alt){
                if ([math]::Abs($v.y-$row.y) -lt $row.h*0.43 -and $v.line -match '\s+\$?(\d{1,3})\s*\.\s*(\d\d)\s*[FRXYT]*$') {
                    "$($Matches[1]).$($Matches[2])"
                }
            }
            $unique=@($prices | Select-Object -Unique)
            if ($unique.Count -eq 1) {$line=$prefix+' '+$unique[0]}
        }
        # In enhanced drafts only, accept a replacement total with two matching reads.
        if ($line -match '^TOTAL\s+\$' -and $null -eq (Get-Amount $line)) {
            $totals=@($alt | Where-Object {
                [math]::Abs($_.y-$row.y) -lt $row.h*0.6 -and $_.line -match '^TOTAL\s+\$' 
            } | ForEach-Object {Get-Amount $_.line})
            if ($totals.Count -ge 2 -and @($totals | Select-Object -Unique).Count -eq 1) {
                $line='TOTAL $'+([decimal]$totals[0]/100).ToString('0.00',[cultureinfo]::InvariantCulture)
            }
        }
        # Restore a truncated rate from another scan of the same weight only
        # when multiplication agrees with the printed gross charge.
        if ($lastCharge -and $line -match '^(\d+\.\d{1,3})\s*LB\s*@?\s*\$(\d+)\.?$') {
            $qtyText=$Matches[1]
            $dollars=$Matches[2]
            $rates=@(foreach ($v in $alt) {
                if ([math]::Abs($v.y-$row.y) -gt $row.h*0.55){continue}
                if ($v.line -match '^(\d+\.\d{1,3})\s*LB\s*@?\s*\$(\d+)[.,]\s*(\d\d)(?:/LB|[1L]{2,3}B)$' -and
                    $Matches[1] -eq $qtyText -and $Matches[2] -eq $dollars) {
                    $rateText=$dollars+'.'+$Matches[3]
                    if ([math]::Round([decimal]$qtyText*[decimal]$rateText*100,0,[MidpointRounding]::AwayFromZero) -eq $lastCharge) {$rateText}
                }
            })
            $rates=@($rates | Select-Object -Unique)
            if ($rates.Count -eq 1) {$line=$qtyText+' lb @ $'+$rates[0]+'/lb'}
        }
        # Recheck damaged weights against the printed line amount before using them.
        if ($lastCharge -and $line -match '(?:\b[L1]B\s*@?\s*\$|/\s*[L1]B\b)' -and $line -notmatch '^\d+\.\d+\s*[L1]B\b') {
            $rates=@(foreach ($v in @($row)+$alt) {
                if ([math]::Abs($v.y-$row.y) -gt [math]::Max([double]$row.h,[double]$v.h)*0.55){continue}
                $candidate=$v.line -replace '^I\s*\.(?=\d{3}\s*LB)','1.' -replace '(?<=\d)\u201E(?=\d{3}\b)','.'
                if ($candidate -match '^(\d+\.\d{1,3})\s*[L1]B\s*@?\s*\$(\d+\.\d\d)/[L1]B$') {
                    $weight=[decimal]$Matches[1]
                    $rate=[decimal]$Matches[2]
                    if ([math]::Round($weight*$rate*100,0,[MidpointRounding]::AwayFromZero) -eq $lastCharge) {
                        "$($Matches[1]) lb @ " + '$' + "$($Matches[2])/lb"
                    }
                }
            })
            if (!$rates.Count -and $line -match '^[I1]\s+LB\s*@?\s*\$(\d+\.\d\d)/LB$') {
                $priceText=$Matches[1]
                if ($null -eq $extraWeights) {
                    try {$extraWeights=@(Get-ScanRows $path 2.85)} catch {$extraWeights=@()}
                }
                foreach ($v in $extraWeights) {
                    if ([math]::Abs($v.y-$row.y) -lt $row.h*0.55 -and $v.line -match '^(\d+)[.,](\d{3})\s*LB\b') {
                        $weightText="$($Matches[1]).$($Matches[2])"
                        if ([math]::Round([decimal]$weightText*[decimal]$priceText*100,0,[MidpointRounding]::AwayFromZero) -eq $lastCharge) {
                            $rates+=($weightText+' lb @ $'+$priceText+'/lb')
                        }
                    }
                }
            }
            $uniqueRates=@($rates | Select-Object -Unique)
            if ($uniqueRates.Count -eq 1) {$line=$uniqueRates[0]}
        }
        # Recover an incomplete weight/rate pair only when the printed charge
        # verifies the multiplication, including on a reduced-size scan.
        if ($lastCharge -and $line -match '^\d+[.,].*\bLB\b' -and $line -notmatch '^\d+\.\d+\s*LB.*\$\d+\s*\.\s*\d\d') {
            $candidates=@($alt | Where-Object {[math]::Abs($_.y-$row.y) -lt 0.72*$row.h})
            if ($line -notmatch '^\d+\.\d{2,3}\s*LB') {
                if ($null -eq $weightScan) {try {$weightScan=@(Get-ScanRows $path 0 0.6)} catch {$weightScan=@()}}
                $candidates+=@($weightScan | Where-Object {[math]::Abs($_.y/0.6-$row.y) -lt $row.h*0.8})
            }
            $valid=@(foreach ($v in $candidates) {
                if ($v.line -match '^(\d+[.,]\d{2,3})\s*(?:LB)?\s*@?\s*\$(\d+)\s*[.,]\s*(\d\d)/\s*LB$') {
                    $qty=$Matches[1].Replace(',','.')
                    $unitText=$Matches[2]+'.'+$Matches[3]
                    if ([math]::Round([decimal]$qty*[decimal]$unitText*100,0,[MidpointRounding]::AwayFromZero) -eq $lastCharge) {
                        $qty+' lb @ $'+$unitText+'/lb'
                    }
                }
            })
            $valid=@($valid | Select-Object -Unique)
            if ($valid.Count -eq 1) {$line=$valid[0]}
        }
        $charge=Get-Amount $line
        if ($charge) {$lastCharge=$charge}
        elseif ($line -notmatch '^[A-Za-z ]{1,16}$' -or $line -match '^(DAIRY|PRODUCE|MEAT|GROCERY)$') {$lastCharge=$null}
        $line
    }
}












