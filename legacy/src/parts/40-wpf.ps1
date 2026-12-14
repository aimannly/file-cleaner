# ============================================================================
# WPF SHELL: THEME BRUSHES, STYLES, DIALOG PRIMITIVES
# ============================================================================

$script:WpfApp = $null
$script:MainWindow = $null
$script:PaletteCache = $null
$script:Ui = @{}
$script:UiState = @{ View = 'all'; CategoryId = ''; Search = ''; PreSearchView = 'all'; PreSearchCategory = '' }
$script:NavItems = @{}
$script:OptionRows = @{}
$script:OptionRowCache = @{}
$script:OptionCacheLang = ''
$script:SuppressToggle = $false
$script:ToastTimer = $null

$script:RoleProperties = @{
    bg           = 'Bg'
    panel        = 'Panel'
    panelAlt     = 'PanelAlt'
    border       = 'Border'
    borderStrong = 'BorderStrong'
    accent       = 'Accent'
    accentSoft   = 'AccentSoft'
    accentText   = 'AccentText'
    text         = 'Text'
    muted        = 'Muted'
    dim          = 'Dim'
    title        = 'Title'
    success      = 'Success'
    successSoft  = 'SuccessSoft'
    warning      = 'Warning'
    warningSoft  = 'WarningSoft'
    danger       = 'Danger'
    dangerSoft   = 'DangerSoft'
    selFg        = 'SelFg'
    selBg        = 'SelBg'
    hover        = 'Hover'
}

function Convert-RgbToHex {
    param([int]$R, [int]$G, [int]$B)
    return ('#{0:X2}{1:X2}{2:X2}' -f $R, $G, $B)
}

function Convert-RgbToHexA {
    param([int]$A, [int]$R, [int]$G, [int]$B)
    return ('#{0:X2}{1:X2}{2:X2}{3:X2}' -f $A, $R, $G, $B)
}

function Mix-Rgb {
    param([object]$From, [object]$To, [double]$Ratio)
    $r = [int][Math]::Round($From.R + (($To.R - $From.R) * $Ratio))
    $g = [int][Math]::Round($From.G + (($To.G - $From.G) * $Ratio))
    $b = [int][Math]::Round($From.B + (($To.B - $From.B) * $Ratio))
    return [pscustomobject]@{ R = $r; G = $g; B = $b }
}

function Get-RgbLuminance {
    param([object]$Rgb)
    return ((0.2126 * $Rgb.R) + (0.7152 * $Rgb.G) + (0.0722 * $Rgb.B)) / 255.0
}

function Get-ThemePalette {
    if ($null -eq $script:Theme) { Resolve-Theme -Key 'opencode' }
    $themeKey = $script:Theme.Key
    if ($null -ne $script:PaletteCache -and $script:PaletteCache.ThemeKey -eq $themeKey) {
        return $script:PaletteCache.Palette
    }
    $rgb = $script:Theme.Rgb
    $bg = Convert-HexToRgb -Hex $rgb.bg
    $panel = Convert-HexToRgb -Hex $rgb.panel
    $border = Convert-HexToRgb -Hex $rgb.border
    $accent = Convert-HexToRgb -Hex $rgb.accent
    $text = Convert-HexToRgb -Hex $rgb.text
    $danger = Convert-HexToRgb -Hex $rgb.danger
    $success = Convert-HexToRgb -Hex $rgb.success
    $warning = Convert-HexToRgb -Hex $rgb.warning

    $isLight = (Get-RgbLuminance -Rgb $bg) -gt 0.55
    $panelAlt = Mix-Rgb -From $panel -To ([pscustomobject]@{ R = 0; G = 0; B = 0 }) -Ratio 0.05
    if (-not $isLight) {
        $panelAlt = Mix-Rgb -From $panel -To ([pscustomobject]@{ R = 255; G = 255; B = 255 }) -Ratio 0.06
    }
    $hover = Mix-Rgb -From $panel -To $accent -Ratio 0.12
    $borderStrong = Mix-Rgb -From $border -To $accent -Ratio 0.35
    $accentText = '#FFFFFF'
    if ((Get-RgbLuminance -Rgb $accent) -gt 0.62) { $accentText = '#12100E' }

    $palette = [ordered]@{
        bg           = Convert-RgbToHex -R $bg.R -G $bg.G -B $bg.B
        panel        = Convert-RgbToHex -R $panel.R -G $panel.G -B $panel.B
        panelAlt     = Convert-RgbToHex -R $panelAlt.R -G $panelAlt.G -B $panelAlt.B
        border       = Convert-RgbToHex -R $border.R -G $border.G -B $border.B
        borderStrong = Convert-RgbToHex -R $borderStrong.R -G $borderStrong.G -B $borderStrong.B
        accent       = Convert-RgbToHex -R $accent.R -G $accent.G -B $accent.B
        accentSoft   = Convert-RgbToHexA -A 38 -R $accent.R -G $accent.G -B $accent.B
        accentText   = $accentText
        text         = Convert-RgbToHex -R $text.R -G $text.G -B $text.B
        muted        = $rgb.muted
        dim          = $rgb.dim
        title        = $rgb.title
        success      = Convert-RgbToHex -R $success.R -G $success.G -B $success.B
        successSoft  = Convert-RgbToHexA -A 32 -R $success.R -G $success.G -B $success.B
        warning      = Convert-RgbToHex -R $warning.R -G $warning.G -B $warning.B
        warningSoft  = Convert-RgbToHexA -A 32 -R $warning.R -G $warning.G -B $warning.B
        danger       = Convert-RgbToHex -R $danger.R -G $danger.G -B $danger.B
        dangerSoft   = Convert-RgbToHexA -A 32 -R $danger.R -G $danger.G -B $danger.B
        selFg        = $rgb.selFg
        selBg        = $rgb.selBg
        hover        = Convert-RgbToHex -R $hover.R -G $hover.G -B $hover.B
    }
    $script:PaletteCache = [pscustomobject]@{ ThemeKey = $themeKey; Palette = $palette }
    return $palette
}

