<h1 align="center">File Cleaner</h1>

<p align="center">
  <strong>터미널 UI를 갖춘 안전하고 투명한 Windows 정크 파일 정리 도구.</strong>
</p>

<p align="center">
  <a href="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml"><img src="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI 상태"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/latest"><img src="https://img.shields.io/github/v/release/aimannly/file-cleaner?display_name=tag" alt="최신 릴리스"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4"><img src="https://img.shields.io/badge/version-1.2.4-blue.svg" alt="버전 1.2.4"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT 라이선스"></a>
  <a href="pyproject.toml"><img src="https://img.shields.io/badge/python-3.12%2B-blue.svg" alt="Python 3.12 이상"></a>
  <img src="https://img.shields.io/badge/platform-Windows-0078D6.svg" alt="Windows">
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.id.md">Bahasa Indonesia</a> ·
  <a href="README.vi.md">Tiếng Việt</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.es.md">Español</a> ·
  <strong>한국어</strong>
</p>

<p align="center">
  <img src="images/01-main-100x30.png" alt="File Cleaner 메인 화면" width="900">
</p>

File Cleaner는 Python과 [Textual](https://textual.textualize.io/)로 만든 Windows
정리 도구입니다. 임시 파일, 캐시, 로그를 삭제하고, 검증된 명령으로 프로그램을
제거하며, 제거 프로그램이 남긴 파일을 정리하고, 고아 서비스와 예약 작업을
찾아냅니다. 모든 삭제 작업은 dry-run, 명시적 확인, 시스템 복원 지점, 그리고
실패를 성공으로 표현하지 않는 보고서로 보호됩니다.

> [!WARNING]
> File Cleaner는 파일과 레지스트리 키를 영구적으로 삭제합니다. 먼저 dry-run을
> 실행하고 요약을 신중히 읽은 뒤, 중요한 항목은 백업하세요.

## 목차

- [v1.2.4의 새로운 점](#v124의-새로운-점)
- [기능](#기능)
- [스크린샷](#스크린샷)
- [요구 사항](#요구-사항)
- [설치](#설치)
  - [독립 실행 파일](#독립-실행-파일)
  - [소스에서 실행](#소스에서-실행)
- [사용법](#사용법)
- [키보드 단축키](#키보드-단축키)
- [정리 흐름](#정리-흐름)
- [프로그램, 잔여 파일 및 고아 서비스](#프로그램-잔여-파일-및-고아-서비스)
- [안전 모델](#안전-모델)
- [보고서](#보고서)
- [독립 실행 파일 빌드](#독립-실행-파일-빌드)
- [개발](#개발)
- [프로젝트 구조](#프로젝트-구조)
- [제한 사항](#제한-사항)
- [기여](#기여)
- [라이선스](#라이선스)

## v1.2.4의 새로운 점

버전 1.2.4는 보안 강화 릴리스입니다.

- **서비스를 중지할 수 없으면 Catroot2 작업을 중단합니다.** `cryptsvc`가
  존재하지만 중지하거나 상태를 조회할 수 없으면 `catroot2` 이름 변경이 명확한
  오류와 함께 취소됩니다. 실행 중 중지된 서비스는 그대로 복원됩니다.
- **Explorer 캐시 삭제는 fail-closed 방식입니다.** Explorer가 실행 중이고 닫을
  수 없으면 캐시 파일을 하나도 삭제하지 않으며, 부분 결과를 만드는 대신 옵션이
  실패합니다.
- **중첩된 PyInstaller 런타임을 보호합니다.** 실행 중인 `_MEIPASS` 번들을 재귀
  삭제의 모든 노드에서 확인하므로 대상 아래에 중첩된 `_MEI...` 폴더는 삭제되지
  않습니다.
- **고아 오탐을 줄였습니다.** 서비스와 작업은 실행 파일이 확실히 없을 때만
  고아로 간주됩니다. 접근 오류, 오프라인 드라이브, 확인할 수 없는 계정별
  환경 변수는 삭제 대상으로 제안되지 않고 검증 불가 항목으로 건너뜁니다.
- **시스템 루트는 카탈로그 대상이 아닙니다.** Windows, Program Files,
  ProgramData와 정확히 일치하는 경로는 `check_catalog_target()`에서 거부되며,
  정상적인 하위 폴더는 계속 허용됩니다.
- **프로필 폴더 문서가 더 명확해졌습니다.** 프로필 하위 폴더에 대한 Custom
  Folder 규칙이 정확히 문서화되었으며 동작은 변경되지 않았습니다.

독립 실행 파일과 릴리스 아카이브는 `v1.2.4` 태그에서 빌드되며, 아카이브에는
`FileCleaner.exe`만 포함됩니다.

## 기능

**정리**

- **8개 카테고리의 검토된 52개 대상**과 일반적인 경우를 위한 4개 프리셋.
- **Dry-run 우선.** `D`를 눌러 파일을 전혀 건드리지 않고 삭제될 항목을 정확히
  확인하세요.
- **실수로 삭제하지 않음.** 실제 실행에는 명시적 확인이 필요하며 고급 옵션에는
  직접 입력하는 확인 토큰이 필요합니다.
- **시스템 복원 지점**은 삭제 작업 전에 생성하고 검증합니다. 생성에 실패하면
  위험을 명시적으로 수락하지 않는 한 정리가 중지됩니다.
- **사용자 지정 폴더 검증.** 절대 경로만 허용하며 와일드카드, `..`, UNC 경로,
  보호된 시스템/프로필 폴더, junction/symlink 체인을 허용하지 않습니다.
- **선택 프로필**은 선택 사항을 저장하고 복원하며, 프로필을 불러올 때 폴더를
  다시 검증합니다.
- **읽기 전용 크기 검사**를 실행 전에 수행하고 결과에 여유 공간 변화를
  표시합니다.
- **정직한 보고서**를 TXT, CSV, JSON, 독립 HTML 형식으로 제공합니다.

**프로그램, 잔여 파일 및 고아 항목**

- **설치된 프로그램 브라우저** (`U`): 레지스트리 및 Appx 항목을 필터, 새로
  고침, dry-run 제거 미리보기와 함께 탐색합니다.
- **검증된 제거 명령.** `UninstallString`을 Windows 인용 규칙에 따라 인수
  벡터로 분석하며 셸을 사용하지 않습니다. MSI 명령은 `msiexec /x {GUID}`로
  정규화됩니다.
- **제거 후 잔여 파일 정리**: 설치 폴더와 제거 레지스트리 키를 정리하며, 키를
  삭제하기 전에 `.reg` 백업을 만듭니다.
- **최선 노력 3회 덮어쓰기**를 잔여 파일에 적용하며, 제한 사항은 UI에
  표시됩니다.
- **다음 재시작 시 삭제**를 위해 잠긴 파일을 `MoveFileExW`로 예약합니다.
- **고아 서비스 및 작업** (`O`): 대상 실행 파일이 확실히 없는 서비스와 예약
  작업을 `.reg`/`.xml` 백업 및 삭제 후 검증과 함께 정리합니다. 검증할 수 없는
  대상은 건너뜁니다.
- **삭제 전 백업.** 모든 삭제 단계는 레지스트리 키 또는 작업 XML을 먼저
  내보내며, 백업이 실패하면 첫 삭제 전에 전체 작업을 중단합니다.

**터미널 UI**

- **테마** 실시간 미리보기 지원.
- **인도네시아어 및 영어** 인터페이스 (`L`).
- **도움말 오버레이** (`?`)로 모든 단축키 표시.
- **최소 크기 보호**: 60x20 셀 미만이면 읽기 쉬운 안내 메시지를 표시합니다.

## 스크린샷

| 메인 (100x30) | 테마 선택기 | 사용자 지정 폴더 |
| --- | --- | --- |
| ![메인 화면](images/01-main-100x30.png) | ![테마 선택기](images/02-theme-picker-100x30.png) | ![사용자 지정 폴더](images/03-custom-folders-100x30.png) |

| Dry-run 요약 | 활성 실행 확인 | 메인 (60x20) | 너무 작음 (50x16) |
| --- | --- | --- | --- |
| ![Dry-run 요약](images/04-run-summary-100x30.png) | ![활성 실행 확인](images/05-active-confirm-100x30.png) | ![60x20 메인 화면](images/06-main-60x20.png) | ![터미널이 너무 작음](images/07-too-small-50x16.png) |

## 요구 사항

- Windows 10 또는 11.
- 최소 60x20 셀의 터미널. 그보다 작으면 UI가 차단 안내를 표시합니다.
- **독립 실행 파일:** Python 설치가 필요 없습니다.
- **소스에서 실행:** Python 3.12 이상과 `textual`(자동 설치됨).
- 시스템 전체 대상, 프로그램 제거, 서비스/작업 정리에는 **관리자 권한**을
  권장합니다. File Cleaner는 스스로 권한을 상승시키지 않으며 대신 오류를
  보고합니다.
- PyInstaller 6.22 이상은 실행 파일을 빌드할 때만 필요합니다.

## 설치

### 독립 실행 파일

1. [v1.2.4 릴리스](https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4)
   (또는 [최신 릴리스](https://github.com/aimannly/file-cleaner/releases/latest))를
   엽니다.
2. `FileCleaner-windows-x64.zip`을 다운로드하고 `FileCleaner.exe`를 압축
   해제합니다.
3. Windows Terminal, PowerShell 또는 다른 터미널에서 실행합니다.

현재 릴리스는 v1.2.4입니다. `FileCleaner.exe --version`으로 확인하세요. 아카이브에는
실행 파일만 들어 있으며(약 14 MB) 서명되지 않았으므로 Windows SmartScreen이 첫
실행 시 경고할 수 있습니다. **More info → Run anyway**를 선택하세요.

### 소스에서 실행

```powershell
git clone https://github.com/aimannly/file-cleaner.git
cd file-cleaner
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -e ".[dev]"
```

`textual`이 유일한 런타임 종속성이며, `pytest`는 `dev` extra로 설치됩니다.

## 사용법

```powershell
python app.py
# 또는 패키지 설치 후:
file-cleaner
# 또는:
python -m filecleaner
```

환경 설정(언어, 테마, 저장된 프로필)은
`%LOCALAPPDATA%\FileCleaner\prefs.json`에 저장됩니다. 보고서와 레지스트리/작업
백업은 `%LOCALAPPDATA%\FileCleaner\reports` 아래에 기록됩니다.

## 키보드 단축키

**메인 화면**

| 키 | 동작 |
| --- | --- |
| `Up` / `Down` | 현재 포커스된 목록에서 이동 |
| `Tab` | 패널 간 포커스 전환 |
| `Space` / `Enter` | 강조된 옵션 선택/해제 |
| `P` | 선택 프리셋 적용 |
| `M` | 선택 프로필(적용, 저장, 삭제) |
| `U` | 설치된 프로그램 |
| `O` | 고아 서비스 및 작업 |
| `L` | 언어 전환(인도네시아어 / 영어) |
| `T` | 테마 선택(실시간 미리보기) |
| `A` | 사용자 지정 폴더 추가 |
| `Del` | 강조된 사용자 지정 폴더 제거 |
| `D` | **dry-run** 검토 및 시작 |
| `R` | **실제 실행** 검토 및 시작 |
| `?` | 도움말 오버레이(`Esc`, `?`, `Q`로 닫기) |
| `Q` | 종료 |
| `Esc` | 뒤로 / 취소 |

**실행 요약 및 결과**

| 키 | 동작 |
| --- | --- |
| `S` | 실행 전 크기 검사(읽기 전용) |
| `Enter` | 시작 또는 대화 상자 후 계속 |
| `O` | 완료된 실행 후 보고서 폴더 열기 |
| `?` | 도움말 오버레이 |

**설치된 프로그램**

| 키 | 동작 |
| --- | --- |
| `Enter` | 선택한 프로그램의 제거 미리보기 열기 |
| `F` | 이름/게시자 필터로 포커스 이동 |
| `R` | 설치된 프로그램 다시 검색 |
| `Esc` | 뒤로 |
| `?` | 도움말 오버레이 |

제거 미리보기에서는 확인 전까지 아무것도 실행되지 않습니다. 제거가 성공하면
`L`을 눌러 잔여 파일을 검색하세요.

**프로그램 잔여 파일**

| 키 | 동작 |
| --- | --- |
| `Space` | 항목 선택 또는 선택 해제 |
| `X` | 선택한 폴더의 3회 덮어쓰기 켜기/끄기 |
| `B` | 선택한 파일을 다음 재시작 시 삭제하도록 예약 |
| `D` | 선택한 항목 삭제 |
| `R` | 다시 검색 |
| `Esc` | 뒤로 |
| `?` | 도움말 오버레이 |

**고아 서비스 및 작업**

| 키 | 동작 |
| --- | --- |
| `Space` | 항목 선택 또는 선택 해제 |
| `D` | 선택한 서비스/작업 삭제 |
| `R` | 다시 검색 |
| `Esc` | 뒤로 |
| `?` | 도움말 오버레이 |

메인 화면 하단에는 시스템 드라이브의 여유 공간이 표시됩니다. 실행 요약에는
사용자 지정 폴더가 있는 드라이브가 추가되고, 결과에는 실행 전후 스냅샷과 여유
공간 변화가 표시됩니다.

## 정리 흐름

1. 카탈로그 옵션을 선택하거나 사용자 지정 폴더를 추가합니다.
2. `D`를 눌러 미리 봅니다. Dry-run은 아무것도 삭제하지 않고 삭제될 항목을
   보고합니다.
3. 실제 실행은 `R`을 누릅니다. 영구 삭제 경고를 확인해야 합니다.
4. 고급 옵션을 선택한 경우 요청된 확인 토큰을 입력합니다.
5. 삭제 전에 시스템 복원 지점을 만들고 검증합니다. 생성에 실패하면 복원
   지점 없이 계속하는 것을 명시적으로 수락하지 않는 한 정리가 중지됩니다.
6. 옵션에 서비스 중지가 필요하면 삭제 직전에 수행됩니다. 서비스를 중지할 수
   없으면 해당 옵션의 파일을 건드리지 않고 실패하며, 이미 중지된 서비스는 다시
   시작됩니다.
7. 실행이 끝나면 결과와 보고서가 표시됩니다.

사용자 지정 폴더는 폴더 자체가 아니라 폴더의 **내용**을 삭제합니다.
`D:\Temp` 같은 최상위 폴더는 추가 확인이 필요합니다. 사용자 지정 폴더는 `M`으로
선택 사항을 프로필에 저장하지 않는 한 현재 세션에만 유지됩니다.

## 프로그램, 잔여 파일 및 고아 서비스

### 설치된 프로그램

`U`를 눌러 레지스트리와 Appx가 보고하는 내용을 탐색합니다. 레지스트리 항목은
분석된 명령, 게시자, 버전, 크기, 설치 위치가 포함된 dry-run 미리보기를 엽니다.
MSI 명령은 `msiexec /x {GUID}`로 표시됩니다. 제거 프로그램은 명시적 확인 후에만
실행되며 시스템 복원 지점을 먼저 시도합니다. 실패하면 계속하기 전에 사용자에게
묻습니다.

제거 프로그램이 끝나면 File Cleaner는 레지스트리 항목이 여전히 있는지 확인하고
종료 코드를 정직하게 보고합니다(Windows 재시작이 필요한 3010 및 1641 코드
포함). Appx 제거는 아직 지원되지 않으며 Appx 항목은 참고용으로만 표시됩니다.

### 프로그램 잔여 파일

제거에 성공한 뒤 `L`을 눌러 프로그램이 남긴 설치 폴더와 제거 레지스트리 키를
검색합니다. 제거할 항목을 선택한 다음:

- `X`는 폴더 항목에 **3회 덮어쓰기**를 활성화합니다. 덮어쓰기는 삭제 전에 각
  파일을 덮어쓰고 플러시하지만 SSD, copy-on-write 파일 시스템, 저널링/컨트롤러
  캐시에서 물리적 삭제를 보장하지는 않습니다.
- `B`는 일반 파일을 `MoveFileExW`로 다음 재시작 시 삭제하도록 예약합니다. 폴더와
  레지스트리 키는 이 방식으로 예약할 수 없습니다.
- `D`는 선택한 항목을 삭제합니다. 선택한 모든 레지스트리 키는 먼저 `.reg`
  파일로 내보내지며, 백업이나 재검증이 하나라도 실패하면 **아무것도 삭제되지
  않습니다**. 삭제 전에 복원 지점을 시도합니다.

### 고아 서비스 및 작업

`O`를 눌러 대상 실행 파일(공유 `svchost` 서비스의 경우 서비스 DLL)이 확실히
없는 서비스와 예약 작업을 검색합니다. 검색은 읽기 전용입니다. 접근 오류,
오프라인 드라이브, 확인할 수 없는 계정별 변수 때문에 검증할 수 없는 대상은
고아로 표시되지 않고 건너뜁니다.

선택한 항목은 삭제 전에 백업됩니다. 서비스 키는 `.reg`로, 예약 작업은 작업
XML로 내보냅니다. 백업이 하나라도 실패하면 항목을 삭제하지 않습니다. 서비스는
`sc.exe delete`, 작업은 `schtasks /Delete /F`로 제거하고 결과를 사후 검증합니다.
작업 XML 백업은 UTF-16과 BOM을 사용하며, 이는 Task Scheduler가
`schtasks /Create /XML`로 허용하는 형식입니다.

서비스 및 작업 삭제에는 관리자 권한 터미널이 필요합니다. 없으면 File Cleaner는
성공한 척하지 않고 경고를 표시하고 실패를 보고합니다.

## 안전 모델

- Dry-run은 읽기 전용입니다.
- 실제 실행에는 명시적 확인이 필요합니다.
- 고급 옵션에는 직접 입력하는 확인 토큰이 필요합니다.
- 시스템 복원 지점 생성은 삭제 전에 시도하고 검증합니다.
- 레지스트리 키와 작업 XML은 삭제 전에 내보내지며, 백업 실패 시 삭제 전에 전체
  작업을 중단합니다.
- 애플리케이션은 권한 상승/UAC 프롬프트를 절대 트리거하지 않습니다. 관리자
  권한이 필요한 옵션은 조용히 성공한 척하지 않고 오류로 실패합니다.
- 서비스 중지 실패 시 해당 옵션의 삭제를 건너뛰고 이미 중지된 서비스를 다시
  시작합니다. 서비스가 없는 경우는 경고에 불과합니다.
- Reparse point(junction/symlink)는 링크로만 제거하고 절대 따라가지 않으므로
  삭제 대상을 다른 곳으로 돌릴 수 없습니다.
- 재귀 삭제는 실행 중인 PyInstaller 런타임에 대해 모든 노드를 검사하므로
  애플리케이션이 자신의 활성 파일을 삭제할 수 없습니다.
- Windows, Program Files, ProgramData의 정확한 루트는 카탈로그 대상으로
  거부되며 유효한 하위 폴더는 계속 허용됩니다.
- 읽기 전용 파일은 PowerShell의 `-Force`처럼 권한을 한 번 재시도합니다.
- 사용자가 입력한 폴더 경로는 셸 명령에 절대 삽입되지 않습니다.
- 테스트는 임시 폴더와 가짜 시스템/서비스/복원 지점 제공자를 사용하며 실제
  사용자 데이터를 절대 삭제하지 않습니다.

일부 카탈로그 대상은 관리자 권한 없이 실행할 때 `Access is denied`를 보고할 수
있습니다(예: `C:\Windows\Prefetch`). 이는 예상된 동작이며 빈 대상이 아니라
실패로 보고됩니다.

## 보고서

완료된 각 정리 실행은 보고서 폴더에 UTF-8 `.txt`, `.csv`, `.json`, `.html`
보고서를 작성합니다. HTML 보고서는 인라인 CSS를 사용하는 독립 파일이며 스크립트가
없고 모든 동적 값이 HTML 이스케이프됩니다. 결과 화면에서 `O`를 눌러 보고서
폴더를 여세요.

보고서 작성 실패는 결과 화면에 표시되지만 정리 결과를 숨기지 않습니다. 실패한
대상, 건너뛴 대상, 복원 지점 문제는 성공으로 보고하지 않고 정직하게 기록됩니다.

## 독립 실행 파일 빌드

PyInstaller는 선택 사항이며 독립 빌드에만 필요합니다.

```powershell
python -m pip install -e ".[build]"
.\build.ps1
```

`build.ps1`은 `FileCleaner.spec`을 실행하고 `dist\FileCleaner.exe`를
생성합니다. Spec은 `filecleaner/ui/app.tcss`, Textual 데이터 파일 및 메타데이터,
Textual의 지연 로드 위젯 및 드라이버 모듈을 번들합니다. 실행 파일은 서명되지
않았으므로 Windows SmartScreen이 첫 실행 시 경고할 수 있습니다.

CI 워크플로는 모든 `v*` 태그에 대해 `windows-latest`에서 동일한 spec을 빌드하고
`FileCleaner.exe`만 포함한 `FileCleaner-windows-x64.zip`을 GitHub Release에
첨부합니다.

## 개발

```powershell
# 전체 테스트 스위트 실행
.\.venv\Scripts\python.exe -m pytest -q

# 패키지 및 도구 컴파일 검사
.\.venv\Scripts\python.exe -m compileall -q filecleaner tests tools app.py
```

테스트 스위트는 카탈로그 충실도, 경로 검증, 가짜 객체를 사용한 엔진 dry-run 및
실제 실행, 크기 검사, 디스크 스냅샷, 보고서 형식(HTML 포함), 환경 설정 및
프로필, 현지화, 선택 로직, 제거 계획 및 검증, 잔여 파일 및 고아 정리, 덮어쓰기,
그리고 헤드리스 Textual 화면(`App.run_test`)을 다룹니다.

파괴적 M3/M4 리허설은 수동 도구이며 pytest에 포함되지 않습니다. 이 도구는 직접
만든 객체만 건드립니다. 임시 폴더 트리, 고유한 `HKCU` 제거 키, 일회용 예약
작업을 생성하고 실패한 경우에도 다시 제거합니다.

```powershell
.\.venv\Scripts\python.exe tools\rehearsal_m3_m4.py --yes
```

`--keep`을 추가하면 샌드박스와 백업을 검사할 수 있습니다. 관리자 권한 터미널이
없으면 서비스 및 재시작 삭제 검사는 건너뜀으로 보고됩니다. 실행 전에 도구의
docstring을 읽으세요.

GitHub Actions(`.github/workflows/ci.yml`)는 `main` 푸시, 풀 리퀘스트, 버전
태그, 수동 실행에 대해 Windows 및 Python 3.12와 3.13에서 테스트 스위트와
바이트 컴파일 검사를 실행합니다.

## 프로젝트 구조

```
app.py                  런처 (filecleaner.__main__:main에 위임)
FileCleaner.spec        독립 실행 파일용 PyInstaller spec
build.ps1               로컬 one-file 빌드 래퍼
tools/                  수동 리허설 도구 (패키지에 포함되지 않음)
filecleaner/
  __main__.py           콘솔 진입점 (file-cleaner / python -m filecleaner)
  catalog.py            52개 옵션, 8개 카테고리, 4개 프리셋
  selection.py          UI와 엔진이 공유하는 선택 상태
  models.py             계획/보고서/결과 데이터클래스
  disk.py               읽기 전용 디스크 공간 검사
  safety.py             경로 검증 및 보호된 루트 검사
  fsops.py              삭제 기본 연산 (reparse point, 읽기 전용 재시도)
  shred.py              최선 노력 덮어쓰기 후 삭제
  services.py           캐시 폴더 잠금 해제 시 사용하는 서비스 제어
  restore.py            복원 지점 제공자 (Windows에서 PowerShell 기반)
  engine/               순수 Python 실행 엔진 (run_plan, estimate_plan)
  report.py             TXT/CSV/JSON/HTML 보고서 렌더링
  prefs.py              JSON 환경 설정 및 선택 프로필
  i18n.py               인도네시아어/영어 문자열 및 카탈로그 텍스트
  uninstall.py          프로그램 검색 및 검증된 제거 계획
  uninstaller.py        계획 실행 및 사후 레지스트리 검증
  leftovers.py          잔여 파일 검색, 백업, 덮어쓰기, 삭제, 재부팅 예약
  orphans.py            고아 서비스/작업 검색, 백업, 삭제, 검증
  system.py             주입 가능한 인터페이스 뒤의 Windows API
  ui/                   Textual 화면, 대화 상자, 도움말, 테마, TCSS
tests/                  Pytest 스위트 (fixture와 가짜 객체만 사용)
images/                 README 스크린샷 (PNG)
```

## 제한 사항

- 런타임 동작은 Windows 전용입니다. UI는 다른 플랫폼에서도 가져올 수 있지만
  Windows 전용 정리 작업은 사용할 수 없습니다.
- Appx 제거는 아직 지원되지 않으며 Appx 패키지는 참고용으로만 나열됩니다.
- 시스템 복원 지점은 시스템 보호가 활성화되어 있어야 하며 보통 관리자 권한이
  필요합니다. 실패는 표시되고 계속하기 전에 확인을 요구합니다.
- 서비스/작업 정리와 일부 시스템 대상은 관리자 권한 터미널이 필요합니다.
  File Cleaner는 스스로 권한을 상승시키지 않습니다.
- 덮어쓰기는 최선 노력 방식입니다. SSD, copy-on-write 파일 시스템, 저널링,
  컨트롤러 캐시는 이전 블록을 보존할 수 있습니다.
- 독립 `FileCleaner.exe`는 서명되지 않았으므로 SmartScreen이 첫 실행 시 경고할 수
  있습니다.

## 기여

이슈와 풀 리퀘스트를 환영합니다. 테스트 스위트를 녹색으로 유지하고, 테스트에는
가짜 시스템 제공자를 사용하며, 빌드 산출물이나 로컬 전용 파일을 커밋하지
마세요. 풀 리퀘스트를 열기 전에 `pytest -q`와 컴파일 검사를 실행하세요.

## 라이선스

[MIT](LICENSE) © 2026 mantly.

File Cleaner는 있는 그대로 제공되며 보증이 없습니다. 삭제하는 내용에 대한 책임은
사용자에게 있습니다. Dry-run을 검토하고 백업을 보관하세요.
