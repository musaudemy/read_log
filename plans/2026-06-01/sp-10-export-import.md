---
name: sp-10-export-import
status: done
created: 2026-06-01
parent: readlog-mvp
mvp: true
---

# SP-10 — JSON Export / Import Backup (MVP)

> **Promoted to MVP** (user decision 2026-06-01: **Export + Import**). Both reviews rated
> "uninstall = total data loss" the #1 risk for a no-backend personal app.

## Goal
Full local backup & restore: export all data to a JSON file the user can save/share, and import
it back (lossless round-trip) on a new install. Entirely offline.

## What to read first
- [ ] Parent plan → Risks (data loss), Core Algorithm (recompute-on-import)
- [ ] SP-03 repos/DAOs + `core/progress` engine
- [ ] Reference: `~/.claude/skills/flutter/flutter-networking.md` (serialization)

## What to create new
- `core/backup/backup_model.dart` — versioned envelope `{ schemaVersion, exportedAt, books:[…], readingEntries:[…] }` (manual `toJson`/`fromJson`, or freezed+json_serializable if it stays clean).
- `features/backup/data/backup_service.dart` — `exportAll() → File/String`; `importAll(json, mode)`.
- `features/backup/presentation/settings_page.dart` — **Settings** screen (reached via `/settings`, SP-07): Export (share/save) + Import (file picker) + confirm-replace dialog (`confirmDestructive`).
- deps: `share_plus`, `file_picker`, `path_provider`.

## Key implementation notes
- **Import recomputes `pagesRead`** for all imported books via `ProgressEngine` rather than trusting
  imported deltas (guards the cross-day consistency case the parent flags). Recompute `currentPage`/`finishedAt` invariants too.
- Validate `schemaVersion` on import; refuse/upgrade unknown versions (`BackupVersionException`).
- Import "replace" = wipe + reinsert inside **one transaction** (no partial state on failure); offer "replace" for MVP (merge → TODO).
- Round-trip must be lossless: export → wipe → import → identical books + stats.
- Local files + user-initiated share sheet only; no network.

## Inter-module impact
- Adds `/settings` route (SP-07). Reuses SP-03 DAOs + `core/progress` engine. No change to feature cubits.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | Export produces valid JSON of all books + entries (AC-19) |
| AC-2 | Import restores losslessly (round-trip equal stats) |
| AC-3 | Import recomputes `pagesRead`/`currentPage`/`finishedAt` from raw pages |
| AC-4 | Version check rejects incompatible files gracefully (`BackupVersionException`) |
| AC-5 | Replace import is transactional (no partial state on failure) |

## Tests
- Unit: serialize/deserialize round-trip equality; version-mismatch rejection.
- Integration (also in SP-08): export → wipe DB → import → stats identical; finished/streak preserved.

## Agent
`flutter-developer`.

---

## Implementation Result (2026-06-01)

**Status:** done. `flutter analyze` → **0 issues**; `flutter test` → **300 passed** (whole
suite); `dart format` idempotent (0 changed). All five ACs met.

### Files created
- `lib/core/backup/backup_model.dart` — versioned envelope `{schemaVersion, exportedAt,
  books[], readingEntries[]}` with strict `toJson`/`fromJson`/`toPrettyJson`; `BackupBook` /
  `BackupReadingEntry` DTOs (raw stored fields); `BackupVersionException`;
  `kBackupSchemaVersion = 1`. Parsing is strict — missing/typed-wrong fields throw
  `FormatException`; version is validated **before** any row is read.
- `lib/features/backup/data/backup_service.dart` — `exportToJson()` (all books+entries →
  pretty JSON), `exportToFile()` + `shareBackup()` (path_provider + share_plus 12
  `SharePlus.instance.share`), and `importReplace(json)`.
- `lib/features/backup/presentation/cubit/backup_cubit.dart` + `backup_state.dart` —
  idle/working/success/error states; maps every raw error to a friendly typed `BackupFailure`.
