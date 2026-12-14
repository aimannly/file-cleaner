param([ValidateSet('continue', 'stop')][string]$Mode = 'stop')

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

$script:State.DryRun = $false
$script:State.RestorePoint = $true
$script:State.Logging = $false

# Force the restore job to report a failure (no system change).
$script:RestoreJobCode = @'
param($Config)
$Config.Queue.Enqueue([pscustomobject]@{ Kind = 'restore'; Ok = $false; Message = 'SIMULATED RESTORE FAILURE' })
'@

function Find-Node {
    param([object]$Root, [type]$Type)
    $q = New-Object System.Collections.Queue
    $q.Enqueue($Root)
    while ($q.Count -gt 0) {
        $n = $q.Dequeue()
        if ($null -eq $n) { continue }
        if ($n -is $Type) { return $n }
        if ($n -is [System.Windows.Controls.Panel]) { foreach ($c in $n.Children) { $q.Enqueue($c) } }
        elseif ($n -is [System.Windows.Controls.Border]) { if ($null -ne $n.Child) { $q.Enqueue($n.Child) } }
        elseif ($n -is [System.Windows.Controls.ContentControl]) { if ($n.Content -is [System.Windows.DependencyObject]) { $q.Enqueue($n.Content) } }
        elseif ($n -is [System.Windows.Controls.Decorator]) { if ($null -ne $n.Child) { $q.Enqueue($n.Child) } }
        elseif ($n -is [System.Windows.Media.Visual]) {
            $count = [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($n)
            for ($i = 0; $i -lt $count; $i++) { $q.Enqueue([System.Windows.Media.VisualTreeHelper]::GetChild($n, $i)) }
        }
    }
    return $null
}

$dialogTimer = New-Object System.Windows.Threading.DispatcherTimer
$dialogTimer.Interval = [TimeSpan]::FromMilliseconds(400)
$dialogTimer.Add_Tick({
    foreach ($w in $script:WpfApp.Windows) {
        if ($w -eq $script:MainWindow -or $w -eq $script:ExecState.Window -or -not $w.IsVisible) { continue }
        $ack = Find-Node -Root $w.Content -Type ([System.Windows.Controls.CheckBox])
        if ($null -ne $ack) { Write-Host '  [dialog] ack checked'; $ack.IsChecked = $true }
        if ($script:RestoreContinue) {
            $btn = $null
            foreach ($c in (Find-Node -Root $w.Content -Type ([System.Windows.Controls.Button]))) { $btn = $c }
            # find the default/enabled primary button in the footer
            $ok = $null
            $q = New-Object System.Collections.Queue
            $q.Enqueue($w.Content)
            while ($q.Count -gt 0) {
                $n = $q.Dequeue()
                if ($n -is [System.Windows.Controls.Button] -and $n.IsDefault) { $ok = $n; break }
                if ($n -is [System.Windows.Controls.Panel]) { foreach ($c in $n.Children) { $q.Enqueue($c) } }
                elseif ($n -is [System.Windows.Controls.Border]) { if ($null -ne $n.Child) { $q.Enqueue($n.Child) } }
                elseif ($n -is [System.Windows.Controls.ContentControl]) { if ($n.Content -is [System.Windows.DependencyObject]) { $q.Enqueue($n.Content) } }
            }
            if ($null -ne $ok -and $ok.IsEnabled) {
                Write-Host '  [dialog] clicking primary'
                $ok.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Button]::ClickEvent)))
            } else {
                Write-Host '  [dialog] primary not enabled yet'
            }
        } else {
            Write-Host '  [dialog] closing (stop)'
            $w.Close()
        }
        break
    }
})
$script:RestoreContinue = ($Mode -eq 'continue')
$dialogTimer.Start()

$watch = New-Object System.Windows.Threading.DispatcherTimer
$watch.Interval = [TimeSpan]::FromMilliseconds(250)
$watch.Add_Tick({
    $state = $script:ExecState
    if ($null -eq $state) { return }
    if (-not $state.Running -and $state.Done.IsEnabled) {
        $watch.Stop()
        Write-Host ('  HeadTitle: ' + $state.HeadTitle.Text)
        Write-Host ('  HeadSubtitle: ' + $state.HeadSubtitle.Text)
        Write-Host ('  AllDone: ' + (-not $state.Running))
        $state.Window.Close()
    }
})
$watch.Start()

Write-Host ('=== MODE: ' + $Mode + ' ===')
$ids = @('flush_dns')
$options = @($script:State.AllOptions | Where-Object { $ids -contains $_.Id })
Invoke-ExecutionDialog -SelectedOptions $options -Folders @()
$dialogTimer.Stop()
$watch.Stop()
$script:MainWindow.Close()
Write-Host 'RESTORE_SCENARIO_DONE'