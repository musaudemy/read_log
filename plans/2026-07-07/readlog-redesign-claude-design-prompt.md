# Claude Design prompt — ReadLog visual redesign

Paste the block below into claude.ai/design, and attach these three files alongside it
(all in this same folder):
`readlog-redesign-component-inventory.md`, `readlog-redesign-features.md`,
`readlog-redesign-unrealized-features.md`.

**Read this framing first — it differs from a typical "restyle the site" brief in two ways.**

1. **This is a Flutter mobile app, not a web app.** Claude Design's HTML/CSS canvas output
   cannot be pasted into Dart — it needs a translation pass into Flutter's
   `ThemeData` / `ColorScheme` / `TextTheme` and widget equivalents. Sections 3 and 6 below
   ask for the output in a form that translates cleanly, and flag what "pixel-fidelity"
   means differently on mobile.

2. **The app is already fully built and shipped, with a strong, disciplined design system**
   — unlike a greenfield brief where most screens don't exist yet, ReadLog has every screen
   implemented, ~1037 passing tests, a tokens-only theme (no raw hex/size literals anywhere
   in feature code), a real Material 3 `ColorScheme`, full light **and** dark themes, and a
   **second, separate theme family for the reading canvas** (three paper/sepia/night palettes
   + a dedicated reading type scale). So this is a genuine **visual restyle-in-place of a
   complete app**, not a build-from-references exercise. The attached inventory catalogs the
   real, current widgets and the exact token values.

**The explicit decision this brief makes — flag it if you disagree.** ReadLog's current look
is deliberately *calm, minimal, generously-spaced, single-indigo-seed* (a quiet reading
companion, not a loud dashboard). This brief invites a **genuine fresh visual language** — you
may evolve that identity or propose a distinct one — but **three things are preserved as hard
constraints**, because they are load-bearing, not stylistic:

- **(a) The tokens-only architecture and the two-theme split.** Every color, size, and radius
  resolves from a token. There are two families: the **app-chrome** theme (Material 3, indigo
  seed, light+dark) and the **reading-canvas** theme (paper/sepia/night + a reading type scale).
  Your output must map onto *both* — see §3. Don't collapse them into one; a reading surface
  and app chrome have different jobs.
- **(b) Reading legibility on the canvas.** Body text is vetted for ≥ 7:1 contrast (WCAG AAA)
  on its background, secondary text ≥ 4.5:1. Any recolor of the reading palettes must hold
  those floors. The reading type scale exists to give a long-form reader real size/leading
  control — keep that purpose.
- **(c) The information architecture and screen layouts.** What's on each screen, in what
  order, which widgets compose it. The features doc catalogs this in detail. Visual restyle:
  fully open. Layout/IA: preserve unless you have a specific, stated reason.

---

I am redesigning the visual language of **ReadLog** — an offline, Android-first Flutter app for
**reading FB2 e-books** and **tracking daily reading progress**. It is single-user, no backend,
no auth, no network; all data is local (SQLite + the imported `.fb2` files). The two headline
ideas are: (1) an immersive in-app **reader**, and (2) the metric **"pages read today,"** which
is driven automatically by actually reading in that reader. Act as a design partner: since this
is a Flutter codebase there is no "browse the live app" option — rely entirely on the attached
inventory, which reflects exactly what is built today.

## 1. What this app is, and what's actually built (all of it)

Read `readlog-redesign-features.md` first — every screen listed there is **built and shipping**,
not aspirational. The whole surface, briefly:

- **App shell** — two bottom-nav tabs: **Books** and **Tracking**. No drawer. Detail/reader/
  settings are pushed routes. The reader is a full-screen immersive experience.
- **Books / Library** — an FB2 import funnel (in-app file pick **or** the Android `.fb2`
  open-with intent), a 3-shelf cover-grid library (Reading / Not started / Finished), a
  read-only book-detail screen, a long-press quick-actions sheet, and per-book daily reminders.
