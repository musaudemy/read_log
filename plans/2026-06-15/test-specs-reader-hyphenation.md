---
name: test-specs-reader-hyphenation
status: ready
created: 2026-06-15
parent: reader-hyphenation-and-line-spacing
authored-by: testing agent (test-first / spec-authoring)
---

# Test Specs — Reader Hyphenation (Strategy B) + Compact line spacing

These are the **acceptance-defining** test contracts for
`plans/2026-06-15/reader-hyphenation-and-line-spacing.md`, written against the
**LOCKED** approval-gate decisions + ADOPTED post-review revisions. They are the
"done" definition: when every headless-CI TC here is GREEN (and the two
device-deferred gates pass on an emulator, exactly like the existing AC-PERF), the
feature is correctly implemented.

> **Scope guard (do not violate while implementing):** the only model change is a
> **new, separate** annotation field on `Fb2InlineRun` populated at parse time —
> **`.text` is never mutated** (it stays the sole model-offset source for synthetic
> pages, highlight splitting, and C-CRIT-1 selection mapping). Hyphenation is
> consulted **only** on the `_ParagraphView` no-highlight (`overlapping.isEmpty`) +
> no-selection (`selectionTracker == null`) render branch. The hyphenator is a
> render-only `getIt` dep, **never** in `ReaderState`/Equatable props.

## Conventions matched (from the existing suite)
- Framework-free token specs are **pure** `flutter_test` (no pump), mirroring
  `test/core/theme/reading_theme_test.dart` + `synthetic_pages_test.dart`.
- Widget specs use the `PumpApp` helper (`test/helpers/pump_app.dart`) and the
  `renderedLeaves`/`leavesOf` `TextSpan`-walk pattern from
  `reader_highlight_render_test.dart`.
- Real-cubit + `mocktail` mocks + `registerCommonFallbacks` + `fb2_fixtures.dart`
  follow `reader_settings_panel_test.dart` / `reader_offset_mapping_test.dart`.
- Grep/structural guards read production source from cwd-root, mirroring
  `test/core/progress/ac_nf5_grep_test.dart` (the AC-NF5 guard style).
- Device-deferred perf/eyeball gates live in `integration_test/`, mirroring
  `integration_test/reader_test.dart` (excluded from headless `fvm flutter test`).
- IDs follow the seed (`TC-HY-*` / `TC-LS-*`); test **names** read as
  specifications and cite their AC.

---

## New / touched test files

| Test file | Type | Area | CI |
|---|---|---|---|
| `test/core/text/reading_hyphenator_test.dart` | unit | Hyphenator engine | headless |
| `test/core/text/reading_hyphenator_cache_test.dart` | unit | Cache/idempotency | headless |
| `test/core/fb2/fb2_inline_run_hyphenation_test.dart` | unit | Parse-time annotation field | headless |
| `test/features/reader/presentation/reader_hyphenation_render_test.dart` | widget | Gated render + degrade | headless |
| `test/features/reader/presentation/reader_hyphenation_offset_integrity_test.dart` | widget+unit | Offset integrity (C-MAP/C-HL reuse) | headless |
| `test/core/text/hyphenation_gate_grep_test.dart` | grep/structural | Hard offset-gate guard | headless |
| `test/core/theme/reading_theme_test.dart` *(extend existing)* | unit | Compact line-spacing token | headless |
| `test/features/reader/domain/reader_settings_codec_test.dart` *(extend/create)* | unit | `'compact'` codec round-trip | headless |
| `test/features/reader/presentation/widgets/reader_settings_panel_test.dart` *(extend existing)* | widget | Line-spacing stepper (5 dots, no overflow) | headless |
| `test/core/text/hyphenatorx_pin_safety_test.dart` | structural | Pin/asset-path gate | headless (reads `pubspec.lock`) |
| `integration_test/reader_test.dart` *(extend existing)* | device | AC-PERF with hyphenation active | **device-deferred** |
| (manual device note in plan) | device-eyeball | Painted hyphen / ragged visual | **device-deferred** |

---

# Area 1 — Hyphenator engine (pure)

