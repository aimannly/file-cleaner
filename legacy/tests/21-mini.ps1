$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$log = 'D:\project\file cleaner\.testout\mini.log'
Remove-Item $log -ErrorAction SilentlyContinue
function L([string]$m) { Add-Content -LiteralPath $log -Value ((Get-Date -Format 'HH:mm:ss.fff') + ' ' + $m) -Encoding UTF8 }

L 'start'
$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="MiniTest" Width="400" Height="300" WindowStyle="None"
        WindowStartupLocation="CenterScreen">
    <WindowChrome.WindowChrome>
        <WindowChrome CaptionHeight="40" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0"/>
    </WindowChrome.WindowChrome>
    <Grid Background="#202020">
        <TextBlock Text="hello" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </Grid>
</Window>
'@
$w = [System.Windows.Markup.XamlReader]::Parse($xaml)
L 'parsed'
$app = New-Object System.Windows.Application
$app.ShutdownMode = 'OnMainWindowClose'
$app.MainWindow = $w
L 'app created'
$w.Show()
L ('shown visible=' + $w.IsVisible + ' handle=' + $w.IsLoaded)
$t = New-Object System.Windows.Threading.DispatcherTimer
$t.Interval = [TimeSpan]::FromMilliseconds(1500)
$t.Add_Tick({ $t.Stop(); L 'closing'; $w.Close() })
$t.Start()
L 'pre-run'
[void]$app.Run()
L 'post-run'