- Tests: `test/core/backup/backup_model_test.dart` (13 TCs), 
  `test/features/backup/data/backup_service_test.dart` (19 TCs),
  `test/features/backup/presentation/cubit/backup_cubit_test.dart` (7 TCs),
  `test/features/backup/presentation/settings_page_test.dart` (7 widget TCs).

### Files changed
- `lib/features/backup/presentation/settings_page.dart` — fleshed out the placeholder:
  working **Export** (share) + **Import** (file_picker → `confirmDestructive` replace warning
  → `importReplace`) tiles, busy-state spinners, success/error snackbars.
- `lib/core/database/daos/book_dao.dart` / `reading_entry_dao.dart` — added `getAllBooks` /
  `getAllEntries` (export), `deleteAllBooks` / `deleteAllEntries` (transactional wipe),
  `insertBookWithId` / `insertEntry` (id-preserving reinsert). No table/accessor change ⇒ no
  codegen needed.
- `lib/core/utils/failures.dart` — added `BackupFailure` (sealed `Failure` subtype).
- `lib/core/di/locator.dart` — registered `BackupService` (lazy singleton) + `BackupCubit`
  (factory).
- `test/helpers/mock_di.dart` / `mocks.dart` — registered a **mock** `BackupService` so the
  `/settings` route renders in widget tests (a real Drift service hangs `testWidgets` under
  FakeAsync); added `MockBackupService`.
- `test/app/home_shell_test.dart` — 3 trailing-comma lint fixes (pre-existing, unrelated; fixed
  to keep `flutter analyze` at 0 issues).

### Confirmation — import RECOMPUTES, never trusts the file (AC-3, the key requirement)
`importReplace` validates `schemaVersion` outside any transaction, then inside **one**
`db.transaction`: wipes both tables, reinserts each book, and for each book walks its entries
**ordered by date**, recomputing `pagesRead = ProgressEngine.pagesReadForDay(baseline, endPage)`
(baseline = `startPage`, then the prior entry's `endPage`). It derives `currentPage =
max(startPage, latest endPage)` and `finishedAt = isFinished ? (imported ?? exportedAt) : null`.
The file's stored `pagesRead`/`currentPage`/`finishedAt` are ignored. Proven by
**TC-BAK-SVC-001**: a file with deliberately wrong `pagesRead` (999/7/1), wrong `currentPage`
(5/999), and a bogus `finishedAt` on an unfinished book → after import the DB holds the
engine-recomputed values (30/60/40, currentPage 90/60, finishedAt cleared), not the file's.

### AC ↔ test mapping (all green)
| AC | Criterion | Tests |
|----|-----------|-------|
| AC-1 | Export valid JSON of all data | TC-BAK-002, `exportToJson envelope` |
| AC-2 | Lossless round-trip (books + per-day pagesRead + currentPage + finishedAt + streak) | **TC-BAK-SVC-003** (export→import→snapshot equal; today total 132, streak 3 preserved) |
| AC-3 | Import recomputes deltas/derived fields | **TC-BAK-SVC-001** (+ downward-correction → 0, reach-total → finished) |
| AC-4 | Version check (`BackupVersionException`), no mutation | TC-BAK-003 (model) + service-layer `version mismatch → no DB mutation` |
| AC-5 | Transactional replace (rollback on failure) | **TC-BAK-SVC-002** (2nd-insert throws → snapshot byte-equal to pre-import; row counts unchanged) |

### Notes / deviations
- `share_plus` 12 / `file_picker` 11 APIs: used `SharePlus.instance.share(ShareParams(...))` and
  the static `FilePicker.pickFiles(...)` (not the removed `Share.shareXFiles` / `FilePicker.platform`).
- Settings widget test fakes the picker via `FilePickerPlatform.instance` (the interface is only
  under `src/`; one `// ignore: implementation_imports`).
- "Merge" import remains a TODO (MVP ships **replace** only, per plan).
- Round-trip preserves explicit `id`s so entry→book FKs resolve; insert-then-update keeps the FK
  satisfied while currentPage/finishedAt are corrected from the recomputed sequence.
