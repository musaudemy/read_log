---
name: reader-hyphenation-and-line-spacing
status: done
created: 2026-06-15
implemented: 2026-06-15 (branch feat/reader-hyphenation, off post-goals 4af3570)
parent: none
---

> **DONE (2026-06-15).** Implemented on `feat/reader-hyphenation` (a git worktree off
> the clean post-goals commit `4af3570`, so the goals session's tree was never
> touched). **1060 tests green · analyze 0 · format idempotent.** Key as-built
> deviations from the plan (all sound, recorded for the next maintainer):
> - **Render-side, not parse-time isolate (Eng H2's permitted alternative).**
>   Hyphenation runs in a `LayoutBuilder` via `hyphenatorx`'s width-aware `wrap()`
>   with a bounded LRU — no `Fb2InlineRun` model change, no isolate/asset-loading
>   complexity. Perf is device-deferred (like AC-PERF).
> - **Per-PARAGRAPH dominant-script routing** (Cyrillic→ru, else en_us), not
>   per-word — safe: a minority-script word simply isn't matched by the other
>   language's patterns, so it's left intact (no mis-hyphenation).
> - **Only ALL-PLAIN body paragraphs hyphenate** (a styled/cite/epigraph paragraph
>   renders ragged-right without word-breaking) — TODO-HY3. This is also what keeps
>   the offset model untouched (no run-split interaction).
> - **The A/B spike (Task A1) was replaced by an inline probe** (rendered a U+00AD
>   word to a PNG and eyeballed it): confirmed Flutter 3.35.7 breaks at the soft
>   hyphen but paints NO glyph → Strategy B (real hyphens) as locked.
> - **`hyphenatorx` bundles all 72 lang assets (~1.5 MB compressed)**, not just
>   ru+en_us (the package declares `assets/` wholesale). Acceptable; vendoring to
>   ~56 KB is TODO-HY2.
> - Compact line spacing uses the **`−/dots/+` stepper** (Eng M1), not a 5th segment.

# Reader: Hyphenation ("text wrapping") + Compact line spacing

## Goal

Improve the FB2 reading experience by (A) adding **hyphenation** so justified
body text breaks long words instead of opening "rivers" of whitespace, and (B)
adding a new **Compact** line-spacing step (~1.05×) below today's "Tight" (1.25×)
so leading can be as tight as in other reading apps. **This feature needs no DB
migration at all** (line-spacing rides the existing free-text column; hyphenation
is always-on with no persisted setting).

> **⚠️ CONCURRENCY (corrected post-review — see "Post-review revisions" at the
> bottom):** The `goals-and-analytics` session's work is **already in this working
> tree, uncommitted** — schema is now **v8** (habits→goals, a *destructive*
> migration), the whole `features/habits/` tree is deleted, `Goals`/`goal_dao`/
> `goal_engine` added, `locator.dart`/`router.dart`/`home_shell.dart`/statistics
> files modified. HEAD is still `9b9960f`. So this is **not** a future race — we
> share a **dirty tree mid-refactor**. Isolation (a git worktree) is the first
> decision at the approval gate.

---

## Q&A (decisions already made)

**Q1 — what "text wrapping" means → `Hyphenation`.** Keep justified body text;
break long words at syllable boundaries (the user accepted the justified +
hyphenated preview, with a visible hyphen: `со-` at the line end). NOT the
justify⇄left toggle, NOT a custom alignment control.

**Q2 — tighter line spacing → add a new `Compact` step (~1.0–1.05×)** below the
existing four. Keep Tight/Normal/Relaxed/Loose unchanged; add a fifth, tightest
option. (The `line_spacing` column is already free-text TEXT, so a new enum
value/token is **schema-free**.)

**Decided by the architect (not re-asking):**
- **Hyphenation languages = Russian + English.** The corpus is Cyrillic-heavy
  (global instructions + the in-code "rivers over a Cyrillic corpus" note); English
  is the obvious second. Per-word script routing (Cyrillic→`ru`, Latin→`en_us`).
- **Hyphenation is always-ON (no persisted toggle) for v1.** A toggle would need a
  new `ReaderSettings` column = a v7→v8 migration = a **collision** with the
  concurrent session. Always-on is also the e-reader default. A future on/off
  toggle is a deferred TODO (TODO-HY1).
- **Package = `hyphenatorx`** (pub.dev 1.5.11, BSD-3, deps = *Flutter only*, offline
  TeX pattern assets, supports `ru` + `en_us`). Pure-Dart, so it should NOT perturb
  the analyzer-7 / drift / test pins — but that is an explicit gate (Task A0).

---

## ⚠️ The #1 technical constraint (read before estimating)

**Flutter does not natively render a hyphen glyph at a `U+00AD` soft-hyphen break.**
- flutter/flutter **#18443** ("line breaks at U+00AD *plus rendering a hyphen at the
  end of the line*") is **OPEN** (since 2018).
- flutter/flutter **#141867** ("Soft hyphens do not insert the hyphen after the
  break") was **closed as a duplicate** of #18443 and reports the break happens but
  **no hyphen is drawn on Android / macOS / Web** (reported on 3.16.5; no fix
  documented through the 3.x line).

So the naive "insert `U+00AD`, let Flutter draw the hyphen" path likely yields
words split **with no visible hyphen** on Android (our only target) — which reads as
a typo, not hyphenation. Two viable strategies, picked by an empirical spike:

| | **Strategy A — soft-hyphen (`U+00AD`)** | **Strategy B — width-wrap (real `-`)** |
|---|---|---|
| How | Insert `U+00AD` at every hyphenation point; Flutter's line-breaker chooses breaks | Measure with `TextPainter` against the laid-out width; insert a **real `-` + line break** where a word must split (`hyphenatorx.wrap` / a custom layout) |
| Justify | **Preserved** (Flutter still justifies) | **Lost** (explicit breaks make every line "final" → nothing to stretch) → ragged-right |
| Visible hyphen on Android | **Only if Flutter draws the glyph** (likely NOT — #18443 open) | **Yes** (it's a real character) |
| Cost / AC-PERF | Cheap, font-size-independent, reflows naturally | Re-measure on every width / font / size / margin / orientation change; heavier |
| Offset integrity | Render-only, gated to no-highlight/no-selection nodes (see design) | Same gating, but inserts real chars → must stay render-only |

**Decision rule (resolved in Task A1, the spike):**
- If the spike shows Flutter **3.35.7 on Android draws the hyphen** at a `U+00AD`
  break → **Strategy A** (best: justify + cheap + clean). Done.
- If it does **not** → escalate to the user at the approval gate with the honest
  tradeoff: **Strategy B = hyphenated + ragged-right (lose system justify)**, OR a
  bespoke justify-and-hyphenate render widget (larger; likely out of scope for a
  minimal app). **Recommended fallback = Strategy B (ragged-right + visible
  hyphens)** — it removes the rivers either way and matches many minimal readers.

> This fork is exactly what the Eng review must adjudicate, and what the user
> approves at the Phase-3 STOP. The plan is written so Task B (line spacing) is
> **independent** and ships regardless of how the hyphenation fork resolves.

---

## Current state (verified in code)

- **Body alignment** is hard-justified: `kBodyTextAlign = TextAlign.justify`
  (`lib/core/theme/reading_theme.dart:90`). Only the **body** role justifies
  (headings centered, quotes ragged, attribution right, verse centered) — so
  **hyphenation only needs to touch body paragraphs** (`_ParagraphView` in
  `reader_node_view.dart`). Big scope reducer.
- **Line spacing** = `ReadingLineSpacing { tight, normal, relaxed, loose }` with
  `lineSpacingHeights = {tight:1.25, normal:1.45, relaxed:1.7, loose:1.95}`
  (`reading_theme.dart:506`). The body role applies it via
  `ReadingTextStyles.resolve(... lineSpacing)`. A 4-way `SegmentedButton` drives it
  (`reader_settings_panel.dart:240`). Persisted as a free-text `'tight'|'normal'|…`
  token in the `reader_settings.line_spacing` column via `ReaderSettingsCodec`
  (`reader_settings_codec.dart`).
- **Schema is at v8** (CLAUDE.md's "v3" header is stale; the in-tree
  `app_database.dart` reads `schemaVersion => 8` after the uncommitted habits→goals
  refactor). `line_spacing` is a **nullable TEXT** column (added v6→v7); this feature
  needs **no** migration (no v8→v9 bump).
- **Char-offset model is sacred.** `Fb2InlineRun.text` lengths drive synthetic
  pages, confirmed/bookmark offsets, **highlight splitting** (`applyHighlights`
  slices `run.text` at model offsets) and **selection capture**
  (`modelOffsetForContentOffset`, the C-CRIT-1 content↔model translation). Inserting
  hyphen/soft-hyphen characters into rendered text would desync these **iff** an
  offset consumer is active. → The design below inserts hyphenation **only on the
  no-highlight, no-selection body path**, leaving every offset invariant
  byte-identical to today.

---

## Approach / design

### Task A — Hyphenation (justify-preserving intent; spike-gated)

**A new pure-ish seam** mirroring `ReminderScheduler` / `MidnightScheduler`:

- `lib/core/text/reading_hyphenator.dart` (NEW):
  - `abstract class ReadingHyphenator { String hyphenate(String runText); }`
    returning the run text with the chosen break marker inserted (`U+00AD` for
    Strategy A; for Strategy B the widget calls a width-aware variant instead).
  - `HyphenatorxReadingHyphenator` — wraps `hyphenatorx`; loads `ru` + `en_us`
    pattern assets once (async at startup), routes **per word** by script
    (Cyrillic→`ru`, Latin→`en_us`), and **skips** words < ~6 chars / with digits /
    already containing a hyphen. Bounded **LRU cache** keyed by source word (fling
    re-builds must be allocation-cheap — AC-PERF).
  - `NoopReadingHyphenator` — identity (returns input). The test/degrade default and
    the value used until patterns finish loading, so the reader **never blocks** on
    pattern load and a load failure degrades to today's behavior (no crash).
- **DI:** register in `lib/core/di/locator.dart`; **load patterns post-`runApp`,
  fire-and-forget, in its own try/catch** (mirror `armReminders` init-isolation in
  `main.dart`) so a pattern-load hiccup never routes to the DB-recovery screen.
- **Render wiring (the ONLY behavioral edit):** in `_ParagraphView.build`
  (`reader_node_view.dart`), in the **`overlapping.isEmpty` + `selectionTracker ==
  null`** branch only, map each body run's text through the hyphenator before
  building the body `TextSpan`. Highlighted nodes and selection-mode nodes take the
  **unchanged** path → `applyHighlights` / C-CRIT-1 / AC-NF5 stay byte-identical.
  Verse/heading/quote/subtitle/table/footnote are **not** hyphenated.
- **Offline:** declare the `hyphenatorx` pattern assets in `pubspec.yaml`
  (bundled — no network; the app is offline-only). Confirm `flutter pub get`
  resolves with **no** drift/analyzer/test version movement (Task A0).

> If the spike picks **Strategy B**, the render wiring becomes a small
> width-measuring body widget (LayoutBuilder + TextPainter or `hyphenatorx.wrap`)
> that emits real `-` + breaks and renders ragged-right; the seam + gating + caching
> design is unchanged. The body alignment for hyphenated paragraphs flips to
> `TextAlign.start` (a one-line change at the call site, not the global token).

### Task B — Compact line-spacing step (independent, schema-free)

- `reading_theme.dart`: add `ReadingLineSpacing.compact` as the **first** enum
  member; add `compact: 1.05` to `lineSpacingHeights` (final value eyeball-tuned on
  device — target "as tight as other apps" without glyph clipping; `1.0` is also
  safe in Flutter, glyphs overflow the line box rather than clip).
- `reader_settings_codec.dart`: add the `'compact'` token to
  `_encodeLineSpacing` / `_decodeLineSpacing`. Unknown/legacy tokens still → `normal`
  (no migration; old rows unaffected).
- `reader_settings_panel.dart`: add a 5th `ButtonSegment` (Compact). **Watch
  horizontal overflow** on the ~85%/420 px panel with 5 text segments — if it
  overflows, shorten labels (e.g. "Compact"→"Min") or wrap; a visual check is part
  of the AC. No cubit/store API change (`setLineSpacing` already takes the enum).

---

## Acceptance Criteria

| ID | Criterion | Test |
|----|-----------|------|
| AC-HY1 | A long word in a narrow justified column **breaks across lines** instead of forcing a whitespace river (Strategy A) or pushing whole-word (B). | TC-HY-SPIKE-001 (golden/metrics) |
| AC-HY2 | The break shows a **visible hyphen** on Android Flutter 3.35.7 (the spike’s pass/fail gate that picks A vs B). | TC-HY-SPIKE-001 (device golden) |
| AC-HY3 | Russian **and** English words both hyphenate; words <6 chars / with digits / pre-hyphenated are left intact. | TC-HY-ENGINE-001..004 |
| AC-HY4 | **Offset integrity:** a book with highlights renders identical model offsets; selection-mode capture (C-CRIT-1) and highlight backgrounds (AC-NF5) are byte-identical to pre-change (hyphenation is skipped on those nodes). | TC-HY-OFFSET-001/002 (reuse C-MAP / C-HL fixtures) |
| AC-HY5 | Hyphenation degrades safely: before patterns load, on load failure, and for non-body roles → today's rendering, **no crash, no blocked frame** (Noop until ready; init-isolated). | TC-HY-DEGRADE-001/002 |
| AC-HY6 | **AC-PERF preserved:** hyphenation is cached (no per-frame re-compute on fling); the device p95-frame gate (`integration_test/reader_test.dart`) still passes. | TC-HY-PERF-001 (device, deferred like AC-PERF) |
| AC-HY7 | `hyphenatorx` resolves with **no** change to drift/drift_dev/analyzer/test pins; `flutter analyze` 0 issues; `dart format` idempotent. | TC-HY-PIN-001 (CI/manual) |
| AC-LS1 | A new **Compact** line-spacing step exists (height ≈1.05×), tighter than Tight; the control shows 5 options and selecting Compact tightens the body leading. | TC-LS-THEME-001, TC-LS-WIDGET-001 |
| AC-LS2 | Compact **round-trips** through the codec (`'compact'` ⇄ enum); an unknown/legacy token still decodes to `normal`; **no schema/version bump**. | TC-LS-CODEC-001/002 |
| AC-LS3 | The 5-segment control does not overflow / clip on a phone-width panel at `textScaleFactor` up to 1.3. | TC-LS-WIDGET-002 (golden/layout) |
| AC-NF | No DB `schemaVersion` change; `goals-and-analytics` session’s migration is untouched; existing reader specs stay green. | grep + full suite |

---

## Tasks

### Task A0: Dependency-pin safety gate
**Agent:** devops (or flutter-developer)
**Files:** `pubspec.yaml`, `pubspec.lock`
**Do:** add `hyphenatorx: ^1.5.11`, run `fvm flutter pub get`, **diff `pubspec.lock`**
and confirm drift/drift_dev/analyzer/test/bloc_test are **unchanged** (CLAUDE.md
pin discipline). If it forces any bump → STOP, report (fallback: a smaller
hyphenation lib or a bundled-pattern Liang implementation). Declare pattern assets.
**Gate:** green `pub get` + unchanged pins before any code.

### Task A1: Hyphenation rendering spike (resolves Strategy A vs B)
**Agent:** flutter-developer (+ flutter-tester for the golden)
**Files:** a throwaway widget test / golden `test/spike/soft_hyphen_spike_test.dart`
(+ a 2-minute manual device note if needed).
**Do:** render a known long RU and EN word in a narrow constrained `Text` with
`U+00AD` inserted, justified; assert (a) the line **breaks** at the soft hyphen
(TextPainter line metrics) and (b) via golden whether a **hyphen glyph is painted**.
**Output:** a one-paragraph verdict in this plan → pick **A** or **B**. This gates
Task A2's shape.

### Task A2: Hyphenator seam + engine
**Agent:** flutter-developer
**Files (new):** `lib/core/text/reading_hyphenator.dart`,
`test/core/text/reading_hyphenator_test.dart`
**Files (edit):** `lib/core/di/locator.dart`, `lib/main.dart` (post-runApp,
init-isolated load).
**Do:** the `ReadingHyphenator` interface + `Hyphenatorx…` impl (per-word script
routing, skip rules, bounded LRU cache) + `Noop…`. Pure unit tests (AC-HY3).

### Task A3: Reader render wiring (the gated body path)
**Agent:** flutter-developer
**Files (edit):** `lib/features/reader/presentation/widgets/reader_node_view.dart`
(only `_ParagraphView`’s no-highlight/no-selection branch), the cubit/state thread
to pass the injected hyphenator into the list item → node view.
**Files (edit, light):** `reader_list_item.dart`, `reader_cubit.dart`/`reader_state.dart`
(thread the hyphenator handle, like `palette`/`lineSpacing` are threaded).
**Do:** map body run text through the hyphenator on the safe path only. Strategy A
→ keep `kBodyTextAlign`; Strategy B → ragged-right + width-wrap widget. Add
offset-integrity regression tests (AC-HY4) reusing existing C-MAP/C-HL fixtures +
degrade tests (AC-HY5).

### Task B1: Compact line-spacing step
**Agent:** flutter-developer
**Files (edit):** `lib/core/theme/reading_theme.dart`,
`lib/features/reader/domain/reader_settings_codec.dart`,
`lib/features/reader/presentation/widgets/reader_settings_panel.dart`
**Tests:** `test/core/theme/reading_theme_test.dart` (map has 5, compact tightest),
codec round-trip (`'compact'`), panel widget shows 5 segments + no overflow.
**Do:** add the enum value + token + segment. **Independent of Task A** — can land
first.

### Task C: Docs + TODOs
**Agent:** architector (self) after green
**Files:** `CLAUDE.md` (reader typography note; correct the stale "v3"→v7 if touched),
`TODOS.md` (add **TODO-HY1** future on/off hyphenation toggle + any Strategy-B
follow-ups). The reading-theme comment already references "real hyphenation is
TODO-FMT-1" — link this work to it.

---

## Inter-module impact

- **No DB / schema / backup change** → backup v3 snapshot, migrations, and the
  concurrent `goals-and-analytics` migration are **untouched**. This is the headline
  safety property.
- **Shared-file overlap with the other session** (merge risk, not logic risk):
  `locator.dart`, `main.dart`, `pubspec.yaml`. The other session is statistics/
  habits-facing, so overlap is small; expect a trivial rebase. Reader files
  (`reader_node_view.dart`, `reader_settings_panel.dart`, `reading_theme.dart`,
  `reader_settings_codec.dart`) are **this feature's** surface — low cross-session
  contention.
- **AC-NF5 single-clamp / single-recompute** and **C-CRIT-1 selection mapping** are
  preserved by construction (hyphenation never runs where an offset consumer is
  active). The grep guards stay green.

## Risks

1. **Flutter won't draw the soft-hyphen glyph on Android** (likely). → Spike-gated;
   fallback Strategy B (ragged-right + real hyphens). User decides at the gate.
2. **`hyphenatorx` perturbs the pinned graph.** → Task A0 hard gate; fallback to a
   lighter lib / bundled-pattern Liang impl.
3. **Per-frame hyphenation cost on fling** (AC-PERF). → Bounded LRU cache + only the
   no-highlight path; device perf gate re-run (deferred like AC-PERF today).
4. **5-segment control overflow** on narrow panels. → shorten labels / wrap; AC-LS3.
5. **Mixed-language books** (RU body, EN quotes). → per-word script routing; unknown
   scripts simply pass through un-hyphenated (safe).

---

## Approval-gate decisions (LOCKED — 2026-06-15)

- **Alignment / fork → Strategy B (ragged-right + visible hyphens).** Full-justify is
  dropped for body paragraphs (`kBodyTextAlign` becomes `TextAlign.start` at the
  hyphenated call site, or per-paragraph). Visible real hyphens via width-aware
  break selection. **No device spike** (Task A1 dropped — the user accepted B
  directly; evidence that A fails on Android is strong enough). Strategy A is
  abandoned, not deferred.
- **Sequencing → wait for the goals-and-analytics commit, then implement.** Do NOT
  modify the shared dirty tree now. When the other session commits (HEAD advances
  past `9b9960f` with the goals work), branch `feat/reader-hyphenation` off the new
  clean HEAD and implement there. Until then this plan is **READY but BLOCKED on that
  commit**.
- Everything else per the adopted revisions below. Task A1 (spike) is removed; Task
  A3 implements B directly; AC-HY2 ("painted hyphen") becomes a device-eyeball polish
  check, not a gate.

## Post-review revisions (ADOPTED — supersede any stale text above)

The CEO + Eng reviews agreed **GO-WITH-CHANGES**. Adopted changes:

1. **Facts corrected.** Schema is **v8** (not v7); the goals refactor is **already
   in the working tree, uncommitted** (habits deleted, `Goals` added, a destructive
   v7→v8 migration). The "avoid a concurrent migration collision" rationale is
   dropped; the true property is *this feature needs **no** migration*. CLAUDE.md's
   stale header is "v3"→ should read **v8** (Task C).
2. **Strategy B is the baseline** (ragged-right + real visible hyphens). Strategy A
   (soft `U+00AD`, keeps justify) is almost certainly dead on Android (#18443 open,
   #141867 confirms no painted glyph). **A hyphenless mid-word break must NOT ship**
   (CEO: worse than rivers — reads as a typo). So: optionally run the spike as a fast
   *disproof* of A; ambiguous ⇒ treat as fail ⇒ B. AC-HY2 (painted hyphen) is
   **device-deferred** (not headlessly answerable), like AC-PERF. Bespoke
   justify+hyphenate layout = **hard NO / TODO-only**.
3. **Performance (Eng H2).** Run the expensive TeX pattern-matching **once at parse
   time in the existing FB2 isolate**, annotating each `Fb2InlineRun` with a **new,
   separate `hyphenatedText`/break-candidates field** — **never mutate `.text`**
   (`.text` lengths stay the sole model-offset source for pages/highlights/
   selection, C-CRIT-1). The render path reads the new field only on the gated
   branch. A bounded LRU is a *fallback*, not the primary mechanism.
4. **No state-shape change (Eng C2).** Resolve the hyphenator from `getIt` and pass
   it as a **render-only constructor dep** into `Fb2NodeView`/`_ParagraphView` (like
   `binaries`). **Never** put it in `ReaderState`/Equatable `props` (it's a stateful
   app-singleton seam; would break equality or lie in `props`).
5. **Hard offset gate (Eng C3).** The hyphenated branch is a **new**
   `selectionTracker == null && highlightsForNode(...).isEmpty` precondition at the
   call site (the early-return inside `applyHighlights`), as a guarded condition —
   not a comment. Add a grep/structural guard (mirrors AC-NF5) so a refactor can't
   widen it. Test **both** sub-conditions (a highlighted node; selection-mode active).
6. **UI: drop the 5-segment `SegmentedButton` (Eng M1).** It overflows the ≤420 px
   panel. Reuse the existing `−/dots/+` stepper pattern (the font-size control) for
   line spacing — DRY, scales to 5 steps, no overflow. Test at 320 dp / `textScale`
   1.3.
7. **Compact value (CEO/Eng L1).** Floor **≥ 1.05×** unless a device check proves
   1.0 is clean on all three reader fonts (Cyrillic descenders). Assert
   `compact < tight < normal < relaxed < loose`.
8. **Mixed-script (Eng M2).** A word containing **both** Cyrillic and Latin letters
   is **skipped** (conservative — a missed hyphenation is invisible, a wrong one is
   jarring). Per-word route otherwise (Cyrillic→`ru`, Latin→`en_us`).
9. **Pin gate hardened (Eng H3).** Task A0 also verifies `hyphenatorx`'s `environment:`
   SDK upper bound admits **Dart 3.9.2** (the package is ~2 yrs stale), uses the
   **async asset-load path with ONLY `ru`+`en_us` bundled** (not the 13.3 MB
   all-71-langs sync path), and records the APK-size delta. Fallback: a bundled-pattern
   Liang implementation if resolution is blocked.

## CEO Review

**Verdict: GO-WITH-CHANGES** (Mode: HOLD SCOPE + one cut). Full text retained:

- Always-on hyphenation (no toggle) is the right MVP call; Compact step is a
  near-zero-cost direct answer to the user's complaint — ship it **first** to bank a
  guaranteed win independent of the hyphenation fork.
- **Cut:** bespoke justify-and-hyphenate render engine = hard NO-BUILD (TODO only).
- **Strategy A's hyphenless-break failure mode is NOT shippable** — strictly worse
  than today's rivers (reads as a typo/corruption). Hard-gate A on a *painted* hyphen.
- **Recommended ship default: Strategy B** (ragged-right + visible hyphens). It
  trades a constraint the user *assumed free* (justify) for the outcome they *wanted*
  (no rivers) — but it visibly changes every page, so it must be the user's explicit
  call at the gate.
- Missing-before-build: `_ParagraphView` needs a **new** gated branch (the safe path
  isn't an existing widget-level branch); ambiguous-spike ⇒ B; Compact clipping
  tested on all three fonts.
- Top must-fix: (1) hard-gate A on a painted hyphen; (2) pre-decide A-if-proven-else-B
  with B as floor + put the exact justify-vs-ragged question on the approval gate;
  (3) forbid the bespoke engine + correct the `_ParagraphView` claim.

## Eng Review

**Verdict: GO-WITH-CHANGES.** Full findings (severity-tagged) retained:

- **C1 (CRITICAL):** schema is already **v8** in-tree (goals refactor merged into the
  working tree, uncommitted; destructive habits→goals migration). Re-baseline; drop
  the concurrent-collision framing. → adopted (rev 1).
- **C2 (CRITICAL):** don't thread the hyphenator through `ReaderState` (Equatable
  `props` trap; it's an async app-singleton). Inject from `getIt` as a render-only
  dep. → adopted (rev 4).
- **C3 (CRITICAL):** the byte-identical-offset claim is **verified** — *no* hidden
  run-length consumer on the no-highlight/no-selection path (indent `WidgetSpan` is
  text-free; page mapping uses parse-time `node.charOffset`; `node.textLength` is
  parse-time). But make the gate a hard guarded precondition + grep guard; test both
  sub-conditions. → adopted (rev 5).
- **H1 (HIGH):** Strategy A ~dead on Android; AC-HY2 not headlessly answerable
  (device-deferred); spike = fast disproof; B is baseline. → adopted (rev 2).
- **H2 (HIGH):** per-build width-measurement (B) risks AC-PERF — move pattern-matching
  to parse-time isolate on a **new** `Fb2InlineRun` field, keep `.text` sacred. →
  adopted (rev 3).
- **H3 (HIGH):** `hyphenatorx` 2 yrs stale — verify Dart-3.9.2 SDK bound, async
  2-lang asset path (not 13.3 MB), APK delta; fallback Liang impl. → adopted (rev 9).
- **M1:** 5-segment `SegmentedButton` overflows ≤420 px — use the `−/dots/+` stepper.
  → adopted (rev 6).
- **M2:** mixed-script word → skip. → adopted (rev 8).
- **M3:** body-only scope is right; quote hyphenation is a trivial later extension on
  the same seam (deferred).
- **L1/L2/L3:** compact ≥1.05 (assert `compact<tight`); first enum member is
  token-safe (no `.index` dependence); CLAUDE.md is v3→**v8**.
- Eng A/B adjudication: **B is the only cleanly-buildable option here**; A is a
  30-min disproof.

## Test Specs

Authored — see `plans/2026-06-15/test-specs-reader-hyphenation.md` (24 TCs: 22
headless-CI, 2 device-deferred; full AC→TC matrix + conflict analysis). Every AC
covered; only **AC-HY2** (painted-hyphen pixel check) is device-deferred, like
AC-PERF. Conflict verdict: **CLEAR** (expected breakage confined to the line-spacing
control + spacing-token table; no schema/migration interaction).
