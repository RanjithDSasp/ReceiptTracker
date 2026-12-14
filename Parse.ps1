function Get-ItemCategory($name) {
    switch -Regex ($name) {
        '^(Art Class|Cat and Jack|Carters Joy|Goodfellow and Co)$' {return 'Clothing'}
        '^Gift Card$' {return 'Gift cards'}
        '^(Olay|Colgate|Wet Ones 20|Dove Beauty)$' {return 'Personal care'}
        '^(UCreate|Paper Mate|Prismacolor|Colored Pencils|Crayola)$' {return 'Stationery'}
        '^VTech$' {return 'Toys'}
        '^Citrus$' {return 'Fruit'}
        '^Vital Farms$' {return 'Groceries'}
        'Donation' {return 'Donations'}
        'Hat$|Hat Set' {return 'Clothing'}
        'Chapstick|Sport Spray|Shower Cap' {return 'Personal care'}
        'Candle|Napkins|Bounty|Straws|PET Bag|Soap|Wrap|Trash|Glad' {return 'Household'}
        'Tylenol|Protein' {return 'Health'}
        'Chicken|Beef|Shrimp|Salmon' {return 'Meat and seafood'}
        'Ice Cream|Mozzarella|Milk|Oat Drink|Yogurt|Eggs|Margarine' {return 'Dairy and alternatives'}
        'BB Grain Plant Protein|Bread|Bagels|Rolls|Naan' {return 'Bakery'}
        'Vita Coco|Coffee|Nescafe|Aquafina|Simply Lemon|Frappuccino|Juice|Drink|Soda|Lemonade|\bWater\b' {return 'Beverages'}
        'Candy|Sweet Thins|Peanuts|Teddy Grahams|Popcorn|Pistachios|Applesauce|Bars|Cookies|Chips|Kinder|Oreo|Chex|Wafers|Gum|Almonds' {return 'Snacks'}
        'Pears|Plums|Cherries|Blueberries|Pineapple|Peaches|Watermelon|Kiwi|Mandarins|Bananas|Apples|Cantaloupe|Clementines|Strawberries|Grapes|Limes|Plantain|Honeyglo|Avocado|Prunes' {return 'Fruit'}
        'Salad Kit|Mint Bunch|Garlic|Medley|Cucumber|Peppers|Cilantro|Spinach|Beans|Onions|Ginger|Carrots|Broccoli|Cabbage|Beets|Tomatoes|Potatoes|Vegetables' {return 'Vegetables'}
        default {return 'Pantry'}
    }
}
function Get-PrintedDate($lines) {
    foreach ($line in $lines) {
        if ($line -match '^(\d{1,2}/\d{1,2}/(?:20)?\d\d)\b') {
            try {return [datetime]::Parse($Matches[1],[cultureinfo]'en-US').ToString('yyyy-MM-dd')} catch {}
        }
    }
}
function Get-Amount($line) {
    if ($line -match '(?:^|\s|\$)(\d{0,3})\s*\.\s*(\d\d)\s*(?:TF|F|T|/LB)?$') {
        return 100*[int]$Matches[1]+[int]$Matches[2]
    }
}
# Only canonical product labels can leave the OCR parser.
function Get-Product($label,$catalog) {
    switch -Regex ($label) {
        '^LG GR A EGG$' {return 'Large Grade A Eggs'}
        '^WHOLE ULV PST$' {return 'Whole Ultra Pasteurized Milk'}
        '^GOGO SQUEEZ$' {return 'GoGo Applesauce'}
        '^GRND BLACK$' {return 'Ground Black Pepper'}
        '^HF BF LITL$' {return 'Beef Little Smokies'}
        '^STIR FRY$' {return 'Stir Fry Vegetables'}
        '^[DO]OLE TENDR$' {return 'Dole Tender Spinach'}
        '^FOOD DONATION$' {return 'Food Donation Bag'}
        '^AVOCADO HASS$' {return 'Avocado'}
        '^BEANS GREEN$' {return 'Green Beans'}
        '^(WH COCONUT SUGAR)$' {return 'Coconut Sugar'}
        '^(MORTON AP SEA SALT|SEA SALT)$' {return 'Morton Sea Salt'}
        '^(FC DEMERARA SUGAR)$' {return 'Demerara Sugar'}
        '^(BARILLA PASTA SAUC)$' {return 'Barilla Pasta Sauce'}
        '^(COSMIC CRISP APPLE)$' {return 'Cosmic Crisp Apples'}
        '^(DCD STOPLITE PEPPR)$' {return 'Stoplight Peppers'}
        '^(WHT/GRN GRAPES)$' {return 'Green Grapes'}
        '^(KIWI FRUIT)$' {return 'Kiwi'}
        '^(REG CUCUMBER GREEN)$' {return 'Green Cucumber'}
        '^(LIME BAG)$' {return 'Limes Bag'}
        '^(BUNCH BEETS)$' {return 'Beets'}
        '^(SILK SOYMILK( PLAIN)?)$' {return 'Silk Soy Milk'}
        '^(LG GR A EGG PSTRS)$' {return 'Large Grade A Eggs'}
        '^(JST LIKE MOZZ SHRD)$' {return 'Just Like Mozzarella Shreds'}
        '^(TOMATO ROMA)$' {return 'Roma Tomatoes'}
        '^(RED GRAPE)$' {return 'Red Grapes'}
        '^(LIME BULK)$' {return 'Limes'}
        '^(POTATO RUSSET RA)$' {return 'Russet Potatoes'}
        '^(JB CHICKEN THIGHS)$' {return 'JB Chicken Thighs'}
        '^BANANAS( YELLOW)?$' {return 'Bananas'}
        '^(TOMATOES ROMA|ROMA TOMATOES)$' {return 'Roma Tomatoes'}
        '^APPLE HONEYCRISP$' {return 'Honeycrisp Apples'}
        '^CHKN THIGHS$' {return 'Chicken Thighs'}
        '^JB CHICKEN$' {return 'JB Chicken Thighs'}
        '^BF CHK RST BNLS$' {return 'Beef Chuck Roast'}
        '^SARA LEE WHEAT$' {return 'Sara Lee Wheat Bread'}
        '^GM CHEERIOS HN$' {return 'Honey Nut Cheerios'}
        '^WHOLE ULT PST( MILK)?$' {return 'Whole Ultra Pasteurized Milk'}
        '^MELON CANTALOUPE|^CANTALOUPE (LARGE|MELON)$' {return 'Cantaloupe'}
        '^RED ONION BAGGED$' {return 'Red Onions Bag'}
        '^POTATO RUSSET$' {return 'Russet Potatoes'}
        '^RASPBRY COCNT$' {return 'Raspberry Coconut Yogurt'}
        '^COC (?:GRK )?VAN[IJ]L{1,2}A$' {return 'Coconut Greek Vanilla Yogurt'}
        '^COC GRK STRAW$' {return 'Coconut Greek Strawberry Yogurt'}
        '^ORG BABY SPINACH$' {return 'Organic Baby Spinach'}
        '^CH EGGS BRWN LRG$' {return 'Large Brown Eggs'}
        '^GRAPES COTTON$' {return 'Cotton Candy Grapes'}
        '^APPLE GRANNY$' {return 'Granny Smith Apples'}
        '^STARBUCKS COFFEE$' {return 'Starbucks Coffee'}
        '^CHERRIES RED$' {return 'Red Cherries'}
        '^GRAPES GREEN$' {return 'Green Grapes'}
        '^PLANTAIN BANANAS$' {return 'Plantains'}
    }
    return $catalog[$label]
}
# A discount is a positive amount in cents for the whole line. Keep the unit
# price and quantity intact so the editor, reports and saved net agree.
function Get-ReceiptAdjustment($text) {
    $text=$text.Trim().ToUpperInvariant() -replace '[\u2212\u2010-\u2014]','-'
    # Read the monetary sign independently of the wording. Keep the label for
    # duplicate detection and for checking explicit product-specific savings.
    $money='(?<d>\d{0,3})\s*[., ]\s*(?<c>\d\d)'
    $signed=$true
    if ($text -match ('^(?<label>.*?)\s*(?:-\s*\$?|\$\s*-)\s*'+$money+'\s*[FTXY]*$') -or
        $text -match ('^(?:(?<label>.*?)\s+)?\$?\s*'+$money+'\s*-\s*[FTXY]*$') -or
        $text -match ('^(?<label>.*?)\s*\(\s*\$?\s*'+$money+'\s*\)\s*[FTXY]*$')) {
        $label=([string]$Matches.label).Trim()
    } elseif ($text -match ('^(?<label>.*?\b(?:SVNGS|SAVINGS|COUPON|DISCOUNT))\s+\$?\s*'+$money+'\s*[FTXY]*$')) {
        $signed=$false
        $label=$Matches.label.Trim()
    } else {return}
    $value=100*[int]$Matches.d+[int]$Matches.c
    return @{label=$label;cents=$value;signed=$signed}
}

