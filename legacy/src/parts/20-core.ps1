# ============================================================================
# THEMES & PREFERENCES
# ============================================================================

$script:PrefsKey = 'HKCU:\Software\JunkCleaner'
$script:ThemeKey = 'opencode'
$script:Lang = 'id'

$script:Themes = @(
    [pscustomobject]@{
        Key     = 'opencode'
        NameKey = 'theme_opencode'
        DescKey = 'theme_opencode_desc'
        Rgb     = @{
            bg = '#0B0B0D'; panel = '#151518'; border = '#2B2B31'; accent = '#F2A65A'
            text = '#E8E6E3'; muted = '#8A8782'; dim = '#5A5854'; title = '#FFFFFF'
            success = '#8DD694'; warning = '#F2C14E'; danger = '#F07178'
            selFg = '#FFD9B0'; selBg = '#33291F'
        }
    }
    [pscustomobject]@{
        Key     = 'midnight'
        NameKey = 'theme_midnight'
        DescKey = 'theme_midnight_desc'
        Rgb     = @{
            bg = '#0B1020'; panel = '#121A30'; border = '#243356'; accent = '#7AA2F7'
            text = '#C7D2F0'; muted = '#7C89AD'; dim = '#4C5674'; title = '#FFFFFF'
            success = '#9ECE6A'; warning = '#E0AF68'; danger = '#F7768E'
            selFg = '#DCE6FF'; selBg = '#1D2A4A'
        }
    }
    [pscustomobject]@{
        Key     = 'nord'
        NameKey = 'theme_nord'
        DescKey = 'theme_nord_desc'
        Rgb     = @{
            bg = '#2E3440'; panel = '#3B4252'; border = '#4C566A'; accent = '#88C0D0'
            text = '#ECEFF4'; muted = '#A3ACC0'; dim = '#6C7891'; title = '#FFFFFF'
            success = '#A3BE8C'; warning = '#EBCB8B'; danger = '#BF616A'
            selFg = '#2E3440'; selBg = '#88C0D0'
        }
    }
    [pscustomobject]@{
        Key     = 'matrix'
        NameKey = 'theme_matrix'
        DescKey = 'theme_matrix_desc'
        Rgb     = @{
            bg = '#000000'; panel = '#061006'; border = '#123F1C'; accent = '#35FF7A'
            text = '#B8FFC4'; muted = '#5FAF72'; dim = '#2E6B3C'; title = '#EAFFEE'
            success = '#35FF7A'; warning = '#D7FF00'; danger = '#FF4D4D'
            selFg = '#001B08'; selBg = '#35FF7A'
        }
    }
    [pscustomobject]@{
        Key     = 'light'
        NameKey = 'theme_light'
        DescKey = 'theme_light_desc'
        Rgb     = @{
            bg = '#F7F5F0'; panel = '#FFFFFF'; border = '#D6D0C6'; accent = '#B45309'
            text = '#1F2937'; muted = '#6B7280'; dim = '#9CA3AF'; title = '#111827'
            success = '#15803D'; warning = '#B45309'; danger = '#B91C1C'
            selFg = '#1F2937'; selBg = '#FDE8C8'
        }
    }
)

function Get-ThemeByKey {
    param([string]$Key)
    foreach ($theme in $script:Themes) {
        if ($theme.Key -eq $Key) { return $theme }
    }
    return $script:Themes[0]
}

function Get-ThemeIndex {
    param([string]$Key)
    for ($i = 0; $i -lt $script:Themes.Count; $i++) {
        if ($script:Themes[$i].Key -eq $Key) { return $i }
    }
    return 0
}

function Convert-HexToRgb {
    param([string]$Hex)
    $clean = $Hex.TrimStart('#')
    if ($clean.Length -ne 6) { return [pscustomobject]@{ R = 255; G = 255; B = 255 } }
    return [pscustomobject]@{
        R = [Convert]::ToInt32($clean.Substring(0, 2), 16)
        G = [Convert]::ToInt32($clean.Substring(2, 2), 16)
        B = [Convert]::ToInt32($clean.Substring(4, 2), 16)
    }
}

function Get-ThemeRgbParts {
    param([string]$Role)
    $theme = $script:Theme
    if ($null -eq $theme) { $theme = $script:Themes[0] }
    $cacheKey = $theme.Key + ':' + $Role
    if ($null -ne $script:ThemeRgbCache -and $script:ThemeRgbCache.ContainsKey($cacheKey)) {
        return $script:ThemeRgbCache[$cacheKey]
    }
    $hex = $theme.Rgb[$Role]
    if ($null -eq $hex) { $hex = $theme.Rgb['text'] }
    $rgb = Convert-HexToRgb -Hex $hex
    if ($null -eq $script:ThemeRgbCache) { $script:ThemeRgbCache = @{} }
    $script:ThemeRgbCache[$cacheKey] = $rgb
    return $rgb
}


function Resolve-Theme {
    param([string]$Key)
    $script:ThemeKey = (Get-ThemeByKey -Key $Key).Key
    $script:Theme = Get-ThemeByKey -Key $script:ThemeKey
}

function Load-Preferences {
    $themeKey = 'opencode'
    $language = 'id'
    try {
        if (Test-Path -LiteralPath $script:PrefsKey) {
            $props = Get-ItemProperty -LiteralPath $script:PrefsKey -ErrorAction Stop
            if ($null -ne $props.Theme -and -not [string]::IsNullOrWhiteSpace([string]$props.Theme)) {
                $themeKey = [string]$props.Theme
            }
            if ($null -ne $props.Language -and ([string]$props.Language -eq 'en' -or [string]$props.Language -eq 'id')) {
                $language = [string]$props.Language
            }
        }
    } catch {
        $themeKey = 'opencode'
        $language = 'id'
    }
    Resolve-Theme -Key $themeKey
    $script:Lang = $language
}

function Save-Preferences {
    try {
        if (-not (Test-Path -LiteralPath $script:PrefsKey)) {
            $null = New-Item -Path $script:PrefsKey -Force -ErrorAction Stop
        }
        Set-ItemProperty -LiteralPath $script:PrefsKey -Name 'Theme' -Value $script:ThemeKey -ErrorAction Stop
        Set-ItemProperty -LiteralPath $script:PrefsKey -Name 'Language' -Value $script:Lang -ErrorAction Stop
    } catch {
        return $false
    }
    return $true
}


# ============================================================================
# STATE
# ============================================================================

function New-CleanerState {
    [pscustomobject]@{
        DryRun        = $true
        RestorePoint  = $true
        Logging       = $true
        LogDirectory  = [Environment]::GetFolderPath('Desktop')
        Selected      = New-Object 'System.Collections.Generic.HashSet[string]'
        CustomFolders = New-Object 'System.Collections.Generic.List[string]'
        Catalog       = @()
        AllOptions    = @()
    }
}

function Get-SelectedOptions {
    return @($script:State.AllOptions | Where-Object { $script:State.Selected.Contains($_.Id) })
}

function Get-SelectedCount {
    return $script:State.Selected.Count
}

