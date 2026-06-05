---
name: sp-r9-testing-qa-docs
status: ongoing
created: 2026-06-05
parent: fb2-reader-feature
---

## Goal
Close the feature: an end-to-end **golden flow** (import → read → progress →
backup round-trip), a **QA** pass, and **docs** updates. Owned by flutter-tester.

## What to read first
- [ ] All sp-r1…r8 ACs; `test/e2e/golden_flow_test.dart`, `integration_test/`
- [ ] `plans/2026-06-01/qa-report.md` (health-score rubric precedent)
- [ ] `CLAUDE.md`, `TODOS.md`, `docs/INDEX.md`

## What to create new
- E2E/golden: import a sample `.fb2` → open reader → scroll/dwell → exit →
  assert "pages read today" + shelf moves Not-started→Reading→Finished →
  export zip → wipe → import zip → assert identical state (recomputed).
- Integration test (device-grade) for the reader scroll + commit if feasible.
- Sample FB2 fixtures (with/without metadata, with/without cover, multi-section).

## What to change in existing code
- `CLAUDE.md`: FB2 reader + library section, schema v3, backup v3, ADRs, scope.
- `TODOS.md`: footnotes/tables/EPUB/PDF; reminder rethink; sync (UUID seam ready).
- `docs/` as needed.

## Inter-module impact
- Final pre-landing review (reviewer agent) gates the merge.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-NF1 | analyze 0 issues; all tests green; `dart format` idempotent. |
| — | Golden flow (import→read→track→backup round-trip) passes headless. |
| — | Docs/TODOS reflect v3, ADRs, deferred scope. |