function Set-PrintedDiscount($row,$adjustment) {
    if (!$row -or !$row.netCents -or !$adjustment) {return $false}
    $label=$adjustment.label
    $cents=$adjustment.cents
    if ($cents -le 0 -or $cents -gt $row.netCents) {return $false}
    if ($label -match '\b(REFUND|RETURN|RETURNED|VOID|TENDER|CASH|CHANGE|PAYMENT|TOTAL|SUBTOTAL|TAX|BALANCE|CREDIT|DEBIT|VISA|MASTERCARD)\b') {return $false}
    if ($label -match '^([A-Z]+)\s+(?:SVNGS|SAVINGS)$') {
        $product=$Matches[1] -replace 'IES$','Y' -replace 'S$',''
        $tokens=($row.item.ToUpperInvariant() -replace 'IES\b','Y' -replace 'S\b','') -split '\s+'
        # Compressed labels such as STRWBRY retain letters in order.
        $pattern='^'+($product.ToCharArray() -join '.*')
        if (!($tokens -match $pattern) -and (!$adjustment.signed -or $product -match '^(APPLE|GRAPE|CHERRY|STRAWBERRY|BANANA|ORANGE|PEACH|PEAR|KIWI)$')) {return $false}
    }
    $key="$label|$cents"
    if (!$row.PSObject.Properties['appliedSavings']) {
        if ($row.discountCents) {return $false}
        Add-Member -InputObject $row -NotePropertyName appliedSavings -NotePropertyValue @{}
    }
    if ($row.appliedSavings.ContainsKey($key)) {return $false}
    $row.appliedSavings[$key]=$true
    $row.discountCents+=$cents
    $row.netCents-=$cents
    return $true
}

