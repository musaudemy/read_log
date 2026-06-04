---
name: sp-h5-backup-extension
status: done
created: 2026-06-04
parent: habits-feature
---

# SP-H5 — Backup Extension (habits + reminders)

## Goal
Extend the JSON backup to include habits and per-book reminder settings, bumping the backup
envelope to v2 while still importing v1 files.

## What to read first
- Parent plan (ACH-10); `lib/core/backup/backup_model.dart` + `lib/features/backup/data/backup_service.dart` (existing v1 envelope + import-recompute pattern)
- SP-H1 `Habits` table + Books reminder columns

## What to create / change
- `core/backup/backup_model.dart`:
  - Bump `kBackupSchemaVersion 1 → 2`.
  - Add `habits: [BackupHabit]` (id, name, type, targetPages, createdAt, archivedAt, sortOrder) with strict `fromJson`/`toJson` (validate `type ∈ {yesno,count}`; count → target ≥ 1).
  - Add reminder fields to `BackupBook` (`reminderEnabled`, `reminderTime` nullable; validate `HH:mm` when present — reuse a small validator).
  - **Backward read:** accept **v1** files (no `habits` key → `habits: []`; missing reminder fields → disabled). Only reject versions **> current**.
- `features/backup/data/backup_service.dart`:
  - Export: include habits[] + book reminder fields.
  - Import (replace, one transaction): wipe + reinsert books (with reminder fields) + reading entries (recompute as today) + **habits** (definitions are raw — inserted as-is; nothing derived to recompute for habits). After commit, **`ReminderScheduler.rescheduleAll`** from the restored books.
- DI/wiring: pass `HabitDao` to `BackupService`; trigger reschedule post-import.

