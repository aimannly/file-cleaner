# ============================================================================
# EXECUTION: BACKGROUND RUNSPACE + PROGRESS DIALOG
# ============================================================================

$script:ExecRows = @()
$script:ExecFailures = New-Object System.Collections.Generic.List[object]
$script:ExecTimer = $null
$script:ExecJob = $null
$script:ExecState = $null

$script:RestoreJobCode = @'
param($Config)
. $Config.SelfPath -LibraryMode
$script:Lang = [string]$Config.Lang
Resolve-Theme -Key ([string]$Config.ThemeKey)
$script:IsAdmin = [bool]$Config.IsAdmin
try {
    $result = Invoke-RestorePoint
    $Config.Queue.Enqueue([pscustomobject]@{ Kind = 'restore'; Ok = [bool]$result.Ok; Message = [string]$result.Message })
} catch {
    $Config.Queue.Enqueue([pscustomobject]@{ Kind = 'restore'; Ok = $false; Message = $_.Exception.Message })
}
'@

$script:TaskJobCode = @'
param($Config)
$ErrorActionPreference = 'Continue'
. $Config.SelfPath -LibraryMode
$script:Lang = [string]$Config.Lang
Resolve-Theme -Key ([string]$Config.ThemeKey)
$script:IsAdmin = [bool]$Config.IsAdmin
$queue = $Config.Queue

