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

# ============================================================================
# LOCALIZATION
# ============================================================================

$script:Lang = 'id'

$script:TextId = @{
    app_title              = 'JUNKCLEANER'
    app_tagline            = 'Pembersih sampah Windows'
    header_dry             = 'DRY-RUN'
    header_active          = 'AKTIF'
    header_admin           = 'ADMIN'
    header_user            = 'USER'
    header_selected        = 'DIPILIH'
    theme_label            = 'Tema'
    language_label         = 'Bahasa'
    on                     = 'ON'
    off                    = 'OFF'
    yes                    = 'Ya'
    no                     = 'Tidak'
    back                   = 'Kembali'
    cancel                 = 'Batal'
    ok                     = 'OK'
    enter_continue         = 'Enter untuk melanjutkan'
    esc_back               = 'Esc kembali'
    esc_cancel             = 'Esc batal'
    enter_open             = 'Enter buka'
    enter_select           = 'Enter pilih'
    enter_run              = 'Enter jalankan'
    enter_apply            = 'Enter terapkan'
    space_toggle           = 'Space toggle'
    updown                 = 'Up/Down'
    all_shortcut           = 'semua'
    none_shortcut          = 'kosong'
    quit_hint              = 'Q keluar'
    wait                   = 'Harap tunggu...'
    yes_no_hint            = 'Y/Ya atau N/Tidak, Esc batal'
    main_title             = 'MENU UTAMA'
    main_subtitle          = 'Pilih tindakan, lalu tekan Enter'
    menu_presets           = 'Preset cepat'
    menu_presets_desc      = 'Pilihan aman siap pakai untuk harian, gaming, mendalam, atau developer.'
    menu_categories        = 'Pilih per kategori'
    menu_categories_desc   = '52 opsi dalam 8 kategori, termasuk opsi Lanjutan.'
    menu_search            = 'Cari opsi'
    menu_search_desc       = 'Cari berdasarkan nama, target, atau deskripsi.'
    menu_custom            = 'Folder kustom'
    menu_custom_desc       = 'Tambahkan folder sendiri dengan validasi keamanan.'
    menu_settings          = 'Pengaturan'
    menu_settings_desc     = 'Tema, bahasa, Dry-Run, restore point, dan log.'
    menu_run               = 'Ringkasan & jalankan'
    menu_run_desc          = 'Periksa pilihan lalu mulai pembersihan.'
    menu_quit              = 'Keluar'
    menu_quit_desc         = 'Keluar tanpa menjalankan pembersihan.'
    main_selected_fmt      = '{0} opsi dipilih, {1} folder kustom'
    preset_title           = 'PRESET CEPAT'
    preset_subtitle        = 'Preset hanya memilih opsi aman. Opsi Lanjutan harus dipilih manual.'
    preset_daily           = 'Harian (aman)'
    preset_daily_desc      = 'Cache dan log aman untuk pembersihan rutin.'
    preset_gaming          = 'Gaming & FPS'
    preset_gaming_desc     = 'Shader dan cache gaming untuk mengurangi stutter.'
    preset_deep            = 'Pembersihan mendalam (aman)'
    preset_deep_desc       = 'Semua opsi aman, tanpa opsi Lanjutan.'
    preset_dev             = 'Developer & kerja'
    preset_dev_desc        = 'Cache tooling, browser, dan log pengembangan.'
    preset_safe_all        = 'Semua opsi aman'
    preset_safe_all_desc   = 'Seluruh {0} opsi aman.'
    preset_all             = 'Semua 52 opsi'
    preset_all_desc        = 'Termasuk 9 opsi Lanjutan; konfirmasi LANJUT diperlukan.'
    preset_none            = 'Kosongkan pilihan'
    preset_none_desc       = 'Hapus semua opsi yang dipilih.'
    preset_count_fmt       = '{0} opsi'
    preset_applied_fmt     = 'Preset diterapkan: {0} opsi.'
    preset_cleared         = 'Pilihan dikosongkan.'
    category_title         = 'PILIH KATEGORI'
    category_subtitle      = 'Masuk ke kategori, lalu toggle opsi dengan Space/Enter.'
    category_count_fmt     = '{0}/{1} dipilih'
    category_risky_badge   = 'LANJUTAN'
    category_risky_desc    = 'Berisiko tinggi. Konfirmasi LANJUT diperlukan saat menjalankan.'
    options_detail_target  = 'Target'
    options_empty          = 'Tidak ada opsi yang dipilih di kategori ini.'
    search_title           = 'CARI OPSI'
    search_prompt          = 'Kata kunci'
    search_hint            = 'Cari nama, target, atau deskripsi.'
    search_results_fmt     = 'Hasil untuk "{0}"'
    search_no_results      = 'Tidak ada opsi yang cocok.'
    search_empty           = 'Kata kunci tidak boleh kosong.'
    custom_title           = 'FOLDER KUSTOM'
    custom_subtitle        = 'Isi folder akan dihapus; folder utama tetap ada.'
    custom_add             = 'Tambah folder'
    custom_add_desc        = 'Masukkan path absolut yang sudah ada.'
    custom_empty           = 'Belum ada folder kustom.'
    custom_remove          = 'Hapus dari daftar'
    custom_remove_short    = 'Hapus'
    custom_remove_confirm  = 'Hapus "{0}" dari daftar?'
    custom_added_fmt       = 'Ditambahkan: {0}'
    custom_removed_fmt     = 'Dihapus dari daftar: {0}'
    custom_input_title     = 'TAMBAH FOLDER'
    custom_input_prompt    = 'Path folder (contoh: D:\Temp)'
    custom_duplicate       = 'Folder sudah ada dalam daftar.'
    custom_depth_warning   = 'Folder ini berada di level atas. Seluruh isinya akan dihapus. Lanjutkan?'
    settings_title         = 'PENGATURAN'
    settings_subtitle      = 'Perubahan tema dan bahasa disimpan otomatis.'
    settings_theme         = 'Tema'
    settings_language      = 'Bahasa'
    settings_dryrun        = 'Dry-Run'
    settings_dryrun_on     = 'Aktif: tidak ada file yang dihapus.'
    settings_dryrun_off    = 'Nonaktif: file akan dihapus permanen saat dijalankan.'
    settings_restore       = 'Restore Point Sistem'
    settings_restore_desc  = 'Dibuat sebelum eksekusi mode aktif.'
    settings_log           = 'File log'
    settings_log_desc      = 'Simpan laporan eksekusi ke Desktop.'
    settings_logdir        = 'Folder log'
    settings_logdir_desc   = 'Lokasi penyimpanan laporan.'
    settings_back_desc     = 'Simpan dan kembali ke menu utama.'
    theme_picker_title     = 'PILIH TEMA'
    theme_picker_hint      = 'Perubahan langsung terlihat. Enter simpan, Esc batal.'
    theme_saved_fmt        = 'Tema disimpan: {0}'
    language_picker_title  = 'PILIH BAHASA'
    language_picker_hint   = 'Enter terapkan, Esc batal.'
    language_saved_fmt     = 'Bahasa: {0}'
    dryrun_off_title       = 'MATIKAN DRY-RUN?'
    dryrun_off_message     = 'Mode aktif akan menghapus file secara permanen. Yakin melanjutkan?'
    logdir_title           = 'FOLDER LOG'
    logdir_prompt          = 'Path folder log'
    logdir_invalid         = 'Folder tidak valid atau tidak ditemukan.'
    run_title              = 'RINGKASAN & JALANKAN'
    run_subtitle           = 'Periksa pilihan sebelum eksekusi.'
    run_mode               = 'Mode'
    run_restore            = 'Restore point'
    run_log                = 'Log'
    run_logdir             = 'Folder log'
    run_selected_title     = 'OPSI DIPILIH'
    run_custom_title       = 'FOLDER KUSTOM'
    run_none               = 'Belum ada opsi atau folder kustom yang dipilih.'
    run_start              = 'Jalankan sekarang'
    run_start_desc         = 'Mulai pembersihan sesuai mode dan pilihan saat ini.'
    run_risky_warning_fmt  = '{0} opsi Lanjutan dipilih'
    run_risky_warning_desc = 'Berisiko tinggi. Konfirmasi LANJUT akan diminta.'
    run_dry_confirm_title  = 'MULAI DRY-RUN?'
    run_dry_confirm_msg    = 'Semua aksi akan disimulasikan. Tidak ada file yang dihapus.'
    run_active_title       = 'MULAI MODE AKTIF?'
    run_active_msg         = 'File dan data akan DIHAPUS PERMANEN. Pastikan backup jika perlu.'
    run_cancelled          = 'Dibatalkan.'
    risky_title            = 'PERINGATAN OPSI LANJUTAN'
    risky_subtitle         = 'Opsi berikut berisiko tinggi dan bisa merusak sistem atau menghilangkan data.'
    risky_prompt           = 'Ketik LANJUT (huruf kapital) untuk melanjutkan'
    risky_wrong            = 'Konfirmasi salah. Ketik LANJUT persis seperti yang diminta.'
    risky_cancel           = 'Dibatalkan: konfirmasi LANJUT tidak diberikan.'
    exec_title             = 'MENJALANKAN PEMBERSIHAN'
    exec_progress_fmt      = '{0}/{1} tugas'
    exec_restore_title     = 'MEMBUAT RESTORE POINT'
    exec_restore_wait      = 'Mohon tunggu, Windows sedang membuat restore point...'
    exec_restore_ok        = 'Restore point berhasil dibuat.'
    exec_restore_fail      = 'Restore point gagal dibuat.'
    exec_restore_continue  = 'Lanjut tanpa restore point?'
    exec_restore_skipped   = 'Restore point dilewati (Dry-Run).'
    exec_wait              = 'Harap tunggu, jangan tutup jendela ini.'
    exec_done_title        = 'PEMBERSIHAN SELESAI'
    exec_done_dry_title    = 'SIMULASI SELESAI'
    exec_total_fmt         = 'Total tugas: {0}'
    exec_ok_fmt            = 'Berhasil: {0}'
    exec_dry_fmt           = 'Disimulasikan: {0}'
    exec_skip_fmt          = 'Dilewati: {0}'
    exec_fail_fmt          = 'Gagal: {0}'
    exec_duration_fmt      = 'Durasi: {0} detik'
    exec_free_fmt          = 'Ruang bebas: {0} MB -> {1} MB ({2} MB)'
    exec_free_na           = 'Ruang bebas: tidak berubah (dry-run)'
    exec_failed_title      = 'TUGAS GAGAL'
    exec_no_failed         = 'Tidak ada tugas yang gagal.'
    exec_log_fmt           = 'Log: {0}'
    exec_log_file_fmt      = 'File: {0}'
    exec_result_subtitle   = 'Ringkasan hasil eksekusi.'
    exec_return            = 'kembali ke menu utama'
    exec_cancelled         = 'Dibatalkan sebelum eksekusi.'
    status_ok              = 'OK'
    status_failed          = 'GAGAL'
    status_skipped         = 'DILEWATI'
    status_dry             = 'DRY-RUN'
    status_running         = 'BERJALAN'
    status_pending         = 'MENUNGGU'
    safety_very_safe       = 'Sangat Aman'
    safety_safe            = 'Aman'
    safety_advanced        = 'Lanjutan'
    session_title          = 'AKSES ADMINISTRATOR'
    session_subtitle       = 'Script ini tidak berjalan sebagai Administrator.'
    session_desc           = 'Tugas sistem seperti service, event log, DISM, dan Recycle Bin akan gagal tanpa hak admin.'
    session_elevate        = 'Elevasi ulang sekarang (UAC)'
    session_elevate_desc   = 'Buka jendela baru dengan hak Administrator.'
    session_continue       = 'Lanjut tanpa Administrator'
    session_continue_desc  = 'Tugas yang butuh admin akan dilaporkan gagal.'
    session_exit           = 'Keluar'
    session_exit_desc      = 'Tutup JunkCleaner.'
    session_elevate_failed = 'Elevasi dibatalkan atau gagal.'
    session_elevated_user  = 'Proses diluncurkan dengan -Elevated tetapi token Administrator tidak terdeteksi.'
    log_time               = 'Waktu'
    log_mode               = 'Mode'
    log_user               = 'User'
    log_admin              = 'Admin'
    log_selected_fmt       = 'Opsi dipilih: {0}, folder kustom: {1}'
    log_restore_fmt        = 'Restore Point Sistem: {0}'
    log_restore_skipped    = 'Restore Point Sistem dilewati (dry-run).'
    log_task_fmt           = 'OPSI {0} -> {1}: {2}'
    log_folder_fmt         = 'FOLDER {0} -> {1}: {2}'
    log_summary            = '===== RINGKASAN ====='
    log_summary_fmt        = 'Total tugas: {0}, OK: {1}, DRY-RUN: {2}, DILEWATI: {3}, GAGAL: {4}, durasi: {5}s'
    log_done               = 'SELESAI.'
    log_done_failed        = 'SELESAI DENGAN KEGAGALAN.'
    log_cancelled          = 'Dibatalkan.'
    log_restore_failed     = 'Restore point gagal; pengguna memilih berhenti.'
    start_requires_console = 'JunkCleaner memerlukan console interaktif. Jalankan langsung di PowerShell.'
    catalog_error_fmt      = 'Katalog berisi {0} opsi, seharusnya 52. Periksa data katalog.'
    catalog_duplicate_fmt  = 'ID opsi duplikat ditemukan: {0}'
    goodbye                = 'Keluar. Tidak ada proses yang dibiarkan berjalan.'
}

$script:TextEn = @{
    app_title              = 'JUNKCLEANER'
    app_tagline            = 'Windows junk cleaner'
    header_dry             = 'DRY-RUN'
    header_active          = 'ACTIVE'
    header_admin           = 'ADMIN'
    header_user            = 'USER'
    header_selected        = 'SELECTED'
    theme_label            = 'Theme'
    language_label         = 'Language'
    on                     = 'ON'
    off                    = 'OFF'
    yes                    = 'Yes'
    no                     = 'No'
    back                   = 'Back'
    cancel                 = 'Cancel'
    ok                     = 'OK'
    enter_continue         = 'Press Enter to continue'
    esc_back               = 'Esc back'
    esc_cancel             = 'Esc cancel'
    enter_open             = 'Enter open'
    enter_select           = 'Enter select'
    enter_run              = 'Enter run'
    enter_apply            = 'Enter apply'
    space_toggle           = 'Space toggle'
    updown                 = 'Up/Down'
    all_shortcut           = 'all'
    none_shortcut          = 'clear'
    quit_hint              = 'Q quit'
    wait                   = 'Please wait...'
    yes_no_hint            = 'Y/Yes or N/No, Esc cancel'
    main_title             = 'MAIN MENU'
    main_subtitle          = 'Choose an action, then press Enter'
    menu_presets           = 'Quick presets'
    menu_presets_desc      = 'Ready-made safe selections for daily, gaming, deep, or developer use.'
    menu_categories        = 'Browse by category'
    menu_categories_desc   = '52 options in 8 categories, including Advanced options.'
    menu_search            = 'Search options'
    menu_search_desc       = 'Search by name, target, or description.'
    menu_custom            = 'Custom folders'
    menu_custom_desc       = 'Add your own folders with safety validation.'
    menu_settings          = 'Settings'
    menu_settings_desc     = 'Theme, language, Dry-Run, restore point, and logging.'
    menu_run               = 'Summary & run'
    menu_run_desc          = 'Review the selection and start cleaning.'
    menu_quit              = 'Quit'
    menu_quit_desc         = 'Exit without running cleanup.'
    main_selected_fmt      = '{0} options selected, {1} custom folders'
    preset_title           = 'QUICK PRESETS'
    preset_subtitle        = 'Presets only select safe options. Advanced options must be selected manually.'
    preset_daily           = 'Daily (safe)'
    preset_daily_desc      = 'Safe cache and logs for routine cleanup.'
    preset_gaming          = 'Gaming & FPS'
    preset_gaming_desc     = 'Shader and gaming caches to reduce stutter.'
    preset_deep            = 'Deep clean (safe)'
    preset_deep_desc       = 'All safe options, excluding Advanced options.'
    preset_dev             = 'Developer & work'
    preset_dev_desc        = 'Tooling, browser, and development caches.'
    preset_safe_all        = 'All safe options'
    preset_safe_all_desc   = 'All {0} safe options.'
    preset_all             = 'All 52 options'
    preset_all_desc        = 'Includes 9 Advanced options; LANJUT confirmation is required.'
    preset_none            = 'Clear selection'
    preset_none_desc       = 'Remove all selected options.'
    preset_count_fmt       = '{0} options'
    preset_applied_fmt     = 'Preset applied: {0} options.'
    preset_cleared         = 'Selection cleared.'
    category_title         = 'CHOOSE CATEGORY'
    category_subtitle      = 'Open a category, then toggle options with Space/Enter.'
    category_count_fmt     = '{0}/{1} selected'
    category_risky_badge   = 'ADVANCED'
    category_risky_desc    = 'High risk. LANJUT confirmation is required before running.'
    options_detail_target  = 'Target'
    options_empty          = 'No options selected in this category.'
    search_title           = 'SEARCH OPTIONS'
    search_prompt          = 'Keyword'
    search_hint            = 'Search name, target, or description.'
    search_results_fmt     = 'Results for "{0}"'
    search_no_results      = 'No matching options.'
    search_empty           = 'Keyword cannot be empty.'
    custom_title           = 'CUSTOM FOLDERS'
    custom_subtitle        = 'Folder contents will be removed; the folder itself stays.'
    custom_add             = 'Add folder'
    custom_add_desc        = 'Enter an existing absolute path.'
    custom_empty           = 'No custom folders yet.'
    custom_remove          = 'Remove from list'
    custom_remove_short    = 'Remove'
    custom_remove_confirm  = 'Remove "{0}" from the list?'
    custom_added_fmt       = 'Added: {0}'
    custom_removed_fmt     = 'Removed from list: {0}'
    custom_input_title     = 'ADD FOLDER'
    custom_input_prompt    = 'Folder path (example: D:\Temp)'
    custom_duplicate       = 'Folder is already in the list.'
    custom_depth_warning   = 'This folder is at a top level. All contents will be removed. Continue?'
    settings_title         = 'SETTINGS'
    settings_subtitle      = 'Theme and language changes are saved automatically.'
    settings_theme         = 'Theme'
    settings_language      = 'Language'
    settings_dryrun        = 'Dry-Run'
    settings_dryrun_on     = 'On: no files will be deleted.'
    settings_dryrun_off    = 'Off: files will be permanently deleted when running.'
    settings_restore       = 'System Restore Point'
    settings_restore_desc  = 'Created before an active run.'
    settings_log           = 'Log file'
    settings_log_desc      = 'Save the execution report to the Desktop.'
    settings_logdir        = 'Log folder'
    settings_logdir_desc   = 'Where reports are saved.'
    settings_back_desc     = 'Save and return to the main menu.'
    theme_picker_title     = 'CHOOSE THEME'
    theme_picker_hint      = 'Changes preview live. Enter saves, Esc cancels.'
    theme_saved_fmt        = 'Theme saved: {0}'
    language_picker_title  = 'CHOOSE LANGUAGE'
    language_picker_hint   = 'Enter applies, Esc cancels.'
    language_saved_fmt     = 'Language: {0}'
    dryrun_off_title       = 'TURN OFF DRY-RUN?'
    dryrun_off_message     = 'Active mode permanently deletes files. Are you sure?'
    logdir_title           = 'LOG FOLDER'
    logdir_prompt          = 'Log folder path'
    logdir_invalid         = 'Folder is invalid or not found.'
    run_title              = 'SUMMARY & RUN'
    run_subtitle           = 'Review the selection before running.'
    run_mode               = 'Mode'
    run_restore            = 'Restore point'
    run_log                = 'Log'
    run_logdir             = 'Log folder'
    run_selected_title     = 'SELECTED OPTIONS'
    run_custom_title       = 'CUSTOM FOLDERS'
    run_none               = 'No options or custom folders selected yet.'
    run_start              = 'Run now'
    run_start_desc         = 'Start cleaning with the current mode and selection.'
    run_risky_warning_fmt  = '{0} Advanced options selected'
    run_risky_warning_desc = 'High risk. LANJUT confirmation will be requested.'
    run_dry_confirm_title  = 'START DRY-RUN?'
    run_dry_confirm_msg    = 'All actions will be simulated. No files will be deleted.'
    run_active_title       = 'START ACTIVE MODE?'
    run_active_msg         = 'Files and data will be PERMANENTLY DELETED. Make a backup if needed.'
    run_cancelled          = 'Cancelled.'
    risky_title            = 'ADVANCED OPTION WARNING'
    risky_subtitle         = 'The following options are high risk and can damage the system or lose data.'
    risky_prompt           = 'Type LANJUT (uppercase) to continue'
    risky_wrong            = 'Wrong confirmation. Type LANJUT exactly as requested.'
    risky_cancel           = 'Cancelled: LANJUT confirmation not provided.'
    exec_title             = 'RUNNING CLEANUP'
    exec_progress_fmt      = '{0}/{1} tasks'
    exec_restore_title     = 'CREATING RESTORE POINT'
    exec_restore_wait      = 'Please wait, Windows is creating a restore point...'
    exec_restore_ok        = 'Restore point created successfully.'
    exec_restore_fail      = 'Restore point creation failed.'
    exec_restore_continue  = 'Continue without a restore point?'
    exec_restore_skipped   = 'Restore point skipped (Dry-Run).'
    exec_wait              = 'Please wait; do not close this window.'
    exec_done_title        = 'CLEANUP FINISHED'
    exec_done_dry_title    = 'SIMULATION FINISHED'
    exec_total_fmt         = 'Total tasks: {0}'
    exec_ok_fmt            = 'Succeeded: {0}'
    exec_dry_fmt           = 'Simulated: {0}'
    exec_skip_fmt          = 'Skipped: {0}'
    exec_fail_fmt          = 'Failed: {0}'
    exec_duration_fmt      = 'Duration: {0} seconds'
    exec_free_fmt          = 'Free space: {0} MB -> {1} MB ({2} MB)'
    exec_free_na           = 'Free space: unchanged (dry-run)'
    exec_failed_title      = 'FAILED TASKS'
    exec_no_failed         = 'No tasks failed.'
    exec_log_fmt           = 'Log: {0}'
    exec_log_file_fmt      = 'File: {0}'
    exec_result_subtitle   = 'Execution result summary.'
    exec_return            = 'return to the main menu'
    exec_cancelled         = 'Cancelled before execution.'
    status_ok              = 'OK'
    status_failed          = 'FAILED'
    status_skipped         = 'SKIPPED'
    status_dry             = 'DRY-RUN'
    status_running         = 'RUNNING'
    status_pending         = 'PENDING'
    safety_very_safe       = 'Very Safe'
    safety_safe            = 'Safe'
    safety_advanced        = 'Advanced'
    session_title          = 'ADMINISTRATOR ACCESS'
    session_subtitle       = 'This script is not running as Administrator.'
    session_desc           = 'System tasks such as services, event logs, DISM, and Recycle Bin will fail without admin rights.'
    session_elevate        = 'Relaunch elevated (UAC)'
    session_elevate_desc   = 'Open a new window with Administrator rights.'
    session_continue       = 'Continue without Administrator'
    session_continue_desc  = 'Tasks requiring admin will be reported as failed.'
    session_exit           = 'Exit'
    session_exit_desc      = 'Close JunkCleaner.'
    session_elevate_failed = 'Elevation was cancelled or failed.'
    session_elevated_user  = 'Process was launched with -Elevated but no Administrator token was detected.'
    log_time               = 'Time'
    log_mode               = 'Mode'
    log_user               = 'User'
    log_admin              = 'Admin'
    log_selected_fmt       = 'Selected options: {0}, custom folders: {1}'
    log_restore_fmt        = 'System Restore Point: {0}'
    log_restore_skipped    = 'System Restore Point skipped (dry-run).'
    log_task_fmt           = 'OPTION {0} -> {1}: {2}'
    log_folder_fmt         = 'FOLDER {0} -> {1}: {2}'
    log_summary            = '===== SUMMARY ====='
    log_summary_fmt        = 'Total tasks: {0}, OK: {1}, DRY-RUN: {2}, SKIPPED: {3}, FAILED: {4}, duration: {5}s'
    log_done               = 'DONE.'
    log_done_failed        = 'DONE WITH FAILURES.'
    log_cancelled          = 'Cancelled.'
    log_restore_failed     = 'Restore point failed; user chose to stop.'
    start_requires_console = 'JunkCleaner requires an interactive console. Run it directly in PowerShell.'
    catalog_error_fmt      = 'Catalog contains {0} options, expected 52. Check the catalog data.'
    catalog_duplicate_fmt  = 'Duplicate option ID found: {0}'
    goodbye                = 'Exited. No processes were left running.'
}

