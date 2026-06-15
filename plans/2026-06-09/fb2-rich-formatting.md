---
name: fb2-rich-formatting
status: done
created: 2026-06-09
parent: (none — new reading-fidelity epic over the FB2 reader)
---

# ReadLog — FB2 rich text formatting (book-like reading fidelity)

## Goal
Render FB2 structural + typographic markup the way a mature e-reader does, instead of
flattening it to plain left-aligned paragraphs. Triggered by the owner seeing a
`<cite>`/`<text-author>` "letter on the right half" render as ordinary text. Scope =
improvements #1–#8, #11 (drop cap #10 deferred — see below). **Presentation + parser only —
no schema, no engine, no backup change.**

## Q&A (decisions taken 2026-06-09)
1. **Typography (#1/#12)** → **fixed book defaults** (justify + first-line indent + tuned
   line-height); **no new reader settings, no schema migration**.
2. **Footnote popups (#9)** → **deferred** (TODO-F1 follow-up). Out of scope.
3. **Delivery** → **all at once** (one PR), with ONE internal device-eyeball checkpoint after the
   global body-typography lands (Review-driven — see Task D).

## Current state (CORRECTED per review — the original draft mis-stated this)
- `<p>` → `Fb2Paragraph` (left-aligned, ragged, block-spaced, no indent, no line-height tuning).
- `<subtitle>`, `<text-author>`, `<cite>` → flattened to plain `Fb2Paragraph`s (the user's bug). ✓
- `<epigraph>` → `Fb2Epigraph` **nested-children** container (left-bar block) — its inner author flat.
- `<poem>` → `Fb2Verse` with a **flat** `lines: List<List<run>>` (all `<v>` via `descendantElements`
  — **stanza breaks lost**; poem `<title>`/author counted only on the zero-`<v>` fallback).
- `<image>` → `Fb2Image` (contributes **0 chars**; no caption; not explicitly centered/height-capped).
- Inline: `<emphasis>/<i>`→italic, `<strong>/<b>`→bold. **`<sub>/<sup>/<code>/<strikethrough>/<style>`
  text is ALREADY KEPT and ALREADY CHAR-COUNTED — rendered *unstyled* (plain), NOT dropped.** (So #8
  is "style retained runs", not "recover dropped content".) `<a type=note>` is a **block** `Fb2Footnote`,
  NOT an inline style.
- `Fb2Node` is a **sealed**, plain/isolate-transferable type; the renderer switch is exhaustive; each
  node carries a running `charOffset` (synthetic pages + TOC + the r7 nav position mapping depend on it).

## THE node-model decision (CEO/Eng must-fix #1 — the load-bearing call)
**Use FLAT, top-level, role-tagged nodes — NOT nested-children containers.** Rationale (verified):
the page-break detector (`reader_list_item.dart` `_startsNewPage`), bookmark restore
(`nodeIndexForOffset`) and position reporting (`topVisibleIndex`, `reader_page.dart`) all operate over
the **top-level `nodes` list**. Folding a multi-paragraph `<cite>`/`<epigraph>` into one nested block
would: (a) hide any synthetic-page boundary that falls inside it (delimiter vanishes / counter skips),
(b) restore a mid-block bookmark to the block's top, and (c) **stall confirmed-progress advancement
across the whole block → under-count "pages read today"** — the exact progress-corruption class the
navigation epic exists to protect.

Therefore:
- Add a **block role** to the flat paragraph-like node (`enum Fb2BlockRole { body, cite, epigraph,
  textAuthor, subtitle, sceneBreak }`) — implementer's choice between a `role` field on `Fb2Paragraph`
  vs. parallel flat node types, but it MUST be **one flat top-level node per source paragraph/line**.
- **Flatten the existing `Fb2Epigraph` container** to flat role=`epigraph` paragraphs too (remove the
  container) — for consistency AND to eliminate the long-block stall for epigraphs as well. (Changes
  `_emitEpigraph` + `_EpigraphView` + its test — listed in Task A/D.)
- The visual "block" look (left inset / italic / bordering) is rendered **per node** (a per-item left
  rule reads as continuous enough — designer detail, Task B).

## Out of scope (hold the line)
Footnote popups (#9 → TODO-F1) · **drop cap #10 → TODO-FMT-2** (cut: highest AC-PERF risk stacked on
justify+indent, and a non-float-wrap initial looks notched — low value/risk) · user-adjustable
typography toggles (#12 → TODO-FMT-4; fixed defaults instead) · tappable non-note `<a>` cross-ref links
(→ TODO-FMT-3; defer with footnotes) · any schema/backup/engine change.

## Critical invariants to PRESERVE (do not break)
- **Flat 1-node-per-paragraph** (the decision above) → page-breaks/restore/reporting/confirmed-progress
  all keep working; `itemCount == nodes.length` holds trivially.
- **charOffset accounting (the #1 silent-failure risk):** every new/changed emitter MUST reuse the
  existing `_appendInline` + `_runsLength` text-counting — **no second text-length path**. Net char
  count must be **byte-identical** before/after for content with none of the new constructs.
  - Poem `<title>`/`<text-author>` text: **keep current accounting — do NOT start counting it** (it
    isn't counted on the `<v>` path today) so no existing bookmark shifts.
  - Image **caption** text: **do NOT count it** (image stays 0-char; caption is decorative chrome) →
    zero drift on existing captioned-book bookmarks. Locked by the offset test.
- **No Flutter types on `Fb2Node` subtypes** (alignment/scene-break are a plain enum/`bool`; all
  styling lives in the renderer keyed off role) — keeps isolate-transferability + the purity guard
  (TC-R2-PARSE-016) green.
- **Sealed switch stays exhaustive** (compile-enforced). **AC-NF5 single-math** + **no schema/backup**
  unchanged (these are parse-model, transient, rebuilt from the stored `.fb2` on every open — backup
  snapshot is unaffected by design).
- **AC-PERF** (device p95 < 16 ms): justify + first-line-indent `WidgetSpan` add layout cost — a named
  landing blocker (Task D) + a headless large-list build backstop.

## Acceptance Criteria
| ID | Criterion | Test |
|----|-----------|------|
| AC-F1 | Body paragraphs render with **first-line indent** + tuned line-height; alignment is a single token `kBodyTextAlign` (default **justify**, one-line-flippable to `start`). No indent on the first paragraph after a heading or after an `<empty-line>` separator. | TC-FMT-BODY-* |
| AC-F1b | `kBodyTextAlign` is eyeballed on a **narrow-column device APK** (justify-rivers check) before landing; flip to ragged-right if it reads poorly on the Russian corpus. | device eyeball (Task D) |
| AC-F2 | `<cite>` → flat role=`cite` nodes rendered as a distinct **indented italic quote block** (per-node inset). | TC-FMT-CITE-* |
| AC-F3 | `<text-author>` → flat role=`textAuthor` node rendered **right-aligned within the reading column** (after the `ReadingMargin` padding), italic, em-dash. | TC-FMT-AUTHOR-* |
| AC-F4 | `<epigraph>` → flat role=`epigraph` nodes (container removed) in the conventional **indented italic** style; an inner `<text-author>` renders right-aligned. | TC-FMT-EPI-* |
| AC-F5 | `<subtitle>` → role=`subtitle` **centered** sub-heading; an asterisk/`* * *` subtitle → role=`sceneBreak` centered **ornament**. | TC-FMT-SUB-* |
| AC-F6 | Chapter/section `<title>`s render **centered** with level hierarchy + opening spacing. | TC-FMT-TITLE-* |
| AC-F7 | `<poem>` preserves **stanza grouping** (parser iterates `<stanza>` → `<v>`, not flat `descendantElements`); spacing between stanzas; verse centered/indented; a flat `lines` getter is kept for minimal consumer churn if feasible. | TC-FMT-VERSE-* |
| AC-F8 | Inline `<sup>`/`<sub>` (true baseline-shift + size, not a bare `TextStyle`), `<code>` (monospace), `<strikethrough>` render distinctly. (Text was already retained — this styles it.) | TC-FMT-INLINE-* |
| AC-F11 | Images render **centered**, height-capped (never dominate a page), with an optional caption (`<image>` title/alt) — caption text is NOT char-counted. | TC-FMT-IMG-* |
| AC-NF1 | analyze 0 · format idempotent · full suite green · AC-NF5 grep guards green · backup coverage guard green · **no schema bump**. | CI |
| AC-NF2 | **Full-document `totalChars` + per-node `charOffset` golden** (snapshot the corpus BEFORE Task A; assert **byte-identical AFTER** for files without the new constructs, and only-as-intended for those with them). + per-element offset cases: nested cite-in-epigraph, epigraph+author, empty/`* * *` subtitle, multi-`<stanza>` poem w/ title+author, captioned image, inline sup/sub/code/strike. | TC-FMT-OFFSET-* |
| AC-NF3 | Select-mode **copy has no phantom artifact** from the first-line-indent technique. | TC-FMT-SELECT-* |
| AC-NF4 | Device p95 frame < 16 ms still holds with justify + indent on the >5 MB fixture (**named landing blocker**) + a headless large-list build backstop. | TC-R9-INT-001 (device) + TC-FMT-PERF-HEADLESS |

## Tasks

### Task A — Parser & model (flat role-tagged nodes)
**Agent:** flutter-developer → flutter-tester. **Files:** `lib/core/fb2/fb2_document.dart`, `lib/core/fb2/fb2_parser.dart`, `test/core/fb2/*`, `test/helpers/fb2_fixtures.dart`.
- Add `Fb2BlockRole` + the flat role on the paragraph node; map `<cite>` inner `<p>`s → role=cite (flat, one per `<p>`), `<text-author>` → role=textAuthor, `<subtitle>` → role=subtitle (or sceneBreak when its collapsed text is asterisks-only). **Flatten `<epigraph>`** → role=epigraph flat nodes (remove the `Fb2Epigraph` container + its `_emitEpigraph` move-into-children dance).
- **Verse**: parser iterates `<stanza>` then `<v>` (not `descendantElements`); model preserves stanza groups; keep a derived flat `lines` getter if cheap. Do NOT start counting poem title/author chars.
- **Inline**: add `superscript`/`subscript`/`code`/`strikethrough` to `Fb2InlineStyle`; style the already-retained text. **Image caption**: carry `title`/`alt` on `Fb2Image` (not char-counted).
- **All emitters reuse `_appendInline`/`_runsLength`** (no second char path). No Flutter types on nodes.
- **Tests:** new fixtures `fb2WithCite()`, `fb2WithCiteAuthor()`, `fb2WithEpigraphAuthor()`, `fb2WithSubtitle()`, `fb2WithSceneBreak()`, `fb2MultiStanzaPoem()` (≥2 `<stanza>`), `fb2WithInlineStyles()`, `fb2WithCaptionedImage()`; the **full-doc offset golden** (AC-NF2); parse-tree + offset assertions. **Migrate the 4 breaking test files** (`fb2_document_test.dart`, `fb2_parser_test.dart` verse specs ×2, `reader_node_widgets_test.dart`) + the `_VerseView` consumer (shape change is compile-enforced).

### Task B — Visual spec (designer)
**Agent:** designer. Short spec extending design-spec Part C, **tokens only** (`reading_theme.dart`): body first-line-indent + line-height/leading + `kBodyTextAlign`; per-node cite/epigraph inset+italic (per-item left rule); text-author right-align+em-dash; subtitle centered + scene-break ornament; centered title hierarchy + opening spacing; verse stanza spacing + indent/center; inline sup/sub (baseline+size), code (mono), strikethrough; image center + max-height fraction + caption style. No raw literals — define `ReadingTextRole`s/tokens. (Drop cap NOT specced — deferred.)

### Task C — Renderer + typography defaults (presentation, after Task B)
**Agent:** flutter-developer → flutter-tester. **Files:** `lib/core/theme/reading_theme.dart` (new roles/tokens/`kBodyTextAlign`/line-height), `reader_node_view.dart` (role dispatch + new views + `inlineSpan` sup/sub baseline-shift + `_BlockQuoteContainer` shared by cite/epigraph), `reader_list_item.dart` (uses `nodes[index-1]` for the no-indent-after-heading/empty-line rule), `reader_page.dart`.
- Body: `kBodyTextAlign` (default justify) + first-line indent (leading `WidgetSpan`/space technique — **choose explicitly + the select-copy test AC-NF3**) + tuned `height`; suppress indent after heading/empty-line.
- Render roles: cite (indent italic), textAuthor (right within column), epigraph (indent italic), subtitle (centered) / sceneBreak (ornament), centered titles, verse stanzas, inline sup/sub/code/strike, image (center + max-height + caption). Keep the switch exhaustive + `itemCount == nodes.length`; tokens-only.
- Tests: a widget test per element (alignment/indent/style) + body justify/indent defaults + AC-NF3 select-copy.

### Task D — Verify, perf, docs (+ the internal checkpoint)
**Agent:** flutter-tester + flutter-debugger (device) → reviewer (pre-landing).
- **Internal checkpoint:** after Task C's body-typography defaults land, build an APK for the owner to eyeball justify/indent/line-height (AC-F1b) **before** judging the structural node views — so a bad global call is caught early and isolable.
- analyze/format/full suite; AC-NF5 grep + backup coverage guards green; the full-doc offset golden + select-copy + headless perf backstop.
- **AC-PERF device re-run = named landing blocker** (`integration_test/reader_test.dart`).
- Pre-landing review over the diff; update `docs/` + `CLAUDE.md` reader-formatting notes + `TODOS.md` (add TODO-FMT-1..4) at landing.

## Inter-module impact
No schema/backup/engine change (parse-model is transient — rebuilt from the `.fb2` each open). The flat
role-tagged model keeps every navigation invariant intact (the whole point). New inline styles are
zero-charOffset-risk (text already retained + counted). The one real correctness risk (charOffset drift)
is closed by the reuse-`_appendInline` rule + the full-doc offset golden; the one device risk (AC-PERF)
by the named device blocker + headless backstop. Designer precedes renderer (designer→frontend / ADR-9).

## CEO Review
**GO-WITH-CHANGES** (agent `a47b8db25cef53580`). Premise passes (right problem, on-mission). Caught: (1)
the **nested-children → navigation-corruption** risk (the #1 fix — now resolved via flat role-tagged
nodes above); (2) the **mis-stated "current state"** (inline text is retained+counted, not dropped;
footnotes are a block node) — corrected; (3) **justify-without-hyphenation rivers** on the Russian corpus
→ `kBodyTextAlign` constant + device eyeball (AC-F1b); (4) **cut the drop cap** (perf + ugly un-wrapped) →
TODO-FMT-2; (5) add a **mid-epic device checkpoint** + close gaps (indent-after-empty-line, image-caption
char decision, verse `<stanza>` parser change, sup/sub baseline). Proposed TODO-FMT-1..4.

## Eng Review
**GO-WITH-CHANGES** (agent `aaff94b948cba4911`). Confirmed no-schema/no-engine + compile-enforced sealed
switch. 8 must-fixes, all folded: reuse `_appendInline`/`_runsLength` (no 2nd char path); don't count poem
title/author; **full-document offset golden (before==after)** as the top safeguard; list the 4 breaking
test files + `_VerseView`; indent technique chosen explicitly + select-copy test; raised-initial dropped
(moot — drop cap cut); **no Flutter types on nodes**; device AC-PERF = named blocker + headless backstop.
(Eng's "Fb2Cite move-into-children" fix is now moot — flat nodes need no container dance.)

## Review Resolution
No conflicts; both reviews reinforce. All must-fixes folded into the model decision, the corrected
current-state, the AC table (AC-F1b/F8-reframed/NF2 golden/NF3 select/NF4 named-blocker; drop-cap AC-F10
removed), and the tasks. **TODOS to add at landing:** TODO-FMT-1 hyphenation (the real justify fix),
TODO-FMT-2 drop-cap float-wrap, TODO-FMT-3 tappable cross-ref links, TODO-FMT-4 user typography toggles
(`kBodyTextAlign` is the seam).

## Implementation Result (2026-06-09) — DONE · pre-landing review: SHIP

Implemented in 2 rounds + 1 review-fix (test contracts were inlined in the tasks/ACs + the two
reviews — no separate test-specs file):
- **Round 1 — structural** (agent `ac18ee78038990d9a`): flat `Fb2BlockRole` as a `role` on
  `Fb2Paragraph` (NO nested containers — `Fb2Epigraph` removed), `<cite>/<epigraph>/<text-author>/
  <subtitle>/<scene-break>` per-paragraph nodes, verse stanza-grouped, inline sup/sub (true
  baseline-shift) + code + strikethrough, image caption (not counted), centered titles. + the
  **full-document char-offset golden** (`fb2_offset_golden_test.dart`, before==after).
- **Round 2 — body typography** (agent `a1302d1d43b314b4a`): `kBodyTextAlign` (justify,
  one-line-flippable) + em-relative first-line indent via a **selection-safe `WidgetSpan`** (proven
  artifact-free vs a leading-space which leaked em-spaces — TC-FMT-SELECT-001) + per-step line-height;
  no-indent rule (index 0 / after heading / after empty-line) computed in `reader_list_item.dart`.
- **Review-fix** (agent `ae6478d63954fea61`): verse parser made **drop-proof** — a stray `<v>` outside
  a `<stanza>` is no longer dropped, so `totalChars` is byte-identical to the old parser for ANY poem
  (closes the one MEDIUM offset-drift finding; TC-FMT-OFFSET-007 + TC-FMT-VERSE-002).

**Pre-landing review** (agent `a90d8203deac59fde`): **SHIP** — independently verified the offset golden
is rigorous (real prefix-sum, honest exclusions) and the flat-node model holds the nav invariants
(per-node rendering, no re-introduced container, `itemCount == nodes.length`). 1 MEDIUM (verse drop —
**fixed**); 2 LOW left as-is (by-design/cosmetic): `_SceneBreakView` builds a tokenised raw `TextStyle`
(skips the family-fallback — single glyph, no action); `_Quote`/`_Subtitle`/`_Heading` flatten inner
emphasis to the role style (design intent; char count unaffected) → tracked as TODO-FMT-5.

**Gates (independently re-run):** `analyze` 0 · `dart format` idempotent · **full suite 851 passed** ·
AC-NF5 grep guards · backup coverage guard · `fb2_document.dart` purity (TC-R2-PARSE-016) all green ·
no regression to TC-NAV-*/TC-MARGIN-*/migration. **No schema/backup/engine change** (parse-model is
transient, rebuilt from the `.fb2` each open).

**Device-only (owner):** AC-F1b — eyeball justify vs ragged on a narrow-column APK (flip the single
`kBodyTextAlign` line to `TextAlign.start` if rivers appear). AC-NF4 — the device p95-frame perf gate
(`integration_test/reader_test.dart`) with justify+indent.

**TODOs to add at landing:** TODO-FMT-1 hyphenation (the real justify-quality fix; `kBodyTextAlign` is
the seam) · TODO-FMT-2 drop-cap float-wrap · TODO-FMT-3 tappable cross-ref `<a>` links (with the
deferred footnote-popup epic) · TODO-FMT-4 user typography toggles · TODO-FMT-5 rich inline inside
quote/subtitle/heading. Not committed — awaiting owner on-device sign-off.
