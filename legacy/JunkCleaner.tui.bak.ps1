#Requires -Version 5.1
<#
.SYNOPSIS
    Windows Junk Cleaner - TUI Edition (Windows 10/11+).

.DESCRIPTION
    Pembersih cache, log, shader, dan sampah sementara Windows dengan antarmuka
    full-screen berbasis keyboard. Seluruh logika berjalan native di PowerShell;
    tidak ada file .BAT atau file pendamping.

    Default aman:
      - Mode DRY-RUN aktif (tidak menghapus apa pun).
      - System Restore Point aktif saat mode aktif.
      - Opsi berisiko memerlukan konfirmasi LANJUT.
      - Folder kustom divalidasi dan junction/symlink ditolak.

    Navigasi: panah atas/bawah, Enter pilih, Esc kembali, Space toggle, Q keluar.
    Tema dan bahasa disimpan di HKCU:\Software\JunkCleaner.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\JunkCleaner.ps1

.NOTES
    Jalankan dari konsol interaktif. Untuk tugas sistem, jalankan sebagai
    Administrator (tersedia opsi elevasi UAC dari layar sesi).
#>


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
        Console = @{
            bg = 'Black'; panel = 'Black'; border = 'DarkGray'; accent = 'Yellow'
            text = 'Gray'; muted = 'DarkGray'; dim = 'DarkGray'; title = 'White'
            success = 'Green'; warning = 'Yellow'; danger = 'Red'
            selFg = 'Black'; selBg = 'DarkYellow'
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
        Console = @{
            bg = 'Black'; panel = 'Black'; border = 'DarkBlue'; accent = 'Cyan'
            text = 'Gray'; muted = 'DarkGray'; dim = 'DarkGray'; title = 'White'
            success = 'Green'; warning = 'Yellow'; danger = 'Red'
            selFg = 'White'; selBg = 'DarkBlue'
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
        Console = @{
            bg = 'DarkGray'; panel = 'Black'; border = 'Gray'; accent = 'Cyan'
            text = 'White'; muted = 'Gray'; dim = 'DarkGray'; title = 'White'
            success = 'Green'; warning = 'Yellow'; danger = 'Red'
            selFg = 'Black'; selBg = 'Cyan'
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
        Console = @{
            bg = 'Black'; panel = 'Black'; border = 'DarkGreen'; accent = 'Green'
            text = 'Gray'; muted = 'DarkGreen'; dim = 'DarkGreen'; title = 'White'
            success = 'Green'; warning = 'Yellow'; danger = 'Red'
            selFg = 'Black'; selBg = 'Green'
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
        Console = @{
            bg = 'White'; panel = 'White'; border = 'Gray'; accent = 'DarkYellow'
            text = 'Black'; muted = 'DarkGray'; dim = 'Gray'; title = 'Black'
            success = 'DarkGreen'; warning = 'DarkYellow'; danger = 'DarkRed'
            selFg = 'Black'; selBg = 'Yellow'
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

function Get-ThemeConsoleColor {
    param([string]$Role)
    $theme = $script:Theme
    if ($null -eq $theme) { $theme = $script:Themes[0] }
    $name = $theme.Console[$Role]
    if ($null -eq $name) { $name = 'Gray' }
    return [ConsoleColor]$name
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

function Test-AnsiSupport {
    try {
        if ([Console]::IsOutputRedirected) { return $false }
        if ($null -ne $Host.UI.PSObject.Properties['SupportsVirtualTerminal']) {
            return [bool]$Host.UI.SupportsVirtualTerminal
        }
    } catch {
        return $false
    }
    return $false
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
        Checkpoint-Computer -Description 'JunkCleaner TUI' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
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

# ============================================================================
# TUI CORE: CONSOLE, FRAME, INPUT
# ============================================================================

$script:UseAnsi = $false
$script:RenderEnabled = $true
$script:TestMode = $false
$script:TestSize = $null
$script:TestKeys = New-Object 'System.Collections.Generic.Queue[object]'
$script:CurrentLines = @()
$script:LastFrameKeys = @{}
$script:LastSize = $null
$script:ToastText = ''
$script:ToastKind = 'muted'

function Initialize-TuiConsole {
    if ($script:TestMode) { return }
    $script:UseAnsi = Test-AnsiSupport
    try {
        $script:OriginalForeground = [Console]::ForegroundColor
        $script:OriginalBackground = [Console]::BackgroundColor
    } catch {
        $script:OriginalForeground = [ConsoleColor]::Gray
        $script:OriginalBackground = [ConsoleColor]::Black
    }
    try { [Console]::TreatControlCAsInput = $true } catch { }
    try { [Console]::CursorVisible = $false } catch { }
    Clear-TuiScreen
}

function Restore-TuiConsole {
    if ($script:TestMode) { return }
    try { [Console]::CursorVisible = $true } catch { }
    try { [Console]::TreatControlCAsInput = $false } catch { }
    try {
        [Console]::ForegroundColor = $script:OriginalForeground
        [Console]::BackgroundColor = $script:OriginalBackground
    } catch { }
    if ($script:UseAnsi) {
        try { [Console]::Write(([char]27) + '[0m' + ([char]27) + '[?7h') } catch { }
    }
    try { [Console]::Clear() } catch { }
}

$script:ThemeRgbCache = @{}

function Get-TuiSize {
    if ($null -ne $script:TestSize) { return $script:TestSize }
    $width = 80
    $height = 24
    try {
        $width = [Console]::WindowWidth
        $height = [Console]::WindowHeight
    } catch { }
    if ($width -lt 1) { $width = 80 }
    if ($height -lt 1) { $height = 24 }
    return [pscustomobject]@{ Width = $width; Height = $height }
}

function Get-TuiContentWidth {
    $size = Get-TuiSize
    $width = $size.Width - 4
    if ($width -lt 20) { $width = 20 }
    return $width
}

function Test-TuiTooSmall {
    $size = Get-TuiSize
    return (($size.Width -lt 60) -or ($size.Height -lt 20))
}

function New-TuiSegment {
    param(
        [string]$Text = '',
        [string]$Fg = 'text',
        [string]$Bg = '',
        [bool]$Bold = $false
    )
    return [pscustomobject]@{ Text = $Text; Fg = $Fg; Bg = $Bg; Bold = $Bold }
}

function New-TuiLine {
    param([object[]]$Segments)
    $list = New-Object System.Collections.Generic.List[object]
    if ($null -ne $Segments) {
        foreach ($segment in $Segments) {
            if ($null -eq $segment) { continue }
            if ($segment -is [string]) {
                $list.Add((New-TuiSegment -Text $segment))
            } else {
                $list.Add($segment)
            }
        }
    }
    return [pscustomobject]@{ Segments = $list.ToArray() }
}

function New-TuiTextLine {
    param(
        [string]$Text = '',
        [string]$Fg = 'text',
        [string]$Bg = '',
        [bool]$Bold = $false
    )
    return New-TuiLine @((New-TuiSegment -Text $Text -Fg $Fg -Bg $Bg -Bold $Bold))
}

function Get-TuiLineLength {
    param([object]$Line)
    $total = 0
    if ($null -eq $Line) { return 0 }
    foreach ($segment in @($Line.Segments)) {
        $total += ([string]$segment.Text).Length
    }
    return $total
}

function Copy-TuiSegment {
    param([object]$Segment, [string]$Text = $null)
    $newText = $Segment.Text
    if ($null -ne $Text) { $newText = $Text }
    return [pscustomobject]@{ Text = $newText; Fg = $Segment.Fg; Bg = $Segment.Bg; Bold = $Segment.Bold }
}

function Limit-TuiSegments {
    param([object[]]$Segments, [int]$Width)
    $result = New-Object System.Collections.Generic.List[object]
    if ($Width -le 0) { return $result.ToArray() }
    $remaining = $Width
    foreach ($segment in @($Segments)) {
        if ($null -eq $segment) { continue }
        if ($remaining -le 0) { break }
        $text = [string]$segment.Text
        if ($text.Length -le $remaining) {
            $result.Add($segment)
            $remaining -= $text.Length
            continue
        }
        if ($remaining -ge 4) {
            $result.Add((Copy-TuiSegment -Segment $segment -Text ($text.Substring(0, $remaining - 3) + '...')))
        } else {
            $result.Add((Copy-TuiSegment -Segment $segment -Text ($text.Substring(0, $remaining))))
        }
        $remaining = 0
    }
    return $result.ToArray()
}

function Pad-TuiSegments {
    param([object[]]$Segments, [int]$Width, [string]$PadRole = 'bg')
    $result = New-Object System.Collections.Generic.List[object]
    $used = 0
    foreach ($segment in @($Segments)) {
        if ($null -eq $segment) { continue }
        $result.Add($segment)
        $used += ([string]$segment.Text).Length
    }
    if ($used -lt $Width) {
        $result.Add((New-TuiSegment -Text (' ' * ($Width - $used)) -Fg $PadRole -Bg $PadRole))
    }
    return $result.ToArray()
}

function Compose-TuiAnsiRow {
    param([object[]]$Segments, [int]$Width)
    $esc = [char]27
    $limited = @(Limit-TuiSegments -Segments $Segments -Width $Width)
    $padded = @(Pad-TuiSegments -Segments $limited -Width $Width -PadRole 'bg')
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append($esc)
    [void]$sb.Append('[0m')
    foreach ($segment in $padded) {
        $codes = New-Object System.Collections.Generic.List[string]
        $fg = [string]$segment.Fg
        $bg = [string]$segment.Bg
        if ([string]::IsNullOrWhiteSpace($fg)) { $fg = 'text' }
        if ([string]::IsNullOrWhiteSpace($bg)) { $bg = 'bg' }
        $fgRgb = Get-ThemeRgbParts -Role $fg
        $bgRgb = Get-ThemeRgbParts -Role $bg
        $codes.Add(('38;2;{0};{1};{2}' -f $fgRgb.R, $fgRgb.G, $fgRgb.B))
        $codes.Add(('48;2;{0};{1};{2}' -f $bgRgb.R, $bgRgb.G, $bgRgb.B))
        if ($segment.Bold) { $codes.Add('1') }
        [void]$sb.Append($esc)
        [void]$sb.Append('[')
        [void]$sb.Append($codes -join ';')
        [void]$sb.Append('m')
        [void]$sb.Append([string]$segment.Text)
    }
    [void]$sb.Append($esc)
    [void]$sb.Append('[0m')
    return $sb.ToString()
}

function Compose-TuiRowKey {
    param([object[]]$Segments)
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($segment in @($Segments)) {
        if ($null -eq $segment) { continue }
        $parts.Add(('{0}|{1}|{2}|{3}' -f $segment.Fg, $segment.Bg, [bool]$segment.Bold, [string]$segment.Text))
    }
    return ($parts -join ([char]31))
}

function Clear-TuiScreen {
    $script:LastFrameKeys = @{}
    $script:LastSize = $null
    if (-not $script:RenderEnabled) { return }
    if ($script:UseAnsi) {
        $esc = [char]27
        $bgRgb = Get-ThemeRgbParts -Role 'bg'
        $text = $esc + '[0m' + $esc + '[48;2;' + $bgRgb.R + ';' + $bgRgb.G + ';' + $bgRgb.B + 'm' + $esc + '[2J' + $esc + '[H' + $esc + '[0m'
        try { [Console]::Write($text) } catch { }
        try { [Console]::Write($esc + '[?7l') } catch { }
    } else {
        try {
            [Console]::BackgroundColor = Get-ThemeConsoleColor -Role 'bg'
            [Console]::ForegroundColor = Get-ThemeConsoleColor -Role 'text'
            [Console]::Clear()
        } catch { }
    }
}

function New-TuiTooSmallLines {
    param([int]$Width, [int]$Height)
    $list = New-Object System.Collections.Generic.List[object]
    $title = T 'too_small_title'
    $message = T 'too_small_message'
    $hint = T 'hint_resize'
    $maxLength = [Math]::Max(10, $Width - 4)
    $wrapped = New-Object System.Collections.Generic.List[string]
    $current = ''
    foreach ($word in ($message -split ' ')) {
        $candidate = $word
        if ($current.Length -gt 0) { $candidate = $current + ' ' + $word }
        if ($candidate.Length -gt $maxLength -and $current.Length -gt 0) {
            $wrapped.Add($current)
            $current = $word
        } else {
            $current = $candidate
        }
    }
    if ($current.Length -gt 0) { $wrapped.Add($current) }
    $contentLines = 2 + $wrapped.Count + 2
    $topPadding = [Math]::Max(1, [int](($Height - $contentLines) / 2))
    for ($i = 0; $i -lt $topPadding; $i++) {
        $list.Add((New-TuiTextLine -Text ''))
    }
    if ($Width -ge ($title.Length + 2)) {
        $left = [int](($Width - $title.Length) / 2)
        $list.Add((New-TuiTextLine -Text ((' ' * $left) + $title) -Fg 'danger' -Bold $true))
    } else {
        $list.Add((New-TuiTextLine -Text $title -Fg 'danger' -Bold $true))
    }
    $list.Add((New-TuiTextLine -Text ''))
    foreach ($line in $wrapped) {
        if ($Width -ge ($line.Length + 4)) {
            $left = [int](($Width - $line.Length) / 2)
            $list.Add((New-TuiTextLine -Text ((' ' * $left) + $line) -Fg 'text'))
        } else {
            $list.Add((New-TuiTextLine -Text $line -Fg 'text'))
        }
    }
    $list.Add((New-TuiTextLine -Text ''))
    if ($Width -ge ($hint.Length + 4)) {
        $left = [int](($Width - $hint.Length) / 2)
        $list.Add((New-TuiTextLine -Text ((' ' * $left) + $hint) -Fg 'muted'))
    } else {
        $list.Add((New-TuiTextLine -Text $hint -Fg 'muted'))
    }
    return $list.ToArray()
}

function Write-TuiFrame {
    param([object[]]$Lines, [switch]$Force)
    $script:CurrentLines = @($Lines)
    if (-not $script:RenderEnabled) { return }
    $size = Get-TuiSize
    if ($null -eq $script:LastSize -or $script:LastSize.Width -ne $size.Width -or $script:LastSize.Height -ne $size.Height) {
        Clear-TuiScreen
        $script:LastSize = $size
        $Force = $true
    }
    $renderLines = $script:CurrentLines
    if (Test-TuiTooSmall) {
        $renderLines = @(New-TuiTooSmallLines -Width $size.Width -Height $size.Height)
        $Force = $true
    }
    if ($script:UseAnsi) {
        $esc = [char]27
        $sb = New-Object System.Text.StringBuilder
        for ($row = 0; $row -lt $size.Height; $row++) {
            $segments = @()
            if ($row -lt $renderLines.Count -and $null -ne $renderLines[$row]) {
                $segments = @($renderLines[$row].Segments)
            }
            $width = $size.Width
            $key = Compose-TuiRowKey -Segments $segments
            if (-not $Force -and $script:LastFrameKeys.ContainsKey($row) -and $script:LastFrameKeys[$row] -eq $key) { continue }
            $script:LastFrameKeys[$row] = $key
            [void]$sb.Append($esc)
            [void]$sb.Append('[')
            [void]$sb.Append(($row + 1))
            [void]$sb.Append(';1H')
            [void]$sb.Append((Compose-TuiAnsiRow -Segments $segments -Width $width))
        }
        if ($sb.Length -gt 0) {
            try { [Console]::Write($sb.ToString()) } catch { }
        }
        try { [Console]::SetCursorPosition(0, [Math]::Max(0, $size.Height - 1)) } catch { }
    } else {
        for ($row = 0; $row -lt $size.Height; $row++) {
            $segments = @()
            if ($row -lt $renderLines.Count -and $null -ne $renderLines[$row]) {
                $segments = @($renderLines[$row].Segments)
            }
            $width = $size.Width
            if ($row -eq ($size.Height - 1) -and $width -gt 1) { $width = $width - 1 }
            $limited = @(Limit-TuiSegments -Segments $segments -Width $width)
            $padded = @(Pad-TuiSegments -Segments $limited -Width $width -PadRole 'bg')
            try {
                [Console]::SetCursorPosition(0, $row)
                foreach ($segment in $padded) {
                    $fg = [string]$segment.Fg
                    $bg = [string]$segment.Bg
                    if ([string]::IsNullOrWhiteSpace($fg)) { $fg = 'text' }
                    if ([string]::IsNullOrWhiteSpace($bg)) { $bg = 'bg' }
                    [Console]::ForegroundColor = Get-ThemeConsoleColor -Role $fg
                    [Console]::BackgroundColor = Get-ThemeConsoleColor -Role $bg
                    [Console]::Write([string]$segment.Text)
                }
            } catch { }
        }
        try {
            [Console]::ForegroundColor = Get-ThemeConsoleColor -Role 'text'
            [Console]::BackgroundColor = Get-ThemeConsoleColor -Role 'bg'
            [Console]::SetCursorPosition(0, [Math]::Max(0, $size.Height - 1))
        } catch { }
    }
}

# ============================================================================
# INPUT
# ============================================================================

function Read-TuiKey {
    Clear-TuiToast
    if ($script:TestKeys.Count -gt 0) {
        return Convert-TuiTestKey -Raw ($script:TestKeys.Dequeue())
    }
    if ($script:TestMode) {
        return [pscustomobject]@{ Name = 'Escape'; Text = '' }
    }
    while (Test-TuiTooSmall) {
        Write-TuiFrame -Lines $script:CurrentLines -Force
        try {
            $resizeKey = [Console]::ReadKey($true)
            if ([int]$resizeKey.KeyChar -eq 3 -or $resizeKey.Key -eq 'Escape' -or $resizeKey.KeyChar -eq 'q') {
                return [pscustomobject]@{ Name = 'CtrlC'; Text = '' }
            }
        } catch {
            return [pscustomobject]@{ Name = 'Escape'; Text = '' }
        }
    }
    try {
        $key = [Console]::ReadKey($true)
    } catch {
        return [pscustomobject]@{ Name = 'Escape'; Text = '' }
    }
    if ([int]$key.KeyChar -eq 3) {
        return [pscustomobject]@{ Name = 'CtrlC'; Text = '' }
    }
    switch ($key.Key) {
        'UpArrow' { return [pscustomobject]@{ Name = 'Up'; Text = '' } }
        'DownArrow' { return [pscustomobject]@{ Name = 'Down'; Text = '' } }
        'LeftArrow' { return [pscustomobject]@{ Name = 'Left'; Text = '' } }
        'RightArrow' { return [pscustomobject]@{ Name = 'Right'; Text = '' } }
        'Enter' { return [pscustomobject]@{ Name = 'Enter'; Text = '' } }
        'Escape' { return [pscustomobject]@{ Name = 'Escape'; Text = '' } }
        'Spacebar' { return [pscustomobject]@{ Name = 'Char'; Text = ' ' } }
        'Backspace' { return [pscustomobject]@{ Name = 'Backspace'; Text = '' } }
        'Tab' { return [pscustomobject]@{ Name = 'Tab'; Text = '' } }
        'Home' { return [pscustomobject]@{ Name = 'Home'; Text = '' } }
        'End' { return [pscustomobject]@{ Name = 'End'; Text = '' } }
        'PageUp' { return [pscustomobject]@{ Name = 'PageUp'; Text = '' } }
        'PageDown' { return [pscustomobject]@{ Name = 'PageDown'; Text = '' } }
    }
    if ([char]::IsControl($key.KeyChar)) {
        return [pscustomobject]@{ Name = 'Unknown'; Text = '' }
    }
    return [pscustomobject]@{ Name = 'Char'; Text = [string]$key.KeyChar }
}

function Convert-TuiTestKey {
    param([object]$Raw)
    if ($null -eq $Raw) { return [pscustomobject]@{ Name = 'Escape'; Text = '' } }
    if ($Raw -is [string]) {
        if ($Raw.Length -eq 1) { return [pscustomobject]@{ Name = 'Char'; Text = $Raw } }
        switch ($Raw) {
            'Up' { return [pscustomobject]@{ Name = 'Up'; Text = '' } }
            'Down' { return [pscustomobject]@{ Name = 'Down'; Text = '' } }
            'Left' { return [pscustomobject]@{ Name = 'Left'; Text = '' } }
            'Right' { return [pscustomobject]@{ Name = 'Right'; Text = '' } }
            'Enter' { return [pscustomobject]@{ Name = 'Enter'; Text = '' } }
            'Esc' { return [pscustomobject]@{ Name = 'Escape'; Text = '' } }
            'Escape' { return [pscustomobject]@{ Name = 'Escape'; Text = '' } }
            'Space' { return [pscustomobject]@{ Name = 'Char'; Text = ' ' } }
            'Backspace' { return [pscustomobject]@{ Name = 'Backspace'; Text = '' } }
            'Tab' { return [pscustomobject]@{ Name = 'Tab'; Text = '' } }
            'Home' { return [pscustomobject]@{ Name = 'Home'; Text = '' } }
            'End' { return [pscustomobject]@{ Name = 'End'; Text = '' } }
            'PageUp' { return [pscustomobject]@{ Name = 'PageUp'; Text = '' } }
            'PageDown' { return [pscustomobject]@{ Name = 'PageDown'; Text = '' } }
            'CtrlC' { return [pscustomobject]@{ Name = 'CtrlC'; Text = '' } }
        }
        if ($Raw.StartsWith('Char:')) {
            return [pscustomobject]@{ Name = 'Char'; Text = $Raw.Substring(5) }
        }
        return [pscustomobject]@{ Name = 'Char'; Text = $Raw }
    }
    return $Raw
}

# ============================================================================
# FRAME BUILDING
# ============================================================================

function New-TuiBorderLine {
    param([int]$Width, [string]$Role = 'border')
    $text = '+' + ('-' * [Math]::Max(0, $Width - 2)) + '+'
    return New-TuiLine @((New-TuiSegment -Text $text -Fg $Role -Bg 'bg'))
}

function New-TuiBoxedLine {
    param([object[]]$Segments, [int]$Width, [string]$BorderRole = 'border')
    $innerWidth = [Math]::Max(1, $Width - 4)
    $inner = @(Limit-TuiSegments -Segments $Segments -Width $innerWidth)
    $inner = @(Pad-TuiSegments -Segments $inner -Width $innerWidth -PadRole 'bg')
    $list = New-Object System.Collections.Generic.List[object]
    $list.Add((New-TuiSegment -Text '+' -Fg $BorderRole -Bg 'bg'))
    $list.Add((New-TuiSegment -Text ' ' -Fg 'text' -Bg 'bg'))
    foreach ($segment in $inner) { $list.Add($segment) }
    $list.Add((New-TuiSegment -Text ' ' -Fg 'text' -Bg 'bg'))
    $list.Add((New-TuiSegment -Text '+' -Fg $BorderRole -Bg 'bg'))
    return [pscustomobject]@{ Segments = $list.ToArray() }
}

function New-TuiMenuLine {
    param(
        [string]$Label,
        [string]$Desc = '',
        [bool]$Selected = $false,
        [int]$Width = 60,
        [string]$LabelRole = 'text',
        [string]$Badge = '',
        [string]$BadgeRole = 'danger',
        [string]$Right = ''
    )
    $bg = 'bg'
    if ($Selected) { $bg = 'selBg' }
    $labelFg = $LabelRole
    $descFg = 'muted'
    $prefixFg = 'dim'
    if ($Selected) {
        $labelFg = 'selFg'
        $descFg = 'selFg'
        $prefixFg = 'accent'
    }
    $segments = New-Object System.Collections.Generic.List[object]
    $prefix = '  '
    if ($Selected) { $prefix = '> ' }
    $segments.Add((New-TuiSegment -Text $prefix -Fg $prefixFg -Bg $bg -Bold $Selected))
    $segments.Add((New-TuiSegment -Text $Label -Fg $labelFg -Bg $bg -Bold $Selected))
    if (-not [string]::IsNullOrWhiteSpace($Badge)) {
        $segments.Add((New-TuiSegment -Text (' [' + $Badge + ']') -Fg $BadgeRole -Bg $bg))
    }
    $left = ''
    foreach ($segment in $segments) { $left += [string]$segment.Text }
    if (-not [string]::IsNullOrWhiteSpace($Desc)) {
        $reserve = 0
        if (-not [string]::IsNullOrWhiteSpace($Right)) { $reserve = $Right.Length + 2 }
        $room = $Width - $left.Length - 2 - $reserve
        if ($room -ge 6) {
            $descText = $Desc
            if ($descText.Length -gt $room) { $descText = $descText.Substring(0, [Math]::Max(0, $room - 3)) + '...' }
            $segments.Add((New-TuiSegment -Text ('  ' + $descText) -Fg $descFg -Bg $bg))
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($Right)) {
        $left = ''
        foreach ($segment in $segments) { $left += [string]$segment.Text }
        $gap = $Width - $left.Length - $Right.Length - 1
        if ($gap -ge 2) {
            $segments.Add((New-TuiSegment -Text (' ' * $gap) -Fg $descFg -Bg $bg))
            $segments.Add((New-TuiSegment -Text $Right -Fg $descFg -Bg $bg))
        }
    }
    $limited = @(Limit-TuiSegments -Segments $segments.ToArray() -Width $Width)
    $padded = @(Pad-TuiSegments -Segments $limited -Width $Width -PadRole $bg)
    return [pscustomobject]@{ Segments = $padded }
}

function New-TuiCheckLine {
    param(
        [object]$Option,
        [bool]$Checked,
        [bool]$Highlighted,
        [int]$Width
    )
    $bg = 'bg'
    if ($Highlighted) { $bg = 'selBg' }
    $nameFg = 'text'
    $subFg = 'muted'
    $prefixFg = 'dim'
    if ($Highlighted) {
        $nameFg = 'selFg'
        $subFg = 'selFg'
        $prefixFg = 'accent'
    }
    $prefix = '  '
    if ($Highlighted) { $prefix = '> ' }
    $mark = '[ ]'
    $markFg = 'dim'
    if ($Checked) { $mark = '[x]'; $markFg = 'success' }
    $safetyFg = 'danger'
    if ($Option.Safety -eq 'Sangat Aman') { $safetyFg = 'success' }
    elseif ($Option.Safety -eq 'Aman') { $safetyFg = 'accent' }
    if ($Highlighted) { $safetyFg = 'selFg' }
    $safety = Get-SafetyText -Safety $Option.Safety
    $segments = New-Object System.Collections.Generic.List[object]
    $segments.Add((New-TuiSegment -Text $prefix -Fg $prefixFg -Bg $bg -Bold $Highlighted))
    $segments.Add((New-TuiSegment -Text ($mark + ' ') -Fg $markFg -Bg $bg))
    $segments.Add((New-TuiSegment -Text (Get-OptionName -Option $Option) -Fg $nameFg -Bg $bg -Bold $Highlighted))
    $segments.Add((New-TuiSegment -Text ('  [' + $safety + ']') -Fg $safetyFg -Bg $bg))
    $limited = @(Limit-TuiSegments -Segments $segments.ToArray() -Width $Width)
    $padded = @(Pad-TuiSegments -Segments $limited -Width $Width -PadRole $bg)
    return [pscustomobject]@{ Segments = $padded }
}

function New-TuiHintLine {
    param([object[]]$Pairs, [int]$Width)
    $segments = New-Object System.Collections.Generic.List[object]
    $segments.Add((New-TuiSegment -Text '  ' -Fg 'muted' -Bg 'bg'))
    $first = $true
    foreach ($pair in @($Pairs)) {
        if ($null -eq $pair) { continue }
        if (-not $first) { $segments.Add((New-TuiSegment -Text '   ' -Fg 'muted' -Bg 'bg')) }
        $first = $false
        $segments.Add((New-TuiSegment -Text ([string]$pair[0]) -Fg 'accent' -Bg 'bg' -Bold $true))
        $segments.Add((New-TuiSegment -Text (' ' + [string]$pair[1]) -Fg 'muted' -Bg 'bg'))
    }
    $limited = @(Limit-TuiSegments -Segments $segments.ToArray() -Width $Width)
    $padded = @(Pad-TuiSegments -Segments $limited -Width $Width -PadRole 'bg')
    return [pscustomobject]@{ Segments = $padded }
}

function New-TuiToastLine {
    param([int]$Width)
    if ([string]::IsNullOrWhiteSpace($script:ToastText)) {
        return New-TuiTextLine -Text (' ' * $Width) -Fg 'bg' -Bg 'bg'
    }
    $role = 'muted'
    switch ($script:ToastKind) {
        'success' { $role = 'success' }
        'warning' { $role = 'warning' }
        'danger' { $role = 'danger' }
        'accent' { $role = 'accent' }
    }
    $segments = @(
        (New-TuiSegment -Text '  ' -Fg $role -Bg 'bg'),
        (New-TuiSegment -Text $script:ToastText -Fg $role -Bg 'bg')
    )
    $limited = @(Limit-TuiSegments -Segments $segments -Width $Width)
    $padded = @(Pad-TuiSegments -Segments $limited -Width $Width -PadRole 'bg')
    return [pscustomobject]@{ Segments = $padded }
}

function Set-TuiToast {
    param([string]$Text, [string]$Kind = 'muted')
    $script:ToastText = $Text
    $script:ToastKind = $Kind
}

function Clear-TuiToast {
    $script:ToastText = ''
    $script:ToastKind = 'muted'
}

function New-TuiHeaderLines {
    $size = Get-TuiSize
    $width = $size.Width
    $list = New-Object System.Collections.Generic.List[object]
    $list.Add((New-TuiBorderLine -Width $width))

    $titleSegments = New-Object System.Collections.Generic.List[object]
    $titleSegments.Add((New-TuiSegment -Text ' JUNKCLEANER' -Fg 'accent' -Bg 'bg' -Bold $true))
    $titleSegments.Add((New-TuiSegment -Text ('  ' + (T 'app_tagline')) -Fg 'muted' -Bg 'bg'))
    $right = (T 'app_version')
    $leftText = ''
    foreach ($segment in $titleSegments) { $leftText += [string]$segment.Text }
    $gap = $width - 2 - $leftText.Length - $right.Length
    if ($gap -gt 1) { $titleSegments.Add((New-TuiSegment -Text (' ' * $gap) -Fg 'bg' -Bg 'bg')) }
    $titleSegments.Add((New-TuiSegment -Text $right -Fg 'dim' -Bg 'bg'))
    $list.Add((New-TuiBoxedLine -Segments $titleSegments.ToArray() -Width $width))

    $status = New-Object System.Collections.Generic.List[object]
    $modeRole = 'warning'
    $modeText = T 'header_dry'
    if ($null -ne $script:State -and -not $script:State.DryRun) {
        $modeRole = 'danger'
        $modeText = T 'header_active'
    }
    $adminRole = 'warning'
    $adminText = T 'header_user'
    if ($script:IsAdmin) { $adminRole = 'success'; $adminText = T 'header_admin' }
    $status.Add((New-TuiSegment -Text (' ' + $modeText) -Fg $modeRole -Bg 'bg' -Bold $true))
    $status.Add((New-TuiSegment -Text '   ' -Fg 'muted' -Bg 'bg'))
    $status.Add((New-TuiSegment -Text $adminText -Fg $adminRole -Bg 'bg' -Bold $true))
    $status.Add((New-TuiSegment -Text '   ' -Fg 'muted' -Bg 'bg'))
    $selected = 0
    $total = 52
    if ($null -ne $script:State) {
        $selected = Get-SelectedCount
        $total = $script:State.AllOptions.Count
    }
    $status.Add((New-TuiSegment -Text ('{0}/{1} ' -f $selected, $total) -Fg 'text' -Bg 'bg'))
    $status.Add((New-TuiSegment -Text (T 'header_selected') -Fg 'muted' -Bg 'bg'))
    $status.Add((New-TuiSegment -Text '   ' -Fg 'muted' -Bg 'bg'))
    $langText = $script:Lang.ToUpperInvariant()
    $status.Add((New-TuiSegment -Text $langText -Fg 'accent' -Bg 'bg'))
    $themeText = T $script:Theme.NameKey
    $status.Add((New-TuiSegment -Text ('   ' + $themeText) -Fg 'muted' -Bg 'bg'))
    $list.Add((New-TuiBoxedLine -Segments $status.ToArray() -Width $width))
    $list.Add((New-TuiBorderLine -Width $width))
    return $list.ToArray()
}

function New-TuiScreen {
    param(
        [string]$Title,
        [string]$Subtitle = '',
        [object[]]$Body = @(),
        [object[]]$Hints = @()
    )
    $size = Get-TuiSize
    $width = $size.Width
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($line in (New-TuiHeaderLines)) { $list.Add($line) }

    $titleSegments = @(
        (New-TuiSegment -Text '  ' -Fg 'accent' -Bg 'bg'),
        (New-TuiSegment -Text $Title -Fg 'accent' -Bg 'bg' -Bold $true)
    )
    $list.Add((New-TuiLine -Segments @(Limit-TuiSegments -Segments $titleSegments -Width $width)))
    $subtitleSegments = @(
        (New-TuiSegment -Text '  ' -Fg 'muted' -Bg 'bg'),
        (New-TuiSegment -Text $Subtitle -Fg 'muted' -Bg 'bg')
    )
    $list.Add((New-TuiLine -Segments @(Limit-TuiSegments -Segments $subtitleSegments -Width $width)))
    $divider = '  ' + ('-' * [Math]::Max(0, $width - 4))
    $list.Add((New-TuiTextLine -Text $divider -Fg 'border'))

    $capacity = $size.Height - 10
    if ($capacity -lt 1) { $capacity = 1 }
    $bodyLines = @($Body)
    for ($i = 0; $i -lt $capacity; $i++) {
        if ($i -lt $bodyLines.Count -and $null -ne $bodyLines[$i]) {
            $list.Add((New-TuiLine -Segments @(Limit-TuiSegments -Segments @($bodyLines[$i].Segments) -Width $width)))
        } else {
            $list.Add((New-TuiTextLine -Text ''))
        }
    }
    $list.Add((New-TuiBorderLine -Width $width))
    $list.Add((New-TuiHintLine -Pairs $Hints -Width $width))
    $list.Add((New-TuiToastLine -Width $width))
    return $list.ToArray()
}

function Add-TuiWrappedText {
    param(
        [object]$List,
        [string]$Text,
        [int]$Width,
        [string]$Fg = 'text',
        [string]$Prefix = '  '
    )
    if ([string]::IsNullOrWhiteSpace($Text)) { return }
    $available = [Math]::Max(8, $Width - $Prefix.Length)
    $words = @($Text -split '\s+' | Where-Object { $_ -ne '' })
    $current = ''
    foreach ($word in $words) {
        $candidate = $word
        if ($current.Length -gt 0) { $candidate = $current + ' ' + $word }
        if ($candidate.Length -le $available) {
            $current = $candidate
            continue
        }
        if ($current.Length -gt 0) {
            $List.Add((New-TuiTextLine -Text ($Prefix + $current) -Fg $Fg))
            $current = ''
        }
        while ($word.Length -gt $available) {
            $List.Add((New-TuiTextLine -Text ($Prefix + $word.Substring(0, $available)) -Fg $Fg))
            $word = $word.Substring($available)
        }
        $current = $word
    }
    if ($current.Length -gt 0) {
        $List.Add((New-TuiTextLine -Text ($Prefix + $current) -Fg $Fg))
    }
}

function Get-TuiScrollOffset {
    param([int]$Count, [int]$Selected, [int]$Visible)
    if ($Visible -lt 1) { return 0 }
    if ($Count -le $Visible) { return 0 }
    $offset = $Selected - [int]([Math]::Floor($Visible / 2))
    if ($offset -lt 0) { $offset = 0 }
    $maximum = $Count - $Visible
    if ($offset -gt $maximum) { $offset = $maximum }
    return $offset
}

# ============================================================================
# DIALOGS
# ============================================================================

function Get-TuiDialogWidth {
    param([int]$Requested = 66)
    $size = Get-TuiSize
    $width = [Math]::Min($Requested, $size.Width - 6)
    if ($width -lt 36) { $width = [Math]::Max(24, $size.Width - 2) }
    return $width
}

function New-TuiDialogLines {
    param(
        [string]$Title,
        [object[]]$Body = @(),
        [string]$Footer = ''
    )
    $width = Get-TuiDialogWidth
    $inner = $width - 4
    $list = New-Object System.Collections.Generic.List[object]
    $list.Add((New-TuiBorderLine -Width $width))
    $titleSegments = @((New-TuiSegment -Text (' ' + $Title) -Fg 'accent' -Bg 'panel' -Bold $true))
    $list.Add((New-TuiBoxedLine -Segments $titleSegments -Width $width))
    $list.Add((New-TuiBorderLine -Width $width))
    foreach ($line in @($Body)) {
        if ($null -eq $line) {
            $list.Add((New-TuiTextLine -Text ('|' + (' ' * ($width - 2)) + '|') -Fg 'border' -Bg 'panel'))
            continue
        }
        if ($line -is [string]) {
            $list.Add((New-TuiBoxedLine -Segments @((New-TuiSegment -Text $line -Fg 'text' -Bg 'panel')) -Width $width))
        } else {
            foreach ($segment in @($line.Segments)) {
                if ([string]::IsNullOrWhiteSpace($segment.Bg)) { $segment.Bg = 'panel' }
            }
            $list.Add((New-TuiBoxedLine -Segments @($line.Segments) -Width $width))
        }
    }
    $list.Add((New-TuiBorderLine -Width $width))
    if (-not [string]::IsNullOrWhiteSpace($Footer)) {
        $list.Add((New-TuiBoxedLine -Segments @((New-TuiSegment -Text $Footer -Fg 'muted' -Bg 'panel')) -Width $width))
    }
    return $list.ToArray()
}

function Write-TuiOverlay {
    param([object[]]$Lines, [int]$Left, [int]$Top)
    if (-not $script:RenderEnabled) { return }
    $size = Get-TuiSize
    $width = 0
    if ($Lines.Count -gt 0) { $width = Get-TuiLineLength -Line $Lines[0] }
    if ($script:UseAnsi) {
        $esc = [char]27
        $sb = New-Object System.Text.StringBuilder
        for ($i = 0; $i -lt $Lines.Count; $i++) {
            $row = $Top + $i
            if ($row -lt 0 -or $row -ge $size.Height) { continue }
            [void]$sb.Append($esc)
            [void]$sb.Append('[')
            [void]$sb.Append(($row + 1))
            [void]$sb.Append(';')
            [void]$sb.Append(($Left + 1))
            [void]$sb.Append('H')
            [void]$sb.Append((Compose-TuiAnsiRow -Segments @($Lines[$i].Segments) -Width $width))
        }
        try { [Console]::Write($sb.ToString()) } catch { }
    } else {
        for ($i = 0; $i -lt $Lines.Count; $i++) {
            $row = $Top + $i
            if ($row -lt 0 -or $row -ge $size.Height) { continue }
            $segments = @(Limit-TuiSegments -Segments @($Lines[$i].Segments) -Width $width)
            $padded = @(Pad-TuiSegments -Segments $segments -Width $width -PadRole 'panel')
            try {
                [Console]::SetCursorPosition($Left, $row)
                foreach ($segment in $padded) {
                    $fg = [string]$segment.Fg
                    $bg = [string]$segment.Bg
                    if ([string]::IsNullOrWhiteSpace($fg)) { $fg = 'text' }
                    if ([string]::IsNullOrWhiteSpace($bg)) { $bg = 'panel' }
                    [Console]::ForegroundColor = Get-ThemeConsoleColor -Role $fg
                    [Console]::BackgroundColor = Get-ThemeConsoleColor -Role $bg
                    [Console]::Write([string]$segment.Text)
                }
            } catch { }
        }
    }
}

function Show-TuiOverlayDialog {
    param([object[]]$Lines)
    if (-not $script:RenderEnabled) { return }
    $size = Get-TuiSize
    $width = 0
    if ($Lines.Count -gt 0) { $width = Get-TuiLineLength -Line $Lines[0] }
    $left = [int](($size.Width - $width) / 2)
    $top = [int](($size.Height - $Lines.Count) / 2)
    if ($left -lt 0) { $left = 0 }
    if ($top -lt 0) { $top = 0 }
    if ($script:CurrentLines.Count -gt 0) {
        Write-TuiFrame -Lines $script:CurrentLines -Force
    }
    Write-TuiOverlay -Lines $Lines -Left $left -Top $top
    return [pscustomobject]@{ Left = $left; Top = $top; Width = $width }
}

function Complete-TuiDialog {
    $script:LastFrameKeys = @{}
    if ($script:CurrentLines.Count -gt 0) {
        Write-TuiFrame -Lines $script:CurrentLines -Force
    }
    try { [Console]::CursorVisible = $false } catch { }
}

function Show-TuiConfirm {
    param(
        [string]$Title,
        [string]$Message,
        [bool]$RequireY = $false
    )
    $size = Get-TuiSize
    $width = Get-TuiDialogWidth -Requested 68
    $body = New-Object System.Collections.Generic.List[object]
    Add-TuiWrappedText -List $body -Text $Message -Width ($width - 4) -Fg 'text' -Prefix '  '
    $body.Add((New-TuiTextLine -Text ''))
    $footer = T 'dialog_confirm_hint'
    if ($RequireY) { $footer = T 'dialog_yes_hint' }
    $lines = New-TuiDialogLines -Title $Title -Body $body.ToArray() -Footer $footer
    $null = Show-TuiOverlayDialog -Lines $lines
    while ($true) {
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC') { Complete-TuiDialog; return $false }
        if ($key.Name -eq 'Escape') { Complete-TuiDialog; return $false }
        if ($key.Name -eq 'Char') {
            $text = $key.Text.ToLowerInvariant()
            if ($text -eq 'y') { Complete-TuiDialog; return $true }
            if ($text -eq 'n') { Complete-TuiDialog; return $false }
        }
        if ($key.Name -eq 'Enter' -and -not $RequireY) { Complete-TuiDialog; return $true }
    }
}

function Show-TuiInfo {
    param([string]$Title, [string]$Message, [string]$Kind = 'text')
    $width = Get-TuiDialogWidth -Requested 68
    $body = New-Object System.Collections.Generic.List[object]
    Add-TuiWrappedText -List $body -Text $Message -Width ($width - 4) -Fg $Kind -Prefix '  '
    $lines = New-TuiDialogLines -Title $Title -Body $body.ToArray() -Footer (T 'dialog_enter_hint')
    $null = Show-TuiOverlayDialog -Lines $lines
    while ($true) {
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC') { break }
        if ($key.Name -eq 'Enter' -or $key.Name -eq 'Escape' -or $key.Name -eq 'Char') { break }
    }
    Complete-TuiDialog
}

function Show-TuiInput {
    param(
        [string]$Title,
        [string]$Prompt,
        [string]$Initial = '',
        [object[]]$Body = @(),
        [int]$MaxLength = 240
    )
    $width = Get-TuiDialogWidth -Requested 72
    $inner = $width - 4
    $text = $Initial
    while ($true) {
        $dialogBody = New-Object System.Collections.Generic.List[object]
        foreach ($line in @($Body)) {
            if ($null -eq $line) {
                $dialogBody.Add((New-TuiTextLine -Text ''))
            } elseif ($line -is [string]) {
                Add-TuiWrappedText -List $dialogBody -Text $line -Width $inner -Fg 'text' -Prefix '  '
            } else {
                $dialogBody.Add($line)
            }
        }
        if (-not [string]::IsNullOrWhiteSpace($Prompt)) {
            $dialogBody.Add((New-TuiTextLine -Text ('  ' + $Prompt) -Fg 'muted'))
        }
        $maxText = [Math]::Max(8, $inner - 4)
        $display = $text
        if ($display.Length -gt $maxText) { $display = $display.Substring($display.Length - $maxText) }
        $inputSegments = @(
            (New-TuiSegment -Text '  ' -Fg 'accent' -Bg 'panel'),
            (New-TuiSegment -Text $display -Fg 'text' -Bg 'panel' -Bold $true)
        )
        $inputIndex = $dialogBody.Count
        $dialogBody.Add((New-TuiLine -Segments $inputSegments))
        $dialogBody.Add((New-TuiTextLine -Text ''))
        $lines = New-TuiDialogLines -Title $Title -Body $dialogBody.ToArray() -Footer (T 'dialog_input_hint')
        $layout = Show-TuiOverlayDialog -Lines $lines
        $cursorRow = $layout.Top + 3 + $inputIndex
        $cursorCol = $layout.Left + 4 + $display.Length
        if (-not $script:TestMode) {
            try {
                [Console]::CursorVisible = $true
                [Console]::SetCursorPosition($cursorCol, $cursorRow)
            } catch { }
        }
        $key = Read-TuiKey
        try { [Console]::CursorVisible = $false } catch { }
        if ($key.Name -eq 'CtrlC' -or $key.Name -eq 'Escape') { Complete-TuiDialog; return $null }
        if ($key.Name -eq 'Enter') {
            Complete-TuiDialog
            return $text
        }
        if ($key.Name -eq 'Backspace') {
            if ($text.Length -gt 0) { $text = $text.Substring(0, $text.Length - 1) }
            continue
        }
        if ($key.Name -eq 'Char') {
            $char = [string]$key.Text
            if ($char.Length -eq 1 -and -not [char]::IsControl($char[0]) -and $text.Length -lt $MaxLength) {
                $text += $char
            }
        }
    }
}

function Format-TuiCount {
    param([int]$Value)
    return $Value.ToString()
}

# ============================================================================
# SCREENS: MAIN, PRESETS, CATEGORIES, SEARCH, CUSTOM, SETTINGS
# ============================================================================

function Add-TuiBlankLine {
    param([object]$List)
    $List.Add((New-TuiTextLine -Text ''))
}

function Add-TuiSectionHeader {
    param([object]$List, [string]$Text, [string]$Role = 'accent')
    $List.Add((New-TuiTextLine -Text ('  ' + $Text) -Fg $Role -Bold $true))
}

function Show-SessionScreen {
    $index = 0
    $items = @(
        [pscustomobject]@{ Action = 'elevate'; Label = (T 'session_elevate'); Desc = (T 'session_elevate_desc') }
        [pscustomobject]@{ Action = 'continue'; Label = (T 'session_continue'); Desc = (T 'session_continue_desc') }
        [pscustomobject]@{ Action = 'exit'; Label = (T 'session_exit'); Desc = (T 'session_exit_desc') }
    )
    while ($true) {
        $width = Get-TuiContentWidth
        $body = New-Object System.Collections.Generic.List[object]
        Add-TuiWrappedText -List $body -Text (T 'session_desc') -Width $width -Fg 'warning' -Prefix '  '
        Add-TuiBlankLine -List $body
        for ($i = 0; $i -lt $items.Count; $i++) {
            $selected = ($i -eq $index)
            $body.Add((New-TuiMenuLine -Label $items[$i].Label -Desc $items[$i].Desc -Selected $selected -Width $width))
        }
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('Enter', (T 'hint_select')),
            @('Q', (T 'hint_quit'))
        )
        $lines = New-TuiScreen -Title (T 'session_title') -Subtitle (T 'session_subtitle') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC') { return 'exit' }
        if ($key.Name -eq 'Up') { $index--; if ($index -lt 0) { $index = $items.Count - 1 }; continue }
        if ($key.Name -eq 'Down') { $index++; if ($index -ge $items.Count) { $index = 0 }; continue }
        if ($key.Name -eq 'Enter') {
            switch ($items[$index].Action) {
                'elevate' {
                    $ok = Start-ElevatedProcess
                    if ($ok) { return 'elevated' }
                    Set-TuiToast (T 'session_elevate_failed') 'warning'
                    continue
                }
                'continue' { return 'continue' }
                'exit' { return 'exit' }
            }
        }
        if ($key.Name -eq 'Char' -and $key.Text.ToLowerInvariant() -eq 'q') { return 'exit' }
    }
}

function Show-MainScreen {
    $index = 0
    $items = @(
        [pscustomobject]@{ Action = 'presets'; Label = (T 'menu_presets'); Desc = (T 'menu_presets_desc') }
        [pscustomobject]@{ Action = 'categories'; Label = (T 'menu_categories'); Desc = (T 'menu_categories_desc') }
        [pscustomobject]@{ Action = 'search'; Label = (T 'menu_search'); Desc = (T 'menu_search_desc') }
        [pscustomobject]@{ Action = 'custom'; Label = (T 'menu_custom'); Desc = (T 'menu_custom_desc') }
        [pscustomobject]@{ Action = 'settings'; Label = (T 'menu_settings'); Desc = (T 'menu_settings_desc') }
        [pscustomobject]@{ Action = 'run'; Label = (T 'menu_run'); Desc = (T 'menu_run_desc') }
        [pscustomobject]@{ Action = 'quit'; Label = (T 'menu_quit'); Desc = (T 'menu_quit_desc') }
    )
    while ($true) {
        $width = Get-TuiContentWidth
        $body = New-Object System.Collections.Generic.List[object]
        for ($i = 0; $i -lt $items.Count; $i++) {
            $labelRole = 'text'
            if ($items[$i].Action -eq 'quit') { $labelRole = 'muted' }
            $body.Add((New-TuiMenuLine -Label $items[$i].Label -Desc $items[$i].Desc -Selected ($i -eq $index) -Width $width -LabelRole $labelRole))
        }

        $dryRole = 'warning'
        $dryValue = T 'on'
        if (-not $script:State.DryRun) { $dryRole = 'danger'; $dryValue = T 'off' }
        $restoreValue = T 'off'
        if ($script:State.RestorePoint) { $restoreValue = T 'on' }
        $logValue = T 'off'
        if ($script:State.Logging) { $logValue = T 'on' }
        $summarySegments = @(
            (New-TuiSegment -Text '  ' -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text (T 'settings_dryrun') -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text (' ' + $dryValue) -Fg $dryRole -Bg 'bg' -Bold $true),
            (New-TuiSegment -Text '   ' -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text (T 'settings_restore') -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text (' ' + $restoreValue) -Fg 'text' -Bg 'bg' -Bold $true),
            (New-TuiSegment -Text '   ' -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text (T 'settings_log') -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text (' ' + $logValue) -Fg 'text' -Bg 'bg' -Bold $true)
        )
        $body.Add((New-TuiLine -Segments $summarySegments))
        if (-not $script:State.DryRun) {
            Add-TuiWrappedText -List $body -Text (T 'run_active_note') -Width $width -Fg 'danger' -Prefix '  '
        }
        if (-not $script:IsAdmin) {
            Add-TuiWrappedText -List $body -Text (T 'run_admin_warning') -Width $width -Fg 'warning' -Prefix '  '
        }
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('Enter', (T 'hint_select')),
            @('Q', (T 'hint_quit'))
        )
        $lines = New-TuiScreen -Title (T 'main_title') -Subtitle (T 'main_subtitle') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC') { return 'quit' }
        if ($key.Name -eq 'Up') { $index--; if ($index -lt 0) { $index = $items.Count - 1 }; continue }
        if ($key.Name -eq 'Down') { $index++; if ($index -ge $items.Count) { $index = 0 }; continue }
        if ($key.Name -eq 'Enter') { return $items[$index].Action }
        if ($key.Name -eq 'Char' -and $key.Text.ToLowerInvariant() -eq 'q') { return 'quit' }
    }
}

function Show-PresetScreen {
    $index = 0
    $safe = @(Get-SafeOptions)
    $entries = @(
        [pscustomobject]@{ Key = 'daily'; Label = (T 'preset_daily'); Desc = (T 'preset_daily_desc'); Count = @($safe | Where-Object { $_.Presets -contains 'daily' }).Count; Risky = $false }
        [pscustomobject]@{ Key = 'gaming'; Label = (T 'preset_gaming'); Desc = (T 'preset_gaming_desc'); Count = @($safe | Where-Object { $_.Presets -contains 'gaming' }).Count; Risky = $false }
        [pscustomobject]@{ Key = 'deep'; Label = (T 'preset_deep'); Desc = (T 'preset_deep_desc'); Count = @($safe | Where-Object { $_.Presets -contains 'deep' }).Count; Risky = $false }
        [pscustomobject]@{ Key = 'dev'; Label = (T 'preset_dev'); Desc = (T 'preset_dev_desc'); Count = @($safe | Where-Object { $_.Presets -contains 'dev' }).Count; Risky = $false }
        [pscustomobject]@{ Key = 'safe-all'; Label = (T 'preset_safe_all'); Desc = (T 'preset_safe_all_desc' $safe.Count); Count = $safe.Count; Risky = $false }
        [pscustomobject]@{ Key = 'all'; Label = (T 'preset_all'); Desc = (T 'preset_all_desc'); Count = $script:State.AllOptions.Count; Risky = $true }
        [pscustomobject]@{ Key = 'none'; Label = (T 'preset_none'); Desc = (T 'preset_none_desc'); Count = -1; Risky = $false }
    )
    while ($true) {
        $width = Get-TuiContentWidth
        $body = New-Object System.Collections.Generic.List[object]
        for ($i = 0; $i -lt $entries.Count; $i++) {
            $right = ''
            if ($entries[$i].Count -ge 0) { $right = (T 'preset_count_fmt' $entries[$i].Count) }
            $badge = ''
            if ($entries[$i].Risky) { $badge = (T 'category_risky_badge') }
            $body.Add((New-TuiMenuLine -Label $entries[$i].Label -Desc $entries[$i].Desc -Selected ($i -eq $index) -Width $width -Badge $badge -Right $right))
        }
        Add-TuiBlankLine -List $body
        $body.Add((New-TuiTextLine -Text ('  ' + (T 'main_selected_fmt' (Get-SelectedCount) $script:State.CustomFolders.Count)) -Fg 'muted'))
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('Enter', (T 'hint_apply')),
            @('Esc', (T 'hint_back'))
        )
        $lines = New-TuiScreen -Title (T 'preset_title') -Subtitle (T 'preset_subtitle') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC') { return }
        if ($key.Name -eq 'Escape') { return }
        if ($key.Name -eq 'Up') { $index--; if ($index -lt 0) { $index = $entries.Count - 1 }; continue }
        if ($key.Name -eq 'Down') { $index++; if ($index -ge $entries.Count) { $index = 0 }; continue }
        if ($key.Name -eq 'Enter') {
            $entry = $entries[$index]
            if ($entry.Key -eq 'none') {
                $null = Apply-Preset 'none'
                Set-TuiToast (T 'preset_cleared') 'success'
            } else {
                $count = Apply-Preset $entry.Key
                $kind = 'success'
                if ($entry.Risky) { $kind = 'warning' }
                Set-TuiToast (T 'preset_applied_fmt' $count) $kind
            }
        }
    }
}

function Show-CategoryScreen {
    $index = 0
    while ($true) {
        $width = Get-TuiContentWidth
        $body = New-Object System.Collections.Generic.List[object]
        $categories = @($script:State.Catalog)
        for ($i = 0; $i -lt $categories.Count; $i++) {
            $category = $categories[$i]
            $selected = Get-CategorySelectedCount -Category $category
            $right = ('{0}/{1}' -f $selected, $category.Options.Count)
            $badge = ''
            $labelRole = 'text'
            if ($category.Id -eq 'cat-8') {
                $badge = T 'category_risky_badge'
                $labelRole = 'danger'
            }
            $body.Add((New-TuiMenuLine -Label (Get-CategoryTitle -Category $category) -Selected ($i -eq $index) -Width $width -Right $right -Badge $badge -LabelRole $labelRole))
        }
        Add-TuiBlankLine -List $body
        $body.Add((New-TuiTextLine -Text ('  ' + (T 'main_selected_fmt' (Get-SelectedCount) $script:State.CustomFolders.Count)) -Fg 'muted'))
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('Enter', (T 'hint_select')),
            @('Esc', (T 'hint_back'))
        )
        $lines = New-TuiScreen -Title (T 'category_title') -Subtitle (T 'category_subtitle') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC') { return }
        if ($key.Name -eq 'Escape') { return }
        if ($key.Name -eq 'Up') { $index--; if ($index -lt 0) { $index = $categories.Count - 1 }; continue }
        if ($key.Name -eq 'Down') { $index++; if ($index -ge $categories.Count) { $index = 0 }; continue }
        if ($key.Name -eq 'Enter') {
            Show-OptionScreen -Category $categories[$index]
        }
    }
}

function Show-OptionScreen {
    param([object]$Category)
    $index = 0
    $options = @($Category.Options)
    while ($true) {
        $size = Get-TuiSize
        $width = Get-TuiContentWidth
        $body = New-Object System.Collections.Generic.List[object]
        $selectedCount = Get-CategorySelectedCount -Category $Category
        $risky = ($Category.Id -eq 'cat-8')
        $showRiskyNote = ($risky -and $size.Height -ge 24)
        if ($showRiskyNote) {
            $visible = [Math]::Max(2, [Math]::Min($options.Count, $size.Height - 20))
        } else {
            $visible = [Math]::Max(2, [Math]::Min($options.Count, $size.Height - 18))
        }
        $offset = Get-TuiScrollOffset -Count $options.Count -Selected $index -Visible $visible
        $counterText = ('  ' + (T 'options_counter_fmt' $selectedCount $options.Count))
        if ($options.Count -gt $visible) {
            $counterText += ('   ' + ($offset + 1) + '-' + [Math]::Min($offset + $visible, $options.Count) + '/' + $options.Count)
        }
        $body.Add((New-TuiTextLine -Text $counterText -Fg 'muted'))
        if ($showRiskyNote) {
            Add-TuiWrappedText -List $body -Text (T 'options_risky_note') -Width $width -Fg 'danger' -Prefix '  '
        }
        for ($i = $offset; $i -lt ($offset + $visible) -and $i -lt $options.Count; $i++) {
            $option = $options[$i]
            $checked = $script:State.Selected.Contains($option.Id)
            $body.Add((New-TuiCheckLine -Option $option -Checked $checked -Highlighted ($i -eq $index) -Width $width))
        }
        Add-TuiBlankLine -List $body
        $current = $options[$index]
        $target = Get-OptionTargetLabel -Action $current.Action
        Add-TuiWrappedText -List $body -Text ((T 'detail_target') + ': ' + $target) -Width $width -Fg 'muted' -Prefix '  '
        Add-TuiWrappedText -List $body -Text ((T 'detail_safety') + ': ' + (Get-SafetyText -Safety $current.Safety)) -Width $width -Fg (Get-SafetyRole -Safety $current.Safety) -Prefix '  '
        Add-TuiWrappedText -List $body -Text (Get-OptionDescription -Option $current) -Width $width -Fg 'muted' -Prefix '  '
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('Space/Enter', (T 'hint_toggle')),
            @('A', (T 'all_shortcut')),
            @('N', (T 'none_shortcut')),
            @('Esc', (T 'hint_back'))
        )
        $lines = New-TuiScreen -Title (Get-CategoryTitle -Category $Category) -Subtitle (T 'category_subtitle') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC') { return }
        if ($key.Name -eq 'Escape') { return }
        if ($key.Name -eq 'Up') { $index--; if ($index -lt 0) { $index = $options.Count - 1 }; continue }
        if ($key.Name -eq 'Down') { $index++; if ($index -ge $options.Count) { $index = 0 }; continue }
        if ($key.Name -eq 'PageUp') { $index = [Math]::Max(0, $index - $visible); continue }
        if ($key.Name -eq 'PageDown') { $index = [Math]::Min($options.Count - 1, $index + $visible); continue }
        if ($key.Name -eq 'Home') { $index = 0; continue }
        if ($key.Name -eq 'End') { $index = $options.Count - 1; continue }
        if ($key.Name -eq 'Enter' -or ($key.Name -eq 'Char' -and $key.Text -eq ' ')) {
            $id = $options[$index].Id
            if ($script:State.Selected.Contains($id)) {
                [void]$script:State.Selected.Remove($id)
            } else {
                [void]$script:State.Selected.Add($id)
            }
            continue
        }
        if ($key.Name -eq 'Char') {
            $text = $key.Text.ToLowerInvariant()
            if ($text -eq 'a') {
                foreach ($option in $options) { [void]$script:State.Selected.Add($option.Id) }
                continue
            }
            if ($text -eq 'n') {
                foreach ($option in $options) { [void]$script:State.Selected.Remove($option.Id) }
                continue
            }
        }
    }
}

function Find-TuiOptions {
    param([string]$Query)
    $found = New-Object System.Collections.Generic.List[object]
    foreach ($option in $script:State.AllOptions) {
        $name = Get-OptionName -Option $option
        $desc = Get-OptionDescription -Option $option
        $target = Get-OptionTargetLabel -Action $option.Action
        if ((Test-TextContains -Text $name -Needle $Query) -or
            (Test-TextContains -Text $desc -Needle $Query) -or
            (Test-TextContains -Text $target -Needle $Query)) {
            $found.Add($option)
        }
    }
    return $found.ToArray()
}

function Show-SearchScreen {
    $query = ''
    $editing = $true
    $results = @()
    $index = 0
    while ($true) {
        if ($editing) {
            $inputText = Show-TuiInput -Title (T 'search_title') -Prompt (T 'search_prompt') -Initial $query
            if ($null -eq $inputText) { return }
            $query = $inputText.Trim()
            if ([string]::IsNullOrWhiteSpace($query)) {
                Set-TuiToast (T 'search_empty') 'warning'
                return
            }
            $results = @(Find-TuiOptions -Query $query)
            $index = 0
            $editing = $false
        }
        $size = Get-TuiSize
        $width = Get-TuiContentWidth
        $body = New-Object System.Collections.Generic.List[object]
        $querySegments = @(
            (New-TuiSegment -Text ('  ' + (T 'search_current_fmt' $query)) -Fg 'accent' -Bg 'bg' -Bold $true),
            (New-TuiSegment -Text ('   ' + (T 'search_results_count_fmt' $results.Count)) -Fg 'muted' -Bg 'bg')
        )
        $body.Add((New-TuiLine -Segments $querySegments))
        Add-TuiBlankLine -List $body
        if ($results.Count -eq 0) {
            Add-TuiWrappedText -List $body -Text (T 'search_no_results') -Width $width -Fg 'warning' -Prefix '  '
        } else {
            $visible = [Math]::Max(2, [Math]::Min($results.Count, $size.Height - 18))
            $offset = Get-TuiScrollOffset -Count $results.Count -Selected $index -Visible $visible
            for ($i = $offset; $i -lt ($offset + $visible) -and $i -lt $results.Count; $i++) {
                $option = $results[$i]
                $checked = $script:State.Selected.Contains($option.Id)
                $body.Add((New-TuiCheckLine -Option $option -Checked $checked -Highlighted ($i -eq $index) -Width $width))
            }
            if ($results.Count -gt $visible) {
                $body.Add((New-TuiTextLine -Text ('  ' + ($offset + 1) + '-' + [Math]::Min($offset + $visible, $results.Count) + '/' + $results.Count) -Fg 'dim'))
            }
            $current = $results[$index]
            Add-TuiWrappedText -List $body -Text ((T 'detail_target') + ': ' + (Get-OptionTargetLabel -Action $current.Action)) -Width $width -Fg 'muted' -Prefix '  '
            Add-TuiWrappedText -List $body -Text (Get-OptionDescription -Option $current) -Width $width -Fg 'muted' -Prefix '  '
        }
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('Space/Enter', (T 'hint_toggle')),
            @('E', (T 'hint_edit')),
            @('Esc', (T 'hint_back'))
        )
        $lines = New-TuiScreen -Title (T 'search_title') -Subtitle (T 'search_hint') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC' -or $key.Name -eq 'Escape') { return }
        if ($results.Count -eq 0) {
            if ($key.Name -eq 'Char' -and $key.Text.ToLowerInvariant() -eq 'e') { $editing = $true }
            continue
        }
        if ($key.Name -eq 'Up') { $index--; if ($index -lt 0) { $index = $results.Count - 1 }; continue }
        if ($key.Name -eq 'Down') { $index++; if ($index -ge $results.Count) { $index = 0 }; continue }
        if ($key.Name -eq 'PageUp') { $index = [Math]::Max(0, $index - $visible); continue }
        if ($key.Name -eq 'PageDown') { $index = [Math]::Min($results.Count - 1, $index + $visible); continue }
        if ($key.Name -eq 'Enter' -or ($key.Name -eq 'Char' -and $key.Text -eq ' ')) {
            $id = $results[$index].Id
            if ($script:State.Selected.Contains($id)) {
                [void]$script:State.Selected.Remove($id)
            } else {
                [void]$script:State.Selected.Add($id)
            }
            continue
        }
        if ($key.Name -eq 'Char' -and $key.Text.ToLowerInvariant() -eq 'e') { $editing = $true; continue }
    }
}

function Show-CustomScreen {
    $index = 0
    while ($true) {
        $size = Get-TuiSize
        $width = Get-TuiContentWidth
        $body = New-Object System.Collections.Generic.List[object]
        Add-TuiWrappedText -List $body -Text (T 'custom_subtitle') -Width $width -Fg 'muted' -Prefix '  '
        Add-TuiBlankLine -List $body
        $folders = $script:State.CustomFolders.ToArray()
        if ($folders.Count -eq 0) {
            Add-TuiWrappedText -List $body -Text (T 'custom_empty') -Width $width -Fg 'dim' -Prefix '  '
        } else {
            if ($index -ge $folders.Count) { $index = $folders.Count - 1 }
            if ($index -lt 0) { $index = 0 }
            $visible = [Math]::Max(2, [Math]::Min($folders.Count, $size.Height - 17))
            $offset = Get-TuiScrollOffset -Count $folders.Count -Selected $index -Visible $visible
            for ($i = $offset; $i -lt ($offset + $visible) -and $i -lt $folders.Count; $i++) {
                $body.Add((New-TuiMenuLine -Label $folders[$i] -Selected ($i -eq $index) -Width $width))
            }
            if ($folders.Count -gt $visible) {
                $body.Add((New-TuiTextLine -Text ('  ' + ($offset + 1) + '-' + [Math]::Min($offset + $visible, $folders.Count) + '/' + $folders.Count) -Fg 'dim'))
            }
        }
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('A', (T 'hint_add')),
            @('D', (T 'hint_remove')),
            @('Esc', (T 'hint_back'))
        )
        $lines = New-TuiScreen -Title (T 'custom_title') -Subtitle (T 'custom_list_hint') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC' -or $key.Name -eq 'Escape') { return }
        if ($key.Name -eq 'Up') { if ($folders.Count -gt 0) { $index--; if ($index -lt 0) { $index = $folders.Count - 1 } }; continue }
        if ($key.Name -eq 'Down') { if ($folders.Count -gt 0) { $index++; if ($index -ge $folders.Count) { $index = 0 } }; continue }
        if ($key.Name -eq 'Char') {
            $text = $key.Text.ToLowerInvariant()
            if ($text -eq 'a') {
                $inputText = Show-TuiInput -Title (T 'custom_input_title') -Prompt (T 'custom_input_prompt') -Initial ''
                if ($null -eq $inputText) { continue }
                $resolved = Resolve-CustomFolderPath -Raw $inputText
                if (-not $resolved.Ok) {
                    Show-TuiInfo -Title (T 'custom_rejected_title') -Message $resolved.Error -Kind 'danger'
                    continue
                }
                $duplicate = $false
                foreach ($existing in $script:State.CustomFolders) {
                    if ([string]::Equals($existing, $resolved.Path, [System.StringComparison]::OrdinalIgnoreCase)) { $duplicate = $true }
                }
                if ($duplicate) {
                    Show-TuiInfo -Title (T 'custom_rejected_title') -Message (T 'custom_duplicate') -Kind 'warning'
                    continue
                }
                if ((Get-PathDepth -Path $resolved.Path) -le 1) {
                    $confirmed = Show-TuiConfirm -Title (T 'custom_depth_title') -Message ((T 'custom_depth_warning') + ' ' + $resolved.Path) -RequireY $true
                    if (-not $confirmed) { continue }
                }
                [void]$script:State.CustomFolders.Add($resolved.Path)
                $index = $script:State.CustomFolders.Count - 1
                Set-TuiToast (T 'custom_added_fmt' $resolved.Path) 'success'
                continue
            }
            if ($text -eq 'd') {
                if ($folders.Count -eq 0) {
                    Set-TuiToast (T 'custom_empty') 'warning'
                    continue
                }
                $folder = $folders[$index]
                $confirmed = Show-TuiConfirm -Title (T 'custom_delete_title') -Message (T 'custom_delete_message_fmt' $folder) -RequireY $true
                if (-not $confirmed) { continue }
                $script:State.CustomFolders.RemoveAt($index)
                if ($index -ge $script:State.CustomFolders.Count) { $index = $script:State.CustomFolders.Count - 1 }
                if ($index -lt 0) { $index = 0 }
                Set-TuiToast (T 'custom_removed_fmt' $folder) 'success'
                continue
            }
        }
    }
}

function Show-ThemePicker {
    $originalKey = $script:ThemeKey
    $index = Get-ThemeIndex -Key $originalKey
    while ($true) {
        $theme = $script:Themes[$index]
        Resolve-Theme -Key $theme.Key
        $width = Get-TuiContentWidth
        $body = New-Object System.Collections.Generic.List[object]
        Add-TuiWrappedText -List $body -Text (T 'theme_picker_hint') -Width $width -Fg 'muted' -Prefix '  '
        Add-TuiBlankLine -List $body
        for ($i = 0; $i -lt $script:Themes.Count; $i++) {
            $entry = $script:Themes[$i]
            $body.Add((New-TuiMenuLine -Label (T $entry.NameKey) -Desc (T $entry.DescKey) -Selected ($i -eq $index) -Width $width))
        }
        Add-TuiBlankLine -List $body
        $compact = ((Get-TuiSize).Height - 9) -lt 14
        Add-TuiSectionHeader -List $body -Text (T 'theme_preview_title')
        if (-not $compact) {
            $body.Add((New-TuiTextLine -Text ('  ' + (T 'theme_preview_text')) -Fg 'text'))
            $body.Add((New-TuiTextLine -Text ('  ' + (T 'theme_preview_muted')) -Fg 'muted'))
        }
        $previewSegments = @(
            (New-TuiSegment -Text '  ' -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text (T 'theme_preview_success') -Fg 'success' -Bg 'bg' -Bold $true),
            (New-TuiSegment -Text '   ' -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text (T 'theme_preview_warning') -Fg 'warning' -Bg 'bg' -Bold $true),
            (New-TuiSegment -Text '   ' -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text (T 'theme_preview_danger') -Fg 'danger' -Bg 'bg' -Bold $true)
        )
        $body.Add((New-TuiLine -Segments $previewSegments))
        if (-not $compact) {
            $sample = $null
            if ($null -ne $script:State -and $script:State.AllOptions.Count -gt 0) { $sample = $script:State.AllOptions[0] }
            if ($null -ne $sample) {
                $body.Add((New-TuiCheckLine -Option $sample -Checked $true -Highlighted $false -Width $width))
            }
            $body.Add((New-TuiMenuLine -Label (T 'theme_preview_text') -Desc (T 'theme_preview_muted') -Selected $true -Width $width))
        }
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('Enter', (T 'hint_save')),
            @('Esc', (T 'esc_cancel'))
        )
        $lines = New-TuiScreen -Title (T 'theme_picker_title') -Subtitle (T 'settings_theme') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC' -or $key.Name -eq 'Escape') {
            Resolve-Theme -Key $originalKey
            return $false
        }
        if ($key.Name -eq 'Up') { $index--; if ($index -lt 0) { $index = $script:Themes.Count - 1 }; continue }
        if ($key.Name -eq 'Down') { $index++; if ($index -ge $script:Themes.Count) { $index = 0 }; continue }
        if ($key.Name -eq 'Enter') {
            if (Save-Preferences) {
                Set-TuiToast (T 'theme_saved_fmt' (T $theme.NameKey)) 'success'
            } else {
                Set-TuiToast (T 'settings_save_failed') 'warning'
            }
            return $true
        }
    }
}