function Convert-Receipt($lines,$catalog,$id,[switch]$Draft) {
    if (($lines -match '^\d{2}[\dA-Z]\d{6}\s+[A-Z]') -and ($lines -match '\bTARGET\b|\bOFF CIRCLE\b')) {
        if ($Draft) {return Read-TargetDraft $lines}
        return
    }
    if ($Draft) {return Read-ReviewLines $lines $catalog}
    $discountRow=$null
    $date=Get-PrintedDate $lines
    $header=($lines | Select-Object -First 10) -join ' '
    $rows=@()
    $sub=$total=$null
    $tax=0
    $active=$false
    foreach ($line in $lines) {
        $line=$line.Trim().ToUpperInvariant()
        if ($line -match '^(DAIRY|GROCERY|PRODUCE|DELI|MEAT|SEAFOOD|BAKERY|GM|PHARMACY|HOME HEALTH & BEAUTY|OTC HEALTH)$') {
            $active=$true;$discountRow=$null
            continue
        }
        if ($line -match '^SUB\s*TOTAL\b') {
            $discountRow=$null
            $sub=Get-Amount $line
            $active=$false
            if ($null -eq $sub) {break}
            continue
        }
        if ($null -ne $sub) {
            if ($line -match '^TOTAL\b(?!\s+TAX)') {$total=Get-Amount $line; break}
            $tax+= [int](Get-Amount $line)
            continue
        }
        if (!$active -or $line -match 'REMOVED') {$discountRow=$null;continue}
        $amount=Get-Amount $line
        $adjustment=Get-ReceiptAdjustment $line
        if ($adjustment) {
            if (!(Set-PrintedDiscount $discountRow $adjustment)) {return}
            continue
        }
        # A damaged quantity marker must go to review instead of being treated as a single item.
        if ($line -match '^\d+(?:\.\d+)?\s*(?:1B|LB|QTY|AT|\d*\.\d+\s+EACH)' -and
            $line -notmatch '^\d+(?:\.\d+)?\s*(?:LB)?\s*@') {return}
        if ($line -match '^(\d+(?:\.\d+)?)\s*(LB)?\s*@' -and $rows.Count) {
            $qty=$Matches[1]
            $unit=if ($Matches[2]) {'lb'} else {'each'}
            if ($null -eq $amount) {return}
            $rows[-1].quantity=$qty
            $rows[-1].unit=$unit
            $rows[-1].unitCents=$amount
        } elseif ($line -match '^(.+?)\s+\d{4,14}\s+\$?\s*[\d.]') {
            $name=Get-Product $Matches[1].Trim() $catalog
            if (!$name -or !$amount) {return}
            $rows+=[pscustomobject]@{item=$name;quantity=1;unit='each';unitCents=$amount;discountCents=0;netCents=$amount}
            $discountRow=$rows[-1]
        } elseif ($amount) {return}
    }
    if ($date -and $header -match '\bCUB\b' -and $header -match '\bMN\b' -and
        $rows.Count -and $sub -and $total -and $sub+$tax -eq $total -and
        ($rows | Measure-Object netCents -Sum).Sum -eq $sub) {
        return @{receipt=@{sha256=$id;date=$date;store='Cub';state='MN';subtotalCents=$sub;taxCents=$tax;totalCents=$total};rows=$rows}
    }
}

