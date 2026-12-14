# ============================================================================
# MAIN WINDOW UI
# ============================================================================

$script:SearchTimer = $null
$script:SuppressSearch = $false
$script:ThemeRows = @()
$script:VisibleOptionCount = 0
$script:UiInitialized = $false

function Initialize-Ui {
    $controlNames = @(
        'AppTitle', 'AppTagline',
        'DryBadge', 'DryBadgeText', 'AdminBadge', 'AdminBadgeText',
        'SelectedBadge', 'SelectedBadgeText', 'RiskBadge', 'RiskBadgeText',
        'ElevateButton', 'TitleSeparator', 'MinButton', 'MaxButton', 'CloseButton',
        'SidebarTitle', 'CategoryList', 'SidebarOtherTitle',
        'CustomNav', 'CustomNavText', 'CustomNavCount',
        'SearchPlaceholder', 'SearchBox', 'PresetButton', 'SelectAllButton', 'SelectNoneButton', 'ToastText',
        'ViewTitle', 'ViewSubtitle', 'ViewCount', 'AddFolderButton',
        'OptionsScroll', 'OptionsPanel',
        'DryToggle', 'DryLabel', 'DryValue',
        'RestoreToggle', 'RestoreLabel', 'RestoreValue',
        'LogToggle', 'LogLabel', 'LogValue',
        'SelectionText', 'FooterHint',
        'ThemeButton', 'LanguageButton', 'SettingsButton', 'RunButton'
    )
    $script:Ui = @{}
    $missing = New-Object System.Collections.Generic.List[string]
    foreach ($name in $controlNames) {
        $control = $script:MainWindow.FindName($name)
        if ($null -eq $control) { $missing.Add($name) }
        $script:Ui[$name] = $control
    }
    if ($missing.Count -gt 0) {
        throw ('UI controls not found: ' + ($missing -join ', '))
    }

    $script:Ui.MinButton.Add_Click({ $script:MainWindow.WindowState = 'Minimized' })
    $script:Ui.MaxButton.Add_Click({ Invoke-MaximizeToggle })
    $script:Ui.CloseButton.Add_Click({ $script:MainWindow.Close() })
    $script:Ui.ElevateButton.Add_Click({ Invoke-ElevateRequest })

    $script:Ui.PresetButton.Add_Click({ Show-PresetDialog })
    $script:Ui.SelectAllButton.Add_Click({ Set-VisibleSelection -Selected $true })
    $script:Ui.SelectNoneButton.Add_Click({ Set-VisibleSelection -Selected $false })
    $script:Ui.AddFolderButton.Add_Click({ Show-AddCustomFolderDialog })
    $script:Ui.CustomNav.Add_MouseLeftButtonUp({ Set-UiViewFromNav -Key 'custom' })

    $script:Ui.SearchBox.Add_TextChanged({ Start-SearchDebounce })
    $script:Ui.SearchBox.Add_KeyDown({ param($sender, $eventArgs) Invoke-SearchKeyDown -Sender $sender -EventArgs $eventArgs })

    $script:Ui.DryToggle.Add_Click({ Invoke-DryToggle })
    $script:Ui.RestoreToggle.Add_Click({ Invoke-RestoreToggle })
    $script:Ui.LogToggle.Add_Click({ Invoke-LogToggle })

    $script:Ui.ThemeButton.Add_Click({ Show-ThemeDialog })
    $script:Ui.LanguageButton.Add_Click({ Show-LanguageDialog })
    $script:Ui.SettingsButton.Add_Click({ Show-SettingsDialog })
    $script:Ui.RunButton.Add_Click({ Start-RunFlow })

    $script:MainWindow.Add_StateChanged({
        if ($script:MainWindow.WindowState -eq 'Maximized') {
            $script:Ui.MaxButton.Content = [char]0xE923
        } else {
            $script:Ui.MaxButton.Content = [char]0xE922
        }
    })
    $script:MainWindow.Add_KeyDown({
        param($sender, $eventArgs)
        if ($eventArgs.Key -eq [System.Windows.Input.Key]::F -and
            [System.Windows.Input.Keyboard]::Modifiers -eq [System.Windows.Input.ModifierKeys]::Control) {
            $script:Ui.SearchBox.Focus() | Out-Null
            $script:Ui.SearchBox.SelectAll()
            $eventArgs.Handled = $true
        }
    })

    $script:SearchTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:SearchTimer.Interval = [TimeSpan]::FromMilliseconds(220)
    $script:SearchTimer.Add_Tick({
        $script:SearchTimer.Stop()
        Invoke-SearchUpdate
    })

    $script:MainWindow.Background = Get-UiBrush 'bg'
    $script:UiInitialized = $true
}

function Invoke-MaximizeToggle {
    if ($script:MainWindow.WindowState -eq 'Maximized') {
        $script:MainWindow.WindowState = 'Normal'
    } else {
        $script:MainWindow.WindowState = 'Maximized'
    }
}

function Update-UiAll {
    Update-UiTexts
    Build-Sidebar
    Update-SidebarState
    Update-OptionsView
    Update-Header
    Update-Footer
}

function Update-UiTexts {
    if ($null -eq $script:Theme) { Resolve-Theme -Key 'opencode' }
    $script:MainWindow.Title = 'JunkCleaner'
    $script:Ui.AppTagline.Text = T 'app_tagline'
    $script:Ui.SidebarTitle.Text = T 'sidebar_categories'
    $script:Ui.SidebarOtherTitle.Text = T 'sidebar_other'
    $script:Ui.CustomNavText.Text = T 'sidebar_custom'
    $script:Ui.SearchPlaceholder.Text = T 'search_prompt'
    $script:Ui.PresetButton.Content = (T 'toolbar_preset') + '  ' + [char]0x25BE
    $script:Ui.SelectAllButton.Content = T 'toolbar_select_all'
    $script:Ui.SelectNoneButton.Content = T 'toolbar_select_none'
    $script:Ui.AddFolderButton.Content = T 'custom_add_button'
    $script:Ui.DryLabel.Text = T 'footer_dryrun'
    $script:Ui.RestoreLabel.Text = T 'footer_restore'
    $script:Ui.LogLabel.Text = T 'footer_log'
    $themeName = T $script:Theme.NameKey
    $script:Ui.ThemeButton.Content = (T 'theme_label') + ': ' + $themeName
    $script:Ui.LanguageButton.Content = (T 'language_label') + ': ' + (T ('language_' + $script:Lang))
    $script:Ui.SettingsButton.Content = T 'footer_settings'
    $script:Ui.ElevateButton.Content = T 'header_elevate'
    $script:Ui.ElevateButton.ToolTip = T 'header_elevate_tip'
    $script:Ui.PresetButton.ToolTip = T 'preset_subtitle'
    $script:Ui.SelectAllButton.ToolTip = T 'select_all_done'
    $script:Ui.SelectNoneButton.ToolTip = T 'select_none_done'
    Update-SearchPlaceholder
}

function Set-UiBadge {
    param([object]$Badge, [object]$TextBlock, [string]$Text, [string]$Role)
    $Badge.BorderBrush = Get-UiBrush $Role
    $softKey = $Role + 'Soft'
    if ($script:RoleProperties.ContainsKey($softKey)) {
        $Badge.Background = Get-UiBrush $softKey
    } else {
        $Badge.Background = Get-UiBrush 'panelAlt'
    }
    $TextBlock.Text = $Text
    $TextBlock.Foreground = Get-UiBrush $Role
}

function Update-Header {
    $selected = @(Get-SelectedOptions)
    $count = $selected.Count
    $risky = @($selected | Where-Object { $_.Safety -eq 'Lanjutan' }).Count

    if ($script:State.DryRun) {
        Set-UiBadge -Badge $script:Ui.DryBadge -TextBlock $script:Ui.DryBadgeText -Text (T 'header_dry') -Role 'warning'
    } else {
        Set-UiBadge -Badge $script:Ui.DryBadge -TextBlock $script:Ui.DryBadgeText -Text (T 'header_active') -Role 'danger'
    }
    if ($script:IsAdmin) {
        Set-UiBadge -Badge $script:Ui.AdminBadge -TextBlock $script:Ui.AdminBadgeText -Text (T 'header_admin') -Role 'success'
    } else {
        Set-UiBadge -Badge $script:Ui.AdminBadge -TextBlock $script:Ui.AdminBadgeText -Text (T 'header_user') -Role 'muted'
    }
    $selectedRole = 'muted'
    if ($count -gt 0) { $selectedRole = 'accent' }
    Set-UiBadge -Badge $script:Ui.SelectedBadge -TextBlock $script:Ui.SelectedBadgeText -Text (T 'header_selected_fmt' $count) -Role $selectedRole

    if ($risky -gt 0) {
        $script:Ui.RiskBadge.Visibility = 'Visible'
        Set-UiBadge -Badge $script:Ui.RiskBadge -TextBlock $script:Ui.RiskBadgeText -Text (T 'header_risk_fmt' $risky) -Role 'danger'
    } else {
        $script:Ui.RiskBadge.Visibility = 'Collapsed'
    }

    if ($script:IsAdmin) {
        $script:Ui.ElevateButton.Visibility = 'Collapsed'
    } else {
        $script:Ui.ElevateButton.Visibility = 'Visible'
    }
}