function Initialize-ThemeEngine {
    if ($script:ThemeEngineReady) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Windows;
using System.Windows.Media;

public sealed class JunkCleanerPalette : INotifyPropertyChanged
{
    public event PropertyChangedEventHandler PropertyChanged;

    public SolidColorBrush Bg { get; private set; }
    public SolidColorBrush Panel { get; private set; }
    public SolidColorBrush PanelAlt { get; private set; }
    public SolidColorBrush Border { get; private set; }
    public SolidColorBrush BorderStrong { get; private set; }
    public SolidColorBrush Accent { get; private set; }
    public SolidColorBrush AccentSoft { get; private set; }
    public SolidColorBrush AccentText { get; private set; }
    public SolidColorBrush Text { get; private set; }
    public SolidColorBrush Muted { get; private set; }
    public SolidColorBrush Dim { get; private set; }
    public SolidColorBrush Title { get; private set; }
    public SolidColorBrush Success { get; private set; }
    public SolidColorBrush SuccessSoft { get; private set; }
    public SolidColorBrush Warning { get; private set; }
    public SolidColorBrush WarningSoft { get; private set; }
    public SolidColorBrush Danger { get; private set; }
    public SolidColorBrush DangerSoft { get; private set; }
    public SolidColorBrush SelFg { get; private set; }
    public SolidColorBrush SelBg { get; private set; }
    public SolidColorBrush Hover { get; private set; }

    public void Apply(IDictionary<string, string> colors)
    {
        Bg = Make(colors, "Bg");
        Panel = Make(colors, "Panel");
        PanelAlt = Make(colors, "PanelAlt");
        Border = Make(colors, "Border");
        BorderStrong = Make(colors, "BorderStrong");
        Accent = Make(colors, "Accent");
        AccentSoft = Make(colors, "AccentSoft");
        AccentText = Make(colors, "AccentText");
        Text = Make(colors, "Text");
        Muted = Make(colors, "Muted");
        Dim = Make(colors, "Dim");
        Title = Make(colors, "Title");
        Success = Make(colors, "Success");
        SuccessSoft = Make(colors, "SuccessSoft");
        Warning = Make(colors, "Warning");
        WarningSoft = Make(colors, "WarningSoft");
        Danger = Make(colors, "Danger");
        DangerSoft = Make(colors, "DangerSoft");
        SelFg = Make(colors, "SelFg");
        SelBg = Make(colors, "SelBg");
        Hover = Make(colors, "Hover");

        var handler = PropertyChanged;
        if (handler != null) { handler(this, new PropertyChangedEventArgs(null)); }
    }

    private static SolidColorBrush Make(IDictionary<string, string> colors, string key)
    {
        string hex;
        if (!colors.TryGetValue(key, out hex)) { hex = "#FF000000"; }
        var color = (Color)ColorConverter.ConvertFromString(hex);
        var brush = new SolidColorBrush(color);
        brush.Freeze();
        return brush;
    }

    public SolidColorBrush Get(string key)
    {
        switch (key)
        {
            case "Bg": return Bg;
            case "Panel": return Panel;
            case "PanelAlt": return PanelAlt;
            case "Border": return Border;
            case "BorderStrong": return BorderStrong;
            case "Accent": return Accent;
            case "AccentSoft": return AccentSoft;
            case "AccentText": return AccentText;
            case "Text": return Text;
            case "Muted": return Muted;
            case "Dim": return Dim;
            case "Title": return Title;
            case "Success": return Success;
            case "SuccessSoft": return SuccessSoft;
            case "Warning": return Warning;
            case "WarningSoft": return WarningSoft;
            case "Danger": return Danger;
            case "DangerSoft": return DangerSoft;
            case "SelFg": return SelFg;
            case "SelBg": return SelBg;
            case "Hover": return Hover;
            default: return Text;
        }
    }
}

public static class JunkCleanerTheme
{
    public static readonly JunkCleanerPalette Palette = new JunkCleanerPalette();

    public static void Attach(Window window)
    {
        window.DataContext = Palette;
    }

    public static void Apply(IDictionary<string, string> colors)
    {
        Palette.Apply(colors);
    }

    public static SolidColorBrush Brush(string key)
    {
        return Palette.Get(key);
    }
}

public sealed class JunkCleanerOptionRow : System.Windows.Controls.Border
{
    private readonly string _safety;
    private JunkCleanerPalette _palette;

    public JunkCleanerOptionRow(string name, string description, string safety, string categoryText, JunkCleanerPalette p)
    {
        _safety = safety;

        CornerRadius = new CornerRadius(8);
        BorderThickness = new Thickness(1);
        Padding = new Thickness(12, 10, 12, 10);
        Margin = new Thickness(0, 0, 0, 6);
        Cursor = System.Windows.Input.Cursors.Hand;
        Background = p.Panel;
        BorderBrush = p.Border;

        var grid = new System.Windows.Controls.Grid();
        grid.ColumnDefinitions.Add(new System.Windows.Controls.ColumnDefinition());
        var star = new System.Windows.Controls.ColumnDefinition();
        star.Width = new GridLength(1, GridUnitType.Star);
        grid.ColumnDefinitions.Add(star);
        grid.ColumnDefinitions.Add(new System.Windows.Controls.ColumnDefinition());

        var check = new System.Windows.Controls.CheckBox();
        check.VerticalAlignment = VerticalAlignment.Top;
        check.Margin = new Thickness(0, 1, 12, 0);
        check.IsHitTestVisible = false;
        check.Focusable = false;
        check.Foreground = p.Text;
        System.Windows.Controls.Grid.SetColumn(check, 0);
        grid.Children.Add(check);

        var stack = new System.Windows.Controls.StackPanel();
        stack.VerticalAlignment = VerticalAlignment.Center;

        var nameGrid = new System.Windows.Controls.Grid();
        var nameCol = new System.Windows.Controls.ColumnDefinition();
        nameCol.Width = new GridLength(1, GridUnitType.Star);
        nameGrid.ColumnDefinitions.Add(nameCol);
        nameGrid.ColumnDefinitions.Add(new System.Windows.Controls.ColumnDefinition());

        var nameBlock = new System.Windows.Controls.TextBlock();
        nameBlock.Text = name;
        nameBlock.FontSize = 12.5;
        nameBlock.FontWeight = FontWeights.SemiBold;
        nameBlock.TextTrimming = TextTrimming.CharacterEllipsis;
        nameBlock.Foreground = p.Text;
        System.Windows.Controls.Grid.SetColumn(nameBlock, 0);
        nameGrid.Children.Add(nameBlock);

        var category = new System.Windows.Controls.TextBlock();
        category.Text = categoryText;
        category.FontSize = 10;
        category.Margin = new Thickness(10, 0, 0, 0);
        category.VerticalAlignment = VerticalAlignment.Center;
        category.Visibility = Visibility.Collapsed;
        category.Foreground = p.Dim;
        System.Windows.Controls.Grid.SetColumn(category, 1);
        nameGrid.Children.Add(category);

        stack.Children.Add(nameGrid);

        var descBlock = new System.Windows.Controls.TextBlock();
        descBlock.Text = description;
        descBlock.FontSize = 11.2;
        descBlock.Margin = new Thickness(0, 3, 0, 0);
        descBlock.TextWrapping = TextWrapping.Wrap;
        descBlock.Foreground = p.Muted;
        stack.Children.Add(descBlock);

        System.Windows.Controls.Grid.SetColumn(stack, 1);
        grid.Children.Add(stack);

        var badge = new System.Windows.Controls.Border();
        badge.CornerRadius = new CornerRadius(8);
        badge.BorderThickness = new Thickness(1);
        badge.Padding = new Thickness(7, 2, 7, 2);
        badge.VerticalAlignment = VerticalAlignment.Top;
        badge.Margin = new Thickness(12, 1, 0, 0);
        var badgeText = new System.Windows.Controls.TextBlock();
        badgeText.FontSize = 9.5;
        badgeText.FontWeight = FontWeights.SemiBold;
        badge.Child = badgeText;
        System.Windows.Controls.Grid.SetColumn(badge, 2);
        grid.Children.Add(badge);

        Child = grid;

        Check = check;
        NameText = nameBlock;
        Category = category;
        Description = descBlock;
        Badge = badge;
        BadgeText = badgeText;

        _palette = p;
        MouseEnter += OnRowMouseEnter;
        MouseLeave += OnRowMouseLeave;
        MouseLeftButtonUp += OnRowClick;
    }

    private void OnRowMouseEnter(object sender, System.Windows.Input.MouseEventArgs e)
    {
        Background = _palette.PanelAlt;
        BorderBrush = _palette.BorderStrong;
    }

    private void OnRowMouseLeave(object sender, System.Windows.Input.MouseEventArgs e)
    {
        Background = _palette.Panel;
        BorderBrush = _palette.Border;
    }

    private void OnRowClick(object sender, System.Windows.Input.MouseButtonEventArgs e)
    {
        if (e.OriginalSource is System.Windows.Controls.CheckBox) { return; }
        Check.IsChecked = !(Check.IsChecked == true);
        e.Handled = true;
    }

    public System.Windows.Controls.CheckBox Check { get; private set; }
    public System.Windows.Controls.TextBlock NameText { get; private set; }
    public System.Windows.Controls.TextBlock Category { get; private set; }
    public System.Windows.Controls.TextBlock Description { get; private set; }
    public System.Windows.Controls.Border Badge { get; private set; }
    public System.Windows.Controls.TextBlock BadgeText { get; private set; }

    public void ApplyPalette(JunkCleanerPalette p)
    {
        _palette = p;
        Background = p.Panel;
        BorderBrush = p.Border;
        NameText.Foreground = p.Text;
        Description.Foreground = p.Muted;
        Category.Foreground = p.Dim;
        Check.Foreground = p.Text;
        if (_safety == "Sangat Aman")
        {
            Badge.Background = p.PanelAlt;
            Badge.BorderBrush = p.Border;
            BadgeText.Foreground = p.Success;
        }
        else if (_safety == "Aman")
        {
            Badge.Background = p.AccentSoft;
            Badge.BorderBrush = p.Accent;
            BadgeText.Foreground = p.Accent;
        }
        else
        {
            Badge.Background = p.DangerSoft;
            Badge.BorderBrush = p.Danger;
            BadgeText.Foreground = p.Danger;
        }
    }
}

public static class JunkCleanerRowFactory
{
    public static JunkCleanerOptionRow[] Build(
        string[] ids, string[] names, string[] descriptions, string[] safeties, string[] badges,
        JunkCleanerPalette p)
    {
        var rows = new JunkCleanerOptionRow[ids.Length];
        for (int i = 0; i < ids.Length; i++)
        {
            var row = new JunkCleanerOptionRow(names[i], descriptions[i], safeties[i], "", p);
            row.Tag = ids[i];
            row.Check.Tag = ids[i];
            row.BadgeText.Text = badges[i];
            rows[i] = row;
        }
        return rows;
    }
}
'@ -ReferencedAssemblies 'PresentationFramework', 'PresentationCore', 'WindowsBase', 'System.Xaml' -ErrorAction Stop
    $script:ThemeEngineReady = $true
}

