---
name: sp-09-docs-project-memory
status: done
created: 2026-06-01
parent: readlog-mvp
---

# SP-09 — Docs & Project Memory

## Goal
Produce the project's living documentation so future sessions/agents have context: a finalized
`CLAUDE.md`, a `docs/` set, and a user-facing `README`.

## What to read first
- [ ] All sub-plans + final code structure
- [ ] Reference: `~/.claude/agents/orchestrators/context-collector.md`

## What to create new
- `CLAUDE.md` (finalize SP-01 starter) — stack, architecture, folder map, conventions (Cubit per feature, repos wrap DAOs, tokens-only styling, build_runner workflow), how to run/test/build, the core progress algorithm, "out of scope" list.
- `README.md` — what ReadLog is, screenshots/gif placeholder, run instructions (`flutter pub get`, `dart run build_runner build -d`, `flutter run`), build APK.
- `docs/INDEX.md` — doc map.
- `docs/architecture.md` — layers, data model diagram, the progress algorithm, reactivity flow.
- `docs/agents/CONTEXT-MAP.md` — which agent owns which feature (per parent sub-plan index).

## Key implementation notes
- Keep docs concise and accurate to shipped code (write/verify after SP-08 green).
- Document the data model + algorithm precisely (it's the non-obvious part).
- Note how to add backdating later (schema already supports it) and SP-10 export.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | `CLAUDE.md` reflects actual stack/structure/conventions |
| AC-2 | README run/build steps work from a clean clone |
| AC-3 | `docs/` explains architecture + algorithm + agent ownership |

## Tests
- Doc lint: links resolve; run commands verified once on a clean `flutter pub get`.

## Agent
`context-collector` (gather/structure) → docs written. Architector verifies accuracy.

---

## Review-Driven Updates (2026-06-01 — authoritative; overrides conflicts above)
Document explicitly:
- `date` stored as ISO `yyyy-MM-dd` TEXT (civil local date); the `currentPage`/`finishedAt` invariant and the
  **atomic transactional** write path; the **midnight-timer** rollover state machine.
- "How to add a Drift migration" (schemaVersion bump + `onUpgrade`); generated files are committed (don't hand-edit;
  include the `dart run build_runner build --delete-conflicting-outputs` regen command).
- JSON **backup format** (versioned envelope) and how **import recomputes** `pagesRead`/`currentPage`/`finishedAt`.
- **Inline ASCII diagrams** to embed in code: `updateCurrentPage` (txn flow), `progress_engine` (clamp + baseline rule),
  `today_total_cubit` (resume + midnight-Timer → re-query state machine).

---

## Implementation Result (2026-06-03 — context-collector / docs)

**Status: DONE (Markdown pass).** Authored the project's living documentation,
verified against the **shipped code** (read `progress_engine.dart`,
`book_repository_impl.dart`, `today_total_cubit.dart`, `backup_model.dart`,
`app_database.dart`, `tables.dart`, `date_range.dart`, `date_x.dart`,
`statistics_repository_impl.dart`, the full `lib/` tree, `pubspec.yaml`, `.fvmrc`)
and all sub-plan Implementation Results + `qa-report.md`. No files under `lib/`,
`test/`, `android/`, or `pubspec.yaml` were touched (a release `flutter build apk`
was running); no Flutter toolchain commands were run.

### Markdown files created / finalized
- **`CLAUDE.md`** — finalized the SP-01 starter into the living guide: **FVM
  Flutter 3.35.7 / Dart 3.9.2** setup + exact `fvm flutter …` commands
  (run/test/analyze/`build_runner`/`build apk --debug`); stack + pin rationale
  (drift 2.29.0, fl_chart 0.69.2); feature-first architecture + folder map;
  conventions (Cubit per feature, repos wrap DAOs, single `max(0,…)` in
  `core/progress`, ISO `yyyy-MM-dd` TEXT date, injected clock, tokens-only styling,
  named errors, committed generated files); the two non-obvious invariants
  (atomic transactional write path with `finishedAt` set/clear; midnight-timer
  rollover); the core algorithm; how to add a Drift migration; backup format;
  out-of-scope. **Preserved & updated the devops Build Notes** (Gradle 8.12 / AGP
  8.6.1 / Kotlin 1.8.22 / JDK-21 / license-accept), reframed around the FVM 3.35.7
  pin that resolves the SP-01 file_picker/plugin `flutter.compileSdkVersion` skew
  (option A from the SP-01 analysis).
- **`README.md`** — replaced the default Flutter stub: what ReadLog is (offline
  Android reading tracker), feature list, FVM setup/run
  (`dart pub global activate fvm` → `fvm install` → `fvm flutter pub get` →
  `fvm dart run build_runner build -d` → `fvm flutter run`), build APK, a
  **"Screenshots (TODO)"** placeholder, and an honest **Platform: Android (web
  unsupported — Drift needs native SQLite/`dart:ffi`)** note.
- **`docs/INDEX.md`** — documentation map / reading order + fast facts.
- **`docs/architecture.md`** — layers + dependency direction; the Drift data model
  (Books/ReadingEntries, ISO-date, UNIQUE/INDEX/cascade); the **progress algorithm**
  (baseline/clamp/atomic-txn/`finishedAt` set+clear) with an ASCII txn flow; the
  read/aggregation side incl. period + streak + DST-safe stepping; reactivity
  (Drift `.watch()` → Cubit → UI); the **midnight-rollover state machine** (ASCII);
  the **backup format** (versioned envelope + import-recomputes); **how to add a
  Drift migration** (schemaVersion bump + `onUpgrade`); backdating (TODO-1); testing
  topology.
- **`docs/agents/CONTEXT-MAP.md`** — sub-plan → area → owner-agent table (per the
  parent sub-plan index), a "change X → go here" routing table with key file paths,
  and the shared `core/` primitives list.

### Verification
- Internal relative links checked — all targets exist (`CLAUDE.md`, `README.md`,
  the three `docs/**` files, and the referenced `plans/2026-06-01/*` files all
  resolve). [SP-09 AC-1/AC-3 met; AC-2 run-steps documented per the brief — not
  executed here to avoid toolchain contention with the running build.]
- Docs reconciled with reality: `pubspec.yaml`'s `environment.sdk: ^3.5.2` and the
  in-file fl_chart comment still reference "Flutter 3.24.2", but `.fvmrc` pins
  3.35.7 and the drift comment confirms the 3.35.7/Dart-3.9.2 resolution; docs
  follow the **authoritative FVM 3.35.7** state without editing `pubspec.yaml`.

### Deferred to Architector (blocked by the running build — require editing `lib/`)
The **3 inline-code ASCII diagrams** to embed as source doc-comments —
`updateCurrentPage` (txn flow), `progress_engine` (clamp + baseline rule), and
`today_total_cubit` (resume + midnight-Timer → re-query state machine). The
equivalent diagrams are present in `docs/architecture.md` (§3 and §5); only the
in-source copies remain, noted inline in the architecture doc.

### Follow-up nit (non-blocking, for a later code pass — not done here)
`pubspec.yaml` carries two now-stale comments referencing "Flutter 3.24.2"
(`environment.sdk: ^3.5.2`; the fl_chart pin note). Harmless (pins still resolve on
3.35.7) but worth refreshing to "FVM Flutter 3.35.7 / Dart 3.9.2" when `pubspec.yaml`
is next safely editable.
