# Apollo Korean (`apollo-ko`)

[Apollo](https://apolloapp.io/) + [Apollo-Reborn](https://github.com/Apollo-Reborn/Apollo-Reborn)을 포크하지 않고 한국어 UI로 덮어씌우는 독립 iOS dylib 프로젝트입니다. Theos·Substrate·외부 네트워크 의존성 없이 순수 Xcode `clang`과 Objective-C 런타임만으로 빌드됩니다.

기준 업스트림 릴리즈는 [v1.15.11_4.2.1](https://github.com/Apollo-Reborn/Apollo-Reborn/releases/tag/v1.15.11_4.2.1)(NOEXTENSIONS)입니다. `Payload/Apollo.app/Apollo`(thin arm64)와 `Info.plist`의 최소 지원 버전은 iOS 15.0이며, `Base.lproj`에는 런치 스토리보드만 있고 앱 루트의 `Localizable.strings`는 빈 바이너리 plist입니다.

## AltStore Classic · SideStore · Feather 설치

첫 릴리스가 게시된 뒤 아래 주소 중 **하나만** 앱의 소스 목록에 추가하세요. 두 버전은 번들 ID가 같아 동시에 설치할 수 없습니다.

- **No Extensions** (무료 Apple ID 권장): 위젯과 확장 기능을 제거해 App ID 1개만 사용합니다.
  `https://raw.githubusercontent.com/oneulddu/apollo-ko/main/apps_noext.json`
- **Full**: 위젯과 확장 기능을 모두 포함합니다.
  `https://raw.githubusercontent.com/oneulddu/apollo-ko/main/apps.json`

각 소스는 해당 IPA를 처음 배포할 때 생성됩니다. 설치 도구에서 서명한 뒤 사용하세요. 직접 설치하려면 [릴리스](https://github.com/oneulddu/apollo-ko/releases)에서 IPA와 같은 이름의 `.sha256` 파일을 받아 무결성을 확인할 수 있습니다.

## 빌드 및 IPA 주입

Apple Silicon 또는 Intel Mac에 Xcode(iPhoneOS SDK 및 iPhone Simulator 런타임), Python 3, `cyan`(1.4.4 검증), `ldid`, `curl`, `zip`, `unzip`이 필요합니다.

```sh
make build
make test
scripts/inject_ipa.sh /절대/경로/원본.ipa /절대/경로/출력.ipa
```

- 인자를 생략하고 `scripts/inject_ipa.sh`만 실행하면 기준 릴리즈 IPA를 임시 디렉터리에 내려받아 `build/Apollo-Korean.ipa`로 생성합니다. 임시 경로는 `TMPDIR`로 지정할 수 있습니다.
- 출력 경로 파일은 미리 존재하지 않아야 하며, 이미 주입된 IPA가 아닌 **깨끗한 업스트림 IPA**를 입력으로 사용하세요.
- 번역 사전(`resources/ko.json`)을 수정한 뒤에는 반드시 `make build`를 다시 실행해야 합니다.
- `make build`는 `build/ApolloKorean.dylib`와 `build/ApolloKorean.bundle/ko.json`을 생성합니다. `cyan`이 dylib을 `Frameworks/`에, 리소스를 앱 루트에 넣을 때 weak load(`LC_LOAD_WEAK_DYLIB`)로 기록하므로, 스크립트가 `@rpath/ApolloKorean.dylib`만 강한 의존성(`LC_LOAD_DYLIB`)으로 승격하고 `ldid`로 메인 바이너리를 ad-hoc 재서명한 뒤 아카이브 내 로드 커맨드·dylib·사전 바이트 일치를 검증합니다.
- 이 과정은 기기 배포 서명이 아니므로, 실제 iPhone에 설치하기 전에 사용 중인 사이드로딩 도구(AltStore, SideStore, Feather 등)로 전체 IPA를 서명해야 합니다.
- `make test`는 사전 무결성 검사(`tests/test_dictionary.py`)와 함께 동일한 Objective-C 훅을 headless UIKit 테스트 러너로 빌드해 `simctl spawn --standalone`으로 실행합니다(`SIMULATOR_UDID`로 대상 시뮬레이터 지정 가능). Simulator GUI를 띄우거나 Apollo 앱을 설치하지 않으며, Apple Silicon(arm64)과 Intel(x86_64) 호스트 시뮬레이터를 모두 지원합니다.

## GitHub Actions

- **CI** (`ci.yml`): `main` 푸시·PR에서 Ubuntu로 사전과 설치 소스 생성기, 셸·파이썬 문법, 워크플로우 권한과 액션 SHA를 검사합니다. `main` 푸시로 IPA 빌드가 시작되지는 않습니다.
- **Watch Apollo-Reborn** (`watch-upstream.yml`): 6시간마다(UTC 0·6·12·18시) 또는 수동 실행 시 Ubuntu에서 최신 업스트림 릴리스를 확인합니다. 두 IPA가 모두 올라왔고, 동일 태그 또는 해당 태그로 시작하는 `-ko.` 릴리스가 없으며 대기·실행 중인 빌드도 없을 때만 `main`에서 두 버전의 빌드와 게시를 요청합니다.
- **Build & Inject Apollo Korean** (`build-ipa.yml`): macOS 잡 하나에서 `make build`와 `make test`를 한 번씩 실행합니다. dylib과 번들을 `ApolloKorean-<버전>.zip`으로 묶고 선택한 IPA에 주입해 `Apollo-Korean-release` 아티팩트에 저장합니다.
  - 병렬로 실행되는 Linux 워치독(`runner-watchdog`)이 macOS 잡의 큐 대기를 감시해 **45초 이상 배정되지 않으면** 같은 커밋 SHA와 입력 옵션으로 다음 러너 풀(`macos-latest` → `macos-26-intel` → `macos-15` → `macos-latest`, 최대 3회 이동)에 자동 재디스패치하고 대기 중인 이전 실행을 취소합니다.

### 수동 릴리스

1. GitHub **Actions → Build & Inject Apollo Korean → Run workflow**에서 `main`을 선택합니다.
2. `upstream_tag`에 Apollo-Reborn 태그(예: `v1.15.11_4.2.1`)를 넣고 `variant`를 `both`(기본), `noextensions`, `full` 중에서 선택합니다.
3. 아티팩트만 필요하면 기본값으로 실행합니다. 게시하려면 `publish_release`를 켭니다. `release_tag`가 비어 있으면 태그와 릴리스에서 아직 사용하지 않은 가장 작은 양의 정수 `N`으로 `<upstream_tag>-ko.N`을 만듭니다. `v`로 시작하는 태그를 직접 지정하면 해당 릴리스를 만들거나 같은 이름의 첨부 파일을 교체합니다.

`v*` 태그를 푸시해도 해당 태그 그대로 두 버전을 게시합니다. 새 업스트림 버전에는 `v1.15.11_4.2.1-ko.1`처럼 업스트림 태그를 앞에 붙이세요. 밑줄이 없는 태그는 기준 업스트림 `v1.15.11_4.2.1`을 사용합니다.

Ubuntu 게시 잡은 IPA·ZIP과 각 파일의 SHA-256을 릴리스에 올린 뒤 변경된 소스만 `main`에 반영합니다. 주입된 IPA의 `Info.plist`에서 읽은 버전·빌드 번호 쌍이나 다운로드 주소가 같으면 기존 항목을 갱신하고, 새 버전은 맨 앞에 추가합니다. 릴리스 게시 후 소스 푸시만 실패한 경우 같은 `release_tag`와 옵션으로 수동 실행하세요.

## 업스트림 업데이트 시 문자열 후보 추출

대용량 다운로드는 별도 임시 디렉터리에서 진행합니다.

```sh
S=$(mktemp -d "${TMPDIR:-/tmp}/apollo-source.XXXXXXXX")
tag=v1.15.11_4.2.1
asset=Apollo-Reborn-4.2.1-NOEXTENSIONS.ipa
curl -fsSL "https://codeload.github.com/Apollo-Reborn/Apollo-Reborn/tar.gz/refs/tags/$tag" -o "$S/source.tar.gz"
tar xzf "$S/source.tar.gz" -C "$S" '*/src/*'
curl -fsSL "https://github.com/Apollo-Reborn/Apollo-Reborn/releases/download/$tag/$asset" -o "$S/input.ipa"
scripts/extract_strings.py "$S/Apollo-Reborn-${tag#v}/src" "$S/input.ipa"
```

이전 버전의 `data/extracted_strings.json`과 diff를 비교해 새로 추가된 UI 문자열을 검토합니다. 이 파일은 Apollo `__cstring` 후보, 네이티브 설정 인덱스, Reborn 설정·알림·메뉴, 번들 리소스, 컨트롤러 목록을 분류한 검토용 목록이며 비UI 문자열도 포함되므로 절대 일괄 자동 반영하지 마세요.

## 번역 범위 및 사전 구조

`resources/ko.json`은 하나의 키 공간을 공유하는 정확 매칭 그룹 3개(`chrome`, `settings`, `reborn`)와 기간 패턴 그룹(`durations`)으로 구성됩니다.

- 모든 키는 비어 있지 않고 전체 그룹에서 중복이 없어야 하며, `printf` 플레이스홀더(`%@`, `%ld` 등)의 순서와 개수를 원문과 일치시켜야 합니다.
- `durations`는 ASCII 숫자 구간 하나를 `#` 하나로 표기하며, `ApolloAutomaticBackupViewController`에서만 적용됩니다. 수정 후에는 `make test`로 검증하세요.
- 생성자(`__attribute__((constructor))`)가 앱 루트 또는 dylib 옆 경로에서 불변 JSON 사전을 한 번만 로드합니다. 앱의 표준 `NSUserDefaults`에서 `ApolloKoreanEnabled`(기본값 `true`)로 켜고 끌 수 있으며, `ApolloKoreanLogMissing`(기본값 `false`)을 켜면 사전에 없는 상수 문자열 로그를 출력합니다.

### 유저 콘텐츠 보호 원칙
- **UI 크롬 보호**: 전역 타이틀 훅은 상수 `NSString`만 허용하며, 예외적으로 Apollo 기본 5개 탭 슬롯과 고정 프로필/정렬 세그먼트에만 비리터럴(Swift 브릿지) 매칭을 허용합니다. `Account` 탭은 활성 사용자 이름을 그대로 유지하고, 동적 내비게이션 타이틀은 건드리지 않습니다.
- **Reborn 내부 로직 보존**: `ApolloReborn.dylib`에서 직접 호출하는 타이틀·메인 번들 조회는 원문 영어를 유지해 명령 식별과 프로필 단축키(`Hidden & Deleted`, `Recently Read`)가 깨지지 않게 합니다. `Settings → About`의 `Feature Requests`와 `Bug Reports`도 Reborn이 표시 라벨로 라우팅하므로 영어를 유지합니다.
- **전역 `UILabel`/`UIButton` 훅 미사용**: 레이아웃 순회는 가장 가까운 뷰컨트롤러의 정확한 런타임 클래스명 allowlist(`Apollo.SettingsViewController`, `Apollo.SettingsGeneralViewController`, `CustomAPIViewController`, `TranslationSettingsViewController`, `ApolloSetupDetails` 등) 안에서만 동작합니다. 입력칸·검색바·컬렉션 뷰·하위 임베디드 컨트롤러는 제외하며, 게시글·댓글·웹뷰·`NSAttributedString`·`ApolloTranslation` 엔진은 일절 후킹하지 않습니다.

## 실기기 확인 체크리스트

업스트림 새 버전을 적용하거나 실제 iPhone에 설치한 뒤에는 아래 항목을 확인하세요.

- 영어 라벨 기반 설정 검색 및 라우팅(특히 `App Icon`, `Feature Requests`, `Bug Reports`)
- `Apollo-Reborn` 액션 메뉴 식별, 프로필 단축키(`Hidden & Deleted`, `Recently Read`), `ApolloTranslation` 호환성
- iOS 26+ Liquid Glass 환경의 내비게이션·하단 탭 렌더링과 테이블 셀 재사용
- 사전 키와 우연히 같은 이름의 서브레딧·사용자명·게시글이 원문 그대로 유지되는지 여부
