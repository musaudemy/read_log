---
name: sp-r2-fb2-parser-engine
status: done
created: 2026-06-05
parent: fb2-reader-feature
---

## Goal
A **pure-Dart, framework-free** FB2 parser (XML → domain model) plus the
**synthetic-page engine** (char-offset ↔ page mapping). No Flutter/Drift imports
— lives in `core/`, 100%-unit-testable.

## What to read first
- [ ] `lib/core/progress/progress_engine.dart` (pure-core style to mirror)
- [ ] `lib/core/utils/` (Result/failures patterns)
- [ ] FB2 spec essentials: `<description>` (title-info: book-title, author,
      sequence), `<body><section><title><p>`, inline `<emphasis>/<strong>`,
      `<image>` + `<binary id content-type>` (base64), nested sections → TOC.

## What to create new
- `core/fb2/fb2_document.dart` — model: metadata, ordered content nodes
  (paragraph, heading, image-ref, epigraph), `TocEntry` tree, `binaries` map.
- `core/fb2/fb2_parser.dart` — parse `String`/bytes → `Fb2Document` using the
  `xml` package; tolerant of common quirks; throws typed `Fb2ParseException` on
  fatal malformed input.
- `core/fb2/synthetic_pages.dart` — `pageSize` constant (~1500, tunable);
  `totalPages(totalChars)`, `pageForOffset(offset)`, `offsetForPage(page)`;
  deterministic, device-independent.
- `core/fb2/fb2_metadata.dart` — extract title/author/series; report which fields
  are **missing** (drives the import prompt, AC-R2).

## What to change in existing code
- `pubspec.yaml`: add `xml` (and `uuid` if not added in r1). Pin conservatively.

## Inter-module impact
- sp-r6 (reader) renders `Fb2Document`; sp-r7 maps scroll offset → synthetic page.
- sp-r3 uses metadata extraction for import; sp-r1 stores `totalChars`.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-R7 | Parser yields MVP nodes (paragraphs, titles, emphasis, images, TOC). |
| AC-R10 | Synthetic-page mapping deterministic & stable across runs/devices. |
| AC-R2 | Missing metadata fields are reported for the import prompt. |
| — | Parser + engine are pure (no Flutter/Drift), ≥ ~95% line coverage. |