try {
    $script:State = New-CleanerState
    $script:State.Catalog = @(Get-CleanerCatalog)
    $allOptions = New-Object System.Collections.Generic.List[object]
    foreach ($category in $script:State.Catalog) {
        foreach ($option in $category.Options) { $allOptions.Add($option) }
    }
    $script:State.AllOptions = $allOptions.ToArray()
    $script:State.DryRun = [bool]$Config.DryRun
    $script:State.RestorePoint = [bool]$Config.RestorePoint
    $script:State.Logging = [bool]$Config.Logging
    $script:State.LogDirectory = [string]$Config.LogDirectory
    foreach ($id in @($Config.OptionIds)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$id)) { [void]$script:State.Selected.Add([string]$id) }
    }
    foreach ($folder in @($Config.Folders)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$folder)) { [void]$script:State.CustomFolders.Add([string]$folder) }
    }

    $logInit = Initialize-LogFile
    $queue.Enqueue([pscustomobject]@{
        Kind    = 'log'
        Ok      = [bool]$logInit.Ok
        Message = [string]$logInit.Message
        Path    = [string]$logInit.Path
    })

    $selectedCount = @(Get-SelectedOptions).Count
    Write-CleanerLog (T 'log_selected_fmt' $selectedCount $script:State.CustomFolders.Count)
    if ($script:State.DryRun) {
        Write-CleanerLog ((T 'log_mode') + ': ' + (T 'header_dry'))
    } else {
        Write-CleanerLog ((T 'log_mode') + ': ' + (T 'header_active'))
    }
    $restoreNote = T 'off'
    if ($script:State.RestorePoint) { $restoreNote = T 'on' }
    Write-CleanerLog (T 'log_restore_fmt' $restoreNote)
    if ($script:State.RestorePoint -and $script:State.DryRun) {
        Write-CleanerLog (T 'msg_dry_run_skip_restore')
    }

    $tasks = New-Object System.Collections.Generic.List[object]
    foreach ($option in @(Get-SelectedOptions)) {
        $tasks.Add([pscustomobject]@{
            Kind   = 'option'
            Option = $option
            Path   = $null
            Name   = (Get-OptionName -Option $option)
            Status = 'PENDING'
            Detail = ''
        })
    }
    foreach ($folder in $script:State.CustomFolders) {
        $tasks.Add([pscustomobject]@{
            Kind   = 'folder'
            Option = $null
            Path   = $folder
            Name   = (T 'folder_task_fmt' $folder)
            Status = 'PENDING'
            Detail = ''
        })
    }

    $queue.Enqueue([pscustomobject]@{ Kind = 'tasks'; Names = @($tasks | ForEach-Object { $_.Name }); Total = $tasks.Count })

    $freeBefore = Get-FreeSpaceMB
    $started = Get-Date
    for ($i = 0; $i -lt $tasks.Count; $i++) {
        $queue.Enqueue([pscustomobject]@{ Kind = 'task-start'; Index = $i })
        $result = $null
        try {
            if ($tasks[$i].Kind -eq 'option') {
                $result = Invoke-OptionAction -Option $tasks[$i].Option -DryRun $script:State.DryRun
            } else {
                $result = Invoke-CustomFolderTask -Path $tasks[$i].Path -DryRun $script:State.DryRun
            }
        } catch {
            $result = New-ActionResult 'GAGAL' (T 'msg_exception_fmt' $_.Exception.Message)
        }
        $tasks[$i].Status = $result.Status
        $tasks[$i].Detail = $result.Detail
        if ($tasks[$i].Kind -eq 'option') {
            Write-CleanerLog (T 'log_task_fmt' $tasks[$i].Option.Id (Get-StatusText -Status $result.Status) $result.Detail)
        } else {
            Write-CleanerLog (T 'log_folder_fmt' $tasks[$i].Path (Get-StatusText -Status $result.Status) $result.Detail)
        }
        $queue.Enqueue([pscustomobject]@{
            Kind   = 'task-result'
            Index  = $i
            Status = [string]$result.Status
            Detail = [string]$result.Detail
            Done   = ($i + 1)
            Total  = $tasks.Count
        })
    }

    $finished = Get-Date
    $duration = [Math]::Round(($finished - $started).TotalSeconds, 1)
    $countOk = @($tasks | Where-Object { $_.Status -eq 'OK' }).Count
    $countDry = @($tasks | Where-Object { $_.Status -eq 'DRY-RUN' }).Count
    $countSkip = @($tasks | Where-Object { $_.Status -eq 'DILEWATI' }).Count
    $countFail = @($tasks | Where-Object { $_.Status -eq 'GAGAL' }).Count
    Write-CleanerLog (T 'log_summary')
    Write-CleanerLog (T 'log_summary_fmt' $tasks.Count $countOk $countDry $countSkip $countFail $duration)
    if ($countFail -gt 0) {
        Write-CleanerLog (T 'log_done_failed') 'WARN'
    } else {
        Write-CleanerLog (T 'log_done')
    }
    $freeAfter = $null
    if (-not $script:State.DryRun) { $freeAfter = Get-FreeSpaceMB }

    $failedNames = New-Object System.Collections.Generic.List[string]
    $failedDetails = New-Object System.Collections.Generic.List[string]
    foreach ($task in $tasks) {
        if ($task.Status -eq 'GAGAL') {
            $failedNames.Add([string]$task.Name)
            $failedDetails.Add([string]$task.Detail)
        }
    }

    $queue.Enqueue([pscustomobject]@{
        Kind        = 'finished'
        Total       = $tasks.Count
        Ok          = $countOk
        Dry         = $countDry
        Skipped     = $countSkip
        Failed      = $countFail
        Duration    = $duration
        FreeBefore  = $freeBefore
        FreeAfter   = $freeAfter
        LogPath     = [string]$script:LogFilePath
        FailedNames = @($failedNames)
        FailedDetails = @($failedDetails)
    })
    $script:LogFilePath = $null
} catch {
    $queue.Enqueue([pscustomobject]@{ Kind = 'fatal'; Message = $_.Exception.Message })
}
'@

function New-EngineJob {
    param([string]$Code, [object]$Config)

    $runspace = [runspacefactory]::CreateRunspace()
    $runspace.ApartmentState = 'STA'
    $runspace.ThreadOptions = 'ReuseThread'
    $runspace.Open()
    $powerShell = [powershell]::Create()
    $powerShell.Runspace = $runspace
    [void]$powerShell.AddScript($Code).AddParameter('Config', $Config)
    $handle = $powerShell.BeginInvoke()
    return [pscustomobject]@{
        PowerShell = $powerShell
        Runspace   = $runspace
        Handle     = $handle
    }
}

