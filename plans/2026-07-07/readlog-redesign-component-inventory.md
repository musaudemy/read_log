# ReadLog Component Inventory

Attachment for `readlog-redesign-claude-design-prompt.md`. A catalog of the **built** Flutter
widgets/atoms and the **exact current token values** for both theme families. Everything here
is shipping code as of 2026-07-07 (schema v8 / backup v3; ~1037 passing tests). Unlike a
greenfield brief, there is no "reference app" — this *is* the app.

---

## 0. Technical foundation (read first)

- **Framework** — Flutter (package `read_log`, v`1.1.0+2`), Dart `^3.5.2`, pinned to Flutter
  **3.35.7 / Dart 3.9.2** via FVM (`.fvmrc`). Android-first; **web is unsupported** (Drift's
  native SQLite needs `dart:ffi`).
- **State** — `flutter_bloc` 9.x, **one Cubit per feature**, states are `Equatable` (sealed
  classes). No business logic in widgets — cubits call repos/engines; widgets read
  `ProgressEngine`-backed getters.
- **DI** — `get_it` 9.x service locator (`core/di/locator.dart`).
- **Navigation** — `go_router` 15.x (`app/router.dart`). Shallow: 2 tabs + pushed routes.
- **Local DB** — `drift` 2.29.0 on SQLite (`sqlite3_flutter_libs`), schema v8.
- **FB2 engine** — pure-Dart parse (`xml`) in a background isolate; synthetic char-offset pages.
- **Backup** — schema-driven full snapshot + the `.fb2` files in a `.zip` (`archive`,
  `share_plus`, `file_picker`).
- **Notifications** — `flutter_local_notifications` + `timezone` — per-book daily reminders.
- **Material version** — `useMaterial3: true`, a **real `ColorScheme.fromSeed`** for both
  brightnesses, `themeMode: ThemeMode.system`. **Full light AND dark themes exist and are
  wired** (this is not a half-finished dark mode — it's a real, shipping second theme).
- **Tokens-only discipline (enforced)** — feature widgets never write a raw hex or size literal;
  they pull from `core/theme` (`AppColors` / `AppSemanticColors` / `AppTypography` /
  `AppSpacing` / `AppRadius`) for chrome, and from `ReadingThemeColors` / `ReadingTokens` /
  `ReadingTextStyles` for the reader canvas. Colors are resolved per-brightness via
  `ThemeExtension`s, so contrast is correct in both themes automatically.
- **Accessibility is baked in** — combined `Semantics` nodes on composite tiles, `FittedBox`
  around big numerals so they survive `textScaleFactor: 2.0` without overflow, `≥ 48dp` tap
  targets (`materialTapTargetSize: padded`), semantic labels on progress bars and calendar cells.
- **No bundled fonts** — chrome uses the platform default (Roboto on Android); the reading canvas
  uses **platform font stacks** (Georgia / Inter / RobotoMono via `fontFamilyFallback`). Bundling
  a face is a one-line token swap and is the single biggest typographic lever available (§2.2).
- **`fl_chart` 0.69.2 is pinned but UNUSED** — the old per-day bar chart was deleted in the v8
  refactor; the stats views now draw their own bars (`LinearProgressIndicator` + flex-slice
  `ColoredBox` rows). No chart library is in the render path today.

---

## 1. Theme family A — the app chrome (Material 3, indigo seed)

Used by: the home shell, app bars, the nav bar, cards, list rows, bottom sheets, dialogs,
buttons, text fields, the library grid, and the entire Tracking screen. **Not** used by the
reader's scrolling text (that's theme B).

### 1.1 Colors (`core/theme/app_colors.dart`)

The whole scheme derives from **one seed** via `ColorScheme.fromSeed`:

| Token | Value | Role |
|---|---|---|
| **seed** | `#4F5BD5` | A calm, slightly-desaturated indigo. The entire light + dark `ColorScheme` is generated from this. It is *also* the reader's `readingLink` on paper and the first book-bar color. |

App-specific **success / "finished"** family (not modeled by M3), resolved per brightness via
the `AppSemanticColors` `ThemeExtension`:

