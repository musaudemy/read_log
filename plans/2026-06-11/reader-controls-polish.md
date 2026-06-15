---
name: reader-controls-polish
status: done
created: 2026-06-11
parent: reading-controls
owner: musa
note: corrective polish round on Epic A (on-device feedback). Lighter review ceremony (pre-landing review is the gate), like reader-polish-5/6.
---

# ReadLog — Reader Controls Polish (Epic A on-device feedback)

Owner tested the Epic A APK and reported 5 issues. This round fixes them. The **Bookmarks &
Highlights** asks that surfaced in the same feedback (create-bookmark button; selection-mode
highlight-color / bookmark-from-selection / copy) are split into their OWN epic — NOT here.

## P1 — Volume keys actually intercept (item 1)
**Problem:** the pure-Dart `HardwareKeyboard` handler does NOT suppress the system volume on the
owner's device — volume up/down still change system volume.
**Fix (the documented TODO-A3 fallback):** native interception.
- `MainActivity` (Kotlin, `android/app/src/main/.../MainActivity.kt`): override `dispatchKeyEvent`.
  When interception is ON and the key is `KEYCODE_VOLUME_UP`/`KEYCODE_VOLUME_DOWN` on `ACTION_DOWN`,
  forward to Dart via a `MethodChannel` (`readlog/volume_keys`, method `onVolumeKey` with `"up"`/
  `"down"`) and `return true` (consume → no system volume change). Otherwise `super.dispatchKeyEvent`.
- **Interception is state-gated:** Dart→native `setVolumeInterception(bool)`. The reader enables it
  in `initState` **iff** `controls.volumeKeysEnabled`, updates on the master-switch change, and
  DISABLES it in `dispose` (so volume works normally everywhere outside the reader). Native→Dart
  `onVolumeKey` routes through the existing `ReaderActionDispatcher` (the mapped up/down action).
- Keep the pure-Dart `HardwareKeyboard` handler as a harmless secondary (or remove it — the native
  path is authoritative). A new `VolumeKeyChannel` seam (core/) wraps the MethodChannel so it's
  testable (mock the platform channel) and a no-op on non-Android.

## P2 — Any unconfigured tap toggles the top bar (item 2)
**Problem:** only the center cell defaulted to `toggleControls`; tapping elsewhere did nothing, so
the bar feels "gone."
**Fix:** runtime **fallback** — when a cell's **single-tap** action is `none`, dispatch
`toggleControls` (show/hide the bar). Explicitly-assigned single actions still run; **double-tap**
`none` stays a true no-op. So out of the box, a single tap ANYWHERE toggles the bar (today's
behaviour), and only zones the user configures do something else. (Implement in the runtime tap
dispatch, not by rewriting the default map — the editor keeps showing unassigned cells as empty.)
The always-on edge handle stays as a belt-and-braces safety net.

## P3 — Drop the ⋮; Select text becomes a bar button (item 3)
**Problem:** the ⋮ overflow holds a single item (Select text) — pointless.
**Fix:** remove the `PopupMenuButton`; put **Select text** as a direct `IconButton` on the top bar.
Final bar: `← back · title (ellipsized) · [day/night] [TOC] [select-text] · [⚙ config]`. (The
create-bookmark button is added later by the Bookmarks epic.)

## P4 — Settings move to a right-side panel (item 4)
**Problem:** the bottom-sheet settings (`reading_settings_sheet.dart`) is cramped, scroll-heavy,
and you can't see all options.
**Fix:** replace it with a **right-side slide-over panel** opened by the ⚙ config button (an
`endDrawer` on the reader `Scaffold`, or a custom right-anchored panel that respects immersive
mode). Same controls, **grouped into clear sections** so they're scannable: *Display* (palette/
day-night, font family, font size, margin, brightness), *Orientation*, *Controls* (volume-keys
master + up/down actions, "Customize tap zones" → the editor), *Navigation* (go-to-page),
*Danger* (reset reading progress, use-as-default). Width ~85% on phones; sections may still scroll
but are organized, not a flat list. The panel sits above the brightness scrim.

## P5 — Tap-zone editor rework (item 5) — NO schema change (flood-fill reset)
**Problem:** the current editor is a separate dimmed screen with always-visible dropdowns and
tap-only cell selection — not what the owner wanted.
**Decision (CEO+Eng review, owner-confirmed):** "Reset this area" uses an **in-memory flood-fill**,
NOT persisted groups. So this round adds **NO schema change** (no `tapZoneMap` column, no
`tapZoneIds`, no codec/equality/migration churn) and the Habits epic **stays at v6** (the collision
is gone). Runtime dispatch and the persisted config are UNCHANGED — only the editor UI is reworked.
**Fix — rebuild `tap_zone_editor.dart`:**
- **(5a) Grid over a STATIC SNAPSHOT of the reading content (Eng HIGH-1/HIGH-2/HIGH-3):** capture a
  `RepaintBoundary.toImage` of the live reader canvas BEFORE pushing the editor, pass it in, and
  render the translucent grid over that `IgnorePointer` image. This (i) shows the user exactly which
  on-screen area each cell covers, (ii) makes the grid box **1:1 with the runtime** automatically
  (the image IS the runtime canvas box — same `SafeArea`/full-canvas box `cellForLocal` uses,
  reading-margin-ignored), and (iii) removes the live `ScrollablePositionedList`/`SelectionArea`
  from the subtree so the drag gesture has NO scroll/selection recognizer to fight. The editor grid
  must be rendered in a box with the SAME proportions + SafeArea insets as the runtime canvas; a
  widget test asserts a fractional tap resolves to the same `cellForLocal` index in both.
