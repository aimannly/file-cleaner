<h1 align="center">File Cleaner</h1>

<p align="center">
  <strong>Công cụ dọn dẹp tệp rác Windows an toàn, minh bạch với giao diện terminal.</strong>
</p>

<p align="center">
  <a href="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml"><img src="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml/badge.svg?branch=main" alt="Trạng thái CI"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/latest"><img src="https://img.shields.io/github/v/release/aimannly/file-cleaner?display_name=tag" alt="Bản phát hành mới nhất"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4"><img src="https://img.shields.io/badge/version-1.2.4-blue.svg" alt="Phiên bản 1.2.4"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="Giấy phép MIT"></a>
  <a href="pyproject.toml"><img src="https://img.shields.io/badge/python-3.12%2B-blue.svg" alt="Python 3.12 trở lên"></a>
  <img src="https://img.shields.io/badge/platform-Windows-0078D6.svg" alt="Windows">
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.id.md">Bahasa Indonesia</a> ·
  <strong>Tiếng Việt</strong> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <img src="images/01-main-100x30.png" alt="Màn hình chính của File Cleaner" width="900">
</p>

File Cleaner là công cụ dọn dẹp cho Windows được xây dựng bằng Python và
[Textual](https://textual.textualize.io/). Công cụ xóa tệp tạm, bộ nhớ đệm và
nhật ký; gỡ cài đặt chương trình bằng lệnh đã được xác thực; dọn dẹp phần còn
sót lại sau khi gỡ cài đặt; và tìm các service cùng scheduled task mồ côi. Mọi
thao tác xóa đều được bảo vệ bởi dry-run, xác nhận rõ ràng, System Restore
point và báo cáo không bao giờ trình bày thất bại như thành công.

> [!WARNING]
> File Cleaner xóa tệp và khóa registry vĩnh viễn. Hãy bắt đầu bằng dry-run, đọc
> kỹ phần tóm tắt và sao lưu những dữ liệu quan trọng.

## Mục lục

- [Có gì mới trong v1.2.4](#có-gì-mới-trong-v124)
- [Tính năng](#tính-năng)
- [Ảnh chụp màn hình](#ảnh-chụp-màn-hình)
- [Yêu cầu](#yêu-cầu)
- [Cài đặt](#cài-đặt)
  - [Tệp thực thi độc lập](#tệp-thực-thi-độc-lập)
  - [Từ mã nguồn](#từ-mã-nguồn)
- [Cách sử dụng](#cách-sử-dụng)
- [Phím tắt bàn phím](#phím-tắt-bàn-phím)
- [Quy trình dọn dẹp](#quy-trình-dọn-dẹp)
- [Chương trình, tệp sót lại và dịch vụ mồ côi](#chương-trình-tệp-sót-lại-và-dịch-vụ-mồ-côi)
- [Mô hình an toàn](#mô-hình-an-toàn)
- [Báo cáo](#báo-cáo)
- [Xây dựng tệp thực thi độc lập](#xây-dựng-tệp-thực-thi-độc-lập)
- [Phát triển](#phát-triển)
- [Cấu trúc dự án](#cấu-trúc-dự-án)
- [Hạn chế](#hạn-chế)
- [Đóng góp](#đóng-góp)
- [Giấy phép](#giấy-phép)

## Có gì mới trong v1.2.4

Phiên bản 1.2.4 là bản phát hành tăng cường an toàn:

- **Catroot2 dừng lại khi service không thể dừng.** Nếu `cryptsvc` tồn tại
  nhưng không thể dừng hoặc truy vấn, thao tác đổi tên `catroot2` bị hủy với
  lỗi rõ ràng; các service đã dừng trong lượt chạy vẫn được khôi phục.
- **Xóa bộ nhớ đệm Explorer theo nguyên tắc fail-closed.** Nếu Explorer đang
  chạy và không thể đóng, không tệp bộ nhớ đệm nào bị xóa; tùy chọn sẽ thất bại
  thay vì tạo kết quả dở dang.
- **Bảo vệ runtime PyInstaller lồng nhau.** Gói `_MEIPASS` đang chạy được kiểm
  tra tại mọi nút trong quá trình xóa đệ quy, vì vậy thư mục `_MEI...` nằm lồng
  bên dưới mục tiêu không bao giờ bị xóa.
- **Giảm dương tính giả với orphan.** Service và task chỉ được coi là orphan khi
  tệp thực thi của chúng chắc chắn không tồn tại; lỗi truy cập, ổ đĩa ngoại tuyến
  và biến môi trường dành riêng cho tài khoản không thể phân giải sẽ bị bỏ qua
  vì không thể xác minh, thay vì được đưa ra để xóa.
- **Thư mục gốc hệ thống không phải mục tiêu catalog.** Các đường dẫn trùng
  khớp chính xác với Windows, Program Files và ProgramData bị từ chối bởi
  `check_catalog_target()`; các thư mục con hợp lệ vẫn được phép.
- **Tài liệu về thư mục hồ sơ rõ ràng hơn.** Quy tắc Custom Folder cho thư mục
  con trong hồ sơ người dùng đã được ghi chú chính xác; hành vi không thay đổi.

Tệp thực thi độc lập và kho lưu trữ phát hành được xây dựng từ thẻ `v1.2.4`, và
kho lưu trữ chỉ chứa `FileCleaner.exe`.

## Tính năng

**Dọn dẹp**

- **52 mục tiêu đã được rà soát trong 8 danh mục**, cùng 4 preset cho các
  trường hợp phổ biến.
- **Dry-run trước tiên.** Nhấn `D` để xem chính xác những gì sẽ bị xóa mà không
  chạm vào bất kỳ tệp nào.
- **Không xóa nhầm.** Lượt chạy thật yêu cầu xác nhận rõ ràng, và các tùy chọn
  nâng cao yêu cầu nhập mã xác nhận.
- **System Restore point** được tạo và xác minh trước thao tác xóa. Nếu tạo
  thất bại, quá trình dọn dẹp dừng lại trừ khi bạn chấp nhận rủi ro một cách rõ
  ràng.
- **Thư mục tùy chỉnh được xác thực.** Chỉ chấp nhận đường dẫn tuyệt đối, không
  có wildcard, không có `..`, không có đường dẫn UNC, không phải thư mục hệ
  thống/hồ sơ được bảo vệ và không có chuỗi junction/symlink.
- **Hồ sơ lựa chọn** lưu và khôi phục lựa chọn của bạn; thư mục được xác thực
  lại khi tải hồ sơ.
- **Quét kích thước chỉ đọc** trước khi chạy, kèm thay đổi dung lượng trống
  trong kết quả.
- **Báo cáo trung thực** dưới dạng TXT, CSV, JSON và HTML độc lập.

**Chương trình, tệp sót lại và orphan**

- **Trình duyệt chương trình đã cài đặt** (`U`) cho các mục registry và Appx,
  có bộ lọc, làm mới và xem trước gỡ cài đặt dạng dry-run.
- **Lệnh gỡ cài đặt được xác thực.** `UninstallString` được phân tích thành
  vector đối số theo quy tắc trích dẫn của Windows — không qua shell — và lệnh
  MSI được chuẩn hóa thành `msiexec /x {GUID}`.
- **Dọn dẹp tệp sót lại** sau khi gỡ cài đặt: thư mục cài đặt và khóa registry
  gỡ cài đặt, với bản sao lưu `.reg` trước khi xóa bất kỳ khóa nào.
- **Ghi đè 3 lượt best-effort** cho tệp sót lại, với các hạn chế được nêu rõ
  trong giao diện.
- **Xóa khi khởi động lại lần sau** thông qua `MoveFileExW` đối với tệp vẫn
  đang bị khóa.
- **Service và task mồ côi** (`O`): service và scheduled task có tệp thực thi
  mục tiêu chắc chắn không tồn tại, được dọn dẹp với bản sao lưu `.reg`/`.xml`
  và xác minh sau khi xóa. Các mục tiêu không thể xác minh sẽ bị bỏ qua.
- **Sao lưu trước khi xóa.** Mỗi bước xóa đều xuất khóa registry hoặc XML task
  trước, và hủy toàn bộ thao tác trước lần xóa đầu tiên nếu sao lưu thất bại.

**Giao diện terminal**

- **Chủ đề** với xem trước trực tiếp.
- **Giao diện tiếng Indonesia và tiếng Anh** (`L`).
- **Lớp phủ trợ giúp** (`?`) liệt kê mọi phím tắt.
- **Bảo vệ kích thước tối thiểu** với thông báo dễ đọc khi dưới 60x20 ô.

## Ảnh chụp màn hình

| Màn hình chính (100x30) | Chọn chủ đề | Thư mục tùy chỉnh |
| --- | --- | --- |
| ![Màn hình chính](images/01-main-100x30.png) | ![Chọn chủ đề](images/02-theme-picker-100x30.png) | ![Thư mục tùy chỉnh](images/03-custom-folders-100x30.png) |

| Tóm tắt dry-run | Xác nhận chạy thật | Màn hình chính (60x20) | Quá nhỏ (50x16) |
| --- | --- | --- | --- |
| ![Tóm tắt dry-run](images/04-run-summary-100x30.png) | ![Xác nhận chạy thật](images/05-active-confirm-100x30.png) | ![Màn hình chính ở 60x20](images/06-main-60x20.png) | ![Terminal quá nhỏ](images/07-too-small-50x16.png) |

## Yêu cầu

- Windows 10 hoặc 11.
- Terminal tối thiểu 60x20 ô; giao diện hiển thị thông báo chặn khi nhỏ hơn.
- **Tệp thực thi độc lập:** không cần cài Python.
- **Từ mã nguồn:** Python 3.12 trở lên và `textual` (được cài tự động).
- **Quyền Administrator** được khuyến nghị cho các mục tiêu toàn hệ thống, gỡ
  cài đặt chương trình và dọn dẹp service/task. File Cleaner không bao giờ tự
  yêu cầu nâng quyền; công cụ báo lỗi thay thế.
- PyInstaller 6.22 trở lên, chỉ cần khi xây dựng tệp thực thi.

## Cài đặt

### Tệp thực thi độc lập

1. Mở [bản phát hành v1.2.4](https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4)
   (hoặc [bản phát hành mới nhất](https://github.com/aimannly/file-cleaner/releases/latest)).
2. Tải xuống `FileCleaner-windows-x64.zip` và giải nén `FileCleaner.exe`.
3. Chạy từ Windows Terminal, PowerShell hoặc terminal khác.

Bản phát hành hiện tại là v1.2.4; chạy `FileCleaner.exe --version` để xác nhận.
Kho lưu trữ chỉ chứa tệp thực thi (khoảng 14 MB). Tệp chưa được ký số nên
Windows SmartScreen có thể cảnh báo lần đầu: chọn **More info → Run anyway**.

### Từ mã nguồn

```powershell
git clone https://github.com/aimannly/file-cleaner.git
cd file-cleaner
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -e ".[dev]"
```

`textual` là phụ thuộc runtime duy nhất; `pytest` được cài qua extra `dev`.

## Cách sử dụng

```powershell
python app.py
# hoặc, sau khi cài package:
file-cleaner
# hoặc:
python -m filecleaner
```

Tùy chọn (ngôn ngữ, chủ đề, hồ sơ đã lưu) được lưu tại
`%LOCALAPPDATA%\FileCleaner\prefs.json`. Báo cáo và bản sao lưu registry/task
được ghi dưới `%LOCALAPPDATA%\FileCleaner\reports`.

## Phím tắt bàn phím

**Màn hình chính**

| Phím | Hành động |
| --- | --- |
| `Up` / `Down` | Di chuyển trong danh sách đang được chọn |
| `Tab` | Chuyển tiêu điểm giữa các khung |
| `Space` / `Enter` | Bật/tắt tùy chọn đang được đánh dấu |
| `P` | Áp dụng preset lựa chọn |
| `M` | Hồ sơ lựa chọn (áp dụng, lưu, xóa) |
| `U` | Chương trình đã cài đặt |
| `O` | Service và task mồ côi |
| `L` | Chuyển ngôn ngữ (tiếng Indonesia / tiếng Anh) |
| `T` | Chọn chủ đề (xem trước trực tiếp) |
| `A` | Thêm thư mục tùy chỉnh |
| `Del` | Xóa thư mục tùy chỉnh đang được đánh dấu |
| `D` | Xem lại và bắt đầu **dry-run** |
| `R` | Xem lại và bắt đầu **lượt chạy thật** |
| `?` | Lớp phủ trợ giúp (đóng bằng `Esc`, `?` hoặc `Q`) |
| `Q` | Thoát |
| `Esc` | Quay lại / hủy |

**Tóm tắt và kết quả lượt chạy**

| Phím | Hành động |
| --- | --- |
| `S` | Quét kích thước (chỉ đọc) trước khi chạy |
| `Enter` | Bắt đầu hoặc tiếp tục sau hộp thoại |
| `O` | Mở thư mục báo cáo sau khi hoàn tất |
| `?` | Lớp phủ trợ giúp |

**Chương trình đã cài đặt**

| Phím | Hành động |
| --- | --- |
| `Enter` | Mở xem trước gỡ cài đặt của chương trình đã chọn |
| `F` | Chuyển tiêu điểm đến bộ lọc tên/nhà phát hành |
| `R` | Quét lại chương trình đã cài đặt |
| `Esc` | Quay lại |
| `?` | Lớp phủ trợ giúp |

Trong phần xem trước gỡ cài đặt, không có gì chạy trước khi xác nhận. Sau khi
gỡ cài đặt thành công, nhấn `L` để quét tệp sót lại.

**Tệp sót lại của chương trình**

| Phím | Hành động |
| --- | --- |
| `Space` | Chọn hoặc bỏ chọn một mục |
| `X` | Bật/tắt ghi đè 3 lượt cho thư mục đã chọn |
| `B` | Lên lịch xóa tệp đã chọn khi khởi động lại lần sau |
| `D` | Xóa các mục đã chọn |
| `R` | Quét lại |
| `Esc` | Quay lại |
| `?` | Lớp phủ trợ giúp |

**Service và task mồ côi**

| Phím | Hành động |
| --- | --- |
| `Space` | Chọn hoặc bỏ chọn một mục |
| `D` | Xóa service/task đã chọn |
| `R` | Quét lại |
| `Esc` | Quay lại |
| `?` | Lớp phủ trợ giúp |

Chân trang màn hình chính hiển thị dung lượng trống của ổ đĩa hệ thống. Phần
tóm tắt bổ sung các ổ đĩa chứa thư mục tùy chỉnh; kết quả hiển thị ảnh chụp
trước/sau và thay đổi dung lượng trống.

## Quy trình dọn dẹp

1. Chọn các tùy chọn trong catalog và/hoặc thêm thư mục tùy chỉnh.
2. Nhấn `D` để xem trước. Dry-run báo cáo những gì sẽ bị xóa mà không xóa gì.
3. Nhấn `R` để chạy thật. Bạn phải xác nhận cảnh báo xóa vĩnh viễn.
4. Nếu chọn tùy chọn nâng cao, hãy nhập mã xác nhận được yêu cầu.
5. System Restore point được tạo và xác minh trước khi xóa. Nếu tạo thất bại,
   quá trình dọn dẹp dừng lại trừ khi bạn chấp nhận tiếp tục mà không có nó.
6. Nếu tùy chọn cần dừng service, việc đó diễn ra ngay trước khi xóa. Service
   không thể dừng khiến tùy chọn thất bại mà không chạm vào tệp của nó, và các
   service đã dừng sẽ được khởi động lại.
7. Kết quả và báo cáo được hiển thị khi lượt chạy kết thúc.

Thư mục tùy chỉnh xóa **nội dung** của thư mục, không xóa chính thư mục đó. Một
thư mục cấp cao như `D:\Temp` cần xác nhận thêm. Thư mục tùy chỉnh chỉ tồn tại
trong phiên hiện tại trừ khi bạn lưu lựa chọn thành hồ sơ bằng `M`.

## Chương trình, tệp sót lại và dịch vụ mồ côi

### Chương trình đã cài đặt

Nhấn `U` để duyệt những gì registry và Appx báo cáo. Các mục registry mở phần
xem trước dry-run với lệnh đã phân tích, nhà phát hành, phiên bản, kích thước và
vị trí cài đặt. Lệnh MSI được hiển thị dưới dạng `msiexec /x {GUID}`. Trình gỡ
cài đặt chỉ chạy sau xác nhận rõ ràng, và System Restore point được thử trước;
nếu thất bại, bạn sẽ được hỏi trước khi tiếp tục.

Sau khi trình gỡ cài đặt kết thúc, File Cleaner xác minh xem mục registry còn
tồn tại không và báo cáo mã thoát một cách trung thực, bao gồm các mã yêu cầu
khởi động lại Windows (3010 và 1641). Xóa Appx chưa được hỗ trợ; các mục Appx
chỉ được liệt kê để tham khảo.

### Tệp sót lại của chương trình

Sau khi gỡ cài đặt thành công, nhấn `L` để quét thư mục cài đặt và khóa
registry gỡ cài đặt mà chương trình để lại. Chọn những gì bạn muốn xóa, sau đó:

- `X` bật **ghi đè 3 lượt** cho mục thư mục. Ghi đè sẽ ghi lại và flush từng
  tệp trước khi xóa, nhưng không đảm bảo xóa vật lý trên SSD, hệ thống tệp
  copy-on-write hoặc bộ nhớ đệm journaling/controller.
- `B` lên lịch xóa tệp thường khi khởi động lại lần sau bằng `MoveFileExW`.
  Thư mục và khóa registry không thể lên lịch theo cách này.
- `D` xóa các mục đã chọn. Mọi khóa registry được chọn đều được xuất thành tệp
  `.reg` trước; nếu bất kỳ sao lưu hoặc xác thực lại nào thất bại, **không có
  gì bị xóa**. Restore point được thử trước khi xóa.

### Service và task mồ côi

Nhấn `O` để quét các service và scheduled task có tệp thực thi mục tiêu (hoặc,
với service `svchost` dùng chung, là DLL dịch vụ) chắc chắn không tồn tại. Quá
trình quét chỉ đọc. Các mục tiêu không thể xác minh — do lỗi truy cập, ổ đĩa
ngoại tuyến hoặc biến dành riêng cho tài khoản không phân giải được — sẽ bị bỏ
qua thay vì được liệt kê là orphan.

Các mục đã chọn được sao lưu trước khi xóa: xuất `.reg` cho khóa service và XML
task cho scheduled task. Nếu một bản sao lưu thất bại, không mục nào bị xóa.
Service được xóa bằng `sc.exe delete`, task bằng `schtasks /Delete /F`, và kết
quả được xác minh sau đó. Bản sao lưu XML task dùng UTF-16 kèm BOM, định dạng
Task Scheduler chấp nhận qua `schtasks /Create /XML`.

Việc xóa service và task yêu cầu terminal có quyền Administrator. Nếu không,
File Cleaner hiển thị cảnh báo và báo lỗi thay vì tuyên bố thành công.

## Mô hình an toàn

- Dry-run chỉ đọc.
- Lượt chạy thật yêu cầu xác nhận rõ ràng.
- Tùy chọn nâng cao yêu cầu nhập mã xác nhận.
- System Restore point được thử tạo và xác minh trước khi xóa.
- Khóa registry và XML task được xuất trước khi xóa; sao lưu thất bại sẽ hủy
  toàn bộ thao tác trước khi xóa bất cứ thứ gì.
- Ứng dụng không bao giờ kích hoạt hộp thoại nâng quyền/UAC. Các tùy chọn cần
  quyền Administrator sẽ báo lỗi thay vì âm thầm giả vờ thành công.
- Dừng service thất bại sẽ bỏ qua việc xóa tùy chọn đó và khởi động lại các
  service đã dừng; service không tồn tại chỉ là cảnh báo.
- Reparse point (junction/symlink) được xóa như liên kết và không bao giờ bị
  theo dõi, nên không thể chuyển hướng việc xóa sang nơi khác.
- Xóa đệ quy kiểm tra từng nút so với runtime PyInstaller đang chạy, nên ứng
  dụng không thể xóa tệp đang hoạt động của chính nó.
- Đường dẫn gốc chính xác của Windows, Program Files và ProgramData bị từ chối
  làm mục tiêu catalog; các thư mục con hợp lệ vẫn được phép.
- Tệp chỉ đọc được thử lại quyền một lần, giống `-Force` của PowerShell.
- Đường dẫn thư mục do người dùng cung cấp không bao giờ được đưa vào lệnh
  shell.
- Kiểm thử dùng thư mục tạm và nhà cung cấp hệ thống/service/restore-point giả;
  không bao giờ xóa dữ liệu người dùng thật.

Một số mục tiêu catalog có thể báo `Access is denied` khi ứng dụng không chạy
với quyền Administrator (ví dụ `C:\Windows\Prefetch`). Điều đó là bình thường và
được báo cáo là thất bại, không phải mục tiêu trống.

## Báo cáo

Mỗi lượt dọn dẹp hoàn tất ghi báo cáo UTF-8 `.txt`, `.csv`, `.json` và `.html`
vào thư mục báo cáo. Báo cáo HTML độc lập với CSS nội tuyến và không có script,
mọi giá trị động đều được escape HTML. Nhấn `O` ở màn hình kết quả để mở thư
mục báo cáo.

Lỗi ghi báo cáo được hiển thị ở màn hình kết quả nhưng không bao giờ che giấu
kết quả dọn dẹp. Mục tiêu thất bại, mục tiêu bị bỏ qua và sự cố restore point
được ghi nhận trung thực thay vì báo thành công.

## Xây dựng tệp thực thi độc lập

PyInstaller là tùy chọn và chỉ cần cho bản dựng độc lập:

```powershell
python -m pip install -e ".[build]"
.\build.ps1
```

`build.ps1` chạy `FileCleaner.spec` và ghi `dist\FileCleaner.exe`. Spec đóng gói
`filecleaner/ui/app.tcss`, dữ liệu và metadata của Textual, cùng các module
widget và driver tải lười của Textual. Tệp thực thi chưa được ký số nên Windows
SmartScreen có thể cảnh báo lần đầu.

Quy trình CI xây dựng cùng spec trên `windows-latest` cho mọi thẻ `v*` và đính
kèm `FileCleaner-windows-x64.zip` — chỉ chứa `FileCleaner.exe` — vào GitHub
Release.

## Phát triển

```powershell
# Chạy toàn bộ bộ kiểm thử
.\.venv\Scripts\python.exe -m pytest -q

# Kiểm tra biên dịch package và công cụ
.\.venv\Scripts\python.exe -m compileall -q filecleaner tests tools app.py
```

Bộ kiểm thử bao gồm tính trung thực của catalog, xác thực đường dẫn, chạy engine
dry-run và thật với giả lập, quét kích thước, ảnh chụp ổ đĩa, định dạng báo cáo
(kể cả HTML), tùy chọn và hồ sơ, bản địa hóa, logic lựa chọn, lập kế hoạch và
xác minh gỡ cài đặt, dọn tệp sót lại và orphan, ghi đè, cùng các màn hình
Textual không giao diện (`App.run_test`).

Bài diễn tập phá hủy M3/M4 là công cụ thủ công, không thuộc pytest. Nó chỉ chạm
vào các đối tượng do chính nó tạo: cây thư mục tạm, khóa gỡ cài đặt `HKCU` duy
nhất và scheduled task dùng một lần. Nó tự dọn chúng, kể cả khi thất bại:

```powershell
.\.venv\Scripts\python.exe tools\rehearsal_m3_m4.py --yes
```

Thêm `--keep` để kiểm tra sandbox và bản sao lưu. Nếu không có terminal quyền
Administrator, các kiểm tra service và xóa khi khởi động lại được báo là bỏ
qua. Đọc docstring của công cụ trước khi chạy.

GitHub Actions (`.github/workflows/ci.yml`) chạy bộ kiểm thử và kiểm tra biên
dịch byte trên Windows với Python 3.12 và 3.13 cho push lên `main`, pull
request, thẻ phiên bản và chạy thủ công.

## Cấu trúc dự án

```
app.py                  Trình khởi chạy (ủy quyền cho filecleaner.__main__:main)
FileCleaner.spec        Spec PyInstaller cho tệp thực thi độc lập
build.ps1               Trình bao bọc build một tệp cục bộ
tools/                  Công cụ diễn tập thủ công (không thuộc package)
filecleaner/
  __main__.py           Điểm vào console (file-cleaner / python -m filecleaner)
  catalog.py            52 tùy chọn, 8 danh mục, 4 preset
  selection.py          Trạng thái lựa chọn dùng chung giữa UI và engine
  models.py             Dataclass cho plan/report/result
  disk.py               Kiểm tra dung lượng ổ đĩa chỉ đọc
  safety.py             Xác thực đường dẫn và kiểm tra thư mục gốc được bảo vệ
  fsops.py              Thao tác xóa cơ bản (reparse point, thử lại chỉ đọc)
  shred.py              Ghi đè rồi xóa best-effort
  services.py           Điều khiển service khi thư mục cache được mở khóa
  restore.py            Nhà cung cấp restore point (dùng PowerShell trên Windows)
  engine/               Engine thực thi thuần Python (run_plan, estimate_plan)
  report.py             Kết xuất báo cáo TXT/CSV/JSON/HTML
  prefs.py              Tùy chọn JSON và hồ sơ lựa chọn
  i18n.py               Chuỗi tiếng Indonesia/Anh và văn bản catalog
  uninstall.py          Phát hiện chương trình và kế hoạch gỡ cài đặt đã xác thực
  uninstaller.py        Thực thi kế hoạch và xác minh registry sau đó
  leftovers.py          Quét, sao lưu, ghi đè, xóa, lên lịch tệp sót lại
  orphans.py            Quét, sao lưu, xóa, xác minh service/task mồ côi
  system.py             API Windows sau giao diện có thể tiêm phụ thuộc
  ui/                   Màn hình, hộp thoại, trợ giúp, chủ đề, TCSS của Textual
tests/                  Bộ pytest (chỉ fixture và giả lập)
images/                 Ảnh chụp màn hình README (PNG)
```

## Hạn chế

- Hành vi runtime chỉ dành cho Windows. Giao diện có thể import trên nền tảng
  khác, nhưng các thao tác dọn dẹp đặc thù Windows không khả dụng ở đó.
- Gỡ cài đặt Appx chưa được hỗ trợ; gói Appx chỉ được liệt kê để tham khảo.
- System Restore point yêu cầu System Protection được bật và thường cần quyền
  Administrator. Thất bại được hiển thị và cần xác nhận trước khi tiếp tục.
- Dọn dẹp service/task và một số mục tiêu hệ thống yêu cầu terminal có quyền
  Administrator. File Cleaner không bao giờ tự nâng quyền.
- Ghi đè là best-effort. SSD, hệ thống tệp copy-on-write, journaling và bộ nhớ
  đệm controller có thể giữ lại các khối cũ.
- `FileCleaner.exe` độc lập chưa được ký số nên SmartScreen có thể cảnh báo lần
  đầu.

## Đóng góp

Issue và pull request luôn được hoan nghênh. Vui lòng giữ bộ kiểm thử xanh, dùng
nhà cung cấp hệ thống giả trong kiểm thử và không bao giờ commit sản phẩm build
hoặc tệp cục bộ. Chạy `pytest -q` và kiểm tra biên dịch trước khi mở pull
request.

## Giấy phép

[MIT](LICENSE) © 2026 mantly.

File Cleaner được cung cấp nguyên trạng, không bảo hành. Bạn chịu trách nhiệm về
những gì mình xóa — hãy xem lại dry-run và giữ bản sao lưu.
