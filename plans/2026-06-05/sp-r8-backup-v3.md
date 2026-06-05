---
name: sp-r8-backup-v3
status: ongoing
created: 2026-06-05
parent: fb2-reader-feature
---

## Goal
Redesign backup as a **forward-extensible, schema-driven full snapshot** + the
**FB2 files**, packaged as a **zip**. Replaces backup v2 (no legacy
compatibility). Future columns/tables flow through with no backup-code change.

## What to read first
- [ ] `lib/core/backup/backup_model.dart` (current v2 envelope — being replaced)
- [ ] `features/backup/data/backup_service.dart` + cubit/settings page
- [ ] sp-r1 schema (cols to include), sp-r3 file store (`books/` dir), sp-r2
      (recompute uses ProgressEngine)

## What to create new
- `core/backup/snapshot.dart` — **generic** per-table row dump (all columns) via
  Drift introspection, tagged with DB `schemaVersion`; explicit **denylist**
  (skip `reminderEnabled`/`reminderTime`). Manifest = `backup.json`.
- `core/backup/archive.dart` — write/read a **zip** (`archive` package):
  `backup.json` + `books/<key>.fb2`; key = book `uuid`/hash.
- Import: validate version (reject **newer**, clear message) → **one flow**: wipe
  DB + `books/` dir → restore rows → re-extract files → **recompute** derived
  progress (currentPage/finishedAt/pagesRead) via ProgressEngine. Careful
  partial-failure handling (file I/O not transactional with DB — restore to a
  temp dir, swap on success).

## What to change in existing code
- Replace `BackupModel` curated DTOs with the snapshot approach; update
  `backup_service` + cubit + settings page (export → share zip; import → pick zip).
- `pubspec.yaml`: add `archive`.

## Inter-module impact
- Depends on r1 (schema) + r3 (files). Becomes a stepping stone toward future
  sync serialization.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-R18 | Zip {manifest + files}; lossless round-trip; new cols/tables auto-included; reminders excluded; recompute on import; newer version rejected. |
| — | Import is crash-safe on partial failure (temp-dir swap; no half-restore). |
| AC-NF1 | Snapshot/recompute keep ProgressEngine as the single math source. |
