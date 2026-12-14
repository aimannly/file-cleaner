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
      <Setter Property="FontSize" Value="18"/>
    </Style>
  </Window.Resources>
  <Grid Background="{DynamicResource BgBrush}">
    <TextBlock x:Name="Label" Text="Halo" HorizontalAlignment="Center" VerticalAlignment="Center"/>
  </Grid>
</Window>
"@
$app = New-Object System.Windows.Application
$w = [System.Windows.Markup.XamlReader]::Parse($x)
Write-Host 'PARSE_OK'
function New-Brush([string]$hex) {
  $c = [System.Windows.Media.ColorConverter]::ConvertFromString($hex)
  return New-Object System.Windows.Media.SolidColorBrush($c)
}
try {
  $w.Resources['TextBrush'] = New-Brush '#FF00FF00'
  Write-Host 'REPLACE_TEXT_OK'
} catch { Write-Host ('REPLACE_TEXT_FAIL=' + $_.Exception.Message) }
try {
  $w.Resources['BgBrush'] = New-Brush '#FF220022'
  Write-Host 'REPLACE_BG_OK'
} catch { Write-Host ('REPLACE_BG_FAIL=' + $_.Exception.Message) }
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(500)
$timer.Add_Tick({ $timer.Stop(); $w.Close() })
$timer.Start()
$app.ShutdownMode = 'OnMainWindowClose'
$app.Run($w) | Out-Null
Write-Host 'RUN_OK'