# Draft rows stay in memory. Never let an incomplete suggestion enter automatic import.
function Read-ReviewLines($lines,$catalog) {
    $cubCodes=@{
        '021466324271'='Numeral 6 Candle'
        '815652002148'='Organic Cage Free Large Eggs'
        '742365264450'='Organic Whole Milk'
        '044100156182'='Regular Oat Milk'
        '073435000044'='King Hawaiian Rolls'
        '810021672007'='Sweet Thins Honey Cinnamon'
        '068274432279'='Nestle Pure Life Water 24 Pack'
        '087684001066'='Capri Sun Lemonade'
        '042000352369'='Vanity Fair Napkins'
        '812136030215'='Fever Tree Club Soda 8 Pack'
        '030800000719'='Dum Dum Halloween Candy'
        '665290001184'='Strawberries'
        '198306025213'='Carrots'
        '041130810411'='Cooked Shrimp'
        '824710333155'='Salmon Portions'
        '036632071262'='Original Oat Milk'
        '041570110690'='Blue Diamond Almonds'
        '044000045586'='Teddy Grahams'
        '030000169100'='Quaker Popcorn Cakes'
        '029000071858'='Planters Cocktail Peanuts'
        '024105592055'='JB Chicken Thighs'
        '054107221011'='Clementines'
        '014668501007'='Ripe Kiwi'
        '711535512493'='Honeycrisp Apples'
        '711535900535'='Organic Bananas'
        '744473000128'='Strawberry Coconut Yogurt'
        '025293002807'='Vanilla Yogurt'
        '093966007428'='Whole Ultra Pasteurized Milk'
        '014100049555'='Farmhouse Butter Bread'
        '048121216573'='Thomas Mini Bagels'
        '041130497353'='Cub Hamburger Buns'
        '898999006901'='Vita Coco Fridge Pack'
        '850397004606'='Thats It Bars'
        '071430000359'='Sesame Salad Kit'
        '041130812149'='Salmon Fillets'
        '036632077301'='Coconut Greek Vanilla Yogurt'
        '036632077318'='Coconut Greek Strawberry Yogurt'
        '744473000111'='Raspberry Coconut Yogurt'
        '711535502067'='Organic Baby Spinach'
        '028000184292'='Nescafe Clasico'
        '051500720011'='Jif Peanut Butter'
        '853447003390'='Strawberries'
        '812049006901'='Blueberries'
        '198306025428'='Carrots'
        '082592010735'='Mango Juice'
        '071430009642'='Dole Baby Spinach'
        '711535516569'='Persian Limes'
        '016000214972'='Chex Mix Savory'
        '814563011171'='Green Seedless Grapes'
        '033383402437'='Mini Watermelon'
        '690443197483'='Large Brown Eggs'
        '025293002784'='Strawberry Yogurt'
        '715756200023'='Strawberries'
        '070640023691'='Vanilla Soft Ice Cream'
        '073410957851'='BB Grain Plant Protein'
        '044000034207'='Nabisco Cookies'
        '234301000000'='Jumbo Baking Potatoes'
        '014668350018'='Clementines 3 lb'
        '711535516484'='Organic Green Grapes'
    }
    $discountRow=$null
    $walmart=($lines | Select-Object -First 10) -match '\bWALMART\b'
    $shop=if($walmart){'Walmart, CO'}else{'Cub, MN'}
    $state=$shop.Split(' ')[-1]
    if ((($lines | Select-Object -First 12) -join ' ') -notmatch "\b$state\b") {$shop=''}
    $rows=@()
    $current=$null
    $tax=0
    $sub=$total=$null
    $active=$false
    foreach($raw in $lines) {
        $line=$raw.Trim().ToUpperInvariant()
        $line=$line -replace '(?<=\d),(?=\s*\d\d\b)','.'
        if($line -match '^(?:VISA|TENDER|CREDIT|CASH|ACCT|CHANGE|ACCOUNT|TOTAL TENDERED|TRX|AUTH|APPROVAL|NUMBER OF ITEMS)\b') {break}
        if($line -match '^SUB\s*TOTAL\b'){
            $discountRow=$null
            $sub=Get-Amount $line
            $current=$null
            $active=[bool]$walmart
            continue
        }
        if($line -match '^(TOTAL TAX|TAX\b|.+\bTAX$|.+\sTAX\s)'){
            $tax+=[int](Get-Amount $line)
            continue
        }
        if($line -match '^TOTAL\s+(\d+)\s+(\d\d)$') {$total=100*[int]$Matches[1]+[int]$Matches[2];break}
        if($line -match '^TOTAL\b') {$total=Get-Amount $line;break}
        if($line -match '^(DAIRY|GROCERY|PRODUCE|DELI|MEAT|SEAFOOD|BAKERY|GM|PHARMACY|HOME HEALTH & BEAUTY|OTC HEALTH)(?:\s+\$[\d., ]+\s*F?)?$'){
            $active=$true;$current=$discountRow=$null;continue
        }
        # A damaged heading should not suppress a whole section in review.
        if (!$active -and !$sub -and !$walmart -and $line -match '^[A-Z][A-Z /-]+\s+\d{12}\s+\$\d+[.,]\s*\d\d\s*F?$') {$active=$true}
        if($walmart -and $line -match '\b\d{10,14}[A-Z]{0,2}\b') {$active=$true}
        if(!$active -or $line -match 'REMOVED') {$current=$discountRow=$null;continue}
        if($line -match '^(PRE[- ]?PACK )?(MEAT|HEAT)$') {$current=$null;continue}
        $adjustment=Get-ReceiptAdjustment $line
        if ($adjustment) {
            if ($discountRow -and !(Set-PrintedDiscount $discountRow $adjustment)) {$discountRow.check=$true}
            $current=$null
            continue
        }
        if ($current -and $line -match '^(\d{1,3})\s*(?:@|G)?\s*(\d{1,3})\s*/\s*\$(\d+)\.([O0-9]{2})$') {
            $q=[int]$Matches[1]
            $bundle=[int]$Matches[2]
            $cost=100*[int]$Matches[3]+[int]($Matches[4] -replace 'O','0')
            if ($q -gt 0 -and $bundle -gt 0 -and $cost%$bundle -eq 0 -and
                $current.netCents -eq ($cost/$bundle)*$q) {
                $current.quantity=$q
                $current.unitCents=[int]($cost/$bundle)
            } else {$current.check=$true}
            $current=$null
            continue
        }
        # Repair a misread leading one only if the extended price confirms it.
        if ($current -and $line -match '^I\s*[.,](\d{3})\s*@?\s*\$(\d+\.\d\d)$') {
            $qty='1.'+$Matches[1]
            $price=$Matches[2]
            if ([math]::Round([decimal]$qty*[decimal]$price*100,0,[MidpointRounding]::AwayFromZero) -eq $current.netCents) {
                $line=$qty+' $'+$price
            }
        }
        if ($current -and $line -match '^(\d+\.\d{1,3})\s*@?\s*\$(\d+)\.(\d\d)$') {
            # Some Cub produce uses fractional quantities without naming the unit.
            $current.quantity=[decimal]$Matches[1]
            $current.unit='unspecified'
            $current.unitCents=100*[int]$Matches[2]+[int]$Matches[3]
            $current=$null
            continue
        }
        if ($current -and $line -match '^(\d{1,3})\s*(?:[GOUQ@]\s*)?\$(\d+)\.\s*(\d\d)\b'){
            $q=[int]$Matches[1]
            $unitPrice=100*[int]$Matches[2]+[int]$Matches[3]
            if ($q -gt 0 -and $unitPrice -gt 0) {
                $current.quantity=$q
                $current.unitCents=$unitPrice
                if ($current.netCents -ne $q*$unitPrice) {$current.check=$true}
                if ($null -eq $current.netCents) {$current.netCents=$q*$unitPrice}
            }
            $current=$null
            continue
        }
        if ($current -and $walmart -and $line -match '^(?:(\d+) AT )?1 FOR (\d+\.\d\d) (\d+\.\d\d)'){
            $each=[int]([decimal]$Matches[2]*100)
            $net=[int]([decimal]$Matches[3]*100)
            if($each -and $net%$each -eq 0){
                $current.quantity=$net/$each
                $current.unitCents=$each
                $current.netCents=$net
                $current.check=$true
            }
            $current=$null
            continue
        }
        if ($current -and $line -match '^(\d+(?:\.\d+)?)\s*(LB|1B|QTY|AT|@|(?=.?[\d.]+/[1L]B)|\d*\.\d+\s+EACH)'){
            $qty=[decimal]$Matches[1]
            $unit=if($Matches[2] -in 'LB','1B' -or $line -match '/\s*[L1]B\b'){'lb'}else{'each'}
            $money=[regex]::Matches(($line -replace '^\d+(?:\.\d+)?\s*',''),'(?:^|[^\d.])(\d{0,3})\s*\.\s*(\d{2})(?!\d)')
            if ($qty -gt 0) {
                $current.quantity=$qty
                $current.unit=$unit
                if ($walmart -and $null -eq $current.netCents) {$current.netCents=Get-Amount ($line -replace '\s*[RXY]$','')}
                $price=$null
                if($money.Count -gt 0){
                    $price=100*[int]$money[0].Groups[1].Value+[int]$money[0].Groups[2].Value
                }
                if ($null -ne $current.netCents -and (!$price -or [math]::Round(($qty*$price),0,[MidpointRounding]::AwayFromZero) -ne $current.netCents)){
                    $price=[math]::Round(($current.netCents/$qty),0,[MidpointRounding]::AwayFromZero)
                    $current.check=$true
                }
                $current.unitCents=$price
            }
            $current=$null
            continue
        }
        if ($line -match '^[A-Z].*\s+\d{2,3}[A-Z/]{1,2}\s+\$') {
            # Never attach a missing product's weight to the previous item.
            $current=$discountRow=$null
        }
        if($line -match '^\d') {continue}
        $amount=Get-Amount ($line -replace '\s*[RXY]$','')
        # Some OCR passes leave a space where the decimal point should be.
        # Only recover a final dollar price on a product row in a review draft.
        $repairedPrice=$false
        if ($null -eq $amount -and $line -match '^[A-Z].*?\s+\d{4,14}\s+\$\s*(\d{1,3})\s+(\d\d)\s*[FT]*$') {
            $amount=100*[int]$Matches[1]+[int]$Matches[2]
            $repairedPrice=$true
        }
        if($line -match '^(.+?)\s+(\d{4,14}[IL]?\d*)(?:[A-Z]{0,2}\b|\s|\$)'){
            $label=$Matches[1].Trim()
        } elseif($line -match '^([A-Z][A-Z /-]{2,})\s+\$?\d+\s*\.\s*\d\d\b' -or
            ($walmart -and $line -match '^(BANANAS|LIME BULK|RED GRAPE|TOMATO ROMA)$')){
            $label=$Matches[1].Trim()
        } else {continue}
        $name=Get-Product $label $catalog
        # A product code can distinguish a yogurt from a fruit with the same label.
        if ($line -match '\b(\d{12})\b' -and $cubCodes.ContainsKey($Matches[1]) -and !$walmart) {
            $name=$cubCodes[$Matches[1]]
        }
        if($line -match '\b014113734065\b') {$name='Wonderful Pistachios'}
        if($line -match '\b5050372131050\b') {$name='Mini Honeyglo'}
        if($label -eq 'BANARAS' -and $line -match '\b4011\b') {$name='Bananas'}
        $check=($repairedPrice -or !$name -or !$amount -or $line -match '\s\.\d\d$')
        if(!$name){
            $name=($label -replace '[^A-Z0-9 ]',' ' -replace '\s+',' ').Trim()
            if($name -match '\d{4}' -or $name -notmatch '[A-Z]') {$name=''}
        }
        $current=[pscustomobject]@{item=$name;quantity=1;unit='each';unitCents=$amount;discountCents=0;netCents=$amount;check=$check}
        $rows+=$current
        $discountRow=$current
    }
    if($null -ne $total -and $sub -and $total -ge $sub){$tax=$total-$sub}
    return @{date=(Get-PrintedDate $lines);shop=$shop;tax=$tax;total=$total;rows=$rows}
}