**Contract the implementation must satisfy** (the seam these tests pin):
```dart
// lib/core/text/reading_hyphenator.dart  (NEW)
abstract class ReadingHyphenator {
  /// Returns the break candidates for [word] as a list of char indices into the
  /// ORIGINAL word (each index is a position AFTER which a hyphen+break may be
  /// inserted), or an empty list when the word must not be broken. MUST be pure
  /// (no IO, no DateTime.now); MUST NOT mutate or re-case [word].
  List<int> breakPoints(String word);
}
class NoopReadingHyphenator implements ReadingHyphenator { ... } // always []
class HyphenatorxReadingHyphenator implements ReadingHyphenator { ... } // ru + en_us
```
> The exact return shape (break indices vs. a hyphenated variant string) is an
> implementation choice; **whichever is chosen, these TCs assert the BEHAVIOUR**
> (a known long word breaks; the skip rules hold; Noop is identity). If the
> implementer picks a `String hyphenate(String)` returning the word with real
> `-`+break markers, the assertions translate 1:1 (break present / absent) — the
> test names below are written behaviour-first so they survive either shape.

### TC-HY-ENGINE-001 — Russian word hyphenates *(unit, headless)*
- **File/symbol:** `reading_hyphenator_test.dart` → `HyphenatorxReadingHyphenator`
- **Covers:** AC-HY3
- **Arrange:** a loaded `HyphenatorxReadingHyphenator` (ru+en_us patterns); a long
  Russian word that the plan's preview used, `'предложение'` (and `'словосочетание'`).
- **Act:** `breakPoints('предложение')`.
- **Assert:** non-empty; every index is in `1..word.length-1` (never at the very
  start/end); the implied pieces re-concatenate to the original word exactly
  (no char added/dropped/recased) — i.e. round-trip identity of the *letters*.

### TC-HY-ENGINE-002 — English word hyphenates *(unit, headless)*
- **File/symbol:** same file → `HyphenatorxReadingHyphenator`
- **Covers:** AC-HY3
- **Arrange:** loaded en_us hyphenator; `'hyphenation'` and `'extraordinary'`.
- **Act:** `breakPoints('hyphenation')`.
- **Assert:** non-empty; a break exists at a known interior syllable boundary
  (assert "contains an index strictly between 1 and length-1", not an exact
  pattern set — keeps the test resilient to TeX-pattern minutiae); pieces
  re-concatenate to the original.

### TC-HY-ENGINE-003 — Skip rules: short / digit / pre-hyphenated *(unit, headless)*
- **File/symbol:** same file → `HyphenatorxReadingHyphenator`
- **Covers:** AC-HY3
- **Arrange:** loaded hyphenator.
- **Act/Assert (table-driven, `breakPoints(...) == []` for each):**
  - words `< 6` chars: `'дом'`, `'cat'`, `'the'`, `'река'` → `[]` (the <6 floor).
  - words containing a digit: `'mp3'`, `'H2O2содержащий'`, `'covid19vaccine'` → `[]`.
  - already-hyphenated words: `'из-за'`, `'well-known'`, `'кое-как'` → `[]`.
- **Assert reason:** each is the "left intact" guarantee — a missed hyphenation is
  invisible; the engine must never offer a break in these.

### TC-HY-ENGINE-004 — Mixed Cyrillic+Latin word is skipped *(unit, headless)*
- **File/symbol:** same file → `HyphenatorxReadingHyphenator`
- **Covers:** AC-HY3 (Eng M2 / rev 8)
- **Arrange:** loaded hyphenator.
- **Act/Assert:** `breakPoints('Windowsовский')`, `breakPoints('проdесли')`,
  `breakPoints('Тест123')` (digit+mixed) → all `[]` (a word containing BOTH a
  Cyrillic and a Latin letter is never hyphenated — conservative).
- **Control (must NOT be skipped):** a pure-Cyrillic and a pure-Latin long word in
  the SAME call set DO return non-empty (proves the skip is *mixed-script*, not
  "skip everything non-ASCII").

### TC-HY-ENGINE-005 — `NoopReadingHyphenator` is identity *(unit, headless)*
- **File/symbol:** same file → `NoopReadingHyphenator`
- **Covers:** AC-HY5 (the degrade/until-loaded default)
- **Arrange:** a `NoopReadingHyphenator`.
- **Act/Assert:** for a battery of words (RU long, EN long, short, mixed, digit)
  `breakPoints(w) == []` for every input — the Noop never offers a break, so a
  reader using it renders byte-identically to today (no hyphens).