function Close-EngineJob {
    param([object]$Job)
    if ($null -eq $Job) { return }
    try {
        if ($null -ne $Job.PowerShell) {
            if ($null -ne $Job.Handle -and -not $Job.Handle.IsCompleted) {
                try { $Job.PowerShell.Stop() } catch { }
            }
            $Job.PowerShell.Dispose()
        }
        if ($null -ne $Job.Runspace) { $Job.Runspace.Dispose() }
    } catch { }
}

function Get-EngineConfig {
    param([object]$Queue, [object[]]$OptionIds, [object[]]$Folders)

    return @{
        SelfPath     = [string]$script:SelfPath
        Lang         = [string]$script:Lang
        ThemeKey     = [string]$script:ThemeKey
        IsAdmin      = [bool]$script:IsAdmin
        DryRun       = [bool]$script:State.DryRun
        RestorePoint = [bool]$script:State.RestorePoint
        Logging      = [bool]$script:State.Logging
        LogDirectory = [string]$script:State.LogDirectory
        OptionIds    = @($OptionIds)
        Folders      = @($Folders)
        Queue        = $Queue
    }
}

function New-ExecutionWindow {
    $window = New-Object System.Windows.Window
    $window.WindowStyle = 'None'
    $window.ResizeMode = 'NoResize'
    $window.ShowInTaskbar = $false
    $window.WindowStartupLocation = 'CenterOwner'
    $window.Owner = $script:MainWindow
    $window.Width = 780
    $window.Height = 640
    $window.FontFamily = 'Segoe UI'
    $window.FontSize = 13
    Copy-WindowResources -Target $window

    $root = New-Object System.Windows.Controls.Border
    $root.BorderThickness = '1'
    $root.Background = Get-UiBrush 'panel'
    $root.BorderBrush = Get-UiBrush 'border'
    $window.Content = $root

    $grid = New-Object System.Windows.Controls.Grid
    $root.Child = $grid
    foreach ($height in @('46', 'Auto', 'Auto', '*', 'Auto')) {
        $row = New-Object System.Windows.Controls.RowDefinition
        if ($height -eq '*') {
            $row.Height = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        } else {
            $row.Height = [System.Windows.GridLength]::Auto
        }
        [void]$grid.RowDefinitions.Add($row)
    }

    $titleBar = New-Object System.Windows.Controls.Grid
    $titleBar.Margin = '20,0,16,0'
    $titleBar.Background = [System.Windows.Media.Brushes]::Transparent
    $colTitle = New-Object System.Windows.Controls.ColumnDefinition
    $colTitle.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $colClose = New-Object System.Windows.Controls.ColumnDefinition
    $colClose.Width = [System.Windows.GridLength]::Auto
    [void]$titleBar.ColumnDefinitions.Add($colTitle)
    [void]$titleBar.ColumnDefinitions.Add($colClose)
    $titleText = New-Object System.Windows.Controls.TextBlock
    $titleText.Text = T 'exec_title'
    $titleText.FontSize = 13.5
    $titleText.FontWeight = [System.Windows.FontWeights]::SemiBold
    $titleText.VerticalAlignment = 'Center'
    $titleText.Foreground = Get-UiBrush 'title'
    [void]$titleBar.Children.Add($titleText)
    [System.Windows.Controls.Grid]::SetRow($titleBar, 0)
    [void]$grid.Children.Add($titleBar)
    $titleBar.Add_MouseLeftButtonDown({
        param($sender, $eventArgs)
        try { $script:ExecState.Window.DragMove() } catch { }
    })

    $head = New-Object System.Windows.Controls.StackPanel
    $head.Margin = '24,4,24,12'
    $headTitle = New-Object System.Windows.Controls.TextBlock
    $headTitle.Text = T 'exec_prepare'
    $headTitle.FontSize = 16
    $headTitle.FontWeight = [System.Windows.FontWeights]::Bold
    $headTitle.TextWrapping = 'Wrap'
    $headTitle.Foreground = Get-UiBrush 'title'
    [void]$head.Children.Add($headTitle)
    $headSubtitle = New-Object System.Windows.Controls.TextBlock
    $headSubtitle.Text = T 'exec_wait'
    $headSubtitle.FontSize = 11.5
    $headSubtitle.Margin = '0,4,0,0'
    $headSubtitle.TextWrapping = 'Wrap'
    $headSubtitle.Foreground = Get-UiBrush 'muted'
    [void]$head.Children.Add($headSubtitle)
    [System.Windows.Controls.Grid]::SetRow($head, 1)
    [void]$grid.Children.Add($head)

    $progressPanel = New-Object System.Windows.Controls.StackPanel
    $progressPanel.Margin = '24,0,24,12'
    $bar = New-Object System.Windows.Controls.ProgressBar
    $bar.Style = $script:MainWindow.Resources['CleanProgress']
    $bar.Minimum = 0
    $bar.Maximum = 1
    $bar.Value = 0
    [void]$progressPanel.Children.Add($bar)
    $progressRow = New-Object System.Windows.Controls.Grid
    $progressRow.Margin = '0,7,0,0'
    $colCurrent = New-Object System.Windows.Controls.ColumnDefinition
    $colCurrent.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $colCount = New-Object System.Windows.Controls.ColumnDefinition
    $colCount.Width = [System.Windows.GridLength]::Auto
    [void]$progressRow.ColumnDefinitions.Add($colCurrent)
    [void]$progressRow.ColumnDefinitions.Add($colCount)
    $currentText = New-Object System.Windows.Controls.TextBlock
    $currentText.FontSize = 11.5
    $currentText.TextTrimming = 'CharacterEllipsis'
    $currentText.Foreground = Get-UiBrush 'accent'
    [void]$progressRow.Children.Add($currentText)
    $countText = New-Object System.Windows.Controls.TextBlock
    $countText.FontSize = 11.5
    $countText.FontWeight = [System.Windows.FontWeights]::SemiBold
    $countText.Margin = '12,0,0,0'
    $countText.Foreground = Get-UiBrush 'muted'
    [System.Windows.Controls.Grid]::SetColumn($countText, 1)
    [void]$progressRow.Children.Add($countText)
    [void]$progressPanel.Children.Add($progressRow)
    [System.Windows.Controls.Grid]::SetRow($progressPanel, 2)
    [void]$grid.Children.Add($progressPanel)

    $listScroller = New-Object System.Windows.Controls.ScrollViewer
    $listScroller.VerticalScrollBarVisibility = 'Auto'
    $listScroller.HorizontalScrollBarVisibility = 'Disabled'
    $listScroller.Margin = '24,0,24,8'
    $listPanel = New-Object System.Windows.Controls.StackPanel
    $listScroller.Content = $listPanel
    [System.Windows.Controls.Grid]::SetRow($listScroller, 3)
    [void]$grid.Children.Add($listScroller)

    $resultsPanel = New-Object System.Windows.Controls.StackPanel
    $resultsPanel.Margin = '24,0,24,8'
    $resultsPanel.Visibility = 'Collapsed'
    [System.Windows.Controls.Grid]::SetRow($resultsPanel, 3)
    [void]$grid.Children.Add($resultsPanel)

    $footerBorder = New-Object System.Windows.Controls.Border
    $footerBorder.BorderThickness = '0,1,0,0'
    $footerBorder.BorderBrush = Get-UiBrush 'border'
    $footerBorder.Background = Get-UiBrush 'bg'
    [System.Windows.Controls.Grid]::SetRow($footerBorder, 4)
    [void]$grid.Children.Add($footerBorder)
    $footer = New-Object System.Windows.Controls.StackPanel
    $footer.Orientation = 'Horizontal'
    $footer.HorizontalAlignment = 'Right'
    $footer.Margin = '24,12,24,14'
    $footerBorder.Child = $footer

    $openLog = New-Object System.Windows.Controls.Button
    $openLog.Content = T 'exec_browse_log'
    $openLog.Style = $script:MainWindow.Resources['BaseButton']
    $openLog.MinWidth = 140
    $openLog.Height = 38
    $openLog.Margin = '0,0,8,0'
    $openLog.Visibility = 'Collapsed'
    [void]$footer.Children.Add($openLog)

    $doneButton = New-Object System.Windows.Controls.Button
    $doneButton.Content = T 'exec_finish'
    $doneButton.Style = $script:MainWindow.Resources['PrimaryButton']
    $doneButton.MinWidth = 110
    $doneButton.Height = 38
    $doneButton.IsEnabled = $false
    [void]$footer.Children.Add($doneButton)

    $state = [pscustomobject]@{
        Window       = $window
        HeadTitle    = $headTitle
        HeadSubtitle = $headSubtitle
        Bar          = $bar
        Current      = $currentText
        Count        = $countText
        Progress     = $progressPanel
        ListScroller = $listScroller
        ListPanel    = $listPanel
        Results      = $resultsPanel
        OpenLog      = $openLog
        Done         = $doneButton
        LogPath      = ''
        Total        = 0
        Running      = $true
    }
    $state | Add-Member -NotePropertyName DoneCount -NotePropertyValue 0
    return $state
}

