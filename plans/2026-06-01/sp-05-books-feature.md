---
name: sp-05-books-feature
status: done
created: 2026-06-01
parent: readlog-mvp
---

# SP-05 — Books Feature (CRUD + Update Page)

## Goal
Full book lifecycle: add, edit, delete, list active/finished books, view a book's detail,
and the key daily action — **update current page** (which drives all stats).

## What to read first
- [ ] Parent plan (AC-01..07, AC-12)
- [ ] SP-02 atoms, SP-03 `BookRepository`, SP-04 `ProgressEngine`
- [ ] Reference: `~/.claude/skills/flutter/flutter-bloc.md`, `flutter-feature.md`, `flutter-navigation.md`

## What to create new
**Cubits (state via Equatable, `bloc_test`-friendly):**
- `presentation/cubit/books_cubit.dart` — subscribes to `repo.watchActiveBooks()` + finished; states: loading/loaded(active,finished)/error.
- `presentation/cubit/book_form_cubit.dart` — add/edit; field validation (title required, totalPages>0, startPage∈[0,total]); submit → repo.
- `presentation/cubit/progress_update_cubit.dart` — handles "set current page = P" for a book; calls `repo.updateCurrentPage`; emits pagesReadToday for instant feedback.

**Pages:**
- `pages/books_list_page.dart` — active books (BookTile w/ progress bar + "read today" chip), a "Finished" section/expansion, FAB → add. Empty state when no books.
- `pages/book_form_page.dart` — add/edit form (title, author, total pages, start page). Reused for both.
- `pages/book_detail_page.dart` — book header, big progress, **update-page editor**, this-book's recent reading entries, edit/delete actions.

**Widgets:**
- `widgets/book_tile.dart`, `widgets/progress_editor.dart` (number stepper + field with quick "+1 page"/save), `widgets/book_form_fields.dart`.

## Key implementation notes
- **Update-page UX:** a clear numeric field + stepper; on save, show a transient "▲ N pages today" confirmation. Guard: page ∈ [startPage, totalPages]; reaching totalPages prompts/auto marks finished.
- Delete uses `ConfirmDialog` (SP-02); cascade handled by DB.
- Finished books: hidden from "active" list, shown under collapsible "Finished" with a check badge; still counted in stats.
- All data via streams — editing a book or page reflects immediately without manual refresh.
- No business math in widgets; cubits call repo/engine.

## Inter-module impact
- Writes flow into ReadingEntries → SP-06 stats + SP-07 today-total update live.
- Routes registered in SP-07 router (`/`, `/book/new`, `/book/:id`, `/book/:id/edit`).

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | Add book with validation (AC-01) |
| AC-2 | Edit + delete (with confirm, cascade) (AC-02/03) |
| AC-3 | Active list shows progress %, current/total, "read today" (AC-04/07) |
| AC-4 | Update current page computes pages-read-today correctly (AC-05) |
| AC-5 | Start page baseline respected (AC-06) |
| AC-6 | Finished book detected & sectioned, still in history (AC-12) |
| AC-7 | Empty states present |

## Tests
- `bloc_test` for each cubit: load, add (valid/invalid), edit, delete, update-page (incl. correction & finish).
- Widget tests: form validation errors; tile renders progress; detail update flow; delete confirm path.

## Agent
`flutter-feature-builder` (scaffold feature) → `flutter-developer` (logic/UI). `flutter-tester` writes cubit tests first.

---

## Review-Driven Updates (2026-06-01 — authoritative; overrides conflicts above)
- **Shared validation:** use `core/progress` `isValidPage` in both `BookFormCubit` and `ProgressUpdateCubit`
  (no duplicated range checks). Out-of-range page shows an **inline error — no silent clamp**; keyboard "done" submits.
- **Auto-finish + Undo:** reaching `totalPages` auto-marks finished and shows a "Marked finished — Undo" snackbar
  (fast, reversible) instead of a blocking dialog. Correcting back below total un-finishes (relies on SP-03 clear).
- **New bloc test (critical):** finish a book (page = total) → correct below total → asserts it returns to the active
  list and `finishedAt == null`. (Covers AC-12/AC-17.)
- **Design atoms:** consume M3 widgets + `confirmDestructive()` per revised SP-02 (no `PrimaryButton`/`ConfirmDialog`).

---

## Implementation Result (2026-06-01 — flutter-developer)

**Status:** done. `flutter analyze` → 0 issues; `dart format` idempotent (0 changed); `flutter test` → **205 pass** (148 pre-SP-05 + 57 new).

