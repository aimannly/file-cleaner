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

function Stop-TopDialog {
    param([int]$DelayMs = 400)
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds($DelayMs)
    $timer.Add_Tick({
        param($sender, $eventArgs)
        $sender.Stop()
        foreach ($w in $script:WpfApp.Windows) {
            if ($w -ne $script:MainWindow -and $w.IsVisible) {
                Write-Host ('AUTOCLOSE ' + $w.GetType().Name)
                $w.Close()
                break
            }
        }
    })
    $timer.Start()
}

Write-Host '--- direct: New-UiDialogWindow + Show-UiDialog ---'
Stop-TopDialog
$d1 = New-UiDialogWindow -Title 'A' -Width 520
Write-Host ('d1 type=' + $d1.GetType().Name + ' windowNull=' + ($null -eq $d1.Window))
$r1 = Show-UiDialog -Dialog $d1
Write-Host ('r1=' + $r1)

Write-Host '--- Show-AddCustomFolderDialog ---'
Stop-TopDialog
try {
    Show-AddCustomFolderDialog
    Write-Host 'custom dialog returned'
} catch {
    Write-Host ('CUSTOM FAIL: ' + $_.Exception.Message)
    Write-Host ($_.ScriptStackTrace)
}

$script:MainWindow.Close()
Write-Host 'PROBE2_DONE'