| Role | Light | Dark |
|---|---|---|
| `success` | `#2E7D52` (muted green) | `#7FD6A4` (lighter, reads on dark) |
| `onSuccess` | `#FFFFFF` | `#06281A` |
| `successContainer` | `#D3EFDD` | `#20503A` |
| `onSuccessContainer` | `#0B3D26` | `#CDEFDB` |

All on-color/container pairs are chosen for ≥ 4.5:1 contrast in both themes. Used by: the
finished-book badge, the `StreakChip` (🔥 pill), the `ReadTodayChip` (▲ N today), the calendar
"met ✓" cell, and positive `+N` deltas. Secondary/muted foreground reuses
`ColorScheme.onSurfaceVariant` directly (already brightness-correct) — it is *not* a separate
token.

### 1.2 Typography (`core/theme/app_typography.dart`)

Leans on M3's default `TextTheme` for all body/UI text, plus **two bespoke roles** for the
headline reading metric:

- **`statHeadline`** — the big "pages today" number. Built from M3 `displaySmall`, `w700`,
  letter-spacing `-1.0`, height `1.05`. Single-purpose: features never restyle it.
- **`statLabel`** — the small muted caption under a stat ("pages today"). Built from M3
  `labelMedium`, `w500`, letter-spacing `0.3`; callers pair it with `onSurfaceVariant`.

Colors are deliberately omitted from the styles — text inherits the correct on-surface color
from the active `ColorScheme`.

### 1.3 Spacing & radius (`core/theme/app_spacing.dart`)

A conventional 4-based scale, named by intent (`AppSpacing.lg`, not a magic number), enforced
everywhere:

| Spacing | dp | | Radius | dp |
|---|---|---|---|---|
| `xxs` | 2 | | `small` | 8 (text fields, buttons) |
| `xs` | 4 | | `medium` | 12 |
| `sm` | 8 | | `card` | **16** (standard card/dialog) |
| `md` | 12 | | `pill` | 999 (chips, progress bars) |
| `lg` | 16 (default content padding/gutter) | | | |
| `xl` | 24 (section spacing) | | | |
| `xxl` | 32 (major-block breathing room) | | | |

### 1.4 Component styling (`core/theme/app_theme.dart`)

Flat, content-first, shared across both brightnesses:

- **AppBar** — `surface` background, `onSurface` foreground, elevation 0, `scrolledUnderElevation`
  1, `centerTitle: false` (left-aligned titles).
- **Card** — elevation **0**, `surface` color, `Clip.antiAlias`, **16dp** radius, a **hairline
  `outlineVariant` outline instead of a shadow**, zero margin.
- **Divider** — one weight everywhere: space 1, thickness 1, `outlineVariant`.
- **Inputs** — filled (`surfaceContainerHighest` @ 40% alpha), 8dp radius, focus border =
  `primary` @ 2px, `contentPadding` 16×12.
- **Filled button** — min size `64×48` (≥ 48dp target), 8dp radius.
- `materialTapTargetSize: padded` app-wide.

### 1.5 Dark mode

