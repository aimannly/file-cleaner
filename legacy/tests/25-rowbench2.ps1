$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

function Time-It([string]$Name, [scriptblock]$Block) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $Block
    $sw.Stop()
    Write-Host ('{0,-46} {1,9:N1} ms' -f $Name, $sw.Elapsed.TotalMilliseconds)
}

Initialize-CleanerApp
$script:MainWindow = Initialize-MainWindow
$script:WpfApp = New-Object System.Windows.Application
$script:WpfApp.ShutdownMode = 'OnMainWindowClose'
$script:WpfApp.MainWindow = $script:MainWindow
Initialize-Ui

$opts = $script:State.AllOptions
$null = New-OptionRow -Option $opts[0]   # warm template

Time-It 'New-OptionRow x 1 (warm)' { $null = New-OptionRow -Option $opts[1] }
Time-It 'New-OptionRow x 10' { 0..9 | ForEach-Object { $null = New-OptionRow -Option $opts[$_] } }
Time-It 'New-OptionRow x 52' { foreach ($o in $opts) { $null = New-OptionRow -Option $o } }
Time-It 'Add 52 rows to a panel (measure/layout)' {
    $sp = New-Object System.Windows.Controls.StackPanel
    $rows = foreach ($o in $opts) { New-OptionRow -Option $o }
    foreach ($r in $rows) { [void]$sp.Children.Add($r.Border) }
    $sp.Measure((New-Object System.Windows.Size(900, 4000)))
    $sp.Arrange((New-Object System.Windows.Rect(0, 0, 900, 4000)))
}

# Cost of just the checkbox style instantiation
$style = $script:MainWindow.Resources['OptionCheck']
Time-It '52 CheckBox with OptionCheck style (no panel)' {
    foreach ($o in $opts) {
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.Style = $style
    }
}

$script:MainWindow.Close()