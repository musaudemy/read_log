---
name: fb2-reader-feature
status: ready
created: 2026-06-05
parent: null
---

# FB2 Reader + Library (Epic)

> Add an in-app **FB2 e-book reader** and a **book library** to ReadLog, and wire
> the reader's reading position into the existing **daily pages-read tracking**
> engine — so "pages read today", streaks, stats and the habits grid are driven
> by *actually reading in the app* instead of manual page entry.

**Baseline:** clean tree at commit `6526057` (Habits + Reminders, **schema v2 /
backup v2**). This epic lands as **schema v3 / backup v3**.

---

## Goal

Turn ReadLog from a *manual* reading **tracker** into an app where you **import
and read FB2 books**, and your reading **automatically** produces the daily
page-count metrics the app already computes. Keep the existing calm, minimalist
design and the offline-only, single-source-of-truth architecture, while adding
clean seams for a **future backend/sync**.

---

## Q&A (decisions captured from the design dialogue)

1. **Why pure Dart, not FFI/MuPDF?** FB2 is reflowable XML, not a binary raster
   format. Flutter's text engine (Impeller/Skia + HarfBuzz) already does the
   heavy native rendering; Dart only parses XML (cheap). MuPDF/FBReader are for
   PDF/DjVu and would force bitmap pages (no selectable text, theming, font
   resize, a11y) + GPL/AGPL licensing. **Pure Dart is ≥ native for FB2.**
2. **What is a "page" for reflowable FB2?** A **synthetic page** derived from a
   content-stable unit: `pageSize ≈ 1500 chars`. `totalPages = ceil(totalChars /
   pageSize)`, `currentPage = floor(furthestReadCharOffset / pageSize)`. Stable
   across sessions/devices (content-based, not layout-based). `pageSize` is a
   tunable named constant.
3. **Auto-advance vs commit-on-exit?** Position is tracked **automatically** (no
   manual entry); the daily count is committed **only on exit** from the reader;
   **peeking ahead must not inflate** progress.
4. **Up-only progress.** Progress is **monotonic** — re-reading earlier pages
   never decrements it and never double-counts (daily delta stays
   `max(0, furthest − priorFurthest)`). A **"Reset reading progress"** action is
   the deliberate escape hatch for a genuine re-read.
5. **Peek detection.** NOT by reading speed (fuzzy, per-user). Use a **dwell-time
   floor** (a one-sided "min plausible time per page"): a synthetic page only
   advances *confirmed progress* if it stays on-screen ≥ `T` (seed ≈ 1.5s,
   tunable; conservative so it can never false-flag a genuine reader). No
   gestures are ever restricted — we **observe, not restrict**.
6. **Bookmark ≠ progress.** A **resume bookmark** follows the current scroll
   position (incl. peeks) and only controls "reopen here"; **confirmed progress**
   is the monotonic furthest *read* page that drives stats.
7. **On exit:** commit confirmed progress via the existing
   `updateCurrentPage(now)`. If exiting *ahead* of confirmed progress (skimmed
   forward and stopped), show a **conditional dialog** — "Save page X, or keep
   page Y?" (default keep). Otherwise commit silently. No nag while reading.
8. **Reader style:** **continuous vertical scroll** by default (paginated is poor
   on phones, worse in landscape). Per-book reading settings: orientation lock,
   day/night, font family (serif↔sans), font size — **global defaults + per-book
   overrides**. Controls via a **tap-to-reveal overlay** (designer-owned).
9. **Library:** 3 shelves — **Reading / Not started / Finished** — derived from
   progress + `finishedAt`. Books shown as **cover-image cards** (designer-owned)
   while keeping the minimalist style.
10. **Books come from imported FB2 files.** Metadata (title/author/series) is
    **auto-extracted** from `<description>`; only **missing** fields prompt the
    user. Duplicate imports (same content hash) are detected.
11. **FB2-only pivot.** Remove manual book creation + manual page editor. The
    core `updateCurrentPage` engine **stays** — it is now driven by the reader.
12. **Backup = full restore, forward-extensible.** Redesign as a **schema-driven
    full snapshot** (all tables/columns, version-tagged) + the **FB2 files**, in
    a **zip**. New columns/tables flow through with **no backup-code change**. No
    legacy `.json` compatibility (no real backups exist yet). **Reminders are
    excluded** (device-local OS state; concept under review). Derived progress is
    **recomputed** on import.