function Show-LanguagePicker {
    $originalLang = $script:Lang
    $index = 0
    if ($script:Lang -eq 'en') { $index = 1 }
    while ($true) {
        if ($index -eq 0) { $script:Lang = 'id' } else { $script:Lang = 'en' }
        $width = Get-TuiContentWidth
        $body = New-Object System.Collections.Generic.List[object]
        Add-TuiWrappedText -List $body -Text (T 'language_picker_hint') -Width $width -Fg 'muted' -Prefix '  '
        Add-TuiBlankLine -List $body
        $body.Add((New-TuiMenuLine -Label (T 'language_id') -Desc (T 'language_id_desc') -Selected ($index -eq 0) -Width $width))
        $body.Add((New-TuiMenuLine -Label (T 'language_en') -Desc (T 'language_en_desc') -Selected ($index -eq 1) -Width $width))
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('Enter', (T 'hint_apply')),
            @('Esc', (T 'esc_cancel'))
        )
        $lines = New-TuiScreen -Title (T 'language_picker_title') -Subtitle (T 'settings_language') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC' -or $key.Name -eq 'Escape') {
            $script:Lang = $originalLang
            return $false
        }
        if ($key.Name -eq 'Up') { $index = 0; continue }
        if ($key.Name -eq 'Down') { $index = 1; continue }
        if ($key.Name -eq 'Enter') {
            $name = T 'language_id'
            if ($script:Lang -eq 'en') { $name = T 'language_en' }
            if (Save-Preferences) {
                Set-TuiToast (T 'language_saved_fmt' $name) 'success'
            } else {
                Set-TuiToast (T 'settings_save_failed') 'warning'
            }
            return $true
        }
    }
}