function New-ExecutionTaskRow {
    param([object]$Panel, [int]$Index, [string]$Name)
    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = 6
    $border.BorderThickness = 1
    $border.Padding = '9,6'
    $border.Margin = '0,0,0,4'
    $border.Background = Get-UiBrush 'panelAlt'
    $border.BorderBrush = Get-UiBrush 'border'

    $grid = New-Object System.Windows.Controls.Grid
    $colTag = New-Object System.Windows.Controls.ColumnDefinition
    $colTag.Width = [System.Windows.GridLength]::new(58)
    $colName = New-Object System.Windows.Controls.ColumnDefinition
    $colName.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    [void]$grid.ColumnDefinitions.Add($colTag)
    [void]$grid.ColumnDefinitions.Add($colName)

    $tag = New-Object System.Windows.Controls.TextBlock
    $tag.Text = Get-StatusTag -Status 'PENDING'
    $tag.FontSize = 10
    $tag.FontWeight = [System.Windows.FontWeights]::SemiBold
    $tag.VerticalAlignment = 'Center'
    $tag.Foreground = Get-UiBrush 'dim'
    [void]$grid.Children.Add($tag)

    $label = New-Object System.Windows.Controls.TextBlock
    $label.Text = $Name
    $label.FontSize = 11.5
    $label.TextTrimming = 'CharacterEllipsis'
    $label.VerticalAlignment = 'Center'
    $label.Foreground = Get-UiBrush 'text'
    [System.Windows.Controls.Grid]::SetColumn($label, 1)
    [void]$grid.Children.Add($label)

    $border.Child = $grid
    [void]$Panel.Children.Add($border)
    return [pscustomobject]@{ Border = $border; Tag = $tag; Name = $label }
}

