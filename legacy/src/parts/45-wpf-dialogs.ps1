# ============================================================================
# WPF DIALOG PRIMITIVES
# ============================================================================

function Set-UiBinding {
    param(
        [object]$Element,
        [object]$Property,
        [string]$Path
    )
    $binding = New-Object System.Windows.Data.Binding($Path)
    $binding.Mode = [System.Windows.Data.BindingMode]::OneWay
    [void]$Element.SetBinding($Property, $binding)
}

function New-UiDialogWindow {
    param(
        [string]$Title,
        [double]$Width = 560,
        [double]$Height = 0,
        [object]$Owner = $null,
        [switch]$NoFooter
    )
    $dialog = New-Object System.Windows.Window
    $dialog.WindowStyle = 'None'
    $dialog.ResizeMode = 'NoResize'
    $dialog.ShowInTaskbar = $false
    $dialog.WindowStartupLocation = 'CenterOwner'
    if ($null -eq $Owner) { $Owner = $script:MainWindow }
    $dialog.Owner = $Owner
    $dialog.Width = $Width
    $dialog.FontFamily = 'Segoe UI'
    $dialog.FontSize = 13
    if ($Height -gt 0) {
        $dialog.Height = $Height
    } else {
        $dialog.SizeToContent = 'Height'
        $dialog.MaxHeight = 740
    }
    Copy-WindowResources -Target $dialog

    $root = New-Object System.Windows.Controls.Border
    $root.BorderThickness = '1'
    Set-UiBinding -Element $root -Property ([System.Windows.Controls.Border]::BackgroundProperty) -Path 'Panel'
    Set-UiBinding -Element $root -Property ([System.Windows.Controls.Border]::BorderBrushProperty) -Path 'Border'
    $dialog.Content = $root

    $grid = New-Object System.Windows.Controls.Grid
    $root.Child = $grid
    $rowTitle = New-Object System.Windows.Controls.RowDefinition
    $rowTitle.Height = [System.Windows.GridLength]::new(50)
    $rowBody = New-Object System.Windows.Controls.RowDefinition
    if ($Height -gt 0) {
        $rowBody.Height = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    } else {
        $rowBody.Height = [System.Windows.GridLength]::Auto
    }
    $rowFooter = New-Object System.Windows.Controls.RowDefinition
    $rowFooter.Height = [System.Windows.GridLength]::Auto
    [void]$grid.RowDefinitions.Add($rowTitle)
    [void]$grid.RowDefinitions.Add($rowBody)
    [void]$grid.RowDefinitions.Add($rowFooter)

    $titleBar = New-Object System.Windows.Controls.Grid
    $titleBar.Margin = '20,0,10,0'
    $titleBar.Background = [System.Windows.Media.Brushes]::Transparent
    $titleBar.Cursor = [System.Windows.Input.Cursors]::SizeAll
    $titleColumn = New-Object System.Windows.Controls.ColumnDefinition
    $titleColumn.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $closeColumn = New-Object System.Windows.Controls.ColumnDefinition
    $closeColumn.Width = [System.Windows.GridLength]::Auto
    [void]$titleBar.ColumnDefinitions.Add($titleColumn)
    [void]$titleBar.ColumnDefinitions.Add($closeColumn)

    $titleText = New-Object System.Windows.Controls.TextBlock
    $titleText.Text = $Title
    $titleText.FontSize = 13.5
    $titleText.FontWeight = [System.Windows.FontWeights]::SemiBold
    $titleText.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    Set-UiBinding -Element $titleText -Property ([System.Windows.Controls.TextBlock]::ForegroundProperty) -Path 'Title'
    [void]$titleBar.Children.Add($titleText)

    $closeButton = New-Object System.Windows.Controls.Button
    $closeButton.Content = [char]0xE8BB
    $closeButton.Style = $script:MainWindow.Resources['CloseIconButton']
    $closeButton.Width = 34
    $closeButton.Height = 30
    $closeButton.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    [System.Windows.Controls.Grid]::SetColumn($closeButton, 1)
    [void]$titleBar.Children.Add($closeButton)
    [System.Windows.Controls.Grid]::SetRow($titleBar, 0)
    [void]$grid.Children.Add($titleBar)

    $titleBar.Add_MouseLeftButtonDown({
        param($sender, $eventArgs)
        $source = $eventArgs.OriginalSource
        $isButton = $false
        while ($null -ne $source) {
            if ($source -is [System.Windows.Controls.Button]) { $isButton = $true; break }
            try { $source = [System.Windows.Media.VisualTreeHelper]::GetParent($source) } catch { break }
        }
        if (-not $isButton -and $dialog.WindowState -ne 'Maximized') {
            try { $dialog.DragMove() } catch { }
        }
    })

    $bodyScroller = New-Object System.Windows.Controls.ScrollViewer
    $bodyScroller.VerticalScrollBarVisibility = 'Auto'
    $bodyScroller.HorizontalScrollBarVisibility = 'Disabled'
    $bodyScroller.MaxHeight = 520
    if ($Height -gt 0) { $bodyScroller.MaxHeight = $Height - 140 }
    $bodyScroller.Margin = '0,2,0,0'
    $bodyPanel = New-Object System.Windows.Controls.StackPanel
    $bodyPanel.Margin = '24,16,24,10'
    $bodyScroller.Content = $bodyPanel
    [System.Windows.Controls.Grid]::SetRow($bodyScroller, 1)
    [void]$grid.Children.Add($bodyScroller)

    $footerBorder = New-Object System.Windows.Controls.Border
    $footerBorder.BorderThickness = '0,1,0,0'
    Set-UiBinding -Element $footerBorder -Property ([System.Windows.Controls.Border]::BorderBrushProperty) -Path 'Border'
    Set-UiBinding -Element $footerBorder -Property ([System.Windows.Controls.Border]::BackgroundProperty) -Path 'Bg'
    [System.Windows.Controls.Grid]::SetRow($footerBorder, 2)
    [void]$grid.Children.Add($footerBorder)
    $footerPanel = New-Object System.Windows.Controls.StackPanel
    $footerPanel.Orientation = 'Horizontal'
    $footerPanel.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $footerPanel.Margin = '24,12,24,14'
    $footerBorder.Child = $footerPanel
    if ($NoFooter) { $footerBorder.Visibility = 'Collapsed' }

    $result = [pscustomobject]@{
        Window     = $dialog
        Root       = $root
        TitleBar   = $titleBar
        Body       = $bodyPanel
        Footer     = $footerPanel
        CloseButton= $closeButton
        Result     = $null
    }
    $closeButton.Add_Click({
        $result.Result = 'cancel'
        $dialog.Close()
    })
    $dialog.Add_KeyDown({
        param($sender, $eventArgs)
        if ($eventArgs.Key -eq [System.Windows.Input.Key]::Escape) {
            $result.Result = 'cancel'
            $dialog.Close()
            $eventArgs.Handled = $true
        }
    })
    return $result
}