## Key notes
- Habits carry no derived fields → import inserts them verbatim (unlike books' pagesRead recompute).
- Round-trip must be lossless incl. habits + reminders; v1 files import cleanly (habits empty, reminders off).
- Reschedule reminders only after a successful import transaction.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | Export contains habits[] + per-book reminder fields; valid v2 JSON |
| AC-2 | Round-trip lossless (books + entries + habits + reminders identical) (ACH-10) |
| AC-3 | **v1 file imports** (habits empty, reminders off), no error |
| AC-4 | Version > current → `BackupVersionException`; transactional replace rolls back on failure |
| AC-5 | Reminders rescheduled after import |

## Tests
- Model: v2 round-trip; v1→v2 read; bad habit type / bad reminder time → FormatException; version > 2 rejected.
- Service (in-memory Drift): export→wipe→import equal incl. habits/reminders; v1 fixture imports; reschedule called (mocked scheduler).

## Agent
`flutter-developer`.

---

## Review-Driven Updates (2026-06-04 — authoritative; overrides conflicts above)
- **Category hook fields:** the v2 envelope also carries nullable `categoryId` on `BackupBook` **and** `BackupHabit` (serialize as `null` this iteration). The reader uses `orDefault: null` so **v1 files and category-less v2 files import** without a FormatException (Eng D-1 / F-8).
- **CRITICAL — grid round-trip (Eng A-8 / ACH-17):** the round-trip test must assert a **count habit's derived grid (✓/✗ per day) AND current streak are identical** after export→wipe→import — not just that the `Habits` rows match. (Habit visible state derives from the recomputed `ReadingEntries`; this is the one place the derived model meets the recompute.)
- **Reschedule timing (Eng F-9):** `ReminderScheduler.rescheduleAll` runs **only after the import transaction commits and after scheduler init**, idempotent by stable id; skip books absent post-import.
- **Reuse, don't reinvent (Eng Q-3/Q-4):** reuse the existing strict-reader/`FormatException` style, the **single shared `HH:mm` validator**, and the **single `HabitType.fromStorage/toStorage`** mapping for the habit DTO.

---

## Implementation Result (2026-06-04 — flutter-developer)

**Status:** done. `fvm flutter test` green (**521 passed**, baseline 494 + 27 new), `fvm flutter analyze` **0 issues**, `fvm dart format` idempotent (0 changed). No codegen needed (Drift v2 columns already shipped in H1; no model/table changes here).

### Files changed
- `lib/core/backup/backup_model.dart` — bumped `kBackupSchemaVersion 1 → 2` + added `_kMinReadableVersion = 1`; the reader now accepts versions in `[1, 2]` and rejects only `> 2` → `BackupVersionException`. Added `BackupHabit` DTO (id, name, type, targetPages, createdAt, archivedAt, sortOrder, **categoryId**), validating `type` via `HabitType.fromStorage` (no second parser) and enforcing count → target ≥ 1. Added `reminderEnabled` / `reminderTime` (validated by the shared `isValidHhmm`, normalized to `null` when disabled) / `categoryId` to `BackupBook`. Added `habits[]` to the envelope. Backward read: missing `habits` → `[]`; missing reminder/`categoryId` → off/null via new `_readBool` / `_readHhmmOrNull` / `_readIntOrNull` / `_readListOrEmpty` strict readers.
- `lib/features/backup/data/backup_service.dart` — wired `HabitDao` + `ReminderScheduler` into the ctor/DI. Export now includes `habits[]` + each book's reminder fields + `categoryId`. Import (ONE transaction) wipes + reinserts habits (inserted **raw** — no derived fields), and books carry reminder/`categoryId` on insert. **After the transaction commits**, `ReminderScheduler.rescheduleAll` re-arms the restored books (idempotent by stable id; a scheduler failure is swallowed so the committed restore still succeeds). `reminderTime` persists/exports `null` when disabled.
- `lib/core/di/locator.dart` — `BackupService` registration now passes `getIt<HabitDao>()` + `getIt<ReminderScheduler>()`.
- `test/features/backup/data/backup_service_test.dart` — updated the 3 `BackupService(...)` constructions for the new ctor; flipped the envelope assertion **`schemaVersion == 1 → == 2`** (now H5's job, test-specs §14) and asserted `habits` empty.
- `test/core/backup/backup_model_test.dart` — `sampleModel()` now produces v2; envelope-shape test asserts `schemaVersion == 2` + `habits[]`; the "version checked before rows" precedence test switched its unreadable fixture from `2 → 3` (v2 is now readable).

### New test files
- `test/core/backup/backup_model_habits_test.dart` — TC-HBAK-001..008: v2 round-trip incl. habits + reminders + null `categoryId`; v2 envelope shape; version reject (3 / 0 / 99) and v1+v2 both readable; **v1 file reads** (habits=[], reminder off, categoryId null); bad habit `type` / bad `HH:mm` / count target < 1 → `FormatException`; null **and** absent `categoryId` tolerated; yes/no `targetPages` null allowed.
- `test/features/backup/data/backup_service_habits_test.dart` — TC-HBAK-SVC-001..007 over real in-memory Drift + a mocked `ReminderScheduler`: export→wipe→import row-equal incl. habits + reminders; **CRITICAL TC-HBAK-SVC-002 — a count habit's derived GRID (✓/✗ per day) AND current streak re-derived via the real `HabitRepositoryImpl` are byte-identical pre/post-import**; v1 file imports (0 habits, reminders off, currentPage recomputed); `rescheduleAll` invoked **once post-commit** with the restored books; transactional rollback on injected failure leaves all three tables intact and **does not** reschedule; habits inserted verbatim; version > 2 rejected before any mutation.

### Contracts confirmed
- v1 still imports (model TC-HBAK-005 + service TC-HBAK-SVC-003). ✔
- Habit grid + streak round-trip asserted, not just rows (TC-HBAK-SVC-002). ✔
- Reschedule runs post-commit only; never on a rolled-back/rejected import (TC-HBAK-SVC-004/005/007). ✔
- Reused the single `HabitType.fromStorage/toStorage` mapping and the single `isValidHhmm` validator — no duplicate parsers (Eng Q-3/Q-4). ✔