13. **Backend-ready architecture.** Keep ports-and-adapters: cubits depend on
    **repository interfaces**; impls swap at DI. Add **client-generated UUID**
    identity + an **injected id-generator seam** now (painful to retrofit).
    **Do NOT build sync infra** now (YAGNI) — offline-first stays; a backend is a
    future swappable repository decorator.

---

## Architecture Decisions (ADRs — workers & reviews must hold the line)

- **ADR-1 — FB2-only.** No manual book/page UI. `updateCurrentPage` retained,
  reader-driven.
- **ADR-2 — Synthetic pages** from char offset; `pageSize` tunable constant;
  device-independent.
- **ADR-3 — Monotonic up-only progress;** daily delta math unchanged (single
  source of truth = `ProgressEngine`, AC-NF5 grep test preserved); reset action
  for re-read.
- **ADR-4 — Bookmark decoupled from confirmed progress.**
- **ADR-5 — Dwell-floor peek detection** (one-sided min-time-per-page). *RESOLVED:
  in MVP, with the conditional on-exit Save/Keep dialog.*
- **ADR-6 — Continuous vertical scroll;** reader settings global + per-book
  overrides.
- **ADR-7 — UUID identity + injected id-generator seam** (mirrors the existing
  injected clock). Offline-first; backend = future repository decorator; no sync
  infra now.
- **ADR-8 — Backup v3:** schema-driven full snapshot + zip-with-files;
  forward-extensible; no back-compat; reminders excluded; recompute-on-import;
  reject newer-version backups.
- **ADR-9 — Reader/library UI owned by the designer agent** before any frontend
  work (designer → flutter-developer). Tap-to-reveal overlay recommended.

---

## Acceptance Criteria

| ID | Criterion | Subplan |
|----|-----------|---------|
| AC-R1 | Importing an `.fb2` copies it to app-private storage and creates a book with metadata auto-read from `<description>`. | sp-r3 |
| AC-R2 | Missing/partial FB2 metadata → user is prompted for **only** the missing fields. | sp-r3, sp-r5 |
| AC-R3 | Re-importing the same file (same content hash) is detected (no silent duplicate). | sp-r3 |
| AC-R4 | Library shows 3 shelves — Reading / Not started / Finished — correctly derived. | sp-r5 |
| AC-R5 | Books render as cover-image cards (cover from FB2 `<binary>`, placeholder if none); minimalist style retained. | sp-r4, sp-r5 |
| AC-R6 | No UI path exists to create a manual (non-FB2) book or type a current page. | sp-r1, sp-r5 |
| AC-R7 | Reader renders MVP elements (paragraphs, section titles, emphasis/strong, cover + inline images, TOC) in continuous vertical scroll. | sp-r2, sp-r6 |
| AC-R8 | Reader settings (font size, serif/sans, day/night, orientation lock) persist as global defaults + per-book overrides. | sp-r1, sp-r6 |
| AC-R9 | A single tap toggles a controls overlay (top/bottom) with quick actions per the designer spec. | sp-r4, sp-r6 |
| AC-R10 | Synthetic page mapping is deterministic and identical across sessions/devices for the same file. | sp-r2 |
| AC-R11 | Progress is monotonic (up-only); re-reading earlier pages adds 0 to the daily count. | sp-r7 |
| AC-R12 | Pages skimmed faster than the dwell floor `T` do not advance confirmed progress. *(MVP — RESOLVED.)* | sp-r7 |
| AC-R13 | The resume bookmark tracks scroll position independently of progress; reopening returns to it. | sp-r7 |
| AC-R14 | On exit, confirmed progress is committed via `updateCurrentPage(now)`; exiting ahead of progress shows the conditional save/keep dialog. | sp-r7 |
| AC-R15 | "Reset reading progress" resets the book for a re-read. | sp-r7 |
| AC-R16 | Headline "pages read today", streaks, statistics and the habits grid update from reader-committed progress with no engine change. | sp-r7 |
| AC-R17 | v2→v3 migration is additive and non-destructive; existing rows preserved; UUIDs backfilled; id-generator seam injected. | sp-r1 |
| AC-R18 | Backup v3 = zip {manifest (schema-driven full snapshot, version-tagged) + `books/` files}; round-trip lossless; new columns/tables auto-included; reminders excluded; import recomputes derived progress; newer version rejected with a clear message. | sp-r8 |
| AC-R19 | Cubits depend only on repository interfaces; impls swappable at DI; no Drift/transport types leak into `domain` (grep-enforced). | sp-r1, sp-r6, sp-r7 |
| AC-NF1 | `fvm flutter analyze` = 0 issues; tests green; `dart format` idempotent; `ProgressEngine` remains the single home of the clamp (AC-NF5). | sp-r9 |

