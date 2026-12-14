$ErrorActionPreference = 'Stop'
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { Write-Host ('  PASS  ' + $Name) }
    else { Write-Host ('  FAIL  ' + $Name + ' :: ' + $Detail); $script:fail++ }
}

Initialize-CleanerApp
$window = Initialize-MainWindow
$script:WpfApp = New-Object System.Windows.Application
$script:WpfApp.ShutdownMode = 'OnMainWindowClose'
$script:WpfApp.MainWindow = $window
Initialize-Ui
Update-UiAll
$window.Show()

$panel = $script:Ui.OptionsPanel
$total = $script:State.AllOptions.Count
Write-Host ('total options: ' + $total)

# --- 1. All view ---
$script:UiState.View = 'all'
$script:UiState.CategoryId = ''
$script:UiState.Search = ''
Update-OptionsView
$rowControls = @($panel.Children | Where-Object { $_ -is [JunkCleanerOptionRow] })
Check 'all view row count' ($rowControls.Count -eq $total) ('got ' + $rowControls.Count)
Check 'cache populated' ($script:OptionRowCache.Count -eq $total) ('got ' + $script:OptionRowCache.Count)
Check 'OptionRows populated' ($script:OptionRows.Count -eq $total) ('got ' + $script:OptionRows.Count)

$firstRow = $script:OptionRowCache[$script:State.AllOptions[0].Id]
Check 'row text not empty' (-not [string]::IsNullOrWhiteSpace($firstRow.NameText.Text)) $firstRow.NameText.Text
Check 'badge text set' (-not [string]::IsNullOrWhiteSpace($firstRow.BadgeText.Text)) $firstRow.BadgeText.Text
Check 'category collapsed in all view' ($firstRow.Category.Visibility -eq 'Collapsed') ([string]$firstRow.Category.Visibility)

# --- 2. Category view reuses rows ---
$cat = $script:State.Catalog[0]
$script:UiState.View = 'category'
$script:UiState.CategoryId = $cat.Id
Update-OptionsView
$catRows = @($panel.Children | Where-Object { $_ -is [JunkCleanerOptionRow] })
Check 'category row count' ($catRows.Count -eq $cat.Options.Count) ('got ' + $catRows.Count)
$sameInstance = $true
foreach ($r in $catRows) { if (-not [object]::ReferenceEquals($r, $script:OptionRowCache[$r.Tag])) { $sameInstance = $false } }
Check 'category reuses cached instances' $sameInstance
Check 'category headers present' (@($panel.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] }).Count -eq 0) 'category view should have no group headers'

# --- 3. Search view shows category label ---
$needle = [string]$script:State.AllOptions[0].Name
$script:UiState.View = 'search'
$script:UiState.Search = 'temp'
Update-OptionsView
$searchRows = @($panel.Children | Where-Object { $_ -is [JunkCleanerOptionRow] })
Check 'search returned rows' ($searchRows.Count -gt 0) ('got ' + $searchRows.Count)
$anyVisible = $false
foreach ($r in $searchRows) { if ($r.Category.Visibility -eq 'Visible' -and $r.Category.Text -ne '') { $anyVisible = $true } }
Check 'search shows category label' $anyVisible

# --- 4. Back to all view: no leftovers, no duplicate parents ---
$script:UiState.View = 'all'
$script:UiState.Search = ''
Update-OptionsView
$allRows2 = @($panel.Children | Where-Object { $_ -is [JunkCleanerOptionRow] })
Check 'all view restores full count' ($allRows2.Count -eq $total) ('got ' + $allRows2.Count)
$dup = $false
foreach ($r in $allRows2) { if ($r.Category.Visibility -ne 'Collapsed') { $dup = $true } }
Check 'category labels collapsed again' (-not $dup)
$headers = @($panel.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] })
Check 'group headers back in all view' ($headers.Count -gt 0) ('got ' + $headers.Count)

# --- 5. Checkbox toggling updates state ---
$targetOption = $script:State.AllOptions[2]
$script:State.Selected.Clear()
$row = $script:OptionRowCache[$targetOption.Id]
$row.Check.IsChecked = $true
Check 'toggle adds to selection' $script:State.Selected.Contains($targetOption.Id)
$row.Check.IsChecked = $false
Check 'untoggle removes from selection' (-not $script:State.Selected.Contains($targetOption.Id))

