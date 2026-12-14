$ErrorActionPreference = 'Stop'
$parts = 'D:\project\file cleaner\src\parts'
. (Join-Path $parts '10-i18n.ps1')
. (Join-Path $parts '11-gui-strings.ps1')
. (Join-Path $parts '20-core.ps1')
. (Join-Path $parts '40-wpf.ps1')
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Resolve-Theme -Key 'opencode'
$app = New-Object System.Windows.Application
$xaml = $script:MainXaml.Replace('__THEME__', (New-ThemeBrushXaml))
$w = [System.Windows.Markup.XamlReader]::Parse($xaml)
$palette = Get-ThemePalette
foreach ($entry in $script:RoleBrushKeys.GetEnumerator()) {
    $hex = $palette[$entry.Key]
    $color = [System.Windows.Media.ColorConverter]::ConvertFromString($hex)
    Write-Host ('KEY=' + $entry.Value + ' HEX=' + $hex + ' COLOR_TYPE=' + $color.GetType().FullName)
    $brush = New-Object System.Windows.Media.SolidColorBrush($color)
    Write-Host ('  BRUSH=' + $brush.GetType().FullName + ' COLOR=' + $brush.Color)
    try {
        $w.Resources[$entry.Value] = $brush
        Write-Host '  ASSIGN_OK'
    } catch {
        Write-Host ('  ASSIGN_FAIL=' + $_.Exception.Message)
        break
    }
}