function Test-TextContains {
    param([string]$Text, [string]$Needle)
    if ($null -eq $Text) { return $false }
    return ($Text.IndexOf($Needle, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
}

# ============================================================================
# LOCALIZATION HELPERS
# ============================================================================

function T {
    param([string]$Key)
    $table = $script:TextId
    if ($script:Lang -eq 'en') { $table = $script:TextEn }
    $text = $null
    if ($null -ne $table -and $table.ContainsKey($Key)) { $text = [string]$table[$Key] }
    if ($null -eq $text) { return $Key }
    if ($args.Count -gt 0) {
        try {
            return [string]::Format($text, $args)
        } catch {
            return $text
        }
    }
    return $text
}

function Get-OptionName {
    param([object]$Option)
    if ($script:Lang -eq 'en' -and $script:EnOptions.ContainsKey($Option.Id)) {
        return [string]$script:EnOptions[$Option.Id].Name
    }
    return [string]$Option.Name
}

function Get-OptionDescription {
    param([object]$Option)
    if ($script:Lang -eq 'en' -and $script:EnOptions.ContainsKey($Option.Id)) {
        return [string]$script:EnOptions[$Option.Id].Desc
    }
    return [string]$Option.Description
}

function Get-CategoryTitle {
    param([object]$Category)
    if ($script:Lang -eq 'en' -and $script:EnCategories.ContainsKey($Category.Id)) {
        return [string]$script:EnCategories[$Category.Id]
    }
    return [string]$Category.Title
}

function Get-SafetyText {
    param([string]$Safety)
    switch ($Safety) {
        'Sangat Aman' { return (T 'safety_very_safe') }
        'Aman' { return (T 'safety_safe') }
        default { return (T 'safety_advanced') }
    }
}

function Get-StatusText {
    param([string]$Status)
    switch ($Status) {
        'OK' { return (T 'status_ok') }
        'GAGAL' { return (T 'status_failed') }
        'DILEWATI' { return (T 'status_skipped') }
        'DRY-RUN' { return (T 'status_dry') }
        'RUNNING' { return (T 'status_running') }
        'PENDING' { return (T 'status_pending') }
        default { return $Status }
    }
}

function Get-CategorySelectedCount {
    param([object]$Category)
    $count = 0
    foreach ($option in $Category.Options) {
        if ($script:State.Selected.Contains($option.Id)) { $count++ }
    }
    return $count
}

function Get-SafetyRole {
    param([string]$Safety)
    switch ($Safety) {
        'Sangat Aman' { return 'success' }
        'Aman' { return 'accent' }
        default { return 'danger' }
    }
}

function Get-StatusTag {
    param([string]$Status)
    switch ($Status) {
        'OK' { return (T 'tag_ok') }
        'GAGAL' { return (T 'tag_failed') }
        'DILEWATI' { return (T 'tag_skipped') }
        'DRY-RUN' { return (T 'tag_dry') }
        'RUNNING' { return (T 'tag_running') }
        default { return (T 'tag_pending') }
    }
}

function Get-StatusRole {
    param([string]$Status)
    switch ($Status) {
        'OK' { return 'success' }
        'GAGAL' { return 'danger' }
        'DILEWATI' { return 'muted' }
        'DRY-RUN' { return 'warning' }
        'RUNNING' { return 'accent' }
        default { return 'dim' }
    }
}

# ============================================================================
# SELECTION PRESETS
# ============================================================================

function Get-SafeOptions {
    return @($script:State.AllOptions | Where-Object { $_.Safety -ne 'Lanjutan' })
}

function Set-SelectionTo {
    param([string[]]$Ids)
    $script:State.Selected.Clear()
    foreach ($id in $Ids) {
        [void]$script:State.Selected.Add($id)
    }
}

function Apply-Preset {
    param([string]$Key)
    $safe = @(Get-SafeOptions)
    $ids = @()
    switch ($Key) {
        'daily' { $ids = @($safe | Where-Object { $_.Presets -contains 'daily' } | ForEach-Object { $_.Id }) }
        'gaming' { $ids = @($safe | Where-Object { $_.Presets -contains 'gaming' } | ForEach-Object { $_.Id }) }
        'deep' { $ids = @($safe | Where-Object { $_.Presets -contains 'deep' } | ForEach-Object { $_.Id }) }
        'dev' { $ids = @($safe | Where-Object { $_.Presets -contains 'dev' } | ForEach-Object { $_.Id }) }
        'safe-all' { $ids = @($safe | ForEach-Object { $_.Id }) }
        'all' { $ids = @($script:State.AllOptions | ForEach-Object { $_.Id }) }
        'none' { $ids = @() }
    }
    Set-SelectionTo -Ids $ids
    return $ids.Count
}

function Get-PathDepth {
    param([string]$Path)
    $withoutDrive = $Path -replace '^[A-Za-z]:\\', ''
    return @($withoutDrive -split '\\' | Where-Object { $_ -ne '' }).Count
}

# ============================================================================
# CATALOG: 52 OPSI DALAM 8 KATEGORI
# ============================================================================

function New-Option {
    param(
        [Parameter(Mandatory)][string]$Id,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][ValidateSet('Sangat Aman', 'Aman', 'Lanjutan')][string]$Safety,
        [string[]]$Presets = @(),
        [Parameter(Mandatory)][string]$Description,
        [Parameter(Mandatory)][hashtable]$Action
    )
    [pscustomobject]@{
        Id          = $Id
        Name        = $Name
        Safety      = $Safety
        Presets     = @($Presets)
        Description = $Description
        Action      = $Action
    }
}

function Get-CleanerCatalog {
    return @(
        [pscustomobject]@{
            Id = 'cat-1'
            Title = 'File Sementara & Log Sistem'
            Options = @(
                New-Option 'user_temp' 'User Temp' 'Sangat Aman' @('daily', 'gaming', 'deep', 'dev') 'Menghapus file sementara milik pengguna aktif. File yang sedang dipakai aplikasi akan dilewati.' @{ Kind = 'ClearFolder'; Paths = @('%TEMP%') }
                New-Option 'win_temp' 'Windows System Temp' 'Sangat Aman' @('daily', 'gaming', 'deep', 'dev') 'Menghapus file sementara tingkat sistem dan sisa ekstraksi installer.' @{ Kind = 'ClearFolder'; Paths = @('%SystemRoot%\Temp') }
                New-Option 'prefetch' 'Windows Prefetch' 'Aman' @('gaming', 'deep') 'Menghapus cache percepatan aplikasi. Windows membangun ulang; aplikasi terasa lebih lambat saat pertama dibuka.' @{ Kind = 'ClearFolder'; Paths = @('%SystemRoot%\Prefetch') }
                New-Option 'wer_cache' 'Windows Error Reporting' 'Sangat Aman' @('daily', 'deep') 'Menghapus arsip dan antrean laporan error aplikasi.' @{ Kind = 'ClearFolder'; Paths = @('%ProgramData%\Microsoft\Windows\WER\ReportArchive', '%ProgramData%\Microsoft\Windows\WER\ReportQueue', '%LOCALAPPDATA%\Microsoft\Windows\WER') }
                New-Option 'crash_dumps' 'Crash Dumps & Minidumps' 'Sangat Aman' @('daily', 'deep') 'Menghapus rekaman memori saat BSOD atau aplikasi crash. Berguna untuk analisis; hapus jika tidak dibutuhkan.' @{ Kind = 'ClearFolder'; Paths = @('%SystemRoot%\Minidump', '%LOCALAPPDATA%\CrashDumps'); DeletePaths = @('%SystemRoot%\MEMORY.DMP') }
                New-Option 'cbs_dism_logs' 'CBS & DISM Logs' 'Sangat Aman' @('daily', 'deep', 'dev') 'Menghapus log pemeliharaan CBS dan DISM yang menumpuk.' @{ Kind = 'ClearFolder'; Paths = @('%SystemRoot%\Logs\CBS', '%SystemRoot%\Logs\DISM') }
                New-Option 'chkdsk_files' 'Sisa File Chkdsk' 'Sangat Aman' @('daily', 'deep') 'Menghapus fragmen *.CHK di root drive dan folder found.000. Folder found.000 dapat berisi fragmen file hasil pemulihan.' @{ Kind = 'DeleteFiles'; Paths = @('%SystemDrive%\*.CHK'); DeletePaths = @('%SystemDrive%\found.000') }
                New-Option 'defender_cache' 'Windows Defender Scan History' 'Sangat Aman' @('daily', 'deep') 'Menghapus riwayat hasil pemindaian dan cache sementara Windows Defender.' @{ Kind = 'ClearFolder'; Paths = @('%ProgramData%\Microsoft\Windows Defender\Scans\History\Results\Quick', '%ProgramData%\Microsoft\Windows Defender\Scans\History\Results\Resource') }
            )
        }
        [pscustomobject]@{
            Id = 'cat-2'
            Title = 'Windows Update & Komponen Sistem'
            Options = @(
                New-Option 'win_update_cache' 'Windows Update Download Cache' 'Aman' @('deep', 'dev') 'Menghentikan sementara wuauserv dan BITS, menghapus cache update, lalu menyalakan kembali layanan yang sebelumnya berjalan.' @{ Kind = 'ClearFolder'; Paths = @('%SystemRoot%\SoftwareDistribution\Download'); StopServices = @('wuauserv', 'bits') }
                New-Option 'delivery_opt' 'Delivery Optimization Cache' 'Sangat Aman' @('daily', 'deep', 'dev') 'Menghapus cache distribusi update peer-to-peer Windows.' @{ Kind = 'ClearFolder'; Paths = @('%SystemRoot%\SoftwareDistribution\DeliveryOptimization'); StopServices = @('DoSvc') }
                New-Option 'dism_cleanup' 'DISM Component Store Cleanup' 'Aman' @('deep') 'Membersihkan komponen lama di WinSxS. Proses ini bisa memakan waktu lama.' @{ Kind = 'Dism'; Arguments = @('/online', '/Cleanup-Image', '/StartComponentCleanup') }
            )
        }

        [pscustomobject]@{
            Id = 'cat-3'
            Title = 'Grafis, Shader & Cache Tampilan'
            Options = @(
                New-Option 'dx_shader' 'DirectX Shader Cache' 'Aman' @('gaming', 'deep') 'Menghapus kompilasi shader DirectX lama untuk mengatasi stutter pada game DirectX 11/12.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\D3DSCache') }
                New-Option 'nvidia_shader' 'NVIDIA GPU Shader Cache' 'Aman' @('gaming', 'deep') 'Menghapus cache shader driver NVIDIA setelah update driver atau patch game.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\NVIDIA\DXCache', '%LOCALAPPDATA%\NVIDIA\GLCache', '%ProgramData%\NVIDIA Corporation\NV_Cache') }
                New-Option 'amd_shader' 'AMD Radeon Shader Cache' 'Aman' @('gaming', 'deep') 'Menghapus cache shader driver AMD agar shader game dikompilasi ulang dengan bersih.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\AMD\DxCache', '%LOCALAPPDATA%\AMD\GLCache') }
                New-Option 'intel_shader' 'Intel Graphics Shader Cache' 'Aman' @('gaming', 'deep') 'Membersihkan cache shader grafis Intel UHD, Iris Xe, dan Arc.' @{ Kind = 'ClearFolder'; Paths = @('%USERPROFILE%\AppData\LocalLow\Intel\ShaderCache') }
                New-Option 'font_cache' 'Windows Font Cache' 'Aman' @('deep') 'Menghapus cache font setelah menghentikan sementara layanan FontCache.' @{ Kind = 'ClearFolder'; Paths = @('%SystemRoot%\ServiceProfiles\LocalService\AppData\Local\FontCache'); StopServices = @('FontCache') }
            )
        }
        [pscustomobject]@{
            Id = 'cat-4'
            Title = 'Jaringan, Store & Aplikasi Bawaan'
            Options = @(
                New-Option 'flush_dns' 'DNS Resolver Cache' 'Sangat Aman' @('daily', 'gaming', 'deep', 'dev') 'Menyegarkan cache DNS lokal untuk memperbaiki koneksi atau alamat situs yang berubah.' @{ Kind = 'DnsCache' }
                New-Option 'arp_netbios' 'ARP & NetBIOS Cache' 'Sangat Aman' @('daily', 'deep') 'Menyegarkan tabel ARP dan cache nama NetBIOS. nbtstat -RR dilewati bila tidak ada WINS.' @{ Kind = 'ExternalSequence'; Commands = @(@{ File = 'arp.exe'; Args = @('-d', '*') }, @{ File = 'nbtstat.exe'; Args = @('-R') }, @{ File = 'nbtstat.exe'; Args = @('-RR'); Optional = $true }) }
                New-Option 'bits_winhttp' 'BITS Transfer Queue' 'Aman' @('deep') 'Menghapus antrean transfer BITS yang macet. Transfer yang sedang berjalan akan terputus.' @{ Kind = 'DeleteFiles'; Paths = @('%ProgramData%\Microsoft\Network\Downloader\qmgr*.dat'); StopServices = @('bits') }
                New-Option 'ms_store_cache' 'Microsoft Store LocalCache' 'Sangat Aman' @('daily', 'deep') 'Menghapus cache sementara Microsoft Store tanpa mengubah akun atau aplikasi terinstal.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\Packages\Microsoft.WindowsStore_8wekyb3d8bbwe\LocalCache') }
                New-Option 'ms_teams_cache' 'Microsoft Teams Cache' 'Aman' @('deep', 'dev') 'Membersihkan cache media dan skrip Teams Classic maupun New Teams tanpa menghapus akun login.' @{ Kind = 'ClearFolder'; Paths = @('%APPDATA%\Microsoft\Teams\Cache', '%APPDATA%\Microsoft\Teams\Code Cache', '%APPDATA%\Microsoft\Teams\GPUCache', '%LOCALAPPDATA%\Packages\MSTeams_8wekyb3d8bbwe\LocalCache') }
                New-Option 'onedrive_cache' 'OneDrive Diagnostic Logs' 'Sangat Aman' @('daily', 'deep', 'dev') 'Menghapus log diagnostik OneDrive. File cloud dan dokumen lokal tidak disentuh.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\Microsoft\OneDrive\logs') }
                New-Option 'widgets_webview2' 'Windows Widgets & WebView2' 'Sangat Aman' @('daily', 'deep', 'dev') 'Membersihkan cache panel Widgets Windows 11 dan runtime WebView2.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\Packages\MicrosoftWindows.Client.WebExperience_cw5n1h2txyewy\LocalCache') }
            )
        }
        [pscustomobject]@{
            Id = 'cat-5'
            Title = 'Cache Browser Web'
            Options = @(
                New-Option 'chrome_cache' 'Google Chrome Cache' 'Sangat Aman' @('daily', 'gaming', 'deep', 'dev') 'Menghapus Cache dan Code Cache semua profil Chrome. Bookmark dan kata sandi tetap aman.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\Google\Chrome\User Data\*\Cache', '%LOCALAPPDATA%\Google\Chrome\User Data\*\Code Cache') }
                New-Option 'edge_cache' 'Microsoft Edge Cache' 'Sangat Aman' @('daily', 'gaming', 'deep', 'dev') 'Menghapus Cache dan Code Cache semua profil Edge tanpa menyentuh sesi login.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\Microsoft\Edge\User Data\*\Cache', '%LOCALAPPDATA%\Microsoft\Edge\User Data\*\Code Cache') }
                New-Option 'firefox_cache' 'Mozilla Firefox Cache' 'Sangat Aman' @('daily', 'deep', 'dev') 'Menghapus cache2 dan startupCache semua profil Firefox.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\Mozilla\Firefox\Profiles\*\cache2', '%LOCALAPPDATA%\Mozilla\Firefox\Profiles\*\startupCache') }
                New-Option 'brave_cache' 'Brave Browser Cache' 'Sangat Aman' @('deep', 'dev') 'Menghapus Cache dan Code Cache semua profil Brave.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\BraveSoftware\Brave-Browser\User Data\*\Cache', '%LOCALAPPDATA%\BraveSoftware\Brave-Browser\User Data\*\Code Cache') }
                New-Option 'opera_cache' 'Opera & Opera GX Cache' 'Sangat Aman' @('deep') 'Menghapus cache sementara Opera dan Opera GX.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\Opera Software\Opera Stable\Cache', '%LOCALAPPDATA%\Opera Software\Opera GX Stable\Cache') }
                New-Option 'vivaldi_cache' 'Vivaldi Browser Cache' 'Sangat Aman' @('deep') 'Menghapus Cache dan Code Cache browser Vivaldi.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\Vivaldi\User Data\*\Cache', '%LOCALAPPDATA%\Vivaldi\User Data\*\Code Cache') }
            )
        }
        [pscustomobject]@{
            Id = 'cat-6'
            Title = 'Aplikasi Populer, Gaming & Developer'
            Options = @(
                New-Option 'discord_cache' 'Discord Cache' 'Sangat Aman' @('gaming', 'deep') 'Menghapus cache gambar dan video sementara Discord tanpa mengeluarkan akun.' @{ Kind = 'ClearFolder'; Paths = @('%APPDATA%\discord\Cache', '%APPDATA%\discord\Code Cache', '%APPDATA%\discord\GPUCache') }
                New-Option 'spotify_cache' 'Spotify Cache' 'Aman' @('deep') 'Membersihkan cache browser internal dan data sementara Spotify.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\Spotify\Browser\Cache', '%LOCALAPPDATA%\Spotify\Data') }
                New-Option 'steam_cache' 'Steam Cache' 'Sangat Aman' @('gaming', 'deep') 'Menghapus cache toko dan browser internal Steam. Game dan save data tetap aman.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\Steam\htmlcache', '%ProgramFiles(x86)%\Steam\appcache\httpcache') }
                New-Option 'epic_cache' 'Epic Games Launcher Webcache' 'Sangat Aman' @('gaming', 'deep') 'Membersihkan cache browser toko Epic Games Launcher tanpa menyentuh game terinstal.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\EpicGamesLauncher\Saved\webcache*') }
                New-Option 'vscode_cache' 'Visual Studio Code Cache' 'Sangat Aman' @('deep', 'dev') 'Menghapus cache V8 dan GPU VS Code. Ekstensi dan pengaturan tetap aman.' @{ Kind = 'ClearFolder'; Paths = @('%APPDATA%\Code\Cache', '%APPDATA%\Code\CachedData', '%APPDATA%\Code\GPUCache') }
                New-Option 'npm_yarn_pip' 'NPM, Yarn & Pip Cache' 'Aman' @('dev') 'Menghapus cache unduhan paket NPM, Yarn, dan Pip. Unduhan berikutnya akan lebih lambat.' @{ Kind = 'ClearFolder'; Paths = @('%LOCALAPPDATA%\npm-cache', '%LOCALAPPDATA%\Yarn\Cache', '%LOCALAPPDATA%\pip\cache') }
                New-Option 'adobe_cache' 'Adobe Media Cache' 'Aman' @('deep') 'Membersihkan media cache Adobe Premiere Pro, After Effects, dan Media Encoder.' @{ Kind = 'ClearFolder'; Paths = @('%APPDATA%\Adobe\Common\Media Cache Files', '%APPDATA%\Adobe\Common\Media Cache') }
                New-Option 'java_dotnet_cache' 'Java & .NET Cache' 'Sangat Aman' @('deep', 'dev') 'Menghapus cache Java Deployment dan NuGet v3.' @{ Kind = 'ClearFolder'; Paths = @('%USERPROFILE%\AppData\LocalLow\Sun\Java\Deployment\cache', '%LOCALAPPDATA%\NuGet\v3-cache') }
            )
        }

        [pscustomobject]@{
            Id = 'cat-7'
            Title = 'Privasi Ringan & Utilitas Windows'
            Options = @(
                New-Option 'recent_jumplists' 'Recent Files & Jump Lists' 'Aman' @('deep') 'Menghapus pintasan file terakhir dan Jump List Taskbar. Dokumen asli tetap utuh.' @{ Kind = 'DeleteFiles'; Paths = @('%APPDATA%\Microsoft\Windows\Recent\*.*', '%APPDATA%\Microsoft\Windows\Recent\AutomaticDestinations\*.*', '%APPDATA%\Microsoft\Windows\Recent\CustomDestinations\*.*') }
                New-Option 'clipboard_clear' 'Kosongkan Clipboard' 'Sangat Aman' @('daily', 'deep', 'dev') 'Menghapus data teks atau gambar yang tersimpan sementara di clipboard.' @{ Kind = 'Clipboard' }
                New-Option 'run_explorer_history' 'Riwayat Run & Pencarian Explorer' 'Aman' @() 'Menghapus riwayat dialog Run (Win+R) dan kotak pencarian File Explorer.' @{ Kind = 'RegistryValues'; Paths = @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\RunMRU', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\WordWheelQuery') }
                New-Option 'disk_cleanup' 'Windows Disk Cleanup' 'Sangat Aman' @('deep') 'Menjalankan utilitas resmi cleanmgr.exe dengan preset /verylowdisk. Proses dapat memunculkan progress GUI.' @{ Kind = 'Cleanmgr' }
                New-Option 'storage_sense' 'Storage Sense Trigger' 'Sangat Aman' @('deep') 'Memicu tugas pembersihan bawaan Storage Sense Windows.' @{ Kind = 'ScheduledTask'; TaskPath = '\Microsoft\Windows\DiskCleanup\' }
                New-Option 'standby_ram' 'Trim Working Set Proses' 'Aman' @('gaming', 'deep', 'dev') 'Memangkas working set proses latar belakang. Ini BUKAN pembersihan cache RAM standby dan dapat memicu paging.' @{ Kind = 'TrimWorkingSet' }
            )
        }
        [pscustomobject]@{
            Id = 'cat-8'
            Title = 'LANJUTAN - Berisiko Tinggi'
            Options = @(
                New-Option 'win_setup_temp' 'Windows Setup & Upgrade Temp' 'Lanjutan' @() 'Menghapus folder sisa upgrade Windows dan log Panther. Dapat merusak upgrade yang masih tertunda.' @{ Kind = 'DeletePaths'; Paths = @('%SystemDrive%\$WINDOWS.~BT', '%SystemDrive%\$Windows.~WS'); DeleteFiles = @('%SystemRoot%\Panther\*.log') }
                New-Option 'event_logs' 'Windows Event Viewer Logs' 'Lanjutan' @() 'Menghapus log Application, System, dan Setup. Jejak diagnostik dan forensik hilang permanen.' @{ Kind = 'EventLogs'; Logs = @('Application', 'System', 'Setup') }
                New-Option 'dism_resetbase' 'DISM ResetBase' 'Lanjutan' @() 'Menghapus backup komponen update lama secara permanen. Update lama tidak bisa di-uninstall setelah ini.' @{ Kind = 'Dism'; Arguments = @('/online', '/Cleanup-Image', '/StartComponentCleanup', '/ResetBase') }
                New-Option 'catroot2_reset' 'Catroot2 Cache Reset' 'Lanjutan' @() 'Menghentikan cryptsvc lalu mengganti nama folder catroot2 menjadi catroot2.old_<waktu>. Folder baru dibuat otomatis oleh Windows.' @{ Kind = 'Catroot2' }
                New-Option 'installer_patch_cache' 'Windows Installer Patch Cache' 'Lanjutan' @() 'Menghapus cache patch MSI. Repair atau uninstall aplikasi tertentu bisa meminta source installer.' @{ Kind = 'ClearFolder'; Paths = @('%SystemRoot%\Installer\$PatchCache$\Managed') }
                New-Option 'search_index' 'Windows Search Index' 'Lanjutan' @() 'Menghapus database Windows.edb. Pencarian Windows bisa kosong sampai indeks selesai dibangun ulang.' @{ Kind = 'DeletePaths'; Paths = @('%ProgramData%\Microsoft\Search\Data\Applications\Windows\Windows.edb'); StopServices = @('WSearch') }
                New-Option 'thumb_cache' 'Explorer Thumbnail Cache' 'Lanjutan' @() 'Menutup File Explorer sementara untuk menghapus thumbcache. Semua jendela Explorer akan tertutup.' @{ Kind = 'ExplorerCache'; Patterns = @('%LOCALAPPDATA%\Microsoft\Windows\Explorer\thumbcache_*.db') }
                New-Option 'icon_cache' 'Explorer Icon Cache' 'Lanjutan' @() 'Menutup File Explorer sementara untuk menghapus iconcache. Semua jendela Explorer akan tertutup.' @{ Kind = 'ExplorerCache'; Patterns = @('%LOCALAPPDATA%\Microsoft\Windows\Explorer\iconcache_*.db', '%LOCALAPPDATA%\IconCache.db') }
                New-Option 'recycle_bin' 'Recycle Bin Semua Drive' 'Lanjutan' @() 'Mengosongkan Recycle Bin di semua drive secara permanen. File yang dihapus tidak bisa dikembalikan.' @{ Kind = 'RecycleBin' }
            )
        }
    )
}