function Update-Footer {
    $script:SuppressToggle = $true
    $script:Ui.DryToggle.IsChecked = [bool]$script:State.DryRun
    $script:Ui.RestoreToggle.IsChecked = [bool]$script:State.RestorePoint
    $script:Ui.LogToggle.IsChecked = [bool]$script:State.Logging
    $script:SuppressToggle = $false

    if ($script:State.DryRun) {
        $script:Ui.DryValue.Text = T 'on'
        $script:Ui.DryValue.Foreground = Get-UiBrush 'warning'
    } else {
        $script:Ui.DryValue.Text = T 'off'
        $script:Ui.DryValue.Foreground = Get-UiBrush 'danger'
    }
    if ($script:State.RestorePoint) {
        $script:Ui.RestoreValue.Text = T 'on'
        $script:Ui.RestoreValue.Foreground = Get-UiBrush 'success'
    } else {
        $script:Ui.RestoreValue.Text = T 'off'
        $script:Ui.RestoreValue.Foreground = Get-UiBrush 'danger'
    }
    if ($script:State.Logging) {
        $script:Ui.LogValue.Text = T 'on'
        $script:Ui.LogValue.Foreground = Get-UiBrush 'accent'
    } else {
        $script:Ui.LogValue.Text = T 'off'
        $script:Ui.LogValue.Foreground = Get-UiBrush 'muted'
    }

    $selectedCount = $script:State.Selected.Count
    $folderCount = $script:State.CustomFolders.Count
    if ($selectedCount -eq 0 -and $folderCount -eq 0) {
        $script:Ui.SelectionText.Text = T 'run_none'
        $script:Ui.SelectionText.Foreground = Get-UiBrush 'muted'
    } else {
        $parts = New-Object System.Collections.Generic.List[string]
        if ($selectedCount -gt 0) { $parts.Add((T 'footer_selected_fmt' $selectedCount)) }
        if ($folderCount -gt 0) { $parts.Add((T 'footer_custom_fmt' $folderCount)) }
        $script:Ui.SelectionText.Text = ($parts -join '  |  ')
        $script:Ui.SelectionText.Foreground = Get-UiBrush 'text'
    }

    $hint = T 'footer_hint'
    $hintRole = 'muted'
    if (-not $script:State.DryRun -and -not $script:State.RestorePoint) {
        $hint = T 'footer_restore_off_warning'
        $hintRole = 'danger'
    } elseif (-not $script:State.DryRun -and -not $script:IsAdmin) {
        $hint = T 'run_admin_warning'
        $hintRole = 'warning'
    }
    $script:Ui.FooterHint.Text = $hint
    $script:Ui.FooterHint.Foreground = Get-UiBrush $hintRole

    if ($script:State.DryRun) {
        $script:Ui.RunButton.Content = T 'footer_run_dry'
        $script:Ui.RunButton.Background = Get-UiBrush 'accent'
        $script:Ui.RunButton.BorderBrush = Get-UiBrush 'accent'
        $script:Ui.RunButton.Foreground = Get-UiBrush 'accentText'
        $script:Ui.RunButton.ToolTip = T 'run_dry_confirm_msg'
    } else {
        $script:Ui.RunButton.Content = T 'footer_run_active'
        $script:Ui.RunButton.Background = Get-UiBrush 'danger'
        $script:Ui.RunButton.BorderBrush = Get-UiBrush 'danger'
        $script:Ui.RunButton.Foreground = [System.Windows.Media.Brushes]::White
        $script:Ui.RunButton.ToolTip = T 'run_active_msg'
    }
}

function Get-NavCountText {
    param([string]$Key)
    if ($Key -eq 'all') {
        return ('{0}/{1}' -f $script:State.Selected.Count, $script:State.AllOptions.Count)
    }
    foreach ($category in $script:State.Catalog) {
        if ($category.Id -eq $Key) {
            return ('{0}/{1}' -f (Get-CategorySelectedCount -Category $category), $category.Options.Count)
        }
    }
    return ''
}

function Build-Sidebar {
    $panel = $script:Ui.CategoryList
    $panel.Children.Clear()
    $script:NavItems = @{}

    $allItem = New-SidebarItem -Key 'all' -Title (T 'sidebar_all') -Count (Get-NavCountText -Key 'all')
    [void]$panel.Children.Add($allItem.Border)
    $script:NavItems['all'] = $allItem

    foreach ($category in $script:State.Catalog) {
        $item = New-SidebarItem -Key $category.Id -Title (Get-CategoryTitle -Category $category) -Count (Get-NavCountText -Key $category.Id)
        [void]$panel.Children.Add($item.Border)
        $script:NavItems[$category.Id] = $item
    }
}

function New-SidebarItem {
    param([string]$Key, [string]$Title, [string]$Count)

    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = 7
    $border.Padding = '9,7'
    $border.Margin = '0,0,0,2'
    $border.BorderThickness = '3,0,0,0'
    $border.BorderBrush = [System.Windows.Media.Brushes]::Transparent
    $border.Background = [System.Windows.Media.Brushes]::Transparent
    $border.Cursor = [System.Windows.Input.Cursors]::Hand
    $border.Tag = $Key

    $grid = New-Object System.Windows.Controls.Grid
    $colTitle = New-Object System.Windows.Controls.ColumnDefinition
    $colTitle.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $colCount = New-Object System.Windows.Controls.ColumnDefinition
    $colCount.Width = [System.Windows.GridLength]::Auto
    [void]$grid.ColumnDefinitions.Add($colTitle)
    [void]$grid.ColumnDefinitions.Add($colCount)

    $titleBlock = New-Object System.Windows.Controls.TextBlock
    $titleBlock.Text = $Title
    $titleBlock.FontSize = 12.5
    $titleBlock.TextTrimming = 'CharacterEllipsis'
    $titleBlock.VerticalAlignment = 'Center'
    $titleBlock.Foreground = Get-UiBrush 'text'
    [void]$grid.Children.Add($titleBlock)

    $countBlock = New-Object System.Windows.Controls.TextBlock
    $countBlock.Text = $Count
    $countBlock.FontSize = 10.5
    $countBlock.Margin = '8,0,0,0'
    $countBlock.VerticalAlignment = 'Center'
    $countBlock.Foreground = Get-UiBrush 'muted'
    [System.Windows.Controls.Grid]::SetColumn($countBlock, 1)
    [void]$grid.Children.Add($countBlock)

    $border.Child = $grid
    $border.Add_MouseLeftButtonUp({ param($sender, $eventArgs) Set-UiViewFromNav -Key ([string]$sender.Tag) })
    $border.Add_MouseEnter({
        param($sender, $eventArgs)
        if (Test-NavActive -Key ([string]$sender.Tag)) { return }
        $sender.Background = Get-UiBrush 'panelAlt'
    })
    $border.Add_MouseLeave({
        param($sender, $eventArgs)
        if (Test-NavActive -Key ([string]$sender.Tag)) { return }
        $sender.Background = [System.Windows.Media.Brushes]::Transparent
    })

    return [pscustomobject]@{
        Key    = $Key
        Border = $border
        Title  = $titleBlock
        Count  = $countBlock
    }
}

function Test-NavActive {
    param([string]$Key)
    if ($Key -eq 'custom') { return ($script:UiState.View -eq 'custom') }
    if ($script:UiState.View -eq 'category') { return ($script:UiState.CategoryId -eq $Key) }
    if ($script:UiState.View -eq 'all') { return ($Key -eq 'all') }
    return $false
}

function Update-SidebarState {
    foreach ($key in @($script:NavItems.Keys)) {
        $item = $script:NavItems[$key]
        $active = Test-NavActive -Key $key
        if ($active) {
            $item.Border.Background = Get-UiBrush 'accentSoft'
            $item.Border.BorderBrush = Get-UiBrush 'accent'
            $item.Title.Foreground = Get-UiBrush 'accent'
            $item.Count.Foreground = Get-UiBrush 'accent'
        } else {
            $item.Border.Background = [System.Windows.Media.Brushes]::Transparent
            $item.Border.BorderBrush = [System.Windows.Media.Brushes]::Transparent
            $item.Title.Foreground = Get-UiBrush 'text'
            $item.Count.Foreground = Get-UiBrush 'muted'
        }
        $item.Count.Text = Get-NavCountText -Key $key
    }

    $customActive = Test-NavActive -Key 'custom'
    if ($customActive) {
        $script:Ui.CustomNav.Background = Get-UiBrush 'accentSoft'
        $script:Ui.CustomNav.BorderBrush = Get-UiBrush 'accent'
        $script:Ui.CustomNavText.Foreground = Get-UiBrush 'accent'
        $script:Ui.CustomNavCount.Foreground = Get-UiBrush 'accent'
    } else {
        $script:Ui.CustomNav.Background = [System.Windows.Media.Brushes]::Transparent
        $script:Ui.CustomNav.BorderBrush = [System.Windows.Media.Brushes]::Transparent
        $script:Ui.CustomNavText.Foreground = Get-UiBrush 'text'
        $script:Ui.CustomNavCount.Foreground = Get-UiBrush 'muted'
    }
    $script:Ui.CustomNavCount.Text = [string]$script:State.CustomFolders.Count
}

