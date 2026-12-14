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
$xaml = $script:MainXaml.Replace('__THEME__', (New-ThemeBrushXaml))
$w = [System.Windows.Markup.XamlReader]::Parse($xaml)
Write-Host 'PARSE_OK'
Set-WindowTheme -Window $w
Write-Host ('BG=' + $w.Resources['BgBrush'].Color)
Resolve-Theme -Key 'nord'
Set-WindowTheme -Window $w
Write-Host ('BG_NORD=' + $w.Resources['BgBrush'].Color)
$root = $w.Content
Write-Host ('ROOT_BG_TYPE=' + $root.Background.GetType().Name + ' COLOR=' + $root.Background.Color)
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(700)
$timer.Add_Tick({ $timer.Stop(); $w.Close() })
$timer.Start()
$app.ShutdownMode = 'OnMainWindowClose'
$app.MainWindow = $w
$app.Run($w) | Out-Null
Write-Host 'RUN_OK'
