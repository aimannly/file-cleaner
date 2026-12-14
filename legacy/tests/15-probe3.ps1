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

function global:Show-UiDialog {
    param([object]$Dialog)
    Write-Host ('SHOW-UI-DIALOG got type=' + $(if ($null -eq $Dialog) { 'NULL' } else { $Dialog.GetType().FullName }))
    if ($null -ne $Dialog) {
        Write-Host ('props: ' + (($Dialog.PSObject.Properties | ForEach-Object { $_.Name }) -join ','))
        Write-Host ('Window null? ' + ($null -eq $Dialog.Window))
        if ($null -ne $Dialog.Window) {
            Write-Host ('Window type: ' + $Dialog.Window.GetType().FullName)
        }
    }
    return $null
}

function Stop-TopDialog {
    param([int]$DelayMs = 400)
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds($DelayMs)
    $timer.Add_Tick({
        param($sender, $eventArgs)
        $sender.Stop()
        foreach ($w in $script:WpfApp.Windows) {
            if ($w -ne $script:MainWindow -and $w.IsVisible) { $w.Close(); break }
        }
    })
    $timer.Start()
}

Stop-TopDialog
Show-AddCustomFolderDialog

$script:MainWindow.Close()
Write-Host 'PROBE3_DONE'