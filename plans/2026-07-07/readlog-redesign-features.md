# ReadLog Features & Screens

Attachment for `readlog-redesign-claude-design-prompt.md`. Every screen listed here is **built
and shipping** — this is a restyle-in-place, not a build-from-references. Composition detail is
top-to-bottom; shared atoms are named (see the component-inventory doc). As of 2026-07-07.

---

## 0. What this app is

ReadLog is an **offline, Android-first, single-user** Flutter app that does two things:

1. **Reads FB2 e-books** in an immersive in-app reader.
2. **Tracks reading** — the headline metric is **"pages read today,"** derived automatically
   from actually reading in that reader (there is no manual page editor — it was removed on
   purpose). On top of that sit a reading **streak**, a Day/Week/Month **analytics** view, and a
   single **daily reading goal** whose achievement paints tri-state marks on a month calendar.

No backend, no auth, no network, no accounts, no social. All data is local: SQLite (Drift) + the
imported `.fb2` files in app-private storage, with a zip **backup** the user can export/import.

## 1. App shell & navigation

- **Bottom nav** — an M3 `NavigationBar` with exactly **two tabs**: **Books** (`menu_book`) and
  **Tracking** (`insights`), over an `IndexedStack` that keeps both alive. Active = filled icon,
  inactive = outlined. **No drawer.**
- **Pushed routes** — `/book/:id` (read-only detail), `/reader/:id` (the immersive reader),
  `/settings`. Plus `/not-found` and an error fallback.
- **The app bar differs per tab** — Books shows the **prominent today-total headline** (a big
  non-interactive number + "pages / today" caption, height 76) with a settings gear; Tracking
  shows a plain "Tracking" title with a goal-flag action + the settings gear.
- **The reader is full-screen immersive** — it hides the system bars entirely and is not part of
  the tab shell.

### Full route table (`app/router.dart`)