Real and shipping. `ThemeMode.system` follows the OS; both `ColorScheme`s come from the same
seed (dark uses `brightness: Brightness.dark`). System status/nav bars are themed to match
(`core/theme/system_ui.dart`): transparent bars, contrast-enforcement off (kills the OS "white
nav bar" scrim), icon brightness = inverse of surface brightness.

---

## 2. Theme family B — the reading canvas (`core/theme/reading_theme.dart`)

A **separate** token family for the immersive reader's scrolling text surface. Why separate:
the app chrome stays on the indigo M3 scheme, but a long-form reading canvas needs its own warm
paper/sepia/true-night palettes and a dedicated reading type scale the M3 ramp doesn't model.
Exposed as a `ThemeExtension` (`ReadingThemeColors`) + a constants holder (`ReadingTokens`) + a
resolver (`ReadingTextStyles`), resolved exactly like the chrome tokens — never a raw literal.

### 2.1 The three palettes (6 roles each)

All hex are vetted for ≥ 7:1 body-text contrast (WCAG AAA) and ≥ 4.5:1 secondary (AA) on their
background. `isDark` is estimated from the background and drives the immersive system-bar icon
brightness.

| Role | **Paper** (default) | **Sepia** | **Night** |
|---|---|---|---|
| `readingBackground` | `#FAF8F4` warm off-white | `#F4ECD8` tinted paper | `#121212` true dark |
| `readingText` | `#1A1A1A` | `#3A2F1B` | `#D9D4CC` warm off-white (not pure white — reduces halation) |
| `readingTextSecondary` | `#5C5C5C` | `#6B5D45` | `#8F8A82` |
| `readingLink` | `#4F5BD5` | `#8A5A2B` | `#9FA8FF` |
| `readingDivider` | `#E3DED3` | `#D8CBA8` | `#2A2A2A` |
| `readingSelection` | `#4F5BD5` @ 20% | `#8A5A2B` @ 20% | `#9FA8FF` @ 20% |

### 2.2 The reading type scale

- **Families** — serif token `Georgia` (fallback Georgia → Noto Serif → serif); sans token
  `Inter` (Inter → Roboto → sans-serif); mono token `RobotoMono` for inline `<code>`. **No
  faces are bundled** — these are platform stacks. Token names are stable so bundling a real
  reading face later is a one-line swap.
- **Six body size steps** (fontSize px / line-height), `md` is the default:

  | step | xs | sm | **md** | lg | xl | xxl |
  |---|---|---|---|---|---|---|
  | fontSize | 15 | 17 | **19** | 21 | 24 | 28 |
  | line-height | 1.5 | 1.5 | 1.55 | 1.55 | 1.6 | 1.6 |

- **Derived roles** — section **title** = round(body × 1.5), height 1.25, w700, serif-led
  (unless the user picked Sans); **subtitle** = round(body × 1.15), height 1.3, w700, centered;
  **caption** = body − 2px, italic; **quote** (cite/epigraph) = body, italic; **attribution**
  (`<text-author>`) = caption-sized italic with a `— ` em-dash; **sup/sub** = 0.72× size,
  baseline-shifted 0.33×; **code** = body, monospace.
- **Body paragraph** — first-line indent `1.5em` of the body size (rendered selection-safely as a
  leading `SizedBox`), alignment `TextAlign.justify` paired with soft-hyphen injection (a
  `ReadingHyphenator` inserts `U+00AD` at valid break points; ru + en_us) so the column fills
  edge-to-edge with no ragged gap and no whitespace rivers.
- **Two user knobs decoupled from the size step:**
  - **Font weight** — `light` w300 / `regular` w400 (default) / `medium` w500 / `semibold` w600
    (the settings panel labels the last one **"Bold"**). `<strong>` runs derive ≥ w700 from
    whatever base is chosen, so strong always reads heavier.
  - **Line spacing** — `compact` 1.05 / `tight` 1.25 / `normal` 1.45 (default) / `relaxed` 1.7 /
    `loose` 1.95.

### 2.3 The highlighter palette

Four fixed colors in a locked index order — **yellow (0) / green (1) / blue (2) / pink (3)** —
tuned per reading-surface brightness so a highlight reads as a tint, never a block:

| | yellow | green | blue | pink |
|---|---|---|---|---|
| **Light** (paper/sepia), 50% α | `#FFE27A` soft amber | `#92E6A6` soft mint | `#9AC7FF` soft sky | `#FFA6C9` soft rose |
| **Night**, 40% α | `#B89A33` | `#3E8C5A` | `#4C6FA8` | `#A85577` |

An out-of-range `colorId` clamps to the valid range (degrades to yellow, never crashes). The
swatch row, the bookmark-sheet color dots, and the rendered highlight background all read from
this one source. Swatch/dot diameter = 24dp.

### 2.4 Reader structural tokens (selected)

Quote block: indent 24dp, left rule 2dp (`readingDivider`), gap 12dp. Scene-break ornament: `⁂`
at 20dp, secondary color. Image max height = 60% of viewport; image cache-width cap 1080px.
Heading per-level shrink 2px (cap 6px). Reading margins are a fraction of available width: none
0 / small 0.02 / medium 0.05 / large 0.09 per side.

---

## 3. Core reusable atoms (`core/widgets/`)

| Atom | Purpose | Composition & states |
|---|---|---|
| **StatTile** | A single metric: big `value` over a small muted `label` | `FittedBox` numeral (`statHeadline`) + `statLabel` in `onSurfaceVariant`; whole tile is one `Semantics` node ("45 pages today"); survives 2.0 text scale. Used for the today-total and book-detail progress. |
| **ProgressBar** | Thin, fully-rounded percent-read bar | Rounded `LinearProgressIndicator`, clamps input to `[0,1]`; track `surfaceContainerHighest`, fill `primary`; default height 6 (rendered at 4 on the cover card, 10 on book detail). |
| **EmptyState** | Centered zero-state | Icon (size 56, `onSurfaceVariant`) + `titleMedium` w600 title + optional `bodyMedium` subtitle + optional `FilledButton.icon` CTA (CTA leading icon is always `Icons.add`). Named `.books` / `.stats` constructors carry approved first-run copy. |
| **StreakChip** | Read-only "🔥 N days" pill | `successContainer` fill, `onSuccessContainer` labelMedium w600, `pill` radius; **hidden when count ≤ 0** by default; singular-aware ("1 day" vs "3 days"). |
| **ReadTodayChip** | "▲ N today" pill on a cover | `successContainer` fill, `onSuccessContainer` labelSmall w600, `pill` radius; caller shows it only when pages > 0. |
| **AppTextField** | Themed text input | Wraps `TextField`; externally-driven `errorText` (cubit owns validation, no silent clamp); floating label, hint, helper; `helperMaxLines`/`errorMaxLines` 2 so layout doesn't jump. All visuals from the theme's `InputDecorationTheme`. |
| **confirmDestructive()** | Destructive-action dialog (a helper, not a widget) | M3 `AlertDialog`, 16dp radius; `TextButton` cancel + `FilledButton` confirm tinted `error`/`onError`; returns `false` on cancel/scrim/back. Default confirm label "Delete". |
| **confirmExitProgress()** → Save/Keep dialog | The reader's "you skimmed ahead" exit prompt | Neutral `AlertDialog`, title "Update your progress?"; body names both pages; **"Keep p.X"** (`TextButton`, autofocused default) vs **"Save p.Y"** (`FilledButton`); dismiss = Keep (safe up-only default). |

There is **no** bespoke `PrimaryButton` / `AppCard` / `ConfirmDialog` wrapper — features use M3
`FilledButton` / `OutlinedButton` / `Card` / `ListTile` directly plus the two confirm helpers.

---

## 4. Feature-level composites & sheets

### 4.1 App shell / chrome
- **HomeShell** — `Scaffold` + M3 `NavigationBar` (2 destinations: Books = `menu_book` /
  `menu_book_outlined`, Tracking = `insights` / `insights_outlined`) over an `IndexedStack`
  (both tabs kept alive). The app-wide `TodayTotalCubit` is provided once above both tabs.
- **TodayTotalAppBar** — the Books-tab app bar, height **76** (taller so the two-line headline
  breathes). Title = a **non-interactive** headline: big numeral (`statHeadline`, in a
  `FittedBox`) + a `pages / today` caption; one `Semantics` node ("Today: N pages"). Action:
  the settings gear.
- **SettingsAction** — one `IconButton`, `settings_outlined`, tooltip "Settings" → pushes
  `/settings`. Shared by both tabs.

### 4.2 Books / Library
- **BookCoverCard** — a `Card` (16dp, hairline outline) → `Column`: a **2:3 cover region**
  (`Image.memory`, `cacheWidth` 360, → typographic placeholder on error) with up to four
  overlays — a **progress bar pinned to the cover's bottom edge** (height 4, only on the Reading
  shelf), a **finished badge** top-right (circular `successContainer` + `check_circle`), a
  **missing-file badge** top-left (`errorContainer` + `error_outline`), a **"▲ N today" pill**
  bottom-left — then a title (`titleSmall` w600, max 2 lines). Author is deliberately omitted
  from the tile. Whole card is one `Semantics` button node.
