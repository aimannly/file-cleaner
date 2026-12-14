#Requires -Version 5.1
<#
.SYNOPSIS
    Windows Junk Cleaner - GUI Edition (Windows 10/11+).

.DESCRIPTION
    Pembersih cache, log, shader, dan sampah sementara Windows dengan antarmuka
    WPF berjendela. Seluruh logika berjalan native di PowerShell; tidak ada file
    .BAT, server lokal, atau file pendamping.

    Default aman:
      - Mode DRY-RUN aktif (tidak menghapus apa pun).
      - System Restore Point aktif saat mode aktif.
      - Opsi berisiko memerlukan persetujuan eksplisit.
      - Folder kustom divalidasi dan junction/symlink ditolak.

    Tema dan bahasa disimpan di HKCU:\Software\JunkCleaner.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\JunkCleaner.ps1

.NOTES
    Jalankan di sesi desktop interaktif. Untuk tugas sistem, jalankan sebagai
    Administrator (tombol elevasi tersedia di header aplikasi).

    Parameter -LibraryMode hanya dipakai secara internal oleh runspace eksekusi
    agar fungsi engine dapat dimuat tanpa membuka jendela kedua.
#>
[CmdletBinding()]
param(
    [switch]$LibraryMode
)

$script:LibraryMode = [bool]$LibraryMode
$script:SelfPath = $PSCommandPath
if ([string]::IsNullOrWhiteSpace($script:SelfPath)) {
    try { $script:SelfPath = $MyInvocation.MyCommand.Path } catch { $script:SelfPath = $null }
}
