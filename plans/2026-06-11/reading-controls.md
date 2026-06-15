---
name: reading-controls
status: done
created: 2026-06-11
revised: 2026-06-11
epic: A
owner: musa
reviews: CEO ship-with-cuts · Eng approve-with-changes (both folded in)
---

# ReadLog — Epic A: Configurable Reading Controls

> Items 1+2 of the owner's request + the single-top-bar comment. One shared **`ReaderAction`**
> vocabulary + one **global** controls config power two input surfaces — **volume keys** and a
> **tap-zone editor** — plus an in-app **brightness** dimmer and a **single-top-bar** overlay.
> **Autoscroll (item 3) is DROPPED from scope** (owner decision 2026-06-11; revisit later as a
> pure additive `ReaderAction` case — no enum slot reserved).

## Context (grounded in the code)
- Reader is `ScrollablePositionedList` (index-based) with `ItemScrollController` +
  `ItemPositionsListener` (`reader_page.dart` `_LoadedCanvasState`, 393–695). Canvas tap →
  `toggleOverlay` via a `GestureDetector` (line 650, suppressed in selection mode line 654).
  The `_programmaticJump` guard (line 414) suppresses confirmed-progress reporting during
  TOC/go-to jumps; `_onPositionsChanged` (557) reports only on **top-node index change**.
- `ReaderCubit` (45–684) owns settings (`_mutate`), overlay (`toggleOverlay`/`hideOverlay`),
  scroll (`onScrollOffset`/`jumpToOffset`/`goToPage`), exit-commit. Settings persist global+
  per-book via `ReaderSettingsStore` (interface-typed — enforced by a grep test; a new concrete
  import in the cubit would fail it).
- **No brightness package, no hardware-key handling exist today** (repo-wide search). pubspec
  has no `screen_brightness` (deliberately — offline-restricted APK builds avoid native plugins).
- Overlay = `_TopBar` (back, title, select-text, settings) + `_BottomBar` (day/night, font−,
  font+, serif/sans, **TOC**, orientation). The settings sheet already holds theme/font/size/
  orientation/margin/go-to-page/reset/use-as-default — **but NOT TOC** (TOC is bottom-bar-only
  today) and the **serif/sans flash label** renders inside `_BottomBar` (line 170).

## Goals
1. **G1 — Volume keys**: volume ± run an assignable `ReaderAction` (default up=scroll-up,
   down=scroll-down), with a master on/off. Suppress the system volume HUD.
2. **G2 — Tap-zone editor**: an edit mode overlays a fine **10×9 tap-toggle grid**; the user
   taps cells into a zone; each zone gets a **single-tap** and a **double-tap** action.
3. **G4 — Brightness**: an in-app screen dimmer for night reading, adjustable, no native dep.
4. **G5 — Single top bar**: collapse the two control bars into **one top bar** (reclaim reading
   area); displaced controls live in the settings sheet (which already has them), TOC moves
   onto the bar, the family-flash label is re-homed.
5. **G6 — Never get locked out**: an **always-on, ultra-subtle** top-center edge handle reveals
   the overlay regardless of the tap-zone map (zero-logic safety net).

## Non-Goals
- **Autoscroll** (dropped this round).
- Per-book control mappings (owner chose **global only**).
- True OS/system brightness override (brighten above system) — deferred (ADR-A4; needs a plugin).
- Drag-paint multi-cell zones (v1 is tap-to-toggle); TTS / page-curl / horizontal paging;
  long-press/swipe/pinch remap.

## Design

### A0 — Shared foundation: `ReaderAction` + `ReaderControlsConfig` (global)
- **`ReaderAction` enum** (pure, `features/reader/domain/`): `none`, `toggleControls`,
  `scrollUp`, `scrollDown`, `brightnessUp`, `brightnessDown`, `toggleDayNight`. Each has a
  stable `toStorage()`/`fromStorage()` token (unknown → `none`), a display label + an icon
  (UI map, presentation side). **No autoscroll cases** (dropped).
