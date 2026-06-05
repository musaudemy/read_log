---
name: impl-r9-testing-qa-docs
status: done
created: 2026-06-05
parent: sp-r9-testing-qa-docs
---

> **Implementation Result (2026-06-05).** Headless FB2 golden flow
> (`test/e2e/fb2_golden_flow_test.dart`, TC-R9-E2E-001) + device AC-PERF gate
> (`integration_test/reader_test.dart`, TC-R9-INT-001/002, device-only) authored;
> corpus + large/image-heavy/multi-page fixtures added to `test/helpers/fb2_fixtures.dart`
> (big/binary generated in-test); consolidated AC-NF5 grep guard
> (`test/core/progress/ac_nf5_grep_test.dart`, TC-R9-GREP-001..005). QA report
> `plans/2026-06-05/qa-report.md` → **97/100 SHIP**. Docs updated (`CLAUDE.md`,
> `TODOS.md`, `docs/INDEX.md`). Gates: `flutter analyze` **0**, headless
> `flutter test` **709 green / 0 failed / 0 hung**, `dart format` idempotent on all
> sp-r9 files. Deviation: two pre-existing r5 files (`import_cubit.dart`,
> `bookshelf_cubit_test.dart`) carry a committed `dart format` ↔ `require_trailing_commas`
> conflict — left at their analyze-clean HEAD state (out of sp-r9 scope).

## Micro-plan: golden e2e + QA + docs (the closing subplan)

> Prove the whole loop end-to-end, run a QA pass to the project bar (health
> ≥ 96/100), and update the living docs. After this, the Architect runs a
> pre-landing review and marks the epic done.

## What to read first
- All `sp-r1…r8` + their `impl-*` + `test-specs.md` (sp-r9) + the parent `fb2-reader-feature.md`
- `test/e2e/golden_flow_test.dart`, `integration_test/app_test.dart` (already retargeted by r5/r8 — extend, don't fight)
- `plans/2026-06-01/qa-report.md` (the health-score rubric + format precedent)
- `test/helpers/fb2_fixtures.dart` (r2 fixtures to extend), `CLAUDE.md`, `TODOS.md`, `docs/INDEX.md`

## What to create / change
- **Headless golden flow** (`test/e2e/`): import a sample `.fb2` → open reader → drive scroll/**dwell via the injected clock + synthetic `ReaderPageChange` events** (deterministic, no real timers) → exit → assert "pages read today" increased AND the book moved **Not-started → Reading → Finished** → **export zip → wipe → import zip → identical recomputed state**. This is the single test that exercises r1–r8 together.
- **Device integration test** (`integration_test/app_test.dart`): real isolate-parse + real scroll on a **multi-MB / image-heavy** fixture; this is the **deferred AC-PERF gate** (p95 frame < 16 ms, bounded memory). It needs an emulator (`fvm flutter test integration_test`) — write it, document that it's the device gate, and DO NOT let it block the headless suite.
- **Fixtures**: ensure the corpus exists — no-metadata, no-cover, multi-section/TOC, **large (>5 MB)**, **malformed**, **non-UTF-8 (cp1251)**, image-heavy. Reuse/extend r2's fixtures; large/binary fixtures may be generated in-test rather than committed as big blobs (note which).
- **AC-NF5 grep test**: confirm/extend it so the clamp AND the `recomputeBook` walk live only in `ProgressEngine` (r8 added the latter).
- **QA pass**: write `plans/2026-06-05/qa-report.md` to the rubric (issue taxonomy + health score). Must conclude **≥ 96/100 → SHIP** or list blockers. Run `fvm flutter analyze` + full `fvm flutter test` + `dart format` as evidence.
- **Docs**:
  - `CLAUDE.md`: add the **FB2 reader + library** section (the reading→synthetic-page→`updateCurrentPage` algorithm, dwell/bookmark/confirmed model, 3 shelves, import flow, **schema v3**, **backup v3**, the ADRs), update the stack/architecture map, and move "ebook reading" out of the Out-of-Scope list.
  - `TODOS.md`: file the deferred items — footnotes/tables/verse popups, EPUB/PDF, the **reminder rethink** (progress is now auto), **sync via the UUID seam** (decorator repo), startup **orphan-sweep** of `books/`, and the on-device AC-PERF gate.

## Tests / acceptance (this step)
- `fvm flutter analyze` 0 issues · headless `fvm flutter test` ALL green (incl. the new golden flow) · `dart format` idempotent.
- `qa-report.md` present, health ≥ 96/100 (or blockers listed).
- `CLAUDE.md` + `TODOS.md` reflect v3 schema/backup, the reader, ADRs, deferred scope.
- The device `integration_test` exists (run separately on an emulator — note status).