function Add-DialogText {
    param(
        [object]$Dialog,
        [string]$Text,
        [string]$Role = 'text',
        [double]$Size = 12.5,
        [bool]$Bold = $false,
        [string]$Margin = '0,0,0,10',
        [bool]$Wrap = $true
    )
    $block = New-Object System.Windows.Controls.TextBlock
    $block.Text = $Text
    $block.FontSize = $Size
    $block.TextWrapping = if ($Wrap) { 'Wrap' } else { 'NoWrap' }
    $block.Margin = $Margin
    if ($Bold) { $block.FontWeight = [System.Windows.FontWeights]::SemiBold }
    Set-UiBinding -Element $block -Property ([System.Windows.Controls.TextBlock]::ForegroundProperty) -Path $script:RoleProperties[$Role]
    [void]$Dialog.Body.Children.Add($block)
    return $block
}

function Add-DialogHeading {
    param([object]$Dialog, [string]$Text, [string]$Role = 'title', [double]$Size = 15)
    return (Add-DialogText -Dialog $Dialog -Text $Text -Role $Role -Size $Size -Bold $true -Margin '0,0,0,10')
}

function Add-DialogSpacer {
    param([object]$Dialog, [double]$Height = 8)
    $spacer = New-Object System.Windows.Controls.Border
    $spacer.Height = $Height
    [void]$Dialog.Body.Children.Add($spacer)
}

function Add-DialogDivider {
    param([object]$Dialog, [string]$Margin = '0,6,0,12')
    $line = New-Object System.Windows.Controls.Border
    $line.Height = 1
    $line.Margin = $Margin
    Set-UiBinding -Element $line -Property ([System.Windows.Controls.Border]::BackgroundProperty) -Path 'Border'
    [void]$Dialog.Body.Children.Add($line)
}

function Add-DialogButton {
    param(
        [object]$Dialog,
        [string]$Text,
        [string]$StyleKey = 'BaseButton',
        [scriptblock]$OnClick = $null,
        [bool]$Default = $false,
        [double]$MinWidth = 96
    )
    $button = New-Object System.Windows.Controls.Button
    $button.Content = $Text
    $button.MinWidth = $MinWidth
    $button.Height = 38
    $button.Margin = '8,0,0,0'
    $button.Style = $script:MainWindow.Resources[$StyleKey]
    if ($Default) { $button.IsDefault = $true }
    if ($null -ne $OnClick) { $button.Add_Click($OnClick) }
    [void]$Dialog.Footer.Children.Add($button)
    return $button
}

function Add-DialogCheck {
    param([object]$Dialog, [string]$Text, [bool]$Checked = $false)
    $check = New-Object System.Windows.Controls.CheckBox
    $check.Content = $Text
    $check.IsChecked = $Checked
    $check.Style = $script:MainWindow.Resources['OptionCheck']
    $check.Margin = '0,4,0,10'
    [void]$Dialog.Body.Children.Add($check)
    return $check
}