- **`ReaderControlsConfig`** (pure value object) — the **persisted** global config only:
  - `volumeKeysEnabled: bool` (default true), `volumeUpAction`/`volumeDownAction`
    (default `scrollUp`/`scrollDown`).
  - `tapGridColumns`/`tapGridRows` (default **10×9**; stored so a future grid resize detects a
    stale map and resets rather than mis-indexing), `tapSingleActions: List<ReaderAction>` and
    `tapDoubleActions: List<ReaderAction>` (length cols×rows = 90). Default: every cell `none`
    **except** the center single-tap = `toggleControls`.
  - `brightness: double` (0.15..1.0; 1.0 = no dim).
- **Persisted vs transient (Eng MED):** `ReaderControlsConfig` is persisted. There is **no**
  transient runtime control state this round (autoscroll-running is gone). Brightness is
  persisted; stepping it writes through the store like any setting.
- **Persistence — new single-row global table `ReaderControls`** (schema **v4→v5**): columns
  mirror the config; the two maps stored as a compact CSV of action tokens via a pure
  `ReaderControlsCodec` (mirrors `ReaderSettingsCodec`; decode of a wrong-length/malformed map →
  default). New `ReaderControlsDao` + interface-typed `ReaderControlsStore` (`watch()`/`save()`).
  **Single-row guarantee:** lazy-init the default row on first read in the **store** (NOT in the
  migration — avoid a double-insert), upsert by `id = 1`.
- **Backup:** generic snapshot auto-includes the new table (no FK → restore order-independent);
  **schema-coverage guard TC-R8-SNAP-004 stays green with no denylist entry** (control prefs are
  worth restoring, unlike device-local reminders) — verified against `snapshot.dart`'s
  live-schema coverage. Add an import round-trip test seeding a non-default row.
- **Runtime dispatch — one `ReaderActionDispatcher` in the PRESENTATION layer** (Eng/CEO): it
  holds the cubit **and** the view's `_itemScrollController` + a brightness setter, because
  `scrollUp/Down` need the scroll controller (which lives in `_LoadedCanvasState`, not the cubit).
  Pure cubit actions (`toggleDayNight`, brightness persist, `toggleControls`) route to the cubit;
  scroll actions route to a single `scrollByViewport(fraction)` helper (one scroll primitive, no
  duplicated math). A grep test enforces one dispatch switch (mirrors AC-NF5).

### A1 — Volume keys (G1)
- A **single high-level key handler** (`HardwareKeyboard.instance.addHandler` or an app-root
  `Focus`, not a body-level autofocus that fights `SelectionArea`). On `KeyDownEvent` for
  `audioVolumeUp`/`audioVolumeDown` → dispatch the mapped action, return `handled` to suppress
  the system volume change. Honour `volumeKeysEnabled` (off → `ignored`, normal volume).
- **Focus management (Eng MED):** entering selection mode may move focus to `SelectionArea`;
  exiting it, and closing any `TextField`/sheet (go-to-page, editor dropdowns), must **restore**
  the handler so volume keys keep working. AC + test for "survives selection-mode enter/exit and
  sheet open/close."
- **Native fallback (R-A2):** if a device still shows the volume HUD, a tiny
  `MainActivity.dispatchKeyEvent` override → MethodChannel. Pure-Dart first; **on-device HUD
  check is a hard gate** (like AC-PERF) before A1 is "done."

### A2 — Tap-zone editor (G2, G6)
- **Edit mode** entered from the settings sheet ("Customize tap zones"): overlays a **10×9**
  grid on a dimmed reader snapshot. **Tap-to-toggle** a cell into the currently-selected zone
  (cells colour by zone — no drag-paint in v1). A bottom sheet shows the selected zone's two
  dropdowns — **Single tap** / **Double tap** — each listing all `ReaderAction`s. "Done"
  persists; "Reset to defaults" restores center=`toggleControls`.