function Set-UiViewFromNav {
    param([string]$Key)
    Clear-UiSearch
    $script:UiState.Search = ''
    if ($Key -eq 'custom') {
        $script:UiState.View = 'custom'
        $script:UiState.CategoryId = ''
    } elseif ($Key -eq 'all') {
        $script:UiState.View = 'all'
        $script:UiState.CategoryId = ''
    } else {
        $script:UiState.View = 'category'
        $script:UiState.CategoryId = $Key
    }
    Update-OptionsView
    Update-SidebarState
}

function Clear-UiSearch {
    $script:SuppressSearch = $true
    $script:Ui.SearchBox.Text = ''
    $script:SuppressSearch = $false
    $script:Ui.SearchPlaceholder.Visibility = 'Visible'
    if ($null -ne $script:SearchTimer) { $script:SearchTimer.Stop() }
}

function Update-SearchPlaceholder {
    if ([string]::IsNullOrWhiteSpace($script:Ui.SearchBox.Text)) {
        $script:Ui.SearchPlaceholder.Visibility = 'Visible'
    } else {
        $script:Ui.SearchPlaceholder.Visibility = 'Collapsed'
    }
}

function Start-SearchDebounce {
    if ($script:SuppressSearch) { return }
    if ($null -eq $script:SearchTimer) { return }
    $script:SearchTimer.Stop()
    $script:SearchTimer.Start()
}

function Invoke-SearchKeyDown {
    param([object]$Sender, [object]$EventArgs)
    if ($null -eq $EventArgs) { return }
    if ($EventArgs.Key -eq [System.Windows.Input.Key]::Escape) {
        Clear-UiSearch
        Invoke-SearchUpdate
        $EventArgs.Handled = $true
    } elseif ($EventArgs.Key -eq [System.Windows.Input.Key]::Return) {
        if ($null -ne $script:SearchTimer) { $script:SearchTimer.Stop() }
        Invoke-SearchUpdate
        $EventArgs.Handled = $true
    }
}

function Invoke-SearchUpdate {
    if ($script:SuppressSearch) { return }
    $text = [string]$script:Ui.SearchBox.Text
    Update-SearchPlaceholder
    if ([string]::IsNullOrWhiteSpace($text)) {
        $script:UiState.Search = ''
        if ($script:UiState.View -eq 'search') {
            $script:UiState.View = $script:UiState.PreSearchView
            $script:UiState.CategoryId = $script:UiState.PreSearchCategory
        }
    } else {
        if ($script:UiState.View -ne 'search') {
            $script:UiState.PreSearchView = $script:UiState.View
            $script:UiState.PreSearchCategory = $script:UiState.CategoryId
        }
        $script:UiState.Search = $text.Trim()
        $script:UiState.View = 'search'
        $script:UiState.CategoryId = ''
    }
    Update-OptionsView
    Update-SidebarState
}

function Test-OptionMatchesSearch {
    param([object]$Option, [object]$Category, [string]$Needle)
    if (Test-TextContains -Text (Get-OptionName -Option $Option) -Needle $Needle) { return $true }
    if (Test-TextContains -Text $Option.Name -Needle $Needle) { return $true }
    if (Test-TextContains -Text (Get-OptionDescription -Option $Option) -Needle $Needle) { return $true }
    if (Test-TextContains -Text $Option.Description -Needle $Needle) { return $true }
    if (Test-TextContains -Text (Get-CategoryTitle -Category $Category) -Needle $Needle) { return $true }
    if (Test-TextContains -Text (Get-OptionTargetLabel -Action $Option.Action) -Needle $Needle) { return $true }
    return $false
}

function Get-ViewEntries {
    $entries = New-Object System.Collections.Generic.List[object]
    $needle = $script:UiState.Search
    foreach ($category in $script:State.Catalog) {
        if ($script:UiState.View -eq 'category' -and $category.Id -ne $script:UiState.CategoryId) { continue }
        foreach ($option in $category.Options) {
            if ($script:UiState.View -eq 'search') {
                if (-not (Test-OptionMatchesSearch -Option $option -Category $category -Needle $needle)) { continue }
            }
            $entries.Add([pscustomobject]@{ Option = $option; Category = $category })
        }
    }
    return $entries.ToArray()
}

function Update-OptionsView {
    $panel = $script:Ui.OptionsPanel
    $panel.Children.Clear()
    $script:OptionRows = @{}
    $script:Ui.AddFolderButton.Visibility = 'Collapsed'
    $script:Ui.OptionsScroll.ScrollToTop()

    if ($script:UiState.View -eq 'custom') {
        Build-CustomView
        return
    }

    $entries = @(Get-ViewEntries)
    $script:VisibleOptionCount = $entries.Count
    $viewTitle = T 'view_all_title'
    $viewSubtitle = T 'view_all_subtitle'
    $viewCount = T 'toolbar_showing_fmt' $entries.Count $script:State.AllOptions.Count

    if ($script:UiState.View -eq 'search') {
        $viewTitle = T 'view_search_title'
        $viewSubtitle = T 'search_results_fmt' $script:UiState.Search
    } elseif ($script:UiState.View -eq 'category') {
        foreach ($category in $script:State.Catalog) {
            if ($category.Id -ne $script:UiState.CategoryId) { continue }
            $viewTitle = (Get-CategoryTitle -Category $category).ToUpperInvariant()
            if ($category.Id -eq 'cat-8') {
                $viewSubtitle = T 'category_risky_desc'
            } else {
                $viewSubtitle = T 'category_subtitle'
            }
            $viewCount = T 'category_count_fmt' (Get-CategorySelectedCount -Category $category) $category.Options.Count
            break
        }
    }

    $script:Ui.ViewTitle.Text = $viewTitle
    $script:Ui.ViewSubtitle.Text = $viewSubtitle
    $script:Ui.ViewCount.Text = $viewCount

    if ($entries.Count -eq 0) {
        Add-OptionsEmptyState -Text (T 'search_no_results') -Hint (T 'search_hint')
        return
    }

    $lastCategory = ''
    $script:SuppressToggle = $true
    try {
        foreach ($entry in $entries) {
            $categoryId = [string]$entry.Category.Id
            if ($script:UiState.View -ne 'category' -and $categoryId -ne $lastCategory) {
                Add-OptionsCategoryHeader -Category $entry.Category
                $lastCategory = $categoryId
            }
            $row = Get-CachedOptionRow -Option $entry.Option
            if ($script:UiState.View -eq 'search') {
                $row.Category.Text = Get-CategoryTitle -Category $entry.Category
                $row.Category.Visibility = 'Visible'
            } else {
                $row.Category.Visibility = 'Collapsed'
            }
            $row.Check.IsChecked = $script:State.Selected.Contains($entry.Option.Id)
            [void]$panel.Children.Add($row)
            $script:OptionRows[$entry.Option.Id] = $row
        }
    } finally {
        $script:SuppressToggle = $false
    }
}

function Get-CachedOptionRow {
    param([object]$Option)
    Ensure-OptionRowCache
    return $script:OptionRowCache[$Option.Id]
}

function Ensure-OptionRowCache {
    if ($script:OptionCacheLang -eq $script:Lang -and $script:OptionRowCache.Count -gt 0) { return }
    if (-not $script:ThemeEngineReady) { Initialize-ThemeEngine }
    $options = @($script:State.AllOptions)
    $ids = New-Object 'string[]' $options.Count
    $names = New-Object 'string[]' $options.Count
    $descriptions = New-Object 'string[]' $options.Count
    $safeties = New-Object 'string[]' $options.Count
    $badges = New-Object 'string[]' $options.Count
    for ($i = 0; $i -lt $options.Count; $i++) {
        $option = $options[$i]
        $ids[$i] = [string]$option.Id
        $names[$i] = Get-OptionName -Option $option
        $descriptions[$i] = Get-OptionDescription -Option $option
        $safeties[$i] = [string]$option.Safety
        $badges[$i] = Get-SafetyText -Safety $option.Safety
    }
    $rows = [JunkCleanerRowFactory]::Build($ids, $names, $descriptions, $safeties, $badges, [JunkCleanerTheme]::Palette)
    $cache = @{}
    $style = $script:MainWindow.Resources['OptionCheck']
    for ($i = 0; $i -lt $rows.Length; $i++) {
        $row = $rows[$i]
        $row.Check.Style = $style
        $option = $options[$i]
        $row.ToolTip = (T 'options_detail_target') + ': ' + (Get-OptionTargetLabel -Action $option.Action)
        $row.Check.IsChecked = $script:State.Selected.Contains($option.Id)
        $row.Check.Add_Checked({ param($sender, $eventArgs) Set-OptionSelected -Id ([string]$sender.Tag) -Selected $true })
        $row.Check.Add_Unchecked({ param($sender, $eventArgs) Set-OptionSelected -Id ([string]$sender.Tag) -Selected $false })
        $cache[$ids[$i]] = $row
    }
    $script:OptionRowCache = $cache
    $script:OptionCacheLang = $script:Lang
}