function Show-SettingsScreen {
    $index = 0
    while ($true) {
        $width = Get-TuiContentWidth
        $body = New-Object System.Collections.Generic.List[object]
        $dryValue = T 'off'
        if ($script:State.DryRun) { $dryValue = T 'on' }
        $restoreValue = T 'off'
        if ($script:State.RestorePoint) { $restoreValue = T 'on' }
        $logValue = T 'off'
        if ($script:State.Logging) { $logValue = T 'on' }
        $languageName = T 'language_id'
        if ($script:Lang -eq 'en') { $languageName = T 'language_en' }
        $entries = @(
            [pscustomobject]@{ Key = 'theme'; Label = (T 'settings_theme'); Desc = (T 'settings_theme_desc'); Right = (T $script:Theme.NameKey) }
            [pscustomobject]@{ Key = 'language'; Label = (T 'settings_language'); Desc = (T 'settings_language_desc'); Right = $languageName }
            [pscustomobject]@{ Key = 'dryrun'; Label = (T 'settings_dryrun'); Desc = (T 'settings_dryrun_on'); Right = $dryValue }
            [pscustomobject]@{ Key = 'restore'; Label = (T 'settings_restore'); Desc = (T 'settings_restore_desc'); Right = $restoreValue }
            [pscustomobject]@{ Key = 'log'; Label = (T 'settings_log'); Desc = (T 'settings_log_desc'); Right = $logValue }
            [pscustomobject]@{ Key = 'logdir'; Label = (T 'settings_logdir'); Desc = (T 'settings_logdir_desc'); Right = $script:State.LogDirectory }
            [pscustomobject]@{ Key = 'back'; Label = (T 'back'); Desc = (T 'settings_back_desc'); Right = '' }
        )
        if (-not $script:State.DryRun) { $entries[2].Desc = (T 'settings_dryrun_off') }
        for ($i = 0; $i -lt $entries.Count; $i++) {
            $body.Add((New-TuiMenuLine -Label $entries[$i].Label -Desc $entries[$i].Desc -Selected ($i -eq $index) -Width $width -Right $entries[$i].Right))
        }
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('Space/Enter', (T 'settings_toggle_hint')),
            @('Esc', (T 'hint_back'))
        )
        $lines = New-TuiScreen -Title (T 'settings_title') -Subtitle (T 'settings_subtitle') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC') { return }
        if ($key.Name -eq 'Escape') { return }
        if ($key.Name -eq 'Up') { $index--; if ($index -lt 0) { $index = $entries.Count - 1 }; continue }
        if ($key.Name -eq 'Down') { $index++; if ($index -ge $entries.Count) { $index = 0 }; continue }
        $activate = ($key.Name -eq 'Enter' -or ($key.Name -eq 'Char' -and $key.Text -eq ' '))
        if (-not $activate) { continue }
        switch ($entries[$index].Key) {
            'theme' {
                $null = Show-ThemePicker
                continue
            }
            'language' {
                $null = Show-LanguagePicker
                continue
            }
            'dryrun' {
                if ($script:State.DryRun) {
                    $confirmed = Show-TuiConfirm -Title (T 'dryrun_off_title') -Message (T 'dryrun_off_message') -RequireY $true
                    if ($confirmed) {
                        $script:State.DryRun = $false
                        Set-TuiToast (T 'settings_dryrun_off') 'danger'
                    }
                } else {
                    $script:State.DryRun = $true
                    Set-TuiToast (T 'settings_dryrun_on') 'success'
                }
                continue
            }
            'restore' {
                $script:State.RestorePoint = -not $script:State.RestorePoint
                Set-TuiToast (T 'settings_updated') 'success'
                continue
            }
            'log' {
                $script:State.Logging = -not $script:State.Logging
                Set-TuiToast (T 'settings_updated') 'success'
                continue
            }
            'logdir' {
                $inputText = Show-TuiInput -Title (T 'settings_logdir_title') -Prompt (T 'settings_logdir_prompt') -Initial $script:State.LogDirectory
                if ($null -eq $inputText) { continue }
                $resolved = Resolve-ExistingDirectory -Raw $inputText
                if (-not $resolved.Ok) {
                    Show-TuiInfo -Title (T 'settings_logdir_title') -Message $resolved.Error -Kind 'danger'
                    continue
                }
                $script:State.LogDirectory = $resolved.Path
                Set-TuiToast (T 'settings_updated') 'success'
                continue
            }
            'back' { return }
        }
    }
}