---

## Subplan structure

| # | Subplan file | Agent(s) | Depends on |
|---|--------------|----------|-----------|
| sp-r1 | `sp-r1-data-layer-schema-v3.md` — schema v3 migration, book file/format cols, UUID + id-seam, reading-settings storage, FB2-only/manual-removal | flutter-developer | — |
| sp-r2 | `sp-r2-fb2-parser-engine.md` — pure FB2 XML parser + synthetic-page engine + TOC | flutter-developer | — |
| sp-r3 | `sp-r3-book-file-storage.md` — import/copy to app-private dir, dedupe by hash, delete, missing-file handling | flutter-developer | r1 |
| sp-r4 | `sp-r4-design-spec.md` — bookshelf cover-cards + reader UI/controls spec | designer | — |
| sp-r5 | `sp-r5-library-shelves-ui.md` — 3 shelves, cover cards, status, remove manual entry | flutter-developer | r1, r3, r4 |
| sp-r6 | `sp-r6-reader-ui.md` — continuous-scroll renderer + reading settings/controls | flutter-developer | r2, r4 |
| sp-r7 | `sp-r7-progress-tracking.md` — dwell-floor, bookmark vs confirmed progress, on-exit commit + dialog, reset | flutter-developer | r2, r6 |
| sp-r8 | `sp-r8-backup-v3.md` — schema-driven snapshot + zip-with-files (replaces v2) | flutter-developer | r1, r3 |
| sp-r9 | `sp-r9-testing-qa-docs.md` — integration/golden flow, QA, docs/TODOS update | flutter-tester | all |

**Build order:** r1, r2, r4 (parallelizable) → r3 → r5/r6 → r7 → r8 → r9.

---

## Out of scope / deferred (Phase 2+)

- Footnotes/endnotes popups, tables, verse/poem formatting niceties, legacy
  non-UTF-8 encodings beyond common ones.
- EPUB/PDF formats (only PDF would ever justify a native/FFI path).
- Backend, accounts, sync engine, conflict resolution, tombstones/soft-delete,
  per-book notes/highlights (architecture leaves seams; nothing built).
- Rethink of local reminders now that progress is auto (separate future plan;
  see TODOS).

---

## Open decisions for CEO review

1. **Dwell-floor (AC-R12) in MVP or Phase-2?** Modest effort; sophistication
   worth a deliberate yes/no.
2. **FB2-only migration:** what happens to any pre-existing manual books on
   v2→v3 (legacy read-only vs. drop)? Effectively no userbase yet.
3. **Scope/sequencing:** is the 9-subplan cut right; any further phase-1 vs
   phase-2 line to draw to ship value sooner?
4. **Footnotes deferred** — acceptable for a "serious reader" MVP?
5. **Reset-progress UX** — confirm destructive-action treatment.

## CEO Review

**Verdict: APPROVE the pivot & architecture — HOLD SCOPE with targeted cuts.** "This
moves ReadLog from *tracker* to *reading app with built-in tracking* — a real moat."
Praised: closing the credibility gap (measured vs self-reported metric), preserving
`ProgressEngine`/`updateCurrentPage` so the existing 301-test safety net still guards
the money path, pure-Dart FB2 bet, cheap-now UUID seam, schema-driven backup.

**Rulings on the 5 open decisions:**
1. **Dwell-floor (AC-R12) → Phase-2.** Ship MVP with the simple monotonic rule; drop
   the dwell-floor *and* the conditional save/keep dialog from the first reader. It's
   the hardest-to-test, least-legible piece; tune `T` against real data later. Keep
   `dwellMs` in `ReadingTracker`'s event signature so Phase-2 is a pure-core change.
2. **Legacy manual books → KEEP, and keep a minimal manual-logging surface.** Biggest
   strategic finding (**R-1**): FB2 is niche; removing manual entry silently amputates
   the *paper-book / EPUB / PDF* user — ReadLog's founding use case. Recommends
   "**read FB2 in-app, or log any other book by hand**" (reader-first, manual-supported).
   A deliberate softening of ADR-1.
3. **Sequencing → split Phase-1 / Phase-2.** Phase-1 = r1–r7 with manual entry retained,
   reader proven on real books (dogfood). Phase-2 = the destructive removals (AC-R6) +
   backup v3 (r8). Never overlap "delete the old way" + "new way still settling" + a
   destructive format break in one drop.