### TC-HY-ENGINE-006 — Per-word script routing *(unit, headless)*
- **File/symbol:** same file → `HyphenatorxReadingHyphenator`
- **Covers:** AC-HY3 (per-word Cyrillic→ru, Latin→en_us routing)
- **Arrange:** loaded hyphenator.
- **Act/Assert:** a known RU-only word routes through `ru` (non-empty), a known
  EN-only word routes through `en_us` (non-empty), and an unknown-script word
  (e.g. Greek `'λογισμικό'`) passes through un-hyphenated (`[]`, safe — risk #5).

### TC-HY-CACHE-001 — Repeated lookups are stable + allocation-cheap *(unit, headless)*
- **File/symbol:** `reading_hyphenator_cache_test.dart` →
  `HyphenatorxReadingHyphenator` (the bounded-LRU *fallback*, rev 3)
- **Covers:** AC-HY6 (the AC-PERF cache invariant, headless backstop)
- **Arrange:** a loaded hyphenator.
- **Act:** call `breakPoints('предложение')` twice (and many distinct words in a
  loop to exercise the bound).
- **Assert:** the two results for the same word are **equal** (deterministic +
  cached, idempotent); a large distinct-word loop completes without throwing
  (bound holds, no unbounded growth crash). *(This is the headless backstop; the
  real per-frame cost is the device gate TC-HY-PERF-001.)*

---

# Area 2 — Parse-time annotation field (sacred `.text`)

**Contract:** `Fb2InlineRun` gains a NEW field (e.g. `hyphenation` / break-candidate
list or `hyphenatedText`) populated by the parser/isolate; `.text` and
`Fb2Node.textLength` are unchanged. `Equatable` `props` may include the new field,
but **`textLength`/offset math must not read it**.

### TC-HY-PARSE-001 — `.text` + `textLength` unchanged when annotated *(unit, headless)*
- **File/symbol:** `fb2_inline_run_hyphenation_test.dart` → `Fb2InlineRun` /
  `Fb2Paragraph.textLength`
- **Covers:** AC-HY4, AC-NF (the C-CRIT-1 "text is sacred" property)
- **Arrange:** construct an `Fb2InlineRun('предложение длинное')` WITH a populated
  hyphenation annotation and one WITHOUT.
- **Assert:** `.text` is byte-identical in both; `Fb2Paragraph(charOffset: 0,
  runs:[run]).textLength` is identical in both and equals `run.text.length` — the
  annotation contributes **0** to the model length.

### TC-HY-PARSE-002 — Parser populates the annotation only for eligible body words *(unit, headless)*
- **File/symbol:** `fb2_inline_run_hyphenation_test.dart` → `Fb2Parser.parseString`
- **Covers:** AC-HY3, AC-HY4
- **Arrange:** parse a small fixture with a long RU/EN body word, a short word, a
  digit word, and a pre-hyphenated word in one paragraph (extend `fb2_fixtures`
  with `fb2WithHyphenatableBody()` — realistic prose, no foo/bar).
- **Assert:** the long words carry a non-empty annotation; the short/digit/
  pre-hyphenated words carry an empty annotation; **`totalChars` equals the
  pre-feature value** for the same body (assert against the parse WITHOUT the
  annotation pass to prove no offset drift — AC-NF / the offset golden spirit).
- **Note:** if the implementer runs hyphenation at parse-time via the injected
  engine, the parser takes a `ReadingHyphenator` param defaulting to `Noop` so
  pure parser tests stay deterministic; this TC injects the real engine.

### TC-HY-PARSE-003 — `Fb2InlineRun` stays isolate-transferable *(unit, headless)*
- **File/symbol:** `fb2_inline_run_hyphenation_test.dart`
- **Covers:** AC-HY4, AC-HY6 (the annotation must cross the `compute` port — rev 3
  runs the pattern-match in the existing FB2 isolate)
- **Arrange:** build an `Fb2Document` containing annotated runs.
- **Assert:** the new field is a plain transferable type (`List<int>` / `String` /
  `bool`/`List` only — NO Flutter object, NO closure); assert structurally that the
  field's runtime type is a const-constructible/JSON-plain type (a guard mirroring
  the `fb2_document.dart` "isolate-transferable" contract). *(Cross-checked by the
  grep guard TC-HY-GREP-002 below that `core/fb2/` imports no Flutter.)*

---

# Area 3 — Gated render + degrade (widget)

These drive the REAL render path (`ReaderListItem` → `Fb2NodeView` →
`_ParagraphView`), using the `renderedLeaves` `TextSpan`-walk from
`reader_highlight_render_test.dart`. The hyphenator is passed as a render-only
constructor dep (the new `hyphenator:` param on `Fb2NodeView`/`ReaderListItem`).

### TC-HY-RENDER-001 — Body hyphenates on the no-highlight/no-selection path *(widget, headless)*
- **File/symbol:** `reader_hyphenation_render_test.dart` → `ReaderListItem`/`_ParagraphView`
- **Covers:** AC-HY1, AC-HY3
- **Arrange:** a narrow column (`SizedBox(width: 160)`) with a single body
  `Fb2Paragraph` whose runs contain a known long word, annotated with a break
  candidate; pass a **real/stub hyphenator** that returns a known break;
  `highlights: const []`, `selectionTracker: null`.
