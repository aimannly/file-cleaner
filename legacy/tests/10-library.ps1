$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode

Write-Output ('Lang: ' + $script:Lang)
Resolve-Theme -Key 'opencode'
Load-Preferences
Write-Output ('Theme: ' + $script:ThemeKey + ' Lang: ' + $script:Lang)

$catalog = @(Get-CleanerCatalog)
$total = 0
$risky = 0
$ids = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($c in $catalog) {
    $total += $c.Options.Count
    foreach ($o in $c.Options) {
        if (-not $ids.Add($o.Id)) { throw ('Duplicate id: ' + $o.Id) }
        if ($o.Safety -eq 'Lanjutan') { $risky++ }
    }
}
Write-Output ('Categories: ' + $catalog.Count)
Write-Output ('Options: ' + $total + '  Risky: ' + $risky + '  UniqueIds: ' + $ids.Count)

$script:State = New-CleanerState
$script:State.Catalog = $catalog
$script:State.AllOptions = @($catalog | ForEach-Object { $_.Options })
$script:IsAdmin = $false

foreach ($preset in @('daily', 'gaming', 'deep', 'dev', 'safe-all', 'all', 'none')) {
    $count = Apply-Preset -Key $preset
    Write-Output ('Preset ' + $preset + ': ' + $count)
}

# i18n key coverage
$idCount = $script:TextId.Count
$enCount = $script:TextEn.Count
Write-Output ('TextId: ' + $idCount + '  TextEn: ' + $enCount)
$diff = @($script:TextId.Keys | Where-Object { -not $script:TextEn.ContainsKey($_) })
$diff2 = @($script:TextEn.Keys | Where-Object { -not $script:TextId.ContainsKey($_) })
Write-Output ('IdOnly: ' + $diff.Count + '  EnOnly: ' + $diff2.Count)

$script:Lang = 'en'
Write-Output ('EN sample: ' + (T 'exec_title') + ' / ' + (Get-CategoryTitle -Category $catalog[0]) + ' / ' + (Get-OptionName -Option $catalog[0].Options[0]))
$script:Lang = 'id'
Write-Output ('ID sample: ' + (T 'exec_title') + ' / ' + (Get-CategoryTitle -Category $catalog[0]) + ' / ' + (Get-OptionName -Option $catalog[0].Options[0]))

# path validation
$bad = @('C:\', 'C:\Windows', '%USERPROFILE%', 'relative\path', '\\server\share', 'C:\Windows\System32\*')
foreach ($b in $bad) {
    $r = Resolve-CustomFolderPath -Raw $b
    Write-Output ('Reject [' + $b + '] => ' + [bool](-not $r.Ok) + ' ' + $r.Error)
}
$good = Resolve-CustomFolderPath -Raw $env:TEMP
Write-Output ('Accept TEMP => ' + $good.Ok + ' ' + $good.Path)

# theme palette sanity for all themes
foreach ($t in $script:Themes) {
    Resolve-Theme -Key $t.Key
    $script:PaletteCache = $null
    $p = Get-ThemePalette
    Write-Output ('Palette ' + $t.Key + ': bg=' + $p.bg + ' accent=' + $p.accent + ' text=' + $p.text)
}
Write-Output 'LIBRARY_OK'
