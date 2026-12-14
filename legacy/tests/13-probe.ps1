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
Update-UiAll
$script:UiState.View = 'all'
Update-SidebarState
$window.Show()

$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(400)
$timer.Add_Tick({
    $timer.Stop()
    foreach ($w in $script:WpfApp.Windows) {
        if ($w -ne $script:MainWindow -and $w.IsVisible) {
            Write-Host ('AUTOCLOSE ' + $w.GetType().Name)
            $w.Close()
            break
        }
    }
})
$timer.Start()

Write-Host 'building dialog...'
$d = New-UiDialogWindow -Title 'PROBE' -Width 620
Write-Host ('dialog type: ' + $d.GetType().FullName)
Write-Host ('window null? ' + ($null -eq $d.Window))
Write-Host ('body null? ' + ($null -eq $d.Body))
$r = Show-UiDialog -Dialog $d
Write-Host ('result: ' + $r)

$script:MainWindow.Close()
Write-Host 'PROBE_DONE'
