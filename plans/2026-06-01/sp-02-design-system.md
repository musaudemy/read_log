---
name: sp-02-design-system
status: done
created: 2026-06-01
parent: readlog-mvp
---

## Implementation Result (designer, 2026-06-01)
- **Seed color:** calm indigo `Color(0xFF4F5BD5)`, Material 3 `ColorScheme.fromSeed`, light + dark, `ThemeMode.system`.
- **Theme:** `lib/core/theme/{app_spacing,app_colors,app_typography,app_theme}.dart` + `theme.dart` barrel.
  Rounded 16dp cards, flat elevation, one divider weight, `statHeadline`/`statLabel` styles,
  `AppSemanticColors` ThemeExtension (success/finished family, brightness-correct).
- **Atoms (TRIM applied):** `StatTile`, `EmptyState` (+`.books`/`.stats` first-run copy), `AppTextField`
  (errorText prop), `ProgressBar` (clamps), `StreakChip` (🔥 N days), and the `confirmDestructive(...)`
  **helper function**. `lib/core/widgets/widgets.dart` barrel. **No** `PrimaryButton`/`AppCard`/`ConfirmDialog`
  widgets; no debug gallery / goldens (skipped per review).
- **Wired** `app/app.dart` to `AppTheme.light`/`dark` + `ThemeMode.system`; SP-01 smoke test still green.
- **Verify:** `flutter analyze` → 0 issues; `flutter test` → 111 passed (incl. TC-WID-STAT/EMPTY/PROG/STREAK/CONF
  + statHeadline @ textScaleFactor 2.0 no-overflow + atoms render light & dark); `dart format` idempotent.

# SP-02 — Design System & Theming

## Goal
A small, consistent Material 3 design system (tokens + light/dark themes + reusable atoms)
that gives the app its clean, minimalistic look. Designer produces specs; widgets are built
here so features only compose, never restyle.

## What to read first
- [ ] Parent plan (AC-NF1, "clean/minimal" brief)
- [ ] Reference skills: `~/.claude/skills/ui/tailwind.md` (spacing scale ideas), `~/.claude/skills/principles/clean-code.md`
- [ ] SP-01 folder layout (`core/theme`, `core/widgets`)

## Design direction
- **Minimal, content-first.** Lots of whitespace, one accent color, no chrome.
- Material 3, `useMaterial3: true`, `ColorScheme.fromSeed`. Seed: a calm indigo/teal (designer picks one).
- Light + dark, follow system (`ThemeMode.system`).
- Typography: default M3 type scale; large, confident number for the today-total.
- Rounded cards (radius 16), subtle elevation/none, 1 divider weight.

## What to create new
- `core/theme/app_spacing.dart` — spacing scale (4/8/12/16/24/32), radii.
- `core/theme/app_colors.dart` — seed + semantic roles (success for "finished", muted for secondary).
- `core/theme/app_typography.dart` — text styles incl. `statHeadline` (the big today number).
- `core/theme/app_theme.dart` — `AppTheme.light` / `AppTheme.dark` `ThemeData`.
- `core/widgets/app_card.dart` — padded rounded surface.
- `core/widgets/stat_tile.dart` — label + big value (used by today-total & stats summary).
- `core/widgets/primary_button.dart`, `core/widgets/app_text_field.dart` (validated field wrapper).
- `core/widgets/empty_state.dart` — icon + title + subtitle + optional CTA.
- `core/widgets/progress_bar.dart` — thin linear progress (book % read).
- `core/widgets/confirm_dialog.dart` — reusable destructive-action confirm.

## Key implementation notes
- No hard-coded colors/sizes in feature code — everything pulls from theme/tokens.
- Provide a tiny "widgetbook"-style gallery page (debug-only route) to eyeball atoms (optional but helpful for QA).
- Ensure contrast passes in both themes; touch targets ≥ 48dp.

## Inter-module impact
- SP-05/SP-06/SP-07 compose these atoms. The big-number `StatTile` is reused by the app-bar today total.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | Light & dark themes defined and switch with system |
| AC-2 | All listed atoms render in both themes |
| AC-3 | No raw color/size literals in feature widgets (tokens only) |
| AC-4 | `statHeadline` style legible & prominent |

## Tests
- Widget tests: each atom renders; `StatTile` shows value+label; `ConfirmDialog` returns true/false; `EmptyState` shows CTA.
- Golden tests (optional) for `StatTile` light/dark.

## Agent
`designer` (tokens + specs) → builds the atoms. Hands the catalog to `frontend`/`flutter-developer` consumers in later SPs.

---

## Review-Driven Updates (2026-06-01 — authoritative; overrides conflicts above)
- **Trim wrappers (Eng):** KEEP `StatTile`, `EmptyState`, `AppTextField` (validated), `ProgressBar`.
  DROP bespoke `PrimaryButton` / `AppCard` / `ConfirmDialog` → use M3 `FilledButton` / `Card` directly,
  plus a single **`confirmDestructive(context, …) → Future<bool>`** helper function (not a widget).
- **Debug gallery + golden tests → optional/skip** (maintenance cost not justified for a 2-screen app).
- **Add `StreakChip`** atom (🔥 N days pill) — consumed by SP-06 (user-approved).
- **First-run EmptyState copy:** Books = "Add your first book"; Stats = "Log some pages to see your stats."
- **Accessibility:** add a widget test that `statHeadline` survives `textScaleFactor: 2.0` (wraps/ellipsizes, no overflow).
- New AC: `confirmDestructive` returns true/false; `StreakChip` renders count; all atoms pass at 2.0 text scale.