$script:EnOptions = @{
    user_temp             = @{ Name = 'User Temp'; Desc = 'Removes temporary files for the current user. Files in use by apps are skipped.' }
    win_temp              = @{ Name = 'Windows System Temp'; Desc = 'Removes system-level temporary files and leftover installer extraction data.' }
    prefetch              = @{ Name = 'Windows Prefetch'; Desc = 'Removes the application launch cache. Windows rebuilds it; apps may open slower the first time.' }
    wer_cache             = @{ Name = 'Windows Error Reporting'; Desc = 'Removes queued and archived Windows Error Reporting crash reports.' }
    crash_dumps           = @{ Name = 'Crash Dumps & Minidumps'; Desc = 'Removes memory dumps from past BSODs or app crashes. Useful for analysis; delete only if not needed.' }
    cbs_dism_logs         = @{ Name = 'CBS & DISM Logs'; Desc = 'Removes accumulated CBS and DISM servicing logs.' }
    chkdsk_files          = @{ Name = 'Chkdsk Leftover Files'; Desc = 'Removes *.CHK fragments in the drive root and the found.000 folder. found.000 may contain recovered file fragments.' }
    defender_cache        = @{ Name = 'Windows Defender Scan History'; Desc = 'Removes Windows Defender scan history and temporary scan cache.' }
    win_update_cache      = @{ Name = 'Windows Update Download Cache'; Desc = 'Temporarily stops wuauserv and BITS, clears downloaded updates, then restarts services that were running.' }
    delivery_opt          = @{ Name = 'Delivery Optimization Cache'; Desc = 'Removes the Windows peer-to-peer update delivery cache.' }
    dism_cleanup          = @{ Name = 'DISM Component Store Cleanup'; Desc = 'Cleans obsolete components in WinSxS. This can take a long time.' }
    dx_shader             = @{ Name = 'DirectX Shader Cache'; Desc = 'Removes old DirectX shader compilations to reduce stutter in DirectX 11/12 games.' }
    nvidia_shader         = @{ Name = 'NVIDIA GPU Shader Cache'; Desc = 'Removes the NVIDIA driver shader cache after a driver update or game patch.' }
    amd_shader            = @{ Name = 'AMD Radeon Shader Cache'; Desc = 'Removes the AMD driver shader cache so game shaders are rebuilt cleanly.' }
    intel_shader          = @{ Name = 'Intel Graphics Shader Cache'; Desc = 'Cleans shader cache for Intel UHD, Iris Xe, and Arc graphics.' }
    font_cache            = @{ Name = 'Windows Font Cache'; Desc = 'Removes the font cache after temporarily stopping the FontCache service.' }
    flush_dns             = @{ Name = 'DNS Resolver Cache'; Desc = 'Flushes the local DNS resolver cache to fix connection or changed-site issues.' }
    arp_netbios           = @{ Name = 'ARP & NetBIOS Cache'; Desc = 'Refreshes the ARP table and NetBIOS name cache. nbtstat -RR is skipped when WINS is absent.' }
    bits_winhttp          = @{ Name = 'BITS Transfer Queue'; Desc = 'Removes stuck BITS transfer jobs. Active transfers will be interrupted.' }
    ms_store_cache        = @{ Name = 'Microsoft Store LocalCache'; Desc = 'Removes temporary Microsoft Store cache without changing accounts or installed apps.' }
    ms_teams_cache        = @{ Name = 'Microsoft Teams Cache'; Desc = 'Cleans media and script caches for Teams Classic and New Teams without removing sign-in data.' }
    onedrive_cache        = @{ Name = 'OneDrive Diagnostic Logs'; Desc = 'Removes OneDrive diagnostic logs. Cloud files and local documents are untouched.' }
    widgets_webview2      = @{ Name = 'Windows Widgets & WebView2'; Desc = 'Cleans the Windows 11 Widgets panel and WebView2 runtime cache.' }
    chrome_cache          = @{ Name = 'Google Chrome Cache'; Desc = 'Removes Cache and Code Cache for every Chrome profile. Bookmarks and passwords are safe.' }
    edge_cache            = @{ Name = 'Microsoft Edge Cache'; Desc = 'Removes Cache and Code Cache for every Edge profile without touching sign-in sessions.' }
    firefox_cache         = @{ Name = 'Mozilla Firefox Cache'; Desc = 'Removes cache2 and startupCache for every Firefox profile.' }
    brave_cache           = @{ Name = 'Brave Browser Cache'; Desc = 'Removes Cache and Code Cache for every Brave profile.' }
    opera_cache           = @{ Name = 'Opera & Opera GX Cache'; Desc = 'Removes temporary Opera and Opera GX cache.' }
    vivaldi_cache         = @{ Name = 'Vivaldi Browser Cache'; Desc = 'Removes Cache and Code Cache for Vivaldi.' }
    discord_cache         = @{ Name = 'Discord Cache'; Desc = 'Removes temporary Discord image and video cache without signing you out.' }
    spotify_cache         = @{ Name = 'Spotify Cache'; Desc = 'Cleans the internal browser cache and temporary data of Spotify.' }
    steam_cache           = @{ Name = 'Steam Cache'; Desc = 'Removes Steam store and internal browser cache. Games and save data are safe.' }
    epic_cache            = @{ Name = 'Epic Games Launcher Webcache'; Desc = 'Cleans the Epic Games Launcher web cache without touching installed games.' }
    vscode_cache          = @{ Name = 'Visual Studio Code Cache'; Desc = 'Removes VS Code V8 and GPU caches. Extensions and settings remain safe.' }
    npm_yarn_pip          = @{ Name = 'NPM, Yarn & Pip Cache'; Desc = 'Removes NPM, Yarn, and Pip download caches. The next installs may be slower.' }
    adobe_cache           = @{ Name = 'Adobe Media Cache'; Desc = 'Cleans Adobe Premiere Pro, After Effects, and Media Encoder media cache.' }
    java_dotnet_cache     = @{ Name = 'Java & .NET Cache'; Desc = 'Removes Java Deployment and NuGet v3 caches.' }
    recent_jumplists      = @{ Name = 'Recent Files & Jump Lists'; Desc = 'Removes recent-file shortcuts and Taskbar Jump Lists. Original documents stay intact.' }
    clipboard_clear       = @{ Name = 'Clear Clipboard'; Desc = 'Clears text or image data currently stored in the clipboard.' }
    run_explorer_history  = @{ Name = 'Run & Explorer Search History'; Desc = 'Removes Run dialog (Win+R) history and File Explorer search history.' }
    disk_cleanup          = @{ Name = 'Windows Disk Cleanup'; Desc = 'Runs the official cleanmgr.exe utility with the /verylowdisk preset. A GUI progress window may appear.' }
    storage_sense         = @{ Name = 'Storage Sense Trigger'; Desc = 'Triggers the built-in Windows Storage Sense cleanup task.' }
    standby_ram           = @{ Name = 'Process Working Set Trim'; Desc = 'Trims background process working sets. This is NOT standby RAM cache cleanup and may cause paging.' }
    win_setup_temp        = @{ Name = 'Windows Setup & Upgrade Temp'; Desc = 'Removes leftover Windows upgrade folders and Panther logs. Can break a pending upgrade.' }
    event_logs            = @{ Name = 'Windows Event Viewer Logs'; Desc = 'Clears Application, System, and Setup event logs. Diagnostic and forensic history is lost permanently.' }
    dism_resetbase        = @{ Name = 'DISM ResetBase'; Desc = 'Permanently removes old update component backups. Previously installed updates can no longer be uninstalled.' }
    catroot2_reset        = @{ Name = 'Catroot2 Cache Reset'; Desc = 'Stops cryptsvc and renames catroot2 to catroot2.old_<time>. Windows recreates the folder automatically.' }
    installer_patch_cache = @{ Name = 'Windows Installer Patch Cache'; Desc = 'Removes the MSI patch cache. Repair or uninstall of some apps may ask for the installer source.' }
    search_index          = @{ Name = 'Windows Search Index'; Desc = 'Deletes the Windows.edb search database. Windows Search may be empty until the index is rebuilt.' }
    thumb_cache           = @{ Name = 'Explorer Thumbnail Cache'; Desc = 'Temporarily closes File Explorer to remove thumbnail cache. All Explorer windows will close.' }
    icon_cache            = @{ Name = 'Explorer Icon Cache'; Desc = 'Temporarily closes File Explorer to remove icon cache. All Explorer windows will close.' }
    recycle_bin           = @{ Name = 'Recycle Bin All Drives'; Desc = 'Permanently empties the Recycle Bin on all drives. Deleted files cannot be recovered.' }
}

$script:EnCategories = @{
    'cat-1' = 'Temporary Files & System Logs'
    'cat-2' = 'Windows Update & System Components'
    'cat-3' = 'Graphics, Shaders & Display Cache'
    'cat-4' = 'Network, Store & Built-in Apps'
    'cat-5' = 'Web Browser Cache'
    'cat-6' = 'Popular Apps, Gaming & Developer'
    'cat-7' = 'Light Privacy & Windows Utilities'
    'cat-8' = 'ADVANCED - High Risk'
}




# ============================================================================
# ADDITIONAL STRINGS (TUI, validation, engine details)
# ============================================================================

$script:TextIdExtra = @{
    app_version              = 'v2.0'
    window_title             = 'JunkCleaner'
    too_small_title          = 'JENDELA TERLALU KECIL'
    too_small_message        = 'Perbesar terminal minimal 60x20. Tekan tombol apa saja untuk memeriksa ulang.'
    hint_move                = 'gerak'
    hint_select              = 'pilih'
    hint_toggle              = 'toggle'
    hint_back                = 'kembali'
    hint_quit                = 'keluar'
    hint_run                 = 'jalankan'
    hint_apply               = 'terapkan'
    hint_save                = 'simpan'
    hint_add                 = 'tambah'
    hint_remove              = 'hapus'
    hint_edit                = 'ubah'
    hint_yesno               = 'Y/N'
    hint_resize              = 'Perbesar jendela untuk melanjutkan'
    dialog_enter_hint        = 'Enter konfirmasi   Esc batal'
    dialog_input_hint        = 'Enter kirim   Esc batal'
    dialog_yes_hint          = 'Y ya   N tidak   Esc batal'
    dialog_confirm_hint      = 'Enter/Y ya   N/Esc batal'
    dialog_ok                = 'OK'
    dialog_close             = 'Tutup'
    theme_opencode           = 'OpenCode Dark'
    theme_opencode_desc      = 'Aksen hangat di atas hitam pekat. Tampilan default.'
    theme_midnight           = 'Midnight Blue'
    theme_midnight_desc      = 'Aksen biru dingin untuk sesi malam.'
    theme_nord               = 'Nord'
    theme_nord_desc          = 'Palet arktik lembut dengan kontras rendah.'
    theme_matrix             = 'Matrix'
    theme_matrix_desc        = 'Gaya terminal hijau di atas hitam murni.'
    theme_light              = 'Paper Light'
    theme_light_desc         = 'Tema terang kontras tinggi untuk ruangan bercahaya.'
    theme_preview_title      = 'PRATINJAU TEMA'
    theme_preview_text       = 'Teks utama yang nyaman dibaca.'
    theme_preview_muted      = 'Informasi sekunder yang lebih redup.'
    theme_preview_success    = 'Berhasil'
    theme_preview_warning    = 'Peringatan'
    theme_preview_danger     = 'Bahaya'
    language_id              = 'Indonesia'
    language_id_desc         = 'Bahasa antarmuka Indonesia.'
    language_en              = 'English'
    language_en_desc         = 'Bahasa antarmuka Inggris.'
    detail_target            = 'Target'
    detail_safety            = 'Keamanan'
    detail_description       = 'Deskripsi'
    options_counter_fmt      = '{0}/{1} opsi dipilih di kategori ini'
    options_risky_note       = 'Kategori ini berisi opsi berisiko tinggi. Konfirmasi LANJUT diperlukan saat menjalankan.'
    search_query_label       = 'Kata kunci'
    search_edit              = 'E ubah kata kunci'
    search_results_count_fmt = '{0} hasil'
    search_current_fmt       = 'Kueri: {0}'
    custom_list_hint         = 'A tambah   D hapus   Up/Down gerak'
    custom_delete_title      = 'HAPUS FOLDER?'
    custom_delete_message_fmt= 'Hapus "{0}" dari daftar? Folder aslinya tidak dihapus.'
    custom_rejected_title    = 'FOLDER DITOLAK'
    custom_confirm_title     = 'TAMBAH FOLDER?'
    custom_confirm_msg_fmt   = 'Tambahkan folder ini ke daftar pembersihan?'
    custom_depth_title       = 'FOLDER LEVEL ATAS'
    settings_toggle_hint     = 'Enter/Space ubah'
    settings_theme_desc      = 'Palet warna antarmuka.'
    settings_language_desc   = 'Bahasa antarmuka.'
    settings_updated         = 'Pengaturan diperbarui.'
    settings_save_failed     = 'Gagal menyimpan preferensi ke registry.'
    settings_logdir_title    = 'FOLDER LOG'
    settings_logdir_prompt   = 'Path folder log'
    settings_logdir_invalid  = 'Folder tidak valid atau tidak ditemukan.'
    run_options_fmt          = 'Opsi: {0}'
    run_folders_fmt          = 'Folder kustom: {0}'
    run_no_selection         = 'Pilih minimal satu opsi atau folder kustom.'
    run_ready                = 'Siap dijalankan.'
    run_confirm_continue     = 'Lanjutkan?'
    run_active_confirm       = 'Ketik Y untuk konfirmasi, N untuk batal.'
    exec_starting            = 'Menyiapkan...'
    exec_task_current_fmt    = 'Tugas saat ini: {0}'
    exec_no_tasks            = 'Tidak ada tugas yang dipilih.'
    exec_aborted             = 'Eksekusi dibatalkan.'
    exec_log_off             = 'Log dinonaktifkan.'
    exec_restore_failed_stop = 'Dibatalkan setelah restore point gagal.'
    exec_failed_more_fmt     = '...dan {0} tugas gagal lainnya'
    tag_ok                   = 'OK'
    tag_failed               = 'GGL'
    tag_skipped              = 'LWT'
    tag_dry                  = 'DRY'
    tag_running              = 'JAL'
    tag_pending              = 'TUNGGU'
    folder_task_fmt          = 'Folder: {0}'
    run_admin_warning        = 'Tanpa Administrator, sebagian tugas akan dilaporkan gagal.'
    run_dry_note             = 'Simulasi: tidak ada file yang dihapus.'
    run_active_note          = 'Mode aktif: file dan data dihapus permanen.'
    risky_more_fmt           = '...dan {0} opsi Lanjutan lainnya'
    risky_restore_note       = 'Restore Point Sistem tidak menjamin semuanya bisa dikembalikan.'
    app_crashed_title        = 'KESALAHAN TAK TERDUGA'
    app_crashed_message      = 'JunkCleaner berhenti karena kesalahan. Detail:'
    app_press_enter          = 'Tekan Enter untuk keluar'
    err_path_empty           = 'Path tidak boleh kosong.'
    err_path_control         = 'Path mengandung karakter kontrol.'
    err_path_wildcard        = 'Wildcard tidak diperbolehkan pada folder kustom.'
    err_path_traversal       = 'Path traversal (..) tidak diperbolehkan.'
    err_path_relative        = 'Gunakan path absolut, contoh: D:\Temp atau %LOCALAPPDATA%\MyApp\Cache.'
    err_path_unc             = 'Path UNC tidak didukung.'
    err_path_invalid_fmt     = 'Path tidak valid: {0}'
    err_path_not_found_fmt   = 'Folder tidak ditemukan: {0}'
    err_path_reparse         = 'Folder (atau induknya) berupa junction/symlink; tidak diizinkan.'
    err_root_drive           = 'Root drive tidak boleh dijadikan folder kustom.'
    err_system_path_fmt      = 'Path sistem dilindungi: {0}'
    err_profile_path_fmt     = 'Folder profil pengguna dilindungi: {0}'
    err_folder_empty         = 'Folder tidak boleh kosong.'
    err_absolute_required    = 'Gunakan path absolut.'
    err_folder_not_found_fmt = 'Folder tidak ditemukan: {0}'
    msg_custom_action        = 'Aksi kustom'
    msg_clipboard_target     = 'Clipboard Windows'
    msg_working_set_target   = 'WorkingSet proses (bukan standby cache)'
    msg_recycle_target       = 'Recycle Bin semua drive'
    target_dns               = 'Cache DNS klien'
    target_scheduled_fmt     = 'Task {0}'
    target_dism_fmt          = 'Dism.exe {0}'
    target_eventlog_fmt      = 'wevtutil cl {0}'
    target_catroot2          = '%SystemRoot%\System32\catroot2 (rename)'
    msg_deleted              = 'dihapus'
    msg_will_delete          = 'akan dihapus'
    msg_entries_fmt          = '{0} entri {1}'
    msg_failed_suffix_fmt    = ', {0} gagal'
    msg_missing_suffix_fmt   = ', {0} target tidak ada'
    msg_missing_only_fmt     = '{0} target tidak ditemukan'
    msg_nothing_to_clean     = 'tidak ada data untuk dibersihkan'
    msg_service_missing      = 'Service tidak ditemukan'
    msg_service_restart_fmt  = 'Gagal menyalakan kembali service {0}: {1}'
    msg_restore_failed_fmt   = 'Checkpoint-Computer gagal: {0}'
    msg_restore_unverified   = 'Restore point tidak dapat diverifikasi (System Protection mungkin nonaktif).'
    msg_restore_not_detected = 'Restore point baru tidak terdeteksi (kemungkinan limit 24 jam).'
    msg_restore_created_fmt  = 'Restore point dibuat: {0}'
    msg_dism_failed_fmt      = 'Gagal menjalankan dism.exe: {0}'
    msg_exit_code_fmt        = 'exit code {0}'
    msg_skipped_exit_fmt     = '{0} dilewati (exit code {1})'
    msg_cmd_ok_fmt           = '{0} perintah berhasil'
    msg_cmd_mixed_fmt        = '{0} perintah berhasil, {1} gagal: {2}'
    msg_dns_ok               = 'cache DNS dibersihkan'
    msg_clipboard_dry        = 'Kosongkan clipboard'
    msg_clipboard_ok         = 'clipboard dikosongkan'
    msg_cleanmgr_ok          = 'cleanmgr selesai (exit code 0)'
    msg_cleanmgr_exit_fmt    = 'cleanmgr exit code {0}'
    msg_task_trigger_fmt     = 'Pemicu task {0}SilentCleanup'
    msg_task_missing_fmt     = 'Task tidak ditemukan: {0}SilentCleanup'
    msg_task_ok              = 'Storage Sense / SilentCleanup dipicu'
    msg_reparse_blocked_fmt  = 'Folder (atau induknya) berupa junction/symlink: {0}'
    msg_no_action            = 'Aksi opsi tidak terdefinisi'
    msg_exception_fmt        = 'Exception: {0}'
    msg_unknown_kind_fmt     = 'Kind aksi tidak dikenal: {0}'
    msg_ws_load_failed_fmt   = 'Gagal memuat EmptyWorkingSet: {0}'
    msg_ws_call_failed_fmt   = '{0}: EmptyWorkingSet gagal'
    msg_no_process_100       = 'tidak ada proses dengan working set >= 100 MB'
    msg_processes_trim_fmt   = '{0} proses akan di-trim'
    msg_no_process_trimmed   = 'Tidak ada proses yang berhasil di-trim'
    msg_processes_trimmed_fmt= '{0} proses di-trim, {1} gagal'
    msg_explorer_missing     = 'file cache Explorer tidak ditemukan'
    msg_explorer_dry_fmt     = '{0} file cache Explorer akan dihapus'
    msg_explorer_close_fmt   = 'Gagal menutup explorer: {0}'
    msg_explorer_start_fmt   = 'Gagal menyalakan explorer: {0}'
    msg_recycle_dry          = 'Kosongkan Recycle Bin di semua drive'
    msg_recycle_unavailable  = 'cmdlet Clear-RecycleBin tidak tersedia'
    msg_recycle_done_fmt     = '{0} drive dikosongkan, {1} gagal'
    msg_recycle_missing_fmt  = ', {0} drive tanpa Recycle Bin'
    msg_recycle_none         = 'tidak ada Recycle Bin yang bisa dikosongkan'
    msg_eventlog_dry_fmt     = 'Clear-EventLog {0}'
    msg_eventlog_none        = 'Tidak ada event log yang berhasil dibersihkan'
    msg_eventlog_done_fmt    = '{0} log dibersihkan, {1} gagal'
    msg_catroot2_dry_fmt     = 'Rename {0} ke catroot2.old_<waktu>, restart cryptsvc'
    msg_catroot2_ok_fmt      = 'catroot2 diganti nama menjadi {0}'
    msg_catroot2_failed_fmt  = 'Rename catroot2: {0}'
    msg_folder_missing_fmt   = 'Folder tidak ditemukan: {0}'
    msg_dry_run_skip_restore = 'Restore Point Sistem dilewati (Dry-Run).'
    log_title                = 'Windows Junk Cleaner - TUI Edition'
    log_created_fmt          = 'Log: {0}'
    log_create_failed_fmt    = 'Gagal membuat log: {0}'
    log_restore_failed_stop  = 'Restore point gagal; pengguna memilih berhenti.'
    log_aborted              = 'Dibatalkan.'
}

