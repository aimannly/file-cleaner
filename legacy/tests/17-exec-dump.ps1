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

$script:State.DryRun = $true
$script:State.RestorePoint = $true
$script:State.Logging = $true
$script:State.LogDirectory = 'D:\project\file cleaner\.testout'

$ids = @('user_temp', 'win_temp', 'dx_shader', 'flush_dns')
$options = @($script:State.AllOptions | Where-Object { $ids -contains $_.Id })

$watch = New-Object System.Windows.Threading.DispatcherTimer
$watch.Interval = [TimeSpan]::FromMilliseconds(200)
$watch.Add_Tick({
    $watch.Stop()
    $state = $script:ExecState
    if ($null -eq $state) { return }
    if (-not $state.Running -and $state.Done.IsEnabled) {
        Write-Host '=== ROW STATUSES ==='
        $i = 0
        foreach ($row in $script:ExecRows) {
            Write-Host ('  [' + $row.Tag.Text + '] ' + $row.Name.Text)
            $i++
        }
        Write-Host '=== RESULTS PANEL ==='
        foreach ($child in $state.Results.Children) {
            if ($child -is [System.Windows.Controls.TextBlock]) {
                Write-Host ('  ' + $child.Text)
            } elseif ($child -is [System.Windows.Controls.Border]) {
                Write-Host '  ----------'
            }
        }
        Write-Host ('=== LogPath: ' + $state.LogPath)
        $state.Window.Close()
    } else {
        $watch.Start()
    }
})
$watch.Start()

Invoke-ExecutionDialog -SelectedOptions $options -Folders @()
$script:MainWindow.Close()
Write-Host 'EXEC_DUMP_DONE'
