$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

function Time-It([string]$Name, [scriptblock]$Block) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $Block
    $sw.Stop()
    Write-Host ('{0,-40} {1,10:N1} ms' -f $Name, $sw.Elapsed.TotalMilliseconds)
}

Initialize-CleanerApp
$script:MainWindow = Initialize-MainWindow
$script:WpfApp = New-Object System.Windows.Application
$script:WpfApp.ShutdownMode = 'OnMainWindowClose'
$script:WpfApp.MainWindow = $script:MainWindow
Initialize-Ui

$n = 100
Time-It "$n x New-Object Border" { for ($i=0;$i -lt $n;$i++) { $null = New-Object System.Windows.Controls.Border } }
Time-It "$n x New-Object Grid" { for ($i=0;$i -lt $n;$i++) { $null = New-Object System.Windows.Controls.Grid } }
Time-It "$n x New GridLength star" { for ($i=0;$i -lt $n;$i++) { $null = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star) } }
Time-It "$n x New ColumnDefinition+set width" { for ($i=0;$i -lt $n;$i++) { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = [System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star) } }
Time-It "$n x New-Object CheckBox" { for ($i=0;$i -lt $n;$i++) { $null = New-Object System.Windows.Controls.CheckBox } }
Time-It "$n x check.Add_Checked" {
    for ($i=0;$i -lt $n;$i++) {
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.Add_Checked({ param($sender,$eventArgs) $null = $sender })
    }
}
Time-It "$n x check.Add_Unchecked" {
    for ($i=0;$i -lt $n;$i++) {
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.Add_Unchecked({ param($sender,$eventArgs) $null = $sender })
    }
}
Time-It "$n x TextBlock.Add_MouseEnter" {
    for ($i=0;$i -lt $n;$i++) {
        $b = New-Object System.Windows.Controls.Border
        $b.Add_MouseEnter({ param($sender,$eventArgs) $null = $sender })
    }
}
Time-It "$n x set .Style" { $s = $script:MainWindow.Resources['OptionCheck']; for ($i=0;$i -lt $n;$i++) { $c = New-Object System.Windows.Controls.CheckBox; $c.Style = $s } }
Time-It "$n x set .ToolTip string" { for ($i=0;$i -lt $n;$i++) { $b = New-Object System.Windows.Controls.Border; $b.ToolTip = 'target: x' } }
Time-It "$n x set .Foreground brush" { $br = Get-UiBrush 'text'; for ($i=0;$i -lt $n;$i++) { $t = New-Object System.Windows.Controls.TextBlock; $t.Foreground = $br } }
Time-It "$n x Get-CategoryTitle" { for ($i=0;$i -lt $n;$i++) { $null = Get-CategoryTitle -Category $script:State.Catalog[0] } }
Time-It "$n x Get-OptionName" { for ($i=0;$i -lt $n;$i++) { $null = Get-OptionName -Option $script:State.AllOptions[0] } }
Time-It "$n x T lookup" { for ($i=0;$i -lt $n;$i++) { $null = T 'header_dry' } }
Time-It "$n x Get-UiBrush" { for ($i=0;$i -lt $n;$i++) { $null = Get-UiBrush 'text' } }
Time-It "$n x VisualTree add child" {
    $p = New-Object System.Windows.Controls.StackPanel
    for ($i=0;$i -lt $n;$i++) { $p.Children.Add((New-Object System.Windows.Controls.TextBlock)) | Out-Null }
}

$script:MainWindow.Close()