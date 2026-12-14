$ErrorActionPreference = 'Continue'
$log = 'D:\project\file cleaner\.testout\startup.log'
Remove-Item $log -ErrorAction SilentlyContinue

Add-Type -TypeDefinition @"
using System;
using System.Diagnostics;
using System.IO;
public static class StartupTrace
{
    private static readonly Stopwatch Sw = Stopwatch.StartNew();
    public static void Mark(string name)
    {
        try { File.AppendAllText(@"D:\project\file cleaner\.testout\startup.log", Sw.ElapsedMilliseconds + " ms  " + name + Environment.NewLine); } catch { }
    }
}
"@

[StartupTrace]::Mark('process-start')
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$target = 'D:\project\file cleaner\JunkCleaner.ps1'
. $target -LibraryMode
[StartupTrace]::Mark('dot-source done (' + [Math]::Round($sw.Elapsed.TotalMilliseconds) + 'ms)')
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
[StartupTrace]::Mark('wpf assemblies loaded')
Initialize-CleanerApp
[StartupTrace]::Mark('Initialize-CleanerApp')
$script:MainWindow = Initialize-MainWindow
[StartupTrace]::Mark('Initialize-MainWindow')
$script:WpfApp = New-Object System.Windows.Application
$script:WpfApp.ShutdownMode = 'OnMainWindowClose'
$script:WpfApp.MainWindow = $script:MainWindow
[StartupTrace]::Mark('Application created')
Initialize-Ui
[StartupTrace]::Mark('Initialize-Ui')
Update-UiTexts
[StartupTrace]::Mark('Update-UiTexts')
Build-Sidebar
[StartupTrace]::Mark('Build-Sidebar')
Update-SidebarState
[StartupTrace]::Mark('Update-SidebarState')
Update-OptionsView
[StartupTrace]::Mark('Update-OptionsView')
Update-Header
[StartupTrace]::Mark('Update-Header')
Update-Footer
[StartupTrace]::Mark('Update-Footer')
$script:MainWindow.Show()
[StartupTrace]::Mark('Show')
$script:MainWindow.UpdateLayout()
[StartupTrace]::Mark('UpdateLayout')
$script:MainWindow.Close()