$script:TextEnExtra = @{
    app_version              = 'v2.0'
    window_title             = 'JunkCleaner'
    too_small_title          = 'WINDOW TOO SMALL'
    too_small_message        = 'Resize the terminal to at least 60x20. Press any key to recheck.'
    hint_move                = 'move'
    hint_select              = 'select'
    hint_toggle              = 'toggle'
    hint_back                = 'back'
    hint_quit                = 'quit'
    hint_run                 = 'run'
    hint_apply               = 'apply'
    hint_save                = 'save'
    hint_add                 = 'add'
    hint_remove              = 'remove'
    hint_edit                = 'edit'
    hint_yesno               = 'Y/N'
    hint_resize              = 'Resize the window to continue'
    dialog_enter_hint        = 'Enter confirm   Esc cancel'
    dialog_input_hint        = 'Enter submit   Esc cancel'
    dialog_yes_hint          = 'Y yes   N no   Esc cancel'
    dialog_confirm_hint      = 'Enter/Y yes   N/Esc cancel'
    dialog_ok                = 'OK'
    dialog_close             = 'Close'
    theme_opencode           = 'OpenCode Dark'
    theme_opencode_desc      = 'Warm accent on near-black. Default look.'
    theme_midnight           = 'Midnight Blue'
    theme_midnight_desc      = 'Cool blue accents for late-night sessions.'
    theme_nord               = 'Nord'
    theme_nord_desc          = 'Muted arctic palette with soft contrast.'
    theme_matrix             = 'Matrix'
    theme_matrix_desc        = 'Green terminal style on pure black.'
    theme_light              = 'Paper Light'
    theme_light_desc         = 'High-contrast light theme for bright rooms.'
    theme_preview_title      = 'THEME PREVIEW'
    theme_preview_text       = 'Comfortable primary body text.'
    theme_preview_muted      = 'Dimmed secondary information.'
    theme_preview_success    = 'Success'
    theme_preview_warning    = 'Warning'
    theme_preview_danger     = 'Danger'
    language_id              = 'Indonesia'
    language_id_desc         = 'Indonesian interface language.'
    language_en              = 'English'
    language_en_desc         = 'English interface language.'
    detail_target            = 'Target'
    detail_safety            = 'Safety'
    detail_description       = 'Description'
    options_counter_fmt      = '{0}/{1} options selected in this category'
    options_risky_note       = 'This category contains high-risk options. LANJUT confirmation is required before running.'
    search_query_label       = 'Keyword'
    search_edit              = 'E edit keyword'
    search_results_count_fmt = '{0} results'
    search_current_fmt       = 'Query: {0}'
    custom_list_hint         = 'A add   D remove   Up/Down move'
    custom_delete_title      = 'REMOVE FOLDER?'
    custom_delete_message_fmt= 'Remove "{0}" from the list? The folder itself is not deleted.'
    custom_rejected_title    = 'FOLDER REJECTED'
    custom_confirm_title     = 'ADD FOLDER?'
    custom_confirm_msg_fmt   = 'Add this folder to the cleanup list?'
    custom_depth_title       = 'TOP-LEVEL FOLDER'
    settings_toggle_hint     = 'Enter/Space change'
    settings_theme_desc      = 'Interface color palette.'
    settings_language_desc   = 'Interface language.'
    settings_updated         = 'Settings updated.'
    settings_save_failed     = 'Failed to save preferences to the registry.'
    settings_logdir_title    = 'LOG FOLDER'
    settings_logdir_prompt   = 'Log folder path'
    settings_logdir_invalid  = 'Folder is invalid or not found.'
    run_options_fmt          = 'Options: {0}'
    run_folders_fmt          = 'Custom folders: {0}'
    run_no_selection         = 'Select at least one option or custom folder.'
    run_ready                = 'Ready to run.'
    run_confirm_continue     = 'Continue?'
    run_active_confirm       = 'Type Y to confirm, N to cancel.'
    exec_starting            = 'Preparing...'
    exec_task_current_fmt    = 'Current task: {0}'
    exec_no_tasks            = 'No tasks selected.'
    exec_aborted             = 'Execution aborted.'
    exec_log_off             = 'Logging is off.'
    exec_restore_failed_stop = 'Cancelled after restore point failure.'
    exec_failed_more_fmt     = '...and {0} more failed tasks'
    tag_ok                   = 'OK'
    tag_failed               = 'FAIL'
    tag_skipped              = 'SKIP'
    tag_dry                  = 'DRY'
    tag_running              = 'RUN'
    tag_pending              = 'WAIT'
    folder_task_fmt          = 'Folder: {0}'
    run_admin_warning        = 'Without Administrator, some tasks will be reported as failed.'
    run_dry_note             = 'Simulation: no files will be deleted.'
    run_active_note          = 'Active mode: files and data are permanently deleted.'
    risky_more_fmt           = '...and {0} more Advanced options'
    risky_restore_note       = 'A System Restore Point does not guarantee everything can be recovered.'
    app_crashed_title        = 'UNEXPECTED ERROR'
    app_crashed_message      = 'JunkCleaner stopped because of an error. Details:'
    app_press_enter          = 'Press Enter to exit'
    err_path_empty           = 'Path cannot be empty.'
    err_path_control         = 'Path contains control characters.'
    err_path_wildcard        = 'Wildcards are not allowed for custom folders.'
    err_path_traversal       = 'Path traversal (..) is not allowed.'
    err_path_relative        = 'Use an absolute path, e.g. D:\Temp or %LOCALAPPDATA%\MyApp\Cache.'
    err_path_unc             = 'UNC paths are not supported.'
    err_path_invalid_fmt     = 'Invalid path: {0}'
    err_path_not_found_fmt   = 'Folder not found: {0}'
    err_path_reparse         = 'Folder (or a parent) is a junction/symlink; not allowed.'
    err_root_drive           = 'A drive root cannot be used as a custom folder.'
    err_system_path_fmt      = 'Protected system path: {0}'
    err_profile_path_fmt     = 'Protected user profile folder: {0}'
    err_folder_empty         = 'Folder cannot be empty.'
    err_absolute_required    = 'Use an absolute path.'
    err_folder_not_found_fmt = 'Folder not found: {0}'
    msg_custom_action        = 'Custom action'
    msg_clipboard_target     = 'Windows clipboard'
    msg_working_set_target   = 'Process working sets (not standby cache)'
    msg_recycle_target       = 'Recycle Bin on all drives'
    target_dns               = 'DNS client cache'
    target_scheduled_fmt     = 'Task {0}'
    target_dism_fmt          = 'Dism.exe {0}'
    target_eventlog_fmt      = 'wevtutil cl {0}'
    target_catroot2          = '%SystemRoot%\System32\catroot2 (rename)'
    msg_deleted              = 'deleted'
    msg_will_delete          = 'will be deleted'
    msg_entries_fmt          = '{0} entries {1}'
    msg_failed_suffix_fmt    = ', {0} failed'
    msg_missing_suffix_fmt   = ', {0} targets missing'
    msg_missing_only_fmt     = '{0} targets not found'
    msg_nothing_to_clean     = 'nothing to clean'
    msg_service_missing      = 'service not found'
    msg_service_restart_fmt  = 'Failed to restart service {0}: {1}'
    msg_restore_failed_fmt   = 'Checkpoint-Computer failed: {0}'
    msg_restore_unverified   = 'Restore point could not be verified (System Protection may be disabled).'
    msg_restore_not_detected = 'No new restore point detected (possibly the 24-hour limit).'
    msg_restore_created_fmt  = 'Restore point created: {0}'
    msg_dism_failed_fmt      = 'Failed to run dism.exe: {0}'
    msg_exit_code_fmt        = 'exit code {0}'
    msg_skipped_exit_fmt     = '{0} skipped (exit code {1})'
    msg_cmd_ok_fmt           = '{0} commands succeeded'
    msg_cmd_mixed_fmt        = '{0} commands succeeded, {1} failed: {2}'
    msg_dns_ok               = 'DNS cache cleared'
    msg_clipboard_dry        = 'Clear clipboard'
    msg_clipboard_ok         = 'clipboard cleared'
    msg_cleanmgr_ok          = 'cleanmgr finished (exit code 0)'
    msg_cleanmgr_exit_fmt    = 'cleanmgr exit code {0}'
    msg_task_trigger_fmt     = 'Trigger task {0}SilentCleanup'
    msg_task_missing_fmt     = 'Task not found: {0}SilentCleanup'
    msg_task_ok              = 'Storage Sense / SilentCleanup triggered'
    msg_reparse_blocked_fmt  = 'Folder (or a parent) is a junction/symlink: {0}'
    msg_no_action            = 'Option action is undefined'
    msg_exception_fmt        = 'Exception: {0}'
    msg_unknown_kind_fmt     = 'Unknown action kind: {0}'
    msg_ws_load_failed_fmt   = 'Failed to load EmptyWorkingSet: {0}'
    msg_ws_call_failed_fmt   = '{0}: EmptyWorkingSet failed'
    msg_no_process_100       = 'no process with a working set >= 100 MB'
    msg_processes_trim_fmt   = '{0} processes will be trimmed'
    msg_no_process_trimmed   = 'No process was trimmed'
    msg_processes_trimmed_fmt= '{0} processes trimmed, {1} failed'
    msg_explorer_missing     = 'Explorer cache files not found'
    msg_explorer_dry_fmt     = '{0} Explorer cache files will be deleted'
    msg_explorer_close_fmt   = 'Failed to close Explorer: {0}'
    msg_explorer_start_fmt   = 'Failed to start Explorer: {0}'
    msg_recycle_dry          = 'Empty the Recycle Bin on all drives'
    msg_recycle_unavailable  = 'Clear-RecycleBin cmdlet is unavailable'
    msg_recycle_done_fmt     = '{0} drives emptied, {1} failed'
    msg_recycle_missing_fmt  = ', {0} drives without a Recycle Bin'
    msg_recycle_none         = 'no Recycle Bin could be emptied'
    msg_eventlog_dry_fmt     = 'Clear-EventLog {0}'
    msg_eventlog_none        = 'No event log could be cleared'
    msg_eventlog_done_fmt    = '{0} logs cleared, {1} failed'
    msg_catroot2_dry_fmt     = 'Rename {0} to catroot2.old_<time>, restart cryptsvc'
    msg_catroot2_ok_fmt      = 'catroot2 renamed to {0}'
    msg_catroot2_failed_fmt  = 'Rename catroot2: {0}'
    msg_folder_missing_fmt   = 'Folder not found: {0}'
    msg_dry_run_skip_restore = 'System Restore Point skipped (Dry-Run).'
    log_title                = 'Windows Junk Cleaner - TUI Edition'
    log_created_fmt          = 'Log: {0}'
    log_create_failed_fmt    = 'Failed to create log: {0}'
    log_restore_failed_stop  = 'Restore point failed; the user chose to stop.'
    log_aborted              = 'Cancelled.'
}

foreach ($key in $script:TextIdExtra.Keys) {
    if (-not $script:TextId.ContainsKey($key)) { $script:TextId[$key] = $script:TextIdExtra[$key] }
}
foreach ($key in $script:TextEnExtra.Keys) {
    if (-not $script:TextEn.ContainsKey($key)) { $script:TextEn[$key] = $script:TextEnExtra[$key] }
}

# ============================================================================
# GUI STRINGS
# ============================================================================

$script:GuiStringsId = @{
    header_selected_fmt    = '{0} dipilih'
    header_risk_fmt        = '{0} berisiko'
    header_user_mode       = 'Mode user'
    header_elevate         = 'Jalankan sebagai Admin'
    header_elevate_tip     = 'Beberapa opsi memerlukan hak Administrator.'
    sidebar_categories     = 'KATEGORI'
    sidebar_other          = 'LAINNYA'
    sidebar_all            = 'Semua Opsi'
    sidebar_custom         = 'Folder Kustom'
    toolbar_preset         = 'Preset'
    toolbar_select_all     = 'Pilih semua'
    toolbar_select_none    = 'Kosongkan'
    toolbar_showing_fmt    = 'Menampilkan {0} dari {1} opsi'
    view_all_title         = 'SEMUA OPSI'
    view_all_subtitle      = 'Centang opsi yang ingin dijalankan.'
    view_search_title      = 'HASIL PENCARIAN'
    view_search_subtitle   = 'Menampilkan opsi yang cocok dengan kata kunci.'
    view_custom_subtitle   = 'Folder ini dibersihkan setelah opsi terpilih.'
    custom_add_button      = 'Tambah Folder'
    custom_count_fmt       = '{0} folder'
    custom_remove_button   = 'Hapus'
    custom_no_selection    = 'Pilih opsi atau tambahkan folder kustom terlebih dahulu.'
    footer_dryrun          = 'Dry-Run'
    footer_restore         = 'Restore Point'
    footer_log             = 'Log'
    footer_settings        = 'Pengaturan'
    footer_run             = 'Jalankan'
    footer_run_dry         = 'Mulai Dry-Run'
    footer_run_active      = 'Mulai Pembersihan'
    footer_run_busy        = 'Menjalankan...'
    footer_hint            = 'Periksa pilihan, lalu jalankan Dry-Run untuk simulasi aman.'
    footer_selected_fmt    = '{0} opsi dipilih'
    footer_custom_fmt      = '{0} folder kustom'
    settings_version_fmt   = 'Versi {0}'
    settings_dryrun_desc   = 'Saat aktif, semua aksi hanya disimulasikan.'
    settings_log_desc      = 'Simpan laporan eksekusi ke folder log.'
    settings_about         = 'Tentang'
    settings_about_text    = '52 opsi dalam 8 kategori. Dry-Run aktif secara default. Opsi Lanjutan memerlukan persetujuan risiko.'
    settings_open_log      = 'Buka Folder Log'
    settings_change        = 'Ubah'
    settings_ack_dryrun    = 'Saya mengerti Dry-Run akan dimatikan.'
    theme_active           = 'Aktif'
    risky_consent          = 'Saya mengerti risiko opsi ini dan setuju melanjutkan.'
    risky_list_title       = 'Opsi Lanjutan yang dipilih:'
    risky_continue         = 'Lanjutkan'
    run_summary_title      = 'RINGKASAN EKSEKUSI'
    run_summary_subtitle   = 'Periksa target sebelum memulai.'
    run_summary_options    = 'Opsi'
    run_summary_folders    = 'Folder kustom'
    run_summary_risky      = 'Opsi Lanjutan'
    run_summary_mode       = 'Mode'
    run_summary_restore    = 'Restore Point'
    run_summary_log        = 'Log'
    run_ack_active         = 'Saya mengerti perubahan ini permanen dan tidak bisa dibatalkan.'
    run_start              = 'Mulai'
    exec_prepare           = 'Menyiapkan eksekusi...'
    exec_restore_row       = 'Restore Point Sistem'
    exec_browse_log        = 'Buka Folder Log'
    exec_finish            = 'Selesai'
    exec_log_unavailable   = 'Log tidak aktif untuk sesi ini.'
    exec_restore_cont_ack  = 'Saya mengerti eksekusi berlanjut tanpa restore point.'
    exec_close_wait        = 'Tunggu hingga proses selesai.'
    exec_risk_note         = 'Termasuk {0} opsi Lanjutan.'
    custom_depth_ack       = 'Saya mengerti seluruh isi folder akan dihapus.'
    dryrun_off_ack         = 'Saya mengerti file akan dihapus permanen.'
    language_changed_fmt   = 'Bahasa: {0}'
    theme_changed_fmt      = 'Tema: {0}'
    settings_log_set       = 'Folder log diperbarui.'
    exec_error_title       = 'EKSEKUSI GAGAL'
    app_start_error_title  = 'APLIKASI GAGAL DIBUKA'
    select_all_done        = 'Semua opsi terlihat dipilih.'
    select_none_done       = 'Pilihan dikosongkan.'
    category_risky_desc    = 'Berisiko tinggi. Persetujuan risiko diperlukan saat menjalankan.'
    preset_all_desc        = 'Termasuk 9 opsi Lanjutan; persetujuan risiko diperlukan.'
    log_title              = 'Windows Junk Cleaner'
    footer_restore_off_warning = 'Restore Point mati: pemulihan tidak dijamin.'
}

$script:GuiStringsEn = @{
    header_selected_fmt    = '{0} selected'
    header_risk_fmt        = '{0} risky'
    header_user_mode       = 'User mode'
    header_elevate         = 'Run as Administrator'
    header_elevate_tip     = 'Some options require Administrator rights.'
    sidebar_categories     = 'CATEGORIES'
    sidebar_other          = 'OTHER'
    sidebar_all            = 'All Options'
    sidebar_custom         = 'Custom Folders'
    toolbar_preset         = 'Presets'
    toolbar_select_all     = 'Select all'
    toolbar_select_none    = 'Clear'
    toolbar_showing_fmt    = 'Showing {0} of {1} options'
    view_all_title         = 'ALL OPTIONS'
    view_all_subtitle      = 'Check the options you want to run.'
    view_search_title      = 'SEARCH RESULTS'
    view_search_subtitle   = 'Options matching your keyword.'
    view_custom_subtitle   = 'These folders are cleaned after the selected options.'
    custom_add_button      = 'Add Folder'
    custom_count_fmt       = '{0} folders'
    custom_remove_button   = 'Remove'
    custom_no_selection    = 'Select options or add a custom folder first.'
    footer_dryrun          = 'Dry-Run'
    footer_restore         = 'Restore Point'
    footer_log             = 'Log'
    footer_settings        = 'Settings'
    footer_run             = 'Run'
    footer_run_dry         = 'Start Dry-Run'
    footer_run_active      = 'Start Cleanup'
    footer_run_busy        = 'Running...'
    footer_hint            = 'Review your selection, then run a Dry-Run for a safe simulation.'
    footer_selected_fmt    = '{0} options selected'
    footer_custom_fmt      = '{0} custom folders'
    settings_version_fmt   = 'Version {0}'
    settings_dryrun_desc   = 'While on, every action is only simulated.'
    settings_log_desc      = 'Save the execution report to the log folder.'
    settings_about         = 'About'
    settings_about_text    = '52 options in 8 categories. Dry-Run is on by default. Advanced options require risk consent.'
    settings_open_log      = 'Open Log Folder'
    settings_change        = 'Change'
    settings_ack_dryrun    = 'I understand Dry-Run will be turned off.'
    theme_active           = 'Active'
    risky_consent          = 'I understand the risks and agree to continue.'
    risky_list_title       = 'Selected Advanced options:'
    risky_continue         = 'Continue'
    run_summary_title      = 'EXECUTION SUMMARY'
    run_summary_subtitle   = 'Review the targets before starting.'
    run_summary_options    = 'Options'
    run_summary_folders    = 'Custom folders'
    run_summary_risky      = 'Advanced options'
    run_summary_mode       = 'Mode'
    run_summary_restore    = 'Restore Point'
    run_summary_log        = 'Log'
    run_ack_active         = 'I understand these changes are permanent and cannot be undone.'
    run_start              = 'Start'
    exec_prepare           = 'Preparing execution...'
    exec_restore_row       = 'System Restore Point'
    exec_browse_log        = 'Open Log Folder'
    exec_finish            = 'Done'
    exec_log_unavailable   = 'Logging is off for this session.'
    exec_restore_cont_ack  = 'I understand the run continues without a restore point.'
    exec_close_wait        = 'Wait for the run to finish.'
    exec_risk_note         = 'Includes {0} Advanced options.'
    custom_depth_ack       = 'I understand all folder contents will be deleted.'
    dryrun_off_ack         = 'I understand files will be permanently deleted.'
    language_changed_fmt   = 'Language: {0}'
    theme_changed_fmt      = 'Theme: {0}'
    settings_log_set       = 'Log folder updated.'
    exec_error_title       = 'EXECUTION FAILED'
    app_start_error_title  = 'APPLICATION FAILED TO START'
    select_all_done        = 'All visible options selected.'
    select_none_done       = 'Selection cleared.'
    category_risky_desc    = 'High risk. Risk consent is required before running.'
    preset_all_desc        = 'Includes 9 Advanced options; risk consent is required.'
    log_title              = 'Windows Junk Cleaner'
    footer_restore_off_warning = 'Restore Point is off: recovery is not guaranteed.'
}

foreach ($key in $script:GuiStringsId.Keys) {
    $script:TextId[$key] = $script:GuiStringsId[$key]
}
foreach ($key in $script:GuiStringsEn.Keys) {
    $script:TextEn[$key] = $script:GuiStringsEn[$key]
}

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

function Test-IsAdministrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Start-ElevatedProcess {
    $scriptPath = $script:SelfPath
    if ([string]::IsNullOrWhiteSpace($scriptPath)) {
        try { $scriptPath = $MyInvocation.MyCommand.Path } catch { $scriptPath = $null }
    }
    if ([string]::IsNullOrWhiteSpace($scriptPath) -or -not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
        return $false
    }
    $arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $scriptPath
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList $arguments -Verb RunAs -ErrorAction Stop | Out-Null
        return $true
    } catch {
        return $false
    }
}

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

# ============================================================================
# WPF DIALOG PRIMITIVES
# ============================================================================

function Set-UiBinding {
    param(
        [object]$Element,
        [object]$Property,
        [string]$Path
    )
    $binding = New-Object System.Windows.Data.Binding($Path)
    $binding.Mode = [System.Windows.Data.BindingMode]::OneWay
    [void]$Element.SetBinding($Property, $binding)
}

