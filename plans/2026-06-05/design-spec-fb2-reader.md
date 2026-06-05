---
name: design-spec-fb2-reader
status: complete
created: 2026-06-05
parent: sp-r4-design-spec
authoritative_for: [sp-r5-library-shelves-ui, sp-r6-reader-ui]
---

# Design Spec — FB2 Reader + Library (sp-r4)

> **Designer deliverable. SPEC ONLY — no production code; `lib/` is untouched.**
> r5 (library) and r6 (reader) implement against this. It is grounded entirely in
> the existing token vocabulary (`lib/core/theme/*`) and reuses the existing atoms
> (`lib/core/widgets/*`). **No raw color/size literals** anywhere — every value
> below maps to a named token. New tokens are introduced only where the M3
> seed-derived palette genuinely cannot express the requirement (the **reading
> canvas palettes** and the **serif/sans reading type scale**), and they are
> named, valued, and located so r6 just consumes them.

---

## 0. Token vocabulary recap (what already exists — REUSE, don't reinvent)

| Token family | File | Members the spec uses |
|---|---|---|
| `AppColors.seed` + `AppSemanticColors` | `app_colors.dart` | M3 `ColorScheme.fromSeed`; `success / onSuccess / successContainer / onSuccessContainer` via `context.semanticColors` |
| `AppSpacing` | `app_spacing.dart` | `xs 4 · sm 8 · md 12 · lg 16 · xl 24 · xxl 32` |
| `AppRadius` | `app_spacing.dart` | `small 8 · medium 12 · card 16 · pill 999`; `cardRadius` |
| `AppTypography` | `app_typography.dart` | `context.statHeadline`, `context.statLabel`; otherwise M3 `textTheme.*` |
| `AppTheme.light/dark` | `app_theme.dart` | flat surfaces, `elevation 0`, hairline `outlineVariant`, 16dp cards, 48dp tap targets |

**Reusable atoms** (`core/widgets/widgets.dart`): `StatTile`, `EmptyState`
(+ named ctors), `ProgressBar`, `StreakChip`, `confirmDestructive(...)`,
`AppTextField`.

**Visual register (uHabits reference + existing ReadLog):** flat content-first
surfaces, **zero elevation** (hairline `outlineVariant` instead of shadow), one
restrained brand accent (indigo `seed`), muted secondary text
(`onSurfaceVariant`), generous 16dp gutters, system light **and** dark. Keep it
calm and quiet — chrome only when summoned.

> **Conformance rule for r5/r6 (enforced by the token-conformance widget checks
> in sp-r9):** no hard-coded `Color(...)`, hex, or numeric size/padding outside
> the named tokens below. Reading-canvas widgets read the new
> `ReadingThemeColors` / `ReadingTextStyles` extensions — never a literal.

---

# PART A — LIBRARY / BOOKSHELF (AC-R4, AC-R5; sp-r5)

Replaces today's `books_list_page.dart` + `book_tile.dart` (single ListView of
text rows + collapsible "Finished" `ExpansionTile`). The new library is a
**cover-card grid** organized into **3 shelves**.

## A.1 Screen scaffold

