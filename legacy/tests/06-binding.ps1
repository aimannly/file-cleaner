$ErrorActionPreference = 'Stop'
$parts = 'D:\project\file cleaner\src\parts'
. (Join-Path $parts '10-i18n.ps1')
. (Join-Path $parts '11-gui-strings.ps1')
. (Join-Path $parts '20-core.ps1')
. (Join-Path $parts '30-bootstrap.ps1')
. (Join-Path $parts '40-wpf.ps1')
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Resolve-Theme -Key 'opencode'
$app = New-Object System.Windows.Application
Initialize-ThemeEngine
Set-AppTheme
$w = [System.Windows.Markup.XamlReader]::Parse($script:MainXaml)
Attach-UiTheme -Window $w
Write-Host 'PARSE_OK'
Write-Host ('BINDING_BG=' + $w.Content.Background)
$dry = $w.FindName('DryBadgeText')
Write-Host ('DRY_FG=' + $dry.Foreground)
Resolve-Theme -Key 'nord'
Set-AppTheme
Write-Host 'THEME_SWITCH_OK'
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(800)
$timer.Add_Tick({ $timer.Stop(); $w.Close() })
$timer.Start()
$app.ShutdownMode = 'OnMainWindowClose'
$app.MainWindow = $w
$app.Run($w) | Out-Null
Write-Host ('RUN_OK BG=' + $w.Content.Background)