function New-UiDialogWindow {
    param(
        [string]$Title,
        [double]$Width = 560,
        [double]$Height = 0,
        [object]$Owner = $null,
        [switch]$NoFooter
    )
    $dialog = New-Object System.Windows.Window
    $dialog.WindowStyle = 'None'
    $dialog.ResizeMode = 'NoResize'
    $dialog.ShowInTaskbar = $false
    $dialog.WindowStartupLocation = 'CenterOwner'
    if ($null -eq $Owner) { $Owner = $script:MainWindow }
    $dialog.Owner = $Owner
    $dialog.Width = $Width
    $dialog.FontFamily = 'Segoe UI'
    $dialog.FontSize = 13
    if ($Height -gt 0) {
        $dialog.Height = $Height
    } else {
        $dialog.SizeToContent = 'Height'
        $dialog.MaxHeight = 740
    }
    Copy-WindowResources -Target $dialog

    $root = New-Object System.Windows.Controls.Border
    $root.BorderThickness = '1'
    Set-UiBinding -Element $root -Property ([System.Windows.Controls.Border]::BackgroundProperty) -Path 'Panel'
    Set-UiBinding -Element $root -Property ([System.Windows.Controls.Border]::BorderBrushProperty) -Path 'Border'
    $dialog.Content = $root

    $grid = New-Object System.Windows.Controls.Grid
    $root.Child = $grid
    $rowTitle = New-Object System.Windows.Controls.RowDefinition
    $rowTitle.Height = [System.Windows.GridLength]::new(50)
    $rowBody = New-Object System.Windows.Controls.RowDefinition
    if ($Height -gt 0) {
        $rowBody.Height = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    } else {
        $rowBody.Height = [System.Windows.GridLength]::Auto
    }
    $rowFooter = New-Object System.Windows.Controls.RowDefinition
    $rowFooter.Height = [System.Windows.GridLength]::Auto
    [void]$grid.RowDefinitions.Add($rowTitle)
    [void]$grid.RowDefinitions.Add($rowBody)
    [void]$grid.RowDefinitions.Add($rowFooter)

    $titleBar = New-Object System.Windows.Controls.Grid
    $titleBar.Margin = '20,0,10,0'
    $titleBar.Background = [System.Windows.Media.Brushes]::Transparent
    $titleBar.Cursor = [System.Windows.Input.Cursors]::SizeAll
    $titleColumn = New-Object System.Windows.Controls.ColumnDefinition
    $titleColumn.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $closeColumn = New-Object System.Windows.Controls.ColumnDefinition
    $closeColumn.Width = [System.Windows.GridLength]::Auto
    [void]$titleBar.ColumnDefinitions.Add($titleColumn)
    [void]$titleBar.ColumnDefinitions.Add($closeColumn)

    $titleText = New-Object System.Windows.Controls.TextBlock
    $titleText.Text = $Title
    $titleText.FontSize = 13.5
    $titleText.FontWeight = [System.Windows.FontWeights]::SemiBold
    $titleText.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    Set-UiBinding -Element $titleText -Property ([System.Windows.Controls.TextBlock]::ForegroundProperty) -Path 'Title'
    [void]$titleBar.Children.Add($titleText)

    $closeButton = New-Object System.Windows.Controls.Button
    $closeButton.Content = [char]0xE8BB
    $closeButton.Style = $script:MainWindow.Resources['CloseIconButton']
    $closeButton.Width = 34
    $closeButton.Height = 30
    $closeButton.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    [System.Windows.Controls.Grid]::SetColumn($closeButton, 1)
    [void]$titleBar.Children.Add($closeButton)
    [System.Windows.Controls.Grid]::SetRow($titleBar, 0)
    [void]$grid.Children.Add($titleBar)

    $titleBar.Add_MouseLeftButtonDown({
        param($sender, $eventArgs)
        $source = $eventArgs.OriginalSource
        $isButton = $false
        while ($null -ne $source) {
            if ($source -is [System.Windows.Controls.Button]) { $isButton = $true; break }
            try { $source = [System.Windows.Media.VisualTreeHelper]::GetParent($source) } catch { break }
        }
        if (-not $isButton -and $dialog.WindowState -ne 'Maximized') {
            try { $dialog.DragMove() } catch { }
        }
    })

    $bodyScroller = New-Object System.Windows.Controls.ScrollViewer
    $bodyScroller.VerticalScrollBarVisibility = 'Auto'
    $bodyScroller.HorizontalScrollBarVisibility = 'Disabled'
    $bodyScroller.MaxHeight = 520
    if ($Height -gt 0) { $bodyScroller.MaxHeight = $Height - 140 }
    $bodyScroller.Margin = '0,2,0,0'
    $bodyPanel = New-Object System.Windows.Controls.StackPanel
    $bodyPanel.Margin = '24,16,24,10'
    $bodyScroller.Content = $bodyPanel
    [System.Windows.Controls.Grid]::SetRow($bodyScroller, 1)
    [void]$grid.Children.Add($bodyScroller)

    $footerBorder = New-Object System.Windows.Controls.Border
    $footerBorder.BorderThickness = '0,1,0,0'
    Set-UiBinding -Element $footerBorder -Property ([System.Windows.Controls.Border]::BorderBrushProperty) -Path 'Border'
    Set-UiBinding -Element $footerBorder -Property ([System.Windows.Controls.Border]::BackgroundProperty) -Path 'Bg'
    [System.Windows.Controls.Grid]::SetRow($footerBorder, 2)
    [void]$grid.Children.Add($footerBorder)
    $footerPanel = New-Object System.Windows.Controls.StackPanel
    $footerPanel.Orientation = 'Horizontal'
    $footerPanel.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $footerPanel.Margin = '24,12,24,14'
    $footerBorder.Child = $footerPanel
    if ($NoFooter) { $footerBorder.Visibility = 'Collapsed' }

    $result = [pscustomobject]@{
        Window     = $dialog
        Root       = $root
        TitleBar   = $titleBar
        Body       = $bodyPanel
        Footer     = $footerPanel
        CloseButton= $closeButton
        Result     = $null
    }
    $closeButton.Add_Click({
        $result.Result = 'cancel'
        $dialog.Close()
    })
    $dialog.Add_KeyDown({
        param($sender, $eventArgs)
        if ($eventArgs.Key -eq [System.Windows.Input.Key]::Escape) {
            $result.Result = 'cancel'
            $dialog.Close()
            $eventArgs.Handled = $true
        }
    })
    return $result
}

function Add-DialogText {
    param(
        [object]$Dialog,
        [string]$Text,
        [string]$Role = 'text',
        [double]$Size = 12.5,
        [bool]$Bold = $false,
        [string]$Margin = '0,0,0,10',
        [bool]$Wrap = $true
    )
    $block = New-Object System.Windows.Controls.TextBlock
    $block.Text = $Text
    $block.FontSize = $Size
    $block.TextWrapping = if ($Wrap) { 'Wrap' } else { 'NoWrap' }
    $block.Margin = $Margin
    if ($Bold) { $block.FontWeight = [System.Windows.FontWeights]::SemiBold }
    Set-UiBinding -Element $block -Property ([System.Windows.Controls.TextBlock]::ForegroundProperty) -Path $script:RoleProperties[$Role]
    [void]$Dialog.Body.Children.Add($block)
    return $block
}

function Add-DialogHeading {
    param([object]$Dialog, [string]$Text, [string]$Role = 'title', [double]$Size = 15)
    return (Add-DialogText -Dialog $Dialog -Text $Text -Role $Role -Size $Size -Bold $true -Margin '0,0,0,10')
}

function Add-DialogSpacer {
    param([object]$Dialog, [double]$Height = 8)
    $spacer = New-Object System.Windows.Controls.Border
    $spacer.Height = $Height
    [void]$Dialog.Body.Children.Add($spacer)
}

function Add-DialogDivider {
    param([object]$Dialog, [string]$Margin = '0,6,0,12')
    $line = New-Object System.Windows.Controls.Border
    $line.Height = 1
    $line.Margin = $Margin
    Set-UiBinding -Element $line -Property ([System.Windows.Controls.Border]::BackgroundProperty) -Path 'Border'
    [void]$Dialog.Body.Children.Add($line)
}

function Add-DialogButton {
    param(
        [object]$Dialog,
        [string]$Text,
        [string]$StyleKey = 'BaseButton',
        [scriptblock]$OnClick = $null,
        [bool]$Default = $false,
        [double]$MinWidth = 96
    )
    $button = New-Object System.Windows.Controls.Button
    $button.Content = $Text
    $button.MinWidth = $MinWidth
    $button.Height = 38
    $button.Margin = '8,0,0,0'
    $button.Style = $script:MainWindow.Resources[$StyleKey]
    if ($Default) { $button.IsDefault = $true }
    if ($null -ne $OnClick) { $button.Add_Click($OnClick) }
    [void]$Dialog.Footer.Children.Add($button)
    return $button
}

function Add-DialogCheck {
    param([object]$Dialog, [string]$Text, [bool]$Checked = $false)
    $check = New-Object System.Windows.Controls.CheckBox
    $check.Content = $Text
    $check.IsChecked = $Checked
    $check.Style = $script:MainWindow.Resources['OptionCheck']
    $check.Margin = '0,4,0,10'
    [void]$Dialog.Body.Children.Add($check)
    return $check
}

function Close-UiDialog {
    param([object]$Dialog, [object]$Result = $null)
    $Dialog.Result = $Result
    $Dialog.Window.Close()
}

function Show-UiDialog {
    param([object]$Dialog)
    [void]$Dialog.Window.ShowDialog()
    return $Dialog.Result
}

function Show-UiError {
    param([string]$Title, [string]$Message, [object]$Owner = $null)
    $dialog = New-UiDialogWindow -Title $Title -Width 560 -Owner $Owner
    [void](Add-DialogHeading -Dialog $dialog -Text $Title -Role 'danger' -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text $Message -Role 'text' -Margin '0,0,0,4')
    [void](Add-DialogButton -Dialog $dialog -Text (T 'dialog_close') -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
}

function Show-UiInfo {
    param([string]$Title, [string]$Message, [object]$Owner = $null)
    $dialog = New-UiDialogWindow -Title $Title -Width 560 -Owner $Owner
    [void](Add-DialogHeading -Dialog $dialog -Text $Title -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text $Message -Role 'muted' -Margin '0,0,0,4')
    [void](Add-DialogButton -Dialog $dialog -Text (T 'dialog_ok') -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
}

function Show-UiConfirm {
    param(
        [string]$Title,
        [string]$Message,
        [string]$AckText = '',
        [string]$OkText = '',
        [bool]$Danger = $false,
        [object]$Owner = $null
    )
    if ([string]::IsNullOrWhiteSpace($OkText)) { $OkText = (T 'dialog_ok') }
    $dialog = New-UiDialogWindow -Title $Title -Width 580 -Owner $Owner
    [void](Add-DialogHeading -Dialog $dialog -Text $Title -Role $(if ($Danger) { 'danger' } else { 'title' }) -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text $Message -Role 'text' -Margin '0,0,0,8')
    $ack = $null
    if (-not [string]::IsNullOrWhiteSpace($AckText)) {
        $ack = Add-DialogCheck -Dialog $dialog -Text $AckText
    }
    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog -Result $false
    }.GetNewClosure())
    $ok = Add-DialogButton -Dialog $dialog -Text $OkText -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog -Result $true
    }.GetNewClosure()
    if ($null -ne $ack) {
        $ok.IsEnabled = [bool]$ack.IsChecked
        $ack.Add_Checked({ $ok.IsEnabled = $true }.GetNewClosure())
        $ack.Add_Unchecked({ $ok.IsEnabled = $false }.GetNewClosure())
    }
    $value = Show-UiDialog -Dialog $dialog
    return ($value -eq $true)
}

function Show-UiInput {
    param(
        [string]$Title,
        [string]$Message,
        [string]$Initial = '',
        [object]$Owner = $null
    )
    $dialog = New-UiDialogWindow -Title $Title -Width 600 -Owner $Owner
    [void](Add-DialogHeading -Dialog $dialog -Text $Title -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text $Message -Role 'muted' -Margin '0,0,0,8')
    $inputBox = New-Object System.Windows.Controls.TextBox
    $inputBox.Text = $Initial
    $inputBox.Height = 38
    $inputBox.Style = $script:MainWindow.Resources['InputTextBox']
    $inputBox.Margin = '0,0,0,6'
    [void]$dialog.Body.Children.Add($inputBox)
    $errorBlock = New-Object System.Windows.Controls.TextBlock
    $errorBlock.FontSize = 11.5
    $errorBlock.TextWrapping = 'Wrap'
    $errorBlock.Margin = '0,2,0,0'
    $errorBlock.Visibility = 'Collapsed'
    Set-UiBinding -Element $errorBlock -Property ([System.Windows.Controls.TextBlock]::ForegroundProperty) -Path 'Danger'
    [void]$dialog.Body.Children.Add($errorBlock)

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog -Result $null
    }.GetNewClosure())
    $submit = {
        $value = $inputBox.Text.Trim()
        if ([string]::IsNullOrWhiteSpace($value)) {
            $errorBlock.Text = T 'err_path_empty'
            $errorBlock.Visibility = 'Visible'
            return
        }
        Close-UiDialog -Dialog $dialog -Result $value
    }
    [void](Add-DialogButton -Dialog $dialog -Text (T 'dialog_ok') -StyleKey 'PrimaryButton' -Default $true -OnClick $submit.GetNewClosure())
    $inputBox.Add_KeyDown({
        param($sender, $eventArgs)
        if ($eventArgs.Key -eq [System.Windows.Input.Key]::Return) {
            & $submit
            $eventArgs.Handled = $true
        }
    }.GetNewClosure())
    $dialog.Window.Add_ContentRendered({
        $inputBox.Focus() | Out-Null
        $inputBox.SelectAll()
    }.GetNewClosure())
    return (Show-UiDialog -Dialog $dialog)
}

# ============================================================================
# MAIN WINDOW UI
# ============================================================================

$script:SearchTimer = $null
$script:SuppressSearch = $false
$script:ThemeRows = @()
$script:VisibleOptionCount = 0
$script:UiInitialized = $false

function Initialize-Ui {
    $controlNames = @(
        'AppTitle', 'AppTagline',
        'DryBadge', 'DryBadgeText', 'AdminBadge', 'AdminBadgeText',
        'SelectedBadge', 'SelectedBadgeText', 'RiskBadge', 'RiskBadgeText',
        'ElevateButton', 'TitleSeparator', 'MinButton', 'MaxButton', 'CloseButton',
        'SidebarTitle', 'CategoryList', 'SidebarOtherTitle',
        'CustomNav', 'CustomNavText', 'CustomNavCount',
        'SearchPlaceholder', 'SearchBox', 'PresetButton', 'SelectAllButton', 'SelectNoneButton', 'ToastText',
        'ViewTitle', 'ViewSubtitle', 'ViewCount', 'AddFolderButton',
        'OptionsScroll', 'OptionsPanel',
        'DryToggle', 'DryLabel', 'DryValue',
        'RestoreToggle', 'RestoreLabel', 'RestoreValue',
        'LogToggle', 'LogLabel', 'LogValue',
        'SelectionText', 'FooterHint',
        'ThemeButton', 'LanguageButton', 'SettingsButton', 'RunButton'
    )
    $script:Ui = @{}
    $missing = New-Object System.Collections.Generic.List[string]
    foreach ($name in $controlNames) {
        $control = $script:MainWindow.FindName($name)
        if ($null -eq $control) { $missing.Add($name) }
        $script:Ui[$name] = $control
    }
    if ($missing.Count -gt 0) {
        throw ('UI controls not found: ' + ($missing -join ', '))
    }

    $script:Ui.MinButton.Add_Click({ $script:MainWindow.WindowState = 'Minimized' })
    $script:Ui.MaxButton.Add_Click({ Invoke-MaximizeToggle })
    $script:Ui.CloseButton.Add_Click({ $script:MainWindow.Close() })
    $script:Ui.ElevateButton.Add_Click({ Invoke-ElevateRequest })

    $script:Ui.PresetButton.Add_Click({ Show-PresetDialog })
    $script:Ui.SelectAllButton.Add_Click({ Set-VisibleSelection -Selected $true })
    $script:Ui.SelectNoneButton.Add_Click({ Set-VisibleSelection -Selected $false })
    $script:Ui.AddFolderButton.Add_Click({ Show-AddCustomFolderDialog })
    $script:Ui.CustomNav.Add_MouseLeftButtonUp({ Set-UiViewFromNav -Key 'custom' })

    $script:Ui.SearchBox.Add_TextChanged({ Start-SearchDebounce })
    $script:Ui.SearchBox.Add_KeyDown({ param($sender, $eventArgs) Invoke-SearchKeyDown -Sender $sender -EventArgs $eventArgs })

    $script:Ui.DryToggle.Add_Click({ Invoke-DryToggle })
    $script:Ui.RestoreToggle.Add_Click({ Invoke-RestoreToggle })
    $script:Ui.LogToggle.Add_Click({ Invoke-LogToggle })

    $script:Ui.ThemeButton.Add_Click({ Show-ThemeDialog })
    $script:Ui.LanguageButton.Add_Click({ Show-LanguageDialog })
    $script:Ui.SettingsButton.Add_Click({ Show-SettingsDialog })
    $script:Ui.RunButton.Add_Click({ Start-RunFlow })

    $script:MainWindow.Add_StateChanged({
        if ($script:MainWindow.WindowState -eq 'Maximized') {
            $script:Ui.MaxButton.Content = [char]0xE923
        } else {
            $script:Ui.MaxButton.Content = [char]0xE922
        }
    })
    $script:MainWindow.Add_KeyDown({
        param($sender, $eventArgs)
        if ($eventArgs.Key -eq [System.Windows.Input.Key]::F -and
            [System.Windows.Input.Keyboard]::Modifiers -eq [System.Windows.Input.ModifierKeys]::Control) {
            $script:Ui.SearchBox.Focus() | Out-Null
            $script:Ui.SearchBox.SelectAll()
            $eventArgs.Handled = $true
        }
    })

    $script:SearchTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:SearchTimer.Interval = [TimeSpan]::FromMilliseconds(220)
    $script:SearchTimer.Add_Tick({
        $script:SearchTimer.Stop()
        Invoke-SearchUpdate
    })

    $script:MainWindow.Background = Get-UiBrush 'bg'
    $script:UiInitialized = $true
}

function Invoke-MaximizeToggle {
    if ($script:MainWindow.WindowState -eq 'Maximized') {
        $script:MainWindow.WindowState = 'Normal'
    } else {
        $script:MainWindow.WindowState = 'Maximized'
    }
}

function Update-UiAll {
    Update-UiTexts
    Build-Sidebar
    Update-SidebarState
    Update-OptionsView
    Update-Header
    Update-Footer
}

function Update-UiTexts {
    if ($null -eq $script:Theme) { Resolve-Theme -Key 'opencode' }
    $script:MainWindow.Title = 'JunkCleaner'
    $script:Ui.AppTagline.Text = T 'app_tagline'
    $script:Ui.SidebarTitle.Text = T 'sidebar_categories'
    $script:Ui.SidebarOtherTitle.Text = T 'sidebar_other'
    $script:Ui.CustomNavText.Text = T 'sidebar_custom'
    $script:Ui.SearchPlaceholder.Text = T 'search_prompt'
    $script:Ui.PresetButton.Content = (T 'toolbar_preset') + '  ' + [char]0x25BE
    $script:Ui.SelectAllButton.Content = T 'toolbar_select_all'
    $script:Ui.SelectNoneButton.Content = T 'toolbar_select_none'
    $script:Ui.AddFolderButton.Content = T 'custom_add_button'
    $script:Ui.DryLabel.Text = T 'footer_dryrun'
    $script:Ui.RestoreLabel.Text = T 'footer_restore'
    $script:Ui.LogLabel.Text = T 'footer_log'
    $themeName = T $script:Theme.NameKey
    $script:Ui.ThemeButton.Content = (T 'theme_label') + ': ' + $themeName
    $script:Ui.LanguageButton.Content = (T 'language_label') + ': ' + (T ('language_' + $script:Lang))
    $script:Ui.SettingsButton.Content = T 'footer_settings'
    $script:Ui.ElevateButton.Content = T 'header_elevate'
    $script:Ui.ElevateButton.ToolTip = T 'header_elevate_tip'
    $script:Ui.PresetButton.ToolTip = T 'preset_subtitle'
    $script:Ui.SelectAllButton.ToolTip = T 'select_all_done'
    $script:Ui.SelectNoneButton.ToolTip = T 'select_none_done'
    Update-SearchPlaceholder
}

function Set-UiBadge {
    param([object]$Badge, [object]$TextBlock, [string]$Text, [string]$Role)
    $Badge.BorderBrush = Get-UiBrush $Role
    $softKey = $Role + 'Soft'
    if ($script:RoleProperties.ContainsKey($softKey)) {
        $Badge.Background = Get-UiBrush $softKey
    } else {
        $Badge.Background = Get-UiBrush 'panelAlt'
    }
    $TextBlock.Text = $Text
    $TextBlock.Foreground = Get-UiBrush $Role
}

function Update-Header {
    $selected = @(Get-SelectedOptions)
    $count = $selected.Count
    $risky = @($selected | Where-Object { $_.Safety -eq 'Lanjutan' }).Count

    if ($script:State.DryRun) {
        Set-UiBadge -Badge $script:Ui.DryBadge -TextBlock $script:Ui.DryBadgeText -Text (T 'header_dry') -Role 'warning'
    } else {
        Set-UiBadge -Badge $script:Ui.DryBadge -TextBlock $script:Ui.DryBadgeText -Text (T 'header_active') -Role 'danger'
    }
    if ($script:IsAdmin) {
        Set-UiBadge -Badge $script:Ui.AdminBadge -TextBlock $script:Ui.AdminBadgeText -Text (T 'header_admin') -Role 'success'
    } else {
        Set-UiBadge -Badge $script:Ui.AdminBadge -TextBlock $script:Ui.AdminBadgeText -Text (T 'header_user') -Role 'muted'
    }
    $selectedRole = 'muted'
    if ($count -gt 0) { $selectedRole = 'accent' }
    Set-UiBadge -Badge $script:Ui.SelectedBadge -TextBlock $script:Ui.SelectedBadgeText -Text (T 'header_selected_fmt' $count) -Role $selectedRole

    if ($risky -gt 0) {
        $script:Ui.RiskBadge.Visibility = 'Visible'
        Set-UiBadge -Badge $script:Ui.RiskBadge -TextBlock $script:Ui.RiskBadgeText -Text (T 'header_risk_fmt' $risky) -Role 'danger'
    } else {
        $script:Ui.RiskBadge.Visibility = 'Collapsed'
    }

    if ($script:IsAdmin) {
        $script:Ui.ElevateButton.Visibility = 'Collapsed'
    } else {
        $script:Ui.ElevateButton.Visibility = 'Visible'
    }
}

function Update-Footer {
    $script:SuppressToggle = $true
    $script:Ui.DryToggle.IsChecked = [bool]$script:State.DryRun
    $script:Ui.RestoreToggle.IsChecked = [bool]$script:State.RestorePoint
    $script:Ui.LogToggle.IsChecked = [bool]$script:State.Logging
    $script:SuppressToggle = $false

    if ($script:State.DryRun) {
        $script:Ui.DryValue.Text = T 'on'
        $script:Ui.DryValue.Foreground = Get-UiBrush 'warning'
    } else {
        $script:Ui.DryValue.Text = T 'off'
        $script:Ui.DryValue.Foreground = Get-UiBrush 'danger'
    }
    if ($script:State.RestorePoint) {
        $script:Ui.RestoreValue.Text = T 'on'
        $script:Ui.RestoreValue.Foreground = Get-UiBrush 'success'
    } else {
        $script:Ui.RestoreValue.Text = T 'off'
        $script:Ui.RestoreValue.Foreground = Get-UiBrush 'danger'
    }
    if ($script:State.Logging) {
        $script:Ui.LogValue.Text = T 'on'
        $script:Ui.LogValue.Foreground = Get-UiBrush 'accent'
    } else {
        $script:Ui.LogValue.Text = T 'off'
        $script:Ui.LogValue.Foreground = Get-UiBrush 'muted'
    }

    $selectedCount = $script:State.Selected.Count
    $folderCount = $script:State.CustomFolders.Count
    if ($selectedCount -eq 0 -and $folderCount -eq 0) {
        $script:Ui.SelectionText.Text = T 'run_none'
        $script:Ui.SelectionText.Foreground = Get-UiBrush 'muted'
    } else {
        $parts = New-Object System.Collections.Generic.List[string]
        if ($selectedCount -gt 0) { $parts.Add((T 'footer_selected_fmt' $selectedCount)) }
        if ($folderCount -gt 0) { $parts.Add((T 'footer_custom_fmt' $folderCount)) }
        $script:Ui.SelectionText.Text = ($parts -join '  |  ')
        $script:Ui.SelectionText.Foreground = Get-UiBrush 'text'
    }

    $hint = T 'footer_hint'
    $hintRole = 'muted'
    if (-not $script:State.DryRun -and -not $script:State.RestorePoint) {
        $hint = T 'footer_restore_off_warning'
        $hintRole = 'danger'
    } elseif (-not $script:State.DryRun -and -not $script:IsAdmin) {
        $hint = T 'run_admin_warning'
        $hintRole = 'warning'
    }
    $script:Ui.FooterHint.Text = $hint
    $script:Ui.FooterHint.Foreground = Get-UiBrush $hintRole

    if ($script:State.DryRun) {
        $script:Ui.RunButton.Content = T 'footer_run_dry'
        $script:Ui.RunButton.Background = Get-UiBrush 'accent'
        $script:Ui.RunButton.BorderBrush = Get-UiBrush 'accent'
        $script:Ui.RunButton.Foreground = Get-UiBrush 'accentText'
        $script:Ui.RunButton.ToolTip = T 'run_dry_confirm_msg'
    } else {
        $script:Ui.RunButton.Content = T 'footer_run_active'
        $script:Ui.RunButton.Background = Get-UiBrush 'danger'
        $script:Ui.RunButton.BorderBrush = Get-UiBrush 'danger'
        $script:Ui.RunButton.Foreground = [System.Windows.Media.Brushes]::White
        $script:Ui.RunButton.ToolTip = T 'run_active_msg'
    }
}