- **Reader** — the core surface: a continuous vertical-scroll FB2 canvas on one of three
  reading palettes (paper / sepia / night), a tap-to-reveal chrome overlay, a slide-over
  reading-settings panel (font family/size/weight, line spacing, margins, brightness,
  orientation lock, volume-key paging, tap-zone customization), a table-of-contents sheet, a
  bookmarks + highlights sheet, a text-selection action bar with a 4-color highlighter, and a
  Save/Keep exit dialog.
- **Tracking / Statistics** — a prominent "pages today" headline + reading-streak chip, a
  Day / Week / Month analytics window (a month **calendar** with tri-state goal marks, a
  weeks-list, a months-list), a per-book breakdown, and a single **daily reading goal** you set
  from the app bar.
- **Settings & Backup** — a full-snapshot export (zip of DB + `.fb2` files, shared via the OS
  sheet) and a replace-everything import.
- **System states** — a DB-recovery screen, a friendly 404, first-run empty states, loading
  spinners.

Read `readlog-redesign-component-inventory.md` for the built widget/atom catalog **and** the
exact current token values (both theme families). Read
`readlog-redesign-unrealized-features.md` for (a) the surfaces with **no design yet** that are
fair game for original work (app icon/brand identity, a branded launch/splash moment, a
"finished a book" celebration), (b) **deferred** features whose UI seams already exist (the
"X pages to go today" nudge, weekly/monthly goals, categories), and (c) the **hard exclusion
list** (EPUB/PDF, backend/sync, social, the removed manual page editor, per-book goals, web).

## 2. Constraint: scope is locked; restyle is open

This is **not** "invent new features." The product scope is fixed and small on purpose:

- **In scope** — everything a single reader does *offline*: import `.fb2` books, read them in
  the immersive reader, track pages-read/streak/goal, browse their own library, back up/restore.
- **Out of scope** (hard exclusions, see the unrealized-features doc §3) — any backend / sync /
  auth / multi-device; EPUB or PDF formats; social or sharing-to-other-users; a manual
  page-number editor (deliberately removed — reading drives the metric now); per-book goals or
  goal history; web. Don't design toward any of these.
- The whole app must work with **no network** and **one user** — no avatars, no accounts, no
  feeds, no "friends," no notifications beyond the local per-book reading reminder.

Restyle everything that *is* in scope, freely — but keep the layouts/IA from the features doc
unless you have a specific reason (§1's constraint (c)).

## 3. Match the technical foundation — output in a Flutter-translatable, TWO-theme form

Flutter, Material 3, `useMaterial3: true`, `themeMode: ThemeMode.system` (full light **and**
dark already exist and are wired). **There are two token families and your deliverables must
address both, kept distinct:**

**(A) App-chrome theme** — the home shell, app bars, nav bar, cards, list rows, sheets,
dialogs, buttons, the stats calendar, the library grid. Today it's a single indigo **seed**
(`#4F5BD5`) fed through `ColorScheme.fromSeed` for both brightnesses, plus one app-specific
`ThemeExtension` for a "success / finished" green family. Please deliver this as:

- **Colors** — literal hex, organized explicitly against Material 3's `ColorScheme` slots
  (`primary`/`onPrimary`/`primaryContainer`/`secondary`/`tertiary`/`error`/`surface`/
  `surfaceContainerHighest`/`onSurface`/`onSurfaceVariant`/`outlineVariant`/etc.) for **both**
  light and dark, so it becomes a real `ColorScheme` (a new seed, a `fromSeed` tweak, or a fully
  hand-tuned scheme — your call, but say which). Plus the **success/finished** accent family
  (success / onSuccess / successContainer / onSuccessContainer) for both brightnesses, holding
  ≥ 4.5:1 for the on-color.
- **Typography** — a full type scale mapped to Material's `TextTheme` slots
  (`displayLarge/Medium/Small`, `headlineLarge/Medium/Small`, `titleLarge/Medium/Small`,
  `bodyLarge/Medium/Small`, `labelLarge/Medium/Small`), **plus** the app's two bespoke roles:
  the big **stat headline** (the "pages today" number — currently displaySmall, w700, tight
  tracking) and the small muted **stat label**. Say whether you'd **bundle a typeface** (the app
  currently ships **no** fonts and uses the platform default for chrome — a real, open lever)
  or stay system-native.