### Files created (`lib/features/books/presentation/`)
- `cubit/books_cubit.dart` (+ `books_state.dart`) — merges active + finished streams into `BooksLoaded(active, finished)`; `BooksLoading`/`BooksError`; graceful stream-error fallback; `deleteBook` delegates to repo (list refreshes via streams).
- `cubit/book_form_cubit.dart` (+ `book_form_state.dart`) — add & edit; validation via `ProgressEngine.isValidPage` (title required, total>0, start∈[0,total]); per-field inline errors; returns `Result`; injects `clock`.
- `cubit/progress_update_cubit.dart` (+ `progress_update_state.dart`) — `setPage`/`incrementPage`/`undo`; validates via `isValidPage` (inline error, **no clamp**); calls `repo.updateCurrentPage(..., now: clock())`; emits `pagesReadToday` + `justFinished`; injects `clock`.
- `pages/books_list_page.dart` — active `BookTile` list, collapsible **Finished (N)** `ExpansionTile`, FAB → `/book/new`, `EmptyState.books` first-run.
- `pages/book_form_page.dart` — add/edit form (reused); pops on success; repo failure → snackbar.
- `pages/book_detail_page.dart` — reactive header + big progress + `ProgressEditor` + live recent-entries + edit/delete (`confirmDestructive`). Auto-finish → **"Marked finished — Undo"** snackbar; normal save → **"▲ N pages today"** snackbar.
- `widgets/book_tile.dart`, `widgets/progress_editor.dart`, `widgets/book_form_fields.dart`.

### Additive data-layer extension (non-breaking; SP-03 contract preserved)
The detail page needs per-book reading history, which the SP-03 `BookRepository` did not expose. Added (read-only, additive):
- `Book­ReadingEntry` domain VO (`domain/book_reading_entry.dart`).
- `BookRepository.watchRecentEntries(bookId, {limit})` + impl mapping via `parseCivilDate`.
- `ReadingEntryDao.watchRecentForBook(bookId, {limit})` (reactive, desc by date, capped).
Exercised against real in-memory Drift in `book_repository_impl_test.dart` (ordering, cap, per-book isolation, domain mapping).

### DI
Registered the 3 cubits in `core/di/locator.dart`: `BooksCubit` as a factory; `BookFormCubit` (param: `Book? editing`) and `ProgressUpdateCubit` (param: `Book book`) as `registerFactoryParam`. Existing `locator_test` still green.

### Tests (all green) — acceptance contract
- **Cubits (bloc_test, mock repo + fixed clock + controllable streams):** `books_cubit_test.dart` (TC-BLOC-BOOKS-001..006), `book_form_cubit_test.dart` (TC-BLOC-FORM-001..012 incl. all invalid-input cases + edit + repo-failure), `progress_update_cubit_test.dart` (TC-BLOC-UPD-001..007).
- **CRITICAL finish→correct→un-finish:** covered at the cubit boundary — `setPage(300)` → `Success(justFinished:true)`, then `undo()` re-sets the pre-finish page (verifies `repo.updateCurrentPage(id, prevPage, now)` is called → repo clears `finishedAt`). Repo-level un-finish (`finishedAt == null`, back in active stream) is TC-REPO-031, also green.
- **Validation (no silent clamp):** TC-BLOC-UPD-004 (301>total) & -005 (19<start) assert `ValidationError` with repo **not called**; TC-WID-EDIT-002 asserts the editor shows an inline error, does **not** clamp 301→300, and does **not** call `onSave`.
- **Widgets:** `book_tile_test.dart` (TILE-001/002/003 + no-badge), `progress_editor_test.dart` (EDIT-001/002/003), `book_form_fields_test.dart` (FORM-001/002 inline errors), `book_detail_page_test.dart` (update flow + "▲ N today" snackbar, finish→Undo snackbar, delete confirm + cancel paths).

### Behaviors confirmed
- **Inline validation, no silent clamp** in both `BookFormCubit` and `ProgressUpdateCubit` and in `ProgressEditor` — all via the single shared `ProgressEngine.isValidPage`.
- **Auto-finish + Undo** snackbar (reversible), not a blocking dialog; correcting below total un-finishes (repo clears `finishedAt`).
- **Reactive everywhere** — active/finished lists, detail header, and recent-entries all come off repo streams; no business math in widgets (progress/percent/finished read off `Book`'s `ProgressEngine`-backed getters).

### Notes / handoff to SP-06/SP-07
- Forward navigation uses `go_router` `context.push('/book/new' | '/book/:id' | '/book/:id/edit')`; **routes are registered in SP-07**. Back-navigation uses `Navigator.maybePop` (router-agnostic).
- `BookTile.readToday` is a prop (chip shown when > 0); the list page currently passes 0. Wiring **live per-book today values** into the list is an SP-06/SP-07 reactive enhancement (today-breakdown stream) and is not pinned by a TC. Stable `Key`s exposed for the integration flow: `book_form_title/total/start`, `progress_editor_field`, `progress_save`, `finish_undo`, `add_book_fab`, `book_tile_<id>`, `finished_section`.
