$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

Initialize-CleanerApp
$window = Initialize-MainWindow
$script:WpfApp = New-Object System.Windows.Application
$script:WpfApp.ShutdownMode = 'OnMainWindowClose'
$script:WpfApp.MainWindow = $window
Initialize-Ui
Update-UiTexts
$window.Show()

# current Get-UiBrush (no guard)
$sw = [System.Diagnostics.Stopwatch]::StartNew()
for ($i = 0; $i -lt 2000; $i++) { $null = Get-UiBrush 'panel' }
$sw.Stop()
Write-Output ('2000x Get-UiBrush (no guard)      : ' + [Math]::Round($sw.Elapsed.TotalMilliseconds) + ' ms')

# with guard version
function Get-UiBrushGuarded {
    param([string]$Role)
    if (-not $script:ThemeEngineReady) { Initialize-ThemeEngine }
    $property = $script:RoleProperties[$Role]
    if ([string]::IsNullOrWhiteSpace($property)) { $property = 'Text' }
    return [JunkCleanerTheme]::Brush($property)
}
$sw.Restart()
for ($i = 0; $i -lt 2000; $i++) { $null = Get-UiBrushGuarded 'panel' }
$sw.Stop()
Write-Output ('2000x Get-UiBrush (with guard)    : ' + [Math]::Round($sw.Elapsed.TotalMilliseconds) + ' ms')

$sw.Restart()
for ($i = 0; $i -lt 2000; $i++) { $null = [JunkCleanerTheme]::Brush('Panel') }
$sw.Stop()
Write-Output ('2000x direct static call          : ' + [Math]::Round($sw.Elapsed.TotalMilliseconds) + ' ms')

$window.Close()