- **Spacing / radius** — a numeric scale. One exists and is genuinely enforced everywhere
  (`4·8·12·16·24·32` spacing; `8/12/16/pill` radius; 16 is the standard card/dialog radius).
  Either propose values worth enforcing or confirm the current scale and restyle within it.
- **Elevation / shadow** — today: flat, content-first, hairline `outlineVariant` outlines
  instead of shadows (cards elevation 0). Keep, or propose a deliberate elevation language.

**(B) Reading-canvas theme** — the immersive reader's scrolling text surface *only* (not its
chrome bars, which use theme A). This is a separate token family and needs its own treatment:

- **Three palettes** — **paper** (warm off-white), **sepia** (tinted paper), **night** (true
  dark, OLED-friendly, warm off-white text). Each carries six roles: background, primary text,
  secondary text, link, divider, selection. Give literal hex for all three, holding the AAA/AA
  contrast floors from constraint (b). You may retune, add, or (with rationale) reduce them.
- **A reading type scale** — a serif and a sans family, at **six discrete size steps** the reader
  can step through, each with a tuned line-height; plus derived roles (section title, subtitle,
  caption, quote, verse, code) and the body first-line indent. Give sizes/leadings as literal
  numbers. Say whether you'd bundle real reading faces (today it uses platform Georgia/Inter/
  RobotoMono stacks — bundling is the single biggest quality lever for the reader).
- **A 4-color highlighter palette** — yellow / green / blue / pink, tuned separately for light
  vs dark reading surfaces (soft pastels on paper/sepia, dimmer desaturated on night) so a
  highlight reads as a tint behind text, never a glaring block.

**Mobile-specific constraints the web apps don't have:**

- **Touch targets** ≥ 48×48 dp (the app already enforces this); primary actions thumb-reachable
  (bottom-anchored FAB/CTAs, not top).
- **Safe areas** — notch / status bar / home-indicator awareness. The reader goes fully
  **immersive** (system bars hidden) — design its overlay bars to sit correctly under the
  status-bar inset when revealed.
- **System-bar theming** — status/nav bar icon brightness flips with light/dark, and again to
  match the reading palette while immersive. Account for this (e.g. night palette → light icons).

## 4. Component & feature inventory

See the three attached files — do not skip anything:

- **`readlog-redesign-component-inventory.md`** — the exact current token values for **both**
  theme families, the core reusable atoms (StatTile, ProgressBar, EmptyState, StreakChip,
  ReadTodayChip, AppTextField, the destructive-confirm dialog, the Save/Keep exit dialog), and
  the feature-level composites (cover card + placeholder, the reader's controls overlay /
  settings panel / TOC sheet / bookmarks sheet / selection bar / page badge / tap-zone editor,
  the stats calendar cell / week & month rows / period navigator / goal sheet / per-book
  breakdown, the today-total app bar, the backup tiles). Each with its states.
- **`readlog-redesign-features.md`** — every screen with full composition detail and the full
  route table, in the priority order used in §5.
- **`readlog-redesign-unrealized-features.md`** — the net-new surfaces with no design yet, the
  deferred-but-seamed features, and the hard exclusion list.

## 5. Priority order (sequence matters — the reader is the soul of the app)

1. **Foundations** — both theme families from §3: the app `ColorScheme` (light+dark) + success
   family + `TextTheme` + spacing/radius/elevation; **and** the three reading palettes + reading
   type scale + highlighter palette. Make the brand-identity decision here (evolve the calm
   indigo, or propose a direction) and the font-bundling decision for each family.
2. **The Reader** — the single most important surface and the biggest craft opportunity: the
   immersive canvas on all three palettes, the tap-to-reveal top chrome bar, the reading-settings
   slide-over panel, the TOC and bookmarks/highlights sheets, the text-selection bar + 4-color
   highlighter, the transient page badge, and the inline "Page N" break. This is where a reader
   spends 95% of their time — it must feel like a premium, calm e-reader.
