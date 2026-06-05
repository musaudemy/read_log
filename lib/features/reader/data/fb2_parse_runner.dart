import 'package:flutter/foundation.dart';

import '../../../core/fb2/fb2_document.dart';
import '../../../core/fb2/fb2_parser.dart';

/// Runs the (pure, CPU-bound) FB2 parse **off the UI thread** with a timeout
/// (Eng C7 / AC-PERF). A seam (typedef) so the cubit can inject a fake in tests
/// — simulating success-after-a-tick, a timeout, or a throw — without spawning a
/// real isolate.
///
/// The contract: parse [bytes] into an [Fb2Document], completing within
/// [timeout]; on timeout the returned future completes with a [TimeoutException]
/// (mapped by the cubit to its parse-failed error state, never a hang/crash).
typedef Fb2ParseRunner = Future<Fb2Document> Function(
  Uint8List bytes, {
  required Duration timeout,
});

/// The production [Fb2ParseRunner]: parses in a background isolate via
/// [compute] (the [Fb2Document] is a plain transferable value, so it crosses the
/// port unchanged) and enforces [timeout] with `Future.timeout`.
///
/// On timeout the isolate may still be running, but the UI never blocks — the
/// cubit has already surfaced the error state; the orphaned isolate is short-
/// lived and GC'd after it finishes (no leak across the app's lifetime).
Future<Fb2Document> isolateParseFb2(
  Uint8List bytes, {
  required Duration timeout,
}) =>
    compute(_parseInIsolate, bytes).timeout(timeout);

/// The top-level entry the isolate runs (must be a top-level/static function for
/// [compute]).
Fb2Document _parseInIsolate(Uint8List bytes) => Fb2Parser.parse(bytes);
