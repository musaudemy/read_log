---
name: impl-r2-fb2-parser-engine
status: ongoing
created: 2026-06-05
parent: sp-r2-fb2-parser-engine
---

## Micro-plan: pure FB2 parser + synthetic-page engine

> **Pure core only** — `lib/core/fb2/**` has NO Flutter/Drift imports (mirrors
> `ProgressEngine`). `Fb2Document` must be a **plain, isolate-transferable data
> structure** (lists/maps/String/int/Uint8List — no Flutter types, no closures)
> because r6 parses it in an isolate.

## What to read first
- `lib/core/progress/progress_engine.dart` (pure-core style), `lib/core/utils/{result,failures}.dart`
- `plans/2026-06-05/sp-r2-fb2-parser-engine.md` + the **sp-r2 section of `test-specs.md`** (TC-IDs)
- Parent plan Eng/CEO notes: parse-robustness, footnote/table **legible degradation**, determinism, `xml`/`uuid` already transitive

## What to create new (`lib/core/fb2/`)
- `fb2_document.dart` — model: `Fb2Metadata`, ordered `Fb2Node`s (paragraph, heading/title, emphasis/strong runs, image-ref, epigraph, **footnote-marker + collected note text**), `TocEntry` tree, `binaries: Map<String,Uint8List>`, `totalChars:int`.
- `fb2_parser.dart` — `Fb2Document parse(List<int> bytes)` (+ `parseString`): **decode by the XML declaration's encoding** (FB2 is often `windows-1251`, not UTF-8) with a tolerant fallback; build nodes via the `xml` package. Throw typed **`Fb2ParseException`** on fatal/malformed input — **never leak raw XML, never silently drop content**. Footnotes/tables/verse **degrade legibly** (render marker / keep note text reachable inline-at-end), per CEO 4.4 / AC-CONTENT-LEGIBLE.
- `synthetic_pages.dart` — `pageSize` const (~1500, tunable named constant); `totalPages(totalChars)`, `pageForOffset(offset)`, `offsetForPage(page)`. Deterministic + device-independent; handle boundaries (offset 0, exact multiple, last char, **empty/0-char book → totalPages ≥ 1**). Document the contract r7 relies on (finished = furthest confirmed offset reaches `totalChars`).
- `fb2_metadata.dart` — extract title/author/series from `<description><title-info>`; report the **set of missing fields** (drives r3/r5 import prompt, AC-R2).

## What to change in existing code
- `pubspec.yaml`: promote `xml` to a direct dep (already transitive — confirm `pub get` doesn't bump analyzer/test; do NOT touch the drift pin).

## Tests (write per test-specs.md sp-r2, then pass)
Well-formed → nodes/TOC/metadata/binaries/totalChars; malformed/truncated → `Fb2ParseException` (no raw-XML leak); **windows-1251 + UTF-8** decoding; footnote/table → degraded-but-present (no content dropped); synthetic-page determinism incl. all boundaries + empty book; metadata missing-field reporting. Target ≥ ~95% line coverage on `core/fb2`.

## Acceptance (this step)
- `fvm flutter analyze` 0 issues · `fvm flutter test` all green (new + all prior) · `dart format` idempotent · `core/fb2` is Flutter/Drift-free (import-grep clean).
