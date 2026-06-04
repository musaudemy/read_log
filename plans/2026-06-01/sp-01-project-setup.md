---
name: sp-01-project-setup
status: done
created: 2026-06-01
parent: readlog-mvp
---

# SP-01 — Project Setup & Tooling

## Goal
Scaffold the Flutter project, pin all dependencies, establish the feature-first folder
structure, configure lints/formatting, and confirm a debug Android build runs.

## What to read first
- [ ] Parent plan `readlog-mvp.md` (architecture, dependency table)
- [ ] Reference: `~/.claude/skills/flutter/flutter-architecture.md`, `flutter-di.md`

## Preconditions (verify, install if missing)
- `flutter --version` (stable channel) and `flutter doctor` — Android toolchain OK.
- If Flutter not installed → STOP and tell user how to install (don't auto-install SDKs).

## What to create new
- Run `flutter create --org com.readlog --platforms=android,web read_log_app .` *(in repo root; keep portable platforms)*
- `pubspec.yaml` — dependencies (pin versions at implement time):
  - runtime: `flutter_bloc`, `equatable`, `get_it`, `go_router`, `drift`, `drift_flutter` (or `sqlite3_flutter_libs` + `path_provider`), `fl_chart`, `intl`
  - dev: `build_runner`, `drift_dev`, `flutter_lints`, `bloc_test`, `mocktail`, `flutter_test` (sdk), `integration_test` (sdk)
- `analysis_options.yaml` — enable `flutter_lints`; add a few strict rules (prefer_const, require_trailing_commas, avoid_print).
- Folder skeleton under `lib/` per parent architecture (empty `.gitkeep` or placeholder barrels): `app/`, `core/{di,database,theme,widgets,utils}/`, `features/{books,statistics}/{data,domain,presentation}/`.
- `lib/main.dart` — minimal bootstrap: `WidgetsFlutterBinding.ensureInitialized()` → `configureDependencies()` → `runApp(const ReadLogApp())`.
- `lib/app/app.dart` — `ReadLogApp` returns `MaterialApp.router` (theme + router wired by stubs from SP-02/SP-07; use placeholders now).
- `lib/core/di/locator.dart` — `final getIt = GetIt.instance; Future<void> configureDependencies() async {}` (filled by SP-03).
- Starter project `CLAUDE.md` (conventions only): stack, folder rules, "Cubit per feature", "repos wrap DAOs", build_runner command. (Finalized in SP-09.)
- `.gitignore` — ensure Flutter defaults + generated `*.g.dart`/`*.drift.dart` policy decided (commit generated files = yes, simpler for MVP).

## Key implementation notes
- App ID: `com.readlog.app`; display name **ReadLog** (set in `AndroidManifest.xml` `android:label`).
- minSdk: default (flutter) is fine; targetSdk latest stable.
- Provide an npm-less run doc snippet: `flutter pub get`, `dart run build_runner build --delete-conflicting-outputs`, `flutter run`.

## Inter-module impact
- Defines the contract every later sub-plan builds on (paths, DI entrypoint, app widget).

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | `flutter pub get` resolves with no version conflicts |
| AC-2 | `flutter analyze` passes (0 issues) on the skeleton |
| AC-3 | `flutter build apk --debug` succeeds |
| AC-4 | App launches to a placeholder Home (no crash) |
| AC-5 | Folder structure matches parent architecture |

## Tests
- Smoke widget test: `ReadLogApp` builds without throwing (`testWidgets` + `pumpWidget`).
- CI-style check documented: analyze + test commands.

## Agent
`flutter-feature-builder` (scaffold) with `devops` assist for toolchain/build verification.

---

## Build/Devops Notes (AC-3 / AC-NF6) — 2026-06-02, devops

Status of `flutter build apk --debug`: **BLOCKED** by a Flutter↔plugin version
incompatibility (details below). The two originally-reported toolchain blockers
(Android licenses, JDK21/Gradle mismatch) are **RESOLVED**. `flutter analyze` = 0 and
`flutter test` = 301/301 green after the config changes.

### Toolchain (env confirmed working)
- Flutter 3.24.2 / Dart 3.5.2 (channel stable, rev 4cf269e36d, 2024-09-03).
- JDKs available: `C:\Program Files\Java\jdk-21` (21.0.7) and Android Studio JBR 21.0.8.
  NO usable Java 17 (`jdk-17.old` is gutted — no `bin\java`). So "point Flutter at JDK 17"
  is NOT viable here; the Gradle-bump path was required.
- Android SDK 36.0.0 at `C:\Users\Musa\AppData\Local\Android\Sdk`.

### Blocker 1 — Android SDK licenses: RESOLVED
Accepted non-interactively via sdkmanager with a continuous `yes` stream
(a bounded `for /l ... echo y` loop races the progress redraw and stalls):
```
yes | "<SDK>\cmdline-tools\19.0\bin\sdkmanager.bat" --sdk_root="<SDK>" --licenses
```
Result: "All SDK package licenses accepted". `flutter doctor` → `[√] Android toolchain` (no license warning).

### Blocker 2 — JDK 21 vs Gradle 8.3 mismatch: RESOLVED (option 2a, Gradle/AGP bump)
Java 17 was not available, so bumped the wrapper + AGP to Java-21-compatible versions.
Picked versions **already present in the local Gradle cache** to stay offline-resilient
(the network here truncates large downloads — see Blocker 3).

| File | Before | After | Why |
|------|--------|-------|-----|
| `android/gradle/wrapper/gradle-wrapper.properties` | `gradle-8.3-all.zip` | `gradle-8.12-all.zip` | 8.3 rejects Java 21; 8.12 supports Java 21 AND was already fully extracted in `~/.gradle/wrapper/dists` (`.ok` present). (8.5–8.7 either unsupported or only a corrupt/truncated cached zip.) |
| `android/settings.gradle` (plugins) | AGP `8.1.0` | AGP `8.6.1` | AGP 8.1 max-tested Gradle 8.2; AGP 8.6.1 supports Gradle 8.12 + Java 21 and its jar was already cached (avoids a fresh Google-Maven download). |
| `android/settings.gradle` (plugins) | Kotlin `1.8.22` | Kotlin `1.8.22` (unchanged) | Cached + compatible with AGP 8.6.1 (needs ≥1.8.10). |
| `android/gradle.properties` | (none) | added HTTP `connectionTimeout`/`socketTimeout`=120000 | Survive slow reads from `dl.google.com` while fetching AGP plugin classpaths. |

Note: the first bump to Gradle 8.7 failed with `java.util.zip.ZipException: zip END header not found`
— the cached `gradle-8.7-all.zip` was a **truncated ~100 MB download** (real size ~199 MB). Switched to
the already-extracted 8.12. (Stale `~/.gradle/wrapper/dists/gradle-8.7-all/` can be deleted manually;
it is unused by the 8.12 wrapper.)

### Blocker 3 — Flutter ↔ plugin version incompatibility: REMAINING (out of toolchain scope)
After the toolchain fixes, the build fails **deterministically (in ~1s, no network)** during
Gradle project configuration:
```
* Where: ...\pub.dev\file_picker-11.0.2\android\build.gradle line: 34
* What went wrong: A problem occurred evaluating project ':file_picker'.
  > Could not get unknown property 'flutter' for extension 'android'
    of type com.android.build.gradle.LibraryExtension.
  > com.android.builder.errors.EvalIssueException: compileSdkVersion is not specified.
Gradle task assembleDebug failed with exit code 1
```
**Root cause (confirmed in Flutter source):** `file_picker 11.0.2` (and other recent plugins
in this project — `path_provider_android 2.2.22`, `share_plus 12.0.2`,
`flutter_plugin_android_lifecycle 2.0.33`, `sqlite3_flutter_libs 0.5.42`) write
`compileSdk flutter.compileSdkVersion` **inside the plugin's own `android {}` block**, expecting
the `flutter` Gradle extension on plugin subprojects. In Flutter 3.24.2,
`packages/flutter_tools/gradle/src/main/groovy/flutter.groovy:264` registers
`project.extensions.create("flutter", FlutterExtension)` **only on the app module**, not on plugin
subprojects. Exposing `flutter.*` to plugin subprojects landed in a **later Flutter** (≈3.27+/3.29+).
→ This is a **Dart-dependency / Flutter-SDK version skew**, not a JDK/Gradle/license issue.
(Gradle fails fast on `:file_picker` first; `share_plus`/`path_provider_android`/`flutter_plugin_android_lifecycle`
have the same combo and would fail next once `file_picker` is fixed.)

**Remaining manual fix — pick ONE (application/dependency decision, for flutter-developer):**
- **(A) Upgrade Flutter** to a channel whose Gradle plugin exposes `flutter.compileSdkVersion`
  to plugin subprojects (3.27.x or 3.29.x): `flutter upgrade` (or `flutter channel stable && flutter upgrade`),
  then `flutter pub get` and rebuild. Lowest-friction; keeps current plugin versions.
- **(B) Pin plugins to Flutter-3.24.2-compatible versions** in `pubspec.yaml` — e.g.
  `file_picker: ^8.3.7` (8.x uses a literal `compileSdk 34`, no `flutter.*`), and matching older
  `path_provider`, `share_plus`, `flutter_plugin_android_lifecycle`, `sqlite3_flutter_libs`. Verify the
  one call site `lib/features/backup/presentation/settings_page.dart:150` (`FilePicker.pickFiles`) still
  compiles, then `flutter pub get` + rebuild. More churn; risks API drift.

Recommendation: **(A)** — single SDK bump fixes the whole plugin set; smallest code surface.

### Working build setup (once Blocker 3 is resolved)
Keep the changes above (Gradle 8.12 wrapper, AGP 8.6.1, Kotlin 1.8.22, HTTP timeouts).
Build command: `flutter build apk --debug`. First build needs Google-Maven/Maven-Central
access for any AGP versions not yet cached (8.7.3, 8.13.1 were missing here) — the 120s
HTTP timeouts make this survivable on slow links. Verified non-build gates: `flutter analyze` = 0,
`flutter test` = 301 passing.