function Update-ExecutionRow {
    param([object]$Row, [string]$Status)
    $role = Get-StatusRole -Status $Status
    $Row.Tag.Text = Get-StatusTag -Status $Status
    $Row.Tag.Foreground = Get-UiBrush $role
    if ($Status -eq 'PENDING') {
        $Row.Border.Background = Get-UiBrush 'panelAlt'
        $Row.Name.Foreground = Get-UiBrush 'text'
    } elseif ($Status -eq 'RUNNING') {
        $Row.Border.Background = Get-UiBrush 'accentSoft'
        $Row.Border.BorderBrush = Get-UiBrush 'accent'
        $Row.Name.Foreground = Get-UiBrush 'accent'
    } else {
        $Row.Border.Background = Get-UiBrush 'panelAlt'
        $Row.Border.BorderBrush = Get-UiBrush 'border'
        $Row.Name.Foreground = Get-UiBrush 'text'
    }
}

function Set-ExecutionProgress {
    param([object]$State, [int]$Done, [int]$Total)
    $State.DoneCount = $Done
    if ($Total -le 0) {
        $State.Bar.Maximum = 1
        $State.Bar.Value = 0
        $State.Count.Text = ''
        return
    }
    $State.Bar.Maximum = $Total
    $State.Bar.Value = $Done
    $State.Count.Text = (T 'exec_progress_fmt' $Done $Total)
}