function Add-OptionsCategoryHeader {
    param([object]$Category)
    $count = Get-CategorySelectedCount -Category $Category
    $text = (Get-CategoryTitle -Category $Category).ToUpperInvariant()
    $block = New-Object System.Windows.Controls.TextBlock
    $block.Text = ('{0}   {1}/{2}' -f $text, $count, $Category.Options.Count)
    $block.FontSize = 10.5
    $block.FontWeight = [System.Windows.FontWeights]::Bold
    $block.Margin = '2,14,0,7'
    if ($Category.Id -eq 'cat-8') {
        $block.Foreground = Get-UiBrush 'danger'
    } else {
        $block.Foreground = Get-UiBrush 'muted'
    }
    [void]$script:Ui.OptionsPanel.Children.Add($block)
}

function Add-OptionsEmptyState {
    param([string]$Text, [string]$Hint = '')
    $border = New-Object System.Windows.Controls.Border
    $border.Padding = '24,34'
    $border.Margin = '0,10,0,0'
    $border.CornerRadius = 10
    $border.BorderThickness = 1
    $border.Background = Get-UiBrush 'panel'
    $border.BorderBrush = Get-UiBrush 'border'

    $stack = New-Object System.Windows.Controls.StackPanel
    $stack.HorizontalAlignment = 'Center'
    $title = New-Object System.Windows.Controls.TextBlock
    $title.Text = $Text
    $title.FontSize = 13
    $title.TextAlignment = 'Center'
    $title.Foreground = Get-UiBrush 'muted'
    [void]$stack.Children.Add($title)
    if (-not [string]::IsNullOrWhiteSpace($Hint)) {
        $hint = New-Object System.Windows.Controls.TextBlock
        $hint.Text = $Hint
        $hint.FontSize = 11
        $hint.Margin = '0,5,0,0'
        $hint.TextAlignment = 'Center'
        $hint.Foreground = Get-UiBrush 'dim'
        [void]$stack.Children.Add($hint)
    }
    $border.Child = $stack
    [void]$script:Ui.OptionsPanel.Children.Add($border)
}

function Set-OptionSelected {
    param([string]$Id, [bool]$Selected)
    if ($script:SuppressToggle) { return }
    if ($Selected) {
        [void]$script:State.Selected.Add($Id)
    } else {
        [void]$script:State.Selected.Remove($Id)
    }
    Update-AfterSelectionChange
}

function Update-AfterSelectionChange {
    Update-Header
    Update-Footer
    Update-SidebarState
    Update-ViewCount
}

function Update-ViewCount {
    if ($script:UiState.View -eq 'custom') {
        $script:Ui.ViewCount.Text = T 'custom_count_fmt' $script:State.CustomFolders.Count
        return
    }
    if ($script:UiState.View -eq 'category') {
        foreach ($category in $script:State.Catalog) {
            if ($category.Id -eq $script:UiState.CategoryId) {
                $script:Ui.ViewCount.Text = T 'category_count_fmt' (Get-CategorySelectedCount -Category $category) $category.Options.Count
                return
            }
        }
    }
    $script:Ui.ViewCount.Text = T 'toolbar_showing_fmt' $script:VisibleOptionCount $script:State.AllOptions.Count
}

function Set-VisibleSelection {
    param([bool]$Selected)
    if ($script:UiState.View -eq 'custom') {
        Set-UiToast -Text (T 'custom_no_selection') -Role 'warning'
        return
    }
    $entries = @(Get-ViewEntries)
    if ($entries.Count -eq 0) {
        Set-UiToast -Text (T 'search_no_results') -Role 'warning'
        return
    }
    foreach ($entry in $entries) {
        if ($Selected) {
            [void]$script:State.Selected.Add($entry.Option.Id)
        } else {
            [void]$script:State.Selected.Remove($entry.Option.Id)
        }
    }
    $script:SuppressToggle = $true
    try {
        foreach ($entry in $entries) {
            if ($script:OptionRowCache.ContainsKey($entry.Option.Id)) {
                $script:OptionRowCache[$entry.Option.Id].Check.IsChecked = $Selected
            }
        }
    } finally {
        $script:SuppressToggle = $false
    }
    Update-AfterSelectionChange
    if ($Selected) {
        Set-UiToast -Text (T 'select_all_done') -Role 'success'
    } else {
        Set-UiToast -Text (T 'select_none_done') -Role 'success'
    }
}

function Build-CustomView {
    $script:Ui.ViewTitle.Text = T 'custom_title'
    $script:Ui.ViewSubtitle.Text = T 'view_custom_subtitle'
    $script:Ui.ViewCount.Text = T 'custom_count_fmt' $script:State.CustomFolders.Count
    $script:Ui.AddFolderButton.Visibility = 'Visible'

    if ($script:State.CustomFolders.Count -eq 0) {
        Add-OptionsEmptyState -Text (T 'custom_empty') -Hint (T 'custom_add_desc')
        return
    }
    foreach ($folder in @($script:State.CustomFolders)) {
        $border = New-Object System.Windows.Controls.Border
        $border.CornerRadius = 8
        $border.BorderThickness = 1
        $border.Padding = '13,10'
        $border.Margin = '0,0,0,6'
        $border.Background = Get-UiBrush 'panel'
        $border.BorderBrush = Get-UiBrush 'border'

        $grid = New-Object System.Windows.Controls.Grid
        $colPath = New-Object System.Windows.Controls.ColumnDefinition
        $colPath.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        $colAction = New-Object System.Windows.Controls.ColumnDefinition
        $colAction.Width = [System.Windows.GridLength]::Auto
        [void]$grid.ColumnDefinitions.Add($colPath)
        [void]$grid.ColumnDefinitions.Add($colAction)

        $path = New-Object System.Windows.Controls.TextBlock
        $path.Text = $folder
        $path.FontSize = 12.3
        $path.TextWrapping = 'Wrap'
        $path.VerticalAlignment = 'Center'
        $path.Foreground = Get-UiBrush 'text'
        [void]$grid.Children.Add($path)

        $remove = New-Object System.Windows.Controls.Button
        $remove.Content = T 'custom_remove_short'
        $remove.Style = $script:MainWindow.Resources['DangerGhostButton']
        $remove.FontSize = 11
        $remove.Height = 30
        $remove.Tag = $folder
        $remove.Add_Click({ param($sender, $eventArgs) Remove-CustomFolder -Path ([string]$sender.Tag) })
        [System.Windows.Controls.Grid]::SetColumn($remove, 1)
        [void]$grid.Children.Add($remove)

        $border.Child = $grid
        [void]$script:Ui.OptionsPanel.Children.Add($border)
    }
}


function Show-AddCustomFolderDialog {
    $dialog = New-UiDialogWindow -Title (T 'custom_input_title') -Width 620
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'custom_input_title') -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text (T 'custom_input_prompt') -Role 'muted' -Margin '0,0,0,8')

    $inputBox = New-Object System.Windows.Controls.TextBox
    $inputBox.Height = 38
    $inputBox.Style = $script:MainWindow.Resources['InputTextBox']
    $inputBox.Margin = '0,0,0,4'
    [void]$dialog.Body.Children.Add($inputBox)

    $errorBlock = New-Object System.Windows.Controls.TextBlock
    $errorBlock.FontSize = 11.5
    $errorBlock.TextWrapping = 'Wrap'
    $errorBlock.Margin = '0,2,0,0'
    $errorBlock.Visibility = 'Collapsed'
    $errorBlock.Foreground = Get-UiBrush 'danger'
    [void]$dialog.Body.Children.Add($errorBlock)

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())

    $addButton = Add-DialogButton -Dialog $dialog -Text (T 'custom_add_button') -StyleKey 'PrimaryButton' -Default $true
    $addButton.Tag = [pscustomobject]@{ Dialog = $dialog; Input = $inputBox; Error = $errorBlock }
    $addButton.Add_Click({ param($sender, $eventArgs) Submit-CustomFolderDialog -State $sender.Tag })

    $inputBox.Add_KeyDown(({
        param($sender, $eventArgs)
        if ($eventArgs.Key -eq [System.Windows.Input.Key]::Return) {
            $eventArgs.Handled = $true
            Submit-CustomFolderDialog -State $dialog.Window.Tag
        }
    }).GetNewClosure())
    $dialog.Window.Tag = $addButton.Tag
    $dialog.Window.Add_ContentRendered({
        $inputBox.Focus() | Out-Null
        $inputBox.SelectAll()
    }.GetNewClosure())

    [void](Show-UiDialog -Dialog $dialog)
}

