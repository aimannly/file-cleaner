<h1 align="center">File Cleaner</h1>

<p align="center">
  <strong>Pembersih file sampah Windows yang aman dan transparan, dengan antarmuka terminal.</strong>
</p>

<p align="center">
  <a href="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml"><img src="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml/badge.svg?branch=main" alt="Status CI"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/latest"><img src="https://img.shields.io/github/v/release/aimannly/file-cleaner?display_name=tag" alt="Rilis terbaru"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4"><img src="https://img.shields.io/badge/version-1.2.4-blue.svg" alt="Versi 1.2.4"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="Lisensi MIT"></a>
  <a href="pyproject.toml"><img src="https://img.shields.io/badge/python-3.12%2B-blue.svg" alt="Python 3.12 atau lebih baru"></a>
  <img src="https://img.shields.io/badge/platform-Windows-0078D6.svg" alt="Windows">
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <strong>Bahasa Indonesia</strong> ·
  <a href="README.vi.md">Tiếng Việt</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <img src="images/01-main-100x30.png" alt="Layar utama File Cleaner" width="900">
</p>

File Cleaner adalah alat pembersih Windows yang dibangun dengan Python dan
[Textual](https://textual.textualize.io/). Aplikasi ini menghapus file
sementara, cache, dan log; melakukan uninstall program melalui perintah yang
sudah divalidasi; membersihkan sisa file yang ditinggalkan uninstaller; serta
menemukan service dan scheduled task yatim. Setiap tindakan destruktif dijaga
dengan dry-run, konfirmasi eksplisit, System Restore point, dan laporan yang
tidak pernah menyajikan kegagalan sebagai keberhasilan.

> [!WARNING]
> File Cleaner menghapus file dan registry key secara permanen. Mulailah dengan
> dry-run, baca ringkasannya dengan saksama, dan simpan backup untuk hal penting.

## Daftar isi

- [Apa yang baru di v1.2.4](#apa-yang-baru-di-v124)
- [Fitur](#fitur)
- [Tangkapan layar](#tangkapan-layar)
- [Persyaratan](#persyaratan)
- [Instalasi](#instalasi)
  - [Executable mandiri](#executable-mandiri)
  - [Dari source](#dari-source)
- [Penggunaan](#penggunaan)
- [Pintasan keyboard](#pintasan-keyboard)
- [Alur pembersihan](#alur-pembersihan)
- [Program, sisa file, dan service yatim](#program-sisa-file-dan-service-yatim)
- [Model keamanan](#model-keamanan)
- [Laporan](#laporan)
- [Build executable mandiri](#build-executable-mandiri)
- [Pengembangan](#pengembangan)
- [Struktur proyek](#struktur-proyek)
- [Batasan](#batasan)
- [Kontribusi](#kontribusi)
- [Lisensi](#lisensi)

## Apa yang baru di v1.2.4

Versi 1.2.4 adalah rilis pengerasan keamanan:

- **Catroot2 dibatalkan saat service gagal dihentikan.** Jika `cryptsvc` ada
  tetapi tidak bisa dihentikan atau dicek statusnya, rename `catroot2`
  dibatalkan dengan error yang jelas; service yang sempat dihentikan tetap
  dipulihkan.
- **Penghapusan cache Explorer bersifat fail-closed.** Jika Explorer berjalan
  dan tidak bisa ditutup, tidak ada file cache yang dihapus; opsi gagal alih-alih
  menghasilkan hasil sebagian.
- **Runtime PyInstaller bersarang dilindungi.** Bundle `_MEIPASS` yang sedang
  berjalan diperiksa di setiap node penghapusan rekursif, sehingga folder
  `_MEI...` yang bersarang di bawah target tidak pernah dihapus.
- **Lebih sedikit false positive orphan.** Service dan task dianggap orphan
  hanya jika executable-nya benar-benar hilang; error akses, drive offline, dan
  variabel akun-spesifik yang tidak terselesaikan dilewati sebagai tidak bisa
  diverifikasi alih-alih ditawarkan untuk dihapus.
- **Root sistem bukan target katalog.** Kecocokan persis untuk Windows, Program
  Files, dan ProgramData ditolak oleh `check_catalog_target()`; subfolder yang
  sah tetap diizinkan.
- **Dokumentasi folder profil lebih jelas.** Aturan Custom Folder untuk subfolder
  profil kini didokumentasikan dengan akurat; perilakunya tidak berubah.

Executable mandiri dan arsip rilis dibangun dari tag `v1.2.4`, dan arsipnya
hanya berisi `FileCleaner.exe`.

## Fitur

**Pembersihan**

- **52 target yang telah ditinjau dalam 8 kategori**, dengan 4 preset untuk
  kasus umum.
- **Dry-run lebih dulu.** Tekan `D` untuk melihat persis apa yang akan dihapus
  tanpa menyentuh satu file pun.
- **Tanpa penghapusan tak sengaja.** Run sungguhan memerlukan persetujuan
  eksplisit, dan opsi lanjutan memerlukan token konfirmasi yang diketik.
- **System Restore point** dibuat dan diverifikasi sebelum operasi destruktif.
  Jika pembuatannya gagal, pembersihan berhenti kecuali Anda secara eksplisit
  menerima risikonya.
- **Folder kustom tervalidasi.** Hanya path absolut, tanpa wildcard, tanpa `..`,
  tanpa path UNC, bukan folder sistem/profil yang dilindungi, dan tanpa rantai
  junction/symlink.
- **Profil pilihan** menyimpan dan memulihkan pilihan Anda; folder divalidasi
  ulang saat profil dimuat.
- **Pindai ukuran read-only** sebelum run, plus perubahan ruang kosong pada
  hasil.
- **Laporan jujur** dalam format TXT, CSV, JSON, dan HTML mandiri.

**Program, sisa file, dan orphan**

- **Browser program terpasang** (`U`) untuk entri registry dan Appx, dengan
  filter, refresh, dan pratinjau uninstall dry-run.
- **Perintah uninstall tervalidasi.** `UninstallString` diurai menjadi argument
  vector mengikuti aturan quoting Windows — tanpa shell — dan perintah MSI
  dinormalisasi menjadi `msiexec /x {GUID}`.
- **Pembersihan sisa file** setelah uninstall: folder instalasi dan registry key
  uninstall, dengan backup `.reg` sebelum key apa pun dihapus.
- **Shredding 3-pass best-effort** untuk file sisa, dengan batasannya
  dijelaskan di UI.
- **Hapus saat restart berikutnya** melalui `MoveFileExW` untuk file yang masih
  terkunci.
- **Service dan task yatim** (`O`): service dan scheduled task yang target
  executable-nya benar-benar hilang, dibersihkan dengan backup `.reg`/`.xml` dan
  verifikasi setelah penghapusan. Target yang tidak bisa diverifikasi dilewati.
- **Backup sebelum hapus.** Setiap langkah destruktif mengekspor registry key
  atau XML task terlebih dahulu, dan membatalkan seluruh operasi sebelum
  penghapusan pertama jika backup gagal.

**Antarmuka terminal**

- **Tema** dengan pratinjau langsung.
- **Antarmuka Indonesia dan Inggris** (`L`).
- **Overlay bantuan** (`?`) yang mencantumkan semua pintasan.
- **Penjaga ukuran minimum** dengan pesan yang terbaca di bawah 60x20 sel.

## Tangkapan layar

| Utama (100x30) | Pemilih tema | Folder kustom |
| --- | --- | --- |
| ![Layar utama](images/01-main-100x30.png) | ![Pemilih tema](images/02-theme-picker-100x30.png) | ![Folder kustom](images/03-custom-folders-100x30.png) |

| Ringkasan dry-run | Konfirmasi run aktif | Utama (60x20) | Terlalu kecil (50x16) |
| --- | --- | --- | --- |
| ![Ringkasan dry-run](images/04-run-summary-100x30.png) | ![Konfirmasi run aktif](images/05-active-confirm-100x30.png) | ![Utama pada 60x20](images/06-main-60x20.png) | ![Terminal terlalu kecil](images/07-too-small-50x16.png) |

## Persyaratan

- Windows 10 atau 11.
- Terminal minimal 60x20 sel; UI menampilkan pesan penghalang di bawah ukuran
  itu.
- **Executable mandiri:** tidak perlu instalasi Python.
- **Dari source:** Python 3.12 atau lebih baru dan `textual` (terpasang
  otomatis).
- **Hak Administrator** disarankan untuk target seluruh sistem, uninstall
  program, dan pembersihan service/task. File Cleaner tidak pernah melakukan
  elevasi sendiri; aplikasi melaporkan error sebagai gantinya.
- PyInstaller 6.22 atau lebih baru, hanya untuk membangun executable.

## Instalasi

### Executable mandiri

1. Buka [rilis v1.2.4](https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4)
   (atau [rilis terbaru](https://github.com/aimannly/file-cleaner/releases/latest)).
2. Unduh `FileCleaner-windows-x64.zip` dan ekstrak `FileCleaner.exe`.
3. Jalankan dari Windows Terminal, PowerShell, atau terminal lain.

Rilis saat ini adalah v1.2.4; jalankan `FileCleaner.exe --version` untuk
memastikannya. Arsip hanya berisi executable (sekitar 14 MB). File ini belum
ditandatangani, jadi Windows SmartScreen mungkin memperingatkan saat pertama
dijalankan: pilih **More info → Run anyway**.

### Dari source

```powershell
git clone https://github.com/aimannly/file-cleaner.git
cd file-cleaner
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -e ".[dev]"
```

`textual` adalah satu-satunya dependensi runtime; `pytest` dipasang melalui
extra `dev`.

## Penggunaan

```powershell
python app.py
# atau, setelah paket terpasang:
file-cleaner
# atau:
python -m filecleaner
```

Preferensi (bahasa, tema, profil tersimpan) disimpan di
`%LOCALAPPDATA%\FileCleaner\prefs.json`. Laporan serta backup registry/task
ditulis di bawah `%LOCALAPPDATA%\FileCleaner\reports`.

## Pintasan keyboard

**Layar utama**

| Tombol | Aksi |
| --- | --- |
| `Up` / `Down` | Pindah di daftar yang sedang fokus |
| `Tab` | Pindah fokus antar panel |
| `Space` / `Enter` | Pilih/batal pilih opsi yang disorot |
| `P` | Terapkan preset pilihan |
| `M` | Profil pilihan (terapkan, simpan, hapus) |
| `U` | Program terpasang |
| `O` | Service dan task yatim |
| `L` | Ganti bahasa (Indonesia / Inggris) |
| `T` | Pilih tema (pratinjau langsung) |
| `A` | Tambah folder kustom |
| `Del` | Hapus folder kustom yang disorot |
| `D` | Tinjau dan mulai **dry-run** |
| `R` | Tinjau dan mulai **run sungguhan** |
| `?` | Overlay bantuan (tutup dengan `Esc`, `?`, atau `Q`) |
| `Q` | Keluar |
| `Esc` | Kembali / batal |

**Ringkasan run dan hasil**

| Tombol | Aksi |
| --- | --- |
| `S` | Pindai ukuran (read-only) sebelum run |
| `Enter` | Mulai, atau lanjutkan setelah dialog |
| `O` | Buka folder laporan setelah run selesai |
| `?` | Overlay bantuan |

**Program terpasang**

| Tombol | Aksi |
| --- | --- |
| `Enter` | Buka pratinjau uninstall program yang dipilih |
| `F` | Fokus ke filter nama/publisher |
| `R` | Pindai ulang program terpasang |
| `Esc` | Kembali |
| `?` | Overlay bantuan |

Di pratinjau uninstall, tidak ada yang berjalan sebelum konfirmasi. Setelah
uninstall berhasil, tekan `L` untuk memindai sisa file.

**Sisa file program**

| Tombol | Aksi |
| --- | --- |
| `Space` | Pilih atau batal pilih item |
| `X` | Aktifkan/nonaktifkan shredding 3-pass untuk folder terpilih |
| `B` | Jadwalkan file terpilih untuk dihapus saat restart berikutnya |
| `D` | Hapus item terpilih |
| `R` | Pindai ulang |
| `Esc` | Kembali |
| `?` | Overlay bantuan |

**Service dan task yatim**

| Tombol | Aksi |
| --- | --- |
| `Space` | Pilih atau batal pilih item |
| `D` | Hapus service/task terpilih |
| `R` | Pindai ulang |
| `Esc` | Kembali |
| `?` | Overlay bantuan |

Footer layar utama menampilkan ruang kosong drive sistem. Ringkasan run
menambahkan drive yang berisi folder kustom, dan hasil menampilkan snapshot
sebelum/sesudah serta perubahan ruang kosong.

## Alur pembersihan

1. Pilih opsi katalog dan/atau tambahkan folder kustom.
2. Tekan `D` untuk pratinjau. Dry-run melaporkan apa yang akan dihapus tanpa
   menghapus apa pun.
3. Tekan `R` untuk run sungguhan. Anda harus menyetujui peringatan penghapusan
   permanen.
4. Jika opsi lanjutan dipilih, ketik token konfirmasi yang diminta.
5. System Restore point dibuat dan diverifikasi sebelum penghapusan. Jika
   pembuatannya gagal, pembersihan berhenti kecuali Anda secara eksplisit
   menerima untuk melanjutkan tanpa restore point.
6. Jika opsi memerlukan service dihentikan, hal itu dilakukan tepat sebelum
   penghapusannya. Service yang gagal dihentikan membuat opsi tersebut gagal
   tanpa menyentuh filenya, dan service yang sudah berhenti dijalankan kembali.
7. Hasil dan laporan ditampilkan setelah run selesai.

Folder kustom menghapus **isi** folder, bukan foldernya. Folder level atas
seperti `D:\Temp` memerlukan persetujuan tambahan. Folder kustom hanya bertahan
di sesi saat ini kecuali Anda menyimpan pilihan sebagai profil dengan `M`.

## Program, sisa file, dan service yatim

### Program terpasang

Tekan `U` untuk menelusuri apa yang dilaporkan registry dan Appx. Entri registry
membuka pratinjau dry-run berisi perintah yang diurai, publisher, versi, ukuran,
dan lokasi instalasi. Perintah MSI ditampilkan sebagai `msiexec /x {GUID}`.
Uninstaller hanya berjalan setelah konfirmasi eksplisit, dan System Restore
point dicoba lebih dulu; jika gagal, Anda ditanya sebelum melanjutkan.

Setelah uninstaller selesai, File Cleaner memeriksa apakah entri registry masih
ada dan melaporkan exit code secara jujur, termasuk kode yang memerlukan restart
Windows (3010 dan 1641). Penghapusan Appx belum tersedia; entri Appx hanya
ditampilkan sebagai informasi.

### Sisa file program

Setelah uninstall berhasil, tekan `L` untuk memindai folder instalasi dan
registry key uninstall yang ditinggalkan program. Pilih yang ingin dihapus,
lalu:

- `X` mengaktifkan **shredding 3-pass** untuk item folder. Shredding menimpa
  dan melakukan flush setiap file sebelum menghapusnya, tetapi tidak menjamin
  penghapusan fisik pada SSD, filesystem copy-on-write, atau cache
  journaling/controller.
- `B` menjadwalkan file reguler untuk dihapus saat restart berikutnya dengan
  `MoveFileExW`. Folder dan registry key tidak dapat dijadwalkan dengan cara
  ini.
- `D` menghapus item terpilih. Setiap registry key terpilih diekspor ke file
  `.reg` terlebih dahulu; jika ada backup atau validasi ulang yang gagal,
  **tidak ada yang dihapus**. Restore point dicoba sebelum penghapusan.

### Service dan task yatim

Tekan `O` untuk memindai service dan scheduled task yang target executable-nya
(atau, untuk service `svchost` bersama, service DLL-nya) benar-benar hilang.
Pemindaian bersifat read-only. Target yang tidak bisa diverifikasi — karena
error akses, drive offline, atau variabel akun-spesifik yang tidak
terselesaikan — dilewati alih-alih ditampilkan sebagai orphan.

Item terpilih di-backup sebelum dihapus: ekspor `.reg` untuk key service dan XML
task untuk scheduled task. Jika satu backup gagal, tidak ada item yang dihapus.
Service dihapus dengan `sc.exe delete`, task dengan `schtasks /Delete /F`, dan
hasilnya diverifikasi setelahnya. Backup XML task menggunakan UTF-16 dengan BOM,
format yang diterima Task Scheduler melalui `schtasks /Create /XML`.

Penghapusan service dan task memerlukan terminal dengan hak Administrator.
Tanpanya, File Cleaner menampilkan peringatan dan melaporkan kegagalan alih-alih
mengklaim berhasil.

## Model keamanan

- Dry-run bersifat read-only.
- Run sungguhan memerlukan persetujuan eksplisit.
- Opsi lanjutan memerlukan token konfirmasi yang diketik.
- Pembuatan System Restore point dicoba dan diverifikasi sebelum penghapusan.
- Registry key dan XML task diekspor sebelum penghapusan, dan backup yang gagal
  membatalkan seluruh operasi sebelum ada yang dihapus.
- Aplikasi tidak pernah memicu prompt elevasi/UAC. Opsi yang memerlukan hak
  Administrator gagal dengan error, bukan diam-diam mengklaim berhasil.
- Service yang gagal dihentikan membuat penghapusan opsi tersebut dilewati dan
  service yang sudah berhenti dijalankan kembali; service yang tidak ditemukan
  hanya menjadi peringatan.
- Reparse point (junction/symlink) dihapus sebagai link dan tidak pernah
  diikuti, sehingga tidak dapat mengalihkan penghapusan ke tempat lain.
- Penghapusan rekursif memeriksa setiap node terhadap runtime PyInstaller yang
  sedang berjalan, sehingga aplikasi tidak dapat menghapus file aktifnya
  sendiri.
- Root persis Windows, Program Files, dan ProgramData ditolak sebagai target
  katalog; subfolder yang sah tetap diizinkan.
- File read-only mendapat satu percobaan ulang permission, seperti `-Force` di
  PowerShell.
- Path folder dari pengguna tidak pernah dimasukkan ke perintah shell.
- Tes menggunakan folder sementara dan penyedia sistem/service/restore-point
  palsu; tes tidak pernah menghapus data pengguna nyata.

Beberapa target katalog dapat melaporkan `Access is denied` saat aplikasi tidak
dijalankan sebagai Administrator (misalnya `C:\Windows\Prefetch`). Itu wajar dan
dilaporkan sebagai kegagalan, bukan sebagai target kosong.

## Laporan

Setiap run pembersihan yang selesai menulis laporan UTF-8 `.txt`, `.csv`,
`.json`, dan `.html` ke folder laporan. Laporan HTML bersifat mandiri dengan CSS
inline dan tanpa script, dan setiap nilai dinamis di-escape sebagai HTML. Tekan
`O` di layar hasil untuk membuka folder laporan.

Kegagalan menulis laporan ditampilkan di layar hasil tetapi tidak pernah
menyembunyikan hasil pembersihan. Target yang gagal, target yang dilewati, dan
masalah restore point dicatat secara jujur, bukan dilaporkan sebagai sukses.

## Build executable mandiri

PyInstaller bersifat opsional dan hanya diperlukan untuk build mandiri:

```powershell
python -m pip install -e ".[build]"
.\build.ps1
```

`build.ps1` menjalankan `FileCleaner.spec` dan menulis `dist\FileCleaner.exe`.
Spec tersebut membundel `filecleaner/ui/app.tcss`, data dan metadata Textual,
serta modul widget dan driver Textual yang dimuat secara lazy. Executable belum
ditandatangani, jadi Windows SmartScreen mungkin memperingatkan saat pertama
dijalankan.

Workflow CI membangun spec yang sama di `windows-latest` untuk setiap tag `v*`
dan melampirkan `FileCleaner-windows-x64.zip` — yang hanya berisi
`FileCleaner.exe` — ke GitHub Release.

## Pengembangan

```powershell
# Jalankan seluruh test suite
.\.venv\Scripts\python.exe -m pytest -q

# Pemeriksaan kompilasi paket dan tools
.\.venv\Scripts\python.exe -m compileall -q filecleaner tests tools app.py
```

Test suite mencakup kesetiaan katalog, validasi path, eksekusi engine dry-run
dan nyata dengan fake, pemindaian ukuran, snapshot disk, format laporan
(termasuk HTML), preferensi dan profil, lokalisasi, logika pemilihan, perencanaan
dan verifikasi uninstall, pembersihan sisa file dan orphan, shredding, serta
layar Textual headless (`App.run_test`).

Rehearsal destruktif M3/M4 adalah tool manual, bukan bagian dari pytest. Tool ini
hanya menyentuh objek yang dibuatnya sendiri: pohon folder sementara, key
uninstall `HKCU` unik, dan scheduled task sekali pakai. Semuanya dihapus lagi,
termasuk saat gagal:

```powershell
.\.venv\Scripts\python.exe tools\rehearsal_m3_m4.py --yes
```

Tambahkan `--keep` untuk memeriksa sandbox dan backup. Tanpa terminal dengan
hak Administrator, pemeriksaan service dan reboot-delete dilaporkan sebagai
skipped. Baca docstring tool sebelum menjalankannya.

GitHub Actions (`.github/workflows/ci.yml`) menjalankan test suite dan
pemeriksaan kompilasi byte di Windows dengan Python 3.12 dan 3.13 untuk push ke
`main`, pull request, tag versi, dan dispatch manual.

## Struktur proyek

```
app.py                  Launcher (delegasi ke filecleaner.__main__:main)
FileCleaner.spec        Spec PyInstaller untuk executable mandiri
build.ps1               Wrapper build one-file lokal
tools/                  Tool rehearsal manual (bukan bagian paket)
filecleaner/
  __main__.py           Entry point console (file-cleaner / python -m filecleaner)
  catalog.py            52 opsi, 8 kategori, 4 preset
  selection.py          State pilihan yang dipakai UI dan engine
  models.py             Dataclass plan/report/result
  disk.py               Inspeksi ruang disk read-only
  safety.py             Validasi path dan pemeriksaan root terlindungi
  fsops.py              Primitif penghapusan (reparse point, retry read-only)
  shred.py              Overwrite-lalu-hapus best-effort
  services.py           Kontrol service saat folder cache tidak terkunci
  restore.py            Penyedia restore point (berbasis PowerShell di Windows)
  engine/               Engine eksekusi Python murni (run_plan, estimate_plan)
  report.py             Rendering laporan TXT/CSV/JSON/HTML
  prefs.py              Preferensi JSON dan profil pilihan
  i18n.py               String Indonesia/Inggris dan teks katalog
  uninstall.py          Penemuan program dan rencana uninstall tervalidasi
  uninstaller.py        Eksekusi rencana dan verifikasi registry setelahnya
  leftovers.py          Pindai, backup, shred, hapus, jadwal reboot sisa file
  orphans.py            Pindai, backup, hapus, verifikasi service/task yatim
  system.py             API Windows di balik antarmuka yang dapat di-inject
  ui/                   Layar, dialog, bantuan, tema, TCSS Textual
tests/                  Suite pytest (hanya fixture dan fake)
images/                 Tangkapan layar README (PNG)
```

## Batasan

- Perilaku runtime hanya untuk Windows. UI dapat di-import di platform lain,
  tetapi operasi pembersihan khusus Windows tidak tersedia di sana.
- Uninstall Appx belum tersedia; paket Appx hanya ditampilkan sebagai informasi.
- System Restore point memerlukan System Protection aktif dan biasanya hak
  Administrator. Kegagalan ditampilkan dan memerlukan persetujuan sebelum
  melanjutkan.
- Pembersihan service/task dan beberapa target sistem memerlukan terminal
  dengan hak Administrator. File Cleaner tidak pernah melakukan elevasi sendiri.
- Shredding bersifat best-effort. SSD, filesystem copy-on-write, journaling, dan
  cache controller dapat menyimpan blok lama.
- `FileCleaner.exe` mandiri belum ditandatangani, jadi SmartScreen mungkin
  memperingatkan saat pertama dijalankan.

## Kontribusi

Issue dan pull request diterima. Mohon jaga test suite tetap hijau, gunakan
penyedia sistem palsu di tes, dan jangan pernah meng-commit artefak build atau
file lokal. Jalankan `pytest -q` dan pemeriksaan kompilasi sebelum membuka pull
request.

## Lisensi

[MIT](LICENSE) © 2026 mantly.

File Cleaner disediakan apa adanya, tanpa jaminan. Anda bertanggung jawab atas
apa yang Anda hapus — tinjau dry-run dan simpan backup.