function Set-ExecutionFailure {
    param([object]$State, [string]$Message)
    $State.Running = $false
    $State.Progress.Visibility = 'Collapsed'
    $State.ListScroller.Visibility = 'Collapsed'
    $State.Results.Visibility = 'Visible'
    $State.Results.Children.Clear()
    $title = New-Object System.Windows.Controls.TextBlock
    $title.Text = T 'exec_error_title'
    $title.FontSize = 15
    $title.FontWeight = [System.Windows.FontWeights]::Bold
    $title.Margin = '0,0,0,8'
    $title.Foreground = Get-UiBrush 'danger'
    [void]$State.Results.Children.Add($title)
    $body = New-Object System.Windows.Controls.TextBlock
    $body.Text = $Message
    $body.FontSize = 12
    $body.TextWrapping = 'Wrap'
    $body.Foreground = Get-UiBrush 'text'
    [void]$State.Results.Children.Add($body)
    $State.Done.IsEnabled = $true
    $State.HeadSubtitle.Text = T 'exec_result_subtitle'
}

function Add-ExecutionResultLine {
    param([object]$Panel, [string]$Text, [string]$Role = 'text', [double]$Size = 12, [bool]$Bold = $false)
    $block = New-Object System.Windows.Controls.TextBlock
    $block.Text = $Text
    $block.FontSize = $Size
    $block.TextWrapping = 'Wrap'
    $block.Margin = '0,0,0,4'
    if ($Bold) { $block.FontWeight = [System.Windows.FontWeights]::SemiBold }
    $block.Foreground = Get-UiBrush $Role
    [void]$Panel.Children.Add($block)
    return $block
}