| Path | Screen | Pushed / tab | Notes |
|---|---|---|---|
| `/` | `HomeShell` (Books + Tracking tabs) | root | `initialLocation` default |
| `/book/:id` | `BookDetailPage` | pushed | Read-only FB2 detail; non-int id → 404 |
| `/reader/:id` | `ReaderPage` | pushed | The immersive reader; non-int id → 404 |
| `/settings` | `SettingsPage` | pushed | Backup export/import (reached from both tabs' gears) |
| `/not-found` | `NotFoundPage` | pushed/target | Cold-start fallback for a deleted-book reminder deep link |
| any unmatched | `NotFoundPage` | fallback | Never a red error screen |

Explicitly **absent by design**: no `/book/new`, no `/book/:id/edit` — books are added only via
the FB2 import funnel.

---

## 2. Books / Library (the Books tab)

The cover-card library and the only place a book is added.

- **App bar** — the shared **TodayTotalAppBar**: a big non-interactive "pages today" headline +
  a settings gear.
- **Shelf selector** — a full-width `SegmentedButton`: **Reading / Not started / Finished**, each
  label appending its count when > 0. The three shelves are split *in the cubit* from one book
  stream (Finished = `finishedAt != null`; else Reading = started; else Not started).
- **Cover grid** — a **3-column** `GridView`, `childAspectRatio 0.50`, of **BookCoverCard**s. Each
  card is a 2:3 cover (or a typographic placeholder) with up to four overlays (bottom-edge
  progress bar on the Reading shelf, finished badge top-right, missing-file badge top-left,
  "▲ N today" pill bottom-left) and a 2-line title below (author omitted from the tile).
- **Import FAB** — `FloatingActionButton.extended` ("Import", `file_upload_outlined`), hidden on
  the completely-empty first run.
- **Interactions** — tap a cover → open the reader (`/reader/:id`) for FB2 books (or the detail
  for legacy/duplicate); if the file is missing, a "Can't find this book" dialog offers
  Cancel / Re-import / Remove. Long-press a cover → the **quick-actions sheet**.

### States
- **Loading** → centered spinner. **Error** → an `EmptyState` (`error_outline`, "Something went
  wrong").
- **First-run empty** (no books at all) → a dedicated centered state: `auto_stories_outlined`,
  "Import a book to start reading", body copy, an "Import .fb2" `FilledButton.icon`, and a muted
  footnote pointing at public-domain sources.
- **Per-shelf empty** — each shelf has its own copy: Reading = "Nothing on the go", Not started =
  "No unread books", Finished = "No finished books yet".

### The import funnel
Two-step: **preview** (parse + hash + dedupe *before* any file copy) → **commit** (copy the
`.fb2` to app-private storage, insert one linked row). Surfaces as: a non-blocking "Importing…"
snackbar; a friendly "You already have this book" + **Open** action on a duplicate; an "add a
couple of details" sheet that prompts **only** the fields the FB2 lacked (title/author); a
failure snackbar (never raw XML). The same funnel handles the Android `.fb2` open-with intent.

### Book detail (`/book/:id`) — read-only
App bar (title + a delete action) over a `ListView`: a header (author line + a **StatTile**
"X%" / "current of total pages" + an optional "Finished" chip + a 10dp **ProgressBar**), an
**Open** `FilledButton.icon` (FB2 only), a "Reset reading progress" `OutlinedButton` in the error
color, a `ReminderField`, and a "Recent reading" list (date · "Reached page N" · a `+N` in the
success color). Delete and reset are gated by `confirmDestructive`.

### Quick-actions sheet (long-press)
A bottom sheet: book title header, then `Reset progress` · `Mark as finished` (only if unfinished)
· `Edit details` (opens the metadata sheet) · `Set/clear reminder` (opens the `ReminderField` in a
nested sheet) · `Delete` (error-tinted). Destructive items are gated by `confirmDestructive`.

---

## 3. Reader (`/reader/:id`) — the core surface

The soul of the app. A continuous vertical-scroll FB2 canvas, fully immersive (system bars
hidden), on one of three reading palettes. A reader spends ~95% of their time here.

### The immersive canvas (at rest, chrome hidden)
Full-bleed `readingBackground` → an index-based `ScrollablePositionedList` of FB2 nodes rendered
in the reading type scale (see the component-inventory doc §2). A brightness dim scrim sits on
top (floored so it never goes fully black). Normal reading uses plain, tappable text; the whole
canvas is a tap surface. **Node kinds rendered** (each with its own role in the type scale): body
paragraphs (justified, 1.5em first-line indent, hyphenated), headings (per-level shrink), cite/
epigraph quote blocks (left rule + indent), text-author attributions (right-aligned em-dash),
subtitles (centered), scene breaks (`⁂`), verse (stanza-grouped, centered), images
(`Image.memory`, capped at 60% viewport height, optional caption, degrades to `[image]`), tables
(linearized), footnotes. Highlights paint a color tint behind prose runs. An inline **"Page N"**
divider marks each synthetic-page boundary.

### Chrome overlay (tap to reveal)
A **single pinned top bar** on `ColorScheme.surface` (there is deliberately **no bottom bar**),
sitting under the status-bar inset: **back** · **title + author** (ellipsized) · a transient
serif/sans "family flash" label · **day/night** toggle (icon shows the *target* state) · **Contents**
(`list`) · **Select text** (`text_fields`) · **Bookmarks** (`bookmarks_outlined`) · **Settings**
(`settings_outlined`, opens the slide-over). A transient **page badge** (`p.X / N`) flashes
top-left on any page-boundary crossing, then fades.

### Reading settings (right slide-over `endDrawer`)
Width `min(85%, 420)`. Header ("Reading settings" + close), then labelled sections:
- **Display** — **Theme** (Paper / Sepia / Night segmented), **Font** (Serif / Sans), **Size**
  (an A−/6-dots/A+ stepper), **Margins** (None / Small / Medium / Large), **Font weight** (Light /
  Regular / Medium / **Bold**), **Line spacing** (a tighter/5-dots/looser stepper), **Brightness**
  (a slider).
- **Orientation** — Auto / Portrait / Landscape.
- **Controls** — a "Volume key page turns" switch + up/down action pickers; a "Customize tap
  zones" row (→ the full-screen tap-zone editor).
- **Navigation** — "Go to page": a slider + a numeric field + a "Go" button.
- **Reset** — "Reset reading progress" (error-colored, confirm-gated) + a "Use as default for new
  books" text button.

Settings persist as a **global default + per-book overrides**.

### Contents (TOC) sheet
A resizable bottom sheet (0.6→0.95) of chapter rows; the current section is tinted `primary` with
a leading dot; empty → "This book has no chapters". Tapping a row jumps (a bookmark move, never
advancing confirmed progress).

### Bookmarks + Highlights sheet
A "Bookmark this page" action, then swipe-to-delete **bookmark** rows (`bookmark_outline` +
"Page N") and, when present, a **Highlights** section (a 24dp color dot + snippet). Combined empty
state when both are empty. Tapping a row jumps to it.

### Text selection + highlighter
Entered from the top bar's "Select text". A **selection bar** replaces the top bar: Done · Copy ·
Highlight (in the last-used color) · Bookmark-selection, over a row of the **four highlighter
swatches** (yellow/green/blue/pink). Actions are disabled until something is selected. Copy uses
the model-reconstructed text; highlighting with a swatch sets it as last-used.

### Tap-zone editor (full-screen)
A 10×9 grid over a frozen snapshot of the reading canvas. Tap or drag cell(s) → assign what a
single/double tap does there (from 7 actions: show controls, scroll up/down, brightness up/down,
day-night, none). Reset-area and reset-all.

### The dwell / bookmark / confirmed model (surfaces in UI)
Two decoupled positions are tracked as you scroll: **confirmed** (monotonic up-only furthest
*read* offset; needs a contiguous scroll + a dwell floor) drives stats; **bookmark** (latest
position incl. peeks/jumps) drives "reopen here." On exit/background, confirmed progress commits
once. If you skimmed **ahead** of confirmed, the **Save/Keep exit dialog** appears ("Update your
progress?", default **Keep**). A deliberate re-read uses "Reset reading progress."

### States
Loading (background isolate parse) → a spinner on the paper background. Parse/open error → a
full-bleed error canvas (`error_outline` + a friendly message + "Back to library"), e.g. invalid
`.fb2`, too large, or timed out. Immersive-at-rest vs chrome-visible vs selection-mode. Empty
book → "This book has no readable content."

---

## 4. Tracking / Statistics (the Tracking tab)

- **App bar** — "Tracking" title, a **goal-flag action** (`flag_outlined` → the goal sheet), and
  the settings gear.
- **Body** (a `ListView`):
  1. **Today headline** — a **StatTile** ("N" / "pages today", from the app-wide today-total) +
     a **StreakChip** ("🔥 N days", hidden at zero).
  2. **PeriodSelector** — Day / Week / Month segmented control.
  3. **PeriodNavigator** — `◂ window-label ▸` + the window total; **next is disabled at the
     present** (no empty future windows), prev is unbounded.
  4. **The period body** — see below.
  5. **"By book"** — a **PerBookBreakdown**: one row per book (title + pages + a share bar).

### The period body
- **Day → a month calendar.** Monday-first, `M T W T F S S` headers, a 7-col grid. Each real day
  cell shows a day number over either a goal mark, a page count, or nothing. **Five cell states**
  (first match wins): future (muted, blank), no-goal-set (muted, shows the count),
  **met ✓** (`successContainer` bg + a check), **today-not-yet** (neutral, shows the count — the
  "today is never ✗" rule), **past miss ✗**. Today gets a `primary` ring + bold day number (wins
  over any goal border). Counts are `primary` when > 0, else muted. **The calendar is read-only**
  — completion comes from reading, not from tapping a day. It renders even at zero reading.
- **Week → a weeks list.** A per-book color **legend**, then one **stacked-bar row per week** (an
  8dp bar of flex slices, one per book, with a muted remainder tail) across a 3-month window.
- **Month → a months list.** 12 rows (Jan→Dec of the anchor year), each a month name + total + a
  proportional progress bar.

### The goal
A single **daily reading goal** (a pages-per-day target). It's reading-only and auto-derived —
there is no per-day check-in. Set/edit/clear it from the app-bar flag → the **GoalEditSheet**: a
title, a one-line description, a "Pages per day" field (validated ≥ 1), a "Save goal" button, and
(when a goal exists) a "Clear goal" button (error-colored, confirm-gated: "Your calendar will stop
showing goal marks. Your reading history is unaffected."). Setting a goal shows **retroactive**
marks immediately; clearing removes all marks but keeps the page counts. The streak is fed
goal-**met** days (not raw entry days).

### States
Loading → spinner. Error → an `EmptyState`. The calendar/week/month bodies always render their
zero-inclusive rows (they never blank out). No goal set → counts only, no marks. Streak hidden at
zero.

---

## 5. Settings & Backup (`/settings`)

App bar ("Settings") over a `ListView` with a single **Backup** section today:
- **Export data** tile (`upload_file_outlined`) — "Save all your books and reading as a file you
  can keep or share." → builds the zip and opens the OS share sheet.
- **Import data** tile (`download_outlined`) — "Restore from a backup file. This replaces
  everything currently on this device." → file pick → a **replace-everything** confirm ("Replace
  all data?") → a transactional restore.
- A footer note ("Your data is stored on this device only. Export regularly…").
- Each tile's trailing chevron swaps to a 20×20 spinner while busy; success/error surface as
  snackbars (error on `errorContainer`).

The backup is a **full snapshot** (every table, version-tagged) + each book's raw `.fb2` file, in
one zip. Import is atomic and crash-safe (validate version → extract → DB-transaction restore +
recompute progress → atomic file-dir swap → startup reconcile).

> Note: there is **no** goal control, reminders link, or app-version row on this screen today —
> the goal lives on the Tracking tab, reminders are per-book. See the unrealized-features doc for
> where a redesign might consolidate a real Settings screen.

---

## 6. Reminders (per-book local notifications)

Optional **one daily reminder per book** (a time as `HH:mm`). Set from the book detail or the
quick-actions sheet via the **ReminderField** (a switch + a time button, "Around HH:mm"). Timing
is intentionally **inexact** (needs no exact-alarm permission) — the copy always says "around."
Android 13+ asks for notification permission on first enable; denial degrades gracefully (the
toggle snaps back + an "enable in settings" hint). Tapping a reminder opens that book (`/book/:id`,
or a friendly 404 if it was since deleted).

---

## 7. System & edge states

- **DB-recovery screen** — when the local DB can't open on launch: a calm, no-app-bar screen
  (`error_outline` in the error color, "Couldn't open your data", the reason, and a "Try again"
  button). Never a raw crash.
- **404 / Not-found** — an `EmptyState` (`signpost_outlined`, "Page not found", "Go home").
- **Empty states** — every screen has an intentional zero state (see §2, §4). They carry approved
  copy and are first-class, not afterthoughts.
- **Loading** — centered spinners (library, stats, reader parse).

See `readlog-redesign-unrealized-features.md` for the surfaces with **no design yet** that are
open for original work, the **deferred** features whose seams already exist, and the **hard
exclusion list** of things not to design.
