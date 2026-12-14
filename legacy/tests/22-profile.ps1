$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

function Time-It([string]$Name, [scriptblock]$Block) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $Block
    $sw.Stop()
    Write-Host ('{0,-34} {1,8:N0} ms' -f $Name, $sw.Elapsed.TotalMilliseconds)
}

Time-It 'Initialize-CleanerApp' { Initialize-CleanerApp }
$window = $null
Time-It 'Initialize-MainWindow' { $script:MainWindow = Initialize-MainWindow }
Time-It 'New Application' {
    $script:WpfApp = New-Object System.Windows.Application
    $script:WpfApp.ShutdownMode = 'OnMainWindowClose'
    $script:WpfApp.MainWindow = $script:MainWindow
}
Time-It 'Initialize-Ui' { Initialize-Ui }
Time-It 'Update-UiTexts' { Update-UiTexts }
Time-It 'Build-Sidebar' { Build-Sidebar }
Time-It 'Update-SidebarState' { Update-SidebarState }
Time-It 'Update-OptionsView (52 rows)' { Update-OptionsView }
Time-It 'Update-Header' { Update-Header }
Time-It 'Update-Footer' { Update-Footer }
Time-It 'Update-OptionsView again' { Update-OptionsView }

# brush cost
Time-It '2000x Get-UiBrush' { for ($i = 0; $i -lt 2000; $i++) { $null = Get-UiBrush 'text' } }
Time-It '2000x New-Object TextBlock' { for ($i = 0; $i -lt 2000; $i++) { $null = New-Object System.Windows.Controls.TextBlock } }
Time-It '2000x resource lookup' { for ($i = 0; $i -lt 2000; $i++) { $null = $script:MainWindow.Resources['OptionCheck'] } }
Time-It '2000x [JunkCleanerTheme]::Brush' { for ($i = 0; $i -lt 2000; $i++) { $null = [JunkCleanerTheme]::Brush('Text') } }

$script:MainWindow.Close()
