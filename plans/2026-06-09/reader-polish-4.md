---
name: reader-polish-4
status: done
created: 2026-06-09
parent: reader-polish-3
---

# ReadLog — Reader polish round 4 (open-transition timing, orientation reset on exit)

Two owner UX refinements after testing polish-3.

## Fix A — Hide the system bars AFTER the open transition, not before/during it
polish-3 Fix B applied immersive at the tap (before `context.push`) — that just moved the
"bump" onto the main screen (bars collapse on the bookshelf before navigating). Desired:
**navigate first (bars visible, no jump), then once the reader has finished animating in,
hide the bars.**
- `bookshelf_page.dart` `_openReader`: **revert** — remove the pre-push
  `SystemChrome.setEnabledSystemUIMode(immersiveSticky)`; just `context.push('/reader/:id')`.
- `reader_page.dart` `_ReaderScreenState`:
  - Do NOT call `_enterImmersive()` synchronously in `initState`.
  - Add `bool _immersiveApplied = false`. After the first frame, get `ModalRoute.of(context)?.animation`:
    if it's null or already `completed`, apply immersive once now; otherwise add a status
    listener and apply immersive once on `AnimationStatus.completed` (then remove the listener).
    Set `_immersiveApplied = true` when applied.
  - Gate the per-build re-assert (`onImmersive`): only `_enterImmersive()` **if `_immersiveApplied`**
    — so the re-assert (which re-hides a swipe-revealed bar) never fires during the push
    transition, only after we've gone immersive. (Overlay-toggle re-assert behaviour unchanged
    once in the reader.)
  - `dispose`: keep `_exitImmersive()`; also remove the push-animation status listener if still attached.
- Trade-off (acceptable, owner-described): a one-time content settle on the **already-shown**
  reader when the bars hide — not on the main screen, not during the slide. **Device-visual** —
  owner confirms.

## Fix B — Reset orientation to the SYSTEM default when leaving the reader
Forcing Landscape in the reader (with system auto-rotate OFF) leaves the app **stuck in
landscape** on exit, because `dispose` currently calls
`SystemChrome.setPreferredOrientations(DeviceOrientation.values)` → Android `FULL_USER`, which
with the lock off just keeps the current (landscape) orientation. The main screen must follow
the **system** orientation, never inherit the reader's forced one.
- `reader_page.dart` `dispose`: change the orientation restore from
  `setPreferredOrientations(DeviceOrientation.values)` to **`setPreferredOrientations(const [])`**
  (Android `SCREEN_ORIENTATION_UNSPECIFIED` → defer to the system; reverts to the phone's
  locked/system orientation, e.g. portrait, instead of keeping the forced landscape).
- Leave the in-reader orientation logic (`_applyOrientation`: auto → `DeviceOrientation.values`,
  portrait/landscape → forced lists) unchanged — only the **exit** restore changes.
- **Device-visual** — owner confirms the main screen returns to system orientation after a
  landscape reading session.

## Acceptance Criteria
| ID | Criterion | Test |
|----|-----------|------|
| AC-R1 | Tapping a book does NOT change the system-UI before/while navigating; immersive is applied only after the open transition completes. | ordering/unit + device |
| AC-R2 | `bookshelf_page._openReader` no longer calls `setEnabledSystemUIMode` (reverted). | TC-OPEN-IMMERSIVE updated/removed |
| AC-R3 | On reader exit, orientation is released to the system default (`setPreferredOrientations([])`), so the main screen follows the system orientation, not the reader's forced one. | dispose unit (channel mock asserts `[]`) + device |
| AC-NF | analyze 0 · format idempotent · full suite green · no regression to TC-IMM-*/TC-NAV-*/TC-ORIENT-*/TC-NAVBAR-*. | CI |

## Notes
Presentation/system-UI only; no schema/engine change. Both are device-visual (transition feel +
orientation hand-off) — owner confirms on-device. Pre-landing review optional for this small round.
