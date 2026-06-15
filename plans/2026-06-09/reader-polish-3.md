---
name: reader-polish-3
status: done
created: 2026-06-09
parent: reader-polish-2
---

# ReadLog — Reader polish round 3 (margins full-width, open transition, dark nav bar)

Three owner comments after testing the polish-2 APK; #1 (margins) and #2 (transition)
and the dark-mode nav bar were **not** actually fixed by polish-2.

## Fix A — Margins: None must be true full-width (comment "still big margin by default")
`horizontalPaddingForMargin(none) == 0` already, but the body is still wrapped in
`Center(child: ConstrainedBox(maxWidth: kReaderContentMaxWidth /*680*/))`, so on a
**wide/landscape** screen the 680 cap centres the column and leaves big side gutters.
- `reader_page.dart`: when `settings.readingMargin == ReadingMargin.none`, **do not apply
  the `kReaderContentMaxWidth` cap** (maxWidth `double.infinity`) → text spans the full
  width (edge-to-edge, AC-P4 honoured on every screen size). For small/medium/large keep
  the cap + the `horizontalPaddingForMargin` padding (line-length safety).
- Test: TC-MARGIN-FULLWIDTH — with `none` the content is unconstrained (no 680 cap); with
  a non-none margin the cap applies.

## Fix B — Smooth open transition (comment "bump when I press a book")
The reader applies `immersiveSticky` in `initState`, so the OS bars animate away *during*
the route push → a visible bump. Apply immersive **before** the navigation so the bars are
already hidden when the reader slides in.
- `bookshelf_page.dart` `_openReader`: call `SystemChrome.setEnabledSystemUIMode(immersiveSticky)`
  immediately before `context.push('/reader/:id')`. Keep the reader's own `initState`
  assertion (idempotent) + the `dispose` restore to `edgeToEdge`.
- This is **device-tuned** (best-effort; owner device check) — the headless test can only
  assert the call ordering. Optional test: bookshelf tap enables immersive before pushing.

## Fix C — Dark-mode nav bar: stop the white (comments 4 + 5, round 2)
Root cause: `targetSdk = 35` (Android 15) **ignores `systemNavigationBarColor`** and the
**contrast enforcement** draws a light scrim behind the (forced-transparent) nav bar — so
Task C's opaque `surfaceContainer` fill did nothing on-device.
- `lib/core/theme/system_ui.dart` `AppSystemUi.overlayStyle`:
  - `systemNavigationBarColor: Colors.transparent` (opaque is ignored on API 35; transparent
    lets the app's dark surface / dark window background show through).
  - **`systemNavigationBarContrastEnforced: false`** (kills the auto scrim — the white).
  - `systemStatusBarContrastEnforced: false`.
  - Keep `systemNavigationBarIconBrightness: iconBrightness` (light icons in dark mode →
    white buttons on a dark bar).
- Verify the **home shell** paints a dark surface edge-to-edge behind the nav bar: the M3
  `NavigationBar` should paint `surfaceContainer` into the bottom inset; if it does not reach
  behind the system nav bar, ensure the shell `Scaffold`/`NavigationBar` extends there (so
  the area is the dark tonal surface, not the window background). `android/.../values-night/
  styles.xml` already sets a dark `NormalTheme` window background — keep it.
- The reader stays immersive (its own deeper region wins — unchanged).
- Test: update TC-NAVBAR-* to assert `systemNavigationBarContrastEnforced == false` +
  transparent fill + brightness-correct icons in dark and light.
- **Device-gated:** the actual on-device dark-mode look is the owner's confirmation; if it
  is still wrong, capture the Android version + which screen (home tabs vs a pushed page).

## Acceptance Criteria
| ID | Criterion | Test |
|----|-----------|------|
| AC-Q1 | Margin **None** → content is full-width on every screen size (no 680 cap, 0 horizontal padding); non-none margins keep the cap + padding. | TC-MARGIN-FULLWIDTH |
| AC-Q2 | Entering a book applies immersive before the push (smoother open). | device + ordering test |
| AC-Q3 | Dark mode: nav bar reads dark with light/white buttons (no white scrim); light mode inverse. The reader stays immersive. | TC-NAVBAR-* + device |
| AC-NF | analyze 0 · format idempotent · full suite green · no regression to TC-IMM-*/TC-NAV-*/TC-ORIENT-*/migration. | CI |

## Notes
Presentation + one platform system-UI change; no schema/engine change. Pre-landing review is
optional for this small correction round — the end-to-end suite + architect verification is
the gate; #2 (B) and the nav bar (C) are device-visual and need owner confirmation regardless.