function Get-OptionTargetLabel {
    param([hashtable]$Action)
    $text = T 'msg_custom_action'
    switch ($Action.Kind) {
        'ClearFolder' { $text = ($Action.Paths -join ' | ') }
        'DeleteFiles' { $text = ($Action.Paths -join ' | ') }
        'DeletePaths' { $text = ($Action.Paths -join ' | ') }
        'Dism' { $text = (T 'target_dism_fmt' ($Action.Arguments -join ' ')) }
        'EventLogs' { $text = (T 'target_eventlog_fmt' ($Action.Logs -join ', ')) }
        'Catroot2' { $text = T 'target_catroot2' }
        'RecycleBin' { $text = T 'msg_recycle_target' }
        'RegistryValues' { $text = ($Action.Paths -join ' | ') }
        'Clipboard' { $text = T 'msg_clipboard_target' }
        'ScheduledTask' { $text = (T 'target_scheduled_fmt' $Action.TaskPath) }
        'TrimWorkingSet' { $text = T 'msg_working_set_target' }
        'Cleanmgr' { $text = 'cleanmgr.exe /verylowdisk' }
        'DnsCache' { $text = T 'target_dns' }
        'ExplorerCache' { $text = ($Action.Patterns -join ' | ') }
        'ExternalSequence' {
            $parts = @()
            foreach ($command in $Action.Commands) {
                $parts += ($command.File + ' ' + ($command.Args -join ' '))
            }
            $text = ($parts -join ' ; ')
        }
    }
    if ($Action.ContainsKey('StopServices')) {
        $text += ' [service: ' + ($Action.StopServices -join ', ') + ']'
    }
    if ($Action.ContainsKey('DeletePaths')) {
        $text += ' + ' + ($Action.DeletePaths -join ' | ')
    }
    if ($Action.ContainsKey('DeleteFiles')) {
        $text += ' + ' + ($Action.DeleteFiles -join ' | ')
    }
    return $text
}