function Close-UiDialog {
    param([object]$Dialog, [object]$Result = $null)
    $Dialog.Result = $Result
    $Dialog.Window.Close()
}

function Show-UiDialog {
    param([object]$Dialog)
    [void]$Dialog.Window.ShowDialog()
    return $Dialog.Result
}

function Show-UiError {
    param([string]$Title, [string]$Message, [object]$Owner = $null)
    $dialog = New-UiDialogWindow -Title $Title -Width 560 -Owner $Owner
    [void](Add-DialogHeading -Dialog $dialog -Text $Title -Role 'danger' -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text $Message -Role 'text' -Margin '0,0,0,4')
    [void](Add-DialogButton -Dialog $dialog -Text (T 'dialog_close') -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
}

function Show-UiInfo {
    param([string]$Title, [string]$Message, [object]$Owner = $null)
    $dialog = New-UiDialogWindow -Title $Title -Width 560 -Owner $Owner
    [void](Add-DialogHeading -Dialog $dialog -Text $Title -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text $Message -Role 'muted' -Margin '0,0,0,4')
    [void](Add-DialogButton -Dialog $dialog -Text (T 'dialog_ok') -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
}

function Show-UiConfirm {
    param(
        [string]$Title,
        [string]$Message,
        [string]$AckText = '',
        [string]$OkText = '',
        [bool]$Danger = $false,
        [object]$Owner = $null
    )
    if ([string]::IsNullOrWhiteSpace($OkText)) { $OkText = (T 'dialog_ok') }
    $dialog = New-UiDialogWindow -Title $Title -Width 580 -Owner $Owner
    [void](Add-DialogHeading -Dialog $dialog -Text $Title -Role $(if ($Danger) { 'danger' } else { 'title' }) -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text $Message -Role 'text' -Margin '0,0,0,8')
    $ack = $null
    if (-not [string]::IsNullOrWhiteSpace($AckText)) {
        $ack = Add-DialogCheck -Dialog $dialog -Text $AckText
    }
    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog -Result $false
    }.GetNewClosure())
    $ok = Add-DialogButton -Dialog $dialog -Text $OkText -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog -Result $true
    }.GetNewClosure()
    if ($null -ne $ack) {
        $ok.IsEnabled = [bool]$ack.IsChecked
        $ack.Add_Checked({ $ok.IsEnabled = $true }.GetNewClosure())
        $ack.Add_Unchecked({ $ok.IsEnabled = $false }.GetNewClosure())
    }
    $value = Show-UiDialog -Dialog $dialog
    return ($value -eq $true)
}

function Show-UiInput {
    param(
        [string]$Title,
        [string]$Message,
        [string]$Initial = '',
        [object]$Owner = $null
    )
    $dialog = New-UiDialogWindow -Title $Title -Width 600 -Owner $Owner
    [void](Add-DialogHeading -Dialog $dialog -Text $Title -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text $Message -Role 'muted' -Margin '0,0,0,8')
    $inputBox = New-Object System.Windows.Controls.TextBox
    $inputBox.Text = $Initial
    $inputBox.Height = 38
    $inputBox.Style = $script:MainWindow.Resources['InputTextBox']
    $inputBox.Margin = '0,0,0,6'
    [void]$dialog.Body.Children.Add($inputBox)
    $errorBlock = New-Object System.Windows.Controls.TextBlock
    $errorBlock.FontSize = 11.5
    $errorBlock.TextWrapping = 'Wrap'
    $errorBlock.Margin = '0,2,0,0'
    $errorBlock.Visibility = 'Collapsed'
    Set-UiBinding -Element $errorBlock -Property ([System.Windows.Controls.TextBlock]::ForegroundProperty) -Path 'Danger'
    [void]$dialog.Body.Children.Add($errorBlock)

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog -Result $null
    }.GetNewClosure())
    $submit = {
        $value = $inputBox.Text.Trim()
        if ([string]::IsNullOrWhiteSpace($value)) {
            $errorBlock.Text = T 'err_path_empty'
            $errorBlock.Visibility = 'Visible'
            return
        }
        Close-UiDialog -Dialog $dialog -Result $value
    }
    [void](Add-DialogButton -Dialog $dialog -Text (T 'dialog_ok') -StyleKey 'PrimaryButton' -Default $true -OnClick $submit.GetNewClosure())
    $inputBox.Add_KeyDown({
        param($sender, $eventArgs)
        if ($eventArgs.Key -eq [System.Windows.Input.Key]::Return) {
            & $submit
            $eventArgs.Handled = $true
        }
    }.GetNewClosure())
    $dialog.Window.Add_ContentRendered({
        $inputBox.Focus() | Out-Null
        $inputBox.SelectAll()
    }.GetNewClosure())
    return (Show-UiDialog -Dialog $dialog)
}
