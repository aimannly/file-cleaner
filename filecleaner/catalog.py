"""Cleanup catalog: 52 options in 8 categories.

Ported from the legacy JunkCleaner catalog without behavioral changes. Option names and descriptions are Indonesian;
English text lives in :mod:`filecleaner.i18n` (``OPTION_TEXT_EN``).

Each option declares one :class:`OperationKind` plus the parameters that kind
accepts. Handlers that execute the kinds live in :mod:`filecleaner.engine`.
"""

from __future__ import annotations

from .models import (
    KIND_SPECS,
    ActionSpec,
    Category,
    OperationKind,
    Option,
    Preset,
    Safety,
)

CATEGORIES: tuple[Category, ...] = (
    Category(
        id="cat-1",
        title="File Sementara & Log Sistem",
        options=(
            Option(
                id="user_temp",
                name="User Temp",
                description=(
                    "Menghapus file sementara milik pengguna aktif. File yang sedang dipakai "
                    "aplikasi akan dilewati."
                ),
                safety=Safety.VERY_SAFE,
                presets=("daily", "gaming", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%TEMP%",),
                    },
                ),
            ),
            Option(
                id="win_temp",
                name="Windows System Temp",
                description="Menghapus file sementara tingkat sistem dan sisa ekstraksi installer.",
                safety=Safety.VERY_SAFE,
                presets=("daily", "gaming", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%SystemRoot%\\Temp",),
                    },
                ),
            ),
            Option(
                id="prefetch",
                name="Windows Prefetch",
                description=(
                    "Menghapus cache percepatan aplikasi. Windows membangun ulang; aplikasi terasa "
                    "lebih lambat saat pertama dibuka."
                ),
                safety=Safety.SAFE,
                presets=("gaming", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%SystemRoot%\\Prefetch",),
                    },
                ),
            ),
            Option(
                id="wer_cache",
                name="Windows Error Reporting",
                description="Menghapus arsip dan antrean laporan error aplikasi.",
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%ProgramData%\\Microsoft\\Windows\\WER\\ReportArchive",
                            "%ProgramData%\\Microsoft\\Windows\\WER\\ReportQueue",
                            "%LOCALAPPDATA%\\Microsoft\\Windows\\WER",
                        ),
                    },
                ),
            ),
            Option(
                id="crash_dumps",
                name="Crash Dumps & Minidumps",
                description=(
                    "Menghapus rekaman memori saat BSOD atau aplikasi crash. Berguna untuk "
                    "analisis; hapus jika tidak dibutuhkan."
                ),
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%SystemRoot%\\Minidump", "%LOCALAPPDATA%\\CrashDumps"),
                        "DeletePaths": ("%SystemRoot%\\MEMORY.DMP",),
                    },
                ),
            ),
            Option(
                id="cbs_dism_logs",
                name="CBS & DISM Logs",
                description="Menghapus log pemeliharaan CBS dan DISM yang menumpuk.",
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%SystemRoot%\\Logs\\CBS", "%SystemRoot%\\Logs\\DISM"),
                    },
                ),
            ),
            Option(
                id="chkdsk_files",
                name="Sisa File Chkdsk",
                description=(
                    "Menghapus fragmen *.CHK di root drive dan folder found.000. Folder found.000 "
                    "dapat berisi file hasil pemulihan chkdsk yang masih dibutuhkan; periksa "
                    "isinya sebelum menghapus."
                ),
                safety=Safety.ADVANCED,
                presets=(),
                action=ActionSpec(
                    OperationKind.DELETE_FILES,
                    {
                        "Paths": ("%SystemDrive%\\*.CHK",),
                        "DeletePaths": ("%SystemDrive%\\found.000",),
                    },
                ),
            ),
            Option(
                id="defender_cache",
                name="Windows Defender Scan History",
                description=(
                    "Menghapus riwayat hasil pemindaian dan cache sementara Windows Defender."
                ),
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%ProgramData%\\Microsoft\\Windows Defender\\Scans\\History\\Results\\Quick",
                            "%ProgramData%\\Microsoft\\Windows Defender\\Scans\\History\\Results\\Resource",
                        ),
                    },
                ),
            ),
        ),
    ),
    Category(
        id="cat-2",
        title="Windows Update & Komponen Sistem",
        options=(
            Option(
                id="win_update_cache",
                name="Windows Update Download Cache",
                description=(
                    "Menghentikan sementara wuauserv dan BITS, menghapus cache update, lalu "
                    "menyalakan kembali layanan yang sebelumnya berjalan."
                ),
                safety=Safety.SAFE,
                presets=("deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%SystemRoot%\\SoftwareDistribution\\Download",),
                        "StopServices": ("wuauserv", "bits"),
                    },
                ),
            ),
            Option(
                id="delivery_opt",
                name="Delivery Optimization Cache",
                description="Menghapus cache distribusi update peer-to-peer Windows.",
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%SystemRoot%\\SoftwareDistribution\\DeliveryOptimization",),
                        "StopServices": ("DoSvc",),
                    },
                ),
            ),
            Option(
                id="dism_cleanup",
                name="DISM Component Store Cleanup",
                description=(
                    "Membersihkan komponen lama di WinSxS. Proses ini bisa memakan waktu lama."
                ),
                safety=Safety.SAFE,
                presets=("deep",),
                action=ActionSpec(
                    OperationKind.DISM,
                    {
                        "Arguments": ("/online", "/Cleanup-Image", "/StartComponentCleanup"),
                    },
                ),
            ),
        ),
    ),
    Category(
        id="cat-3",
        title="Grafis, Shader & Cache Tampilan",
        options=(
            Option(
                id="dx_shader",
                name="DirectX Shader Cache",
                description=(
                    "Menghapus kompilasi shader DirectX lama untuk mengatasi stutter pada game "
                    "DirectX 11/12."
                ),
                safety=Safety.SAFE,
                presets=("gaming", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%LOCALAPPDATA%\\D3DSCache",),
                    },
                ),
            ),
            Option(
                id="nvidia_shader",
                name="NVIDIA GPU Shader Cache",
                description=(
                    "Menghapus cache shader driver NVIDIA setelah update driver atau patch game."
                ),
                safety=Safety.SAFE,
                presets=("gaming", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\NVIDIA\\DXCache",
                            "%LOCALAPPDATA%\\NVIDIA\\GLCache",
                            "%ProgramData%\\NVIDIA Corporation\\NV_Cache",
                        ),
                    },
                ),
            ),
            Option(
                id="amd_shader",
                name="AMD Radeon Shader Cache",
                description=(
                    "Menghapus cache shader driver AMD agar shader game dikompilasi ulang dengan "
                    "bersih."
                ),
                safety=Safety.SAFE,
                presets=("gaming", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%LOCALAPPDATA%\\AMD\\DxCache", "%LOCALAPPDATA%\\AMD\\GLCache"),
                    },
                ),
            ),
            Option(
                id="intel_shader",
                name="Intel Graphics Shader Cache",
                description="Membersihkan cache shader grafis Intel UHD, Iris Xe, dan Arc.",
                safety=Safety.SAFE,
                presets=("gaming", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%USERPROFILE%\\AppData\\LocalLow\\Intel\\ShaderCache",),
                    },
                ),
            ),
            Option(
                id="font_cache",
                name="Windows Font Cache",
                description=(
                    "Menghapus cache font setelah menghentikan sementara layanan FontCache."
                ),
                safety=Safety.SAFE,
                presets=("deep",),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%SystemRoot%\\ServiceProfiles\\LocalService\\AppData\\Local\\FontCache",
                        ),
                        "StopServices": ("FontCache",),
                    },
                ),
            ),
        ),
    ),
    Category(
        id="cat-4",
        title="Jaringan, Store & Aplikasi Bawaan",
        options=(
            Option(
                id="flush_dns",
                name="DNS Resolver Cache",
                description=(
                    "Menyegarkan cache DNS lokal untuk memperbaiki koneksi atau alamat situs yang "
                    "berubah."
                ),
                safety=Safety.VERY_SAFE,
                presets=("daily", "gaming", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.DNS_CACHE,
                ),
            ),
            Option(
                id="arp_netbios",
                name="ARP & NetBIOS Cache",
                description=(
                    "Menyegarkan tabel ARP dan cache nama NetBIOS. nbtstat -RR dilewati bila tidak "
                    "ada WINS."
                ),
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep"),
                action=ActionSpec(
                    OperationKind.EXTERNAL_SEQUENCE,
                    {
                        "Commands": (
                            {"File": "arp.exe", "Args": ("-d", "*")},
                            {"File": "nbtstat.exe", "Args": ("-R",)},
                            {"File": "nbtstat.exe", "Args": ("-RR",), "Optional": True},
                        ),
                    },
                ),
            ),
            Option(
                id="bits_winhttp",
                name="BITS Transfer Queue",
                description=(
                    "Menghapus antrean transfer BITS yang macet. Transfer yang sedang berjalan akan "
                    "terputus."
                ),
                safety=Safety.SAFE,
                presets=("deep",),
                action=ActionSpec(
                    OperationKind.DELETE_FILES,
                    {
                        "Paths": ("%ProgramData%\\Microsoft\\Network\\Downloader\\qmgr*.dat",),
                        "StopServices": ("bits",),
                    },
                ),
            ),
            Option(
                id="ms_store_cache",
                name="Microsoft Store LocalCache",
                description=(
                    "Menghapus cache sementara Microsoft Store tanpa mengubah akun atau aplikasi "
                    "terinstal."
                ),
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\Packages\\Microsoft.WindowsStore_8wekyb3d8bbwe\\LocalCache",
                        ),
                    },
                ),
            ),
            Option(
                id="ms_teams_cache",
                name="Microsoft Teams Cache",
                description=(
                    "Membersihkan cache media dan skrip Teams Classic maupun New Teams tanpa "
                    "menghapus akun login."
                ),
                safety=Safety.SAFE,
                presets=("deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%APPDATA%\\Microsoft\\Teams\\Cache",
                            "%APPDATA%\\Microsoft\\Teams\\Code Cache",
                            "%APPDATA%\\Microsoft\\Teams\\GPUCache",
                            "%LOCALAPPDATA%\\Packages\\MSTeams_8wekyb3d8bbwe\\LocalCache",
                        ),
                    },
                ),
            ),
            Option(
                id="onedrive_cache",
                name="OneDrive Diagnostic Logs",
                description=(
                    "Menghapus log diagnostik OneDrive. File cloud dan dokumen lokal tidak "
                    "disentuh."
                ),
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%LOCALAPPDATA%\\Microsoft\\OneDrive\\logs",),
                    },
                ),
            ),
            Option(
                id="widgets_webview2",
                name="Windows Widgets & WebView2",
                description="Membersihkan cache panel Widgets Windows 11 dan runtime WebView2.",
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\Packages\\MicrosoftWindows.Client.WebExperience_cw5n1h2txyewy\\LocalCache",
                        ),
                    },
                ),
            ),
        ),
    ),
    Category(
        id="cat-5",
        title="Cache Browser Web",
        options=(
            Option(
                id="chrome_cache",
                name="Google Chrome Cache",
                description=(
                    "Menghapus Cache dan Code Cache semua profil Chrome. Bookmark dan kata sandi "
                    "tetap aman."
                ),
                safety=Safety.VERY_SAFE,
                presets=("daily", "gaming", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\Google\\Chrome\\User Data\\*\\Cache",
                            "%LOCALAPPDATA%\\Google\\Chrome\\User Data\\*\\Code Cache",
                        ),
                    },
                ),
            ),
            Option(
                id="edge_cache",
                name="Microsoft Edge Cache",
                description=(
                    "Menghapus Cache dan Code Cache semua profil Edge tanpa menyentuh sesi login."
                ),
                safety=Safety.VERY_SAFE,
                presets=("daily", "gaming", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\Microsoft\\Edge\\User Data\\*\\Cache",
                            "%LOCALAPPDATA%\\Microsoft\\Edge\\User Data\\*\\Code Cache",
                        ),
                    },
                ),
            ),
            Option(
                id="firefox_cache",
                name="Mozilla Firefox Cache",
                description="Menghapus cache2 dan startupCache semua profil Firefox.",
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\Mozilla\\Firefox\\Profiles\\*\\cache2",
                            "%LOCALAPPDATA%\\Mozilla\\Firefox\\Profiles\\*\\startupCache",
                        ),
                    },
                ),
            ),
            Option(
                id="brave_cache",
                name="Brave Browser Cache",
                description="Menghapus Cache dan Code Cache semua profil Brave.",
                safety=Safety.VERY_SAFE,
                presets=("deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\BraveSoftware\\Brave-Browser\\User Data\\*\\Cache",
                            "%LOCALAPPDATA%\\BraveSoftware\\Brave-Browser\\User Data\\*\\Code Cache",
                        ),
                    },
                ),
            ),
            Option(
                id="opera_cache",
                name="Opera & Opera GX Cache",
                description="Menghapus cache sementara Opera dan Opera GX.",
                safety=Safety.VERY_SAFE,
                presets=("deep",),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\Opera Software\\Opera Stable\\Cache",
                            "%LOCALAPPDATA%\\Opera Software\\Opera GX Stable\\Cache",
                        ),
                    },
                ),
            ),
            Option(
                id="vivaldi_cache",
                name="Vivaldi Browser Cache",
                description="Menghapus Cache dan Code Cache browser Vivaldi.",
                safety=Safety.VERY_SAFE,
                presets=("deep",),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\Vivaldi\\User Data\\*\\Cache",
                            "%LOCALAPPDATA%\\Vivaldi\\User Data\\*\\Code Cache",
                        ),
                    },
                ),
            ),
        ),
    ),
    Category(
        id="cat-6",
        title="Aplikasi Populer, Gaming & Developer",
        options=(
            Option(
                id="discord_cache",
                name="Discord Cache",
                description=(
                    "Menghapus cache gambar dan video sementara Discord tanpa mengeluarkan akun."
                ),
                safety=Safety.VERY_SAFE,
                presets=("gaming", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%APPDATA%\\discord\\Cache",
                            "%APPDATA%\\discord\\Code Cache",
                            "%APPDATA%\\discord\\GPUCache",
                        ),
                    },
                ),
            ),
            Option(
                id="spotify_cache",
                name="Spotify Cache",
                description="Membersihkan cache browser internal dan data sementara Spotify.",
                safety=Safety.SAFE,
                presets=("deep",),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\Spotify\\Browser\\Cache",
                            "%LOCALAPPDATA%\\Spotify\\Data",
                        ),
                    },
                ),
            ),
            Option(
                id="steam_cache",
                name="Steam Cache",
                description=(
                    "Menghapus cache toko dan browser internal Steam. Game dan save data tetap "
                    "aman."
                ),
                safety=Safety.VERY_SAFE,
                presets=("gaming", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\Steam\\htmlcache",
                            "%ProgramFiles(x86)%\\Steam\\appcache\\httpcache",
                        ),
                    },
                ),
            ),
            Option(
                id="epic_cache",
                name="Epic Games Launcher Webcache",
                description=(
                    "Membersihkan cache browser toko Epic Games Launcher tanpa menyentuh game "
                    "terinstal."
                ),
                safety=Safety.VERY_SAFE,
                presets=("gaming", "deep"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%LOCALAPPDATA%\\EpicGamesLauncher\\Saved\\webcache*",),
                    },
                ),
            ),
            Option(
                id="vscode_cache",
                name="Visual Studio Code Cache",
                description=(
                    "Menghapus cache V8 dan GPU VS Code. Ekstensi dan pengaturan tetap aman."
                ),
                safety=Safety.VERY_SAFE,
                presets=("deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%APPDATA%\\Code\\Cache",
                            "%APPDATA%\\Code\\CachedData",
                            "%APPDATA%\\Code\\GPUCache",
                        ),
                    },
                ),
            ),
            Option(
                id="npm_yarn_pip",
                name="NPM, Yarn & Pip Cache",
                description=(
                    "Menghapus cache unduhan paket NPM, Yarn, dan Pip. Unduhan berikutnya akan "
                    "lebih lambat."
                ),
                safety=Safety.SAFE,
                presets=("dev",),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%LOCALAPPDATA%\\npm-cache",
                            "%LOCALAPPDATA%\\Yarn\\Cache",
                            "%LOCALAPPDATA%\\pip\\cache",
                        ),
                    },
                ),
            ),
            Option(
                id="adobe_cache",
                name="Adobe Media Cache",
                description=(
                    "Membersihkan media cache Adobe Premiere Pro, After Effects, dan Media Encoder."
                ),
                safety=Safety.SAFE,
                presets=("deep",),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%APPDATA%\\Adobe\\Common\\Media Cache Files",
                            "%APPDATA%\\Adobe\\Common\\Media Cache",
                        ),
                    },
                ),
            ),
            Option(
                id="java_dotnet_cache",
                name="Java & .NET Cache",
                description="Menghapus cache Java Deployment dan NuGet v3.",
                safety=Safety.VERY_SAFE,
                presets=("deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": (
                            "%USERPROFILE%\\AppData\\LocalLow\\Sun\\Java\\Deployment\\cache",
                            "%LOCALAPPDATA%\\NuGet\\v3-cache",
                        ),
                    },
                ),
            ),
        ),
    ),
    Category(
        id="cat-7",
        title="Privasi Ringan & Utilitas Windows",
        options=(
            Option(
                id="recent_jumplists",
                name="Recent Files & Jump Lists",
                description=(
                    "Menghapus pintasan file terakhir dan Jump List Taskbar. Dokumen asli tetap "
                    "utuh."
                ),
                safety=Safety.SAFE,
                presets=("deep",),
                action=ActionSpec(
                    OperationKind.DELETE_FILES,
                    {
                        "Paths": (
                            "%APPDATA%\\Microsoft\\Windows\\Recent\\*.*",
                            "%APPDATA%\\Microsoft\\Windows\\Recent\\AutomaticDestinations\\*.*",
                            "%APPDATA%\\Microsoft\\Windows\\Recent\\CustomDestinations\\*.*",
                        ),
                    },
                ),
            ),
            Option(
                id="clipboard_clear",
                name="Kosongkan Clipboard",
                description=(
                    "Menghapus data teks atau gambar yang tersimpan sementara di clipboard."
                ),
                safety=Safety.VERY_SAFE,
                presets=("daily", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.CLIPBOARD,
                ),
            ),
            Option(
                id="run_explorer_history",
                name="Riwayat Run & Pencarian Explorer",
                description=(
                    "Menghapus riwayat dialog Run (Win+R) dan kotak pencarian File Explorer."
                ),
                safety=Safety.SAFE,
                presets=(),
                action=ActionSpec(
                    OperationKind.REGISTRY_VALUES,
                    {
                        "Paths": (
                            "HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\RunMRU",
                            "HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\WordWheelQuery",
                        ),
                    },
                ),
            ),
            Option(
                id="disk_cleanup",
                name="Windows Disk Cleanup",
                description=(
                    "Menjalankan utilitas resmi cleanmgr.exe dengan preset /verylowdisk. Proses "
                    "dapat memunculkan progress GUI."
                ),
                safety=Safety.VERY_SAFE,
                presets=("deep",),
                action=ActionSpec(
                    OperationKind.CLEANMGR,
                ),
            ),
            Option(
                id="storage_sense",
                name="Storage Sense Trigger",
                description="Memicu tugas pembersihan bawaan Storage Sense Windows.",
                safety=Safety.VERY_SAFE,
                presets=("deep",),
                action=ActionSpec(
                    OperationKind.SCHEDULED_TASK,
                    {
                        "TaskPath": ("\\Microsoft\\Windows\\DiskCleanup\\",),
                    },
                ),
            ),
            Option(
                id="standby_ram",
                name="Trim Working Set Proses",
                description=(
                    "Memangkas working set proses latar belakang. Ini BUKAN pembersihan cache RAM "
                    "standby dan dapat memicu paging."
                ),
                safety=Safety.SAFE,
                presets=("gaming", "deep", "dev"),
                action=ActionSpec(
                    OperationKind.TRIM_WORKING_SET,
                ),
            ),
        ),
    ),
    Category(
        id="cat-8",
        title="LANJUTAN - Berisiko Tinggi",
        options=(
            Option(
                id="win_setup_temp",
                name="Windows Setup & Upgrade Temp",
                description=(
                    "Menghapus folder sisa upgrade Windows dan log Panther. Dapat merusak upgrade "
                    "yang masih tertunda."
                ),
                safety=Safety.ADVANCED,
                presets=(),
                action=ActionSpec(
                    OperationKind.DELETE_PATHS,
                    {
                        "Paths": ("%SystemDrive%\\$WINDOWS.~BT", "%SystemDrive%\\$Windows.~WS"),
                        "DeleteFiles": ("%SystemRoot%\\Panther\\*.log",),
                    },
                ),
            ),
            Option(
                id="event_logs",
                name="Windows Event Viewer Logs",
                description=(
                    "Menghapus log Application, System, dan Setup. Jejak diagnostik dan forensik "
                    "hilang permanen."
                ),
                safety=Safety.ADVANCED,
                presets=(),
                action=ActionSpec(
                    OperationKind.EVENT_LOGS,
                    {
                        "Logs": ("Application", "System", "Setup"),
                    },
                ),
            ),
            Option(
                id="dism_resetbase",
                name="DISM ResetBase",
                description=(
                    "Menghapus backup komponen update lama secara permanen. Update lama tidak bisa "
                    "di-uninstall setelah ini."
                ),
                safety=Safety.ADVANCED,
                presets=(),
                action=ActionSpec(
                    OperationKind.DISM,
                    {
                        "Arguments": (
                            "/online",
                            "/Cleanup-Image",
                            "/StartComponentCleanup",
                            "/ResetBase",
                        ),
                    },
                ),
            ),
            Option(
                id="catroot2_reset",
                name="Catroot2 Cache Reset",
                description=(
                    "Menghentikan cryptsvc lalu mengganti nama folder catroot2 menjadi "
                    "catroot2.old_<waktu>. Folder baru dibuat otomatis oleh Windows."
                ),
                safety=Safety.ADVANCED,
                presets=(),
                action=ActionSpec(
                    OperationKind.CATROOT2,
                ),
            ),
            Option(
                id="installer_patch_cache",
                name="Windows Installer Patch Cache",
                description=(
                    "Menghapus cache patch MSI. Repair atau uninstall aplikasi tertentu bisa "
                    "meminta source installer."
                ),
                safety=Safety.ADVANCED,
                presets=(),
                action=ActionSpec(
                    OperationKind.CLEAR_FOLDER,
                    {
                        "Paths": ("%SystemRoot%\\Installer\\$PatchCache$\\Managed",),
                    },
                ),
            ),
            Option(
                id="search_index",
                name="Windows Search Index",
                description=(
                    "Menghapus database Windows.edb. Pencarian Windows bisa kosong sampai indeks "
                    "selesai dibangun ulang."
                ),
                safety=Safety.ADVANCED,
                presets=(),
                action=ActionSpec(
                    OperationKind.DELETE_PATHS,
                    {
                        "Paths": (
                            "%ProgramData%\\Microsoft\\Search\\Data\\Applications\\Windows\\Windows.edb",
                        ),
                        "StopServices": ("WSearch",),
                    },
                ),
            ),
            Option(
                id="thumb_cache",
                name="Explorer Thumbnail Cache",
                description=(
                    "Menutup File Explorer sementara untuk menghapus thumbcache. Semua jendela "
                    "Explorer akan tertutup."
                ),
                safety=Safety.ADVANCED,
                presets=(),
                action=ActionSpec(
                    OperationKind.EXPLORER_CACHE,
                    {
                        "Patterns": (
                            "%LOCALAPPDATA%\\Microsoft\\Windows\\Explorer\\thumbcache_*.db",
                        ),
                    },
                ),
            ),
            Option(
                id="icon_cache",
                name="Explorer Icon Cache",
                description=(
                    "Menutup File Explorer sementara untuk menghapus iconcache. Semua jendela "
                    "Explorer akan tertutup."
                ),
                safety=Safety.ADVANCED,
                presets=(),
                action=ActionSpec(
                    OperationKind.EXPLORER_CACHE,
                    {
                        "Patterns": (
                            "%LOCALAPPDATA%\\Microsoft\\Windows\\Explorer\\iconcache_*.db",
                            "%LOCALAPPDATA%\\IconCache.db",
                        ),
                    },
                ),
            ),
            Option(
                id="recycle_bin",
                name="Recycle Bin Semua Drive",
                description=(
                    "Mengosongkan Recycle Bin di semua drive secara permanen. File yang dihapus "
                    "tidak bisa dikembalikan."
                ),
                safety=Safety.ADVANCED,
                presets=(),
                action=ActionSpec(
                    OperationKind.RECYCLE_BIN,
                ),
            ),
        ),
    ),
)

