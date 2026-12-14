# ============================================================================
# APPLICATION BOOTSTRAP & ENTRY POINT
# ============================================================================

$script:AppVersion = 'v3.0'
$script:IsAdmin = $false
$script:Theme = $null
$script:PaletteCache = $null
$script:ThemeEngineReady = $false
$script:LogFilePath = $null

function Initialize-CleanerApp {
    $script:IsAdmin = Test-IsAdministrator
    Load-Preferences

    $script:State = New-CleanerState
    $script:State.Catalog = @(Get-CleanerCatalog)

    $allOptions = New-Object System.Collections.Generic.List[object]
    $ids = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($category in $script:State.Catalog) {
        foreach ($option in $category.Options) {
            if (-not $ids.Add($option.Id)) {
                throw (T 'catalog_duplicate_fmt' $option.Id)
            }
            $allOptions.Add($option)
        }
    }
    $script:State.AllOptions = $allOptions.ToArray()
    if ($script:State.AllOptions.Count -ne 52) {
        throw (T 'catalog_error_fmt' $script:State.AllOptions.Count)
    }
}

function Initialize-MainWindow {
    Set-AppTheme
    $window = [System.Windows.Markup.XamlReader]::Parse($script:MainXaml)
    $script:MainWindow = $window
    Attach-UiTheme -Window $window
    $window.Background = Get-UiBrush 'bg'
    $window.Icon = $null
    return $window
}

function Show-AppStartupError {
    param([string]$Message)
    try {
        [void][System.Windows.MessageBox]::Show(
            $Message,
            (T 'app_start_error_title'),
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Error)
    } catch {
        Write-Error $Message
    }
}

function Invoke-JunkCleaner {
    try {
        Initialize-CleanerApp
        $window = Initialize-MainWindow
        $script:WpfApp = New-Object System.Windows.Application
        $script:WpfApp.ShutdownMode = 'OnMainWindowClose'
        $script:WpfApp.MainWindow = $window
        $script:WpfApp.Add_DispatcherUnhandledException({
            param($sender, $eventArgs)
            $eventArgs.Handled = $true
            Show-AppStartupError -Message ((T 'app_crashed_message') + "`n`n" + $eventArgs.Exception.Message)
        })

        Initialize-Ui
        Update-UiAll
        $script:UiState.View = 'all'
        Update-SidebarState

        [void]$script:WpfApp.Run($window)
    } catch {
        Show-AppStartupError -Message ((T 'app_crashed_message') + "`n`n" + $_.Exception.Message)
        throw
    }
}

if (-not $script:LibraryMode) {
    Invoke-JunkCleaner
}