# ============================================================================
# SCREENS: RUN, RISKY GATE, EXECUTION, RESULT
# ============================================================================

function New-TuiExecutionTasks {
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
    return $tasks.ToArray()
}

function New-TuiTaskLine {
    param([object]$Task, [bool]$Current, [int]$Width)
    $bg = 'bg'
    $nameFg = 'text'
    $prefixFg = 'dim'
    if ($Current) {
        $bg = 'selBg'
        $nameFg = 'selFg'
        $prefixFg = 'accent'
    }
    $role = Get-StatusRole -Status $Task.Status
    if ($Current) { $role = 'accent' }
    $tag = Get-StatusTag -Status $Task.Status
    $prefix = '  '
    if ($Current) { $prefix = '> ' }
    $tagText = '[' + $tag + ']'
    $segments = New-Object System.Collections.Generic.List[object]
    $segments.Add((New-TuiSegment -Text $prefix -Fg $prefixFg -Bg $bg -Bold $Current))
    $segments.Add((New-TuiSegment -Text ($tagText + ' ') -Fg $role -Bg $bg -Bold $Current))
    $segments.Add((New-TuiSegment -Text $Task.Name -Fg $nameFg -Bg $bg -Bold $Current))
    $limited = @(Limit-TuiSegments -Segments $segments.ToArray() -Width $Width)
    $padded = @(Pad-TuiSegments -Segments $limited -Width $Width -PadRole $bg)
    return [pscustomobject]@{ Segments = $padded }
}