function Complete-Execution {
    param([object]$State, [object]$Message)

    $State.Running = $false
    $State.Progress.Visibility = 'Collapsed'
    $State.ListScroller.Visibility = 'Collapsed'
    $State.Results.Visibility = 'Visible'
    $State.Results.Children.Clear()
    $State.LogPath = [string]$Message.LogPath

    if ($script:State.DryRun) {
        $State.HeadTitle.Text = T 'exec_done_dry_title'
        $State.HeadTitle.Foreground = Get-UiBrush 'warning'
    } else {
        $State.HeadTitle.Text = T 'exec_done_title'
        $State.HeadTitle.Foreground = Get-UiBrush 'success'
    }
    $State.HeadSubtitle.Text = T 'exec_result_subtitle'

    [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_total_fmt' $Message.Total) -Role 'text' -Size 13 -Bold $true)
    [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_duration_fmt' $Message.Duration) -Role 'muted' -Size 11.5)

    $counts = New-Object System.Collections.Generic.List[string]
    if ($script:State.DryRun) {
        $counts.Add((T 'exec_dry_fmt' $Message.Dry))
    } else {
        $counts.Add((T 'exec_ok_fmt' $Message.Ok))
    }
    $counts.Add((T 'exec_skip_fmt' $Message.Skipped))
    $counts.Add((T 'exec_fail_fmt' $Message.Failed))
    $countRole = 'success'
    if ($Message.Failed -gt 0) { $countRole = 'danger' }
    [void](Add-ExecutionResultLine -Panel $State.Results -Text ($counts -join '   |   ') -Role $countRole -Size 12.5 -Bold $true)

    if (-not $script:State.DryRun -and $null -ne $Message.FreeBefore -and $null -ne $Message.FreeAfter) {
        $delta = [Math]::Round(($Message.FreeAfter - $Message.FreeBefore), 2)
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_free_fmt' $Message.FreeBefore $Message.FreeAfter $delta) -Role 'muted' -Size 11.5)
    } else {
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_free_na') -Role 'muted' -Size 11.5)
    }

    $spacer = New-Object System.Windows.Controls.Border
    $spacer.Height = 1
    $spacer.Margin = '0,8,0,10'
    $spacer.Background = Get-UiBrush 'border'
    [void]$State.Results.Children.Add($spacer)

    $failedNames = @($Message.FailedNames)
    if ($failedNames.Count -gt 0) {
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_failed_title') -Role 'danger' -Size 12 -Bold $true)
        $limit = [Math]::Min(6, $failedNames.Count)
        for ($i = 0; $i -lt $limit; $i++) {
            [void](Add-ExecutionResultLine -Panel $State.Results -Text ('  -  ' + $failedNames[$i]) -Role 'danger' -Size 11.5)
        }
        if ($failedNames.Count -gt $limit) {
            [void](Add-ExecutionResultLine -Panel $State.Results -Text ('  ' + (T 'exec_failed_more_fmt' ($failedNames.Count - $limit))) -Role 'muted' -Size 11)
        }
    } else {
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_no_failed') -Role 'success' -Size 11.5)
    }

    if ([string]::IsNullOrWhiteSpace($State.LogPath)) {
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_log_unavailable') -Role 'muted' -Size 11)
        $State.OpenLog.Visibility = 'Collapsed'
    } else {
        $logDirectory = Split-Path -Parent $State.LogPath
        $logFile = Split-Path -Leaf $State.LogPath
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_log_fmt' $logDirectory) -Role 'muted' -Size 11)
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_log_file_fmt' $logFile) -Role 'muted' -Size 11)
        $State.OpenLog.Visibility = 'Visible'
    }

    $State.Done.IsEnabled = $true
    $State.Done.Focus() | Out-Null
}

function Invoke-ExecutionDialog {
    param([object[]]$SelectedOptions, [object[]]$Folders)

    $state = New-ExecutionWindow
    $script:ExecState = $state
    $script:ExecRows = @()
    $script:ExecFailures = New-Object System.Collections.Generic.List[object]

    foreach ($option in $SelectedOptions) {
        $row = New-ExecutionTaskRow -Panel $state.ListPanel -Index $script:ExecRows.Count -Name (Get-OptionName -Option $option)
        $script:ExecRows += $row
    }
    foreach ($folder in $Folders) {
        $row = New-ExecutionTaskRow -Panel $state.ListPanel -Index $script:ExecRows.Count -Name (T 'folder_task_fmt' $folder)
        $script:ExecRows += $row
    }
    Set-ExecutionProgress -State $state -Done 0 -Total $script:ExecRows.Count
    $state.Current.Text = T 'exec_starting'

    $queue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    $script:ExecOptionIds = @($SelectedOptions | ForEach-Object { $_.Id })
    $script:ExecFolders = @($Folders)
    $config = Get-EngineConfig -Queue $queue -OptionIds $script:ExecOptionIds -Folders $script:ExecFolders

    $script:ExecJob = $null
    $phase = 'restore'
    $restore = $null

    if ($script:State.RestorePoint -and -not $script:State.DryRun) {
        $state.HeadTitle.Text = T 'exec_restore_title'
        $state.HeadSubtitle.Text = T 'exec_restore_wait'
        $script:ExecJob = New-EngineJob -Code $script:RestoreJobCode -Config $config
    } else {
        $phase = 'tasks'
        $state.HeadTitle.Text = T 'exec_title'
        $state.HeadSubtitle.Text = T 'exec_wait'
        $script:ExecJob = New-EngineJob -Code $script:TaskJobCode -Config $config
    }

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(120)
    $script:ExecTimer = $timer

    $timer.Add_Tick({
        $state = $script:ExecState
        $job = $script:ExecJob
        $queue = $state.Queue

        $messages = New-Object System.Collections.Generic.List[object]
        $item = $null
        while ($queue.TryDequeue([ref]$item)) {
            $messages.Add($item)
            $item = $null
        }

        foreach ($message in $messages) {
            switch ($message.Kind) {
                'restore' {
                    if ($message.Ok) {
                        $state.HeadTitle.Text = T 'exec_title'
                        $state.HeadSubtitle.Text = T 'exec_wait'
                        $state.Current.Text = T 'exec_starting'
                    } else {
                        $continueRun = Show-UiConfirm -Title (T 'exec_restore_fail') `
                            -Message ($message.Message + "`n`n" + (T 'exec_restore_continue')) `
                            -AckText (T 'exec_restore_cont_ack') -Danger $true -Owner $state.Window
                        if (-not $continueRun) {
                            $script:ExecAborted = $true
                        } else {
                            $state.HeadTitle.Text = T 'exec_title'
                            $state.HeadSubtitle.Text = T 'exec_wait'
                        }
                    }
                }
                'tasks' {
                    if ($message.Total -gt 0) {
                        Set-ExecutionProgress -State $state -Done 0 -Total $message.Total
                    }
                }
                'task-start' {
                    $index = [int]$message.Index
                    if ($index -ge 0 -and $index -lt $script:ExecRows.Count) {
                        Update-ExecutionRow -Row $script:ExecRows[$index] -Status 'RUNNING'
                        $state.Current.Text = (T 'exec_task_current_fmt' $script:ExecRows[$index].Name.Text)
                        $state.ListScroller.ScrollToEnd()
                    }
                }
                'task-result' {
                    $index = [int]$message.Index
                    if ($index -ge 0 -and $index -lt $script:ExecRows.Count) {
                        Update-ExecutionRow -Row $script:ExecRows[$index] -Status ([string]$message.Status)
                    }
                    Set-ExecutionProgress -State $state -Done ([int]$message.Done) -Total ([int]$message.Total)
                }
                'finished' {
                    Complete-Execution -State $state -Message $message
                }
                'fatal' {
                    Set-ExecutionFailure -State $state -Message ([string]$message.Message)
                }
            }
        }

        if ($null -ne $job -and $job.Handle.IsCompleted) {
            try { $job.PowerShell.EndInvoke($job.Handle) | Out-Null } catch { }
            Close-EngineJob -Job $job
            $script:ExecJob = $null
            if ($state.Phase -eq 'restore') {
                if (-not $script:ExecAborted) {
                    $state.Phase = 'tasks'
                    $state.HeadTitle.Text = T 'exec_title'
                    $state.HeadSubtitle.Text = T 'exec_wait'
                    $script:ExecJob = New-EngineJob -Code $script:TaskJobCode -Config (Get-EngineConfig -Queue $queue -OptionIds $script:ExecOptionIds -Folders $script:ExecFolders)
                } else {
                    $state.Running = $false
                    $state.Done.IsEnabled = $true
                    $state.HeadSubtitle.Text = T 'exec_restore_failed_stop'
                    $state.HeadSubtitle.Foreground = Get-UiBrush 'warning'
                    $state.Progress.Visibility = 'Collapsed'
                }
            }
        }

        if (-not $state.Running -and $null -eq $script:ExecJob) {
            $script:ExecTimer.Stop()
        }
    })

    $state | Add-Member -NotePropertyName Queue -NotePropertyValue $queue
    $state | Add-Member -NotePropertyName Phase -NotePropertyValue $phase
    $script:ExecAborted = $false

    $state.Done.Add_Click({
        $state = $script:ExecState
        if ($state.Running) { return }
        if ($null -ne $script:ExecTimer) { $script:ExecTimer.Stop() }
        $state.Window.Close()
    })
    $state.OpenLog.Add_Click({
        $state = $script:ExecState
        if ([string]::IsNullOrWhiteSpace($state.LogPath)) { return }
        Open-LogFolder -Path $state.LogPath
    })
    $state.Window.Add_Closing({
        param($sender, $eventArgs)
        $state = $script:ExecState
        if ($state.Running) {
            $eventArgs.Cancel = $true
            Set-UiToast -Text (T 'exec_close_wait') -Role 'warning'
            return
        }
        if ($null -ne $script:ExecTimer) { $script:ExecTimer.Stop() }
        if ($null -ne $script:ExecJob) {
            Close-EngineJob -Job $script:ExecJob
            $script:ExecJob = $null
        }
    })

    $timer.Start()
    [void]$state.Window.ShowDialog()
    $timer.Stop()
    if ($null -ne $script:ExecJob) {
        Close-EngineJob -Job $script:ExecJob
        $script:ExecJob = $null
    }
    $script:ExecState = $null
    $script:ExecRows = @()
    $script:ExecTimer = $null
}
