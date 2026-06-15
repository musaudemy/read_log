import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Which hardware volume key the native side reported (P1 / AC-P1). A tiny
/// framework-free enum so the reader can map it to the configured volume-up /
/// volume-down [ReaderAction] without depending on platform strings.
enum ReaderVolumeKey {
  /// The volume-**up** rocker (native `KEYCODE_VOLUME_UP`).
  up,

  /// The volume-**down** rocker (native `KEYCODE_VOLUME_DOWN`).
  down,
}

/// The Dart side of the **native volume-key interception** seam (P1 / AC-P1) —
/// the documented TODO-A3 fallback for the pure-Dart `HardwareKeyboard` handler,
/// which does NOT suppress the system volume HUD on a real device.
///
/// It wraps the [MethodChannel] `readlog/volume_keys`, which the Android host
/// ([MainActivity]'s `dispatchKeyEvent` override) talks to in both directions:
///
///  * **Dart → native** [setInterception] flips the host's
///    `volumeInterceptionEnabled` flag. While ON the host consumes volume up/down
///    (no system volume change / HUD) and forwards each press here; while OFF the
///    OS handles volume normally. The reader turns it ON in `initState` (iff the
///    master switch is on), updates it on the master-switch change, and OFF in
///    `dispose` — so volume works normally everywhere outside the reader.
///  * **native → Dart** the host invokes `onVolumeKey('up' | 'down')`, surfaced
///    here through [onVolumeKey] (the reader maps it to the configured action and
///    dispatches it through the existing `ReaderActionDispatcher`).
///
/// **No-ops gracefully off-Android and in tests.** On a non-Android platform —
/// or when the platform channel is absent (a plain `flutter test`, where no host
/// answers) — [setInterception] swallows the [MissingPluginException] and returns
/// without error, and no `onVolumeKey` callbacks ever arrive. This keeps the
/// whole DI graph + the reader buildable headlessly while the native consume is
/// the on-device gate. Mockable: tests inject the channel via the
/// [VolumeKeyChannel.test] constructor (any [MethodChannel], real or mock).
class VolumeKeyChannel {
  /// Production constructor: binds the real `readlog/volume_keys` channel and,
  /// on Android only, installs the incoming-call handler. [isAndroid] defaults to
  /// the real platform; tests that want the Android path without a mock channel
  /// can pass it explicitly.
  VolumeKeyChannel()
      : _channel = const MethodChannel(channelName),
        _isAndroid = !kIsWeb && Platform.isAndroid {
    _installHandler();
  }

  /// Test/injection constructor: binds an arbitrary [channel] (e.g. a mock or a
  /// test `MethodChannel` whose mock handler is set via
  /// `defaultBinaryMessenger.setMockMethodCallHandler`) and forces the
  /// platform-gate [isAndroid] (so the seam can exercise the Android path
  /// headlessly).
  @visibleForTesting
  VolumeKeyChannel.test(MethodChannel channel, {bool isAndroid = true})
      : _channel = channel,
        _isAndroid = isAndroid {
    _installHandler();
  }

  /// The platform channel name shared with [MainActivity] (the single home of
  /// the string — the native side hardcodes the same literal).
  static const String channelName = 'readlog/volume_keys';

  /// Dart→native method: toggle the host's volume-key interception.
  static const String _methodSetInterception = 'setInterception';

  /// Native→Dart method: a volume key was pressed while interception is on.
  static const String _methodOnVolumeKey = 'onVolumeKey';

  final MethodChannel _channel;
  final bool _isAndroid;

  final StreamController<ReaderVolumeKey> _controller =
      StreamController<ReaderVolumeKey>.broadcast();

  /// The stream of intercepted volume-key presses forwarded from native (broadcast
  /// — the reader listens for the mounted lifetime of a session). Emits nothing
  /// off-Android / when no host answers.
  Stream<ReaderVolumeKey> get onVolumeKey => _controller.stream;

  /// Wires the native→Dart incoming-call handler (Android only — off-Android no
  /// host ever calls, so we skip installing it).
  void _installHandler() {
    if (!_isAndroid) return;
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method != _methodOnVolumeKey) return null;
    final arg = call.arguments;
    final key = _parseKey(arg is String ? arg : null);
    if (key != null && !_controller.isClosed) _controller.add(key);
    return null;
  }

  static ReaderVolumeKey? _parseKey(String? arg) {
    switch (arg) {
      case 'up':
        return ReaderVolumeKey.up;
      case 'down':
        return ReaderVolumeKey.down;
      default:
        return null;
    }
  }

  /// Flips the host's volume-key interception on/off (Dart→native). A no-op
  /// off-Android; swallows a [MissingPluginException] / [PlatformException] when
  /// no host answers (plain `flutter test`) so it never throws into the reader's
  /// init/dispose path.
  Future<void> setInterception(bool enabled) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>(_methodSetInterception, enabled);
    } on MissingPluginException {
      // No host registered (headless test / pre-attach) — interception is the
      // on-device gate; degrade silently.
    } on PlatformException {
      // A host-side failure must never trap the reader's init/dispose.
    }
  }

  /// Releases the broadcast controller + detaches the native handler. Called when
  /// the singleton is torn down (e.g. the DB-recovery `getIt.reset()`); the reader
  /// itself only toggles interception, it does not own the channel's lifecycle.
  Future<void> dispose() async {
    if (_isAndroid) _channel.setMethodCallHandler(null);
    await _controller.close();
  }
}