function Show-TuiWorkingScreen {
    param([string]$Message)
    $width = Get-TuiContentWidth
    $body = New-Object System.Collections.Generic.List[object]
    Add-TuiBlankLine -List $body
    Add-TuiWrappedText -List $body -Text $Message -Width $width -Fg 'accent' -Prefix '  '
    Add-TuiBlankLine -List $body
    Add-TuiWrappedText -List $body -Text (T 'exec_wait') -Width $width -Fg 'muted' -Prefix '  '
    $lines = New-TuiScreen -Title (T 'exec_restore_title') -Subtitle (T 'exec_wait') -Body $body.ToArray() -Hints @()
    Write-TuiFrame -Lines $lines
}

function Show-TuiExecutionScreen {
    param(
        [object[]]$Tasks,
        [int]$Current,
        [string]$Note = ''
    )
    $size = Get-TuiSize
    $width = Get-TuiContentWidth
    $total = $Tasks.Count
    $done = 0
    foreach ($task in $Tasks) {
        if ($task.Status -ne 'PENDING' -and $task.Status -ne 'RUNNING') { $done++ }
    }
    $body = New-Object System.Collections.Generic.List[object]
    $barWidth = [Math]::Max(10, [Math]::Min(34, $width - 26))
    $filled = 0
    if ($total -gt 0) { $filled = [int][Math]::Round(($barWidth * $done) / $total) }
    if ($filled -gt $barWidth) { $filled = $barWidth }
    $progressSegments = @(
        (New-TuiSegment -Text '  [' -Fg 'muted' -Bg 'bg'),
        (New-TuiSegment -Text ('#' * $filled) -Fg 'success' -Bg 'bg' -Bold $true),
        (New-TuiSegment -Text ('-' * ($barWidth - $filled)) -Fg 'dim' -Bg 'bg'),
        (New-TuiSegment -Text '] ' -Fg 'muted' -Bg 'bg'),
        (New-TuiSegment -Text (T 'exec_progress_fmt' $done $total) -Fg 'text' -Bg 'bg' -Bold $true)
    )
    $body.Add((New-TuiLine -Segments $progressSegments))
    $currentName = T 'exec_starting'
    if ($Current -ge 0 -and $Current -lt $Tasks.Count) { $currentName = $Tasks[$Current].Name }
    $body.Add((New-TuiTextLine -Text ('  ' + (T 'exec_task_current_fmt' $currentName)) -Fg 'accent'))
    if (-not [string]::IsNullOrWhiteSpace($Note)) {
        $body.Add((New-TuiTextLine -Text ('  ' + $Note) -Fg 'muted'))
    }
    Add-TuiBlankLine -List $body
    $visible = [Math]::Max(2, [Math]::Min($total, $size.Height - 18))
    $offset = Get-TuiScrollOffset -Count $total -Selected $Current -Visible $visible
    for ($i = $offset; $i -lt ($offset + $visible) -and $i -lt $total; $i++) {
        $body.Add((New-TuiTaskLine -Task $Tasks[$i] -Current ($i -eq $Current) -Width $width))
    }
    if ($total -gt $visible) {
        $body.Add((New-TuiTextLine -Text ('  ' + ($offset + 1) + '-' + [Math]::Min($offset + $visible, $total) + '/' + $total) -Fg 'dim'))
    }
    Add-TuiBlankLine -List $body
    if ($Current -ge 0 -and $Current -lt $Tasks.Count -and -not [string]::IsNullOrWhiteSpace($Tasks[$Current].Detail)) {
        Add-TuiWrappedText -List $body -Text $Tasks[$Current].Detail -Width $width -Fg 'muted' -Prefix '  '
    } else {
        Add-TuiWrappedText -List $body -Text (T 'exec_wait') -Width $width -Fg 'muted' -Prefix '  '
    }
    $hints = @()
    $lines = New-TuiScreen -Title (T 'exec_title') -Subtitle (T 'exec_wait') -Body $body.ToArray() -Hints $hints
    Write-TuiFrame -Lines $lines
}

