import 'cubit/import_cubit.dart';

/// Bridges an inbound Android `.fb2` intent (AC-IMPORT-INTENT) into the in-app
/// import funnel.
///
/// The `AndroidManifest.xml` `VIEW`/`SEND` intent-filters (sp-r5) let the OS
/// offer "Open with → ReadLog" / "Share → ReadLog" for `.fb2` files. When the OS
/// launches the app *with* such a file, the platform layer hands us the
/// incoming file path; [handlePath] feeds it straight into
/// [ImportCubit.importFromPath], so an inbound file flows through the **same**
/// dedupe + missing-metadata + commit path as an in-app pick — landing the new
/// book in the Not-started shelf (or surfacing the "already in your library"
/// message for a duplicate).
///
/// **Scope split:** this handler (the Dart side of the contract) + the manifest
/// filters are implemented here and unit-tested (TC-R5-INTENT-001 asserts the
/// manifest; a handler test asserts an incoming path runs the funnel). The
/// device-side plumbing that actually *receives* the `content://` URI from the
/// Android intent, copies it to a readable temp path, and invokes [handlePath]
/// (via `receive_sharing_intent` or a `MethodChannel`) is **device-only** and is
/// wired + integration-tested in **sp-r9** (TC-R9-INT-002). Keeping the seam here
/// makes that a thin, well-defined addition with no change to the import funnel.
class Fb2IntentHandler {
  const Fb2IntentHandler(this._importCubit);

  final ImportCubit _importCubit;

  /// Runs the import funnel on an OS-supplied `.fb2` [path] (already resolved to
  /// a readable local path by the device layer). A `null`/empty path is ignored
  /// (a launch with no shared file is the normal cold start).
  Future<void> handlePath(String? path) async {
    if (path == null || path.isEmpty) return;
    await _importCubit.importFromPath(path);
  }
}