3. **Books / Library** — the 3-shelf cover grid + cover card (+ typographic no-cover
   placeholder), the import funnel and its "add missing details" sheet, the read-only book
   detail, the long-press quick-actions sheet.
4. **Tracking / Statistics** — the "pages today" headline + streak chip, the Day/Week/Month
   selector + period navigator, the **month calendar with tri-state ✓ / neutral / ✗ goal marks**
   (a signature surface — get the cell right), the weeks-list & months-list, the per-book
   breakdown, the goal set/edit/clear sheet.
5. **Settings / Backup, reminders, and system states** — the backup export/import tiles, the
   per-book reminder control, the DB-recovery screen, the 404, and every first-run **empty
   state** (they're intentional, not afterthoughts).
6. **Brand / net-new** (from the unrealized doc §1, if you have room) — an app icon + brand
   identity, a branded launch/splash moment, and a "you finished a book" celebration.

## 6. Pixel-fidelity — what it means differently here

The follow-up implementation step is a **manual translation pass into Flutter widgets /
`ThemeData` / the two token families** (not an automated CSS drop-in). So organize deliverables
to make that translation as mechanical as possible:

1. **Literal numeric values, not vague descriptions** — exact hex, exact logical-pixel sizes,
   exact spacing/radius. (Flutter's logical pixels ≈ CSS px 1:1 at standard density; flag any
   divergence.)
2. **Every interactive/state variant explicitly** — default, pressed, disabled, loading, error,
   empty, selected — not just the resting appearance. Ambiguity here is exactly what produces
   silent implementer guesses. Named examples that matter: the calendar cell's five states
   (future / no-goal / met ✓ / today-not-yet-neutral / past-miss ✗, with "today is never ✗"),
   the shelf-segment selected state, the font-size stepper's disabled-at-min/max ends, the
   next-period arrow disabled at the present, the reader overlay hidden-vs-shown.
3. **Exact alignment relationships** in composite layouts — call these out rather than leaving
   them to be inferred from a static mockup: the cover card's stacked badges (finished top-right,
   missing-file top-left, read-today pill bottom-left, progress bar pinned to the cover's bottom
   edge); the reader top bar's back + title/author + action-icon row; the today-total headline's
   big-numeral + "pages / today" caption baseline; the calendar cell's day-number-over-count/mark.
4. **Both light and dark for theme A, and all three palettes for theme B** — every screen mockup
   should show enough of these that the implementer never has to guess a dark-mode or sepia value.

## 7. Deliverables

1. **Foundations** — for **theme A**: a `ColorScheme`-mapped palette (light + dark) + the
   success/finished family + a `TextTheme`-mapped type scale (incl. the stat-headline / stat-label
   roles) + spacing/radius/elevation scales. For **theme B**: the three reading palettes (6 roles
   each) + the six-step reading type scale (serif + sans, with leadings and the derived roles) +
   the light/dark highlighter palette. Plus the two font-bundling decisions.
2. **Components** — every atom and composite from the component-inventory doc, with all real
   states (see §6.2).
3. **Full screen mockups** — one per screen in the features doc, in §5's priority order, with
   realistic mock data (book titles/authors, page numbers, dates, a plausible reading streak).
   Show light + dark for chrome screens; show paper + sepia + night for the reader. Note in each
   whether it's a restyle of a built screen (all of §5.1–5.5) or net-new (§5.6).
4. **The reader in depth** — because it's the soul: the immersive canvas at rest (chrome hidden)
   on all three palettes, the revealed chrome overlay, the settings slide-over, and the
   selection + highlight interaction — treated with real craft, not a single flat mockup.
5. **Rationale note** — especially: the brand-identity decision (evolve the calm indigo vs a new
   direction), the two font-bundling calls, whether you kept the chrome/canvas theme split
   deliberately distinct or unified their feel, and any place you'd diverge from the current IA.