function Show-TuiResultScreen {
    param(
        [object[]]$Tasks,
        [double]$Duration,
        [object]$FreeBefore,
        [object]$FreeAfter,
        [string]$LogPath
    )
    $width = Get-TuiContentWidth
    $countOk = @($Tasks | Where-Object { $_.Status -eq 'OK' }).Count
    $countDry = @($Tasks | Where-Object { $_.Status -eq 'DRY-RUN' }).Count
    $countSkip = @($Tasks | Where-Object { $_.Status -eq 'DILEWATI' }).Count
    $countFail = @($Tasks | Where-Object { $_.Status -eq 'GAGAL' }).Count
    $failedTasks = @($Tasks | Where-Object { $_.Status -eq 'GAGAL' })
    $title = T 'exec_done_title'
    if ($script:State.DryRun) { $title = T 'exec_done_dry_title' }

    $body = New-Object System.Collections.Generic.List[object]
    $headlineSegments = @(
        (New-TuiSegment -Text ('  ' + (T 'exec_total_fmt' $Tasks.Count)) -Fg 'accent' -Bg 'bg' -Bold $true),
        (New-TuiSegment -Text ('   ' + (T 'exec_duration_fmt' $Duration)) -Fg 'text' -Bg 'bg')
    )
    $body.Add((New-TuiLine -Segments $headlineSegments))
    $countSegments = New-Object System.Collections.Generic.List[object]
    $countSegments.Add((New-TuiSegment -Text '  ' -Fg 'muted' -Bg 'bg'))
    if ($script:State.DryRun) {
        $countSegments.Add((New-TuiSegment -Text (T 'exec_dry_fmt' $countDry) -Fg 'warning' -Bg 'bg' -Bold $true))
    } else {
        $countSegments.Add((New-TuiSegment -Text (T 'exec_ok_fmt' $countOk) -Fg 'success' -Bg 'bg' -Bold $true))
    }
    $countSegments.Add((New-TuiSegment -Text '   ' -Fg 'muted' -Bg 'bg'))
    $countSegments.Add((New-TuiSegment -Text (T 'exec_skip_fmt' $countSkip) -Fg 'muted' -Bg 'bg'))
    $countSegments.Add((New-TuiSegment -Text '   ' -Fg 'muted' -Bg 'bg'))
    $failRole = 'success'
    if ($countFail -gt 0) { $failRole = 'danger' }
    $countSegments.Add((New-TuiSegment -Text (T 'exec_fail_fmt' $countFail) -Fg $failRole -Bg 'bg' -Bold ($countFail -gt 0)))
    $body.Add((New-TuiLine -Segments $countSegments.ToArray()))
    if (-not $script:State.DryRun -and $null -ne $FreeBefore -and $null -ne $FreeAfter) {
        $delta = [Math]::Round(($FreeAfter - $FreeBefore), 2)
        $body.Add((New-TuiTextLine -Text ('  ' + (T 'exec_free_fmt' $FreeBefore $FreeAfter $delta)) -Fg 'text'))
    } else {
        $body.Add((New-TuiTextLine -Text ('  ' + (T 'exec_free_na')) -Fg 'muted'))
    }
    Add-TuiBlankLine -List $body
    if ($failedTasks.Count -gt 0) {
        $body.Add((New-TuiTextLine -Text ('  ' + (T 'exec_failed_title')) -Fg 'danger' -Bold $true))
        $capacity = (Get-TuiSize).Height - 10
        $available = [Math]::Max(1, $capacity - 7)
        if ($failedTasks.Count -le $available) {
            $limit = [Math]::Min(4, $failedTasks.Count)
        } else {
            $limit = [Math]::Max(1, [Math]::Min(4, $available - 1))
        }
        for ($i = 0; $i -lt $limit; $i++) {
            $body.Add((New-TuiTextLine -Text ('    - ' + $failedTasks[$i].Name) -Fg 'danger'))
        }
        if ($failedTasks.Count -gt $limit) {
            $body.Add((New-TuiTextLine -Text ('    ' + (T 'exec_failed_more_fmt' ($failedTasks.Count - $limit))) -Fg 'muted'))
        }
    } else {
        $body.Add((New-TuiTextLine -Text ('  ' + (T 'exec_no_failed')) -Fg 'success'))
    }
    if (-not [string]::IsNullOrWhiteSpace($LogPath)) {
        $logDir = Split-Path -Parent $LogPath
        $logFile = Split-Path -Leaf $LogPath
        Add-TuiWrappedText -List $body -Text ((T 'exec_log_fmt' $logDir)) -Width $width -Fg 'muted' -Prefix '  '
        Add-TuiWrappedText -List $body -Text ((T 'exec_log_file_fmt' $logFile)) -Width $width -Fg 'muted' -Prefix '  '
    } else {
        $body.Add((New-TuiTextLine -Text ('  ' + (T 'exec_log_off')) -Fg 'muted'))
    }
    $hints = @(, @('Enter', (T 'exec_return')))
    $lines = New-TuiScreen -Title $title -Subtitle (T 'exec_result_subtitle') -Body $body.ToArray() -Hints $hints
    Write-TuiFrame -Lines $lines
    while ($true) {
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC' -or $key.Name -eq 'Escape' -or $key.Name -eq 'Enter' -or $key.Name -eq 'Char') { break }
    }
}

