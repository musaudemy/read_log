---
name: impl-r4-design-spec
status: complete
created: 2026-06-05
parent: sp-r4-design-spec
---

## Micro-plan: design spec (SPEC ONLY — no production code)

> Per project convention "designer creates specs first, frontend implements."
> Deliverable is a **concrete, implementable spec** that r5 (library) and r6
> (reader) follow — grounded in the EXISTING tokens (no raw color/size literals),
> M3, light+dark, minimalist. Write it into this plan folder; do NOT edit `lib/`.

## What to read first (ground the spec in what exists)
- `lib/core/theme/{app_colors,app_typography,app_spacing,app_theme,theme}.dart` — the token vocabulary to reuse/extend
- `lib/core/widgets/{stat_tile,empty_state,progress_bar,streak_chip,confirm_destructive,app_text_field}.dart` — existing components + the destructive-confirm helper to reuse
- `lib/features/books/presentation/widgets/book_tile.dart`, `pages/books_list_page.dart` — what the cover-cards + shelves replace
- `Screenshot_2026-06-04-…uhabits.jpg` — the app's minimalist visual register
- `plans/2026-06-05/sp-r4-design-spec.md`; parent ADR-9 + AC-R5/R9 + CEO ruling 4.5 (reset dialog) + AC-CONTENT-LEGIBLE

## Deliverable — write `plans/2026-06-05/design-spec-fb2-reader.md`
1. **Library / bookshelf:** 3-shelf layout (Reading / Not started / Finished — segmented/tab); **cover-card** anatomy (cover image, title, author, progress affordance), grid-vs-list recommendation + sizing, **no-cover placeholder**, per-shelf empty states, the **import** entry point (FAB/app-bar) + a helpful empty state explaining how to add a book (CEO R-4). All in existing tokens.
2. **Reader:** continuous vertical scroll; immersive by default; **single tap → toggle overlay** (top bar: back / title / settings; bottom bar: progress + quick actions = **day/night, font −/+, serif↔sans, TOC, orientation lock**). Spec the overlay's show/hide, safe-areas, and the TOC sheet.
3. **Reading themes (tokens to ADD, named — r6 implements):** day + night reading palettes (background/text/secondary), and **serif & sans type scales** for body/heading at the font-size steps. Define exact token names + values so r6 just consumes them. No raw literals.
4. **Dialogs:** reset-progress (full `confirmDestructive()` treatment + blast-radius copy per CEO 4.5) and the on-exit **Save page X / Keep page Y** dialog (default Keep).
5. **Missing-cover / missing-file** visual states.

## Acceptance (this step)
A spec complete enough that r5/r6 implement with no further design questions; named tokens/type-scales specified; everything maps to existing theme tokens; minimalist register preserved. (No code, no tests — r4 is verified via the r5/r6 token-conformance widget checks.)