function Set-AppTheme {
    Initialize-ThemeEngine
    $palette = Get-ThemePalette
    $colors = New-Object 'System.Collections.Generic.Dictionary[string,string]'
    foreach ($entry in $script:RoleProperties.GetEnumerator()) {
        $value = $palette[$entry.Key]
        if ($null -ne $value) { $colors[$entry.Value] = [string]$value }
    }
    [JunkCleanerTheme]::Apply($colors)
}

function Attach-UiTheme {
    param([object]$Window)
    Initialize-ThemeEngine
    [JunkCleanerTheme]::Attach($Window)
}

function Copy-WindowResources {
    param([object]$Target)
    $source = $script:MainWindow.Resources
    foreach ($key in $source.Keys) {
        $Target.Resources[$key] = $source[$key]
    }
    Attach-UiTheme -Window $Target
}

function Get-UiBrush {
    param([string]$Role)
    if (-not $script:ThemeEngineReady) { Initialize-ThemeEngine }
    $property = $script:RoleProperties[$Role]
    if ([string]::IsNullOrWhiteSpace($property)) { $property = 'Text' }
    return [JunkCleanerTheme]::Brush($property)
}
$script:MainXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="JunkCleaner" Width="1200" Height="780" MinWidth="980" MinHeight="640"
        WindowStyle="None" ResizeMode="CanResize" WindowStartupLocation="CenterScreen"
        FontFamily="Segoe UI" FontSize="13"
        UseLayoutRounding="True" SnapsToDevicePixels="True"
        TextOptions.TextFormattingMode="Display">
    <WindowChrome.WindowChrome>
        <WindowChrome CaptionHeight="52" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0"/>
    </WindowChrome.WindowChrome>
    <Window.Resources>
        <SolidColorBrush x:Key="TransparentBrush" Color="Transparent"/>

        <Style x:Key="BaseText" TargetType="TextBlock">
            <Setter Property="Foreground" Value="{Binding Text}"/>
            <Setter Property="FontFamily" Value="Segoe UI"/>
            <Setter Property="FontSize" Value="13"/>
        </Style>
        <Style TargetType="TextBlock" BasedOn="{StaticResource BaseText}"/>

        <Style x:Key="InputTextBox" TargetType="TextBox">
            <Setter Property="Background" Value="{Binding PanelAlt}"/>
            <Setter Property="Foreground" Value="{Binding Text}"/>
            <Setter Property="BorderBrush" Value="{Binding Border}"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="CaretBrush" Value="{Binding Accent}"/>
            <Setter Property="SelectionBrush" Value="{Binding Accent}"/>
            <Setter Property="Padding" Value="10,7"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="VerticalContentAlignment" Value="Center"/>
            <Style.Triggers>
                <Trigger Property="IsKeyboardFocused" Value="True">
                    <Setter Property="BorderBrush" Value="{Binding Accent}"/>
                </Trigger>
            </Style.Triggers>
        </Style>
        <Style TargetType="TextBox" BasedOn="{StaticResource InputTextBox}"/>

        <Style x:Key="BaseButton" TargetType="Button">
            <Setter Property="Foreground" Value="{Binding Text}"/>
            <Setter Property="Background" Value="{Binding PanelAlt}"/>
            <Setter Property="BorderBrush" Value="{Binding Border}"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="14,8"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="FontFamily" Value="Segoe UI"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Border" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="7">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"
                                              Margin="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Border" Property="BorderBrush" Value="{Binding Accent}"/>
                                <Setter TargetName="Border" Property="Opacity" Value="0.94"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="Border" Property="Opacity" Value="0.78"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="Border" Property="Opacity" Value="0.38"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style TargetType="Button" BasedOn="{StaticResource BaseButton}"/>

        <Style x:Key="PrimaryButton" TargetType="Button" BasedOn="{StaticResource BaseButton}">
            <Setter Property="Background" Value="{Binding Accent}"/>
            <Setter Property="Foreground" Value="{Binding AccentText}"/>
            <Setter Property="BorderBrush" Value="{Binding Accent}"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
        </Style>

        <Style x:Key="GhostButton" TargetType="Button" BasedOn="{StaticResource BaseButton}">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="BorderBrush" Value="Transparent"/>
            <Setter Property="Padding" Value="10,6"/>
        </Style>

        <Style x:Key="DangerGhostButton" TargetType="Button" BasedOn="{StaticResource GhostButton}">
            <Setter Property="Foreground" Value="{Binding Danger}"/>
        </Style>

        <Style x:Key="IconButton" TargetType="Button">
            <Setter Property="Foreground" Value="{Binding Muted}"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="FontFamily" Value="Segoe MDL2 Assets"/>
            <Setter Property="FontSize" Value="10"/>
            <Setter Property="Width" Value="40"/>
            <Setter Property="Height" Value="32"/>
            <Setter Property="Margin" Value="2,0,0,0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="B" Background="{TemplateBinding Background}" CornerRadius="6">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="B" Property="Background" Value="{Binding PanelAlt}"/>
                                <Setter Property="Foreground" Value="{Binding Text}"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="B" Property="Opacity" Value="0.7"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="CloseIconButton" TargetType="Button" BasedOn="{StaticResource IconButton}">
            <Style.Triggers>
                <Trigger Property="IsMouseOver" Value="True">
                    <Setter Property="Background" Value="{Binding Danger}"/>
                    <Setter Property="Foreground" Value="White"/>
                </Trigger>
            </Style.Triggers>
        </Style>

        <Style x:Key="PillToggle" TargetType="ToggleButton">
            <Setter Property="Foreground" Value="{Binding Text}"/>
            <Setter Property="Background" Value="{Binding PanelAlt}"/>
            <Setter Property="BorderBrush" Value="{Binding Border}"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ToggleButton">
                        <Border x:Name="B" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1"
                                CornerRadius="8" Padding="12,6">
                            <ContentPresenter VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="B" Property="BorderBrush" Value="{Binding Accent}"/>
                            </Trigger>
                            <Trigger Property="IsChecked" Value="True">
                                <Setter TargetName="B" Property="BorderBrush" Value="{Binding Accent}"/>
                                <Setter TargetName="B" Property="Background" Value="{Binding AccentSoft}"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="B" Property="Opacity" Value="0.8"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="OptionCheck" TargetType="CheckBox">
            <Setter Property="Foreground" Value="{Binding Text}"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="CheckBox">
                        <StackPanel Orientation="Horizontal" Background="Transparent">
                            <Border x:Name="Box" Width="20" Height="20" CornerRadius="5"
                                    BorderThickness="1.5" BorderBrush="{Binding Border}"
                                    Background="Transparent" VerticalAlignment="Center">
                                <Path x:Name="Check" Data="M 3 10 L 8 15 L 17 4" Stroke="{Binding AccentText}"
                                      StrokeThickness="2.2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
                                      Visibility="Collapsed" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                            </Border>
                            <ContentPresenter VerticalAlignment="Center" Margin="8,0,0,0"/>
                        </StackPanel>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsChecked" Value="True">
                                <Setter TargetName="Box" Property="Background" Value="{Binding Accent}"/>
                                <Setter TargetName="Box" Property="BorderBrush" Value="{Binding Accent}"/>
                                <Setter TargetName="Check" Property="Visibility" Value="Visible"/>
                            </Trigger>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Box" Property="BorderBrush" Value="{Binding Accent}"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="Box" Property="Opacity" Value="0.4"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="ThinScrollBar" TargetType="ScrollBar">
            <Setter Property="Width" Value="8"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ScrollBar">
                        <Grid Background="Transparent">
                            <Track x:Name="PART_Track" IsDirectionReversed="True">
                                <Track.DecreaseRepeatButton>
                                    <RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0" Focusable="False"/>
                                </Track.DecreaseRepeatButton>
                                <Track.Thumb>
                                    <Thumb>
                                        <Thumb.Template>
                                            <ControlTemplate TargetType="Thumb">
                                                <Border Background="{Binding Border}" CornerRadius="4" Margin="1,2"/>
                                            </ControlTemplate>
                                        </Thumb.Template>
                                    </Thumb>
                                </Track.Thumb>
                                <Track.IncreaseRepeatButton>
                                    <RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0" Focusable="False"/>
                                </Track.IncreaseRepeatButton>
                            </Track>
                        </Grid>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style TargetType="ScrollBar" BasedOn="{StaticResource ThinScrollBar}"/>

        <Style x:Key="Badge" TargetType="Border">
            <Setter Property="CornerRadius" Value="9"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="9,3"/>
            <Setter Property="Margin" Value="3,0"/>
            <Setter Property="VerticalAlignment" Value="Center"/>
        </Style>

        <Style TargetType="ToolTip">
            <Setter Property="Background" Value="{Binding Panel}"/>
            <Setter Property="Foreground" Value="{Binding Text}"/>
            <Setter Property="BorderBrush" Value="{Binding Border}"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="8,5"/>
            <Setter Property="FontSize" Value="11.5"/>
        </Style>

        <Style x:Key="CleanProgress" TargetType="ProgressBar">
            <Setter Property="Background" Value="{Binding PanelAlt}"/>
            <Setter Property="Foreground" Value="{Binding Accent}"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Height" Value="6"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ProgressBar">
                        <Border Background="{TemplateBinding Background}" CornerRadius="3" ClipToBounds="True">
                            <Grid>
                                <Border x:Name="PART_Track"/>
                                <Border x:Name="PART_Indicator" Background="{TemplateBinding Foreground}"
                                        HorizontalAlignment="Left" CornerRadius="3"/>
                            </Grid>
                        </Border>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Grid Background="{Binding Bg}">
        <Grid.RowDefinitions>
            <RowDefinition Height="52"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="86"/>
        </Grid.RowDefinitions>

        <Border Grid.Row="0" Background="{Binding Panel}"
                BorderBrush="{Binding Border}" BorderThickness="0,0,0,1">
            <Grid Margin="16,0,10,0">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>

                <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                    <Border Width="26" Height="26" CornerRadius="7" Background="{Binding Accent}" Margin="0,0,10,0">
                        <TextBlock Text="JC" Foreground="{Binding AccentText}" FontSize="11"
                                   FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <TextBlock x:Name="AppTitle" Text="JUNKCLEANER" FontSize="14" FontWeight="Bold"
                               Foreground="{Binding Title}" VerticalAlignment="Center"/>
                    <TextBlock x:Name="AppTagline" Text="" FontSize="11.5" Foreground="{Binding Muted}"
                               Margin="10,1,0,0" VerticalAlignment="Center"/>
                </StackPanel>

                <StackPanel Grid.Column="1" Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
                    <Border x:Name="DryBadge" Style="{StaticResource Badge}">
                        <TextBlock x:Name="DryBadgeText" FontSize="10" FontWeight="SemiBold"/>
                    </Border>
                    <Border x:Name="AdminBadge" Style="{StaticResource Badge}">
                        <TextBlock x:Name="AdminBadgeText" FontSize="10" FontWeight="SemiBold"/>
                    </Border>
                    <Border x:Name="SelectedBadge" Style="{StaticResource Badge}">
                        <TextBlock x:Name="SelectedBadgeText" FontSize="10" FontWeight="SemiBold"/>
                    </Border>
                    <Border x:Name="RiskBadge" Style="{StaticResource Badge}" Visibility="Collapsed">
                        <TextBlock x:Name="RiskBadgeText" FontSize="10" FontWeight="SemiBold"/>
                    </Border>
                </StackPanel>

                <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="ElevateButton" Style="{StaticResource GhostButton}" FontSize="11.5"
                            Foreground="{Binding Warning}" Visibility="Collapsed"/>
                    <Border x:Name="TitleSeparator" Width="1" Height="20" Background="{Binding Border}" Margin="8,0"/>
                    <Button x:Name="MinButton" Style="{StaticResource IconButton}" Content="&#xE921;" ToolTip="Minimize"/>
                    <Button x:Name="MaxButton" Style="{StaticResource IconButton}" Content="&#xE922;" ToolTip="Maximize"/>
                    <Button x:Name="CloseButton" Style="{StaticResource CloseIconButton}" Content="&#xE8BB;" ToolTip="Close"/>
                </StackPanel>
            </Grid>
        </Border>

        <Grid Grid.Row="1">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="268"/>
                <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>

            <Border Grid.Column="0" Background="{Binding Panel}"
                    BorderBrush="{Binding Border}" BorderThickness="0,0,1,0">
                <Grid Margin="14,16,14,14">
                    <Grid.RowDefinitions>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="*"/>
                        <RowDefinition Height="Auto"/>
                    </Grid.RowDefinitions>
                    <TextBlock x:Name="SidebarTitle" FontSize="10.5" FontWeight="Bold"
                               Foreground="{Binding Muted}"/>
                    <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"
                                  Margin="0,10,0,8">
                        <StackPanel x:Name="CategoryList"/>
                    </ScrollViewer>
                    <StackPanel Grid.Row="2">
                        <Border Height="1" Background="{Binding Border}" Margin="0,0,0,12"/>
                        <TextBlock x:Name="SidebarOtherTitle" FontSize="10.5" FontWeight="Bold"
                                   Foreground="{Binding Muted}" Margin="0,0,0,8"/>
                        <Border x:Name="CustomNav" CornerRadius="7" Padding="9,8" Cursor="Hand"
                                BorderThickness="3,0,0,0" BorderBrush="Transparent" Background="Transparent">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <TextBlock x:Name="CustomNavText" FontSize="12.5" Foreground="{Binding Text}"
                                           VerticalAlignment="Center"/>
                                <TextBlock x:Name="CustomNavCount" Grid.Column="1" FontSize="11"
                                           Foreground="{Binding Muted}" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>
                    </StackPanel>
                </Grid>
            </Border>

            <Grid Grid.Column="1" Margin="22,16,22,0">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                </Grid.RowDefinitions>

                <Grid x:Name="Toolbar">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="300"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Border Background="{Binding PanelAlt}" BorderBrush="{Binding Border}"
                            BorderThickness="1" CornerRadius="7" Height="36" VerticalAlignment="Center">
                        <Grid>
                            <TextBlock x:Name="SearchPlaceholder" Text="" Foreground="{Binding Dim}"
                                       Margin="12,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
                            <TextBox x:Name="SearchBox" Background="Transparent" BorderThickness="0" Padding="11,7"
                                     FontSize="12.5" VerticalContentAlignment="Center"/>
                        </Grid>
                    </Border>
                    <Button x:Name="PresetButton" Grid.Column="1" Style="{StaticResource BaseButton}"
                            Margin="10,0,0,0" Height="36" Padding="14,6"/>
                    <Button x:Name="SelectAllButton" Grid.Column="2" Style="{StaticResource GhostButton}"
                            Margin="6,0,0,0" Height="36" Padding="10,6" FontSize="11.5"/>
                    <Button x:Name="SelectNoneButton" Grid.Column="3" Style="{StaticResource GhostButton}"
                            Margin="2,0,0,0" Height="36" Padding="10,6" FontSize="11.5"/>
                    <TextBlock x:Name="ToastText" Grid.Column="4" HorizontalAlignment="Right" VerticalAlignment="Center"
                               FontSize="11" Foreground="{Binding Muted}" Margin="12,0,0,0"
                               TextTrimming="CharacterEllipsis"/>
                </Grid>

                <Grid Grid.Row="1" Margin="0,20,0,0">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel>
                        <TextBlock x:Name="ViewTitle" FontSize="18" FontWeight="Bold"
                                   Foreground="{Binding Title}"/>
                        <TextBlock x:Name="ViewSubtitle" FontSize="11.5" Foreground="{Binding Muted}"
                                   Margin="0,4,0,0"/>
                    </StackPanel>
                    <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Bottom">
                        <TextBlock x:Name="ViewCount" FontSize="11" Foreground="{Binding Muted}"
                                   VerticalAlignment="Center" Margin="0,0,10,0"/>
                        <Button x:Name="AddFolderButton" Style="{StaticResource PrimaryButton}" FontSize="11.5"
                                Padding="12,6" Visibility="Collapsed"/>
                    </StackPanel>
                </Grid>

                <ScrollViewer x:Name="OptionsScroll" Grid.Row="2" VerticalScrollBarVisibility="Auto"
                              HorizontalScrollBarVisibility="Disabled" Margin="0,12,0,0">
                    <StackPanel x:Name="OptionsPanel"/>
                </ScrollViewer>
            </Grid>
        </Grid>

        <Border Grid.Row="2" Background="{Binding Panel}"
                BorderBrush="{Binding Border}" BorderThickness="0,1,0,0">
            <Grid Margin="20,11">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>

                <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                    <ToggleButton x:Name="DryToggle" Style="{StaticResource PillToggle}" Margin="0,0,8,0">
                        <StackPanel>
                            <TextBlock x:Name="DryLabel" Text="" FontSize="10" Foreground="{Binding Muted}"/>
                            <TextBlock x:Name="DryValue" Text="" FontSize="13" FontWeight="SemiBold"
                                       Foreground="{Binding Warning}"/>
                        </StackPanel>
                    </ToggleButton>
                    <ToggleButton x:Name="RestoreToggle" Style="{StaticResource PillToggle}" Margin="0,0,8,0">
                        <StackPanel>
                            <TextBlock x:Name="RestoreLabel" Text="" FontSize="10" Foreground="{Binding Muted}"/>
                            <TextBlock x:Name="RestoreValue" Text="" FontSize="13" FontWeight="SemiBold"
                                       Foreground="{Binding Success}"/>
                        </StackPanel>
                    </ToggleButton>
                    <ToggleButton x:Name="LogToggle" Style="{StaticResource PillToggle}">
                        <StackPanel>
                            <TextBlock x:Name="LogLabel" Text="" FontSize="10" Foreground="{Binding Muted}"/>
                            <TextBlock x:Name="LogValue" Text="" FontSize="13" FontWeight="SemiBold"
                                       Foreground="{Binding Accent}"/>
                        </StackPanel>
                    </ToggleButton>
                </StackPanel>

                <StackPanel Grid.Column="1" Margin="18,0" VerticalAlignment="Center">
                    <TextBlock x:Name="SelectionText" FontSize="12.5" FontWeight="SemiBold"
                               Foreground="{Binding Text}"/>
                    <TextBlock x:Name="FooterHint" FontSize="10.5" Foreground="{Binding Muted}"
                               Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
                </StackPanel>

                <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="ThemeButton" Style="{StaticResource GhostButton}" FontSize="11.5"/>
                    <Button x:Name="LanguageButton" Style="{StaticResource GhostButton}" FontSize="11.5"/>
                    <Button x:Name="SettingsButton" Style="{StaticResource GhostButton}" FontSize="11.5"/>
                    <Button x:Name="RunButton" Style="{StaticResource PrimaryButton}" Height="46" MinWidth="150"
                            Margin="10,0,0,0" FontSize="13"/>
                </StackPanel>
            </Grid>
        </Border>
    </Grid>
</Window>
'@