function Get-NavCountText {
    param([string]$Key)
    if ($Key -eq 'all') {
        return ('{0}/{1}' -f $script:State.Selected.Count, $script:State.AllOptions.Count)
    }
    foreach ($category in $script:State.Catalog) {
        if ($category.Id -eq $Key) {
            return ('{0}/{1}' -f (Get-CategorySelectedCount -Category $category), $category.Options.Count)
        }
    }
    return ''
}

function Build-Sidebar {
    $panel = $script:Ui.CategoryList
    $panel.Children.Clear()
    $script:NavItems = @{}

    $allItem = New-SidebarItem -Key 'all' -Title (T 'sidebar_all') -Count (Get-NavCountText -Key 'all')
    [void]$panel.Children.Add($allItem.Border)
    $script:NavItems['all'] = $allItem

    foreach ($category in $script:State.Catalog) {
        $item = New-SidebarItem -Key $category.Id -Title (Get-CategoryTitle -Category $category) -Count (Get-NavCountText -Key $category.Id)
        [void]$panel.Children.Add($item.Border)
        $script:NavItems[$category.Id] = $item
    }
}

function New-SidebarItem {
    param([string]$Key, [string]$Title, [string]$Count)

    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = 7
    $border.Padding = '9,7'
    $border.Margin = '0,0,0,2'
    $border.BorderThickness = '3,0,0,0'
    $border.BorderBrush = [System.Windows.Media.Brushes]::Transparent
    $border.Background = [System.Windows.Media.Brushes]::Transparent
    $border.Cursor = [System.Windows.Input.Cursors]::Hand
    $border.Tag = $Key

    $grid = New-Object System.Windows.Controls.Grid
    $colTitle = New-Object System.Windows.Controls.ColumnDefinition
    $colTitle.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $colCount = New-Object System.Windows.Controls.ColumnDefinition
    $colCount.Width = [System.Windows.GridLength]::Auto
    [void]$grid.ColumnDefinitions.Add($colTitle)
    [void]$grid.ColumnDefinitions.Add($colCount)

    $titleBlock = New-Object System.Windows.Controls.TextBlock
    $titleBlock.Text = $Title
    $titleBlock.FontSize = 12.5
    $titleBlock.TextTrimming = 'CharacterEllipsis'
    $titleBlock.VerticalAlignment = 'Center'
    $titleBlock.Foreground = Get-UiBrush 'text'
    [void]$grid.Children.Add($titleBlock)

    $countBlock = New-Object System.Windows.Controls.TextBlock
    $countBlock.Text = $Count
    $countBlock.FontSize = 10.5
    $countBlock.Margin = '8,0,0,0'
    $countBlock.VerticalAlignment = 'Center'
    $countBlock.Foreground = Get-UiBrush 'muted'
    [System.Windows.Controls.Grid]::SetColumn($countBlock, 1)
    [void]$grid.Children.Add($countBlock)

    $border.Child = $grid
    $border.Add_MouseLeftButtonUp({ param($sender, $eventArgs) Set-UiViewFromNav -Key ([string]$sender.Tag) })
    $border.Add_MouseEnter({
        param($sender, $eventArgs)
        if (Test-NavActive -Key ([string]$sender.Tag)) { return }
        $sender.Background = Get-UiBrush 'panelAlt'
    })
    $border.Add_MouseLeave({
        param($sender, $eventArgs)
        if (Test-NavActive -Key ([string]$sender.Tag)) { return }
        $sender.Background = [System.Windows.Media.Brushes]::Transparent
    })

    return [pscustomobject]@{
        Key    = $Key
        Border = $border
        Title  = $titleBlock
        Count  = $countBlock
    }
}

function Test-NavActive {
    param([string]$Key)
    if ($Key -eq 'custom') { return ($script:UiState.View -eq 'custom') }
    if ($script:UiState.View -eq 'category') { return ($script:UiState.CategoryId -eq $Key) }
    if ($script:UiState.View -eq 'all') { return ($Key -eq 'all') }
    return $false
}

function Update-SidebarState {
    foreach ($key in @($script:NavItems.Keys)) {
        $item = $script:NavItems[$key]
        $active = Test-NavActive -Key $key
        if ($active) {
            $item.Border.Background = Get-UiBrush 'accentSoft'
            $item.Border.BorderBrush = Get-UiBrush 'accent'
            $item.Title.Foreground = Get-UiBrush 'accent'
            $item.Count.Foreground = Get-UiBrush 'accent'
        } else {
            $item.Border.Background = [System.Windows.Media.Brushes]::Transparent
            $item.Border.BorderBrush = [System.Windows.Media.Brushes]::Transparent
            $item.Title.Foreground = Get-UiBrush 'text'
            $item.Count.Foreground = Get-UiBrush 'muted'
        }
        $item.Count.Text = Get-NavCountText -Key $key
    }

    $customActive = Test-NavActive -Key 'custom'
    if ($customActive) {
        $script:Ui.CustomNav.Background = Get-UiBrush 'accentSoft'
        $script:Ui.CustomNav.BorderBrush = Get-UiBrush 'accent'
        $script:Ui.CustomNavText.Foreground = Get-UiBrush 'accent'
        $script:Ui.CustomNavCount.Foreground = Get-UiBrush 'accent'
    } else {
        $script:Ui.CustomNav.Background = [System.Windows.Media.Brushes]::Transparent
        $script:Ui.CustomNav.BorderBrush = [System.Windows.Media.Brushes]::Transparent
        $script:Ui.CustomNavText.Foreground = Get-UiBrush 'text'
        $script:Ui.CustomNavCount.Foreground = Get-UiBrush 'muted'
    }
    $script:Ui.CustomNavCount.Text = [string]$script:State.CustomFolders.Count
}

function Set-UiViewFromNav {
    param([string]$Key)
    Clear-UiSearch
    $script:UiState.Search = ''
    if ($Key -eq 'custom') {
        $script:UiState.View = 'custom'
        $script:UiState.CategoryId = ''
    } elseif ($Key -eq 'all') {
        $script:UiState.View = 'all'
        $script:UiState.CategoryId = ''
    } else {
        $script:UiState.View = 'category'
        $script:UiState.CategoryId = $Key
    }
    Update-OptionsView
    Update-SidebarState
}

function Clear-UiSearch {
    $script:SuppressSearch = $true
    $script:Ui.SearchBox.Text = ''
    $script:SuppressSearch = $false
    $script:Ui.SearchPlaceholder.Visibility = 'Visible'
    if ($null -ne $script:SearchTimer) { $script:SearchTimer.Stop() }
}

function Update-SearchPlaceholder {
    if ([string]::IsNullOrWhiteSpace($script:Ui.SearchBox.Text)) {
        $script:Ui.SearchPlaceholder.Visibility = 'Visible'
    } else {
        $script:Ui.SearchPlaceholder.Visibility = 'Collapsed'
    }
}

function Start-SearchDebounce {
    if ($script:SuppressSearch) { return }
    if ($null -eq $script:SearchTimer) { return }
    $script:SearchTimer.Stop()
    $script:SearchTimer.Start()
}

function Invoke-SearchKeyDown {
    param([object]$Sender, [object]$EventArgs)
    if ($null -eq $EventArgs) { return }
    if ($EventArgs.Key -eq [System.Windows.Input.Key]::Escape) {
        Clear-UiSearch
        Invoke-SearchUpdate
        $EventArgs.Handled = $true
    } elseif ($EventArgs.Key -eq [System.Windows.Input.Key]::Return) {
        if ($null -ne $script:SearchTimer) { $script:SearchTimer.Stop() }
        Invoke-SearchUpdate
        $EventArgs.Handled = $true
    }
}

function Invoke-SearchUpdate {
    if ($script:SuppressSearch) { return }
    $text = [string]$script:Ui.SearchBox.Text
    Update-SearchPlaceholder
    if ([string]::IsNullOrWhiteSpace($text)) {
        $script:UiState.Search = ''
        if ($script:UiState.View -eq 'search') {
            $script:UiState.View = $script:UiState.PreSearchView
            $script:UiState.CategoryId = $script:UiState.PreSearchCategory
        }
    } else {
        if ($script:UiState.View -ne 'search') {
            $script:UiState.PreSearchView = $script:UiState.View
            $script:UiState.PreSearchCategory = $script:UiState.CategoryId
        }
        $script:UiState.Search = $text.Trim()
        $script:UiState.View = 'search'
        $script:UiState.CategoryId = ''
    }
    Update-OptionsView
    Update-SidebarState
}

function Test-OptionMatchesSearch {
    param([object]$Option, [object]$Category, [string]$Needle)
    if (Test-TextContains -Text (Get-OptionName -Option $Option) -Needle $Needle) { return $true }
    if (Test-TextContains -Text $Option.Name -Needle $Needle) { return $true }
    if (Test-TextContains -Text (Get-OptionDescription -Option $Option) -Needle $Needle) { return $true }
    if (Test-TextContains -Text $Option.Description -Needle $Needle) { return $true }
    if (Test-TextContains -Text (Get-CategoryTitle -Category $Category) -Needle $Needle) { return $true }
    if (Test-TextContains -Text (Get-OptionTargetLabel -Action $Option.Action) -Needle $Needle) { return $true }
    return $false
}

function Get-ViewEntries {
    $entries = New-Object System.Collections.Generic.List[object]
    $needle = $script:UiState.Search
    foreach ($category in $script:State.Catalog) {
        if ($script:UiState.View -eq 'category' -and $category.Id -ne $script:UiState.CategoryId) { continue }
        foreach ($option in $category.Options) {
            if ($script:UiState.View -eq 'search') {
                if (-not (Test-OptionMatchesSearch -Option $option -Category $category -Needle $needle)) { continue }
            }
            $entries.Add([pscustomobject]@{ Option = $option; Category = $category })
        }
    }
    return $entries.ToArray()
}

function Update-OptionsView {
    $panel = $script:Ui.OptionsPanel
    $panel.Children.Clear()
    $script:OptionRows = @{}
    $script:Ui.AddFolderButton.Visibility = 'Collapsed'
    $script:Ui.OptionsScroll.ScrollToTop()

    if ($script:UiState.View -eq 'custom') {
        Build-CustomView
        return
    }

    $entries = @(Get-ViewEntries)
    $script:VisibleOptionCount = $entries.Count
    $viewTitle = T 'view_all_title'
    $viewSubtitle = T 'view_all_subtitle'
    $viewCount = T 'toolbar_showing_fmt' $entries.Count $script:State.AllOptions.Count

    if ($script:UiState.View -eq 'search') {
        $viewTitle = T 'view_search_title'
        $viewSubtitle = T 'search_results_fmt' $script:UiState.Search
    } elseif ($script:UiState.View -eq 'category') {
        foreach ($category in $script:State.Catalog) {
            if ($category.Id -ne $script:UiState.CategoryId) { continue }
            $viewTitle = (Get-CategoryTitle -Category $category).ToUpperInvariant()
            if ($category.Id -eq 'cat-8') {
                $viewSubtitle = T 'category_risky_desc'
            } else {
                $viewSubtitle = T 'category_subtitle'
            }
            $viewCount = T 'category_count_fmt' (Get-CategorySelectedCount -Category $category) $category.Options.Count
            break
        }
    }

    $script:Ui.ViewTitle.Text = $viewTitle
    $script:Ui.ViewSubtitle.Text = $viewSubtitle
    $script:Ui.ViewCount.Text = $viewCount

    if ($entries.Count -eq 0) {
        Add-OptionsEmptyState -Text (T 'search_no_results') -Hint (T 'search_hint')
        return
    }

    $lastCategory = ''
    $script:SuppressToggle = $true
    try {
        foreach ($entry in $entries) {
            $categoryId = [string]$entry.Category.Id
            if ($script:UiState.View -ne 'category' -and $categoryId -ne $lastCategory) {
                Add-OptionsCategoryHeader -Category $entry.Category
                $lastCategory = $categoryId
            }
            $row = Get-CachedOptionRow -Option $entry.Option
            if ($script:UiState.View -eq 'search') {
                $row.Category.Text = Get-CategoryTitle -Category $entry.Category
                $row.Category.Visibility = 'Visible'
            } else {
                $row.Category.Visibility = 'Collapsed'
            }
            $row.Check.IsChecked = $script:State.Selected.Contains($entry.Option.Id)
            [void]$panel.Children.Add($row)
            $script:OptionRows[$entry.Option.Id] = $row
        }
    } finally {
        $script:SuppressToggle = $false
    }
}

function Get-CachedOptionRow {
    param([object]$Option)
    Ensure-OptionRowCache
    return $script:OptionRowCache[$Option.Id]
}

function Ensure-OptionRowCache {
    if ($script:OptionCacheLang -eq $script:Lang -and $script:OptionRowCache.Count -gt 0) { return }
    if (-not $script:ThemeEngineReady) { Initialize-ThemeEngine }
    $options = @($script:State.AllOptions)
    $ids = New-Object 'string[]' $options.Count
    $names = New-Object 'string[]' $options.Count
    $descriptions = New-Object 'string[]' $options.Count
    $safeties = New-Object 'string[]' $options.Count
    $badges = New-Object 'string[]' $options.Count
    for ($i = 0; $i -lt $options.Count; $i++) {
        $option = $options[$i]
        $ids[$i] = [string]$option.Id
        $names[$i] = Get-OptionName -Option $option
        $descriptions[$i] = Get-OptionDescription -Option $option
        $safeties[$i] = [string]$option.Safety
        $badges[$i] = Get-SafetyText -Safety $option.Safety
    }
    $rows = [JunkCleanerRowFactory]::Build($ids, $names, $descriptions, $safeties, $badges, [JunkCleanerTheme]::Palette)
    $cache = @{}
    $style = $script:MainWindow.Resources['OptionCheck']
    for ($i = 0; $i -lt $rows.Length; $i++) {
        $row = $rows[$i]
        $row.Check.Style = $style
        $option = $options[$i]
        $row.ToolTip = (T 'options_detail_target') + ': ' + (Get-OptionTargetLabel -Action $option.Action)
        $row.Check.IsChecked = $script:State.Selected.Contains($option.Id)
        $row.Check.Add_Checked({ param($sender, $eventArgs) Set-OptionSelected -Id ([string]$sender.Tag) -Selected $true })
        $row.Check.Add_Unchecked({ param($sender, $eventArgs) Set-OptionSelected -Id ([string]$sender.Tag) -Selected $false })
        $cache[$ids[$i]] = $row
    }
    $script:OptionRowCache = $cache
    $script:OptionCacheLang = $script:Lang
}

function Add-OptionsCategoryHeader {
    param([object]$Category)
    $count = Get-CategorySelectedCount -Category $Category
    $text = (Get-CategoryTitle -Category $Category).ToUpperInvariant()
    $block = New-Object System.Windows.Controls.TextBlock
    $block.Text = ('{0}   {1}/{2}' -f $text, $count, $Category.Options.Count)
    $block.FontSize = 10.5
    $block.FontWeight = [System.Windows.FontWeights]::Bold
    $block.Margin = '2,14,0,7'
    if ($Category.Id -eq 'cat-8') {
        $block.Foreground = Get-UiBrush 'danger'
    } else {
        $block.Foreground = Get-UiBrush 'muted'
    }
    [void]$script:Ui.OptionsPanel.Children.Add($block)
}

function Add-OptionsEmptyState {
    param([string]$Text, [string]$Hint = '')
    $border = New-Object System.Windows.Controls.Border
    $border.Padding = '24,34'
    $border.Margin = '0,10,0,0'
    $border.CornerRadius = 10
    $border.BorderThickness = 1
    $border.Background = Get-UiBrush 'panel'
    $border.BorderBrush = Get-UiBrush 'border'

    $stack = New-Object System.Windows.Controls.StackPanel
    $stack.HorizontalAlignment = 'Center'
    $title = New-Object System.Windows.Controls.TextBlock
    $title.Text = $Text
    $title.FontSize = 13
    $title.TextAlignment = 'Center'
    $title.Foreground = Get-UiBrush 'muted'
    [void]$stack.Children.Add($title)
    if (-not [string]::IsNullOrWhiteSpace($Hint)) {
        $hint = New-Object System.Windows.Controls.TextBlock
        $hint.Text = $Hint
        $hint.FontSize = 11
        $hint.Margin = '0,5,0,0'
        $hint.TextAlignment = 'Center'
        $hint.Foreground = Get-UiBrush 'dim'
        [void]$stack.Children.Add($hint)
    }
    $border.Child = $stack
    [void]$script:Ui.OptionsPanel.Children.Add($border)
}

function Set-OptionSelected {
    param([string]$Id, [bool]$Selected)
    if ($script:SuppressToggle) { return }
    if ($Selected) {
        [void]$script:State.Selected.Add($Id)
    } else {
        [void]$script:State.Selected.Remove($Id)
    }
    Update-AfterSelectionChange
}

function Update-AfterSelectionChange {
    Update-Header
    Update-Footer
    Update-SidebarState
    Update-ViewCount
}

function Update-ViewCount {
    if ($script:UiState.View -eq 'custom') {
        $script:Ui.ViewCount.Text = T 'custom_count_fmt' $script:State.CustomFolders.Count
        return
    }
    if ($script:UiState.View -eq 'category') {
        foreach ($category in $script:State.Catalog) {
            if ($category.Id -eq $script:UiState.CategoryId) {
                $script:Ui.ViewCount.Text = T 'category_count_fmt' (Get-CategorySelectedCount -Category $category) $category.Options.Count
                return
            }
        }
    }
    $script:Ui.ViewCount.Text = T 'toolbar_showing_fmt' $script:VisibleOptionCount $script:State.AllOptions.Count
}

function Set-VisibleSelection {
    param([bool]$Selected)
    if ($script:UiState.View -eq 'custom') {
        Set-UiToast -Text (T 'custom_no_selection') -Role 'warning'
        return
    }
    $entries = @(Get-ViewEntries)
    if ($entries.Count -eq 0) {
        Set-UiToast -Text (T 'search_no_results') -Role 'warning'
        return
    }
    foreach ($entry in $entries) {
        if ($Selected) {
            [void]$script:State.Selected.Add($entry.Option.Id)
        } else {
            [void]$script:State.Selected.Remove($entry.Option.Id)
        }
    }
    $script:SuppressToggle = $true
    try {
        foreach ($entry in $entries) {
            if ($script:OptionRowCache.ContainsKey($entry.Option.Id)) {
                $script:OptionRowCache[$entry.Option.Id].Check.IsChecked = $Selected
            }
        }
    } finally {
        $script:SuppressToggle = $false
    }
    Update-AfterSelectionChange
    if ($Selected) {
        Set-UiToast -Text (T 'select_all_done') -Role 'success'
    } else {
        Set-UiToast -Text (T 'select_none_done') -Role 'success'
    }
}

function Build-CustomView {
    $script:Ui.ViewTitle.Text = T 'custom_title'
    $script:Ui.ViewSubtitle.Text = T 'view_custom_subtitle'
    $script:Ui.ViewCount.Text = T 'custom_count_fmt' $script:State.CustomFolders.Count
    $script:Ui.AddFolderButton.Visibility = 'Visible'

    if ($script:State.CustomFolders.Count -eq 0) {
        Add-OptionsEmptyState -Text (T 'custom_empty') -Hint (T 'custom_add_desc')
        return
    }
    foreach ($folder in @($script:State.CustomFolders)) {
        $border = New-Object System.Windows.Controls.Border
        $border.CornerRadius = 8
        $border.BorderThickness = 1
        $border.Padding = '13,10'
        $border.Margin = '0,0,0,6'
        $border.Background = Get-UiBrush 'panel'
        $border.BorderBrush = Get-UiBrush 'border'

        $grid = New-Object System.Windows.Controls.Grid
        $colPath = New-Object System.Windows.Controls.ColumnDefinition
        $colPath.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        $colAction = New-Object System.Windows.Controls.ColumnDefinition
        $colAction.Width = [System.Windows.GridLength]::Auto
        [void]$grid.ColumnDefinitions.Add($colPath)
        [void]$grid.ColumnDefinitions.Add($colAction)

        $path = New-Object System.Windows.Controls.TextBlock
        $path.Text = $folder
        $path.FontSize = 12.3
        $path.TextWrapping = 'Wrap'
        $path.VerticalAlignment = 'Center'
        $path.Foreground = Get-UiBrush 'text'
        [void]$grid.Children.Add($path)

        $remove = New-Object System.Windows.Controls.Button
        $remove.Content = T 'custom_remove_short'
        $remove.Style = $script:MainWindow.Resources['DangerGhostButton']
        $remove.FontSize = 11
        $remove.Height = 30
        $remove.Tag = $folder
        $remove.Add_Click({ param($sender, $eventArgs) Remove-CustomFolder -Path ([string]$sender.Tag) })
        [System.Windows.Controls.Grid]::SetColumn($remove, 1)
        [void]$grid.Children.Add($remove)

        $border.Child = $grid
        [void]$script:Ui.OptionsPanel.Children.Add($border)
    }
}


function Show-AddCustomFolderDialog {
    $dialog = New-UiDialogWindow -Title (T 'custom_input_title') -Width 620
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'custom_input_title') -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text (T 'custom_input_prompt') -Role 'muted' -Margin '0,0,0,8')

    $inputBox = New-Object System.Windows.Controls.TextBox
    $inputBox.Height = 38
    $inputBox.Style = $script:MainWindow.Resources['InputTextBox']
    $inputBox.Margin = '0,0,0,4'
    [void]$dialog.Body.Children.Add($inputBox)

    $errorBlock = New-Object System.Windows.Controls.TextBlock
    $errorBlock.FontSize = 11.5
    $errorBlock.TextWrapping = 'Wrap'
    $errorBlock.Margin = '0,2,0,0'
    $errorBlock.Visibility = 'Collapsed'
    $errorBlock.Foreground = Get-UiBrush 'danger'
    [void]$dialog.Body.Children.Add($errorBlock)

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())

    $addButton = Add-DialogButton -Dialog $dialog -Text (T 'custom_add_button') -StyleKey 'PrimaryButton' -Default $true
    $addButton.Tag = [pscustomobject]@{ Dialog = $dialog; Input = $inputBox; Error = $errorBlock }
    $addButton.Add_Click({ param($sender, $eventArgs) Submit-CustomFolderDialog -State $sender.Tag })

    $inputBox.Add_KeyDown(({
        param($sender, $eventArgs)
        if ($eventArgs.Key -eq [System.Windows.Input.Key]::Return) {
            $eventArgs.Handled = $true
            Submit-CustomFolderDialog -State $dialog.Window.Tag
        }
    }).GetNewClosure())
    $dialog.Window.Tag = $addButton.Tag
    $dialog.Window.Add_ContentRendered({
        $inputBox.Focus() | Out-Null
        $inputBox.SelectAll()
    }.GetNewClosure())

    [void](Show-UiDialog -Dialog $dialog)
}