- **BookCoverPlaceholder** — calm no-cover fallback: `surfaceContainerHighest`,
  `menu_book_outlined` (40dp, 50% α), centered title (max 3 lines). Never a broken-image glyph.
- **Shelf selector** — a full-width `SegmentedButton` (Reading / Not started / Finished), each
  label appends its count when > 0 (e.g. "Reading 3").
- **Cover grid** — `GridView`, **3 columns**, `childAspectRatio 0.50`, cross-spacing `md`,
  main-spacing `lg`, bottom padding clears the FAB.
- **Import FAB** — `FloatingActionButton.extended`, `file_upload_outlined`, label "Import"
  (hidden on the completely-empty first run, which carries its own CTA).
- **Sheets** — quick-actions (long-press: Reset progress / Mark as finished / Edit details /
  Set-clear reminder / Delete-in-error-color), edit-metadata, and the import-time "add missing
  details" sheet. All bottom sheets use a drag handle + 16dp top corners; text sheets are
  scroll-controlled and lift by the keyboard inset.
- **ReminderField** — a `SwitchListTile` ("Daily reminder") + a `schedule_outlined` time button
  ("Around HH:mm"); a denied-permission hint box when notifications are off. Copy is always
  "around" (scheduling is intentionally inexact).

### 4.3 Reader (theme B canvas + theme A chrome)
- **Immersive canvas** — a full-bleed `ScrollablePositionedList` of FB2 nodes on the active
  reading palette; system bars hidden (`immersiveSticky`); a brightness dim scrim on top.