- **(5b) Action dialog appears ONLY after a selection** — no always-visible single/double fields.
- **(5c) Selection by tap OR drag (Excel-style), via ONE exclusive gesture layer:** a single
  `GestureDetector` (`HitTestBehavior.opaque`) — `onTapUp` → single-cell selection → dialog;
  `onPanStart/Update/End` → rectangular range `cellForLocal(start)..cellForLocal(current)`, snapped
  to whole cells, highlighted live, dialog on release. Assigning writes the chosen single/double
  actions to all cells in the selection (the flat `tapSingleActions`/`tapDoubleActions` maps).
- **(5d) Tap an already-assigned area → dialog shows the current actions + a "Reset this area"
  button.** "This area" = the **flood-fill of connected cells sharing the tapped cell's
  `(single,double)` action pair** (a pure helper on `ReaderControlsConfig`, e.g.
  `Set<int> connectedAreaOf(int index)`, unit-tested). Reset sets those cells back to `none`. A
  global "Reset all zones" (restore defaults) stays.
- Runtime dispatch is untouched (still the flat maps + the P2 `none`→`toggleControls` fallback);
  the dispatch grep gate (one switch) stays green. Remove the now-dead `showTapZoneEditor` wrapper
  if the panel pushes `TapZoneEditor` directly (Eng LOW-1).

## Schema / coordination
- **NO schema change this round** (flood-fill reset, no persisted groups). Schema stays at **v5**.
  The Habits epic keeps its planned **v6** — the earlier v6 collision is dissolved; no plan edits
  needed there.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-P1 | On the owner's device, volume up/down run the mapped reader action and the system volume HUD does NOT appear while reading; outside the reader (and with the master switch off) volume works normally. |
| AC-P2 | With the default config, a single tap ANYWHERE toggles the top bar; configured zones run their action; double-tap-none is a no-op. |
| AC-P3 | No ⋮ overflow; Select text is a visible bar button; bar = back · title · day/night · TOC · select-text · ⚙. |
| AC-P4 | ⚙ opens a right-side panel containing all settings in labelled groups; no bottom sheet; panel above the scrim. |
| AC-P5a | The editor overlays a translucent grid on the live reading content, aligned 1:1 with runtime tap cells. |
| AC-P5b | The single/double action dialog appears only after selecting a cell/range. |
| AC-P5c | Selection works by tap (one cell) and by drag (a range); the drag highlights live and assigns to all selected cells; the drag never scrolls the underlying content. |
| AC-P5d | Tapping an assigned area opens its dialog with current actions + "Reset this area" that clears the flood-filled connected same-action region (to `none`). |
| AC-NF | analyze 0 · format idempotent · full suite green · NO schema change (still v5) · publish-blocker suites (pop_scope/offset-mapping) + dispatch/clamp grep gates green · `connectedAreaOf` is a pure unit-tested helper. |

## Tasks / stages
| Stage | Tasks |
|-------|-------|
| P-S1 | P1 native volume interception + P2 tap→toggle fallback + P3 ⋮→select-text button |
| P-S2 | P4 right-side config panel (replace bottom sheet) |
| P-S3 | P5 tap-zone editor rework (static-snapshot grid + drag-select + flood-fill reset) — NO schema change |

## Tests
- P1: `VolumeKeyChannel` seam unit (mock MethodChannel → dispatches up/down; setInterception on/off);
  reader enables/disables interception on init/dispose/master-toggle. (Native dispatchKeyEvent itself
  is the on-device gate AC-P1 — not headless-testable.)
- P2: runtime tap with a `none` single cell → `toggleOverlay` invoked; assigned cell → its action;
  double-none → nothing. (Update any test that asserted "none single = no-op".)
- P3: overlay renders select-text as a bar button; no PopupMenuButton; all core buttons present.
- P4: ⚙ opens the right panel; the panel shows each settings group; bottom-sheet path removed/redirected.
- P5: `connectedAreaOf` pure unit (flood-fill over equal action pairs; edges; single isolated cell);
  editor grid alignment 1:1 with `cellForLocal` (fractional tap → same index in editor + runtime);
  dialog appears only post-selection; tap selects one cell; drag selects a range (and does NOT
  scroll); assign writes the flat maps; "reset this area" clears the flood-filled region.
- P1 hardening (Eng MEDIUM-4): with native interception armed, a synthetic volume key fires the
  action EXACTLY once (the pure-Dart handler stands down) — locks the `_nativeInterceptionActive` gate.

## Out of scope (→ Bookmarks & Highlights epic)
Create-bookmark button · selection-mode highlight/background-color · bookmark-from-selection · copy
button · bookmark/highlight storage, rendering, and management. (The bookmark bar button is added
by that epic.)

## Risks
- **R-P1:** native `dispatchKeyEvent` is device-verified only (no emulator key gate in CI) — owner
  confirms on-device; the seam is mocked for headless tests. Edits `MainActivity.kt` — keep the
  existing intent-filter/launch config intact. (Built in P-S1; Eng noted no leak outside the reader.)
- **R-P5:** the drag-select gesture is the largest piece — isolate it by rendering over a STATIC
  snapshot image (no live scroll/selection recognizer underneath) with one opaque `GestureDetector`.
  Runtime dispatch stays on the flat action maps (no behaviour change to taps); the dispatch grep
  gate stays green. The snapshot image is released when the editor closes (no large-image leak).
- **R-P4 (publish-blocker, CEO):** the `endDrawer` must not let an open drawer swallow the
  system-back the exit-commit `PopScope` depends on (back while the drawer is open should close the
  drawer, not bypass the guard or trap the user). The `reader_pop_scope` suite is the gate — keep green.
