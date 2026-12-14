$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

Write-Host ('SelfPath: ' + $script:SelfPath)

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

# Dry-run, no restore point needed, logging on
$script:State.DryRun = $true
$script:State.RestorePoint = $true
$script:State.Logging = $true

$ids = @('user_temp', 'win_temp', 'dx_shader')
$options = @($script:State.AllOptions | Where-Object { $ids -contains $_.Id })
Write-Host ('Testing options: ' + (($options | ForEach-Object { $_.Id }) -join ', '))

$watch = New-Object System.Windows.Threading.DispatcherTimer
$watch.Interval = [TimeSpan]::FromMilliseconds(250)
$watch.Add_Tick({
    $watch.Stop()
    $state = $script:ExecState
    if ($null -eq $state) { Write-Host 'WATCH: no exec state'; return }
    Write-Host ('WATCH: running=' + $state.Running + ' doneEnabled=' + $state.Done.IsEnabled + ' rows=' + $script:ExecRows.Count)
    if (-not $state.Running -and $state.Done.IsEnabled) {
        Write-Host 'WATCH: closing execution window'
        $state.Window.Close()
    } else {
        $watch.Start()
    }
})
$watch.Start()

Invoke-ExecutionDialog -SelectedOptions $options -Folders @()

Write-Host 'EXECUTION RETURNED'
$script:MainWindow.Close()
Write-Host 'EXEC_TEST_DONE'
