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

Write-Output 'INIT_OK'
Write-Output ('OptionsPanel children: ' + $script:Ui.OptionsPanel.Children.Count)
Write-Output ('NavItems: ' + $script:NavItems.Count)
Write-Output ('OptionRows: ' + $script:OptionRows.Count)
Write-Output ('ViewTitle: ' + $script:Ui.ViewTitle.Text)
Write-Output ('SelectionText: ' + $script:Ui.SelectionText.Text)
Write-Output ('RunButton: ' + $script:Ui.RunButton.Content)

# switch to a category
Set-UiViewFromNav -Key 'cat-3'
Write-Output ('CAT3 title: ' + $script:Ui.ViewTitle.Text + ' rows=' + $script:OptionRows.Count)

# search
$script:SuppressSearch = $false
$script:Ui.SearchBox.Text = 'chrome'
Invoke-SearchUpdate
Write-Output ('SEARCH title: ' + $script:Ui.ViewTitle.Text + ' rows=' + $script:OptionRows.Count)
Clear-UiSearch
Invoke-SearchUpdate

# selection via preset
Apply-Preset -Key 'daily' | Out-Null
Update-OptionsView
Update-AfterSelectionChange
Write-Output ('After preset: selected=' + $script:State.Selected.Count + ' header=' + $script:Ui.SelectedBadgeText.Text)

# toggle dry-run off then on (dialog would block) - test state function directly
$script:State.DryRun = $false
Update-Footer
Write-Output ('RunButton active: ' + $script:Ui.RunButton.Content)
$script:State.DryRun = $true
Update-Footer

# theme switch
Resolve-Theme -Key 'nord'
Set-AppTheme
$script:MainWindow.Background = Get-UiBrush 'bg'
Update-UiAll
Write-Output ('Theme btn: ' + $script:Ui.ThemeButton.Content + ' bg=' + $script:MainWindow.Background)
Resolve-Theme -Key 'opencode'
Set-AppTheme
$script:MainWindow.Background = Get-UiBrush 'bg'
Update-UiAll

# language switch
$script:Lang = 'en'
Update-UiAll
Write-Output ('EN sidebar: ' + $script:Ui.CustomNavText.Text + ' / ' + $script:Ui.ViewTitle.Text)
$script:Lang = 'id'
Update-UiAll

# dialog smoke tests (auto-close)
$script:AutoClose = $true
function Start-AutoClose([object]$dialog, [int]$ms) {
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds($ms)
    $timer.Add_Tick({ $timer.Stop(); $dialog.Close() })
    $timer.Start()
}

$w = $window
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(600)
$timer.Add_Tick({
    $timer.Stop()
    Write-Output 'CLOSING'
    $script:MainWindow.Close()
})
$timer.Start()
[void]$script:WpfApp.Run($window)
Write-Output 'GUI_SMOKE_OK'
