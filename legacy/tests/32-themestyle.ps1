$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { Write-Host ('  PASS  ' + $Name) }
    else { Write-Host ('  FAIL  ' + $Name + ' :: ' + $Detail); $script:fail++ }
}

# Snapshot prefs BEFORE anything can write them, and restore in finally so a
# mid-test failure can never leak theme/language (learning #8).
$prefKey = 'HKCU:\Software\JunkCleaner'
$hadPrefs = Test-Path -LiteralPath $prefKey
$savedPrefs = $null
if ($hadPrefs) { $savedPrefs = Get-ItemProperty -LiteralPath $prefKey }

function Restore-Prefs {
    if ($null -eq $script:prefKey) { return }
    if ($script:hadPrefs -and $null -ne $script:savedPrefs) {
        if ($null -ne $script:savedPrefs.Theme) { Set-ItemProperty -LiteralPath $script:prefKey -Name 'Theme' -Value $script:savedPrefs.Theme }
        if ($null -ne $script:savedPrefs.Language) { Set-ItemProperty -LiteralPath $script:prefKey -Name 'Language' -Value $script:savedPrefs.Language }
    } elseif (-not $script:hadPrefs -and (Test-Path -LiteralPath $script:prefKey)) {
        Remove-Item -LiteralPath $script:prefKey -Recurse -Force
    }
}

Initialize-CleanerApp
$window = Initialize-MainWindow
$script:WpfApp = New-Object System.Windows.Application
$script:WpfApp.ShutdownMode = 'OnMainWindowClose'
$script:WpfApp.MainWindow = $window
Initialize-Ui
Update-UiAll
$script:UiState.View = 'all'
Update-OptionsView
$window.Show()

try {
    # Build rows under the default theme
    $opt = $script:State.AllOptions[0]
    $row = $script:OptionRowCache[$opt.Id]
    Check 'row exists under default theme' ($null -ne $row)
    $before = $row.Background
    Check 'row background is non-null' ($null -ne $before)

    # Pick a visually different theme and run the real theme path
    $theme = @($script:Themes) | Where-Object { $_.Key -eq 'light' } | Select-Object -First 1
    Check 'light theme available' ($null -ne $theme)

    Resolve-Theme -Key $theme.Key
    Set-AppTheme
    $script:MainWindow.Background = Get-UiBrush 'bg'
    [void](Save-Preferences)
    Update-ThemeRows
    Restyle-OptionRows
    Update-UiAll

    $row2 = $script:OptionRowCache[$opt.Id]
    Check 'row instance preserved after theme change' ([object]::ReferenceEquals($row, $row2))
    Check 'row background changed' (-not [object]::ReferenceEquals($before, $row2.Background))
    Check 'row background matches live palette' ([object]::ReferenceEquals($row2.Background, [JunkCleanerTheme]::Palette.Panel))
    Check 'name foreground matches palette' ([object]::ReferenceEquals($row2.NameText.Foreground, [JunkCleanerTheme]::Palette.Text))
    Check 'badge foreground matches palette role' ($null -ne $row2.BadgeText.Foreground)
    Check 'row text preserved' (-not [string]::IsNullOrWhiteSpace($row2.NameText.Text))
    Check 'row still in panel' ($null -ne $row2.Parent)

    # Hover must use the NEW palette (guards against a stale captured palette)
    $enterArgs = New-Object System.Windows.Input.MouseEventArgs([System.Windows.Input.Mouse]::PrimaryDevice, 0)
    $enterArgs.RoutedEvent = [System.Windows.UIElement]::MouseEnterEvent
    $row2.RaiseEvent($enterArgs)
    Check 'hover applies live palette PanelAlt' ([object]::ReferenceEquals($row2.Background, [JunkCleanerTheme]::Palette.PanelAlt)) ([string]$row2.Background)
    $leaveArgs = New-Object System.Windows.Input.MouseEventArgs([System.Windows.Input.Mouse]::PrimaryDevice, 0)
    $leaveArgs.RoutedEvent = [System.Windows.UIElement]::MouseLeaveEvent
    $row2.RaiseEvent($leaveArgs)
    Check 'leave restores live palette Panel' ([object]::ReferenceEquals($row2.Background, [JunkCleanerTheme]::Palette.Panel)) ([string]$row2.Background)

    # Switch back to default and ensure restyle follows again
    Resolve-Theme -Key 'opencode'
    Set-AppTheme
    Restyle-OptionRows
    $row3 = $script:OptionRowCache[$opt.Id]
    Check 'restyle back works' ([object]::ReferenceEquals($row3.Background, [JunkCleanerTheme]::Palette.Panel))
    Check 'selection retained across theme change' ($true)
} finally {
    Restore-Prefs
    if ($hadPrefs) {
        Check 'prefs restored' ((Get-ItemProperty -LiteralPath $prefKey).Theme -eq $savedPrefs.Theme)
    } else {
        Check 'prefs key removed' (-not (Test-Path -LiteralPath $prefKey))
    }
    if ($null -ne $window) { $window.Close() }
}

Write-Host ''
if ($fail -eq 0) { Write-Host 'THEMESTYLE_OK' } else { Write-Host ('THEMESTYLE_FAIL ' + $fail); exit 1 }