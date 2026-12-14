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

$options = @($script:State.AllOptions)

Time-It 'prep: Get-OptionName x52' { foreach ($o in $options) { $null = Get-OptionName -Option $o } }
Time-It 'prep: Get-OptionDescription x52' { foreach ($o in $options) { $null = Get-OptionDescription -Option $o } }
Time-It 'prep: Get-SafetyText x52' { foreach ($o in $options) { $null = Get-SafetyText -Safety $o.Safety } }
Time-It 'prep: Get-OptionTargetLabel x52' { foreach ($o in $options) { $null = Get-OptionTargetLabel -Action $o.Action } }
Time-It 'prep: T lookup + string concat x52' { foreach ($o in $options) { $null = (T 'options_detail_target') + ': x' } }

$ids = New-Object 'string[]' $options.Count
$names = New-Object 'string[]' $options.Count
$descs = New-Object 'string[]' $options.Count
$safes = New-Object 'string[]' $options.Count
$badges = New-Object 'string[]' $options.Count
for ($i = 0; $i -lt $options.Count; $i++) {
    $ids[$i] = [string]$options[$i].Id
    $names[$i] = Get-OptionName -Option $options[$i]
    $descs[$i] = Get-OptionDescription -Option $options[$i]
    $safes[$i] = [string]$options[$i].Safety
    $badges[$i] = Get-SafetyText -Safety $options[$i].Safety
}
Time-It 'C# Build 52 rows' { $null = [JunkCleanerRowFactory]::Build($ids, $names, $descs, $safes, $badges, [JunkCleanerTheme]::Palette) }

$rows = [JunkCleanerRowFactory]::Build($ids, $names, $descs, $safes, $badges, [JunkCleanerTheme]::Palette)
$style = $script:MainWindow.Resources['OptionCheck']
Time-It 'PS attach style+handlers+tooltips x52' {
    for ($i = 0; $i -lt $rows.Length; $i++) {
        $row = $rows[$i]
        $row.Check.Style = $style
        $row.ToolTip = 'x: y'
        $row.Check.IsChecked = $false
        $row.Check.Add_Checked({ param($sender, $eventArgs) })
        $row.Check.Add_Unchecked({ param($sender, $eventArgs) })
    }
}

$window.Close()