- **Runtime dispatch** replaces the bare canvas-tap `toggleOverlay`: a tap at local `(dx,dy)` →
  pure tested `cellForLocal(dx,dy,size,cols,rows)` → `cellIndex` → single/double action.
  **Coordinate space (Eng MED):** the grid spans the **full canvas box the runtime tap uses**
  (ignore the reading margin); the editor preview renders the grid in that **same** box.
  - **Double-tap latency (CEO/Eng):** arm `onDoubleTap` **only** for cells whose double action ≠
    `none`; cells with no double action use plain `onTapUp` (no 300 ms delay) — the default
    single-tap stays instant.
  - **Selection mode** suppresses **all** tap actions **and the edge handle** (unchanged tap
    suppression + new edge-handle suppression).
- **G6 safety net:** an **always-on, ultra-subtle** top-center edge handle toggles the overlay
  (rendered unconditionally, not gated on "is anything mapped to toggleControls?" — a buggy
  predicate must never trap the user). Default map keeps today's behaviour (center tap = controls).

### A4 — Brightness dimmer (G4)
- A semi-transparent black scrim (`IgnorePointer`) painted **above the page, below the controls
  overlay AND below the page badge** — z-order in the Stack (`reader_page.dart:668`): canvas →
  **scrim** → badge → selecting-bar → overlay — so the user can always read the controls/badge
  to un-dim. Driven by `config.brightness` (1.0 invisible, lower darker; floor 0.15).
  `brightnessUp/Down` step + persist. Pure-Dart, no permission, offline-safe. A brightness step
  is reachable from the overlay (not only the settings sheet) so a dark screen is never a lock-out.

### A5 — Single top bar (G5)
- **Drop `_BottomBar`.** New top bar: `← back · title (ellipsized) · [day/night] [TOC] [⚙
  settings]`, overflow (⋮) on narrow widths. **TOC is non-negotiable on the bar** — it's the
  only path (not in the sheet). **Re-home the serif/sans flash label** (`familyLabelVisible`)
  off the deleted bottom bar (into the top bar or a transient canvas toast). Font size/family,
  orientation, margin all already live in the settings sheet — no capability lost. Page badge
  retained.

## Tasks (sequenced; single schema bump to v5)
| ID | Task | Touches |
|----|------|---------|
| A0 | `ReaderAction` enum (7 cases) + `ReaderControlsConfig` + `ReaderControlsCodec` (pure) | `features/reader/domain/` |
| A0b | `ReaderControls` table (schema **v5**) + DAO + interface-typed `ReaderControlsStore` (lazy default row) + migration + DI | `core/database/*`, `core/di/locator.dart` |
| A0c | `ReaderActionDispatcher` (presentation; holds cubit + scroll controller + brightness) + config field on `ReaderLoaded` via `watch()` | `reader_page.dart`, `reader_cubit.dart`, `reader_state.dart` |
| A5 | Single-top-bar overlay (remove `_BottomBar`, TOC on bar, re-home family-flash) | `reader_controls_overlay.dart` |
| A4 | Brightness scrim (z-order below overlay/badge) + step actions + overlay-reachable control | `reader_page.dart` |
| A1 | Single high-level volume-key handler + focus management + master toggle | `reader_page.dart` |
| A2 | Tap dispatch (single/double, armed-only) + 10×9 tap-toggle editor + always-on edge handle | `reader_page.dart`, new `tap_zone_editor.dart`, settings-sheet entry |

**Order:** A0 → A0b → A0c → **A5** (visible, lowest-risk, sets the final overlay shape) → A4 →
A1 → A2.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-A1 | Volume ± perform the mapped action while reading and DON'T change system volume; master off restores normal volume; default up=scroll-up/down=scroll-down. |
| AC-A1b | Volume keys keep working after entering+exiting selection mode and opening+closing a sheet (focus restored). |
| AC-A2a | Editor: tap cells into zones; each zone's single & double tap map to chosen actions; persisted globally; reset restores center=show-controls. |
| AC-A2b | Runtime: single/double tap runs its action; double-tap delay applies ONLY to cells with a non-none double action; selection mode suppresses all tap actions AND the edge handle. |
| AC-A4 | Brightness step dims/undims live; persists; never below 0.15; never intercepts touches; controls/badge stay readable at min brightness (scrim below overlay). |
| AC-A5 | One top bar only; no bottom bar; back/TOC/day-night/settings reachable; TOC present (only path); serif/sans flash label re-homed and still flashes; all former bottom-bar capabilities present via the sheet. |
| AC-A6 | Always-on edge handle reveals the overlay even with no zone mapped to show-controls. |
| AC-NF | analyze 0 · format idempotent · full suite green · schema-coverage guard green · cubit-store-interface grep green · NO regression to restore/jump/exit-commit (publish-blocker) — `reader_pop_scope_test` + offset-mapping suites are hard gates. |

