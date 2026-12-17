# Apollo Korean

Standalone Korean UI overlay for Apollo + Apollo-Reborn. No fork, Theos,
Substrate or network dependency at runtime. The pinned reference is
[v1.15.11_4.2.1](https://github.com/Apollo-Reborn/Apollo-Reborn/releases/tag/v1.15.11_4.2.1),
NOEXTENSIONS. Its thin arm64 `Payload/Apollo.app/Apollo` and Info.plist
both specify iOS 15.0. `Base.lproj` only contains the launch storyboard;
the app-root `Localizable.strings` is an empty binary plist.

## Build and inject

Use an Apple Silicon or Intel Mac with Xcode (device SDK and an iPhone simulator
runtime), Python 3, cyan (tested with 1.4.4), ldid, curl, zip and unzip.

```sh
make build
make test
scripts/inject_ipa.sh /absolute/path/to/original.ipa /absolute/path/to/new.ipa
```

With no arguments the injector downloads the pinned release to a temporary
directory and writes `build/Apollo-Korean.ipa`. Set `TMPDIR` to choose a
scratch directory. The destination must not already exist. Start each time
with a clean upstream IPA, not the output of a prior injection. Rebuild
after editing the dictionary. Only use trusted packages.

`make build` creates `build/ApolloKorean.dylib` and
`build/ApolloKorean.bundle/ko.json`. cyan puts the dylib in `Frameworks/`
and the resource in the app root. cyan emits a weak load, so the script
promotes only `@rpath/ApolloKorean.dylib` to `LC_LOAD_DYLIB`, re-signs the
main binary ad hoc with ldid, then verifies the archived load command, dylib
and resource bytes. This is not device signing: sign the complete IPA with
your normal sideloading tool before installation. Assumes a thin 64-bit
Apollo binary and the `Apollo.app/Apollo` layout; recheck for new releases.

`make test` validates the dictionary and compiles the same Objective-C hooks
into a headless UIKit runner. It uses `simctl spawn --standalone` on an
available iPhone simulator (override with `SIMULATOR_UDID`). It does not
start the Simulator GUI or install Apollo. Tested with iOS 26.5 and Xcode's
27.3 SDK. It checks public properties and settings views, not screenshots.

## GitHub Actions

`ci.yml` checks the dictionary, scripts and workflow safety on Linux for
pushes and pull requests to `main`. Run `build-ipa.yml` manually or push a
`v*` tag for the dylib, bundle and injected IPA. One macOS job builds,
tests and injects. After 45 seconds queued, a Linux watchdog moves the same
commit and options to the next pool (`macos-latest` → `macos-26-intel` →
`macos-15` → `macos-latest`). After three moves the last run waits.

## Extract candidates for an update

Use a separate scratch directory for large downloads:

```sh
S=$(mktemp -d "${TMPDIR:-/tmp}/apollo-source.XXXXXXXX")
tag=v1.15.11_4.2.1
asset=Apollo-Reborn-4.2.1-NOEXTENSIONS.ipa
curl -fsSL "https://codeload.github.com/Apollo-Reborn/Apollo-Reborn/tar.gz/refs/tags/$tag" -o "$S/source.tar.gz"
tar xzf "$S/source.tar.gz" -C "$S" '*/src/*'
curl -fsSL "https://github.com/Apollo-Reborn/Apollo-Reborn/releases/download/$tag/$asset" -o "$S/input.ipa"
scripts/extract_strings.py "$S/Apollo-Reborn-${tag#v}/src" "$S/input.ipa"
```

Compare `data/extracted_strings.json` with the previous version. Sorted sets
separate Apollo `__cstring` candidates, the native settings crawl index,
Reborn settings/alerts/menus, bundle resources and controller names found
in the executable and Reborn dylib. Source scanning covers `.h`, `.m`,
`.xm` and `.swift`. This is a review list, not a translation table:
line-based literal selection misses concatenation, some Swift small
strings and multiline constructs, and includes non-UI strings. Never
bulk-import it.

## Scope and dictionary

`resources/ko.json` contains three exact English → Korean maps (`chrome`,
`settings`, `reborn`) sharing one key space. Use unique nonempty keys
and preserve ordered printf placeholders. `durations` uses one `#` for
one run of ASCII digits; no substring replacement, arbitrary regex, or
runtime printf evaluation. Rendered durations are restricted to
`ApolloAutomaticBackupViewController`. Run `make test` after changes.

The constructor loads the immutable JSON once from the app root or next to
the dylib. Set `ApolloKoreanEnabled` (default true) or
`ApolloKoreanLogMissing` (default false) in the app's standard
`NSUserDefaults`, then relaunch. Debug logging is limited to unmatched
constant strings, not dynamic text.

* Global title hooks require constant NSString provenance except for matching
  slots in Apollo's five-item tab bar and fixed profile or sort segment sets.
  The Account slot preserves the active username; if Reborn's username
  accessor is unavailable it leaves that slot alone. Dynamic navigation
  titles stay untouched. Main-bundle lookup requires a matching resolved
  value and key. Direct Reborn title and bundle reads retain command and
  profile matching text. The About rows `Feature Requests` and `Bug Reports`
  stay English because Reborn routes taps by the visible label.
* No global UILabel or UIButton hook. Layout walks are restricted by the
  nearest controller's exact runtime name. Examples: native
  `Apollo.SettingsViewController`, `Apollo.SettingsGeneralViewController`,
  `Apollo.SettingsAppearanceViewController`; Reborn `CustomAPIViewController`,
  `ApolloActionMenuEditorViewController`, `TranslationSettingsViewController`
  and `ApolloSetupDetails`. Only native fixed primary cell labels accept
  nonliteral exact matches. Fields, text views, search bars, collections
  and embedded controllers are excluded. `Apollo.SettingsFiltersViewController`,
  `Apollo.FlairAlertController`, account switchers and arbitrary subclasses
  of `ApolloSettingsFormViewController` are not blanket-approved.
* No post, comment, web view, attributed-string, model or translation-engine
  hooks. No navigation-bar or Liquid Glass styling changes.

## Device checks still needed

On each upstream update check English-keyed settings search and routing
(especially App Icon, Feature Requests and Bug Reports), action identity,
ApolloTranslation, navigation/tab rendering under Liquid Glass, table
reuse, and user names or posts matching dictionary keys. UIKit can display
internal cached titles without calling getters. Reborn may read a translated
settings label when routing by English text. Headless tests cannot establish
these host-specific paths or exhaustive content isolation.