function Read-TargetDraft($lines) {
    $shop=''
    if (($lines -match '\bMN TAX\b') -or (($lines | Select-Object -First 8) -match '\b(MN|MINNESOTA)\b')) {$shop='Target, MN'}
    $names=@{
        'ART CLASS'='Art Class';'GDFELLW AND CO'='Goodfellow and Co';'CAT AND JACK'='Cat and Jack'
        'CARTERS JOY'='Carters Joy';'GIFT CARDS'='Gift Card';'GRAPES'='Grapes';'CITRUS'='Citrus'
        'VITAL FARMS'='Vital Farms';'OLAY'='Olay';'COLGATE'='Colgate';'WET ONES 20'='Wet Ones 20'
        'DOVE BEAUTY'='Dove Beauty';'UCREATE'='UCreate';'PAPER MATE'='Paper Mate';'PRISMACOLOR'='Prismacolor'
        'CLRD PENCILS'='Colored Pencils';'CRAYOLA'='Crayola';'VTECH'='VTech'
    }
    $rows=@()
    $discountRow=$current=$sub=$total=$null
    $tax=0
    foreach ($raw in $lines) {
        $line=$raw.Trim().ToUpperInvariant()
        if ($line -match '^SUB\s*TOTAL\b') {$sub=Get-Amount $line;$current=$null;continue}
        if ($line -match '^TOTAL\b(?!\s+TAX)') {$total=Get-Amount $line;break}
        if ($line -match '\bTAX\b') {$tax+=[int](Get-Amount $line);continue}
        if ($null -ne $sub) {continue}
        $adjustment=Get-ReceiptAdjustment $line
        if ($adjustment) {
            if ($discountRow -and !(Set-PrintedDiscount $discountRow $adjustment)) {$discountRow.check=$true}
            $current=$null
            continue
        }
        if ($current -and $line -match '^REGULAR PRICE\s') {
            $regular=Get-Amount $line
            if ($current.netCents -and $regular -ge $current.netCents -and $current.quantity -eq 1) {
                $current.unitCents=$regular
                $current.discountCents=$regular-$current.netCents
            } else {$current.check=$true}
            $current=$null
            continue
        }
        if ($current -and $line -match '^(\d{1,3})\s*@?\s*\$?(\d+\.\d\d)\s*EA\b') {
            $q=[int]$Matches[1]
            $price=[int]([decimal]$Matches[2]*100)
            if ($q -gt 0 -and $price*$q -eq $current.netCents) {$current.quantity=$q;$current.unitCents=$price}
            else {$current.check=$true}
            $current=$null
            continue
        }
        $current=$null
        # Only a product code followed by a label can start an item. Ignore
        # gift-card numbers, balances and payment information.
        if ($line -notmatch '^(\d{2}[\dA-Z]\d{6})\s+([A-Z].*)$') {continue}
        $code=$Matches[1]
        $label=$Matches[2] -replace '\s+\$.*$','' -replace '\s+(N|T|NF|TF)$',''
        $label=($label -replace "'","" -replace ' (&|8) ',' AND ' -replace '^GDFEL LW','GDFELLW' -replace '^COL GATE$','COLGATE' -replace '^IJCREATE$','UCREATE' -replace '^CRAYOL A$','CRAYOLA').Trim()
        $amount=Get-Amount $line
        $name=$names[$label]
        $check=($repairedPrice -or !$name -or !$amount -or $code -match '\D')
        if (!$name) {$name=($label -replace '[^A-Z0-9 ]',' ' -replace '\d{4,}','' -replace '\s+',' ').Trim()}
        $current=[pscustomobject]@{item=$name;quantity=1;unit='each';unitCents=$amount;discountCents=0;netCents=$amount;check=$check}
        $discountRow=$current
        $rows+=$current

    }
    return @{date=(Get-PrintedDate $lines);shop=$shop;tax=$tax;total=$total;rows=$rows}
}









