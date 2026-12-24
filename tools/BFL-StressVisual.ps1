$ErrorActionPreference='Stop'
$i=0
foreach ($loc in 'enUS','deDE','frFR','itIT','esES','esMX','ptBR','ruRU','koKR','zhCN','zhTW') {
    $style=@('modern','legacy','table')[$i%3]
    $variant=@('normal','narrow')[$i%2]
    $count=@(600,550,599,500,600)[$i%5]
    $scale=@(100,85,110,95)[$i%4]
    $scroll=@(0,50,100,25,75)[$i%5]
    $i++
    Write-Output "$loc $style $variant $count $scale $scroll"
    & "$PSScriptRoot/BFL-UISimCapture.ps1" -Profile smart_groups -InterfaceStyle $style -StressCount $count -StressLocale $loc -StressScale $scale -StressScroll $scroll -Variant $variant -LogPattern StressRows
}