PRESETS: tuple[Preset, ...] = (
    Preset(id="daily", name_key="preset_daily", description_key="preset_daily_desc"),
    Preset(id="gaming", name_key="preset_gaming", description_key="preset_gaming_desc"),
    Preset(id="deep", name_key="preset_deep", description_key="preset_deep_desc"),
    Preset(id="dev", name_key="preset_dev", description_key="preset_dev_desc"),
)

ALL_OPTIONS: tuple[Option, ...] = tuple(
    option for category in CATEGORIES for option in category.options
)

_OPTIONS_BY_ID: dict[str, Option] = {option.id: option for option in ALL_OPTIONS}
_PRESET_IDS = frozenset(preset.id for preset in PRESETS)


def get_option(option_id: str) -> Option:
    """Return the option with *option_id*; raises ``KeyError`` when unknown."""
    return _OPTIONS_BY_ID[option_id]


def safe_option_ids() -> tuple[str, ...]:
    """Ids of every option that is not in the advanced (high risk) tier."""
    return tuple(
        option.id for option in ALL_OPTIONS if option.safety is not Safety.ADVANCED
    )


def preset_option_ids(preset_id: str) -> tuple[str, ...]:
    """Ids selected by *preset_id*, excluding advanced options."""
    if preset_id not in _PRESET_IDS:
        raise KeyError(preset_id)
    return tuple(
        option.id
        for option in ALL_OPTIONS
        if option.safety is not Safety.ADVANCED and preset_id in option.presets
    )


