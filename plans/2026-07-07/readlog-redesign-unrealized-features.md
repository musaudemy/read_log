# ReadLog Unrealized Features, Net-New Surfaces & Explicit Exclusions

Attachment for `readlog-redesign-claude-design-prompt.md`. Because ReadLog is a **fully built**
app, this doc is different from a greenfield one: it separates (1) surfaces with **no design
today** that are fair game for original work, (2) **deferred** features whose UI seams already
exist in code (design optional, but know they're not bought yet), (3) the **hard exclusion list**
of things not to design toward, and (4) known **design-system considerations** the redesign
should weigh. Grounded in `CLAUDE.md`'s "Out of scope" section and `TODOS.md`.

---

## 1. Needs net-new / from-scratch design — no design exists today

These are real gaps in the *visual* product, not the functional one — the app works, but these
surfaces have no intentional design yet and would lift the whole thing.

- **App icon + brand identity.** ReadLog ships with no logo, wordmark, or icon design — the name
  is just "ReadLog." An app icon, a wordmark, and a small brand mark (usable in the launch moment
  and empty states) are wide open. This is the single most visible net-new asset.
- **A branded launch / splash moment.** There is **no splash screen** — the app boots straight
  into the Books tab. A calm, on-brand launch moment (wordmark on the reading-paper background,
  say) is an opportunity, especially since first parse/DB-open can take a beat.
- **A "you finished a book" celebration moment.** Finishing a book today just flips a badge and
  moves the cover to the Finished shelf — there's no moment. Given the app is about the *quiet
  satisfaction of reading*, a small, non-gaudy completion moment (respecting the calm tone — not
  confetti) is a natural net-new surface. Tie it to the Finished shelf / `emoji_events_outlined`
  language already present.
- **A real, consolidated Settings screen.** Today `/settings` is **backup only**. The goal lives
  on the Tracking tab's flag icon; reminders are per-book; there is **no app-version/about row**
  and **no global theme or default-reading-settings control**. A redesign proposing a genuine
  Settings structure (Appearance / Reading defaults / Goal / Backup / About) would be welcome —
  see §4.
- **A first-run / onboarding beat (optional).** The first-run experience is currently just the
  "Import a book to start reading" empty state. A light one-or-two-panel intro (what ReadLog is,
  how pages-today works) is optional net-new — keep it skippable and calm if you design one.

## 2. Deferred features with UI seams already in code — design optional, know they're not bought

Each of these has *storage or a seam* in place but the *logic/UI is deliberately deferred*. You
may mock them if it strengthens the vision, but flag them as deferred and don't assume they're
wired.

- **"X pages to go today" nudge.** A tab-switch callback seam already exists (Tracking → Books),
  intended to route a future "N pages left to hit your goal" nudge to the Books tab. The nudge
  UI itself is deferred. If you design it, it should be a gentle prompt, not a nag.
- **Weekly / monthly goals.** The `Goals` table's `period` column is extensible (`'daily'` is the
  only row today; `'weekly'`/`'monthly'` are future rows with **no schema change**), but the
  period-aware "is met" logic, the marking, and a different nudge are **not** bought. Today there
  is exactly **one daily goal**. Don't design a multi-goal manager.
- **Categories / shelves-by-topic.** A nullable `Books.categoryId` column exists (always `null`
  today). The category *feature* (a Categories table + category-scoped books/goals) is deferred.
  Don't design a tagging/genre UI.
- **Hyphenation on/off toggle.** Reader hyphenation is **always-on** today; a user toggle is
  deferred (it needs a new settings column). If you design the reading-settings panel, you may
  show it, but note it's not currently switchable.
- **"Pages left · ETA" and "personal-best day."** Migrated MVP ideas in `TODOS.md` — a
  pages-remaining / finish-estimate line on book detail, and a personal-best-day highlight in
  stats. Not built. Optional to mock.
- **Backdated logging.** The schema can hold a reading entry for a past day, but there is **no
  UI** to add one (and it would need a forward cross-day recompute). Deferred.

## 3. Hard exclusions — do NOT design toward these

These are locked-out of scope. Designing them wastes effort and misrepresents the product.