# --- 6. Row click (border) toggles checkbox ---
$row2 = $script:OptionRowCache[$script:State.AllOptions[3].Id]
$row2.Check.IsChecked = $false
$mouseArgs = New-Object System.Windows.Input.MouseButtonEventArgs([System.Windows.Input.Mouse]::PrimaryDevice, 0, [System.Windows.Input.MouseButton]::Left)
$mouseArgs.RoutedEvent = [System.Windows.UIElement]::MouseLeftButtonUpEvent
$row2.RaiseEvent($mouseArgs)
Check 'border click toggles on' ([bool]$row2.Check.IsChecked)

# --- 7. Selection state persists across view switches ---
$keepId = $script:State.AllOptions[5].Id
$row5 = $script:OptionRowCache[$keepId]
$row5.Check.IsChecked = $true
$script:UiState.View = 'category'; $script:UiState.CategoryId = $script:State.Catalog[0].Id
Update-OptionsView
$script:UiState.View = 'all'; $script:UiState.CategoryId = ''
Update-OptionsView
Check 'selection survives view switch' ([bool]$script:OptionRowCache[$keepId].Check.IsChecked)
Check 'selection tracked in state' $script:State.Selected.Contains($keepId)

# --- 8. Theme restyle keeps content and updates brushes ---
$oldBg = $script:OptionRowCache[$keepId].Background
$themes = @($script:Themes)
$other = $themes | Where-Object { $_.Key -ne $script:Theme.Key } | Select-Object -First 1
if ($null -ne $other) {
    Resolve-Theme -Key $other.Key
    Set-AppTheme
    Restyle-OptionRows
    $newBg = $script:OptionRowCache[$keepId].Background
    Check 'theme restyle changes brush' (-not [object]::ReferenceEquals($oldBg, $newBg))
    Check 'theme restyle keeps row text' (-not [string]::IsNullOrWhiteSpace($script:OptionRowCache[$keepId].NameText.Text))
}
Resolve-Theme -Key 'dark'
Set-AppTheme
Restyle-OptionRows

# --- 9. Language change rebuilds row text ---
$script:Lang = 'en'
Update-UiTexts
$script:OptionRowCache = @{}
$script:OptionCacheLang = ''
Update-OptionsView
$enRow = $script:OptionRowCache[$script:State.AllOptions[0].Id]
Check 'language rebuild produces rows' ($null -ne $enRow)
Check 'language rebuild has text' (-not [string]::IsNullOrWhiteSpace($enRow.NameText.Text))
$idName = Get-OptionName -Option $script:State.AllOptions[0]
$script:Lang = 'id'
Update-UiTexts
$script:OptionRowCache = @{}
$script:OptionCacheLang = ''
Update-OptionsView
$idRow = $script:OptionRowCache[$script:State.AllOptions[0].Id]
Check 'id row text restored' (-not [string]::IsNullOrWhiteSpace($idRow.NameText.Text))

# --- 10. Sidebar/nav integrity after repeated view switches ---
for ($i = 0; $i -lt 5; $i++) {
    $script:UiState.View = 'all'; Update-OptionsView
    $script:UiState.View = 'category'; $script:UiState.CategoryId = $script:State.Catalog[1].Id; Update-OptionsView
}
$script:UiState.View = 'all'; $script:UiState.CategoryId = ''
Update-OptionsView
$finalRows = @($panel.Children | Where-Object { $_ -is [JunkCleanerOptionRow] })
Check 'repeated switches keep count' ($finalRows.Count -eq $total) ('got ' + $finalRows.Count)
$unique = (@($finalRows | ForEach-Object { $_.Tag } | Sort-Object -Unique)).Count
Check 'no duplicate rows in panel' ($unique -eq $total) ('unique ' + $unique)

$window.Close()
Write-Host ''
if ($fail -eq 0) { Write-Host 'ROWCACHE_OK' } else { Write-Host ('ROWCACHE_FAIL ' + $fail); exit 1 }