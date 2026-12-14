$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$sandbox = 'D:\project\file cleaner\.testout\sandbox'
if (Test-Path -LiteralPath $sandbox) { Remove-Item -LiteralPath $sandbox -Recurse -Force }
New-Item -ItemType Directory -Path $sandbox -Force | Out-Null
1..5 | ForEach-Object {
    Set-Content -LiteralPath (Join-Path $sandbox ("junk{0}.tmp" -f $_)) -Value ('x' * 2048) -Encoding UTF8
}
New-Item -ItemType Directory -Path (Join-Path $sandbox 'sub') -Force | Out-Null
Set-Content -LiteralPath (Join-Path $sandbox 'sub\nested.log') -Value 'nested' -Encoding UTF8
Write-Host ('Sandbox files before: ' + @(Get-ChildItem -LiteralPath $sandbox -Recurse -File).Count)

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
$script:State.RestorePoint = $false
$script:State.Logging = $true
$script:State.LogDirectory = 'D:\project\file cleaner\.testout'

$watch = New-Object System.Windows.Threading.DispatcherTimer
$watch.Interval = [TimeSpan]::FromMilliseconds(200)
$watch.Add_Tick({
    $watch.Stop()
    $state = $script:ExecState
    if ($null -eq $state) { return }
    if (-not $state.Running -and $state.Done.IsEnabled) {
        Write-Host '=== ROWS ==='
        foreach ($row in $script:ExecRows) { Write-Host ('  [' + $row.Tag.Text + '] ' + $row.Name.Text) }
        Write-Host '=== RESULTS ==='
        foreach ($child in $state.Results.Children) {
            if ($child -is [System.Windows.Controls.TextBlock]) { Write-Host ('  ' + $child.Text) }
            elseif ($child -is [System.Windows.Controls.Border]) { Write-Host '  ----------' }
        }
        Write-Host ('LogPath=' + $state.LogPath)
        $state.Window.Close()
    } else { $watch.Start() }
})
$watch.Start()

Invoke-ExecutionDialog -SelectedOptions @() -Folders @($sandbox)
$script:MainWindow.Close()

Write-Host ('Sandbox files after: ' + @(Get-ChildItem -LiteralPath $sandbox -Recurse -File).Count)
Write-Host ('Sandbox dir exists: ' + (Test-Path -LiteralPath $sandbox))
if (Test-Path -LiteralPath $sandbox) { Remove-Item -LiteralPath $sandbox -Recurse -Force }
Write-Host 'ACTIVE_TEST_DONE'