function Show-TuiRiskyGate {
    param([object[]]$Risky)
    $width = Get-TuiContentWidth
    $body = New-Object System.Collections.Generic.List[object]
    Add-TuiWrappedText -List $body -Text (T 'risky_subtitle') -Width $width -Fg 'danger' -Prefix '  '
    Add-TuiBlankLine -List $body
    $limit = [Math]::Max(1, [Math]::Min(7, ((Get-TuiSize).Height - 17)))
    if ($limit -gt $Risky.Count) { $limit = $Risky.Count }
    for ($i = 0; $i -lt $limit; $i++) {
        $body.Add((New-TuiTextLine -Text ('  - ' + (Get-OptionName -Option $Risky[$i])) -Fg 'danger'))
    }
    if ($Risky.Count -gt $limit) {
        $body.Add((New-TuiTextLine -Text ('  ' + (T 'risky_more_fmt' ($Risky.Count - $limit))) -Fg 'muted'))
    }
    Add-TuiBlankLine -List $body
    Add-TuiWrappedText -List $body -Text (T 'risky_restore_note') -Width $width -Fg 'warning' -Prefix '  '
    while ($true) {
        $answer = Show-TuiInput -Title (T 'risky_title') -Prompt (T 'risky_prompt') -Initial '' -Body $body.ToArray()
        if ($null -eq $answer) { return $false }
        if ($answer -ceq 'LANJUT') { return $true }
        Show-TuiInfo -Title (T 'risky_title') -Message (T 'risky_wrong') -Kind 'danger'
    }
}