function Submit-CustomFolderDialog {
    param([object]$State)
    $state.Error.Visibility = 'Collapsed'
    $resolved = Resolve-CustomFolderPath -Raw ([string]$State.Input.Text)
    if (-not $resolved.Ok) {
        $state.Error.Text = $resolved.Error
        $state.Error.Visibility = 'Visible'
        return
    }
    foreach ($existing in @($script:State.CustomFolders)) {
        if ([string]::Equals($existing, $resolved.Path, [System.StringComparison]::OrdinalIgnoreCase)) {
            $state.Error.Text = T 'custom_duplicate'
            $state.Error.Visibility = 'Visible'
            return
        }
    }
    if ((Get-PathDepth -Path $resolved.Path) -le 1) {
        $confirmed = Show-UiConfirm -Title (T 'custom_depth_title') `
            -Message ((T 'custom_depth_warning') + "`n`n" + $resolved.Path) `
            -AckText (T 'custom_depth_ack') -OkText (T 'custom_add_button') -Danger $true -Owner $State.Dialog.Window
        if (-not $confirmed) { return }
    }
    [void]$script:State.CustomFolders.Add($resolved.Path)
    Close-UiDialog -Dialog $State.Dialog
    $script:UiState.View = 'custom'
    Set-UiToast -Text (T 'custom_added_fmt' $resolved.Path) -Role 'success'
    Update-OptionsView
    Update-SidebarState
    Update-Footer
}

