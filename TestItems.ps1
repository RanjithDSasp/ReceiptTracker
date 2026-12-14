$ErrorActionPreference='Stop'
. "$PSScriptRoot\Parse.ps1"
$items=@('Cub','MN','02/26/23','GROCERY','NEW GRAIN 12345 2.50','ANOTHER PRODUCT 4444',
'MEAT','JB CHICKEN THIGHS 2410559205 6.99','JB CHICKEN THIGHS 2410559205 6.99',
'PRODUCE','BANANAS YELLOW 4011 1.26','1.83 lb 11b .69','KIWI FRUIT 4030 3.96','4 .99 EACH',
'SUBTOTAL 177.97','TOTAL TAX .00','TOTAL 177 97','VISA TENDER 177.97')
$d=Convert-Receipt $items @{} 'check' -Draft
if($d.rows.Count -ne 6 -or $d.total -ne 17797 -or !$d.rows[0].check -or $null -ne $d.rows[1].unitCents -or
    $d.rows[3].quantity -ne 1 -or $d.rows[4].unitCents -ne 69 -or $d.rows[5].quantity -ne 4){throw 'Cub draft failed'}
if(Convert-Receipt $items @{} 'check'){throw 'Unverified items auto-imported'}
$w=@('Walmart','CO','DRY PASTA 007680828073 F 1.84 Y','LIME BULK 000000004048KF','1 FOR 0.38 2.28 R',
'RED GRAPE 78046321i021 F','2.37 lb I lb {2.58 6.11 R','SUBTOTAL 10.23','SEA SALT 002460001088 F 2.94 Y',
'SUBTOTAL 13.17','TAX 1 8.5 0.45','TOTAL 13.62','VISA TEND 13.62','05/17/23')
$d=Convert-Receipt $w @{} 'check' -Draft
if($d.rows.Count -ne 4 -or $d.rows[1].quantity -ne 6 -or $d.rows[2].unitCents -ne 258 -or $d.tax -ne 45 -or $d.shop -ne 'Walmart, CO'){throw 'Walmart draft failed'}
'Draft tests passed'
$photo=@('Cub','MN','08/15/25','DAIRY','STRAWBERRY 025293002784 $9.56 F','YOGURT','4 $2.39',
'PRODUCE','CILANTRO $1. 49 F','AVOCADO HASS 4046 $2.50 F','2 4/$5.OO','STRAWBERRY 715756200023 $3.99 F',
'TOMATOES ROMA 4087 REMOVED','TOTAL $17.54')
$d=Read-ReviewLines $photo @{'Cilantro'='Cilantro'}
if ($d.rows.Count -ne 4 -or $d.rows[0].item -ne 'Strawberry Yogurt' -or $d.rows[0].quantity -ne 4 -or
    $d.rows[1].unitCents -ne 149 -or $d.rows[2].quantity -ne 2 -or $d.rows[2].unitCents -ne 125 -or
    $d.rows[3].item -ne 'Strawberries') {throw 'Phone photo draft failed'}
'Phone photo tests passed'

$target=@('Target','MN','06/18/2025','APPAREL','206069281 Carters JOY N $7.70','Regular Price $11.00',
'30% off Circle','790017253 GIFT CARDS N $50.00','New Bal : $50.00','267014048 CITRUS NF $1.56',
'4 @ $0.39 ea','SUBTOTAL $59.26','MN TAX $0.00','TOTAL $59.26','123456789 PAYMENT $59.26')
$d=Convert-Receipt $target @{} 'test' -Draft
if ($d.shop -ne 'Target, MN' -or $d.rows.Count -ne 3 -or $d.rows[0].discountCents -ne 330 -or
    $d.rows[2].quantity -ne 4 -or ($d.rows | Measure-Object netCents -Sum).Sum -ne $d.total) {throw 'Target draft failed'}
if (Convert-Receipt $target @{} 'test') {throw 'Unreviewed Target auto-import'}
'Target draft tests passed'

