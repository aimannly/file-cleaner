$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

function Time-It([string]$Name, [scriptblock]$Block) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $Block
    $sw.Stop()
    Write-Host ('{0,-44} {1,8:N0} ms' -f $Name, $sw.Elapsed.TotalMilliseconds)
}

Initialize-CleanerApp
$window = Initialize-MainWindow
$script:WpfApp = New-Object System.Windows.Application
$script:WpfApp.ShutdownMode = 'OnMainWindowClose'
$script:WpfApp.MainWindow = $window
Initialize-Ui
Update-UiTexts
$window.Show()

Time-It 'Ensure-OptionRowCache (52 native rows)' { Ensure-OptionRowCache }
$script:OptionRowCache = @{}
$script:OptionCacheLang = ''
Time-It 'Ensure-OptionRowCache (cold again)' { Ensure-OptionRowCache }

$panel = $script:Ui.OptionsPanel
$entries = @(Get-ViewEntries)
$rows = @($entries | ForEach-Object { $script:OptionRowCache[$_.Option.Id] })
Time-It 'add 52 rows to panel' {
    $panel.Children.Clear()
    foreach ($r in $rows) { [void]$panel.Children.Add($r) }
}
Time-It 'toggle visibility on 52 rows' {
    foreach ($r in $rows) { $r.Category.Visibility = 'Collapsed' }
}
Time-It 'set IsChecked on 52 rows' {
    foreach ($r in $rows) { $r.Check.IsChecked = $false }
}
Time-It 'Update-OptionsView (warm cache)' { Update-OptionsView }
Time-It 'Update-OptionsView (again)' { Update-OptionsView }

$window.Close()