- **Fb2NodeView** — renders every node kind in the reading type scale: body paragraph (justified,
  first-line indent, hyphenated), headings (per-level shrink), cite/epigraph (left-rule quote
  block), text-author (right-aligned em-dash), subtitle (centered), scene-break (`⁂`), verse
  (stanza-grouped centered), image (`Image.memory`, capped, optional caption, degrades to
  `[image]`), table (linearized), footnote. Highlights paint a background tint on prose runs.
- **ReaderControlsOverlay** — a **single pinned top bar** (there is no bottom bar) on the
  `ColorScheme.surface`: back · title/author · a transient serif/sans "family flash" label ·
  day/night toggle · Contents (`list`) · Select text (`text_fields`) · Bookmarks
  (`bookmarks_outlined`) · Settings (`settings_outlined`). Tap the canvas anywhere to toggle it.
- **ReaderSettingsPanel** — a right-side slide-over (`endDrawer`, width `min(85%, 420)`) with
  labelled sections: **Display** (Theme = Paper/Sepia/Night segmented; Font = Serif/Sans; Size =
  A−/6 dots/A+ stepper; Margins = None/Small/Medium/Large; Font weight = Light/Regular/Medium/Bold;
  Line spacing = tighter/5 dots/looser; Brightness slider), **Orientation** (Auto/Portrait/
  Landscape), **Controls** (volume-key page-turn switch + up/down action pickers; "Customize tap
  zones"), **Navigation** (Go-to-page slider + field + Go), **Reset** (reset progress in error
  color; "Use as default for new books").
- **TOC sheet** — a resizable bottom sheet (`DraggableScrollableSheet`, 0.6→0.95) of chapter
  rows (current section tinted `primary` with a leading dot); empty → "This book has no chapters".
- **Bookmarks + Highlights sheet** — "Bookmark this page" action, then swipe-to-delete bookmark
  rows (`bookmark_outline` + "Page N") and highlight rows (a 24dp color dot + snippet); combined
  empty state.
- **ReaderSelectionBar** — a top bar shown in selection mode: Done · Copy · Highlight (last-used
  color) · Bookmark-selection, over a row of the four highlighter swatches; actions disabled when
  the selection is empty.
- **ReaderPageBadge** — a transient top-left `p.X / N` pill (inverse-surface, elevation 2) that
  flashes on any page-boundary crossing, then fades.
- **ReaderPageBreak** — an inline "Page N" divider (two hairlines around a centered caption) at
  each synthetic-page boundary.
- **Tap-zone editor** — a full-screen 10×9 grid over a frozen snapshot of the canvas; tap/drag a
  cell(s) to assign single/double-tap actions; reset-area / reset-all.