function Remove-CustomFolder {
    param([string]$Path)
    $confirmed = Show-UiConfirm -Title (T 'custom_delete_title') `
        -Message (T 'custom_delete_message_fmt' $Path) -OkText (T 'custom_remove_short')
    if (-not $confirmed) { return }
    for ($i = 0; $i -lt $script:State.CustomFolders.Count; $i++) {
        if ([string]::Equals($script:State.CustomFolders[$i], $Path, [System.StringComparison]::OrdinalIgnoreCase)) {
            $script:State.CustomFolders.RemoveAt($i)
            break
        }
    }
    Set-UiToast -Text (T 'custom_removed_fmt' $Path) -Role 'success'
    Update-OptionsView
    Update-SidebarState
    Update-Footer
}

function Set-UiToast {
    param([string]$Text, [string]$Role = 'muted')
    if ($null -eq $script:Ui.ToastText) { return }
    $script:Ui.ToastText.Text = $Text
    $script:Ui.ToastText.Foreground = Get-UiBrush $Role
    if ($null -eq $script:ToastTimer) {
        $script:ToastTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:ToastTimer.Interval = [TimeSpan]::FromSeconds(4.5)
        $script:ToastTimer.Add_Tick({
            $script:ToastTimer.Stop()
            $script:Ui.ToastText.Text = ''
        })
    }
    $script:ToastTimer.Stop()
    $script:ToastTimer.Start()
}

function Set-DryRunEnabled {
    param([bool]$Enabled, [object]$Owner = $null)
    if ($script:State.DryRun -eq $Enabled) { return $true }
    if (-not $Enabled) {
        $confirmed = Show-UiConfirm -Title (T 'dryrun_off_title') `
            -Message ((T 'dryrun_off_message') + "`n`n" + (T 'settings_dryrun_off')) `
            -AckText (T 'dryrun_off_ack') -Danger $true -Owner $Owner
        if (-not $confirmed) { return $false }
    }
    $script:State.DryRun = $Enabled
    return $true
}

function Invoke-DryToggle {
    if ($script:SuppressToggle) { return }
    $wanted = [bool]$script:Ui.DryToggle.IsChecked
    $ok = Set-DryRunEnabled -Enabled $wanted -Owner $script:MainWindow
    if (-not $ok) {
        $script:SuppressToggle = $true
        $script:Ui.DryToggle.IsChecked = $script:State.DryRun
        $script:SuppressToggle = $false
    } else {
        if ($wanted) {
            Set-UiToast -Text (T 'settings_dryrun_on') -Role 'success'
        } else {
            Set-UiToast -Text (T 'settings_dryrun_off') -Role 'danger'
        }
    }
    Update-Header
    Update-Footer
}

function Invoke-RestoreToggle {
    if ($script:SuppressToggle) { return }
    $wanted = [bool]$script:Ui.RestoreToggle.IsChecked
    $script:State.RestorePoint = $wanted
    if ($wanted) {
        Set-UiToast -Text (T 'settings_restore') + ': ' + (T 'on') -Role 'success'
    } else {
        Set-UiToast -Text (T 'footer_restore_off_warning') -Role 'warning'
    }
    Update-Footer
}

function Invoke-LogToggle {
    if ($script:SuppressToggle) { return }
    $wanted = [bool]$script:Ui.LogToggle.IsChecked
    $script:State.Logging = $wanted
    if ($wanted) {
        Set-UiToast -Text ((T 'settings_log') + ': ' + (T 'on')) -Role 'success'
    } else {
        Set-UiToast -Text (T 'exec_log_off') -Role 'warning'
    }
    Update-Footer
}

function Invoke-ElevateRequest {
    $confirmed = Show-UiConfirm -Title (T 'session_title') `
        -Message ((T 'session_desc') + "`n`n" + (T 'session_elevate_desc')) `
        -OkText (T 'header_elevate') -Owner $script:MainWindow
    if (-not $confirmed) { return }
    if (Start-ElevatedProcess) {
        $script:MainWindow.Close()
    } else {
        Show-UiError -Title (T 'session_title') -Message (T 'session_elevate_failed') -Owner $script:MainWindow
    }
}

function New-DialogActionRow {
    param(
        [string]$Title,
        [string]$Subtitle = '',
        [object]$Preview = $null,
        [string]$TitleRole = 'text'
    )

    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = 8
    $border.BorderThickness = 1
    $border.Padding = '12,9'
    $border.Margin = '0,0,0,6'
    $border.Background = Get-UiBrush 'panel'
    $border.BorderBrush = Get-UiBrush 'border'
    $border.Cursor = [System.Windows.Input.Cursors]::Hand

    $grid = New-Object System.Windows.Controls.Grid
    $colMain = New-Object System.Windows.Controls.ColumnDefinition
    $colMain.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $colPreview = New-Object System.Windows.Controls.ColumnDefinition
    $colPreview.Width = [System.Windows.GridLength]::Auto
    $colActive = New-Object System.Windows.Controls.ColumnDefinition
    $colActive.Width = [System.Windows.GridLength]::Auto
    $colChevron = New-Object System.Windows.Controls.ColumnDefinition
    $colChevron.Width = [System.Windows.GridLength]::Auto
    [void]$grid.ColumnDefinitions.Add($colMain)
    [void]$grid.ColumnDefinitions.Add($colPreview)
    [void]$grid.ColumnDefinitions.Add($colActive)
    [void]$grid.ColumnDefinitions.Add($colChevron)

    $stack = New-Object System.Windows.Controls.StackPanel
    $stack.VerticalAlignment = 'Center'
    $titleBlock = New-Object System.Windows.Controls.TextBlock
    $titleBlock.Text = $Title
    $titleBlock.FontSize = 13
    $titleBlock.FontWeight = [System.Windows.FontWeights]::SemiBold
    $titleBlock.Foreground = Get-UiBrush $TitleRole
    [void]$stack.Children.Add($titleBlock)
    $subtitleBlock = $null
    if (-not [string]::IsNullOrWhiteSpace($Subtitle)) {
        $subtitleBlock = New-Object System.Windows.Controls.TextBlock
        $subtitleBlock.Text = $Subtitle
        $subtitleBlock.FontSize = 11
        $subtitleBlock.TextWrapping = 'Wrap'
        $subtitleBlock.Margin = '0,3,0,0'
        $subtitleBlock.Foreground = Get-UiBrush 'muted'
        [void]$stack.Children.Add($subtitleBlock)
    }
    [void]$grid.Children.Add($stack)

    if ($null -ne $Preview) {
        $Preview.VerticalAlignment = 'Center'
        $Preview.Margin = '12,0,4,0'
        [System.Windows.Controls.Grid]::SetColumn($Preview, 1)
        [void]$grid.Children.Add($Preview)
    }

    $activeBlock = New-Object System.Windows.Controls.TextBlock
    $activeBlock.FontSize = 10.5
    $activeBlock.FontWeight = [System.Windows.FontWeights]::SemiBold
    $activeBlock.Margin = '10,0,0,0'
    $activeBlock.VerticalAlignment = 'Center'
    $activeBlock.Foreground = Get-UiBrush 'accent'
    $activeBlock.Visibility = 'Collapsed'
    [System.Windows.Controls.Grid]::SetColumn($activeBlock, 2)
    [void]$grid.Children.Add($activeBlock)

    $chevron = New-Object System.Windows.Controls.TextBlock
    $chevron.Text = [char]0xE76C
    $chevron.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets')
    $chevron.FontSize = 10
    $chevron.Margin = '10,0,2,0'
    $chevron.VerticalAlignment = 'Center'
    $chevron.Foreground = Get-UiBrush 'dim'
    [System.Windows.Controls.Grid]::SetColumn($chevron, 3)
    [void]$grid.Children.Add($chevron)

    $border.Child = $grid
    $row = [pscustomobject]@{
        Border   = $border
        Title    = $titleBlock
        Subtitle = $subtitleBlock
        Active   = $activeBlock
        Chevron  = $chevron
        Role     = $TitleRole
        IsActive = $false
    }
    return $row
}

function Update-DialogRowTheme {
    param([object]$Row)
    if ($Row.IsActive) {
        $Row.Border.Background = Get-UiBrush 'accentSoft'
        $Row.Border.BorderBrush = Get-UiBrush 'accent'
        $Row.Title.Foreground = Get-UiBrush 'accent'
        $Row.Active.Foreground = Get-UiBrush 'accent'
    } else {
        $Row.Border.Background = Get-UiBrush 'panel'
        $Row.Border.BorderBrush = Get-UiBrush 'border'
        $Row.Title.Foreground = Get-UiBrush $Row.Role
        $Row.Active.Foreground = Get-UiBrush 'accent'
    }
    if ($null -ne $Row.Subtitle) { $Row.Subtitle.Foreground = Get-UiBrush 'muted' }
    $Row.Chevron.Foreground = Get-UiBrush 'dim'
}

function Set-DialogRowActive {
    param([object]$Row, [bool]$Active)
    $Row.IsActive = $Active
    $Row.Active.Text = T 'theme_active'
    if ($Active) {
        $Row.Active.Visibility = 'Visible'
        $Row.Border.Background = Get-UiBrush 'accentSoft'
        $Row.Border.BorderBrush = Get-UiBrush 'accent'
        $Row.Title.Foreground = Get-UiBrush 'accent'
    } else {
        $Row.Active.Visibility = 'Collapsed'
        $Row.Border.Background = Get-UiBrush 'panel'
        $Row.Border.BorderBrush = Get-UiBrush 'border'
        $Row.Title.Foreground = Get-UiBrush $Row.Role
    }
}

function Add-DialogActionRow {
    param([object]$Dialog, [object]$Row)
    $row = $Row
    $row.Border.Add_MouseEnter({
        param($sender, $eventArgs)
        $tag = $sender.Tag
        if ($null -ne $tag -and $tag.Row.IsActive) { return }
        $sender.Background = Get-UiBrush 'panelAlt'
        $sender.BorderBrush = Get-UiBrush 'borderStrong'
    })
    $row.Border.Add_MouseLeave({
        param($sender, $eventArgs)
        $tag = $sender.Tag
        if ($null -ne $tag -and $tag.Row.IsActive) {
            $sender.Background = Get-UiBrush 'accentSoft'
            $sender.BorderBrush = Get-UiBrush 'accent'
            return
        }
        $sender.Background = Get-UiBrush 'panel'
        $sender.BorderBrush = Get-UiBrush 'border'
    })
    [void]$Dialog.Body.Children.Add($row.Border)
}

function Show-PresetDialog {
    $dialog = New-UiDialogWindow -Title (T 'preset_title') -Width 660
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'preset_title') -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text (T 'preset_subtitle') -Role 'muted' -Margin '0,0,0,10')

    $safeCount = @(Get-SafeOptions).Count
    $items = @(
        [pscustomobject]@{ Key = 'daily'; Title = (T 'preset_daily'); Desc = (T 'preset_daily_desc'); Danger = $false }
        [pscustomobject]@{ Key = 'gaming'; Title = (T 'preset_gaming'); Desc = (T 'preset_gaming_desc'); Danger = $false }
        [pscustomobject]@{ Key = 'deep'; Title = (T 'preset_deep'); Desc = (T 'preset_deep_desc'); Danger = $false }
        [pscustomobject]@{ Key = 'dev'; Title = (T 'preset_dev'); Desc = (T 'preset_dev_desc'); Danger = $false }
        [pscustomobject]@{ Key = 'safe-all'; Title = (T 'preset_safe_all'); Desc = ([string]::Format((T 'preset_safe_all_desc'), $safeCount)); Danger = $false }
        [pscustomobject]@{ Key = 'all'; Title = (T 'preset_all'); Desc = (T 'preset_all_desc'); Danger = $true }
        [pscustomobject]@{ Key = 'none'; Title = (T 'preset_none'); Desc = (T 'preset_none_desc'); Danger = $false }
    )

    foreach ($item in $items) {
        $role = 'text'
        if ($item.Danger) { $role = 'danger' }
        $row = New-DialogActionRow -Title $item.Title -Subtitle $item.Desc -TitleRole $role
        $row.Border.Tag = [pscustomobject]@{ Key = $item.Key; Row = $row; Dialog = $dialog }
        $row.Border.Add_MouseLeftButtonUp({ param($sender, $eventArgs) Invoke-PresetChoice -Tag $sender.Tag })
        Add-DialogActionRow -Dialog $dialog -Row $row
    }

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
}

function Invoke-PresetChoice {
    param([object]$Tag)
    $count = Apply-Preset -Key $Tag.Key
    Close-UiDialog -Dialog $Tag.Dialog
    Update-OptionsView
    Update-AfterSelectionChange
    if ($Tag.Key -eq 'none') {
        Set-UiToast -Text (T 'preset_cleared') -Role 'success'
    } else {
        Set-UiToast -Text (T 'preset_applied_fmt' $count) -Role 'success'
    }
}

function New-ThemeSwatchPanel {
    param([object]$Rgb)
    $panel = New-Object System.Windows.Controls.StackPanel
    $panel.Orientation = 'Horizontal'
    foreach ($role in @('bg', 'panel', 'accent', 'text')) {
        $swatch = New-Object System.Windows.Controls.Border
        $swatch.Width = 16
        $swatch.Height = 16
        $swatch.CornerRadius = 4
        $swatch.Margin = '2,0'
        $hex = [string]$Rgb[$role]
        if (-not [string]::IsNullOrWhiteSpace($hex)) {
            $color = [System.Windows.Media.ColorConverter]::ConvertFromString($hex)
            $swatch.Background = New-Object System.Windows.Media.SolidColorBrush($color)
            $swatch.BorderBrush = [System.Windows.Media.Brushes]::Gray
            $swatch.BorderThickness = '0.5'
        }
        [void]$panel.Children.Add($swatch)
    }
    return $panel
}

function Show-ThemeDialog {
    $dialog = New-UiDialogWindow -Title (T 'theme_picker_title') -Width 660
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'theme_picker_title') -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text (T 'theme_picker_hint') -Role 'muted' -Margin '0,0,0,10')

    $script:ThemeRows = @()
    foreach ($theme in $script:Themes) {
        $swatches = New-ThemeSwatchPanel -Rgb $theme.Rgb
        $row = New-DialogActionRow -Title (T $theme.NameKey) -Subtitle (T $theme.DescKey) -Preview $swatches
        $row | Add-Member -NotePropertyName Key -NotePropertyValue $theme.Key
        $row.Border.Tag = [pscustomobject]@{ Key = $theme.Key; Row = $row; Dialog = $dialog }
        $row.Border.Add_MouseLeftButtonUp({ param($sender, $eventArgs) Invoke-ThemePick -Tag $sender.Tag })
        Add-DialogActionRow -Dialog $dialog -Row $row
        $script:ThemeRows += $row
    }
    Update-ThemeRows

    [void](Add-DialogButton -Dialog $dialog -Text (T 'dialog_close') -StyleKey 'PrimaryButton' -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
    $script:ThemeRows = @()
}

function Update-ThemeRows {
    foreach ($row in $script:ThemeRows) {
        Set-DialogRowActive -Row $row -Active ($row.Key -eq $script:Theme.Key)
    }
}

function Invoke-ThemePick {
    param([object]$Tag)
    Resolve-Theme -Key $Tag.Key
    Set-AppTheme
    $script:MainWindow.Background = Get-UiBrush 'bg'
    [void](Save-Preferences)
    foreach ($row in $script:ThemeRows) { Update-DialogRowTheme -Row $row }
    Update-ThemeRows
    Restyle-OptionRows
    foreach ($key in @($script:NavItems.Keys)) {
        $item = $script:NavItems[$key]
        if (-not (Test-NavActive -Key $key)) {
            $item.Title.Foreground = Get-UiBrush 'text'
            $item.Count.Foreground = Get-UiBrush 'muted'
        }
    }
    Update-UiAll
    Set-UiToast -Text (T 'theme_changed_fmt' (T $script:Theme.NameKey)) -Role 'success'
}

function Restyle-OptionRows {
    foreach ($row in @($script:OptionRowCache.Values)) {
        $row.ApplyPalette([JunkCleanerTheme]::Palette)
    }
}

function Show-LanguageDialog {
    $dialog = New-UiDialogWindow -Title (T 'language_picker_title') -Width 560
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'language_picker_title') -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text (T 'language_picker_hint') -Role 'muted' -Margin '0,0,0,10')

    foreach ($key in @('id', 'en')) {
        $row = New-DialogActionRow -Title (T ('language_' + $key)) -Subtitle (T ('language_' + $key + '_desc'))
        $row | Add-Member -NotePropertyName Key -NotePropertyValue $key
        $row.Border.Tag = [pscustomobject]@{ Key = $key; Row = $row; Dialog = $dialog }
        $row.Border.Add_MouseLeftButtonUp({ param($sender, $eventArgs) Invoke-LanguagePick -Tag $sender.Tag })
        Add-DialogActionRow -Dialog $dialog -Row $row
        Set-DialogRowActive -Row $row -Active ($key -eq $script:Lang)
    }

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
}

function Invoke-LanguagePick {
    param([object]$Tag)
    $script:Lang = $Tag.Key
    [void](Save-Preferences)
    Close-UiDialog -Dialog $Tag.Dialog
    Update-UiAll
    Set-UiToast -Text (T 'language_changed_fmt' (T ('language_' + $script:Lang))) -Role 'success'
}

function Set-SettingToggleVisual {
    param([object]$Toggle)
    $kind = [string]$Toggle.Tag.Kind
    if ($kind -eq 'dry') {
        $on = [bool]$script:State.DryRun
        $onRole = 'warning'
        $offRole = 'danger'
    } elseif ($kind -eq 'restore') {
        $on = [bool]$script:State.RestorePoint
        $onRole = 'success'
        $offRole = 'danger'
    } else {
        $on = [bool]$script:State.Logging
        $onRole = 'accent'
        $offRole = 'muted'
    }
    $script:SuppressToggle = $true
    $Toggle.IsChecked = $on
    $script:SuppressToggle = $false
    if ($on) {
        $Toggle.Content = T 'on'
        $Toggle.Foreground = Get-UiBrush $onRole
    } else {
        $Toggle.Content = T 'off'
        $Toggle.Foreground = Get-UiBrush $offRole
    }
}

function Invoke-SettingToggle {
    param([object]$Sender)
    if ($script:SuppressToggle) { return }
    $tag = $Sender.Tag
    $kind = [string]$tag.Kind
    $wanted = [bool]$Sender.IsChecked
    $ok = $true
    if ($kind -eq 'dry') {
        $ok = Set-DryRunEnabled -Enabled $wanted -Owner $tag.Dialog
    } elseif ($kind -eq 'restore') {
        $script:State.RestorePoint = $wanted
    } else {
        $script:State.Logging = $wanted
    }
    if (-not $ok) {
        $Sender.IsChecked = $script:State.DryRun
    }
    Set-SettingToggleVisual -Toggle $Sender
    Update-Header
    Update-Footer
}

function New-SettingsToggleRow {
    param(
        [object]$Dialog,
        [string]$Kind,
        [string]$Label,
        [string]$Description
    )
    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = 8
    $border.BorderThickness = 1
    $border.Padding = '12,9'
    $border.Margin = '0,0,0,6'
    $border.Background = Get-UiBrush 'panel'
    $border.BorderBrush = Get-UiBrush 'border'

    $grid = New-Object System.Windows.Controls.Grid
    $colText = New-Object System.Windows.Controls.ColumnDefinition
    $colText.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $colToggle = New-Object System.Windows.Controls.ColumnDefinition
    $colToggle.Width = [System.Windows.GridLength]::Auto
    [void]$grid.ColumnDefinitions.Add($colText)
    [void]$grid.ColumnDefinitions.Add($colToggle)

    $stack = New-Object System.Windows.Controls.StackPanel
    $stack.VerticalAlignment = 'Center'
    $title = New-Object System.Windows.Controls.TextBlock
    $title.Text = $Label
    $title.FontSize = 12.5
    $title.FontWeight = [System.Windows.FontWeights]::SemiBold
    $title.Foreground = Get-UiBrush 'text'
    [void]$stack.Children.Add($title)
    $desc = New-Object System.Windows.Controls.TextBlock
    $desc.Text = $Description
    $desc.FontSize = 11
    $desc.TextWrapping = 'Wrap'
    $desc.Margin = '0,3,0,0'
    $desc.Foreground = Get-UiBrush 'muted'
    [void]$stack.Children.Add($desc)
    [void]$grid.Children.Add($stack)

    $toggle = New-Object System.Windows.Controls.Primitives.ToggleButton
    $toggle.Style = $script:MainWindow.Resources['PillToggle']
    $toggle.MinWidth = 66
    $toggle.Height = 34
    $toggle.HorizontalAlignment = 'Right'
    $toggle.VerticalAlignment = 'Center'
    $toggle.FontSize = 12
    $toggle.FontWeight = [System.Windows.FontWeights]::SemiBold
    $toggle.Margin = '12,0,0,0'
    $toggle.Tag = [pscustomobject]@{ Kind = $Kind; Dialog = $Dialog.Window }
    $toggle.Add_Click({ param($sender, $eventArgs) Invoke-SettingToggle -Sender $sender })
    [System.Windows.Controls.Grid]::SetColumn($toggle, 1)
    [void]$grid.Children.Add($toggle)

    $border.Child = $grid
    [void]$Dialog.Body.Children.Add($border)
    Set-SettingToggleVisual -Toggle $toggle
    return $toggle
}

function Show-SettingsDialog {
    $dialog = New-UiDialogWindow -Title (T 'settings_title') -Width 680 -Height 640
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'settings_title') -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text (T 'settings_subtitle') -Role 'muted' -Margin '0,0,0,10')

    [void](New-SettingsToggleRow -Dialog $dialog -Kind 'dry' -Label (T 'settings_dryrun') -Description (T 'settings_dryrun_desc'))
    [void](New-SettingsToggleRow -Dialog $dialog -Kind 'restore' -Label (T 'settings_restore') -Description (T 'settings_restore_desc'))
    [void](New-SettingsToggleRow -Dialog $dialog -Kind 'log' -Label (T 'settings_log') -Description (T 'settings_log_desc'))

    Add-DialogDivider -Dialog $dialog

    $logLabel = New-Object System.Windows.Controls.TextBlock
    $logLabel.Text = T 'settings_logdir'
    $logLabel.FontSize = 12.5
    $logLabel.FontWeight = [System.Windows.FontWeights]::SemiBold
    $logLabel.Foreground = Get-UiBrush 'text'
    [void]$dialog.Body.Children.Add($logLabel)
    $logPath = New-Object System.Windows.Controls.TextBlock
    $logPath.Text = $script:State.LogDirectory
    $logPath.FontSize = 11
    $logPath.TextWrapping = 'Wrap'
    $logPath.Margin = '0,3,0,8'
    $logPath.Foreground = Get-UiBrush 'muted'
    [void]$dialog.Body.Children.Add($logPath)

    $buttonRow = New-Object System.Windows.Controls.StackPanel
    $buttonRow.Orientation = 'Horizontal'
    $change = New-Object System.Windows.Controls.Button
    $change.Content = T 'settings_change'
    $change.Style = $script:MainWindow.Resources['BaseButton']
    $change.FontSize = 11.5
    $change.Padding = '12,6'
    $change.Tag = [pscustomobject]@{ Dialog = $dialog; Label = $logPath }
    $change.Add_Click({ param($sender, $eventArgs) Invoke-LogDirectoryChange -State $sender.Tag })
    [void]$buttonRow.Children.Add($change)

    $open = New-Object System.Windows.Controls.Button
    $open.Content = T 'settings_open_log'
    $open.Style = $script:MainWindow.Resources['GhostButton']
    $open.FontSize = 11.5
    $open.Margin = '8,0,0,0'
    $open.Add_Click({ Open-LogFolder })
    [void]$buttonRow.Children.Add($open)
    [void]$dialog.Body.Children.Add($buttonRow)

    Add-DialogDivider -Dialog $dialog

    $about = New-Object System.Windows.Controls.TextBlock
    $about.Text = T 'settings_about'
    $about.FontSize = 12.5
    $about.FontWeight = [System.Windows.FontWeights]::SemiBold
    $about.Foreground = Get-UiBrush 'text'
    [void]$dialog.Body.Children.Add($about)
    $aboutText = New-Object System.Windows.Controls.TextBlock
    $aboutText.Text = (T 'settings_about_text') + "`n" + (T 'settings_version_fmt' $script:AppVersion)
    $aboutText.FontSize = 11
    $aboutText.TextWrapping = 'Wrap'
    $aboutText.Margin = '0,4,0,0'
    $aboutText.Foreground = Get-UiBrush 'muted'
    [void]$dialog.Body.Children.Add($aboutText)

    [void](Add-DialogButton -Dialog $dialog -Text (T 'dialog_close') -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
    Update-Header
    Update-Footer
}

function Invoke-LogDirectoryChange {
    param([object]$State)
    $value = Show-UiInput -Title (T 'settings_logdir_title') -Message (T 'settings_logdir_prompt') `
        -Initial $script:State.LogDirectory -Owner $State.Dialog.Window
    if ($null -eq $value) { return }
    $resolved = Resolve-ExistingDirectory -Raw $value
    if (-not $resolved.Ok) {
        Show-UiError -Title (T 'settings_logdir_title') -Message $resolved.Error -Owner $State.Dialog.Window
        return
    }
    $script:State.LogDirectory = $resolved.Path
    $script:State.Logging = $true
    $State.Label.Text = $resolved.Path
    Set-UiToast -Text (T 'settings_log_set') -Role 'success'
    Update-Footer
}

function Show-RiskyConsent {
    param([object[]]$Risky)
    $dialog = New-UiDialogWindow -Title (T 'risky_title') -Width 660
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'risky_title') -Role 'danger' -Size 15)
    [void](Add-DialogText -Dialog $dialog -Text (T 'risky_subtitle') -Role 'text' -Margin '0,0,0,10')
    [void](Add-DialogText -Dialog $dialog -Text (T 'risky_list_title') -Role 'danger' -Bold $true -Margin '0,0,0,5')
    foreach ($option in $Risky) {
        $item = New-Object System.Windows.Controls.TextBlock
        $item.Text = '  -  ' + (Get-OptionName -Option $option)
        $item.FontSize = 12
        $item.Margin = '0,0,0,3'
        $item.Foreground = Get-UiBrush 'danger'
        [void]$dialog.Body.Children.Add($item)
    }
    Add-DialogSpacer -Dialog $dialog -Height 8
    $ack = Add-DialogCheck -Dialog $dialog -Text (T 'risky_consent')

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog -Result $false
    }.GetNewClosure())
    $continue = Add-DialogButton -Dialog $dialog -Text (T 'risky_continue') -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog -Result $true
    }.GetNewClosure()
    $continue.IsEnabled = $false
    $ack.Tag = $continue
    $ack.Add_Checked({ param($sender, $eventArgs) $sender.Tag.IsEnabled = $true })
    $ack.Add_Unchecked({ param($sender, $eventArgs) $sender.Tag.IsEnabled = $false })

    return ((Show-UiDialog -Dialog $dialog) -eq $true)
}

function Add-SummaryRow {
    param([object]$Dialog, [string]$Label, [string]$Value, [string]$Role = 'text')
    $grid = New-Object System.Windows.Controls.Grid
    $grid.Margin = '0,0,0,6'
    $colLabel = New-Object System.Windows.Controls.ColumnDefinition
    $colLabel.Width = [System.Windows.GridLength]::new(150)
    $colValue = New-Object System.Windows.Controls.ColumnDefinition
    $colValue.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    [void]$grid.ColumnDefinitions.Add($colLabel)
    [void]$grid.ColumnDefinitions.Add($colValue)
    $labelBlock = New-Object System.Windows.Controls.TextBlock
    $labelBlock.Text = $Label
    $labelBlock.FontSize = 11.5
    $labelBlock.Foreground = Get-UiBrush 'muted'
    [void]$grid.Children.Add($labelBlock)
    $valueBlock = New-Object System.Windows.Controls.TextBlock
    $valueBlock.Text = $Value
    $valueBlock.FontSize = 12
    $valueBlock.FontWeight = [System.Windows.FontWeights]::SemiBold
    $valueBlock.TextWrapping = 'Wrap'
    $valueBlock.Foreground = Get-UiBrush $Role
    [System.Windows.Controls.Grid]::SetColumn($valueBlock, 1)
    [void]$grid.Children.Add($valueBlock)
    [void]$Dialog.Body.Children.Add($grid)
}

function Show-RunSummary {
    $selected = @(Get-SelectedOptions)
    $folders = @($script:State.CustomFolders)
    $risky = @($selected | Where-Object { $_.Safety -eq 'Lanjutan' })
    $dialog = New-UiDialogWindow -Title (T 'run_summary_title') -Width 660
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'run_summary_title') -Size 15)
    [void](Add-DialogText -Dialog $dialog -Text (T 'run_summary_subtitle') -Role 'muted' -Margin '0,0,0,10')

    Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_options') -Value (T 'preset_count_fmt' $selected.Count) -Role 'text'
    Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_folders') -Value (T 'custom_count_fmt' $folders.Count) -Role 'text'
    if ($risky.Count -gt 0) {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_risky') -Value (T 'header_risk_fmt' $risky.Count) -Role 'danger'
    }
    if ($script:State.DryRun) {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_mode') -Value (T 'header_dry') -Role 'warning'
    } else {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_mode') -Value (T 'header_active') -Role 'danger'
    }
    if ($script:State.RestorePoint) {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_restore') -Value (T 'on') -Role 'success'
    } else {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_restore') -Value ((T 'off') + ' - ' + (T 'footer_restore_off_warning')) -Role 'danger'
    }
    if ($script:State.Logging) {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_log') -Value $script:State.LogDirectory -Role 'muted'
    } else {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_log') -Value (T 'off') -Role 'muted'
    }

    Add-DialogDivider -Dialog $dialog

    if ($script:State.DryRun) {
        [void](Add-DialogText -Dialog $dialog -Text (T 'run_dry_confirm_msg') -Role 'warning' -Margin '0,0,0,4')
        [void](Add-DialogText -Dialog $dialog -Text (T 'run_dry_note') -Role 'muted' -Margin '0,0,0,2')
    } else {
        [void](Add-DialogText -Dialog $dialog -Text (T 'run_active_msg') -Role 'danger' -Bold $true -Margin '0,0,0,8')
    }

    $ack = $null
    if (-not $script:State.DryRun) {
        $ack = Add-DialogCheck -Dialog $dialog -Text (T 'run_ack_active')
    }
    if ($risky.Count -gt 0) {
        [void](Add-DialogText -Dialog $dialog -Text (T 'exec_risk_note' $risky.Count) -Role 'danger' -Margin '2,2,0,0')
    }

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog -Result $false
    }.GetNewClosure())
    $start = Add-DialogButton -Dialog $dialog -Text (T 'run_start') -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog -Result $true
    }.GetNewClosure()
    if ($null -ne $ack) {
        $start.IsEnabled = $false
        $ack.Tag = $start
        $ack.Add_Checked({ param($sender, $eventArgs) $sender.Tag.IsEnabled = $true })
        $ack.Add_Unchecked({ param($sender, $eventArgs) $sender.Tag.IsEnabled = $false })
    }
    return ((Show-UiDialog -Dialog $dialog) -eq $true)
}

function Start-RunFlow {
    $selected = @(Get-SelectedOptions)
    $folderCount = $script:State.CustomFolders.Count
    if ($selected.Count -eq 0 -and $folderCount -eq 0) {
        Set-UiToast -Text (T 'run_no_selection') -Role 'warning'
        Show-UiInfo -Title (T 'run_title') -Message (T 'run_no_selection') -Owner $script:MainWindow
        return
    }
    $risky = @($selected | Where-Object { $_.Safety -eq 'Lanjutan' })
    if ($risky.Count -gt 0) {
        if (-not (Show-RiskyConsent -Risky $risky)) {
            Set-UiToast -Text (T 'risky_cancel') -Role 'warning'
            return
        }
    }
    if (-not (Show-RunSummary)) {
        Set-UiToast -Text (T 'run_cancelled') -Role 'warning'
        return
    }
    Invoke-ExecutionDialog -SelectedOptions $selected -Folders @($script:State.CustomFolders)
    Update-AfterSelectionChange
}

function Open-LogFolder {
    param([string]$Path = '')
    $target = $Path
    if ([string]::IsNullOrWhiteSpace($target) -or -not (Test-Path -LiteralPath $target)) {
        $target = $script:State.LogDirectory
    }
    if ([string]::IsNullOrWhiteSpace($target) -or -not (Test-Path -LiteralPath $target)) {
        Show-UiError -Title (T 'settings_logdir_title') -Message (T 'settings_logdir_invalid') -Owner $script:MainWindow
        return
    }
    try {
        if (Test-Path -LiteralPath $target -PathType Leaf) {
            Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"{0}"' -f $target) -ErrorAction Stop | Out-Null
        } else {
            Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $target) -ErrorAction Stop | Out-Null
        }
    } catch {
        Show-UiError -Title (T 'settings_logdir_title') -Message $_.Exception.Message -Owner $script:MainWindow
    }
}