# Exercise enhanced row alignment without sending data or requiring a receipt photo.
& {
    . "$PSScriptRoot\Ocr.ps1"
    function Get-ScanRows($path,$contrast) {
        $samples=@('Cub','MN','06/08/25','PRODUCE','NJ MANGO JUICE $6 99','4612 $1 90',
            '4 0.380 lb @ $4.','GRN SDLS GRAPES 814563011171 $9.74','2.440 lb @ $3.99/lb',
            'GRAPE SVNGS -$5.15','BANANAS 401 1 $0.','I .300 lb @ $0.59/lb','JAZZ APPLES REMOVED',
            'BEANS GREEN 4066 $3.65','I lb @ $2.99/lb','SUBTOTAL $17.90','TOTAL $17.90')
        if ($contrast) {
            $samples[4]='NJ MANGO JUICE 082592010735 $6.99'
            $samples[5]='GINGER ROOT 4612 $1.90'
            $samples[6]='0.380 lb @ $4.99/lb'
            $samples[10]='BANANAS 4011 $0.77'
        }
        if ($contrast -eq 2.85){$samples[14]='1,220 lb @ $2,'}
        for ($i=0;$i -lt $samples.Count;$i++){[pscustomobject]@{y=40*$i;h=30;line=$samples[$i]}}
    }
    $draft=Read-ReviewLines @(Read-ReceiptLines 'fixture' -Enhanced) @{'Ginger Root'='Ginger Root'}
    if ($draft.rows.Count -ne 5 -or $draft.rows[0].item -ne 'Mango Juice' -or $draft.rows[1].quantity -ne 0.380 -or
        $draft.rows[2].netCents -ne 459 -or $draft.rows[2].discountCents -ne 515 -or $draft.rows[3].quantity -ne 1.300 -or
        $draft.rows[4].quantity -ne 1.220 -or ($draft.rows | Measure-Object netCents -Sum).Sum -ne $draft.total) {throw 'Produce draft failed'}
    'Produce and discount checks passed'
}

$promo=@('Cub','MN','05/26/25','PRODUCE','STRAWBERRIES 853447003390 $9.98','2 @ $4.99','STRAWBERRY SVNGS -$4.98',
    'CHERRIES RED 4045 $18.97','2.110 lb @ $8.99/lb','SVNGS -$8 44','CHERRY ,','SUBTOTAL $15.53','TOTAL $15.53')
foreach ($draftMode in $true,$false) {
    $r=Convert-Receipt $promo @{'Strawberries'='Strawberries'} 'test' -Draft:$draftMode
    $berries,$cherries=$r.rows
    if ($berries.unitCents -ne 499 -or $berries.discountCents -ne 498 -or $berries.netCents -ne 500 -or
        $cherries.unitCents -ne 899 -or $cherries.discountCents -ne 844 -or $cherries.netCents -ne 1053) {throw 'Savings mismatch'}
}
foreach ($bad in 'APPLE SVNGS -$1.00','CHERRY SAVINGS -$25.00','TOTAL SAVINGS $13.42'){
    $r=Read-ReviewLines @('Cub','MN','PRODUCE','CHERRIES RED 4045 $18.97',$bad) @{}
    if ($r.rows[0].discountCents -ne 0) {throw 'Unrelated discount'}
}
$r=Read-ReviewLines @('Cub','MN','PRODUCE','CHERRIES RED 4045 $18.97','CHERRY SVNGS -$8.44','CHERRY SVNGS -$8.44') @{}
if ($r.rows[0].discountCents -ne 844) {throw 'Duplicate discount'}
'Discount tests passed'

& {
    . "$PSScriptRoot\Ocr.ps1"
    function Get-ScanRows($path,$contrast,$scale=1) {
        $samples=@('Cub','MN','05/13/25','GROCERY','FOOD DONA] ION 17806','BAG $17.43','NESCAFE CLASICO',
            'JIF PNIJT 026000184292','BUTTER 051500720011','$7 19','SUBTOTAL $16.61','TOTAL $36.61')
        if ($contrast) {$samples[7]='JIF PNUT 028000184292';$samples[10]='SUBTOTAL $36.61'}
        if ($scale -lt 1) {$samples[7]='JIF PNUT 028000184292 $11.99'}
        for ($i=0;$i -lt $samples.Count;$i++){[pscustomobject]@{y=34*$i*$scale;h=30*$scale;line=$samples[$i]}}
    }
    $d=Read-ReviewLines @(Read-ReceiptLines 'fixture' -Enhanced) @{}
    if ($d.rows.Count -ne 3 -or $d.rows[0].item -ne 'Food Donation Bag' -or $d.rows[0].unitCents -ne 1743 -or
        $d.rows[1].item -ne 'Nescafe Clasico' -or $d.rows[1].unitCents -ne 1199 -or
        $d.rows[2].item -ne 'Jif Peanut Butter' -or $d.rows[2].unitCents -ne 719 -or $d.tax -ne 0) {throw 'Split item regression'}
    'Split description, price and subtotal checks passed'
}