4. **Footnotes → defer the popup, but degrade legibly.** Parser must render the marker /
   keep note text reachable; never drop content or leak raw XML. Tables/verse same.
5. **Reset-progress → full `confirmDestructive()` + explicit blast-radius copy** ("clears
   all reading history and its past contribution to your stats/streak; can't be undone").

**Risk register (top):** R-1 strands non-FB2 readers (HIGH); R-2 reader perf/OOM on large
books (HIGH); R-3 silent peek/confirmed divergence reads as a bug (MED); R-4 import
friction — needs Android `.fb2` intent-filter + helpful empty state (MED); R-5 backup
destructive import non-atomic (MED).

**Missing ACs a founder insists on:** AC-PERF (p95 frame <16ms on a ≥2MB/≥10-image
fixture, bounded memory — a *ship gate*); AC-PARSE-ROBUST (no crash/raw-XML on
malformed/odd-encoding; corpus of ≥5 real files); AC-IMPORT-INTENT (Android intent-filter
+ empty-state guidance); AC-CONTENT-LEGIBLE (deferred constructs degrade, never drop);
AC-MIGRATE-COMPAT (legacy books stay *fully trackable*); AC-BACKUP-CRASHSAFE (interrupted
import leaves prior library intact). Health score must land ≥ **96/100** (explicit in sp-r9).

## Eng Review

**Verdict: APPROVE WITH CONDITIONS.** Architecture respects the existing layering, the
single-transaction write path, and the AC-NF5 single-clamp source. Reader is "just a new
*caller* of the unchanged engine" — correct shape.

**De-risking found:** `xml 6.5.0`, `uuid 4.5.3`, `crypto 3.0.7`, `convert`, `petitparser`
are **already transitive in `pubspec.lock`** (drift→xml; others pull crypto/uuid). Only
**`archive` is genuinely new** — gate it on `fvm flutter pub add archive --dry-run` to
confirm it doesn't perturb the analyzer-7 / test pin. **Do not bump drift.**

**Conditions to fix in the subplans before implementation:**
- **C1 — Backup file+DB atomicity (sp-r8, top risk).** DB restore is transactional; files
  are not. Specify: validate version → extract to `books_import_tmp/` (sanitize entries —
  **zip-slip**) → DB restore txn → **last-step atomic dir swap** → startup **reconcile** for
  the crash window. Write as ACs, not a one-liner.
- **C2 — Migration backfill (sp-r1).** `uuid` can't be added `NOT NULL UNIQUE` to a
  populated table: add nullable → backfill via an **id seam wired into `AppDatabase`'s
  constructor** (migration runs before `getIt` DI — do NOT reach into the locator) →
  `CREATE UNIQUE INDEX`. Add a **frozen v2 schema fixture** (`test/helpers/v2_schema.dart`,
  mirroring `v1_schema.dart`) for the from:2→3 test.
- **C3 — `totalPages`/`finishedAt` under synthetic pages (sp-r1/r7).** "Finished" = furthest
  *confirmed char offset* reaches `totalChars` (don't rely on floor/ceil coinciding at the
  tail). Reader-driven commits stay in `[startPage, totalPages]`; the up-only tracker never
  emits a page below `confirmedProgress`, so the existing clamp is untouched (AC-NF5 holds).
- **C4 — Reading position storage (sp-r1).** Add `bookmarkOffset INT` + `confirmedOffset INT`
  **columns on `Books`, storing CHAR OFFSETS** (device-independent; a `pageSize` tune won't
  invalidate saved positions). Persist bookmark on a throttled cadence (~2–5s), confirmed on
  exit. Don't conflate with the settings store.
- **C5 — `ReaderSettings` = a table keyed by nullable `bookId`** (null row = global default,
  per-book row overrides). Not a KV blob.
- **C6 — DRY the recompute.** Extract the per-book recompute (already in
  `backup_service.dart:197`) into a pure `ProgressEngine.recomputeBook(...)`; call from both
  the v2 service and v3 import. Keeps "one math home" (AC-NF5).
- **C7 — Reader perf (sp-r6).** Parse in an isolate with a **timeout + error state**;
  `Fb2Document` must be a plain transferable structure; **decode FB2 images lazily** with
  `cacheWidth` caps (the real OOM risk). Add a large/image-heavy fixture.
- **C8 — Keep `BookDao.insertBookWithId`** for import even though manual `addBook`/`updateBook`
  go (don't let the "no manual creation" grep false-positive the import path). **Freeze the
  final `BookRepository` interface in sp-r1** so r3/r5/r7 build on a stable contract; update
  `test/helpers/mocks.dart` once.
- **C9 — 3 shelves** from a single `watchAllBooks()` split in the cubit (the established
  `HabitsCubit` pattern), not three DB watch queries.

**Eng scope recommendations (match CEO):** dwell-floor → Phase-2; and prefer a **curated v3
backup envelope** over fully-generic Drift introspection — because the *import* side can't be
generic anyway (recompute is table-aware), and a curated envelope keeps the strict typed
readers + reuses the proven import transaction (a new column = a one-line, type-safe DTO edit).

**Critical silent-failure gaps to close:** (a) backup file+DB partial restore (C1); (b) FB2
image-decode OOM (C7). Both currently untested in the subplans.

## Architect Synthesis — Decisions for User

The two reviews **converge**. Most findings are non-controversial engineering must-fixes
(C1–C9 + the new ACs) that I will fold into the subplans on approval. **Four items need your
call** because they touch decisions you made earlier:

- **D-A — Peek prevention (dwell-floor) in MVP or Phase-2?** Both reviewers say defer. Cost:
  in MVP, scrolling ahead *would* count toward progress — the very thing you wanted to prevent.
  Architect middle option: keep the **pure `ReadingTracker` dwell logic** (Eng's own test
  matrix shows it's unit-testable) but **drop the on-exit Save/Keep dialog** for MVP.
- **D-B — FB2-only vs keep a minimal manual logger?** CEO's strongest finding: FB2-only
  silently strands paper-book/EPUB/PDF readers (your founding use case). Recommends
  "reader-first, manual-supported." Conflicts with your Q4 "remove manual entries."
- **D-C — Adopt the Phase-1 / Phase-2 split?** Phase-1 = reader proven with manual entry
  retained; Phase-2 = destructive removals + backup v3. Low-cost de-risking. (Depends on D-B.)
- **D-D — Backup: fully-generic snapshot vs curated v3 envelope + a schema-coverage guard
  test?** Architect synthesis: curated envelope (type-safe, reuses proven recompute) **+ a
  test that introspects the schema and fails if any table/column isn't covered** — giving your
  "new fields can't be silently dropped" guarantee without generic fragility.

**RESOLVED (user, 2026-06-05) — final, not to be reopened:**
- **D-A → peek-prevention stays IN the MVP** as originally designed: dwell-floor **+** the
  conditional on-exit Save/Keep dialog. AC-R12 is MVP (not deferred). Reviewer "defer"
  recommendation overridden by owner.
- **D-B → FB2-only, confirmed** — manual book/page entry is removed (AC-R6 MVP). CEO R-1
  acknowledged and overridden by owner.
- **D-C → single delivery** in dependency build-order (r1→r9); no separate phased release.
- **D-D → fully-generic, schema-driven snapshot, confirmed** (ADR-8 stands); derived fields
  are still recomputed on import.

Reviewer **product** recommendations conflicting with the above are overridden by the owner.
Reviewer **engineering-safety** findings that do NOT conflict (Eng C1–C9 + the new
perf/robustness/import-intent/crash-safety ACs) are **ACCEPTED** and applied during each
subplan's implementation. The parent plan (these resolutions + the Eng Review conditions) is
authoritative over any stale wording in the subplan stubs. → Proceeding to Phase 4 (test specs).

## Test Specs

**Status: COMPLETE** — `plans/2026-06-05/test-specs.md` (test-first contracts, organized by subplan
sp-r1…sp-r9, ~150 TC-IDs, full AC→TC traceability). Built on the RESOLVED locked decisions (peek-prevention
+ Save/Keep dialog IN MVP; FB2-only; generic schema-driven backup; UUID + id-seam in `AppDatabase` ctor;
char-offset positions; finished-at-tail; `ReaderSettings` table; DRY `ProgressEngine.recomputeBook`; isolate
parse + lazy image decode; single `watchAllBooks` shelf split; frozen `BookRepository` interface). Covers
every AC (R1–R19, NF1) plus the CEO/Eng-added AC-PERF / AC-PARSE-ROBUST / AC-IMPORT-INTENT /
AC-CONTENT-LEGIBLE / AC-MIGRATE-COMPAT / AC-BACKUP-CRASHSAFE ship gates. Conflict verdict: **CLEAR**
(expected breakage scoped to the FB2-only + backup-v3 pivots; engine money-path + 301-test net preserved).