function Submit-CustomFolderDialog {
    param([object]$State)
    $state.Error.Visibility = 'Collapsed'
    $resolved = Resolve-CustomFolderPath -Raw ([string]$State.Input.Text)
    if (-not $resolved.Ok) {
        $state.Error.Text = $resolved.Error
        $state.Error.Visibility = 'Visible'
        return
    }
    foreach ($existing in @($script:State.CustomFolders)) {
        if ([string]::Equals($existing, $resolved.Path, [System.StringComparison]::OrdinalIgnoreCase)) {
            $state.Error.Text = T 'custom_duplicate'
            $state.Error.Visibility = 'Visible'
            return
        }
    }
    if ((Get-PathDepth -Path $resolved.Path) -le 1) {
        $confirmed = Show-UiConfirm -Title (T 'custom_depth_title') `
            -Message ((T 'custom_depth_warning') + "`n`n" + $resolved.Path) `
            -AckText (T 'custom_depth_ack') -OkText (T 'custom_add_button') -Danger $true -Owner $State.Dialog.Window
        if (-not $confirmed) { return }
    }
    [void]$script:State.CustomFolders.Add($resolved.Path)
    Close-UiDialog -Dialog $State.Dialog
    $script:UiState.View = 'custom'
    Set-UiToast -Text (T 'custom_added_fmt' $resolved.Path) -Role 'success'
    Update-OptionsView
    Update-SidebarState
    Update-Footer
}

function Remove-CustomFolder {
    param([string]$Path)
    $confirmed = Show-UiConfirm -Title (T 'custom_delete_title') `
        -Message (T 'custom_delete_message_fmt' $Path) -OkText (T 'custom_remove_short')
    if (-not $confirmed) { return }
    for ($i = 0; $i -lt $script:State.CustomFolders.Count; $i++) {
        if ([string]::Equals($script:State.CustomFolders[$i], $Path, [System.StringComparison]::OrdinalIgnoreCase)) {
            $script:State.CustomFolders.RemoveAt($i)
            break
        }
    }
    Set-UiToast -Text (T 'custom_removed_fmt' $Path) -Role 'success'
    Update-OptionsView
    Update-SidebarState
    Update-Footer
}

function Set-UiToast {
    param([string]$Text, [string]$Role = 'muted')
    if ($null -eq $script:Ui.ToastText) { return }
    $script:Ui.ToastText.Text = $Text
    $script:Ui.ToastText.Foreground = Get-UiBrush $Role
    if ($null -eq $script:ToastTimer) {
        $script:ToastTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:ToastTimer.Interval = [TimeSpan]::FromSeconds(4.5)
        $script:ToastTimer.Add_Tick({
            $script:ToastTimer.Stop()
            $script:Ui.ToastText.Text = ''
        })
    }
    $script:ToastTimer.Stop()
    $script:ToastTimer.Start()
}

function Set-DryRunEnabled {
    param([bool]$Enabled, [object]$Owner = $null)
    if ($script:State.DryRun -eq $Enabled) { return $true }
    if (-not $Enabled) {
        $confirmed = Show-UiConfirm -Title (T 'dryrun_off_title') `
            -Message ((T 'dryrun_off_message') + "`n`n" + (T 'settings_dryrun_off')) `
            -AckText (T 'dryrun_off_ack') -Danger $true -Owner $Owner
        if (-not $confirmed) { return $false }
    }
    $script:State.DryRun = $Enabled
    return $true
}

function Invoke-DryToggle {
    if ($script:SuppressToggle) { return }
    $wanted = [bool]$script:Ui.DryToggle.IsChecked
    $ok = Set-DryRunEnabled -Enabled $wanted -Owner $script:MainWindow
    if (-not $ok) {
        $script:SuppressToggle = $true
        $script:Ui.DryToggle.IsChecked = $script:State.DryRun
        $script:SuppressToggle = $false
    } else {
        if ($wanted) {
            Set-UiToast -Text (T 'settings_dryrun_on') -Role 'success'
        } else {
            Set-UiToast -Text (T 'settings_dryrun_off') -Role 'danger'
        }
    }
    Update-Header
    Update-Footer
}

function Invoke-RestoreToggle {
    if ($script:SuppressToggle) { return }
    $wanted = [bool]$script:Ui.RestoreToggle.IsChecked
    $script:State.RestorePoint = $wanted
    if ($wanted) {
        Set-UiToast -Text (T 'settings_restore') + ': ' + (T 'on') -Role 'success'
    } else {
        Set-UiToast -Text (T 'footer_restore_off_warning') -Role 'warning'
    }
    Update-Footer
}

function Invoke-LogToggle {
    if ($script:SuppressToggle) { return }
    $wanted = [bool]$script:Ui.LogToggle.IsChecked
    $script:State.Logging = $wanted
    if ($wanted) {
        Set-UiToast -Text ((T 'settings_log') + ': ' + (T 'on')) -Role 'success'
    } else {
        Set-UiToast -Text (T 'exec_log_off') -Role 'warning'
    }
    Update-Footer
}

function Invoke-ElevateRequest {
    $confirmed = Show-UiConfirm -Title (T 'session_title') `
        -Message ((T 'session_desc') + "`n`n" + (T 'session_elevate_desc')) `
        -OkText (T 'header_elevate') -Owner $script:MainWindow
    if (-not $confirmed) { return }
    if (Start-ElevatedProcess) {
        $script:MainWindow.Close()
    } else {
        Show-UiError -Title (T 'session_title') -Message (T 'session_elevate_failed') -Owner $script:MainWindow
    }
}

function New-DialogActionRow {
    param(
        [string]$Title,
        [string]$Subtitle = '',
        [object]$Preview = $null,
        [string]$TitleRole = 'text'
    )

    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = 8
    $border.BorderThickness = 1
    $border.Padding = '12,9'
    $border.Margin = '0,0,0,6'
    $border.Background = Get-UiBrush 'panel'
    $border.BorderBrush = Get-UiBrush 'border'
    $border.Cursor = [System.Windows.Input.Cursors]::Hand

    $grid = New-Object System.Windows.Controls.Grid
    $colMain = New-Object System.Windows.Controls.ColumnDefinition
    $colMain.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $colPreview = New-Object System.Windows.Controls.ColumnDefinition
    $colPreview.Width = [System.Windows.GridLength]::Auto
    $colActive = New-Object System.Windows.Controls.ColumnDefinition
    $colActive.Width = [System.Windows.GridLength]::Auto
    $colChevron = New-Object System.Windows.Controls.ColumnDefinition
    $colChevron.Width = [System.Windows.GridLength]::Auto
    [void]$grid.ColumnDefinitions.Add($colMain)
    [void]$grid.ColumnDefinitions.Add($colPreview)
    [void]$grid.ColumnDefinitions.Add($colActive)
    [void]$grid.ColumnDefinitions.Add($colChevron)

    $stack = New-Object System.Windows.Controls.StackPanel
    $stack.VerticalAlignment = 'Center'
    $titleBlock = New-Object System.Windows.Controls.TextBlock
    $titleBlock.Text = $Title
    $titleBlock.FontSize = 13
    $titleBlock.FontWeight = [System.Windows.FontWeights]::SemiBold
    $titleBlock.Foreground = Get-UiBrush $TitleRole
    [void]$stack.Children.Add($titleBlock)
    $subtitleBlock = $null
    if (-not [string]::IsNullOrWhiteSpace($Subtitle)) {
        $subtitleBlock = New-Object System.Windows.Controls.TextBlock
        $subtitleBlock.Text = $Subtitle
        $subtitleBlock.FontSize = 11
        $subtitleBlock.TextWrapping = 'Wrap'
        $subtitleBlock.Margin = '0,3,0,0'
        $subtitleBlock.Foreground = Get-UiBrush 'muted'
        [void]$stack.Children.Add($subtitleBlock)
    }
    [void]$grid.Children.Add($stack)

    if ($null -ne $Preview) {
        $Preview.VerticalAlignment = 'Center'
        $Preview.Margin = '12,0,4,0'
        [System.Windows.Controls.Grid]::SetColumn($Preview, 1)
        [void]$grid.Children.Add($Preview)
    }

    $activeBlock = New-Object System.Windows.Controls.TextBlock
    $activeBlock.FontSize = 10.5
    $activeBlock.FontWeight = [System.Windows.FontWeights]::SemiBold
    $activeBlock.Margin = '10,0,0,0'
    $activeBlock.VerticalAlignment = 'Center'
    $activeBlock.Foreground = Get-UiBrush 'accent'
    $activeBlock.Visibility = 'Collapsed'
    [System.Windows.Controls.Grid]::SetColumn($activeBlock, 2)
    [void]$grid.Children.Add($activeBlock)

    $chevron = New-Object System.Windows.Controls.TextBlock
    $chevron.Text = [char]0xE76C
    $chevron.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets')
    $chevron.FontSize = 10
    $chevron.Margin = '10,0,2,0'
    $chevron.VerticalAlignment = 'Center'
    $chevron.Foreground = Get-UiBrush 'dim'
    [System.Windows.Controls.Grid]::SetColumn($chevron, 3)
    [void]$grid.Children.Add($chevron)

    $border.Child = $grid
    $row = [pscustomobject]@{
        Border   = $border
        Title    = $titleBlock
        Subtitle = $subtitleBlock
        Active   = $activeBlock
        Chevron  = $chevron
        Role     = $TitleRole
        IsActive = $false
    }
    return $row
}

function Update-DialogRowTheme {
    param([object]$Row)
    if ($Row.IsActive) {
        $Row.Border.Background = Get-UiBrush 'accentSoft'
        $Row.Border.BorderBrush = Get-UiBrush 'accent'
        $Row.Title.Foreground = Get-UiBrush 'accent'
        $Row.Active.Foreground = Get-UiBrush 'accent'
    } else {
        $Row.Border.Background = Get-UiBrush 'panel'
        $Row.Border.BorderBrush = Get-UiBrush 'border'
        $Row.Title.Foreground = Get-UiBrush $Row.Role
        $Row.Active.Foreground = Get-UiBrush 'accent'
    }
    if ($null -ne $Row.Subtitle) { $Row.Subtitle.Foreground = Get-UiBrush 'muted' }
    $Row.Chevron.Foreground = Get-UiBrush 'dim'
}

function Set-DialogRowActive {
    param([object]$Row, [bool]$Active)
    $Row.IsActive = $Active
    $Row.Active.Text = T 'theme_active'
    if ($Active) {
        $Row.Active.Visibility = 'Visible'
        $Row.Border.Background = Get-UiBrush 'accentSoft'
        $Row.Border.BorderBrush = Get-UiBrush 'accent'
        $Row.Title.Foreground = Get-UiBrush 'accent'
    } else {
        $Row.Active.Visibility = 'Collapsed'
        $Row.Border.Background = Get-UiBrush 'panel'
        $Row.Border.BorderBrush = Get-UiBrush 'border'
        $Row.Title.Foreground = Get-UiBrush $Row.Role
    }
}

function Add-DialogActionRow {
    param([object]$Dialog, [object]$Row)
    $row = $Row
    $row.Border.Add_MouseEnter({
        param($sender, $eventArgs)
        $tag = $sender.Tag
        if ($null -ne $tag -and $tag.Row.IsActive) { return }
        $sender.Background = Get-UiBrush 'panelAlt'
        $sender.BorderBrush = Get-UiBrush 'borderStrong'
    })
    $row.Border.Add_MouseLeave({
        param($sender, $eventArgs)
        $tag = $sender.Tag
        if ($null -ne $tag -and $tag.Row.IsActive) {
            $sender.Background = Get-UiBrush 'accentSoft'
            $sender.BorderBrush = Get-UiBrush 'accent'
            return
        }
        $sender.Background = Get-UiBrush 'panel'
        $sender.BorderBrush = Get-UiBrush 'border'
    })
    [void]$Dialog.Body.Children.Add($row.Border)
}

function Show-PresetDialog {
    $dialog = New-UiDialogWindow -Title (T 'preset_title') -Width 660
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'preset_title') -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text (T 'preset_subtitle') -Role 'muted' -Margin '0,0,0,10')

    $safeCount = @(Get-SafeOptions).Count
    $items = @(
        [pscustomobject]@{ Key = 'daily'; Title = (T 'preset_daily'); Desc = (T 'preset_daily_desc'); Danger = $false }
        [pscustomobject]@{ Key = 'gaming'; Title = (T 'preset_gaming'); Desc = (T 'preset_gaming_desc'); Danger = $false }
        [pscustomobject]@{ Key = 'deep'; Title = (T 'preset_deep'); Desc = (T 'preset_deep_desc'); Danger = $false }
        [pscustomobject]@{ Key = 'dev'; Title = (T 'preset_dev'); Desc = (T 'preset_dev_desc'); Danger = $false }
        [pscustomobject]@{ Key = 'safe-all'; Title = (T 'preset_safe_all'); Desc = ([string]::Format((T 'preset_safe_all_desc'), $safeCount)); Danger = $false }
        [pscustomobject]@{ Key = 'all'; Title = (T 'preset_all'); Desc = (T 'preset_all_desc'); Danger = $true }
        [pscustomobject]@{ Key = 'none'; Title = (T 'preset_none'); Desc = (T 'preset_none_desc'); Danger = $false }
    )

    foreach ($item in $items) {
        $role = 'text'
        if ($item.Danger) { $role = 'danger' }
        $row = New-DialogActionRow -Title $item.Title -Subtitle $item.Desc -TitleRole $role
        $row.Border.Tag = [pscustomobject]@{ Key = $item.Key; Row = $row; Dialog = $dialog }
        $row.Border.Add_MouseLeftButtonUp({ param($sender, $eventArgs) Invoke-PresetChoice -Tag $sender.Tag })
        Add-DialogActionRow -Dialog $dialog -Row $row
    }

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
}

function Invoke-PresetChoice {
    param([object]$Tag)
    $count = Apply-Preset -Key $Tag.Key
    Close-UiDialog -Dialog $Tag.Dialog
    Update-OptionsView
    Update-AfterSelectionChange
    if ($Tag.Key -eq 'none') {
        Set-UiToast -Text (T 'preset_cleared') -Role 'success'
    } else {
        Set-UiToast -Text (T 'preset_applied_fmt' $count) -Role 'success'
    }
}

function New-ThemeSwatchPanel {
    param([object]$Rgb)
    $panel = New-Object System.Windows.Controls.StackPanel
    $panel.Orientation = 'Horizontal'
    foreach ($role in @('bg', 'panel', 'accent', 'text')) {
        $swatch = New-Object System.Windows.Controls.Border
        $swatch.Width = 16
        $swatch.Height = 16
        $swatch.CornerRadius = 4
        $swatch.Margin = '2,0'
        $hex = [string]$Rgb[$role]
        if (-not [string]::IsNullOrWhiteSpace($hex)) {
            $color = [System.Windows.Media.ColorConverter]::ConvertFromString($hex)
            $swatch.Background = New-Object System.Windows.Media.SolidColorBrush($color)
            $swatch.BorderBrush = [System.Windows.Media.Brushes]::Gray
            $swatch.BorderThickness = '0.5'
        }
        [void]$panel.Children.Add($swatch)
    }
    return $panel
}

function Show-ThemeDialog {
    $dialog = New-UiDialogWindow -Title (T 'theme_picker_title') -Width 660
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'theme_picker_title') -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text (T 'theme_picker_hint') -Role 'muted' -Margin '0,0,0,10')

    $script:ThemeRows = @()
    foreach ($theme in $script:Themes) {
        $swatches = New-ThemeSwatchPanel -Rgb $theme.Rgb
        $row = New-DialogActionRow -Title (T $theme.NameKey) -Subtitle (T $theme.DescKey) -Preview $swatches
        $row | Add-Member -NotePropertyName Key -NotePropertyValue $theme.Key
        $row.Border.Tag = [pscustomobject]@{ Key = $theme.Key; Row = $row; Dialog = $dialog }
        $row.Border.Add_MouseLeftButtonUp({ param($sender, $eventArgs) Invoke-ThemePick -Tag $sender.Tag })
        Add-DialogActionRow -Dialog $dialog -Row $row
        $script:ThemeRows += $row
    }
    Update-ThemeRows

    [void](Add-DialogButton -Dialog $dialog -Text (T 'dialog_close') -StyleKey 'PrimaryButton' -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
    $script:ThemeRows = @()
}

function Update-ThemeRows {
    foreach ($row in $script:ThemeRows) {
        Set-DialogRowActive -Row $row -Active ($row.Key -eq $script:Theme.Key)
    }
}

function Invoke-ThemePick {
    param([object]$Tag)
    Resolve-Theme -Key $Tag.Key
    Set-AppTheme
    $script:MainWindow.Background = Get-UiBrush 'bg'
    [void](Save-Preferences)
    foreach ($row in $script:ThemeRows) { Update-DialogRowTheme -Row $row }
    Update-ThemeRows
    Restyle-OptionRows
    foreach ($key in @($script:NavItems.Keys)) {
        $item = $script:NavItems[$key]
        if (-not (Test-NavActive -Key $key)) {
            $item.Title.Foreground = Get-UiBrush 'text'
            $item.Count.Foreground = Get-UiBrush 'muted'
        }
    }
    Update-UiAll
    Set-UiToast -Text (T 'theme_changed_fmt' (T $script:Theme.NameKey)) -Role 'success'
}

function Restyle-OptionRows {
    foreach ($row in @($script:OptionRowCache.Values)) {
        $row.ApplyPalette([JunkCleanerTheme]::Palette)
    }
}

function Show-LanguageDialog {
    $dialog = New-UiDialogWindow -Title (T 'language_picker_title') -Width 560
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'language_picker_title') -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text (T 'language_picker_hint') -Role 'muted' -Margin '0,0,0,10')

    foreach ($key in @('id', 'en')) {
        $row = New-DialogActionRow -Title (T ('language_' + $key)) -Subtitle (T ('language_' + $key + '_desc'))
        $row | Add-Member -NotePropertyName Key -NotePropertyValue $key
        $row.Border.Tag = [pscustomobject]@{ Key = $key; Row = $row; Dialog = $dialog }
        $row.Border.Add_MouseLeftButtonUp({ param($sender, $eventArgs) Invoke-LanguagePick -Tag $sender.Tag })
        Add-DialogActionRow -Dialog $dialog -Row $row
        Set-DialogRowActive -Row $row -Active ($key -eq $script:Lang)
    }

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
}

function Invoke-LanguagePick {
    param([object]$Tag)
    $script:Lang = $Tag.Key
    [void](Save-Preferences)
    Close-UiDialog -Dialog $Tag.Dialog
    Update-UiAll
    Set-UiToast -Text (T 'language_changed_fmt' (T ('language_' + $script:Lang))) -Role 'success'
}

function Set-SettingToggleVisual {
    param([object]$Toggle)
    $kind = [string]$Toggle.Tag.Kind
    if ($kind -eq 'dry') {
        $on = [bool]$script:State.DryRun
        $onRole = 'warning'
        $offRole = 'danger'
    } elseif ($kind -eq 'restore') {
        $on = [bool]$script:State.RestorePoint
        $onRole = 'success'
        $offRole = 'danger'
    } else {
        $on = [bool]$script:State.Logging
        $onRole = 'accent'
        $offRole = 'muted'
    }
    $script:SuppressToggle = $true
    $Toggle.IsChecked = $on
    $script:SuppressToggle = $false
    if ($on) {
        $Toggle.Content = T 'on'
        $Toggle.Foreground = Get-UiBrush $onRole
    } else {
        $Toggle.Content = T 'off'
        $Toggle.Foreground = Get-UiBrush $offRole
    }
}

function Invoke-SettingToggle {
    param([object]$Sender)
    if ($script:SuppressToggle) { return }
    $tag = $Sender.Tag
    $kind = [string]$tag.Kind
    $wanted = [bool]$Sender.IsChecked
    $ok = $true
    if ($kind -eq 'dry') {
        $ok = Set-DryRunEnabled -Enabled $wanted -Owner $tag.Dialog
    } elseif ($kind -eq 'restore') {
        $script:State.RestorePoint = $wanted
    } else {
        $script:State.Logging = $wanted
    }
    if (-not $ok) {
        $Sender.IsChecked = $script:State.DryRun
    }
    Set-SettingToggleVisual -Toggle $Sender
    Update-Header
    Update-Footer
}

function New-SettingsToggleRow {
    param(
        [object]$Dialog,
        [string]$Kind,
        [string]$Label,
        [string]$Description
    )
    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = 8
    $border.BorderThickness = 1
    $border.Padding = '12,9'
    $border.Margin = '0,0,0,6'
    $border.Background = Get-UiBrush 'panel'
    $border.BorderBrush = Get-UiBrush 'border'

    $grid = New-Object System.Windows.Controls.Grid
    $colText = New-Object System.Windows.Controls.ColumnDefinition
    $colText.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $colToggle = New-Object System.Windows.Controls.ColumnDefinition
    $colToggle.Width = [System.Windows.GridLength]::Auto
    [void]$grid.ColumnDefinitions.Add($colText)
    [void]$grid.ColumnDefinitions.Add($colToggle)

    $stack = New-Object System.Windows.Controls.StackPanel
    $stack.VerticalAlignment = 'Center'
    $title = New-Object System.Windows.Controls.TextBlock
    $title.Text = $Label
    $title.FontSize = 12.5
    $title.FontWeight = [System.Windows.FontWeights]::SemiBold
    $title.Foreground = Get-UiBrush 'text'
    [void]$stack.Children.Add($title)
    $desc = New-Object System.Windows.Controls.TextBlock
    $desc.Text = $Description
    $desc.FontSize = 11
    $desc.TextWrapping = 'Wrap'
    $desc.Margin = '0,3,0,0'
    $desc.Foreground = Get-UiBrush 'muted'
    [void]$stack.Children.Add($desc)
    [void]$grid.Children.Add($stack)

    $toggle = New-Object System.Windows.Controls.Primitives.ToggleButton
    $toggle.Style = $script:MainWindow.Resources['PillToggle']
    $toggle.MinWidth = 66
    $toggle.Height = 34
    $toggle.HorizontalAlignment = 'Right'
    $toggle.VerticalAlignment = 'Center'
    $toggle.FontSize = 12
    $toggle.FontWeight = [System.Windows.FontWeights]::SemiBold
    $toggle.Margin = '12,0,0,0'
    $toggle.Tag = [pscustomobject]@{ Kind = $Kind; Dialog = $Dialog.Window }
    $toggle.Add_Click({ param($sender, $eventArgs) Invoke-SettingToggle -Sender $sender })
    [System.Windows.Controls.Grid]::SetColumn($toggle, 1)
    [void]$grid.Children.Add($toggle)

    $border.Child = $grid
    [void]$Dialog.Body.Children.Add($border)
    Set-SettingToggleVisual -Toggle $toggle
    return $toggle
}

function Show-SettingsDialog {
    $dialog = New-UiDialogWindow -Title (T 'settings_title') -Width 680 -Height 640
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'settings_title') -Size 14)
    [void](Add-DialogText -Dialog $dialog -Text (T 'settings_subtitle') -Role 'muted' -Margin '0,0,0,10')

    [void](New-SettingsToggleRow -Dialog $dialog -Kind 'dry' -Label (T 'settings_dryrun') -Description (T 'settings_dryrun_desc'))
    [void](New-SettingsToggleRow -Dialog $dialog -Kind 'restore' -Label (T 'settings_restore') -Description (T 'settings_restore_desc'))
    [void](New-SettingsToggleRow -Dialog $dialog -Kind 'log' -Label (T 'settings_log') -Description (T 'settings_log_desc'))

    Add-DialogDivider -Dialog $dialog

    $logLabel = New-Object System.Windows.Controls.TextBlock
    $logLabel.Text = T 'settings_logdir'
    $logLabel.FontSize = 12.5
    $logLabel.FontWeight = [System.Windows.FontWeights]::SemiBold
    $logLabel.Foreground = Get-UiBrush 'text'
    [void]$dialog.Body.Children.Add($logLabel)
    $logPath = New-Object System.Windows.Controls.TextBlock
    $logPath.Text = $script:State.LogDirectory
    $logPath.FontSize = 11
    $logPath.TextWrapping = 'Wrap'
    $logPath.Margin = '0,3,0,8'
    $logPath.Foreground = Get-UiBrush 'muted'
    [void]$dialog.Body.Children.Add($logPath)

    $buttonRow = New-Object System.Windows.Controls.StackPanel
    $buttonRow.Orientation = 'Horizontal'
    $change = New-Object System.Windows.Controls.Button
    $change.Content = T 'settings_change'
    $change.Style = $script:MainWindow.Resources['BaseButton']
    $change.FontSize = 11.5
    $change.Padding = '12,6'
    $change.Tag = [pscustomobject]@{ Dialog = $dialog; Label = $logPath }
    $change.Add_Click({ param($sender, $eventArgs) Invoke-LogDirectoryChange -State $sender.Tag })
    [void]$buttonRow.Children.Add($change)

    $open = New-Object System.Windows.Controls.Button
    $open.Content = T 'settings_open_log'
    $open.Style = $script:MainWindow.Resources['GhostButton']
    $open.FontSize = 11.5
    $open.Margin = '8,0,0,0'
    $open.Add_Click({ Open-LogFolder })
    [void]$buttonRow.Children.Add($open)
    [void]$dialog.Body.Children.Add($buttonRow)

    Add-DialogDivider -Dialog $dialog

    $about = New-Object System.Windows.Controls.TextBlock
    $about.Text = T 'settings_about'
    $about.FontSize = 12.5
    $about.FontWeight = [System.Windows.FontWeights]::SemiBold
    $about.Foreground = Get-UiBrush 'text'
    [void]$dialog.Body.Children.Add($about)
    $aboutText = New-Object System.Windows.Controls.TextBlock
    $aboutText.Text = (T 'settings_about_text') + "`n" + (T 'settings_version_fmt' $script:AppVersion)
    $aboutText.FontSize = 11
    $aboutText.TextWrapping = 'Wrap'
    $aboutText.Margin = '0,4,0,0'
    $aboutText.Foreground = Get-UiBrush 'muted'
    [void]$dialog.Body.Children.Add($aboutText)

    [void](Add-DialogButton -Dialog $dialog -Text (T 'dialog_close') -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog
    }.GetNewClosure())
    [void](Show-UiDialog -Dialog $dialog)
    Update-Header
    Update-Footer
}

