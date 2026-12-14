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

function Invoke-WithAutoClose {
    param([scriptblock]$Open, [int]$DelayMs = 700, [scriptblock]$AfterOpen = $null)
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds($DelayMs)
    $timer.Add_Tick({
        param($sender, $eventArgs)
        $sender.Stop()
        $top = $null
        foreach ($w in $script:WpfApp.Windows) {
            if ($w -ne $script:MainWindow -and $w.IsVisible) { $top = $w; break }
        }
        if ($null -ne $top) {
            if ($null -ne $script:AfterOpenHook) { & $script:AfterOpenHook $top }
            Write-Output ('AUTOCLOSE ' + $top.Title)
            $top.Close()
        }
    })
    $timer.Start()
    & $Open
}

$script:AfterOpenHook = $null

Write-Output '--- preset dialog ---'
Invoke-WithAutoClose -Open { Show-PresetDialog } -DelayMs 500

Write-Output '--- theme dialog ---'
Invoke-WithAutoClose -Open { Show-ThemeDialog } -DelayMs 500

Write-Output '--- language dialog ---'
Invoke-WithAutoClose -Open { Show-LanguageDialog } -DelayMs 500

Write-Output '--- settings dialog ---'
Invoke-WithAutoClose -Open { Show-SettingsDialog } -DelayMs 500

Write-Output '--- custom folder dialog ---'
Invoke-WithAutoClose -Open { Show-AddCustomFolderDialog } -DelayMs 500

Write-Output '--- info dialog ---'
Invoke-WithAutoClose -Open { Show-UiInfo -Title 'TEST' -Message 'hello' } -DelayMs 400

Write-Output '--- confirm dialog ---'
Invoke-WithAutoClose -Open { Show-UiConfirm -Title 'TEST' -Message 'confirm?' -AckText 'ack' } -DelayMs 400

Write-Output '--- risky consent ---'
$risky = @(Get-SafeOptions | Select-Object -First 2)
$risky[0].Safety = 'Lanjutan'
Invoke-WithAutoClose -Open { Show-RiskyConsent -Risky $risky } -DelayMs 500

Write-Output '--- run summary (dry) ---'
Apply-Preset -Key 'daily' | Out-Null
Invoke-WithAutoClose -Open { Show-RunSummary } -DelayMs 500

$script:MainWindow.Close()
Write-Output 'DIALOGS_OK'