# ============================================================================
# PATH VALIDATION
# ============================================================================

function Test-PathIsSameOrUnder {
    param([string]$Path, [string]$Root)
    if ([string]::IsNullOrWhiteSpace($Path) -or [string]::IsNullOrWhiteSpace($Root)) { return $false }
    $left = $Path.TrimEnd('\')
    $right = $Root.TrimEnd('\')
    if ($left.Equals($right, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    return $left.StartsWith($right + '\', [System.StringComparison]::OrdinalIgnoreCase)
}

function Test-IsReparsePoint {
    param([string]$Path)
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        return (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
    } catch {
        return $false
    }
}

function Test-PathChainContainsReparse {
    param([string]$Path)
    $current = $Path.TrimEnd('\')
    $driveRoot = [System.IO.Path]::GetPathRoot($Path).TrimEnd('\')
    while (-not [string]::IsNullOrWhiteSpace($current)) {
        if ($current -eq $driveRoot) { return $false }
        if (Test-IsReparsePoint -Path $current) { return $true }
        $parent = Split-Path -Parent $current
        if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $current) { return $false }
        $current = $parent
    }
    return $false
}

function Get-ProtectedPathReason {
    param([string]$FullPath)

    if ($FullPath -match '^[A-Za-z]:$') {
        return (T 'err_root_drive')
    }

    $systemRoots = @(
        $env:SystemRoot,
        $env:ProgramFiles,
        [Environment]::GetEnvironmentVariable('ProgramFiles(x86)'),
        $env:ProgramData
    )
    foreach ($root in $systemRoots) {
        if (-not [string]::IsNullOrWhiteSpace($root) -and (Test-PathIsSameOrUnder -Path $FullPath -Root $root)) {
            return (T 'err_system_path_fmt' $root)
        }
    }

    $usersRoot = Split-Path -Parent $env:USERPROFILE
    $exactProtected = @(
        $env:USERPROFILE,
        $usersRoot,
        (Join-Path $usersRoot 'Public'),
        (Join-Path $usersRoot 'Default'),
        (Join-Path $env:USERPROFILE 'Desktop'),
        (Join-Path $env:USERPROFILE 'Documents'),
        (Join-Path $env:USERPROFILE 'Downloads'),
        (Join-Path $env:USERPROFILE 'Pictures'),
        (Join-Path $env:USERPROFILE 'Videos'),
        (Join-Path $env:USERPROFILE 'Music'),
        (Join-Path $env:USERPROFILE 'OneDrive'),
        (Join-Path $env:USERPROFILE 'Favorites'),
        (Join-Path $env:USERPROFILE 'Saved Games'),
        (Join-Path $env:USERPROFILE 'Searches'),
        (Join-Path $env:USERPROFILE 'Links'),
        (Join-Path $env:USERPROFILE 'Contacts'),
        (Join-Path $env:USERPROFILE 'AppData'),
        (Join-Path $env:USERPROFILE 'AppData\Local'),
        (Join-Path $env:USERPROFILE 'AppData\Roaming'),
        (Join-Path $env:USERPROFILE 'AppData\LocalLow')
    )
    foreach ($item in $exactProtected) {
        if ([string]::IsNullOrWhiteSpace($item)) { continue }
        if ($FullPath.TrimEnd('\').Equals($item.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)) {
            return (T 'err_profile_path_fmt' $item)
        }
    }

    return $null
}

function Expand-CustomPathText {
    param([string]$Text)
    $evaluator = [System.Text.RegularExpressions.MatchEvaluator] {
        param($match)
        $name = $match.Groups[1].Value
        $value = [Environment]::GetEnvironmentVariable($name)
        if ($null -eq $value) { return $match.Value }
        return $value
    }
    $expanded = [regex]::Replace($Text, '\$env:([A-Za-z0-9_]+)', $evaluator)
    return [Environment]::ExpandEnvironmentVariables($expanded)
}

function Resolve-CustomFolderPath {
    param([string]$Raw)

    $result = [pscustomobject]@{ Ok = $false; Path = $null; Error = $null }
    $text = $Raw.Trim().Trim('"').Trim()
    if ([string]::IsNullOrWhiteSpace($text)) {
        $result.Error = T 'err_path_empty'
        return $result
    }
    if ($text -match '[\x00-\x1F]') {
        $result.Error = T 'err_path_control'
        return $result
    }

    $expanded = Expand-CustomPathText -Text $text
    if ($expanded -match '[*?]') {
        $result.Error = T 'err_path_wildcard'
        return $result
    }
    if ($expanded -match '(^|[\\/])\.\.([\\/]|$)') {
        $result.Error = T 'err_path_traversal'
        return $result
    }
    if (-not [System.IO.Path]::IsPathRooted($expanded)) {
        $result.Error = T 'err_path_relative'
        return $result
    }
    if ($expanded.StartsWith('\\')) {
        $result.Error = T 'err_path_unc'
        return $result
    }

    try {
        $full = [System.IO.Path]::GetFullPath($expanded)
    } catch {
        $result.Error = T 'err_path_invalid_fmt' $_.Exception.Message
        return $result
    }
    $full = $full.TrimEnd('\')
    $reason = Get-ProtectedPathReason -FullPath $full
    if ($null -ne $reason) {
        $result.Error = $reason
        return $result
    }
    if (-not (Test-Path -LiteralPath $full -PathType Container)) {
        $result.Error = T 'err_path_not_found_fmt' $full
        return $result
    }
    if (Test-PathChainContainsReparse -Path $full) {
        $result.Error = T 'err_path_reparse'
        return $result
    }

    $result.Ok = $true
    $result.Path = $full
    return $result
}

function Resolve-ExistingDirectory {
    param([string]$Raw)
    $result = [pscustomobject]@{ Ok = $false; Path = $null; Error = $null }
    $text = $Raw.Trim().Trim('"').Trim()
    if ([string]::IsNullOrWhiteSpace($text)) {
        $result.Error = T 'err_folder_empty'
        return $result
    }
    $expanded = Expand-CustomPathText -Text $text
    if (-not [System.IO.Path]::IsPathRooted($expanded)) {
        $result.Error = T 'err_absolute_required'
        return $result
    }
    try {
        $full = [System.IO.Path]::GetFullPath($expanded).TrimEnd('\')
    } catch {
        $result.Error = T 'err_path_invalid_fmt' $_.Exception.Message
        return $result
    }
    if (-not (Test-Path -LiteralPath $full -PathType Container)) {
        $result.Error = T 'err_folder_not_found_fmt' $full
        return $result
    }
    $result.Ok = $true
    $result.Path = $full
    return $result
}

# ============================================================================
# SERVICE, PATH & DISK HELPERS
# ============================================================================

function Suspend-Services {
    param([string[]]$Names)
    $records = New-Object System.Collections.Generic.List[object]
    foreach ($name in $Names) {
        $service = Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($null -eq $service) {
            $records.Add([pscustomobject]@{ Name = $name; Existed = $false; WasRunning = $false; Stopped = $false; Error = (T 'msg_service_missing') })
            continue
        }
        $wasRunning = $service.Status -eq 'Running'
        $stopped = -not $wasRunning
        $errorText = $null
        if ($wasRunning) {
            try {
                Stop-Service -Name $name -Force -ErrorAction Stop
                $service.Refresh()
                if ($service.Status -ne 'Stopped') { $service.WaitForStatus('Stopped', '00:00:30') }
                $stopped = $true
            } catch {
                $errorText = $_.Exception.Message
                $stopped = $false
            }
        }
        $records.Add([pscustomobject]@{ Name = $name; Existed = $true; WasRunning = $wasRunning; Stopped = $stopped; Error = $errorText })
    }
    return $records.ToArray()
}

function Resume-Services {
    param([object[]]$Records)
    foreach ($record in $Records) {
        if ($record.Existed -and $record.WasRunning -and $record.Stopped) {
            try {
                Start-Service -Name $record.Name -ErrorAction Stop
            } catch {
                Write-CleanerLog (T 'msg_service_restart_fmt' $record.Name $_.Exception.Message) 'WARN'
            }
        }
    }
}

function Get-FreeSpaceMB {
    try {
        $filter = "DeviceID='{0}'" -f $env:SystemDrive
        $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter $filter -ErrorAction Stop
        if ($null -eq $disk) { return $null }
        return [math]::Round(($disk.FreeSpace / 1MB), 2)
    } catch {
        return $null
    }
}

function Get-LatestRestorePointDate {
    try {
        $points = @(Get-ComputerRestorePoint -ErrorAction Stop | Sort-Object CreationTime -Descending)
        if ($points.Count -eq 0) { return $null }
        return [Management.ManagementDateTimeConverter]::ToDateTime([string]$points[0].CreationTime)
    } catch {
        return $null
    }
}

function Invoke-RestorePoint {
    $before = Get-LatestRestorePointDate
    try {
        Checkpoint-Computer -Description 'JunkCleaner' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
    } catch {
        return [pscustomobject]@{ Ok = $false; Message = (T 'msg_restore_failed_fmt' $_.Exception.Message) }
    }
    $after = Get-LatestRestorePointDate
    if ($null -eq $after) {
        return [pscustomobject]@{ Ok = $false; Message = (T 'msg_restore_unverified') }
    }
    if ($null -ne $before -and $after -le $before) {
        return [pscustomobject]@{ Ok = $false; Message = (T 'msg_restore_not_detected') }
    }
    return [pscustomobject]@{ Ok = $true; Message = (T 'msg_restore_created_fmt' ($after.ToString('yyyy-MM-dd HH:mm:ss'))) }
}

# ============================================================================
# LOGGING
# ============================================================================

function Initialize-LogFile {
    $script:LogFilePath = $null
    if (-not $script:State.Logging) {
        return [pscustomobject]@{ Ok = $false; Path = $null; Message = (T 'exec_log_off') }
    }
    $directory = $script:State.LogDirectory
    if ([string]::IsNullOrWhiteSpace($directory) -or -not (Test-Path -LiteralPath $directory -PathType Container)) {
        $script:State.Logging = $false
        return [pscustomobject]@{ Ok = $false; Path = $null; Message = (T 'settings_logdir_invalid') }
    }
    $name = 'Cleanup_Report_{0}.txt' -f (Get-Date -Format 'yyyyMMdd_HHmmss')
    $path = Join-Path $directory $name
    $modeText = T 'header_dry'
    if (-not $script:State.DryRun) { $modeText = T 'header_active' }
    try {
        $header = @(
            (T 'log_title'),
            ((T 'log_time') + ' : ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')),
            ((T 'log_mode') + ' : ' + $modeText),
            ((T 'log_user') + ' : ' + $env:USERNAME + '@' + $env:COMPUTERNAME),
            ((T 'log_admin') + ' : ' + $script:IsAdmin),
            '-------------------------------------------------------------------------------'
        )
        $header | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop
        $script:LogFilePath = $path
        return [pscustomobject]@{ Ok = $true; Path = $path; Message = (T 'log_created_fmt' $path) }
    } catch {
        $script:State.Logging = $false
        return [pscustomobject]@{ Ok = $false; Path = $null; Message = (T 'log_create_failed_fmt' $_.Exception.Message) }
    }
}

function Write-CleanerLog {
    param([string]$Message, [string]$Level = 'INFO')
    if ([string]::IsNullOrWhiteSpace($script:LogFilePath)) { return }
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    try {
        Add-Content -LiteralPath $script:LogFilePath -Value $line -Encoding UTF8 -ErrorAction Stop
    } catch {
        $script:LogFilePath = $null
    }
}

# ============================================================================
# EXECUTION ENGINE
# ============================================================================

function New-ActionResult {
    param(
        [Parameter(Mandatory)][ValidateSet('OK', 'GAGAL', 'DILEWATI', 'DRY-RUN')][string]$Status,
        [string]$Detail = ''
    )
    return [pscustomobject]@{ Status = $Status; Detail = $Detail }
}

function Get-ErrorSummary {
    param([object[]]$Errors, [int]$Limit = 2)
    if ($null -eq $Errors -or $Errors.Count -eq 0) { return '' }
    $shown = @($Errors | Select-Object -First $Limit)
    $text = ' | ' + ($shown -join ' ; ')
    if ($Errors.Count -gt $Limit) {
        $text += (' (+' + ($Errors.Count - $Limit) + ' error lain)')
    }
    if ($text.Length -gt 420) {
        $text = $text.Substring(0, 420) + '...'
    }
    return $text
}

function Resolve-PatternItems {
    param([string[]]$Patterns)
    $items = New-Object System.Collections.Generic.List[object]
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($pattern in $Patterns) {
        if ([string]::IsNullOrWhiteSpace($pattern)) { continue }
        $expanded = [Environment]::ExpandEnvironmentVariables($pattern)
        $found = @()
        try {
            $found = @(Get-Item -Path $expanded -Force -ErrorAction Stop)
        } catch {
            $found = @()
        }
        foreach ($item in $found) {
            if ($seen.Add($item.FullName)) { $items.Add($item) }
        }
    }
    return $items.ToArray()
}

function Clear-FolderContent {
    param([string]$Path, [bool]$DryRun)

    $removed = 0
    $errors = New-Object System.Collections.Generic.List[string]
    $children = @()
    try {
        $children = @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop)
    } catch {
        return [pscustomobject]@{ Removed = 0; Failed = 1; Errors = @($_.Exception.Message) }
    }

    foreach ($child in $children) {
        if ($DryRun) {
            $removed++
            continue
        }
        try {
            Remove-Item -LiteralPath $child.FullName -Recurse -Force -ErrorAction Stop
            $removed++
        } catch {
            $errors.Add(($child.Name + ': ' + $_.Exception.Message))
        }
    }
    return [pscustomobject]@{ Removed = $removed; Failed = $errors.Count; Errors = @($errors) }
}

function Remove-Target {
    param([string]$Path, [bool]$DryRun)

    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Removed = 0; Failed = 0; Exists = $false; Errors = @() }
    }
    if ($DryRun) {
        return [pscustomobject]@{ Removed = 1; Failed = 0; Exists = $true; Errors = @() }
    }
    try {
        Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
        return [pscustomobject]@{ Removed = 1; Failed = 0; Exists = $true; Errors = @() }
    } catch {
        return [pscustomobject]@{ Removed = 0; Failed = 1; Exists = $true; Errors = @($_.Exception.Message) }
    }
}

function Get-AccumulatedResult {
    param(
        [int]$Removed,
        [int]$Failed,
        [int]$Missing,
        [object[]]$Errors,
        [bool]$DryRun
    )

    $verb = T 'msg_deleted'
    if ($DryRun) { $verb = T 'msg_will_delete' }

    if ($Failed -gt 0) {
        $detail = (T 'msg_entries_fmt' $Removed $verb) + (T 'msg_failed_suffix_fmt' $Failed)
        if ($Missing -gt 0) { $detail += (T 'msg_missing_suffix_fmt' $Missing) }
        $detail += (Get-ErrorSummary -Errors $Errors)
        return New-ActionResult 'GAGAL' $detail
    }
    if ($Removed -gt 0) {
        $detail = T 'msg_entries_fmt' $Removed $verb
        if ($Missing -gt 0) { $detail += (T 'msg_missing_suffix_fmt' $Missing) }
        if ($DryRun) { return New-ActionResult 'DRY-RUN' $detail }
        return New-ActionResult 'OK' $detail
    }
    if ($Missing -gt 0) {
        return New-ActionResult 'DILEWATI' (T 'msg_missing_only_fmt' $Missing)
    }
    return New-ActionResult 'DILEWATI' (T 'msg_nothing_to_clean')
}

function Suspend-ActionServices {
    param([hashtable]$Action, [bool]$DryRun)

    $records = @()
    if ($DryRun) { return $records }
    if (-not $Action.ContainsKey('StopServices')) { return $records }
    return @(Suspend-Services -Names @($Action.StopServices))
}

function Resume-ActionServices {
    param([object[]]$Records)
    if ($null -eq $Records -or $Records.Count -eq 0) { return }
    Resume-Services -Records $Records
}

function Invoke-ClearFolderAction {
    param([hashtable]$Action, [bool]$DryRun)

    $records = @(Suspend-ActionServices -Action $Action -DryRun $DryRun)
    $removed = 0
    $failed = 0
    $missing = 0
    $errors = New-Object System.Collections.Generic.List[string]
    foreach ($record in $records) {
        if ($record.Error) {
            $errors.Add(('Service {0}: {1}' -f $record.Name, $record.Error))
            $failed++
        }
    }

    try {
        $paths = @($Action.Paths)
        $items = @(Resolve-PatternItems -Patterns $paths)
        if ($items.Count -eq 0) { $missing += $paths.Count }
        foreach ($item in $items) {
            if ($item.PSIsContainer) {
                $result = Clear-FolderContent -Path $item.FullName -DryRun $DryRun
            } else {
                $result = Remove-Target -Path $item.FullName -DryRun $DryRun
            }
            $removed += $result.Removed
            $failed += $result.Failed
            foreach ($message in $result.Errors) {
                $errors.Add(($item.FullName + ' -> ' + $message))
            }
        }
        if ($Action.ContainsKey('DeletePaths')) {
            foreach ($pattern in @($Action.DeletePaths)) {
                $targets = @(Resolve-PatternItems -Patterns @($pattern))
                if ($targets.Count -eq 0) { $missing++; continue }
                foreach ($target in $targets) {
                    $result = Remove-Target -Path $target.FullName -DryRun $DryRun
                    $removed += $result.Removed
                    $failed += $result.Failed
                    foreach ($message in $result.Errors) {
                        $errors.Add(($target.FullName + ' -> ' + $message))
                    }
                }
            }
        }
    } finally {
        Resume-ActionServices -Records $records
    }

    return Get-AccumulatedResult -Removed $removed -Failed $failed -Missing $missing -Errors @($errors) -DryRun $DryRun
}

function Invoke-DeleteFilesAction {
    param([hashtable]$Action, [bool]$DryRun)

    $records = @(Suspend-ActionServices -Action $Action -DryRun $DryRun)
    $removed = 0
    $failed = 0
    $missing = 0
    $errors = New-Object System.Collections.Generic.List[string]
    foreach ($record in $records) {
        if ($record.Error) {
            $errors.Add(('Service {0}: {1}' -f $record.Name, $record.Error))
            $failed++
        }
    }

    try {
        foreach ($pattern in @($Action.Paths)) {
            $targets = @(Resolve-PatternItems -Patterns @($pattern))
            if ($targets.Count -eq 0) { $missing++ }
            foreach ($target in $targets) {
                $result = Remove-Target -Path $target.FullName -DryRun $DryRun
                $removed += $result.Removed
                $failed += $result.Failed
                foreach ($message in $result.Errors) {
                    $errors.Add(($target.FullName + ' -> ' + $message))
                }
            }
        }
        if ($Action.ContainsKey('DeletePaths')) {
            foreach ($pattern in @($Action.DeletePaths)) {
                $targets = @(Resolve-PatternItems -Patterns @($pattern))
                if ($targets.Count -eq 0) { $missing++; continue }
                foreach ($target in $targets) {
                    $result = Remove-Target -Path $target.FullName -DryRun $DryRun
                    $removed += $result.Removed
                    $failed += $result.Failed
                    foreach ($message in $result.Errors) {
                        $errors.Add(($target.FullName + ' -> ' + $message))
                    }
                }
            }
        }
    } finally {
        Resume-ActionServices -Records $records
    }

    return Get-AccumulatedResult -Removed $removed -Failed $failed -Missing $missing -Errors @($errors) -DryRun $DryRun
}

function Invoke-DeletePathsAction {
    param([hashtable]$Action, [bool]$DryRun)

    $records = @(Suspend-ActionServices -Action $Action -DryRun $DryRun)
    $removed = 0
    $failed = 0
    $missing = 0
    $errors = New-Object System.Collections.Generic.List[string]
    foreach ($record in $records) {
        if ($record.Error) {
            $errors.Add(('Service {0}: {1}' -f $record.Name, $record.Error))
            $failed++
        }
    }

    try {
        foreach ($pattern in @($Action.Paths)) {
            $targets = @(Resolve-PatternItems -Patterns @($pattern))
            if ($targets.Count -eq 0) { $missing++ }
            foreach ($target in $targets) {
                $result = Remove-Target -Path $target.FullName -DryRun $DryRun
                $removed += $result.Removed
                $failed += $result.Failed
                foreach ($message in $result.Errors) {
                    $errors.Add(($target.FullName + ' -> ' + $message))
                }
            }
        }
        if ($Action.ContainsKey('DeleteFiles')) {
            foreach ($pattern in @($Action.DeleteFiles)) {
                $targets = @(Resolve-PatternItems -Patterns @($pattern))
                if ($targets.Count -eq 0) { $missing++; continue }
                foreach ($target in $targets) {
                    $result = Remove-Target -Path $target.FullName -DryRun $DryRun
                    $removed += $result.Removed
                    $failed += $result.Failed
                    foreach ($message in $result.Errors) {
                        $errors.Add(($target.FullName + ' -> ' + $message))
                    }
                }
            }
        }
    } finally {
        Resume-ActionServices -Records $records
    }

    return Get-AccumulatedResult -Removed $removed -Failed $failed -Missing $missing -Errors @($errors) -DryRun $DryRun
}

function Invoke-DismAction {
    param([hashtable]$Action, [bool]$DryRun)

    $arguments = @($Action.Arguments)
    $display = 'dism.exe ' + ($arguments -join ' ')
    if ($DryRun) { return New-ActionResult 'DRY-RUN' $display }

    try {
        $null = & dism.exe @arguments 2>&1 | Out-String
        $code = $LASTEXITCODE
        if ($code -eq 0 -or $code -eq 3010) {
            return New-ActionResult 'OK' ($display + ' -> ' + (T 'msg_exit_code_fmt' $code))
        }
        return New-ActionResult 'GAGAL' ($display + ' -> ' + (T 'msg_exit_code_fmt' $code))
    } catch {
        return New-ActionResult 'GAGAL' (T 'msg_dism_failed_fmt' $_.Exception.Message)
    }
}

function Invoke-ExternalSequenceAction {
    param([hashtable]$Action, [bool]$DryRun)

    $labels = @()
    foreach ($command in $Action.Commands) {
        $labels += ($command.File + ' ' + (@($command.Args) -join ' '))
    }
    $display = $labels -join ' ; '
    if ($DryRun) { return New-ActionResult 'DRY-RUN' $display }

    $done = 0
    $failed = 0
    $texts = New-Object System.Collections.Generic.List[string]
    foreach ($command in $Action.Commands) {
        $file = [string]$command.File
        $commandArgs = @($command.Args)
        try {
            $null = & $file @commandArgs 2>&1 | Out-String
            $code = $LASTEXITCODE
        } catch {
            $texts.Add(($file + ': ' + $_.Exception.Message))
            $failed++
            continue
        }
        if ($code -eq 0) {
            $done++
        } elseif ($command.ContainsKey('Optional') -and [bool]$command.Optional) {
            $texts.Add((T 'msg_skipped_exit_fmt' $file $code))
        } else {
            $texts.Add(($file + ': ' + (T 'msg_exit_code_fmt' $code)))
            $failed++
        }
    }
    if ($failed -gt 0) {
        return New-ActionResult 'GAGAL' (T 'msg_cmd_mixed_fmt' $done $failed ($texts -join ' ; '))
    }
    return New-ActionResult 'OK' ($display + ' -> ' + (T 'msg_cmd_ok_fmt' $done))
}

function Invoke-DnsCacheAction {
    param([bool]$DryRun)
    if ($DryRun) { return New-ActionResult 'DRY-RUN' 'Clear-DnsClientCache' }
    try {
        Clear-DnsClientCache -ErrorAction Stop
        return New-ActionResult 'OK' (T 'msg_dns_ok')
    } catch {
        return New-ActionResult 'GAGAL' ('Clear-DnsClientCache: ' + $_.Exception.Message)
    }
}

function Invoke-ClipboardAction {
    param([bool]$DryRun)
    if ($DryRun) { return New-ActionResult 'DRY-RUN' (T 'msg_clipboard_dry') }
    try {
        Set-Clipboard -Value $null -ErrorAction Stop
        return New-ActionResult 'OK' (T 'msg_clipboard_ok')
    } catch {
        return New-ActionResult 'GAGAL' ('Set-Clipboard: ' + $_.Exception.Message)
    }
}

function Invoke-RegistryValuesAction {
    param([hashtable]$Action, [bool]$DryRun)

    $removed = 0
    $failed = 0
    $missing = 0
    $errors = New-Object System.Collections.Generic.List[string]

    foreach ($key in @($Action.Paths)) {
        if (-not (Test-Path -LiteralPath $key)) { $missing++; continue }
        try {
            $registryKey = Get-Item -LiteralPath $key -ErrorAction Stop
            $values = @($registryKey.GetValueNames() | Where-Object { $_ -ne '' })
            foreach ($value in $values) {
                if ($DryRun) { $removed++; continue }
                try {
                    Remove-ItemProperty -LiteralPath $key -Name $value -ErrorAction Stop
                    $removed++
                } catch {
                    $errors.Add(($key + '\' + $value + ': ' + $_.Exception.Message))
                    $failed++
                }
            }
        } catch {
            $errors.Add(($key + ': ' + $_.Exception.Message))
            $failed++
        }
    }
    return Get-AccumulatedResult -Removed $removed -Failed $failed -Missing $missing -Errors @($errors) -DryRun $DryRun
}

function Invoke-CleanmgrAction {
    param([bool]$DryRun)
    if ($DryRun) { return New-ActionResult 'DRY-RUN' 'cleanmgr.exe /verylowdisk' }
    try {
        $process = Start-Process -FilePath 'cleanmgr.exe' -ArgumentList '/verylowdisk' -Wait -PassThru -ErrorAction Stop
        if ($process.ExitCode -eq 0) {
            return New-ActionResult 'OK' (T 'msg_cleanmgr_ok')
        }
        return New-ActionResult 'GAGAL' (T 'msg_cleanmgr_exit_fmt' $process.ExitCode)
    } catch {
        return New-ActionResult 'GAGAL' ('cleanmgr: ' + $_.Exception.Message)
    }
}

function Invoke-ScheduledTaskAction {
    param([hashtable]$Action, [bool]$DryRun)

    $taskPath = [string]$Action.TaskPath
    if ($DryRun) { return New-ActionResult 'DRY-RUN' (T 'msg_task_trigger_fmt' $taskPath) }
    try {
        $null = Get-ScheduledTask -TaskPath $taskPath -TaskName 'SilentCleanup' -ErrorAction Stop
    } catch {
        return New-ActionResult 'DILEWATI' (T 'msg_task_missing_fmt' $taskPath)
    }
    try {
        Start-ScheduledTask -TaskPath $taskPath -TaskName 'SilentCleanup' -ErrorAction Stop
        return New-ActionResult 'OK' (T 'msg_task_ok')
    } catch {
        return New-ActionResult 'GAGAL' ('Start-ScheduledTask: ' + $_.Exception.Message)
    }
}

function Invoke-TrimWorkingSetAction {
    param([bool]$DryRun)

    $typeName = 'JunkCleaner.NativeMethods'
    if (-not ($typeName -as [type])) {
        $code = @'
using System;
using System.Runtime.InteropServices;

namespace JunkCleaner {
    public static class NativeMethods {
        [DllImport("psapi.dll")]
        public static extern bool EmptyWorkingSet(IntPtr hProcess);
    }
}
'@
        try {
            Add-Type -TypeDefinition $code -Language CSharp -ErrorAction Stop
        } catch {
            return New-ActionResult 'GAGAL' (T 'msg_ws_load_failed_fmt' $_.Exception.Message)
        }
    }

    $eligible = @()
    foreach ($process in @(Get-Process -ErrorAction SilentlyContinue)) {
        try {
            if ($process.WorkingSet64 -ge 100MB) { $eligible += $process }
        } catch {
            continue
        }
    }
    if ($eligible.Count -eq 0) {
        return New-ActionResult 'DILEWATI' (T 'msg_no_process_100')
    }
    if ($DryRun) {
        return New-ActionResult 'DRY-RUN' (T 'msg_processes_trim_fmt' $eligible.Count)
    }

    $done = 0
    $errors = New-Object System.Collections.Generic.List[string]
    foreach ($process in $eligible) {
        try {
            if ([JunkCleaner.NativeMethods]::EmptyWorkingSet($process.Handle)) {
                $done++
            } else {
                $errors.Add((T 'msg_ws_call_failed_fmt' $process.ProcessName))
            }
        } catch {
            $errors.Add(($process.ProcessName + ': ' + $_.Exception.Message))
        }
    }
    if ($done -eq 0) {
        return New-ActionResult 'GAGAL' ((T 'msg_no_process_trimmed') + (Get-ErrorSummary -Errors @($errors)))
    }
    $detail = (T 'msg_processes_trimmed_fmt' $done $errors.Count)
    if ($errors.Count -gt 0) { $detail += (Get-ErrorSummary -Errors @($errors)) }
    return New-ActionResult 'OK' $detail
}

function Invoke-ExplorerCacheAction {
    param([hashtable]$Action, [bool]$DryRun)

    $targets = @(Resolve-PatternItems -Patterns @($Action.Patterns))
    if ($targets.Count -eq 0) {
        return New-ActionResult 'DILEWATI' (T 'msg_explorer_missing')
    }
    if ($DryRun) {
        return New-ActionResult 'DRY-RUN' (T 'msg_explorer_dry_fmt' $targets.Count)
    }

    $explorer = @(Get-Process -Name explorer -ErrorAction SilentlyContinue)
    $stopped = $false
    $removed = 0
    $failed = 0
    $errors = New-Object System.Collections.Generic.List[string]
    try {
        if ($explorer.Count -gt 0) {
            try {
                Stop-Process -Name explorer -Force -ErrorAction Stop
                Start-Sleep -Milliseconds 1500
                $stopped = $true
            } catch {
                $errors.Add((T 'msg_explorer_close_fmt' $_.Exception.Message))
                $failed++
            }
        }
        foreach ($target in $targets) {
            $result = Remove-Target -Path $target.FullName -DryRun $false
            $removed += $result.Removed
            $failed += $result.Failed
            foreach ($message in $result.Errors) {
                $errors.Add(($target.Name + ': ' + $message))
            }
        }
    } finally {
        if ($stopped) {
            try {
                Start-Process -FilePath 'explorer.exe' -ErrorAction Stop | Out-Null
            } catch {
                $errors.Add((T 'msg_explorer_start_fmt' $_.Exception.Message))
                $failed++
            }
        }
    }
    return Get-AccumulatedResult -Removed $removed -Failed $failed -Missing 0 -Errors @($errors) -DryRun $false
}

function Invoke-RecycleBinAction {
    param([bool]$DryRun)

    if ($DryRun) { return New-ActionResult 'DRY-RUN' (T 'msg_recycle_dry') }
    if (-not (Get-Command -Name 'Clear-RecycleBin' -ErrorAction SilentlyContinue)) {
        return New-ActionResult 'DILEWATI' (T 'msg_recycle_unavailable')
    }

    $drives = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=2 OR DriveType=3' -ErrorAction SilentlyContinue)
    $cleared = 0
    $failed = 0
    $missing = 0
    $errors = New-Object System.Collections.Generic.List[string]
    foreach ($drive in $drives) {
        $letter = ([string]$drive.DeviceID).Substring(0, 1)
        $binPath = '{0}:\$Recycle.Bin' -f $letter
        if (-not (Test-Path -LiteralPath $binPath)) { $missing++; continue }
        try {
            Clear-RecycleBin -DriveLetter $letter -Force -Confirm:$false -ErrorAction Stop
            $cleared++
        } catch {
            $errors.Add(($letter + ': ' + $_.Exception.Message))
            $failed++
        }
    }
    if ($cleared -eq 0 -and $failed -eq 0) {
        return New-ActionResult 'DILEWATI' (T 'msg_recycle_none')
    }
    $detail = (T 'msg_recycle_done_fmt' $cleared $failed)
    if ($missing -gt 0) { $detail += (T 'msg_recycle_missing_fmt' $missing) }
    if ($failed -gt 0) {
        return New-ActionResult 'GAGAL' ($detail + (Get-ErrorSummary -Errors @($errors)))
    }
    return New-ActionResult 'OK' $detail
}

function Invoke-EventLogsAction {
    param([hashtable]$Action, [bool]$DryRun)

    $logs = @($Action.Logs)
    if ($DryRun) { return New-ActionResult 'DRY-RUN' (T 'msg_eventlog_dry_fmt' ($logs -join ', ')) }
    $cleared = 0
    $failed = 0
    $errors = New-Object System.Collections.Generic.List[string]
    foreach ($log in $logs) {
        try {
            Clear-EventLog -LogName $log -ErrorAction Stop
            $cleared++
        } catch {
            $errors.Add(($log + ': ' + $_.Exception.Message))
            $failed++
        }
    }
    if ($cleared -eq 0) {
        return New-ActionResult 'GAGAL' ((T 'msg_eventlog_none') + (Get-ErrorSummary -Errors @($errors)))
    }
    $detail = (T 'msg_eventlog_done_fmt' $cleared $failed)
    if ($failed -gt 0) { $detail += (Get-ErrorSummary -Errors @($errors)) }
    return New-ActionResult 'OK' $detail
}

function Invoke-Catroot2Action {
    param([bool]$DryRun)

    $catroot2 = Join-Path $env:SystemRoot 'System32\catroot2'
    if (-not (Test-Path -LiteralPath $catroot2 -PathType Container)) {
        return New-ActionResult 'DILEWATI' (T 'msg_folder_missing_fmt' $catroot2)
    }
    if ($DryRun) { return New-ActionResult 'DRY-RUN' (T 'msg_catroot2_dry_fmt' $catroot2) }

    $records = @(Suspend-Services -Names @('cryptsvc'))
    $result = $null
    try {
        $newName = 'catroot2.old_' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Rename-Item -LiteralPath $catroot2 -NewName $newName -Force -ErrorAction Stop
        $result = New-ActionResult 'OK' (T 'msg_catroot2_ok_fmt' $newName)
    } catch {
        $result = New-ActionResult 'GAGAL' (T 'msg_catroot2_failed_fmt' $_.Exception.Message)
    } finally {
        Resume-Services -Records $records
    }
    return $result
}

function Invoke-OptionAction {
    param([object]$Option, [bool]$DryRun)

    $action = $Option.Action
    if ($null -eq $action) {
        return New-ActionResult 'GAGAL' (T 'msg_no_action')
    }
    switch ($action.Kind) {
        'ClearFolder'       { return Invoke-ClearFolderAction -Action $action -DryRun $DryRun }
        'DeleteFiles'       { return Invoke-DeleteFilesAction -Action $action -DryRun $DryRun }
        'DeletePaths'       { return Invoke-DeletePathsAction -Action $action -DryRun $DryRun }
        'Dism'              { return Invoke-DismAction -Action $action -DryRun $DryRun }
        'ExternalSequence'  { return Invoke-ExternalSequenceAction -Action $action -DryRun $DryRun }
        'DnsCache'          { return Invoke-DnsCacheAction -DryRun $DryRun }
        'Clipboard'         { return Invoke-ClipboardAction -DryRun $DryRun }
        'RegistryValues'    { return Invoke-RegistryValuesAction -Action $action -DryRun $DryRun }
        'Cleanmgr'          { return Invoke-CleanmgrAction -DryRun $DryRun }
        'ScheduledTask'     { return Invoke-ScheduledTaskAction -Action $action -DryRun $DryRun }
        'TrimWorkingSet'    { return Invoke-TrimWorkingSetAction -DryRun $DryRun }
        'ExplorerCache'     { return Invoke-ExplorerCacheAction -Action $action -DryRun $DryRun }
        'RecycleBin'        { return Invoke-RecycleBinAction -DryRun $DryRun }
        'EventLogs'         { return Invoke-EventLogsAction -Action $action -DryRun $DryRun }
        'Catroot2'          { return Invoke-Catroot2Action -DryRun $DryRun }
        default             { return New-ActionResult 'GAGAL' (T 'msg_unknown_kind_fmt' $action.Kind) }
    }
}

function Invoke-CustomFolderTask {
    param([string]$Path, [bool]$DryRun)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        return New-ActionResult 'DILEWATI' (T 'msg_folder_missing_fmt' $Path)
    }
    if (Test-PathChainContainsReparse -Path $Path) {
        return New-ActionResult 'GAGAL' (T 'msg_reparse_blocked_fmt' $Path)
    }
    $result = Clear-FolderContent -Path $Path -DryRun $DryRun
    return Get-AccumulatedResult -Removed $result.Removed -Failed $result.Failed -Missing 0 -Errors @($result.Errors) -DryRun $DryRun
}

