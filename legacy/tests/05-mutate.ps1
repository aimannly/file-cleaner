$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$x = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="T" Width="400" Height="220" WindowStyle="None">
  <Window.Resources>
    <SolidColorBrush x:Key="BgBrush" Color="#FF101014"/>
    <SolidColorBrush x:Key="TextBrush" Color="#FFF2A65A"/>
    <Style TargetType="TextBlock">
      <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
    </Style>
  </Window.Resources>
  <Grid Background="{DynamicResource BgBrush}">
    <TextBlock x:Name="Label" Text="Halo" HorizontalAlignment="Center" VerticalAlignment="Center"/>
  </Grid>
</Window>
"@
$app = New-Object System.Windows.Application
$w = [System.Windows.Markup.XamlReader]::Parse($x)
Write-Host ('BGFROZEN=' + $w.Resources['BgBrush'].IsFrozen + ' TEXTFROZEN=' + $w.Resources['TextBrush'].IsFrozen)
try {
  $w.Resources['BgBrush'].Color = [System.Windows.Media.Color]::FromRgb(34,0,34)
  Write-Host 'MUTATE_BG_OK'
} catch { Write-Host ('MUTATE_BG_FAIL=' + $_.Exception.Message) }
try {
  $w.Resources['TextBrush'].Color = [System.Windows.Media.Color]::FromRgb(0,255,0)
  Write-Host 'MUTATE_TEXT_OK'
} catch { Write-Host ('MUTATE_TEXT_FAIL=' + $_.Exception.Message) }
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(500)
$timer.Add_Tick({ $timer.Stop(); $w.Close() })
$timer.Start()
$app.ShutdownMode = 'OnMainWindowClose'
$app.Run($w) | Out-Null
Write-Host 'RUN_OK'