- **Act:** pump.
- **Assert (behaviour-first, Strategy B):** the rendered body text for that node
  contains a **real hyphen char** (`'-'`, U+002D) introduced at a break, i.e.
  `renderedLeaves(...).map(text).join()` contains the hyphenated form of the word
  that is NOT present in the source `.text`; AND the body paragraph's `Text.rich`
  `textAlign` is `TextAlign.start` (ragged-right — full-justify dropped for the
  hyphenated body, per the LOCKED Strategy B), not `TextAlign.justify`.
- **Guard:** the underlying `Fb2InlineRun.text` (read back off the node) is
  **unchanged** — the hyphen lives only in the rendered span, never the model.

### TC-HY-RENDER-002 — Non-body roles are never hyphenated *(widget, headless)*
- **File/symbol:** `reader_hyphenation_render_test.dart`
- **Covers:** AC-HY5 (body-only scope; Eng M3)
- **Arrange:** render a `cite`/`epigraph` quote, a `heading`, a `subtitle`, and a
  `verse` node containing the same long word, with a hyphenator that WOULD break it.
- **Assert:** none of those rendered spans contain an introduced hyphen; their
  `textAlign` is unchanged from today (heading/subtitle center, quote ragged) —
  hyphenation touches the `body` role only.

### TC-HY-DEGRADE-001 — `Noop`/until-loaded renders today's output *(widget, headless)*
- **File/symbol:** `reader_hyphenation_render_test.dart`
- **Covers:** AC-HY5
- **Arrange:** the SAME narrow-column body paragraph, but pass
  `NoopReadingHyphenator` (the until-patterns-load / load-failure default).
- **Assert:** **no** hyphen char is introduced anywhere; the rendered text equals
  the source `.text`; no exception (`tester.takeException()` is null). This is the
  "before patterns load / on load failure → today's rendering, no crash" gate.

### TC-HY-DEGRADE-002 — A throwing hyphenator degrades, never crashes the frame *(widget, headless)*
- **File/symbol:** `reader_hyphenation_render_test.dart`
- **Covers:** AC-HY5 (init-isolation / load-failure safety)
- **Arrange:** a `_ThrowingHyphenator` whose `breakPoints` throws; render a body
  paragraph through it.
