$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

function Time-It([string]$Name, [scriptblock]$Block, [int]$Times = 1) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    for ($i = 0; $i -lt $Times; $i++) { & $Block }
    $sw.Stop()
    Write-Host ('{0,-52} {1,9:N1} ms' -f $Name, $sw.Elapsed.TotalMilliseconds)
}

Initialize-CleanerApp
$script:MainWindow = Initialize-MainWindow
$script:WpfApp = New-Object System.Windows.Application
$script:WpfApp.ShutdownMode = 'OnMainWindowClose'
$script:WpfApp.MainWindow = $script:MainWindow
Initialize-Ui

$entries = @()
foreach ($cat in $script:State.Catalog) { foreach ($o in $cat.Options) { $entries += [pscustomobject]@{ Option = $o; Category = $cat } } }
Write-Host ('entries: ' + $entries.Count)

# warm-up (loads templates)
$null = New-OptionRow -Entry $entries[0] -ShowCategory $true
$null = New-OptionRow -Entry $entries[0] -ShowCategory $true

Time-It '52 x New-OptionRow (current)' { foreach ($e in $entries) { $null = New-OptionRow -Entry $e -ShowCategory $true } }

# Variant: no checkbox handlers, no mouse handlers
function New-OptionRowFast {
    param([object]$Entry, [bool]$ShowCategory)
    $option = $Entry.Option
    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = 8
    $border.BorderThickness = 1
    $border.Padding = '12,10'
    $border.Margin = '0,0,0,6'
    $border.Background = Get-UiBrush 'panel'
    $border.BorderBrush = Get-UiBrush 'border'
    $grid = New-Object System.Windows.Controls.Grid
    $c1 = New-Object System.Windows.Controls.ColumnDefinition
    $c1.Width = [System.Windows.GridLength]::Auto
    $c2 = New-Object System.Windows.Controls.ColumnDefinition
    $c2.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $c3 = New-Object System.Windows.Controls.ColumnDefinition
    $c3.Width = [System.Windows.GridLength]::Auto
    [void]$grid.ColumnDefinitions.Add($c1)
    [void]$grid.ColumnDefinitions.Add($c2)
    [void]$grid.ColumnDefinitions.Add($c3)
    $check = New-Object System.Windows.Controls.CheckBox
    $check.Style = $script:MainWindow.Resources['OptionCheck']
    [void]$grid.Children.Add($check)
    $stack = New-Object System.Windows.Controls.StackPanel
    $name = New-Object System.Windows.Controls.TextBlock
    $name.Text = Get-OptionName -Option $option
    [void]$stack.Children.Add($name)
    $desc = New-Object System.Windows.Controls.TextBlock
    $desc.Text = Get-OptionDescription -Option $option
    [void]$stack.Children.Add($desc)
    [System.Windows.Controls.Grid]::SetColumn($stack, 1)
    [void]$grid.Children.Add($stack)
    $badge = New-Object System.Windows.Controls.Border
    $badgeText = New-Object System.Windows.Controls.TextBlock
    $badge.Child = $badgeText
    [System.Windows.Controls.Grid]::SetColumn($badge, 2)
    [void]$grid.Children.Add($badge)
    $border.Child = $grid
    return $border
}
$null = New-OptionRowFast -Entry $entries[0] -ShowCategory $true
Time-It '52 x New-OptionRow minimal (no styles/handlers)' { foreach ($e in $entries) { $null = New-OptionRowFast -Entry $e -ShowCategory $true } }

# Isolate: just handler registration cost for 52 rows
Time-It '52 x (CheckBox + 2 handlers)' {
    foreach ($e in $entries) {
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.Add_Checked({ param($sender, $eventArgs) $null = $sender.Tag })
        $cb.Add_Unchecked({ param($sender, $eventArgs) $null = $sender.Tag })
    }
}
Time-It '52 x (Border + 2 mouse handlers)' {
    foreach ($e in $entries) {
        $b = New-Object System.Windows.Controls.Border
        $b.Add_MouseEnter({ param($sender, $eventArgs) $null = $sender.Tag })
        $b.Add_MouseLeave({ param($sender, $eventArgs) $null = $sender.Tag })
    }
}
Time-It '52 x border.Add_MouseLeftButtonUp' {
    foreach ($e in $entries) {
        $b = New-Object System.Windows.Controls.Border
        $b.Add_MouseLeftButtonUp({ param($sender, $eventArgs) $null = $sender.Tag })
    }
}
Time-It '52 x Set-UiBinding (Background)' {
    $entries2 = $entries
    foreach ($e in $entries2) {
        $b = New-Object System.Windows.Controls.Border
        Set-UiBinding -Element $b -Property ([System.Windows.Controls.Border]::BackgroundProperty) -Path 'Panel'
    }
}
Time-It '52 x Get-UiBrush x8' {
    foreach ($e in $entries) {
        $null = Get-UiBrush 'panel'; $null = Get-UiBrush 'border'; $null = Get-UiBrush 'panelAlt'
        $null = Get-UiBrush 'text'; $null = Get-UiBrush 'muted'; $null = Get-UiBrush 'dim'
        $null = Get-UiBrush 'accent'; $null = Get-UiBrush 'danger'
    }
}

$script:MainWindow.Close()