function Show-RunScreen {
    $index = 0
    while ($true) {
        $size = Get-TuiSize
        $width = Get-TuiContentWidth
        $selectedOptions = @(Get-SelectedOptions)
        $risky = @($selectedOptions | Where-Object { $_.Safety -eq 'Lanjutan' })
        $display = New-Object System.Collections.Generic.List[object]
        foreach ($category in $script:State.Catalog) {
            $options = @($category.Options | Where-Object { $script:State.Selected.Contains($_.Id) })
            if ($options.Count -eq 0) { continue }
            $display.Add([pscustomobject]@{ Kind = 'header'; Text = ((Get-CategoryTitle -Category $category) + ' (' + $options.Count + ')'); Role = 'accent' })
            if ($category.Id -eq 'cat-8') { $display[$display.Count - 1].Role = 'danger' }
            foreach ($option in $options) {
                $display.Add([pscustomobject]@{ Kind = 'option'; Option = $option; Text = ''; Role = '' })
            }
        }
        if ($script:State.CustomFolders.Count -gt 0) {
            $display.Add([pscustomobject]@{ Kind = 'header'; Text = ((T 'run_custom_title') + ' (' + $script:State.CustomFolders.Count + ')'); Role = 'accent' })
            foreach ($folder in $script:State.CustomFolders) {
                $display.Add([pscustomobject]@{ Kind = 'folder'; Text = $folder; Option = $null; Role = '' })
            }
        }

        $body = New-Object System.Collections.Generic.List[object]
        $modeText = T 'header_dry'
        $modeRole = 'warning'
        if (-not $script:State.DryRun) { $modeText = T 'header_active'; $modeRole = 'danger' }
        $modeSegments = @(
            (New-TuiSegment -Text '  ' -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text ((T 'run_mode') + ': ') -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text $modeText -Fg $modeRole -Bg 'bg' -Bold $true),
            (New-TuiSegment -Text ('   ' + (T 'run_restore') + ': ') -Fg 'muted' -Bg 'bg'),
            (New-TuiSegment -Text (T 'on') -Fg 'text' -Bg 'bg')
        )
        if (-not $script:State.RestorePoint) { $modeSegments[4] = (New-TuiSegment -Text (T 'off') -Fg 'muted' -Bg 'bg') }
        $body.Add((New-TuiLine -Segments $modeSegments))
        $body.Add((New-TuiTextLine -Text ('  ' + (T 'run_log') + ': ' + $(if ($script:State.Logging) { T 'on' } else { T 'off' })) -Fg 'muted'))
        Add-TuiWrappedText -List $body -Text ((T 'run_logdir') + ': ' + $script:State.LogDirectory) -Width $width -Fg 'muted' -Prefix '  '

        if ($display.Count -eq 0) {
            Add-TuiWrappedText -List $body -Text (T 'run_none') -Width $width -Fg 'warning' -Prefix '  '
        } else {
            if ($index -ge $display.Count) { $index = $display.Count - 1 }
            if ($index -lt 0) { $index = 0 }
            if ($display[$index].Kind -eq 'header') {
                $candidate = $index
                while ($candidate -lt $display.Count -and $display[$candidate].Kind -eq 'header') { $candidate++ }
                if ($candidate -lt $display.Count) { $index = $candidate }
            }
            $visible = [Math]::Max(2, [Math]::Min($display.Count, $size.Height - 19))
            $offset = Get-TuiScrollOffset -Count $display.Count -Selected $index -Visible $visible
            for ($i = $offset; $i -lt ($offset + $visible) -and $i -lt $display.Count; $i++) {
                $entry = $display[$i]
                if ($entry.Kind -eq 'header') {
                    $body.Add((New-TuiTextLine -Text ('  ' + $entry.Text) -Fg $entry.Role -Bold $true))
                } elseif ($entry.Kind -eq 'option') {
                    $badge = ''
                    $rightText = Get-SafetyText -Safety $entry.Option.Safety
                    if ($entry.Option.Safety -eq 'Lanjutan') {
                        $badge = T 'category_risky_badge'
                        $rightText = ''
                    }
                    $body.Add((New-TuiMenuLine -Label (Get-OptionName -Option $entry.Option) -Selected ($i -eq $index) -Width $width -Right $rightText -Badge $badge))
                } else {
                    $body.Add((New-TuiMenuLine -Label $entry.Text -Selected ($i -eq $index) -Width $width))
                }
            }
            if ($display.Count -gt $visible) {
                $body.Add((New-TuiTextLine -Text ('  ' + ($offset + 1) + '-' + [Math]::Min($offset + $visible, $display.Count) + '/' + $display.Count) -Fg 'dim'))
            }
        }
        if ($risky.Count -gt 0) {
            Add-TuiWrappedText -List $body -Text (T 'run_risky_warning_fmt' $risky.Count) -Width $width -Fg 'danger' -Prefix '  '
        }
        if (-not $script:State.DryRun -and -not $script:IsAdmin) {
            Add-TuiWrappedText -List $body -Text (T 'run_admin_warning') -Width $width -Fg 'warning' -Prefix '  '
        }
        $hints = @(
            @('Up/Down', (T 'hint_move')),
            @('Enter', (T 'hint_run')),
            @('Esc', (T 'hint_back'))
        )
        $lines = New-TuiScreen -Title (T 'run_title') -Subtitle (T 'run_subtitle') -Body $body.ToArray() -Hints $hints
        Write-TuiFrame -Lines $lines
        $key = Read-TuiKey
        if ($key.Name -eq 'CtrlC' -or $key.Name -eq 'Escape') { return }
        if ($key.Name -eq 'Up') {
            $next = $index - 1
            while ($next -ge 0 -and $display.Count -gt 0 -and $display[$next].Kind -eq 'header') { $next-- }
            if ($next -ge 0) { $index = $next }
            continue
        }
        if ($key.Name -eq 'Down') {
            $next = $index + 1
            while ($next -lt $display.Count -and $display[$next].Kind -eq 'header') { $next++ }
            if ($next -lt $display.Count) { $index = $next }
            continue
        }
        if ($key.Name -eq 'Enter') {
            if ($selectedOptions.Count -eq 0 -and $script:State.CustomFolders.Count -eq 0) {
                Show-TuiInfo -Title (T 'run_title') -Message (T 'run_no_selection') -Kind 'warning'
                continue
            }
            if ($risky.Count -gt 0) {
                $allowed = Show-TuiRiskyGate -Risky $risky
                if (-not $allowed) {
                    Set-TuiToast (T 'risky_cancel') 'warning'
                    continue
                }
            }
            if ($script:State.DryRun) {
                $confirmed = Show-TuiConfirm -Title (T 'run_dry_confirm_title') -Message ((T 'run_dry_confirm_msg') + ' ' + (T 'run_dry_note'))
                if (-not $confirmed) {
                    Set-TuiToast (T 'run_cancelled') 'warning'
                    continue
                }
            } else {
                $message = (T 'run_active_msg') + ' ' + (T 'run_active_confirm')
                $confirmed = Show-TuiConfirm -Title (T 'run_active_title') -Message $message -RequireY $true
                if (-not $confirmed) {
                    Set-TuiToast (T 'run_cancelled') 'warning'
                    continue
                }
            }
            Invoke-ExecutionFlow
            return
        }
    }
}

function Invoke-ExecutionFlow {
    $tasks = @(New-TuiExecutionTasks)
    if ($tasks.Count -eq 0) {
        Show-TuiInfo -Title (T 'run_title') -Message (T 'exec_no_tasks') -Kind 'warning'
        return
    }
    $wantedLog = $script:State.Logging
    $logInit = Initialize-LogFile
    if (-not $logInit.Ok -and $wantedLog) {
        Show-TuiInfo -Title (T 'settings_log') -Message $logInit.Message -Kind 'warning'
    }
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

    if ($script:State.RestorePoint -and -not $script:State.DryRun) {
        Show-TuiWorkingScreen -Message (T 'exec_restore_wait')
        $restore = Invoke-RestorePoint
        if ($restore.Ok) {
            Write-CleanerLog $restore.Message 'OK'
        } else {
            Write-CleanerLog $restore.Message 'WARN'
            $continueRun = Show-TuiConfirm -Title (T 'exec_restore_fail') -Message ($restore.Message + ' ' + (T 'exec_restore_continue')) -RequireY $true
            if (-not $continueRun) {
                Write-CleanerLog (T 'log_restore_failed_stop') 'WARN'
                Show-TuiInfo -Title (T 'exec_restore_fail') -Message (T 'exec_restore_failed_stop') -Kind 'warning'
                return
            }
        }
    } elseif ($script:State.RestorePoint) {
        Write-CleanerLog (T 'msg_dry_run_skip_restore')
    }

    $freeBefore = Get-FreeSpaceMB
    $started = Get-Date
    $note = T 'run_dry_note'
    if (-not $script:State.DryRun) { $note = T 'run_active_note' }
    $index = 0
    while ($index -lt $tasks.Count) {
        $tasks[$index].Status = 'RUNNING'
        Show-TuiExecutionScreen -Tasks $tasks -Current $index -Note $note
        try {
            if ($tasks[$index].Kind -eq 'option') {
                $result = Invoke-OptionAction -Option $tasks[$index].Option -DryRun $script:State.DryRun
            } else {
                $result = Invoke-CustomFolderTask -Path $tasks[$index].Path -DryRun $script:State.DryRun
            }
        } catch {
            $result = New-ActionResult 'GAGAL' (T 'msg_exception_fmt' $_.Exception.Message)
        }
        $tasks[$index].Status = $result.Status
        $tasks[$index].Detail = $result.Detail
        if ($tasks[$index].Kind -eq 'option') {
            Write-CleanerLog (T 'log_task_fmt' $tasks[$index].Option.Id (Get-StatusText -Status $result.Status) $result.Detail)
        } else {
            Write-CleanerLog (T 'log_folder_fmt' $tasks[$index].Path (Get-StatusText -Status $result.Status) $result.Detail)
        }
        $index++
        $displayIndex = $index
        if ($displayIndex -ge $tasks.Count) { $displayIndex = $tasks.Count - 1 }
        Show-TuiExecutionScreen -Tasks $tasks -Current $displayIndex -Note $note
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
    $logPath = $script:LogFilePath
    if ([string]::IsNullOrWhiteSpace($logPath)) { $logPath = '' }
    Show-TuiResultScreen -Tasks $tasks -Duration $duration -FreeBefore $freeBefore -FreeAfter $freeAfter -LogPath $logPath
    $script:LogFilePath = $null
}

# ============================================================================
# APPLICATION BOOTSTRAP
# ============================================================================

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
    $scriptPath = $PSCommandPath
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

function Invoke-JunkCleaner {
    if (-not $script:TestMode -and ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected)) {
        Write-Error (T 'start_requires_console')
        return
    }
    Initialize-CleanerApp
    Initialize-TuiConsole
    try {
        if (-not $script:IsAdmin) {
            $choice = Show-SessionScreen
            if ($choice -eq 'exit' -or $choice -eq 'elevated') { return }
        }
        $running = $true
        while ($running) {
            $action = Show-MainScreen
            switch ($action) {
                'presets' { Show-PresetScreen }
                'categories' { Show-CategoryScreen }
                'search' { Show-SearchScreen }
                'custom' { Show-CustomScreen }
                'settings' { Show-SettingsScreen }
                'run' { Show-RunScreen }
                'quit' { $running = $false }
            }
        }
    } finally {
        Restore-TuiConsole
    }
    Write-Host (T 'goodbye')
}

# ============================================================================
# ENTRY POINT
# ============================================================================

Invoke-JunkCleaner