### 4.4 Tracking / Statistics
- **The month calendar cell** (the signature surface) — a rounded (8dp) tile: a small day number
  over either a mark icon, a page count, or nothing. **Five states** (first match wins):
  future (muted, blank), no-goal (muted, shows count), **met** (`successContainer` bg +
  `onSuccessContainer` `Icons.check`), **today-not-yet** (neutral, shows count — never ✗), **past
  miss** (`Icons.close`). Today gets a `primary` 1.5px ring + w700 day number (takes precedence).
  Page count uses `titleMedium` w700, `primary` when > 0 else muted. Grid = 7 cols, Monday-first,
  `M T W T F S S` headers. **Read-only — no cell is tappable** (completion comes from reading).
- **PeriodSelector** — Day/Week/Month `SegmentedButton`.
- **PeriodNavigator** — `◂ label ▸` row with a window total; **next is disabled/greyed at the
  present** (no empty future windows); prev is always enabled.
- **WeeklyTotalsView** — a per-book color **legend** + one stacked-bar row per week (8dp bar,
  flex slices per book, `surfaceContainerHighest` remainder tail).
- **MonthlyTotalsView** — 12 month rows (Jan→Dec), each a name + total + proportional
  `LinearProgressIndicator`.
- **PerBookBreakdown** — "By book" rows: title + pages + a share bar (vs the top book).
- **Book-bar categorical palette** — 8 colors before wrap, index 0 = the app seed `#4F5BD5`:
  indigo · `#2E9E83` teal · `#E0823D` orange · `#C0497B` magenta · `#6C8BD5` soft blue ·
  `#7E57C2` violet · `#8FA135` olive · `#D64C4C` red.
- **GoalEditSheet** — set/edit/clear the single daily goal: a title, a description, a "Pages per
  day" `AppTextField` (validated ≥ 1), a "Save goal" `FilledButton`, and (when a goal exists) a
  "Clear goal" `TextButton` in the error color gated by a confirm dialog.

### 4.5 Settings / Backup & system states
- **SettingsPage** — currently a **Backup section only**: an Export tile (`upload_file_outlined`,
  "Export data") and an Import tile (`download_outlined`, "Import data", guarded by a
  replace-everything confirm), each with a trailing chevron that swaps to a 20×20 spinner while
  busy, plus a footer note. (No goal control, no reminders link, no app-version row live today —
  see the unrealized-features doc.)
- **DbRecoveryScreen** — no-app-bar calm recovery: `error_outline` (56, error color) + "Couldn't
  open your data" + reason + a "Try again" `FilledButton.icon`.
- **NotFoundPage** — `EmptyState` with `signpost_outlined`, "Page not found", "Go home" CTA.

---

## 5. Icon vocabulary & conventions

- **Nav / library** — `menu_book(_outlined)`, `insights(_outlined)`, `file_upload_outlined`
  (import), `auto_stories_outlined`, `bookmark_added_outlined`, `emoji_events_outlined` (shelf
  empties), `check_circle`, `error_outline`.
- **Actions** — `restart_alt` (reset), `edit_outlined`, `delete_outline`, `notifications_outlined`
  / `notifications_off_outlined`, `schedule_outlined`, `flag_outlined` (goal),
  `settings_outlined`, `chevron_left`/`chevron_right`/`chevron_right` (nav / list affordance).
- **Reader** — `arrow_back`, `list` (TOC), `text_fields` (select), `bookmarks_outlined`,
  `dark_mode_outlined`/`light_mode_outlined` (shows the *target* state), `settings_outlined`,
  `copy_outlined`, `brush_outlined` (highlight), `bookmark_add_outlined`, `text_decrease`/
  `text_increase` (A−/A+), `touch_app_outlined`, `screen_rotation`/`stay_current_portrait`/
  `stay_current_landscape`.
- **Backup** — `upload_file_outlined`, `download_outlined`.
- **Conventions** — outlined icons for inactive nav, filled for active. All bottom sheets: drag
  handle + 16dp top corners; scroll-controlled text sheets lift by the keyboard inset. Cards:
  16dp, hairline outline, no shadow. One divider weight. Destructive actions are error-tinted and
  gated by `confirmDestructive`.