## Test Strategy (specs authored in Phase 4)
- **Pure/unit:** `ReaderControlsCodec` round-trip (every token; map length = cols×rows; malformed
  → default; grid-dim self-describe → stale map resets); `cellForLocal` hit math (grid + edges +
  out-of-box clamp); default-map invariant (center = toggleControls; `isAnyCellMappedToControls`
  predicate); `ReaderActionDispatcher` (each action → expected effect; none → no-op).
- **Migration:** v4→v5 fixture opens a v4 DB, asserts `ReaderControls` lazy-default row.
- **Cubit/widget:** volume dispatch + master toggle + **focus-survival** (AC-A1b); brightness
  step+persist+**scrim z-order/overlay-readability**; tap single-vs-double + **armed-only delay**;
  edit-mode paints & persists; **always-on edge handle** (+ selection suppression); single-top-bar
  renders all (TOC present, family-flash re-homed, no bottom bar).
- **Backup:** export→import round-trips a non-default `ReaderControls` row; guard green.
- **Device-only (owner):** volume-HUD suppression (AC-A1 native gate); brightness look at night.

## Risks
- **R-A2 (volume keys):** Flutter key handling may not suppress the HUD on some OEM skins →
  native `dispatchKeyEvent` MethodChannel contingency; on-device HUD check is a hard gate.
- **R-A3 (brightness):** dim-scrim can't brighten above system. Accepted (ADR-A4); night-dim is
  the use case. Brightness-lock-out guarded by floor 0.15 + scrim-below-overlay + overlay-reachable
  control.
- **R-A4 (schema):** Epic A = v5, Epic B = v6 (decoupled, order-independent — resolves the
  reviewers' collision flag).
- **R-A5 (editor surface):** a 10×9 tap-toggle grid + dual-action sheet is the largest new UI;
  keep it minimal (toggle + two dropdowns + reset); drag-paint deferred.

## ADRs
- **ADR-A1** One `ReaderAction` vocabulary + one presentation-layer dispatcher for volume/tap/
  overlay (no behaviour drift; enforced by grep).
- **ADR-A2** Controls config is **global-only**, in a new single-row `ReaderControls` table (not
  folded into per-book `ReaderSettings`); lazy-default row in the store, not the migration.
- **ADR-A4** Brightness = in-app dim scrim (no native plugin); system-brightness override deferred.
- **ADR-A5** Collapse to a single top bar; settings sheet hosts displaced font/family/orientation/
  margin; TOC + family-flash explicitly re-homed onto the bar.
- **ADR-A6 (dropped)** Autoscroll is out of scope this round; future re-add is a pure additive
  `ReaderAction` case + dispatcher branch (no schema/enum slot reserved).

## TODOS to record on landing
- **TODO-A1:** Autoscroll — build on `ScrollOffsetController.animateScroll` (+ `ScrollOffsetListener
  (recordProgrammaticScrolls:false)`); on-device p95-frame gate; per-page-step fallback.
- **TODO-A2:** Drag-paint multi-cell zone editor (if tap-toggle proves insufficient after dogfood).
- **TODO-A3:** Native `dispatchKeyEvent` volume-key fallback (only if pure-Dart fails the HUD gate).
- **TODO-A4:** System-brightness-above-OS override (needs a native plugin) — revisit if the
  offline-build dependency story improves.
- **TODO-A5:** Per-book control overrides (currently global-only) if requested.