$flavors=@('Cub','MN','04/10/25','DAIRY','COC STRAW 036632077318 $5.58','YOGT','2 @ $2.79',
    'RASPBRY COCNT 74447300011 t $4.98','YOGT','2 @ $2.49','COC VANILA 036632077301 $5 usa','YOG','2 q $2.79',
    'PRODUCE','ORG BABY SPINACH 711535502067 $2 99','SUBTOTAL $19.13','TOTAL $19.13')
$d=Convert-Receipt $flavors @{} 'test' -Draft
if ($d.rows.Count -ne 4 -or $d.rows[0].item -ne 'Coconut Greek Strawberry Yogurt' -or
    $d.rows[1].item -ne 'Raspberry Coconut Yogurt' -or $d.rows[2].item -ne 'Coconut Greek Vanilla Yogurt' -or
    $d.rows[2].quantity -ne 2 -or $d.rows[2].unitCents -ne 279 -or $d.rows[2].netCents -ne 558 -or
    $d.rows[3].item -ne 'Organic Baby Spinach' -or $d.rows[3].unitCents -ne 299 -or !$d.rows[3].check -or
    ($d.rows | Measure-Object netCents -Sum).Sum -ne $d.total) {throw 'Yogurt and spinach draft failed'}
if (Convert-Receipt $flavors @{} 'test') {throw 'Damaged price imported automatically'}
$other=Read-ReviewLines @('Cub','MN','PRODUCE','ANOTHER ITEM 4444 $3 59','OTHER PRODUCT 8888 2 88') @{}
if ($other.rows[0].unitCents -ne 359 -or $null -ne $other.rows[1].unitCents) {throw 'Ambiguous price recovery'}
'Yogurt, spaced prices and quantity checks passed'

& {
    . "$PSScriptRoot\Ocr.ps1"
    function Get-ScanRows($path,$contrast,$scale=1) {
        $samples=@('Cub','MN','03/28/25','DAIRY $6.49','CH EGGS BRWN LRG 690443197433 $6.49',
            'GROCERY $12.99','BLUE DIAMND 041570110690 $12.99','STARBUCKS COFFEE 762111795155',
            'PRODUCE','CLEMENTINES 054107221011 $5.','SUBTOTAL $37.46','TOTAL $37.46')
        if ($scale -lt 1) {
            $samples[7]='COFFEE 762111795/55 $11. 99'
            $samples[9]='CLEMENI INES 05410/221011 $5.99'
        }
        for ($i=0;$i -lt $samples.Count;$i++){[pscustomobject]@{y=34*$i*$scale;h=30*$scale;line=$samples[$i]}}
    }
    $d=Read-ReviewLines @(Read-ReceiptLines 'fixture' -Enhanced) @{}
    if ($d.rows.Count -ne 4 -or $d.rows[2].unitCents -ne 1199 -or $d.rows[3].unitCents -ne 599 -or
        ($d.rows | Measure-Object netCents -Sum).Sum -ne $d.total) {throw 'Misaligned headings or incomplete prices'}
    $d=Read-ReviewLines @('Cub','MN','DA1RY','ORIG OAT YEAH 036632071262 $5.39','TOTAL $5.39') @{}
    if ($d.rows.Count -ne 1 -or $d.rows[0].unitCents -ne 539) {throw 'Missing department heading'}
    'Department and partial price tests passed'
}

$berry=@('Cub','MN','01/26/25','PRODUCE','STRAWBERRIES 812049005102 $5.49')
foreach ($signed in 'STRWBRY SVNGS -$2.50','-$2.50','-2.50','MOBILE OFFER $2.50-','MEMBER $-2.50','SPECIAL ($2.50)','PROMO − $2,50','CARD OFFER - $2.50 F') {
    foreach ($mode in $true,$false) {
        $d=Convert-Receipt ($berry+@($signed,'SUBTOTAL $2.99','TOTAL $2.99')) @{'Strawberries'='Strawberries'} 'test' -Draft:$mode
        if ($d.rows.Count -ne 1 -or $d.rows[0].unitCents -ne 549 -or $d.rows[0].discountCents -ne 250 -or $d.rows[0].netCents -ne 299) {throw "Signed amount failed $signed"}
    }
}
$d=Read-ReviewLines ($berry+@('PROMO -$1.50','MEMBER -1.00','MEMBER -1.00','SUBTOTAL $2.99','TOTAL $2.99')) @{}
if ($d.rows[0].discountCents -ne 250) {throw 'Repeated or stacked savings failed'}
foreach($skip in 'RETURN -$1.00','CREDIT -$1.00','REFUND -$1.00','BALANCE -$0.50','-9.99','SUBTOTAL $5.49','- $0.00') {
    $d=Read-ReviewLines ($berry+@($skip,'TOTAL $5.49')) @{}
    if ($d.rows[0].discountCents) {throw "Unexpected savings $skip"}
}
$d=Read-ReviewLines ($berry+@('GROCERY','-$1.00','TOTAL $5.49')) @{}
if ($d.rows[0].discountCents) {throw 'Wrong department'}
$d=Read-TargetDraft @('Target','MN','267014048 CITRUS NF $1.56','4 @ $0.39 ea','SPECIAL -$0.50','SUBTOTAL $1.06','TOTAL $1.06')
if ($d.rows[0].netCents -ne 106 -or $d.rows[0].unitCents -ne 39) {throw 'Target adjustment failed'}
'Signed adjustments passed'