function Invoke-LogDirectoryChange {
    param([object]$State)
    $value = Show-UiInput -Title (T 'settings_logdir_title') -Message (T 'settings_logdir_prompt') `
        -Initial $script:State.LogDirectory -Owner $State.Dialog.Window
    if ($null -eq $value) { return }
    $resolved = Resolve-ExistingDirectory -Raw $value
    if (-not $resolved.Ok) {
        Show-UiError -Title (T 'settings_logdir_title') -Message $resolved.Error -Owner $State.Dialog.Window
        return
    }
    $script:State.LogDirectory = $resolved.Path
    $script:State.Logging = $true
    $State.Label.Text = $resolved.Path
    Set-UiToast -Text (T 'settings_log_set') -Role 'success'
    Update-Footer
}

function Show-RiskyConsent {
    param([object[]]$Risky)
    $dialog = New-UiDialogWindow -Title (T 'risky_title') -Width 660
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'risky_title') -Role 'danger' -Size 15)
    [void](Add-DialogText -Dialog $dialog -Text (T 'risky_subtitle') -Role 'text' -Margin '0,0,0,10')
    [void](Add-DialogText -Dialog $dialog -Text (T 'risky_list_title') -Role 'danger' -Bold $true -Margin '0,0,0,5')
    foreach ($option in $Risky) {
        $item = New-Object System.Windows.Controls.TextBlock
        $item.Text = '  -  ' + (Get-OptionName -Option $option)
        $item.FontSize = 12
        $item.Margin = '0,0,0,3'
        $item.Foreground = Get-UiBrush 'danger'
        [void]$dialog.Body.Children.Add($item)
    }
    Add-DialogSpacer -Dialog $dialog -Height 8
    $ack = Add-DialogCheck -Dialog $dialog -Text (T 'risky_consent')

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog -Result $false
    }.GetNewClosure())
    $continue = Add-DialogButton -Dialog $dialog -Text (T 'risky_continue') -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog -Result $true
    }.GetNewClosure()
    $continue.IsEnabled = $false
    $ack.Tag = $continue
    $ack.Add_Checked({ param($sender, $eventArgs) $sender.Tag.IsEnabled = $true })
    $ack.Add_Unchecked({ param($sender, $eventArgs) $sender.Tag.IsEnabled = $false })

    return ((Show-UiDialog -Dialog $dialog) -eq $true)
}

function Add-SummaryRow {
    param([object]$Dialog, [string]$Label, [string]$Value, [string]$Role = 'text')
    $grid = New-Object System.Windows.Controls.Grid
    $grid.Margin = '0,0,0,6'
    $colLabel = New-Object System.Windows.Controls.ColumnDefinition
    $colLabel.Width = [System.Windows.GridLength]::new(150)
    $colValue = New-Object System.Windows.Controls.ColumnDefinition
    $colValue.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    [void]$grid.ColumnDefinitions.Add($colLabel)
    [void]$grid.ColumnDefinitions.Add($colValue)
    $labelBlock = New-Object System.Windows.Controls.TextBlock
    $labelBlock.Text = $Label
    $labelBlock.FontSize = 11.5
    $labelBlock.Foreground = Get-UiBrush 'muted'
    [void]$grid.Children.Add($labelBlock)
    $valueBlock = New-Object System.Windows.Controls.TextBlock
    $valueBlock.Text = $Value
    $valueBlock.FontSize = 12
    $valueBlock.FontWeight = [System.Windows.FontWeights]::SemiBold
    $valueBlock.TextWrapping = 'Wrap'
    $valueBlock.Foreground = Get-UiBrush $Role
    [System.Windows.Controls.Grid]::SetColumn($valueBlock, 1)
    [void]$grid.Children.Add($valueBlock)
    [void]$Dialog.Body.Children.Add($grid)
}

function Show-RunSummary {
    $selected = @(Get-SelectedOptions)
    $folders = @($script:State.CustomFolders)
    $risky = @($selected | Where-Object { $_.Safety -eq 'Lanjutan' })
    $dialog = New-UiDialogWindow -Title (T 'run_summary_title') -Width 660
    [void](Add-DialogHeading -Dialog $dialog -Text (T 'run_summary_title') -Size 15)
    [void](Add-DialogText -Dialog $dialog -Text (T 'run_summary_subtitle') -Role 'muted' -Margin '0,0,0,10')

    Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_options') -Value (T 'preset_count_fmt' $selected.Count) -Role 'text'
    Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_folders') -Value (T 'custom_count_fmt' $folders.Count) -Role 'text'
    if ($risky.Count -gt 0) {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_risky') -Value (T 'header_risk_fmt' $risky.Count) -Role 'danger'
    }
    if ($script:State.DryRun) {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_mode') -Value (T 'header_dry') -Role 'warning'
    } else {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_mode') -Value (T 'header_active') -Role 'danger'
    }
    if ($script:State.RestorePoint) {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_restore') -Value (T 'on') -Role 'success'
    } else {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_restore') -Value ((T 'off') + ' - ' + (T 'footer_restore_off_warning')) -Role 'danger'
    }
    if ($script:State.Logging) {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_log') -Value $script:State.LogDirectory -Role 'muted'
    } else {
        Add-SummaryRow -Dialog $dialog -Label (T 'run_summary_log') -Value (T 'off') -Role 'muted'
    }

    Add-DialogDivider -Dialog $dialog

    if ($script:State.DryRun) {
        [void](Add-DialogText -Dialog $dialog -Text (T 'run_dry_confirm_msg') -Role 'warning' -Margin '0,0,0,4')
        [void](Add-DialogText -Dialog $dialog -Text (T 'run_dry_note') -Role 'muted' -Margin '0,0,0,2')
    } else {
        [void](Add-DialogText -Dialog $dialog -Text (T 'run_active_msg') -Role 'danger' -Bold $true -Margin '0,0,0,8')
    }

    $ack = $null
    if (-not $script:State.DryRun) {
        $ack = Add-DialogCheck -Dialog $dialog -Text (T 'run_ack_active')
    }
    if ($risky.Count -gt 0) {
        [void](Add-DialogText -Dialog $dialog -Text (T 'exec_risk_note' $risky.Count) -Role 'danger' -Margin '2,2,0,0')
    }

    [void](Add-DialogButton -Dialog $dialog -Text (T 'cancel') -StyleKey 'BaseButton' -OnClick {
        Close-UiDialog -Dialog $dialog -Result $false
    }.GetNewClosure())
    $start = Add-DialogButton -Dialog $dialog -Text (T 'run_start') -StyleKey 'PrimaryButton' -Default $true -OnClick {
        Close-UiDialog -Dialog $dialog -Result $true
    }.GetNewClosure()
    if ($null -ne $ack) {
        $start.IsEnabled = $false
        $ack.Tag = $start
        $ack.Add_Checked({ param($sender, $eventArgs) $sender.Tag.IsEnabled = $true })
        $ack.Add_Unchecked({ param($sender, $eventArgs) $sender.Tag.IsEnabled = $false })
    }
    return ((Show-UiDialog -Dialog $dialog) -eq $true)
}

function Start-RunFlow {
    $selected = @(Get-SelectedOptions)
    $folderCount = $script:State.CustomFolders.Count
    if ($selected.Count -eq 0 -and $folderCount -eq 0) {
        Set-UiToast -Text (T 'run_no_selection') -Role 'warning'
        Show-UiInfo -Title (T 'run_title') -Message (T 'run_no_selection') -Owner $script:MainWindow
        return
    }
    $risky = @($selected | Where-Object { $_.Safety -eq 'Lanjutan' })
    if ($risky.Count -gt 0) {
        if (-not (Show-RiskyConsent -Risky $risky)) {
            Set-UiToast -Text (T 'risky_cancel') -Role 'warning'
            return
        }
    }
    if (-not (Show-RunSummary)) {
        Set-UiToast -Text (T 'run_cancelled') -Role 'warning'
        return
    }
    Invoke-ExecutionDialog -SelectedOptions $selected -Folders @($script:State.CustomFolders)
    Update-AfterSelectionChange
}

function Open-LogFolder {
    param([string]$Path = '')
    $target = $Path
    if ([string]::IsNullOrWhiteSpace($target) -or -not (Test-Path -LiteralPath $target)) {
        $target = $script:State.LogDirectory
    }
    if ([string]::IsNullOrWhiteSpace($target) -or -not (Test-Path -LiteralPath $target)) {
        Show-UiError -Title (T 'settings_logdir_title') -Message (T 'settings_logdir_invalid') -Owner $script:MainWindow
        return
    }
    try {
        if (Test-Path -LiteralPath $target -PathType Leaf) {
            Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"{0}"' -f $target) -ErrorAction Stop | Out-Null
        } else {
            Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $target) -ErrorAction Stop | Out-Null
        }
    } catch {
        Show-UiError -Title (T 'settings_logdir_title') -Message $_.Exception.Message -Owner $script:MainWindow
    }
}

# ============================================================================
# EXECUTION: BACKGROUND RUNSPACE + PROGRESS DIALOG
# ============================================================================

$script:ExecRows = @()
$script:ExecFailures = New-Object System.Collections.Generic.List[object]
$script:ExecTimer = $null
$script:ExecJob = $null
$script:ExecState = $null

$script:RestoreJobCode = @'
param($Config)
. $Config.SelfPath -LibraryMode
$script:Lang = [string]$Config.Lang
Resolve-Theme -Key ([string]$Config.ThemeKey)
$script:IsAdmin = [bool]$Config.IsAdmin
try {
    $result = Invoke-RestorePoint
    $Config.Queue.Enqueue([pscustomobject]@{ Kind = 'restore'; Ok = [bool]$result.Ok; Message = [string]$result.Message })
} catch {
    $Config.Queue.Enqueue([pscustomobject]@{ Kind = 'restore'; Ok = $false; Message = $_.Exception.Message })
}
'@

$script:TaskJobCode = @'
param($Config)
$ErrorActionPreference = 'Continue'
. $Config.SelfPath -LibraryMode
$script:Lang = [string]$Config.Lang
Resolve-Theme -Key ([string]$Config.ThemeKey)
$script:IsAdmin = [bool]$Config.IsAdmin
$queue = $Config.Queue

try {
    $script:State = New-CleanerState
    $script:State.Catalog = @(Get-CleanerCatalog)
    $allOptions = New-Object System.Collections.Generic.List[object]
    foreach ($category in $script:State.Catalog) {
        foreach ($option in $category.Options) { $allOptions.Add($option) }
    }
    $script:State.AllOptions = $allOptions.ToArray()
    $script:State.DryRun = [bool]$Config.DryRun
    $script:State.RestorePoint = [bool]$Config.RestorePoint
    $script:State.Logging = [bool]$Config.Logging
    $script:State.LogDirectory = [string]$Config.LogDirectory
    foreach ($id in @($Config.OptionIds)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$id)) { [void]$script:State.Selected.Add([string]$id) }
    }
    foreach ($folder in @($Config.Folders)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$folder)) { [void]$script:State.CustomFolders.Add([string]$folder) }
    }

    $logInit = Initialize-LogFile
    $queue.Enqueue([pscustomobject]@{
        Kind    = 'log'
        Ok      = [bool]$logInit.Ok
        Message = [string]$logInit.Message
        Path    = [string]$logInit.Path
    })

    $selectedCount = @(Get-SelectedOptions).Count
    Write-CleanerLog (T 'log_selected_fmt' $selectedCount $script:State.CustomFolders.Count)
    if ($script:State.DryRun) {
        Write-CleanerLog ((T 'log_mode') + ': ' + (T 'header_dry'))
    } else {
        Write-CleanerLog ((T 'log_mode') + ': ' + (T 'header_active'))
    }
    $restoreNote = T 'off'
    if ($script:State.RestorePoint) { $restoreNote = T 'on' }
    Write-CleanerLog (T 'log_restore_fmt' $restoreNote)
    if ($script:State.RestorePoint -and $script:State.DryRun) {
        Write-CleanerLog (T 'msg_dry_run_skip_restore')
    }

    $tasks = New-Object System.Collections.Generic.List[object]
    foreach ($option in @(Get-SelectedOptions)) {
        $tasks.Add([pscustomobject]@{
            Kind   = 'option'
            Option = $option
            Path   = $null
            Name   = (Get-OptionName -Option $option)
            Status = 'PENDING'
            Detail = ''
        })
    }
    foreach ($folder in $script:State.CustomFolders) {
        $tasks.Add([pscustomobject]@{
            Kind   = 'folder'
            Option = $null
            Path   = $folder
            Name   = (T 'folder_task_fmt' $folder)
            Status = 'PENDING'
            Detail = ''
        })
    }

    $queue.Enqueue([pscustomobject]@{ Kind = 'tasks'; Names = @($tasks | ForEach-Object { $_.Name }); Total = $tasks.Count })

    $freeBefore = Get-FreeSpaceMB
    $started = Get-Date
    for ($i = 0; $i -lt $tasks.Count; $i++) {
        $queue.Enqueue([pscustomobject]@{ Kind = 'task-start'; Index = $i })
        $result = $null
        try {
            if ($tasks[$i].Kind -eq 'option') {
                $result = Invoke-OptionAction -Option $tasks[$i].Option -DryRun $script:State.DryRun
            } else {
                $result = Invoke-CustomFolderTask -Path $tasks[$i].Path -DryRun $script:State.DryRun
            }
        } catch {
            $result = New-ActionResult 'GAGAL' (T 'msg_exception_fmt' $_.Exception.Message)
        }
        $tasks[$i].Status = $result.Status
        $tasks[$i].Detail = $result.Detail
        if ($tasks[$i].Kind -eq 'option') {
            Write-CleanerLog (T 'log_task_fmt' $tasks[$i].Option.Id (Get-StatusText -Status $result.Status) $result.Detail)
        } else {
            Write-CleanerLog (T 'log_folder_fmt' $tasks[$i].Path (Get-StatusText -Status $result.Status) $result.Detail)
        }
        $queue.Enqueue([pscustomobject]@{
            Kind   = 'task-result'
            Index  = $i
            Status = [string]$result.Status
            Detail = [string]$result.Detail
            Done   = ($i + 1)
            Total  = $tasks.Count
        })
    }

    $finished = Get-Date
    $duration = [Math]::Round(($finished - $started).TotalSeconds, 1)
    $countOk = @($tasks | Where-Object { $_.Status -eq 'OK' }).Count
    $countDry = @($tasks | Where-Object { $_.Status -eq 'DRY-RUN' }).Count
    $countSkip = @($tasks | Where-Object { $_.Status -eq 'DILEWATI' }).Count
    $countFail = @($tasks | Where-Object { $_.Status -eq 'GAGAL' }).Count
    Write-CleanerLog (T 'log_summary')
    Write-CleanerLog (T 'log_summary_fmt' $tasks.Count $countOk $countDry $countSkip $countFail $duration)
    if ($countFail -gt 0) {
        Write-CleanerLog (T 'log_done_failed') 'WARN'
    } else {
        Write-CleanerLog (T 'log_done')
    }
    $freeAfter = $null
    if (-not $script:State.DryRun) { $freeAfter = Get-FreeSpaceMB }

    $failedNames = New-Object System.Collections.Generic.List[string]
    $failedDetails = New-Object System.Collections.Generic.List[string]
    foreach ($task in $tasks) {
        if ($task.Status -eq 'GAGAL') {
            $failedNames.Add([string]$task.Name)
            $failedDetails.Add([string]$task.Detail)
        }
    }

    $queue.Enqueue([pscustomobject]@{
        Kind        = 'finished'
        Total       = $tasks.Count
        Ok          = $countOk
        Dry         = $countDry
        Skipped     = $countSkip
        Failed      = $countFail
        Duration    = $duration
        FreeBefore  = $freeBefore
        FreeAfter   = $freeAfter
        LogPath     = [string]$script:LogFilePath
        FailedNames = @($failedNames)
        FailedDetails = @($failedDetails)
    })
    $script:LogFilePath = $null
} catch {
    $queue.Enqueue([pscustomobject]@{ Kind = 'fatal'; Message = $_.Exception.Message })
}
'@

function New-EngineJob {
    param([string]$Code, [object]$Config)

    $runspace = [runspacefactory]::CreateRunspace()
    $runspace.ApartmentState = 'STA'
    $runspace.ThreadOptions = 'ReuseThread'
    $runspace.Open()
    $powerShell = [powershell]::Create()
    $powerShell.Runspace = $runspace
    [void]$powerShell.AddScript($Code).AddParameter('Config', $Config)
    $handle = $powerShell.BeginInvoke()
    return [pscustomobject]@{
        PowerShell = $powerShell
        Runspace   = $runspace
        Handle     = $handle
    }
}

function Close-EngineJob {
    param([object]$Job)
    if ($null -eq $Job) { return }
    try {
        if ($null -ne $Job.PowerShell) {
            if ($null -ne $Job.Handle -and -not $Job.Handle.IsCompleted) {
                try { $Job.PowerShell.Stop() } catch { }
            }
            $Job.PowerShell.Dispose()
        }
        if ($null -ne $Job.Runspace) { $Job.Runspace.Dispose() }
    } catch { }
}

function Get-EngineConfig {
    param([object]$Queue, [object[]]$OptionIds, [object[]]$Folders)

    return @{
        SelfPath     = [string]$script:SelfPath
        Lang         = [string]$script:Lang
        ThemeKey     = [string]$script:ThemeKey
        IsAdmin      = [bool]$script:IsAdmin
        DryRun       = [bool]$script:State.DryRun
        RestorePoint = [bool]$script:State.RestorePoint
        Logging      = [bool]$script:State.Logging
        LogDirectory = [string]$script:State.LogDirectory
        OptionIds    = @($OptionIds)
        Folders      = @($Folders)
        Queue        = $Queue
    }
}

function New-ExecutionWindow {
    $window = New-Object System.Windows.Window
    $window.WindowStyle = 'None'
    $window.ResizeMode = 'NoResize'
    $window.ShowInTaskbar = $false
    $window.WindowStartupLocation = 'CenterOwner'
    $window.Owner = $script:MainWindow
    $window.Width = 780
    $window.Height = 640
    $window.FontFamily = 'Segoe UI'
    $window.FontSize = 13
    Copy-WindowResources -Target $window

    $root = New-Object System.Windows.Controls.Border
    $root.BorderThickness = '1'
    $root.Background = Get-UiBrush 'panel'
    $root.BorderBrush = Get-UiBrush 'border'
    $window.Content = $root

    $grid = New-Object System.Windows.Controls.Grid
    $root.Child = $grid
    foreach ($height in @('46', 'Auto', 'Auto', '*', 'Auto')) {
        $row = New-Object System.Windows.Controls.RowDefinition
        if ($height -eq '*') {
            $row.Height = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        } else {
            $row.Height = [System.Windows.GridLength]::Auto
        }
        [void]$grid.RowDefinitions.Add($row)
    }

    $titleBar = New-Object System.Windows.Controls.Grid
    $titleBar.Margin = '20,0,16,0'
    $titleBar.Background = [System.Windows.Media.Brushes]::Transparent
    $colTitle = New-Object System.Windows.Controls.ColumnDefinition
    $colTitle.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $colClose = New-Object System.Windows.Controls.ColumnDefinition
    $colClose.Width = [System.Windows.GridLength]::Auto
    [void]$titleBar.ColumnDefinitions.Add($colTitle)
    [void]$titleBar.ColumnDefinitions.Add($colClose)
    $titleText = New-Object System.Windows.Controls.TextBlock
    $titleText.Text = T 'exec_title'
    $titleText.FontSize = 13.5
    $titleText.FontWeight = [System.Windows.FontWeights]::SemiBold
    $titleText.VerticalAlignment = 'Center'
    $titleText.Foreground = Get-UiBrush 'title'
    [void]$titleBar.Children.Add($titleText)
    [System.Windows.Controls.Grid]::SetRow($titleBar, 0)
    [void]$grid.Children.Add($titleBar)
    $titleBar.Add_MouseLeftButtonDown({
        param($sender, $eventArgs)
        try { $script:ExecState.Window.DragMove() } catch { }
    })

    $head = New-Object System.Windows.Controls.StackPanel
    $head.Margin = '24,4,24,12'
    $headTitle = New-Object System.Windows.Controls.TextBlock
    $headTitle.Text = T 'exec_prepare'
    $headTitle.FontSize = 16
    $headTitle.FontWeight = [System.Windows.FontWeights]::Bold
    $headTitle.TextWrapping = 'Wrap'
    $headTitle.Foreground = Get-UiBrush 'title'
    [void]$head.Children.Add($headTitle)
    $headSubtitle = New-Object System.Windows.Controls.TextBlock
    $headSubtitle.Text = T 'exec_wait'
    $headSubtitle.FontSize = 11.5
    $headSubtitle.Margin = '0,4,0,0'
    $headSubtitle.TextWrapping = 'Wrap'
    $headSubtitle.Foreground = Get-UiBrush 'muted'
    [void]$head.Children.Add($headSubtitle)
    [System.Windows.Controls.Grid]::SetRow($head, 1)
    [void]$grid.Children.Add($head)

    $progressPanel = New-Object System.Windows.Controls.StackPanel
    $progressPanel.Margin = '24,0,24,12'
    $bar = New-Object System.Windows.Controls.ProgressBar
    $bar.Style = $script:MainWindow.Resources['CleanProgress']
    $bar.Minimum = 0
    $bar.Maximum = 1
    $bar.Value = 0
    [void]$progressPanel.Children.Add($bar)
    $progressRow = New-Object System.Windows.Controls.Grid
    $progressRow.Margin = '0,7,0,0'
    $colCurrent = New-Object System.Windows.Controls.ColumnDefinition
    $colCurrent.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $colCount = New-Object System.Windows.Controls.ColumnDefinition
    $colCount.Width = [System.Windows.GridLength]::Auto
    [void]$progressRow.ColumnDefinitions.Add($colCurrent)
    [void]$progressRow.ColumnDefinitions.Add($colCount)
    $currentText = New-Object System.Windows.Controls.TextBlock
    $currentText.FontSize = 11.5
    $currentText.TextTrimming = 'CharacterEllipsis'
    $currentText.Foreground = Get-UiBrush 'accent'
    [void]$progressRow.Children.Add($currentText)
    $countText = New-Object System.Windows.Controls.TextBlock
    $countText.FontSize = 11.5
    $countText.FontWeight = [System.Windows.FontWeights]::SemiBold
    $countText.Margin = '12,0,0,0'
    $countText.Foreground = Get-UiBrush 'muted'
    [System.Windows.Controls.Grid]::SetColumn($countText, 1)
    [void]$progressRow.Children.Add($countText)
    [void]$progressPanel.Children.Add($progressRow)
    [System.Windows.Controls.Grid]::SetRow($progressPanel, 2)
    [void]$grid.Children.Add($progressPanel)

    $listScroller = New-Object System.Windows.Controls.ScrollViewer
    $listScroller.VerticalScrollBarVisibility = 'Auto'
    $listScroller.HorizontalScrollBarVisibility = 'Disabled'
    $listScroller.Margin = '24,0,24,8'
    $listPanel = New-Object System.Windows.Controls.StackPanel
    $listScroller.Content = $listPanel
    [System.Windows.Controls.Grid]::SetRow($listScroller, 3)
    [void]$grid.Children.Add($listScroller)

    $resultsPanel = New-Object System.Windows.Controls.StackPanel
    $resultsPanel.Margin = '24,0,24,8'
    $resultsPanel.Visibility = 'Collapsed'
    [System.Windows.Controls.Grid]::SetRow($resultsPanel, 3)
    [void]$grid.Children.Add($resultsPanel)

    $footerBorder = New-Object System.Windows.Controls.Border
    $footerBorder.BorderThickness = '0,1,0,0'
    $footerBorder.BorderBrush = Get-UiBrush 'border'
    $footerBorder.Background = Get-UiBrush 'bg'
    [System.Windows.Controls.Grid]::SetRow($footerBorder, 4)
    [void]$grid.Children.Add($footerBorder)
    $footer = New-Object System.Windows.Controls.StackPanel
    $footer.Orientation = 'Horizontal'
    $footer.HorizontalAlignment = 'Right'
    $footer.Margin = '24,12,24,14'
    $footerBorder.Child = $footer

    $openLog = New-Object System.Windows.Controls.Button
    $openLog.Content = T 'exec_browse_log'
    $openLog.Style = $script:MainWindow.Resources['BaseButton']
    $openLog.MinWidth = 140
    $openLog.Height = 38
    $openLog.Margin = '0,0,8,0'
    $openLog.Visibility = 'Collapsed'
    [void]$footer.Children.Add($openLog)

    $doneButton = New-Object System.Windows.Controls.Button
    $doneButton.Content = T 'exec_finish'
    $doneButton.Style = $script:MainWindow.Resources['PrimaryButton']
    $doneButton.MinWidth = 110
    $doneButton.Height = 38
    $doneButton.IsEnabled = $false
    [void]$footer.Children.Add($doneButton)

    $state = [pscustomobject]@{
        Window       = $window
        HeadTitle    = $headTitle
        HeadSubtitle = $headSubtitle
        Bar          = $bar
        Current      = $currentText
        Count        = $countText
        Progress     = $progressPanel
        ListScroller = $listScroller
        ListPanel    = $listPanel
        Results      = $resultsPanel
        OpenLog      = $openLog
        Done         = $doneButton
        LogPath      = ''
        Total        = 0
        Running      = $true
    }
    $state | Add-Member -NotePropertyName DoneCount -NotePropertyValue 0
    return $state
}

function New-ExecutionTaskRow {
    param([object]$Panel, [int]$Index, [string]$Name)
    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = 6
    $border.BorderThickness = 1
    $border.Padding = '9,6'
    $border.Margin = '0,0,0,4'
    $border.Background = Get-UiBrush 'panelAlt'
    $border.BorderBrush = Get-UiBrush 'border'

    $grid = New-Object System.Windows.Controls.Grid
    $colTag = New-Object System.Windows.Controls.ColumnDefinition
    $colTag.Width = [System.Windows.GridLength]::new(58)
    $colName = New-Object System.Windows.Controls.ColumnDefinition
    $colName.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    [void]$grid.ColumnDefinitions.Add($colTag)
    [void]$grid.ColumnDefinitions.Add($colName)

    $tag = New-Object System.Windows.Controls.TextBlock
    $tag.Text = Get-StatusTag -Status 'PENDING'
    $tag.FontSize = 10
    $tag.FontWeight = [System.Windows.FontWeights]::SemiBold
    $tag.VerticalAlignment = 'Center'
    $tag.Foreground = Get-UiBrush 'dim'
    [void]$grid.Children.Add($tag)

    $label = New-Object System.Windows.Controls.TextBlock
    $label.Text = $Name
    $label.FontSize = 11.5
    $label.TextTrimming = 'CharacterEllipsis'
    $label.VerticalAlignment = 'Center'
    $label.Foreground = Get-UiBrush 'text'
    [System.Windows.Controls.Grid]::SetColumn($label, 1)
    [void]$grid.Children.Add($label)

    $border.Child = $grid
    [void]$Panel.Children.Add($border)
    return [pscustomobject]@{ Border = $border; Tag = $tag; Name = $label }
}

function Update-ExecutionRow {
    param([object]$Row, [string]$Status)
    $role = Get-StatusRole -Status $Status
    $Row.Tag.Text = Get-StatusTag -Status $Status
    $Row.Tag.Foreground = Get-UiBrush $role
    if ($Status -eq 'PENDING') {
        $Row.Border.Background = Get-UiBrush 'panelAlt'
        $Row.Name.Foreground = Get-UiBrush 'text'
    } elseif ($Status -eq 'RUNNING') {
        $Row.Border.Background = Get-UiBrush 'accentSoft'
        $Row.Border.BorderBrush = Get-UiBrush 'accent'
        $Row.Name.Foreground = Get-UiBrush 'accent'
    } else {
        $Row.Border.Background = Get-UiBrush 'panelAlt'
        $Row.Border.BorderBrush = Get-UiBrush 'border'
        $Row.Name.Foreground = Get-UiBrush 'text'
    }
}

function Set-ExecutionProgress {
    param([object]$State, [int]$Done, [int]$Total)
    $State.DoneCount = $Done
    if ($Total -le 0) {
        $State.Bar.Maximum = 1
        $State.Bar.Value = 0
        $State.Count.Text = ''
        return
    }
    $State.Bar.Maximum = $Total
    $State.Bar.Value = $Done
    $State.Count.Text = (T 'exec_progress_fmt' $Done $Total)
}

function Set-ExecutionFailure {
    param([object]$State, [string]$Message)
    $State.Running = $false
    $State.Progress.Visibility = 'Collapsed'
    $State.ListScroller.Visibility = 'Collapsed'
    $State.Results.Visibility = 'Visible'
    $State.Results.Children.Clear()
    $title = New-Object System.Windows.Controls.TextBlock
    $title.Text = T 'exec_error_title'
    $title.FontSize = 15
    $title.FontWeight = [System.Windows.FontWeights]::Bold
    $title.Margin = '0,0,0,8'
    $title.Foreground = Get-UiBrush 'danger'
    [void]$State.Results.Children.Add($title)
    $body = New-Object System.Windows.Controls.TextBlock
    $body.Text = $Message
    $body.FontSize = 12
    $body.TextWrapping = 'Wrap'
    $body.Foreground = Get-UiBrush 'text'
    [void]$State.Results.Children.Add($body)
    $State.Done.IsEnabled = $true
    $State.HeadSubtitle.Text = T 'exec_result_subtitle'
}

function Add-ExecutionResultLine {
    param([object]$Panel, [string]$Text, [string]$Role = 'text', [double]$Size = 12, [bool]$Bold = $false)
    $block = New-Object System.Windows.Controls.TextBlock
    $block.Text = $Text
    $block.FontSize = $Size
    $block.TextWrapping = 'Wrap'
    $block.Margin = '0,0,0,4'
    if ($Bold) { $block.FontWeight = [System.Windows.FontWeights]::SemiBold }
    $block.Foreground = Get-UiBrush $Role
    [void]$Panel.Children.Add($block)
    return $block
}

function Complete-Execution {
    param([object]$State, [object]$Message)

    $State.Running = $false
    $State.Progress.Visibility = 'Collapsed'
    $State.ListScroller.Visibility = 'Collapsed'
    $State.Results.Visibility = 'Visible'
    $State.Results.Children.Clear()
    $State.LogPath = [string]$Message.LogPath

    if ($script:State.DryRun) {
        $State.HeadTitle.Text = T 'exec_done_dry_title'
        $State.HeadTitle.Foreground = Get-UiBrush 'warning'
    } else {
        $State.HeadTitle.Text = T 'exec_done_title'
        $State.HeadTitle.Foreground = Get-UiBrush 'success'
    }
    $State.HeadSubtitle.Text = T 'exec_result_subtitle'

    [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_total_fmt' $Message.Total) -Role 'text' -Size 13 -Bold $true)
    [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_duration_fmt' $Message.Duration) -Role 'muted' -Size 11.5)

    $counts = New-Object System.Collections.Generic.List[string]
    if ($script:State.DryRun) {
        $counts.Add((T 'exec_dry_fmt' $Message.Dry))
    } else {
        $counts.Add((T 'exec_ok_fmt' $Message.Ok))
    }
    $counts.Add((T 'exec_skip_fmt' $Message.Skipped))
    $counts.Add((T 'exec_fail_fmt' $Message.Failed))
    $countRole = 'success'
    if ($Message.Failed -gt 0) { $countRole = 'danger' }
    [void](Add-ExecutionResultLine -Panel $State.Results -Text ($counts -join '   |   ') -Role $countRole -Size 12.5 -Bold $true)

    if (-not $script:State.DryRun -and $null -ne $Message.FreeBefore -and $null -ne $Message.FreeAfter) {
        $delta = [Math]::Round(($Message.FreeAfter - $Message.FreeBefore), 2)
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_free_fmt' $Message.FreeBefore $Message.FreeAfter $delta) -Role 'muted' -Size 11.5)
    } else {
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_free_na') -Role 'muted' -Size 11.5)
    }

    $spacer = New-Object System.Windows.Controls.Border
    $spacer.Height = 1
    $spacer.Margin = '0,8,0,10'
    $spacer.Background = Get-UiBrush 'border'
    [void]$State.Results.Children.Add($spacer)

    $failedNames = @($Message.FailedNames)
    if ($failedNames.Count -gt 0) {
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_failed_title') -Role 'danger' -Size 12 -Bold $true)
        $limit = [Math]::Min(6, $failedNames.Count)
        for ($i = 0; $i -lt $limit; $i++) {
            [void](Add-ExecutionResultLine -Panel $State.Results -Text ('  -  ' + $failedNames[$i]) -Role 'danger' -Size 11.5)
        }
        if ($failedNames.Count -gt $limit) {
            [void](Add-ExecutionResultLine -Panel $State.Results -Text ('  ' + (T 'exec_failed_more_fmt' ($failedNames.Count - $limit))) -Role 'muted' -Size 11)
        }
    } else {
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_no_failed') -Role 'success' -Size 11.5)
    }

    if ([string]::IsNullOrWhiteSpace($State.LogPath)) {
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_log_unavailable') -Role 'muted' -Size 11)
        $State.OpenLog.Visibility = 'Collapsed'
    } else {
        $logDirectory = Split-Path -Parent $State.LogPath
        $logFile = Split-Path -Leaf $State.LogPath
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_log_fmt' $logDirectory) -Role 'muted' -Size 11)
        [void](Add-ExecutionResultLine -Panel $State.Results -Text (T 'exec_log_file_fmt' $logFile) -Role 'muted' -Size 11)
        $State.OpenLog.Visibility = 'Visible'
    }

    $State.Done.IsEnabled = $true
    $State.Done.Focus() | Out-Null
}

function Invoke-ExecutionDialog {
    param([object[]]$SelectedOptions, [object[]]$Folders)

    $state = New-ExecutionWindow
    $script:ExecState = $state
    $script:ExecRows = @()
    $script:ExecFailures = New-Object System.Collections.Generic.List[object]

    foreach ($option in $SelectedOptions) {
        $row = New-ExecutionTaskRow -Panel $state.ListPanel -Index $script:ExecRows.Count -Name (Get-OptionName -Option $option)
        $script:ExecRows += $row
    }
    foreach ($folder in $Folders) {
        $row = New-ExecutionTaskRow -Panel $state.ListPanel -Index $script:ExecRows.Count -Name (T 'folder_task_fmt' $folder)
        $script:ExecRows += $row
    }
    Set-ExecutionProgress -State $state -Done 0 -Total $script:ExecRows.Count
    $state.Current.Text = T 'exec_starting'

    $queue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    $script:ExecOptionIds = @($SelectedOptions | ForEach-Object { $_.Id })
    $script:ExecFolders = @($Folders)
    $config = Get-EngineConfig -Queue $queue -OptionIds $script:ExecOptionIds -Folders $script:ExecFolders

    $script:ExecJob = $null
    $phase = 'restore'
    $restore = $null

    if ($script:State.RestorePoint -and -not $script:State.DryRun) {
        $state.HeadTitle.Text = T 'exec_restore_title'
        $state.HeadSubtitle.Text = T 'exec_restore_wait'
        $script:ExecJob = New-EngineJob -Code $script:RestoreJobCode -Config $config
    } else {
        $phase = 'tasks'
        $state.HeadTitle.Text = T 'exec_title'
        $state.HeadSubtitle.Text = T 'exec_wait'
        $script:ExecJob = New-EngineJob -Code $script:TaskJobCode -Config $config
    }

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(120)
    $script:ExecTimer = $timer

    $timer.Add_Tick({
        $state = $script:ExecState
        $job = $script:ExecJob
        $queue = $state.Queue

        $messages = New-Object System.Collections.Generic.List[object]
        $item = $null
        while ($queue.TryDequeue([ref]$item)) {
            $messages.Add($item)
            $item = $null
        }

        foreach ($message in $messages) {
            switch ($message.Kind) {
                'restore' {
                    if ($message.Ok) {
                        $state.HeadTitle.Text = T 'exec_title'
                        $state.HeadSubtitle.Text = T 'exec_wait'
                        $state.Current.Text = T 'exec_starting'
                    } else {
                        $continueRun = Show-UiConfirm -Title (T 'exec_restore_fail') `
                            -Message ($message.Message + "`n`n" + (T 'exec_restore_continue')) `
                            -AckText (T 'exec_restore_cont_ack') -Danger $true -Owner $state.Window
                        if (-not $continueRun) {
                            $script:ExecAborted = $true
                        } else {
                            $state.HeadTitle.Text = T 'exec_title'
                            $state.HeadSubtitle.Text = T 'exec_wait'
                        }
                    }
                }
                'tasks' {
                    if ($message.Total -gt 0) {
                        Set-ExecutionProgress -State $state -Done 0 -Total $message.Total
                    }
                }
                'task-start' {
                    $index = [int]$message.Index
                    if ($index -ge 0 -and $index -lt $script:ExecRows.Count) {
                        Update-ExecutionRow -Row $script:ExecRows[$index] -Status 'RUNNING'
                        $state.Current.Text = (T 'exec_task_current_fmt' $script:ExecRows[$index].Name.Text)
                        $state.ListScroller.ScrollToEnd()
                    }
                }
                'task-result' {
                    $index = [int]$message.Index
                    if ($index -ge 0 -and $index -lt $script:ExecRows.Count) {
                        Update-ExecutionRow -Row $script:ExecRows[$index] -Status ([string]$message.Status)
                    }
                    Set-ExecutionProgress -State $state -Done ([int]$message.Done) -Total ([int]$message.Total)
                }
                'finished' {
                    Complete-Execution -State $state -Message $message
                }
                'fatal' {
                    Set-ExecutionFailure -State $state -Message ([string]$message.Message)
                }
            }
        }

        if ($null -ne $job -and $job.Handle.IsCompleted) {
            try { $job.PowerShell.EndInvoke($job.Handle) | Out-Null } catch { }
            Close-EngineJob -Job $job
            $script:ExecJob = $null
            if ($state.Phase -eq 'restore') {
                if (-not $script:ExecAborted) {
                    $state.Phase = 'tasks'
                    $state.HeadTitle.Text = T 'exec_title'
                    $state.HeadSubtitle.Text = T 'exec_wait'
                    $script:ExecJob = New-EngineJob -Code $script:TaskJobCode -Config (Get-EngineConfig -Queue $queue -OptionIds $script:ExecOptionIds -Folders $script:ExecFolders)
                } else {
                    $state.Running = $false
                    $state.Done.IsEnabled = $true
                    $state.HeadSubtitle.Text = T 'exec_restore_failed_stop'
                    $state.HeadSubtitle.Foreground = Get-UiBrush 'warning'
                    $state.Progress.Visibility = 'Collapsed'
                }
            }
        }

        if (-not $state.Running -and $null -eq $script:ExecJob) {
            $script:ExecTimer.Stop()
        }
    })

    $state | Add-Member -NotePropertyName Queue -NotePropertyValue $queue
    $state | Add-Member -NotePropertyName Phase -NotePropertyValue $phase
    $script:ExecAborted = $false

    $state.Done.Add_Click({
        $state = $script:ExecState
        if ($state.Running) { return }
        if ($null -ne $script:ExecTimer) { $script:ExecTimer.Stop() }
        $state.Window.Close()
    })
    $state.OpenLog.Add_Click({
        $state = $script:ExecState
        if ([string]::IsNullOrWhiteSpace($state.LogPath)) { return }
        Open-LogFolder -Path $state.LogPath
    })
    $state.Window.Add_Closing({
        param($sender, $eventArgs)
        $state = $script:ExecState
        if ($state.Running) {
            $eventArgs.Cancel = $true
            Set-UiToast -Text (T 'exec_close_wait') -Role 'warning'
            return
        }
        if ($null -ne $script:ExecTimer) { $script:ExecTimer.Stop() }
        if ($null -ne $script:ExecJob) {
            Close-EngineJob -Job $script:ExecJob
            $script:ExecJob = $null
        }
    })

    $timer.Start()
    [void]$state.Window.ShowDialog()
    $timer.Stop()
    if ($null -ne $script:ExecJob) {
        Close-EngineJob -Job $script:ExecJob
        $script:ExecJob = $null
    }
    $script:ExecState = $null
    $script:ExecRows = @()
    $script:ExecTimer = $null
}

# ============================================================================
# APPLICATION BOOTSTRAP & ENTRY POINT
# ============================================================================

$script:AppVersion = 'v3.0'
$script:IsAdmin = $false
$script:Theme = $null
$script:PaletteCache = $null
$script:ThemeEngineReady = $false
$script:LogFilePath = $null

function Initialize-CleanerApp {
    $script:IsAdmin = Test-IsAdministrator
    Load-Preferences

    $script:State = New-CleanerState
    $script:State.Catalog = @(Get-CleanerCatalog)

    $allOptions = New-Object System.Collections.Generic.List[object]
    $ids = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($category in $script:State.Catalog) {
        foreach ($option in $category.Options) {
            if (-not $ids.Add($option.Id)) {
                throw (T 'catalog_duplicate_fmt' $option.Id)
            }
            $allOptions.Add($option)
        }
    }
    $script:State.AllOptions = $allOptions.ToArray()
    if ($script:State.AllOptions.Count -ne 52) {
        throw (T 'catalog_error_fmt' $script:State.AllOptions.Count)
    }
}

function Initialize-MainWindow {
    Set-AppTheme
    $window = [System.Windows.Markup.XamlReader]::Parse($script:MainXaml)
    $script:MainWindow = $window
    Attach-UiTheme -Window $window
    $window.Background = Get-UiBrush 'bg'
    $window.Icon = $null
    return $window
}

function Show-AppStartupError {
    param([string]$Message)
    try {
        [void][System.Windows.MessageBox]::Show(
            $Message,
            (T 'app_start_error_title'),
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Error)
    } catch {
        Write-Error $Message
    }
}

function Invoke-JunkCleaner {
    try {
        Initialize-CleanerApp
        $window = Initialize-MainWindow
        $script:WpfApp = New-Object System.Windows.Application
        $script:WpfApp.ShutdownMode = 'OnMainWindowClose'
        $script:WpfApp.MainWindow = $window
        $script:WpfApp.Add_DispatcherUnhandledException({
            param($sender, $eventArgs)
            $eventArgs.Handled = $true
            Show-AppStartupError -Message ((T 'app_crashed_message') + "`n`n" + $eventArgs.Exception.Message)
        })

        Initialize-Ui
        Update-UiAll
        $script:UiState.View = 'all'
        Update-SidebarState

        [void]$script:WpfApp.Run($window)
    } catch {
        Show-AppStartupError -Message ((T 'app_crashed_message') + "`n`n" + $_.Exception.Message)
        throw
    }
}

if (-not $script:LibraryMode) {
    Invoke-JunkCleaner
}