- **Assert:** the node still builds, renders the un-hyphenated source text, and
  `tester.takeException()` is null — a hyphenator fault must NOT blank the reader
  or block a frame (mirrors the `armReminders` init-isolation property; the render
  wraps the consult so a throw falls back to today's span).

### TC-HY-DEGRADE-003 — Hyphenation is skipped when a highlight overlaps the node *(widget, headless)*
- **File/symbol:** `reader_hyphenation_render_test.dart`
- **Covers:** AC-HY4 (the C3 hard gate, behavioural half)
- **Arrange:** a body paragraph with a long word AND a `HighlightSpan` overlapping
  the node; pass a hyphenator that would break the word.
- **Assert:** the rendered span has the highlight `backgroundColor` (today's
  behaviour) and **no introduced hyphen** — a highlighted node renders identically
  to today (the no-overlap early return is the only hyphenation entry).

### TC-HY-DEGRADE-004 — Hyphenation is skipped in selection mode *(widget, headless)*
- **File/symbol:** `reader_hyphenation_render_test.dart`
- **Covers:** AC-HY4 (the C3 hard gate, second sub-condition — both must be tested)
- **Arrange:** a body paragraph with a long word and a **non-null**
  `ReaderSelectionTracker` (selection mode active); pass a breaking hyphenator.
- **Assert:** **no** introduced hyphen in the rendered span (selection-mode nodes
  take the unchanged path so C-CRIT-1 content↔model offsets stay exact); no
  exception.

---

# Area 4 — Offset integrity (reuse C-MAP / C-HL fixtures)

The crux: a hyphenated render must leave **every offset consumer byte-identical**.
These reuse the existing offset/highlight fixtures so a regression is caught against
the proven baseline.

### TC-HY-OFFSET-001 — Highlighted node: model offsets identical to pre-change *(widget, headless)*
- **File/symbol:** `reader_hyphenation_offset_integrity_test.dart` (reuses the
  `reader_highlight_render_test.dart` node/highlight fixtures) → `ReaderListItem`
- **Covers:** AC-HY4
- **Arrange:** the TC-C-RENDER-001 setup (node `[1000,1019)` 'the quick brown fox',
  highlight 'quick' `[1004,1009)`), but with a hyphenator injected that WOULD break
  'brown'/'quick'.
- **Assert:** the colored leaf is exactly `'quick'` with the palette
  `backgroundColor` (identical to TC-C-RENDER-001); the concatenated rendered text
  is exactly `'the quick brown fox'` (no hyphen) — proving the highlighted node is
  byte-identical to today even with hyphenation enabled app-wide.

### TC-HY-OFFSET-002 — Selection-mode capture (C-CRIT-1) identical to pre-change *(widget+unit, headless)*
- **File/symbol:** `reader_hyphenation_offset_integrity_test.dart` (reuses
  `model_offset_mapping_test.dart` cases) → `modelOffsetForContentOffset` /
  `globalRangeFromNode`
- **Covers:** AC-HY4
- **Arrange:** the TC-C-MAP-002/004/005 run sets, rendered in selection mode with a
  breaking hyphenator injected.
- **Assert:** `modelOffsetForContentOffset(...)` and `globalRangeFromNode(...)`
  return the SAME values as the C-MAP baseline (the indent placeholder = 0 model
  chars; script = text length; TextSpan = length) — because selection mode skips
  hyphenation, the content↔model translation is unchanged. (Pure-call assertions +
  one widget pump confirming the selection path built no hyphen.)

### TC-HY-OFFSET-003 — Structural guard: the gate is not widened *(grep/structural, headless)*
- **File/symbol:** `test/core/text/hyphenation_gate_grep_test.dart` (mirrors the
  AC-NF5 grep style)
- **Covers:** AC-HY4, AC-NF (Eng C3 rev 5 — the hard guarded precondition)
- **Arrange:** read `lib/features/reader/presentation/widgets/reader_node_view.dart`.
- **Assert:**
  1. The hyphenation consult appears **exactly once** in the file, and that single
     occurrence is lexically inside the `_ParagraphView` body path (assert the
     hyphenator method name, e.g. `breakPoints`/`hyphenate`, has exactly one call
     site in the file).
  2. That call site is guarded by **both** sub-conditions — the source contains the
     `selectionTracker == null` precondition AND uses the `overlapping.isEmpty` /
     `highlightsForNode(...).isEmpty` no-overlap early-return (assert both tokens
     are present in `_ParagraphView`'s region). A refactor that widens the gate
     (e.g. drops `selectionTracker == null`) fails this test.
  3. No hyphenator call appears in `_QuoteView`/`_HeadingView`/`_SubtitleView`/
     `_VerseView`/`applyHighlights`/`applyHighlightsUniform` (body-only scope).

> **Note on the C3 "byte-identical" claim:** the Eng review already verified there
> is *no* hidden run-length consumer on the no-highlight/no-selection path (the
> indent `WidgetSpan` is text-free; page mapping uses parse-time `node.charOffset`;
> `node.textLength` is parse-time). TC-HY-OFFSET-001/002 + the grep guard convert
> that verification into a regression wall.

---

# Area 5 — Compact line-spacing step (independent, schema-free)

### TC-LS-THEME-001 — Five spacing entries, strictly monotonic *(unit, headless)*
- **File/symbol:** `test/core/theme/reading_theme_test.dart` (extend) →
  `ReadingTokens.lineSpacingHeights`, `ReadingLineSpacing`
- **Covers:** AC-LS1 (CEO/Eng L1 — floor ≥ 1.05; assert ordering)
- **Arrange:** the `ReadingLineSpacing` enum + `lineSpacingHeights` map.
- **Assert:**
  - `ReadingLineSpacing.values` has **5** members and includes `compact`;
  - `compact` is the **first** enum member (token-safe, no `.index` dependence —
    Eng L2) — assert `values.first == ReadingLineSpacing.compact`;
  - `lineSpacingHeights[compact]! >= 1.05` (the locked floor);
  - **strict monotonic:** `compact < tight < normal < relaxed < loose` on their
    height multipliers (`1.05? < 1.25 < 1.45 < 1.7 < 1.95`);
  - the existing four values are **unchanged** (tight 1.25 / normal 1.45 /
    relaxed 1.7 / loose 1.95) — Compact is additive, nothing else moves;
  - `ReadingTokens.lineHeightFor(ReadingLineSpacing.compact)` returns that value
    (the resolver covers the new member, no `null!` throw).

### TC-LS-THEME-002 — Body style resolves the Compact leading *(unit, headless)*
- **File/symbol:** `reading_theme_test.dart` (extend) → `ReadingTextStyles.resolve`
- **Covers:** AC-LS1
- **Arrange/Act:** `resolve(family: serif, step: md, role: body, lineSpacing:
  compact)`.
- **Assert:** `style.height == lineHeightFor(compact)` (the body role applies the
  Compact leading, overriding the per-step height) and `< lineHeightFor(tight)` —
  selecting Compact really tightens the body leading.

### TC-LS-CODEC-001 — `'compact'` round-trips through the codec *(unit, headless)*
- **File/symbol:** `test/features/reader/domain/reader_settings_codec_test.dart`
  (create/extend) → `ReaderSettingsCodec._encodeLineSpacing` /
  `_decodeLineSpacing` (via `encode`/`decode`)
- **Covers:** AC-LS2 (no schema bump — rides the free-text `line_spacing` column)
- **Arrange:** a `ReaderSettings` with `lineSpacing: ReadingLineSpacing.compact`.
- **Assert:** `encode(s).lineSpacing == 'compact'`; decoding a
  `ResolvedReaderSettings` whose `lineSpacing == 'compact'` yields
  `ReadingLineSpacing.compact`; full `decode(encode(s))` is identity for all 5
  spacing values (round-trip table).

### TC-LS-CODEC-002 — Unknown/legacy token still decodes to `normal` *(unit, headless)*
- **File/symbol:** `reader_settings_codec_test.dart` → `_decodeLineSpacing`
- **Covers:** AC-LS2 (no migration; old rows unaffected)
- **Arrange/Act/Assert:** decoding tokens `''`, `'cozy'`, `'minimum'`, `null`-ish
  legacy → `ReadingLineSpacing.normal` (the default); `'compact'` is the only NEW
  token that decodes to a non-default — proving an old/unknown row never
  accidentally lands on Compact and no migration is needed.

### TC-LS-WIDGET-001 — Line-spacing stepper shows 5 dots + drives the cubit *(widget, headless)*
- **File/symbol:** `reader_settings_panel_test.dart` (extend) →
  `ReaderSettingsPanel` line-spacing control
- **Covers:** AC-LS1 (Eng M1/rev 6 — drop the 5-segment `SegmentedButton`, reuse the
  `−/dots/+` stepper like `_FontSizeStepper`)
- **Arrange:** open the panel over a real `ReaderCubit` (the `openPanel` harness
  already in this file); locate the line-spacing control by its key
  (`Key('reader_settings_line_spacing')`).
- **Assert:**
  - the control is the **stepper** form (a `−` `IconButton`, a row of **5** dot
    icons — one per `ReadingLineSpacing` value — and a `+` `IconButton`), NOT a
    `SegmentedButton<ReadingLineSpacing>` (assert `find.byType(SegmentedButton)`
    for line-spacing is absent / the stepper keys are present);
  - tapping `+`/the Compact dot calls `cubit.setLineSpacing` and the state's
    `settings.lineSpacing` updates (e.g. `compact`), persisting via
    `settingsStore.saveForBook(7, any())` — matching the existing line-spacing
    persistence TC pattern;
  - `−` is disabled at the tightest (`compact`) and `+` disabled at the loosest
    (`loose`) (the stepper end-clamp, mirroring `isMin/MaxStep`).

### TC-LS-WIDGET-002 — Stepper does not overflow at 320 dp / textScale 1.3 *(widget, headless)*
- **File/symbol:** `reader_settings_panel_test.dart` (extend)
- **Covers:** AC-LS3 (Eng M1/rev 6 — overflow was the reason to drop SegmentedButton)
- **Arrange:** size the surface to a **320 dp** logical width (the panel is ~85% →
  the control gets a narrow box) and `textScaleFactor: 1.3` (use the `useTallSurface`
  pattern but with a 320-dp-equivalent physical size, or pump the control directly
  via `pumpApp(..., textScaleFactor: 1.3)` inside a `SizedBox(width: 272)` ≈ 85% of
  320).
- **Assert:** `tester.takeException()` is null and **no** `RenderFlex`/overflow
  error is logged (the classic "A RenderFlex overflowed" yellow-tape failure) — the
  stepper lays out the `−`, 5 dots, and `+` without clipping at the worst-case
  narrow width + large text scale.

---

# Area 6 — Pin / asset gate (structural, headless)

### TC-HY-PIN-001 — `hyphenatorx` perturbs no pinned dep; SDK + asset path safe *(structural, headless)*
- **File/symbol:** `test/core/text/hyphenatorx_pin_safety_test.dart` (reads
  `pubspec.yaml` / `pubspec.lock` from cwd-root, AC-NF5 grep style)
- **Covers:** AC-HY7 (Task A0 + Eng H3/rev 9)
- **Arrange:** read `pubspec.lock`.
- **Assert (the gate — fails LOUD if a pin moved):**
  1. `hyphenatorx` is present at the pinned line (`^1.5.11`), and its resolved
     version is recorded;
  2. the locked versions of `drift`, `drift_dev`, `analyzer`, `test`, `test_api`,
     `bloc_test` are **exactly** the CLAUDE.md-pinned values (assert the lock's
     resolved version strings equal the known-good baseline constants embedded in
     the test) — **zero movement**;
  3. `pubspec.yaml` declares the `hyphenatorx` **ru + en_us** pattern assets under
     `flutter: assets:` (the async 2-lang path, NOT the 13.3 MB all-langs bundle —
     assert no broad `packages/hyphenatorx/assets/` blanket include);
  4. the SDK `environment:` bound admits Dart 3.9.2 (assert the project's
     `environment.sdk` constraint is unchanged and resolution succeeded — proven by
     the lock file existing/consistent).
- **Note:** the APK-size delta (rev 9) is a **device/manual** record, captured in
  the plan + the QA report, not a headless assert (no APK in CI).
- **CI caveat:** this test reads the committed `pubspec.lock`; it is meaningful only
  after Task A0 has run `pub get`. Until then it is the gate that **must** be made
  green before any code lands (the plan's A0 hard gate).

---

# Area 7 — Device-deferred gates (NOT headless)

These mirror the existing `integration_test/reader_test.dart` AC-PERF deferral:
they need an emulator (CI has none), so they are **deferred**, exactly like the
shipped MVP's AC-NF6 / FB2 epic's AC-PERF.

### TC-HY-PERF-001 — Fling p95 frame < 16 ms with hyphenation active *(device, deferred)*
- **File/symbol:** `integration_test/reader_test.dart` (extend the existing
  AC-PERF gate) → real isolate parse + fling-scroll
- **Covers:** AC-HY6
- **Arrange:** the existing >5 MB fixture, parsed in the real isolate **with the
  parse-time hyphenation annotation pass enabled** (the production
  `HyphenatorxReadingHyphenator`), reader in normal mode (no highlights, no
  selection → the hyphenated path is live).
- **Act:** fling-scroll as the existing gate does.
- **Assert:** p95 frame < 16 ms (the unchanged budget) — proving the parse-time
  annotation + render-time consult + LRU keep the fling within frame budget. Run on
  an emulator; excluded from headless `fvm flutter test`.

### TC-HY-EYEBALL-001 — Painted hyphen + ragged-right look on device *(device-eyeball, deferred)*
- **File/symbol:** manual device note (recorded in the plan + QA report), per AC-HY2
  becoming a device-eyeball polish check (rev 2 — not headlessly answerable)
- **Covers:** AC-HY2
- **Procedure:** open a Cyrillic-heavy book on a real Android device at a narrow
  width; confirm (a) long words break with a **visible real hyphen** at the line
  end (e.g. `со-` / `пред-`), (b) the body is ragged-right (no rivers, no
  full-justify), (c) the three reader fonts + Compact leading show no glyph
  clipping (Cyrillic descenders) at `compact` height. **Pass/record in the QA
  report**; this is the human gate for "reads as hyphenation, not a typo".

---

## Coverage matrix (AC → TC)

| AC | Criterion (abbrev) | TCs | CI |
|----|--------------------|-----|----|
| **AC-HY1** | Long word breaks (Strategy B) instead of a river | TC-HY-RENDER-001 | headless |
| **AC-HY2** | Visible **painted hyphen** on Android | TC-HY-EYEBALL-001 | **device-deferred** |
| **AC-HY3** | RU + EN hyphenate; skip <6 / digit / pre-hyphenated / mixed; per-word routing | TC-HY-ENGINE-001/002/003/004/006, TC-HY-PARSE-002, TC-HY-RENDER-001 | headless |
| **AC-HY4** | Offset integrity: highlights + selection byte-identical; `.text` sacred; gate not widened | TC-HY-PARSE-001/003, TC-HY-DEGRADE-003/004, TC-HY-OFFSET-001/002/003 | headless |
| **AC-HY5** | Degrade safe (Noop / load-fail / non-body / throw) — no crash, no blocked frame | TC-HY-ENGINE-005, TC-HY-DEGRADE-001/002, TC-HY-RENDER-002 | headless |
| **AC-HY6** | AC-PERF preserved (cached; device p95 still passes) | TC-HY-CACHE-001 *(headless backstop)*, TC-HY-PARSE-003, TC-HY-PERF-001 *(device)* | mixed |
| **AC-HY7** | No drift/analyzer/test pin movement; SDK + 2-lang async asset path | TC-HY-PIN-001 | headless |
| **AC-LS1** | New Compact step (≈1.05×), tighter than Tight; control shows 5; tightens leading | TC-LS-THEME-001/002, TC-LS-WIDGET-001 | headless |
| **AC-LS2** | Compact round-trips; unknown/legacy → normal; no schema/version bump | TC-LS-CODEC-001/002 | headless |
| **AC-LS3** | 5-option stepper no overflow/clip at 320 dp / textScale 1.3 | TC-LS-WIDGET-002 | headless |
| **AC-NF** | No `schemaVersion` change; goals migration untouched; existing reader specs green | TC-HY-PARSE-001/002, TC-HY-OFFSET-003, TC-LS-CODEC-002 + the **full existing suite** (regression) | headless |

**Totals:** **24 TCs** — **22 headless-CI**, **2 device-deferred** (TC-HY-PERF-001,
TC-HY-EYEBALL-001). Every AC has at least one TC; the only AC **not** coverable
headlessly is **AC-HY2** (painted-hyphen pixel verification — inherently a device
render check, formally device-deferred like AC-PERF).

---

## Conflict analysis (existing tests vs. this plan)

- **Existing tests affected (expected breakage — these need updating *with* the
  implementation, by design):**
  - `reading_theme_test.dart` — the existing line-spacing-step asserts must add the
    5th (`compact`) member; the monotonic ordering grows from 4 to 5. **Expected**
    (TC-LS-THEME-001 supersedes/extends it).
  - `reader_settings_panel_test.dart` — the existing `reader-display-2: the Line
    spacing SegmentedButton selects + persists (Loose)` test asserts a
    `SegmentedButton`. Rev 6 **replaces** that control with the `−/dots/+` stepper,
    so this one test must be rewritten to the stepper form (TC-LS-WIDGET-001).
    **Expected, intentional** (the SegmentedButton overflow is the reason for the
    change). The font-weight SegmentedButton test is untouched.
  - `reader_settings_codec_test.dart` line-spacing round-trip (if it asserts only 4
    tokens) extends to 5. **Expected.**
- **Unexpected breakage:** **none anticipated.** Hyphenation is gated to the
  no-highlight/no-selection body path, so `apply_highlights_test.dart`,
  `model_offset_mapping_test.dart`, `reader_highlight_render_test.dart`,
  `reader_selection_capture_test.dart`, the FB2 offset golden, and AC-NF5 grep
  stay GREEN unchanged. The `Fb2InlineRun` new field is additive (default empty),
  so `fb2_parser_test.dart` / `fb2_document_test.dart` equality stays valid as long
  as the default-annotation run equals a no-annotation run (TC-HY-PARSE-001 pins
  this). **If any of those break, it signals the gate was widened or `.text` was
  mutated — STOP and report to the planning agent.**
- **Conflict verdict:** **CLEAR.** All breakage is expected and confined to the two
  intentionally-changed surfaces (the line-spacing control + the spacing token
  table). No unexpected collisions; no schema/migration interaction.

## Test placement rationale
- New pure engine + cache + pin/gate guards live under `test/core/text/` (new dir,
  mirroring `lib/core/text/`), matching the `test/` ↔ `lib/` mirror convention.
- The parse-time annotation test sits in `test/core/fb2/` beside the other parser
  specs (it exercises `Fb2InlineRun`/`Fb2Parser`).
- Render/degrade/offset-integrity widget specs live under
  `test/features/reader/presentation/` next to `reader_highlight_render_test.dart`
  and `reader_body_typography_test.dart` (same harness + `renderedLeaves` helper).
- Line-spacing token/codec/panel changes **extend the existing** theme/codec/panel
  test files (no parallel file) so the spacing story stays in one place.
- Device gates extend the existing `integration_test/reader_test.dart`.

## Coverage impact (expected)
- New 100%-covered pure unit: `ReadingHyphenator` impls (engine + Noop + cache),
  matching the project's "pure cores at 100%" bar (`ProgressEngine`/`SyntheticPages`
  /`ReadingTracker`/`Fb2Parser` are already 100%).
- `reading_theme.dart` + `reader_settings_codec.dart` coverage holds (additive
  branches covered by TC-LS-THEME-001/002 + TC-LS-CODEC-001/002).
- `reader_node_view.dart` `_ParagraphView` gains one covered branch (the hyphenated
  consult) exercised by TC-HY-RENDER-001 + the degrade set.
- Net: coverage non-decreasing; the device p95 gate remains the only deferred item
  (joining the existing AC-PERF deferral).
