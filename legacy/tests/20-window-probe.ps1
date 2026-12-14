param([string]$Target = 'D:\project\file cleaner\JunkCleaner.ps1')

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class WinProbe
{
    private delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumProc cb, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);

    [DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowTextW(IntPtr hWnd, StringBuilder sb, int max);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassNameW(IntPtr hWnd, StringBuilder sb, int max);

    public static List<string> List(uint processId)
    {
        var results = new List<string>();
        EnumWindows((h, l) =>
        {
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            if (pid != processId) return true;
            var title = new StringBuilder(512);
            GetWindowTextW(h, title, 512);
            var cls = new StringBuilder(256);
            GetClassNameW(h, cls, 256);
            results.Add((IsWindowVisible(h) ? "VISIBLE" : "hidden ") + " | " + cls + " | [" + title + "]");
            return true;
        }, IntPtr.Zero);
        return results;
    }
}
'@

$p = Start-Process -FilePath 'powershell.exe' -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',$Target -PassThru
for ($i = 0; $i -lt 10; $i++) {
    Start-Sleep -Milliseconds 800
    if ($p.HasExited) { break }
    $list = [WinProbe]::List([uint32]$p.Id)
    if ($list.Count -gt 0) {
        Write-Host ('t=' + (($i + 1) * 0.8) + 's  windows=' + $list.Count)
        foreach ($w in $list) { Write-Host ('   ' + $w) }
        if (@($list | Where-Object { $_ -like 'VISIBLE*' }).Count -gt 0) { break }
    }
}
Write-Host ('Exited: ' + $p.HasExited)
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