def validate_catalog() -> None:
    """Raise ``ValueError`` when the catalog is internally inconsistent."""
    if len(CATEGORIES) != 8:
        raise ValueError(f"expected 8 categories, found {len(CATEGORIES)}")
    if len(ALL_OPTIONS) != 52:
        raise ValueError(f"expected 52 options, found {len(ALL_OPTIONS)}")
    seen: set[str] = set()
    for category in CATEGORIES:
        if not category.options:
            raise ValueError(f"category {category.id} has no options")
        for option in category.options:
            if option.id in seen:
                raise ValueError(f"duplicate option id: {option.id}")
            seen.add(option.id)
            if not option.name.strip() or not option.description.strip():
                raise ValueError(f"option {option.id} is missing text")
            unknown = set(option.presets) - _PRESET_IDS
            if unknown:
                raise ValueError(f"option {option.id} uses unknown presets: {sorted(unknown)}")
            spec = KIND_SPECS[option.action.kind]
            names = set(option.action.params)
            missing = spec.required - names
            unknown_params = names - spec.allowed
            if missing:
                raise ValueError(f"option {option.id} misses parameters: {sorted(missing)}")
            if unknown_params:
                raise ValueError(
                    f"option {option.id} has unknown parameters: {sorted(unknown_params)}"
                )
    for preset in PRESETS:
        if not preset_option_ids(preset.id):
            raise ValueError(f"preset {preset.id} selects no options")