& {
    . "$PSScriptRoot\Ocr.ps1"
    function Get-ScanRows($path,$contrast,$scale=1){
        $samples=@('Cub','MN','01/11/25','PRODUCE','WH HONEYCRISP 71 1535512493 6.99',
            'TOMATOES ROMA 40b/ $2. 65','1.330 lb @ $1,','STRAWBERRIES 715756200023 $5,',
            'OGI PERSIAN 711535516569 $3.99','LIMES','SUBTOTAL $19.12','TOTAL $19.12')
        if($contrast){$samples[5]='TOMATOES ROMA 4087 $2.65';$samples[6]='1.330 $1.99/lb';$samples[7]='STRAWBERRIES 715756200023 $5.49'}
        for ($i=0;$i -lt $samples.Count;$i++){[pscustomobject]@{y=32*$i*$scale;h=25*$scale;line=$samples[$i]}}
    }
    $d=Read-ReviewLines @(Read-ReceiptLines 'fixture' -Enhanced) @{}
    if ($d.rows.Count -ne 4 -or $d.rows[0].quantity -ne 1 -or $d.rows[0].item -ne 'Honeycrisp Apples' -or
        $d.rows[1].quantity -ne 1.330 -or $d.rows[1].unitCents -ne 199 -or $d.rows[2].unitCents -ne 549 -or
        $d.rows[3].item -ne 'Persian Limes' -or ($d.rows | Measure-Object netCents -Sum).Sum -ne $d.total) {throw 'Adjacent produce rows failed'}
    'Adjacent produce checks passed'
}

& {
    . "$PSScriptRoot\Ocr.ps1"
    function Get-ScanRows($path,$contrast,$scale=1) {
        $samples=@('Cub','MN','10/30/25','BAKERY','CANDLE NUMERAL 6 021466324271','DAIRY $1.69',
            'ORG CF GR A LG 815652002148','EGG $7.69 F','CAPRI SUN 087684001066','LEMONADE $16.47 TF',
            '3 $5.49','FOOD DONATION','BAG 17806 $13.26 F','DUM DUM CANDY 030800000719',
            'HALLOWEEN $12.99 TF','SVNGS -$2.60','PRODUCE','JMB TRY BKR 234301000000 $3.99',
            'POTATO','I ,334 $2.99','SUBTOTAL $53.49','TOTAL $53.49')
        for ($i=0;$i -lt $samples.Count;$i++){[pscustomobject]@{y=32*$i*$scale;h=25*$scale;line=$samples[$i]}}
    }
    $d=Read-ReviewLines @(Read-ReceiptLines 'fixture' -Enhanced) @{}
    if (($d.rows.netCents -join ',') -ne '169,769,1647,1326,1039,399' -or
        $d.rows[2].quantity -ne 3 -or $d.rows[3].item -ne 'Food Donation Bag' -or
        $d.rows[4].discountCents -ne 260 -or $d.rows[5].quantity -ne 1.334) {throw 'Shifted price column failed'}
    $test=@('FIRST 123456789012','OTHER $4.00','SECOND 234567890123','NEW ITEM 4567 $3.50',
        'THIRD 345678901234','REGULAR PRICE $5.99','FOURTH 456789012345','2 $1.99')
    $rows=@(for ($i=0;$i -lt $test.Count;$i++){[pscustomobject]@{y=32*$i;h=25;line=$test[$i]}})
    Repair-SplitProducts 'fixture' $rows @()
    if (($rows.line -join '|') -ne ($test -join '|')) {throw 'Unconfirmed price moved'}
    'Shifted price column checks passed'
}
