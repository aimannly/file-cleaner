$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { Write-Host ('  PASS  ' + $Name) }
    else { Write-Host ('  FAIL  ' + $Name + ' :: ' + $Detail); $script:fail++ }
}

Initialize-CleanerApp
$window = Initialize-MainWindow
$script:WpfApp = New-Object System.Windows.Application
$script:WpfApp.ShutdownMode = 'OnMainWindowClose'
$script:WpfApp.MainWindow = $window
Initialize-Ui
Update-UiAll
$script:UiState.View = 'all'
Update-OptionsView
$window.Show()

$opt = $script:State.AllOptions[0]
$script:Lang = 'id'
$script:OptionRowCache = @{}
$script:OptionCacheLang = ''
Update-OptionsView
$idText = $script:OptionRowCache[$opt.Id].NameText.Text
Check 'id current lang cache built' ($script:OptionCacheLang -eq 'id') ('cache lang = ' + $script:OptionCacheLang)

# Simulate Invoke-LanguagePick behavior: only $script:Lang changes; cache must self-invalidate
$script:Lang = 'en'
Update-OptionsView
$enText = $script:OptionRowCache[$opt.Id].NameText.Text
Check 'cache self-invalidates on lang change' ($script:OptionCacheLang -eq 'en') ('cache lang = ' + $script:OptionCacheLang)
Check 'row instance rebuilt' (-not [object]::ReferenceEquals($idText, $enText))

# The rebuilt English row must be the one currently in the panel (not a stale orphan)
$panel = $script:Ui.OptionsPanel
$inPanel = $false
foreach ($child in $panel.Children) {
    if ([object]::ReferenceEquals($child, $script:OptionRowCache[$opt.Id])) { $inPanel = $true; break }
}
Check 'rebuilt row is in live panel' $inPanel
$rowCount = @($panel.Children | Where-Object { $_ -is [JunkCleanerOptionRow] }).Count
Check 'row count intact after rebuild' ($rowCount -eq $script:State.AllOptions.Count) ('got ' + $rowCount)

# Idempotence: same lang does not rebuild
$ref = $script:OptionRowCache[$opt.Id]
Update-OptionsView
Check 'same lang reuses instance' ([object]::ReferenceEquals($ref, $script:OptionRowCache[$opt.Id]))

# Selection made before lang change must be reflected in rebuilt rows
$script:Lang = 'id'
$script:State.Selected.Clear()
$keepId = $script:State.AllOptions[4].Id
[void]$script:State.Selected.Add($keepId)
Update-OptionsView
Check 'rebuilt row reflects selection' ([bool]$script:OptionRowCache[$keepId].Check.IsChecked)

$window.Close()
Write-Host ''
if ($fail -eq 0) { Write-Host 'LANGINVAL_OK' } else { Write-Host ('LANGINVAL_FAIL ' + $fail); exit 1 }