1. **Backend / sync / auth / multi-device / accounts.** None exists; none is planned. No login,
   no avatars, no "your account," no cloud. The app is offline and single-user, period.
2. **EPUB / PDF (or any non-FB2 format).** FB2 is the only format. EPUB is a possible future
   near-clone of the pure-Dart path and PDF would need a native raster path — **neither is being
   designed now.** Don't add a format picker or PDF chrome.
3. **The removed manual page editor / manual book creation.** ReadLog **deliberately removed** the
   manual "set current page" form and manual book creation — reading in the reader is what drives
   the metric now. **Do not reintroduce a "log pages" form, a page-number stepper on the library,
   or a "create book manually" flow.** The only add-path is FB2 import.
4. **Social / sharing-to-other-users / feeds / following.** No other humans exist in this app. The
   only "share" is the OS share sheet for a **backup file**. No share-your-streak-to-friends, no
   activity feed, no comments.
5. **Per-book goals, goal history/versioning, goal reminders.** There is exactly one global daily
   goal, with no history. Don't design a goals list, a goal timeline, or goal notifications.
6. **The old Habits feature.** Replaced by the single Goal in schema v8. Don't design a habits
   grid or a habit check-in — it's gone.
7. **Footnote / table / verse popups & rich pop-over layout.** These FB2 constructs render
   **inline and legibly** today (footnotes as marker + text, tables linearized, verse
   stanza-grouped). Don't design fancy footnote popovers, pinch-zoom table viewers, or modal
   annotation layers — that's explicitly out of scope (they degrade legibly on purpose).
8. **Any store / cart / checkout / payment / premium.** This is not a bookstore. There is no
   buying, no catalog, no premium tier, no paywall. Books come from the user's own `.fb2` files.
9. **Web.** Unsupported (Drift's native SQLite needs `dart:ffi`). The target is Android APK. Don't
   design a responsive-web or desktop layout.

**General rule:** if a surface implies another user, a network, a payment, a second book format,
or manually typing in a page number, it's out of scope — regardless of whether it's listed above.

## 4. Known design-system considerations for the redesign to weigh

Not gaps to "fix" blindly — deliberate calls the redesign should make consciously and report on:

- **No bundled fonts — the biggest quality lever.** Both theme families rely on **platform font
  stacks** today (chrome = the OS default; the reading canvas = Georgia / Inter / RobotoMono
  fallbacks). Bundling a real **reading serif + sans** (and optionally a chrome typeface) is the
  single biggest step-up available, especially for the reader. Decide per family and say which
  faces — token names are stable so bundling is a one-line swap.
- **Two theme families, deliberately distinct.** The app chrome (indigo M3, light+dark) and the
  reading canvas (paper/sepia/night) are separate on purpose: chrome carries the app's identity,
  the canvas is a neutral reading surface. Decide whether to keep them **deliberately different**
  (recommended default), or give the reader's *chrome bars* a subtle tie to the app brand. **Don't
  accidentally collapse them** — a reading surface and a dashboard have different jobs.
- **Reading palette vs OS theme are independent today.** The reader's palette (paper/sepia/night)
  is a persisted user setting, **not** tied to the OS light/dark mode. Consider whether opening a
  fresh book in OS dark mode should *default* to night — a real UX call the current app doesn't
  make. (The app-chrome theme, separately, does follow the OS via `ThemeMode.system`.)
- **The reading-settings panel is dense.** It packs theme, font family/size/weight, line spacing,
  margins, brightness, orientation, volume-key mapping, tap-zone customization, go-to-page, and
  reset into one slide-over. That's a lot of controls — a redesign that brings visual order and
  hierarchy to that panel (grouping, progressive disclosure, better steppers) is high-value.
- **The month-calendar cell is a signature — and subtle.** Its five states (future / no-goal /
  met ✓ / today-not-yet-neutral / past-miss ✗) plus the today ring and the ">0 = accent" count
  color carry real meaning. Get the visual language of that one cell right (see the features doc
  §4 and component-inventory §4.4) — it's small but it's the emotional payoff of the goal feature.
- **Minor:** the reading-settings "Bold" segment maps to semibold (w600), not w700; the settings
  screen has no about/version surface; empty-state copy is approved and shouldn't be reworded
  without reason.