Reuses the existing **`TodayTotalAppBar`** (headline "pages today" stays — it is
the app's identity and AC-R16 keeps it reader-driven). The shelf selector sits
*below* the app bar as a segmented control.

```
┌─────────────────────────────────────────────┐
│  45                              [⚙ settings] │  ← TodayTotalAppBar (UNCHANGED)
│  pages today                                  │     (settings_action already exists)
├─────────────────────────────────────────────┤
│  ┌─ Reading ─┬ Not started ─┬─ Finished ─┐   │  ← SegmentedButton (shelf selector)
│  └───────────┴──────────────┴────────────┘   │     pinned; AppSpacing.lg gutters
├─────────────────────────────────────────────┤
│                                               │
│   ┌────────┐   ┌────────┐                     │  ← cover-card GRID (2 columns
│   │ cover  │   │ cover  │                     │     portrait), AppSpacing.lg gap
│   │        │   │        │                     │
│   │        │   │        │                     │
│   ├────────┤   ├────────┤                     │
│   │title   │   │title   │   ◄ progress strip  │
│   │author  │   │author  │      under cover    │
│   └────────┘   └────────┘                     │
│   ┌────────┐   ┌────────┐                     │
│   │ ...    │   │ ...    │                     │
│                                               │
│                          ╭──────────────╮     │
│                          │  +  Import    │     │  ← FAB.extended (import entry)
│                          ╰──────────────╯     │
└─────────────────────────────────────────────┘
```

### Shelf selector — `SegmentedButton<Shelf>`
- M3 `SegmentedButton` (single-select), full-width, placed in a `Padding` of
  `AppSpacing.lg` horizontal, `AppSpacing.sm` vertical, directly under the app
  bar (not scrolled with the grid).
- Segments: **Reading · Not started · Finished**, each `Text(label)` +
  count suffix when > 0 (e.g. `Reading 3`). Counts use `textTheme.labelLarge`.
- Selected segment uses M3 defaults (`secondaryContainer` fill,
  `onSecondaryContainer` label) — no override. Shape inherits M3.
- **Shelf derivation (display-only; data split owned by sp-r5 cubit per Eng C9 —
  one `watchAllBooks()` split in the cubit, NOT three DB queries):**
  - **Reading** — `currentPage > startPage && finishedAt == null`
  - **Not started** — `currentPage == startPage && finishedAt == null`
  - **Finished** — `finishedAt != null` (equivalently `book.isFinished`)
- Default selected shelf on entry: **Reading**. If Reading is empty but other
  shelves are non-empty, still default to Reading and show its per-shelf empty
  state (don't auto-jump — predictable).

## A.2 Cover-card anatomy + sizing

**Recommendation: GRID, not list.** Covers are the whole point of the pivot
(AC-R5); a 2-column cover grid is the canonical bookshelf affordance and reads as
"a shelf" far better than text rows. (List is retained only as the no-cover/
fallback density, see A.4 — but the same card widget is used; we never switch
layouts mid-shelf.)

### Grid metrics
- **Columns:** 2 in portrait. In landscape / wide (`constraints.maxWidth >=
  600`), 3 columns. Use `SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 180)`
  so it scales gracefully (≈2 cols at 360–599dp, 3 at ≥600dp) without magic
  breakpoints.
- **Cross-axis spacing / main-axis spacing:** `AppSpacing.lg` (16).
- **Outer grid padding:** `EdgeInsets.fromLTRB(lg, md, lg, xxl*2)` — the
  trailing `xxl*2` (64) clears the extended FAB, mirroring today's list.
- **Cover aspect ratio:** **2:3** (standard book cover). The card's
  `childAspectRatio` accounts for cover (2:3) **plus** the text block below it
  (see card below) — target `childAspectRatio: 0.52` so the cover keeps 2:3 and
  ~64dp remains for the 2-line text block. r5 may fine-tune ±0.02 to avoid a
  1px overflow at large text scale; this is the only tolerance granted.

### Card structure (one widget — `BookCoverCard`)

```
┌──────────────────┐
│                  │  ← cover region: 2:3, AspectRatio(2/3)
│   cover image    │     ClipRRect(AppRadius.card) — image OR placeholder (A.3)
│    or            │     • finished → success check overlay, top-right
│    placeholder   │     • "▲ N today" pill overlay, bottom-left, when readToday>0
│                  │       (reuse the existing _ReadTodayChip visual = successContainer pill)
│ ████░░░░░░░░░░░  │  ← ProgressBar OVERLAID on the bottom edge of the cover
├──────────────────┤     (height 4, full width, only for the Reading shelf)
│ Title (2 lines)  │  ← textTheme.titleSmall, w600, maxLines 2, ellipsis
│ Author (1 line)  │  ← textTheme.bodySmall, onSurfaceVariant, maxLines 1, ellipsis
└──────────────────┘
```

- **Container:** a `Card` (inherits the theme's `elevation 0`, 16dp radius,
  `outlineVariant` hairline). `InkWell` fills it; `onTap` → open reader
  (`/reader/:id`) for Reading/Not-started, or open reader (resume / re-read CTA)
  for Finished. `clipBehavior: Clip.antiAlias`.
- **Cover region:** `AspectRatio(aspectRatio: 2/3)` wrapping either the decoded
  cover image (`BoxFit.cover`) or the placeholder (A.3). Top corners follow the
  card radius (card clips them); the image fills edge-to-edge inside the card.
- **Progress affordance:** the slim **`ProgressBar`** (existing atom, default
  6dp — here pass `height: 4`) hugging the **bottom edge of the cover**, only on
  the **Reading** shelf (a not-started book is 0%, a finished book is the success
  badge — no bar needed; keeps cards clean). `value: book.progressFraction`,
  `semanticLabel: '${book.title} progress'`.
- **Finished badge:** the existing finished check (`Icons.check_circle`,
  `context.semanticColors.success`, size 22) as a `Positioned` overlay, top-right,
  inset `AppSpacing.sm`, on a `successContainer` circular chip
  (`shape: BoxShape.circle`, `padding: EdgeInsets.all(2)`) so it reads on a busy
  cover. Shown only on the Finished shelf (and on any finished book that appears).
- **"Read today" pill:** reuse the existing `_ReadTodayChip` look
  (`successContainer` pill, `'▲ N today'`, `labelSmall` w600,
  `onSuccessContainer`) as a `Positioned` overlay, bottom-left, inset
  `AppSpacing.sm`, shown when `readToday > 0`. Promote `_ReadTodayChip` to a
  small public atom (`ReadTodayChip`) so both card and any future tile reuse it
  (r5's call).
- **Text block:** `Padding(EdgeInsets.fromLTRB(sm, sm, sm, sm))`, a `Column`
  cross-start:
  - **Title** — `textTheme.titleSmall.copyWith(fontWeight: w600)`, `maxLines: 2`,
    `overflow: ellipsis`.
  - `SizedBox(height: AppSpacing.xs)` — only when author present.
  - **Author** — `textTheme.bodySmall.copyWith(color: onSurfaceVariant)`,
    `maxLines: 1`, `ellipsis`. Hidden when `author.trim().isEmpty` (mirrors
    `BookTile`'s `hasAuthor`).
- **Semantics:** wrap the card in `Semantics(button: true, label: '<title> by
  <author>, <progressPercent>% read'`) and `ExcludeSemantics` the inner text (one
  node per card — same pattern as `StatTile`). Tap target is the whole card
  (≥ 48dp guaranteed by the cover height).

## A.3 No-cover placeholder

When a book has no `<binary>` cover (or it failed to decode), the cover region
renders a **calm typographic placeholder** — never a broken-image glyph.

```
┌──────────────────┐
│                  │
│  ▒▒▒▒▒▒▒▒▒▒▒▒▒▒  │  ← fill: colorScheme.surfaceContainerHighest
│  ▒  📖 (faint)  ▒ │     center: Icons.menu_book_outlined, size 40,
│  ▒  Title…      ▒ │            color onSurfaceVariant @ 0.5 alpha
│  ▒  Author      ▒ │     below icon: title (titleSmall, onSurfaceVariant,
│  ▒▒▒▒▒▒▒▒▒▒▒▒▒▒  │            maxLines 3, center) — so a coverless book is
│                  │            still identifiable inside the cover region
└──────────────────┘
```

- Background: `colorScheme.surfaceContainerHighest` (the same muted fill the
  `ProgressBar` track uses — coherent in both themes).
- Glyph: `Icons.menu_book_outlined`, size 40, `onSurfaceVariant.withValues(alpha:
  0.5)`, horizontally centered, in the upper third.
- Inside-cover title: `textTheme.titleSmall.copyWith(color: onSurfaceVariant)`,
  centered, `maxLines: 3`, padded `AppSpacing.sm`. The under-cover text block
  (A.2) still shows the full title/author beneath; this in-cover title makes the
  shelf scannable when many books lack covers.
- The placeholder is a `BookCoverPlaceholder` sub-widget so the missing-file
  state (Part E) can reuse it with an added badge.

## A.4 Per-shelf empty states (reuse `EmptyState`)

Each shelf gets its **own** zero state via the existing `EmptyState` atom (icon +
title + subtitle + optional CTA). All copy below is final — r5 ships these
verbatim.

| Shelf | icon | title | subtitle | CTA |
|---|---|---|---|---|
| **Reading** (library is **completely empty**) | `Icons.auto_stories_outlined` | **"Import a book to start reading"** | "ReadLog reads `.fb2` e-books. Import one and your pages-read fills in automatically as you read." | **"Import .fb2"** → import flow (A.5) |
| **Reading** (other shelves have books, this one empty) | `Icons.auto_stories_outlined` | **"Nothing on the go"** | "Open a book from *Not started*, or import a new one." | none |
| **Not started** (empty) | `Icons.bookmark_added_outlined` | **"No unread books"** | "Imported books waiting to be opened show up here." | none |
| **Finished** (empty) | `Icons.emoji_events_outlined` | **"No finished books yet"** | "Books you complete land here — a record of everything you've read." | none |

> The **completely-empty** library (first run, every shelf empty) shows the
> first row's rich import empty state regardless of which shelf is selected — see
> A.6. This satisfies **CEO R-4** (helpful "how to add a book" guidance).

## A.5 Import entry point (CEO R-4, AC-IMPORT-INTENT)

**Primary affordance: `FloatingActionButton.extended`** (mirrors today's
`add_book_fab`), label **"Import"**, `Icon(Icons.file_upload_outlined)`, key
`Key('import_book_fab')`. It is **always present** on every non-empty shelf so a
user can add a second/third book.

- Tapping it opens the OS file picker (`file_picker`, owned by sp-r3) filtered to
  `.fb2`. The visual/UX contract here:
  - While picking + copying + parsing metadata, show a **non-blocking
    indeterminate progress** as a `SnackBar` ("Importing…") or a small
    `LinearProgressIndicator` under the segmented control — do NOT block the grid
    with a full-screen spinner (large files parse in an isolate, Eng C7).
  - **AC-R3 duplicate** (same content hash): `SnackBar` — **"You already have
    this book."** with a **"Open"** action that navigates to the existing book.
  - **AC-R2 missing metadata**: route to a **metadata-completion sheet** (A.7).
  - Parse failure / not an FB2 (AC-PARSE-ROBUST surface): `SnackBar` error —
    **"Couldn't read that file. Is it a valid .fb2?"** No crash, no raw XML.
- **Android intent-filter (AC-IMPORT-INTENT)** — when the app is opened *via*
  "Open with → ReadLog" on an `.fb2`, land on the library with the same import
  pipeline already running (the empty-state CTA is the in-app twin of the OS
  share). No separate screen.

## A.6 First-run empty state (CEO R-4 — the "how to add a book" screen)

When the **entire library is empty**, the body (under the app bar + segmented
control) is the rich import empty state — a slightly expanded `EmptyState`:

```
            ┌──────────────────────────┐
            │       📖  (size 56)       │   Icons.auto_stories_outlined
            │                          │
            │  Import a book to start  │   titleMedium, w600
            │        reading           │
            │                          │
            │ ReadLog reads .fb2       │   bodyMedium, onSurfaceVariant,
            │ e-books. Import one and  │   centered, maxLines ~3
            │ your pages-read fills in │
            │ automatically.           │
            │                          │
            │   ╭──────────────────╮   │
            │   │  ⬆  Import .fb2   │   │   FilledButton.icon (EmptyState CTA)
            │   ╰──────────────────╯   │
            │                          │
            │ ⓘ No .fb2 files? Many    │   labelMedium, onSurfaceVariant —
            │   free books at          │   a single quiet helper line
            │   public-domain sites.   │   (no external link in MVP; text only)
            └──────────────────────────┘
```

- Built on `EmptyState` (icon/title/subtitle/CTA). The extra "ⓘ No .fb2 files?"
  helper line is appended as an optional trailing widget — if `EmptyState` cannot
  take a trailing slot, r5 composes the helper line *below* `EmptyState.books`
  within the same `Center`/`Column`, styled `textTheme.labelMedium` +
  `onSurfaceVariant`. (Mild extension of the atom; acceptable per token rules
  since it adds no new literal.) The CTA reuses the import flow (A.5).
- The segmented control is **hidden** while the library is completely empty
  (nothing to switch between) — show it only once ≥ 1 book exists.

## A.7 Metadata-completion sheet (AC-R2; shared with sp-r5)

When import succeeds but `<description>` is missing title and/or author, show a
**modal bottom sheet** (M3 `showModalBottomSheet`, `showDragHandle: true`, shape
top-rounded `AppRadius.card`) prompting **only the missing fields** with
`AppTextField`:

```
╭──────────────── drag handle ─────────────────╮
│  Add a couple of details                      │  titleMedium, w600
│  We couldn't read these from the file.        │  bodySmall, onSurfaceVariant
│                                               │
│  ┌─ Title ─────────────────────────────────┐ │  AppTextField (only if missing)
│  └─────────────────────────────────────────┘ │
│  ┌─ Author ────────────────────────────────┐ │  AppTextField (only if missing)
│  └─────────────────────────────────────────┘ │
│                                               │
│                         ╭───────────────────╮ │
│                         │       Save         │ │  FilledButton
│                         ╰───────────────────╯ │
╰───────────────────────────────────────────────╯
```

- Padding `AppSpacing.lg`, field gap `AppSpacing.md`, action top gap
  `AppSpacing.xl`. Save disabled until present field(s) are non-empty
  (cubit-driven `errorText`, exactly like `BookFormCubit` did). Title is
  required; author may be left blank (renders coverless author-less, allowed).
- This is the **only** surviving "type into a book" surface — and it never lets
  you *create* a manual book or type a page number (AC-R6 holds): it only fills
  metadata for an already-imported FB2.

---

# PART B — READER (AC-R7, AC-R9; sp-r6)

Continuous vertical scroll, **immersive by default**, single-tap overlay.

## B.1 Layout — immersive canvas

```
   (overlay HIDDEN — the default)            (overlay SHOWN — after single tap)
┌─────────────────────────────┐          ┌─────────────────────────────┐
│                             │          │ ‹  Crime and Punishment  ⚙  │ ← TOP bar
│   …the reading canvas…      │          ├─────────────────────────────┤
│                             │          │                             │
│   paragraph text in the     │          │   …the reading canvas…      │
│   selected serif/sans face  │          │   (dimmed by a 0.0 scrim —  │
│   on the day/night palette  │          │    text stays fully legible)│
│                             │          │                             │
│   (full bleed, edge to      │          │                             │
│    safe-area only)          │          ├─────────────────────────────┤
│                             │          │  ████████░░░░░░  62% · p.241 │ ← progress
│                             │          │  ☀/🌙  A−  A+  Aa  ☰  ⟳      │ ← quick actions
└─────────────────────────────┘          └─────────────────────────────┘
   system bars: HIDDEN (immersive)          system bars: SHOWN (with overlay)
```

### Canvas (the scrolling text)
- A single scrollable (`CustomScrollView` / `ListView`) of parsed FB2 blocks
  (paragraphs, section titles, emphasis/strong, cover + inline images, per
  AC-R7). Background and text color come from the **active reading theme**
  (`ReadingThemeColors`, Part C) — **NOT** the app `ColorScheme` (the reader has
  its own paper/sepia/night palettes, independent of the app's light/dark).
- **Content width:** capped for legibility (AC-CONTENT-LEGIBLE). Horizontal
  padding = `AppSpacing.lg` (16) on phones; on wide screens center the column at
  `max-width 680` logical px (so landscape lines aren't fatiguingly long). Top/
  bottom padding `AppSpacing.xl`.
- **Block spacing:** paragraph gap `AppSpacing.md`; section-title top gap
  `AppSpacing.xl`, bottom `AppSpacing.md`; image block vertical margin
  `AppSpacing.lg`.
- **Text styles:** from `ReadingTextStyles` (Part C) at the active font-size step
  and family — never `textTheme.*` for body content (the app type scale is for
  *chrome*; the reading canvas has its own scale tuned for long-form reading).
- **Images:** decoded lazily with `cacheWidth` caps (Eng C7) — owned by r6; this
  spec requires they fit content width (`BoxFit.contain`, centered) and degrade
  to a captioned placeholder if decode fails (Part E).
- **Immersive:** on enter, `SystemChrome.setEnabledSystemUIMode(immersiveSticky)`
  hides status + nav bars; overlay-show restores `edgeToEdge` and the bars.

### Gesture model (AC-R9 — overlay, NOT hidden per-zone taps)
- **Single tap anywhere on the canvas → toggle overlay** (show if hidden, hide if
  shown). One discoverable gesture for the whole surface (Eng/CEO favored
  discoverability over edge zones). **Reject** tap-to-toggle when a text
  selection is active.
- Overlay auto-hide: when shown via tap and the user does nothing, **do not**
  auto-dismiss on a timer (calm, predictable; a timer fighting the reader is
  worse). It hides on the next single tap, on scroll start, or on back.
- Scroll never toggles the overlay; scrolling with the overlay shown hides it
  (so reading resumes clean).

## B.2 Overlay — TOP bar

A `Material` strip pinned to the top safe-area, `colorScheme.surface` at full
opacity with the standard `appBarTheme` look (elevation 0, hairline bottom
divider). Height = standard `kToolbarHeight`; honors `SafeArea(top)`.

| Slot | Widget | Action |
|---|---|---|
| Leading | `IconButton(Icons.arrow_back)` | **Exit reader** → triggers the on-exit commit + conditional Save/Keep dialog (Part D.2) |
| Title | `Text(book.title)` `textTheme.titleMedium`, `maxLines 1`, ellipsis; optional author `bodySmall onSurfaceVariant` on a second line if room | — |
| Trailing | `IconButton(Icons.settings_outlined)` | Opens **Reading settings sheet** (B.4) — the full per-book settings incl. orientation lock + "Reset reading progress" |

## B.3 Overlay — BOTTOM bar (progress + quick actions)

A `Material` strip pinned to the bottom safe-area (`colorScheme.surface`, hairline
top divider, `SafeArea(bottom)`), two stacked rows:

**Row 1 — progress (read-only):**
```
████████████░░░░░░░░   62%  ·  p.241 / 388
```
- The existing **`ProgressBar`** atom (`height: 6`), `value:
  book.progressFraction`. To its right a label: `'<percent>%  ·  p.<currentPage>
  / <totalPages>'` in `textTheme.labelMedium` + `onSurfaceVariant`. (Synthetic
  pages per ADR-2; the reader passes the engine-derived `currentPage`/`totalPages`
  straight through — no math in the widget.)
- Row padding: `EdgeInsets.symmetric(horizontal: lg, vertical: sm)`,
  `AppSpacing.md` gap between bar and label.

**Row 2 — quick actions (the AC-R9 set):** a single `Row`, `spaceBetween`,
each a 48dp `IconButton`. Order left→right:

| # | Action | Icon (state) | Behavior / state shown |
|---|---|---|---|
| 1 | **Day / Night** | `Icons.dark_mode_outlined` ↔ `Icons.light_mode_outlined` | Toggles the active reading theme between **day** and **night** (Part C). Icon reflects the *target* state. (3-way Paper/Sepia/Night lives in the full settings sheet; the quick toggle is the common day↔night flip.) |
| 2 | **Font smaller** | `Icons.text_decrease` (`A−`) | Steps `fontSizeStep` down one. **Disabled** (`onSurface @ 0.38`) at the min step (`xs`). |
| 3 | **Font larger** | `Icons.text_increase` (`A+`) | Steps `fontSizeStep` up one. **Disabled** at the max step (`xxl`). |
| 4 | **Serif ↔ Sans** | `Icons.font_download_outlined` | Toggles `ReadingFontFamily.serif` ↔ `.sans`. A 1.5s `SnackBar`/inline label ("Serif" / "Sans") confirms which is active (the glyph change is subtle). |
| 5 | **Contents (TOC)** | `Icons.list` (or `toc`) | Opens the **TOC sheet** (B.5). |
| 6 | **Orientation lock** | `Icons.screen_lock_rotation` (locked) / `Icons.screen_rotation` (free) | Toggles `orientationLock`. When locked, applies `SystemChrome.setPreferredOrientations` to the current orientation; icon reflects state. |

- All six write to the **per-book `ReaderSettings`** (Eng C5; persisted by sp-r1)
  and apply live. They never block. Active/affordance state uses `colorScheme`:
  enabled = `onSurface`, disabled = `onSurface.withValues(alpha: 0.38)`,
  a "currently on" toggle (orientation locked, night active) = `colorScheme.primary`.
- Row padding `EdgeInsets.symmetric(horizontal: sm, vertical: xs)`; the two rows
  separated by a `Divider` (the theme's one weight) or `AppSpacing.xs`.

## B.4 Reading settings sheet (full controls — from the ⚙ in the top bar)

A modal bottom sheet (`showDragHandle: true`, top-rounded `AppRadius.card`,
padding `AppSpacing.lg`) exposing the complete per-book reading settings — the
durable home for everything the quick-actions toggle, **plus** the items that
don't belong in a 6-icon row:

```
╭──────────────── drag handle ─────────────────╮
│  Reading settings                             │  titleMedium w600
│                                               │
│  Theme        ( Paper ) ( Sepia ) ( Night )   │  SegmentedButton<ReadingPalette>
│  Font         ( Serif )  ( Sans )             │  SegmentedButton<ReadingFontFamily>
│  Size           A−   ▢▢▢▢▢▢   A+              │  stepper over the 6 size steps
│  Orientation   [⟳ Lock to portrait]   ◯/●     │  SwitchListTile
│  ─────────────────────────────────────────   │  Divider
│  ⟲  Reset reading progress                    │  ListTile, error-tinted (Part D.1)
╰───────────────────────────────────────────────╯
```

- **Theme** row: `SegmentedButton` of **Paper · Sepia · Night** (the three
  reading palettes, Part C). Reflects + sets the active palette.
- **Font** row: `SegmentedButton` of **Serif · Sans**.
- **Size** row: `A−` / `A+` `IconButton`s flanking 6 step dots (filled =
  selected), reflecting `fontSizeStep`.
- **Orientation** `SwitchListTile`: "Lock orientation" with the lock glyph.
- A `Divider`, then a **"Reset reading progress"** `ListTile`
  (`Icons.restart_alt`, `colorScheme.error` foreground) → fires the destructive
  dialog (Part D.1).
- **Global vs per-book (AC-R8):** this sheet edits the **per-book** override row.
  A small trailing text-button **"Use as default for new books"** writes the
  current selection to the global `ReaderSettings` row (`bookId == null`,
  Eng C5). Quiet, single line, `textTheme.labelMedium`, `colorScheme.primary`.

## B.5 TOC sheet

A modal bottom sheet (`showDragHandle: true`, top-rounded, `DraggableScrollableSheet`
initial 0.6 / max 0.95) listing the FB2 section titles (AC-R7 TOC):

```
╭──────────────── drag handle ─────────────────╮
│  Contents                                     │  titleMedium w600, padded lg
│  ───────────────────────────────────────────  │
│  Part One                                     │  level-0: titleSmall w600
│     I.                                         │  level-1: bodyMedium, indent lg
│     II.   ● (current)                          │  current section: primary dot +
│     III.                                       │     primary text + bold
│  Part Two                                     │
│     I.                                         │
╰───────────────────────────────────────────────╯
```

- Each entry is a `ListTile` / tappable row; tap → close sheet + jump the canvas
  to that section's char offset (r6 maps offset → scroll position).
- **Current section** highlighted: leading `●` dot in `colorScheme.primary`, text
  `colorScheme.primary` w600 (so "where am I" is obvious). Others `onSurface` /
  `onSurfaceVariant` for sub-levels.
- Nesting by `AppSpacing.lg` indent per level (cap at 2 levels for MVP; deeper
  levels flatten to level-1 indent — never drop them, AC-CONTENT-LEGIBLE).
- Empty/flat books (no sections): sheet shows an inline `EmptyState`-style line
  "This book has no chapters" — the TOC icon stays enabled but explains itself.

## B.6 Safe areas & system bars
- Canvas content respects `SafeArea` (so text never sits under a notch) but the
  *background color* bleeds full-screen edge-to-edge (no banding).
- In immersive (overlay hidden), system bars hidden via `immersiveSticky`.
- When the overlay shows, restore system bars; top/bottom strips sit inside
  `SafeArea` so they never collide with the status/nav insets.
- The reading-canvas background also tints the system bars while the overlay is
  hidden (set `SystemUiOverlayStyle` to match the active palette's background +
  matching icon brightness) so the immersive view is seamless.

---

# PART C — READING THEMES (NEW TOKENS TO ADD — r6 consumes verbatim)

> **Why new tokens (not the M3 `ColorScheme`)?** The app chrome stays on the
> indigo-seed light/dark scheme. But a **reading canvas** needs dedicated
> long-form palettes (warm paper, sepia, true night) and a **reading type scale**
> (serif & sans at discrete size steps) that the M3 ramp does not model. These
> are a **new, self-contained token family** living alongside the existing theme
> files, exposed as **`ThemeExtension`s** so the reader resolves them exactly like
> `AppSemanticColors` — and so r5/r6 never write a literal. All hex values below
> are vetted for **≥ 7:1 body-text contrast (WCAG AAA for body)** on their
> background, satisfying AC-CONTENT-LEGIBLE.

### C.1 New file: `lib/core/theme/reading_theme.dart`

Add a new file (kept out of the app-chrome files so the reader's concerns are
isolated), exported from the existing `theme.dart` barrel. It defines:

1. `enum ReadingPalette { paper, sepia, night }`
2. `enum ReadingFontFamily { serif, sans }`
3. `enum ReadingFontSizeStep { xs, sm, md, lg, xl, xxl }` (the 6 steps; `md` = default)
4. `class ReadingThemeColors extends ThemeExtension<ReadingThemeColors>` — the
   canvas palette (background / text / secondary / link / divider / selection).
5. `class ReadingTextStyles` — resolves a `TextStyle` for a `(family, step, role)`
   tuple.
6. `abstract final class ReadingTokens` — the constant values below.

### C.2 Reading-canvas COLOR tokens (`ReadingThemeColors`)

Three palettes. Each carries: `background`, `text`, `textSecondary` (captions /
section sub-labels), `link` (footnote markers / hyperlinks — kept reachable per
CEO ruling 4), `divider` (scene breaks), `selection` (text-selection highlight).

| Token (name) | Paper | Sepia | Night |
|---|---|---|---|
| `readingBackground` | `0xFFFAF8F4` (warm off-white) | `0xFFF4ECD8` (sepia) | `0xFF121212` (true-dark, OLED-friendly) |
| `readingText` | `0xFF1A1A1A` | `0xFF3A2F1B` (dark brown) | `0xFFD9D4CC` (warm off-white, **not** pure white — reduces halation) |
| `readingTextSecondary` | `0xFF5C5C5C` | `0xFF6B5D45` | `0xFF8F8A82` |
| `readingLink` | `0xFF4F5BD5` (= `AppColors.seed`) | `0xFF8A5A2B` (warm brown accent) | `0xFF9FA8FF` (lightened indigo) |
| `readingDivider` | `0xFFE3DED3` | `0xFFD8CBA8` | `0xFF2A2A2A` |
| `readingSelection` | `0x334F5BD5` (seed @ 20%) | `0x338A5A2B` | `0x339FA8FF` |

- **Contrast check (informational, for r6/QA):** Paper text on bg ≈ 16:1; Sepia
  ≈ 9.5:1; Night ≈ 11:1 — all ≥ AAA body. Secondary text ≥ 4.5:1 (AA) in all
  three.
- **Day / Night quick toggle (B.3 #1)** maps: *day* = the user's last-chosen
  light palette (Paper **or** Sepia — remembered), *night* = `Night`. The full
  3-way picker is in the settings sheet (B.4).
- Expose `static const Map<ReadingPalette, ReadingThemeColors>` and a
  `context`-friendly resolver, mirroring `AppSemanticColorsX`:
  `ReadingThemeColors.of(palette)`.

```dart
// Shape r6 implements (illustrative — not production code):
@immutable
class ReadingThemeColors extends ThemeExtension<ReadingThemeColors> {
  const ReadingThemeColors({
    required this.readingBackground,
    required this.readingText,
    required this.readingTextSecondary,
    required this.readingLink,
    required this.readingDivider,
    required this.readingSelection,
  });
  // + copyWith + lerp (like AppSemanticColors)
  // + static const paper / sepia / night instances using the hex table above.
}
```

### C.3 Reading TYPE-SCALE tokens (`ReadingTextStyles` + `ReadingTokens`)

Long-form reading needs its own size ramp and **two families** (serif & sans),
each at the **6 font-size steps**. Define the **font sizes** and **line heights**
as named constants; the family is selected by `ReadingFontFamily`.

**Families** (no bundled fonts shipped in MVP — use platform stacks so it stays
zero-asset; r6 wires via `fontFamilyFallback`):

| `ReadingFontFamily` | `fontFamily` token | Stack (fallbacks) |
|---|---|---|
| `serif` | `ReadingTokens.serifFamily` | `['Georgia', 'Noto Serif', 'serif']` |
| `sans`  | `ReadingTokens.sansFamily`  | `['Inter', 'Roboto', 'sans-serif']` |

> If r6 finds the platform serif renders inconsistently across devices, bundling
> a single serif (e.g. Lora/Literata) is a *future* asset task — out of scope
> here; the token name (`serifFamily`) stays stable so it's a one-line swap.

**Body size steps** — `ReadingTokens.bodySizeSteps` (logical px, the BODY role):

| Step | `fontSize` | `height` (line-height multiple) |
|---|---|---|
| `xs` | 15 | 1.5 |
| `sm` | 17 | 1.5 |
| `md` *(default)* | 19 | 1.55 |
| `lg` | 21 | 1.55 |
| `xl` | 24 | 1.6 |
| `xxl` | 28 | 1.6 |

**Section-title size** scales with the body step: `titleSize = round(bodySize *
1.5)`, `fontWeight: w700`, `height: 1.25`, family = the **serif** face for titles
regardless of body family (gives FB2 chapter heads a "book" feel) — unless the
user picked Sans, then titles follow Sans too (respect the choice). Top margin
`AppSpacing.xl`, bottom `AppSpacing.md`.

**Other roles** derived from the active body step:
- **emphasis** (`<emphasis>`): `fontStyle: italic`, same size.
- **strong** (`<strong>`): `fontWeight: w700`, same size.
- **image caption / secondary**: `bodySize − 2`, `readingTextSecondary`, italic.
- **first-line / paragraph indent**: none (continuous scroll, web-reader style);
  paragraphs separated by `AppSpacing.md` gap instead of indent — calmer on
  phone.

`ReadingTextStyles.resolve(family, step, role)` returns the composed `TextStyle`
(size from the table, height from the table, family from the family token,
weight/style from the role). **Color is applied by the canvas** from
`ReadingThemeColors.readingText` (so the style table is brightness-agnostic, same
discipline as `AppTypography`).

### C.4 New tokens — summary (the deliverable r6 builds)

New enums: `ReadingPalette`, `ReadingFontFamily`, `ReadingFontSizeStep`.
New extension class: **`ReadingThemeColors`** with members
`readingBackground`, `readingText`, `readingTextSecondary`, `readingLink`,
`readingDivider`, `readingSelection` — instanced as `.paper`, `.sepia`, `.night`.
New constants holder: **`ReadingTokens`** with `serifFamily`, `sansFamily`,
`bodySizeSteps` (map of step→`(fontSize,height)`), `titleScale = 1.5`,
`captionSizeDelta = −2`, `defaultStep = md`.
New resolver: **`ReadingTextStyles.resolve(family, step, role)`**.
New barrel export line in `lib/core/theme/theme.dart`:
`export 'reading_theme.dart';`.

These map onto sp-r1's `ReaderSettings` table (Eng C5): it stores
`palette` (Paper/Sepia/Night), `fontFamily` (serif/sans), `fontSizeStep`
(xs…xxl), `orientationLock` (bool) — plus the remembered "day palette" for the
day/night quick toggle.

---

# PART D — DIALOGS

## D.1 Reset reading progress (CEO ruling 4.5 — full `confirmDestructive()`)

Triggered from the Reading-settings sheet (B.4). Uses the **existing**
`confirmDestructive(...)` helper verbatim — no new dialog widget — with the
**explicit blast-radius copy** the CEO mandated:

```dart
final ok = await confirmDestructive(
  context,
  title: 'Reset reading progress?',
  message:
      'This clears all reading history for "<book title>" and its past '
      'contribution to your stats and streak. You\'ll start this book from '
      'the beginning. This can\'t be undone.',
  confirmLabel: 'Reset',
  cancelLabel: 'Cancel',
);
if (ok) cubit.resetProgress(book.id);
```

- The confirm button is `error`-tinted (the helper already does this). `Reset`,
  not `Delete` — it re-reads, doesn't remove the book.
- Copy is final; r6/r7 ships it (interpolate the actual title). This is the
  deliberate escape hatch for a genuine re-read (ADR-3 / AC-R15).
- Returns `false` on scrim/back → no-op (the helper's contract). r7 wires the
  reset to `ProgressEngine.recomputeBook(...)` / position-reset; the **dialog** is
  this spec's surface.

## D.2 On-exit Save / Keep dialog (AC-R14 — default **Keep**)

Shown **conditionally** on leaving the reader: only when the user **scrolled
ahead** of confirmed progress (bookmark/scroll offset > confirmed offset) — i.e.
they skimmed forward and stopped. Otherwise the reader commits silently via
`updateCurrentPage(now)` (no nag — Q&A 7). This is **NOT** a destructive dialog,
so it does **not** use `confirmDestructive` (no error tint); it's a neutral M3
`AlertDialog` with a non-default emphasis on **Keep**.

```
┌─────────────────────────────────────────┐
│  Update your progress?                    │  ← title (titleLarge, M3 default)
│                                           │
│  You scrolled ahead to page X but your    │  ← content, bodyMedium
│  confirmed reading is page Y. Save the     │
│  further page, or keep page Y?            │
│                                           │
│              [ Keep p.Y ]   ( Save p.X )  │  ← Keep = TextButton (default/auto-
└─────────────────────────────────────────┘     focused); Save = FilledButton
```

- **Title:** "Update your progress?"
- **Body:** "You scrolled ahead to page **X** but your confirmed reading is page
  **Y**. Save the further page, or keep page Y?" (X = furthest scrolled synthetic
  page; Y = confirmed page.)
- **Actions:** **"Keep p.Y"** — `TextButton`, **autofocused / default action**
  (back-button + scrim dismiss both resolve to **Keep**, the safe up-only
  default). **"Save p.X"** — `FilledButton` (brand `primary`, *not* error).
- Shape `AppRadius.cardRadius` (match `confirmDestructive`). Returns an enum
  `{keep, save}`; null (dismiss) ⇒ `keep`.
- **Default = Keep** because progress is monotonic up-only (ADR-3/AC-R11):
  keeping never loses real reading; "Save" is the affirmative opt-in to count the
  skim. r7 owns the dwell-floor + commit logic; this is the dialog surface only.

> Spec-shaped helper (mirrors `confirmDestructive`, r6/r7 implements as a new
> `Future<ExitProgressChoice> confirmExitProgress(context, {savePage, keepPage})`
> in `core/widgets/` — same family, neutral styling):
> returns `ExitProgressChoice.keep` on dismiss.

---

# PART E — MISSING-COVER / MISSING-FILE VISUAL STATES

## E.1 Missing cover (no `<binary>` cover image)
Covered in **A.3** — the typographic `BookCoverPlaceholder` (muted
`surfaceContainerHighest` fill, faint `menu_book_outlined`, in-cover title).
Never a broken-image icon. Inline images that fail to decode inside the reader
canvas degrade to a small centered placeholder + caption "[image]" in
`readingTextSecondary` (AC-CONTENT-LEGIBLE: degrade, never drop, never raw XML).

## E.2 Missing FILE (the `.fb2` is gone — moved/deleted on disk; AC + R3 delete path)
When a book row exists but its copied file can't be found (e.g. storage cleared):

**On the library card** — render the placeholder (A.3) **plus** a small warning
overlay badge, top-left, inset `AppSpacing.sm`:
- `Icons.error_outline` size 18 on a `colorScheme.errorContainer` circular chip,
  `colorScheme.onErrorContainer` glyph.
- The under-cover author line is replaced by **"File missing"** in
  `textTheme.bodySmall.copyWith(color: colorScheme.error)`.

**On tapping a missing-file card** — do **not** open a blank reader. Show a
neutral `AlertDialog` (NOT `confirmDestructive` for the message itself):
```
Title:   "Can't find this book"
Body:    "The file for "<title>" is no longer on this device. You can
          remove it from your library, or re-import the same .fb2."
Actions: [ Cancel ]   [ Re-import ]   ( Remove )   ← Remove = error-tinted FilledButton
```
- **Remove** routes through the existing **`confirmDestructive`** delete
  confirmation (so removal still gets its own guard) → deletes the row.
- **Re-import** opens the import picker (A.5); a matching content hash relinks
  (sp-r3 dedupe path) and clears the missing-file state.
- Copy is final.

**In the reader** — if a file vanishes mid-session (rare), the canvas shows a
full-bleed `EmptyState`-style error on the reading background: icon
`Icons.error_outline`, "This book's file is unavailable.", with a single
**"Back to library"** `FilledButton`. No crash, no raw error string.

---

# Acceptance mapping (this spec → ACs)

| AC | Where satisfied |
|---|---|
| AC-R4 (3 shelves derived) | A.1 segmented control + shelf derivation rules |
| AC-R5 (cover cards, placeholder, minimalist) | A.2 card anatomy, A.3 placeholder |
| AC-R9 (single-tap overlay + quick actions) | B.1 gesture model, B.2/B.3 bars |
| AC-R8 (settings global + per-book) | B.4 sheet, C.4 → `ReaderSettings` (sp-r1) |
| AC-R7 (paragraphs/titles/emphasis/images/TOC, continuous scroll) | B.1 canvas, B.5 TOC |
| AC-R15 (reset for re-read) | D.1 reset dialog |
| AC-R14 (on-exit commit + conditional dialog, default keep) | D.2 |
| AC-CONTENT-LEGIBLE (degrade, never drop) | C.2 contrast, B.5 deep-level flatten, E.1/E.2 |
| AC-IMPORT-INTENT (import + helpful empty state) | A.5 import, A.6 first-run |
| AC-R2 (prompt only missing metadata) | A.7 metadata sheet |
| AC-R6 (no manual book/page entry) | A.7 fills metadata only; no create/page surfaces anywhere |

---

# Implementation notes for r5/r6 (so there are NO further design questions)

- **Token-only:** every dimension above is `AppSpacing.*`, every radius
  `AppRadius.*`, every chrome color a `ColorScheme`/`AppSemanticColors` role; every
  reading-canvas color/size a `ReadingThemeColors`/`ReadingTokens` member. If you
  reach for a literal, it's a spec gap — flag it, don't hard-code.
- **Reuse atoms:** `ProgressBar` (both card + reader progress row), `EmptyState`
  (all shelf zero-states + reader-error), `confirmDestructive` (reset + remove),
  `AppTextField` (metadata sheet). Promote `_ReadTodayChip` → `ReadTodayChip`;
  add `BookCoverCard`, `BookCoverPlaceholder`, `ReadingThemeColors`,
  `ReadingTextStyles`, `confirmExitProgress`.
- **Don't restyle existing chrome:** `TodayTotalAppBar`, `settings_action`,
  `NavigationBar` (home shell) are unchanged; the library is the Books tab body.
- **Two color worlds:** app chrome = M3 seed scheme (light/dark). Reading canvas
  = `ReadingThemeColors` (paper/sepia/night), independent of system brightness.
- **A11y:** cover cards are single semantic buttons; quick-action `IconButton`s
  carry tooltips/`semanticLabel`s; tap targets ≥ 48dp (inherited from
  `materialTapTargetSize: padded`); reading contrast ≥ AAA body / AA secondary.
