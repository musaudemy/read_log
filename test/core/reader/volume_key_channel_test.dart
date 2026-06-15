// VolumeKeyChannel seam specs — P1 / AC-P1 (the headless-testable half; the
// native dispatchKeyEvent consume itself is the on-device gate).
//
// The seam wraps the `readlog/volume_keys` MethodChannel. We drive both
// directions through the test binary messenger:
//  * Dart→native `setInterception(bool)` — captured via a mock method-call
//    handler on the channel (asserts the method name + the bool arg).
//  * native→Dart `onVolumeKey('up'|'down')` — pushed in via
//    `handlePlatformMessage` so the seam's `onVolumeKey` stream emits the mapped
//    `ReaderVolumeKey`.
//  * no-op when the channel is unavailable (no host handler) and off-Android.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/reader/volume_key_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(VolumeKeyChannel.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  /// Pushes a native→Dart `onVolumeKey` call onto the channel as the host would,
  /// invoking the seam's installed handler.
  Future<void> sendNativeVolumeKey(String arg) async {
    final data = const StandardMethodCodec()
        .encodeMethodCall(MethodCall('onVolumeKey', arg));
    await messenger.handlePlatformMessage(
      VolumeKeyChannel.channelName,
      data,
      (_) {},
    );
  }

  group('setInterception (Dart → native)', () {
    test(
        'sends setInterception(true) then setInterception(false) with the '
        'right method + arg', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      final seam = VolumeKeyChannel.test(channel);

      await seam.setInterception(true);
      await seam.setInterception(false);

      expect(calls, hasLength(2));
      expect(calls[0].method, 'setInterception');
      expect(calls[0].arguments, isTrue);
      expect(calls[1].method, 'setInterception');
      expect(calls[1].arguments, isFalse);

      await seam.dispose();
    });

    test(
        'a MissingPluginException (no host) is swallowed — setInterception '
        'never throws', () async {
      // No mock handler installed → invokeMethod raises MissingPluginException.
      final seam = VolumeKeyChannel.test(channel);

      await expectLater(seam.setInterception(true), completes);

      await seam.dispose();
    });

    test('off-Android: setInterception is a no-op (no channel call)', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      final seam = VolumeKeyChannel.test(channel, isAndroid: false);

      await seam.setInterception(true);

      expect(calls, isEmpty, reason: 'no native call off-Android');
      await seam.dispose();
    });
  });

  group('onVolumeKey (native → Dart)', () {
    test('an incoming onVolumeKey("up") emits ReaderVolumeKey.up', () async {
      final seam = VolumeKeyChannel.test(channel);
      final received = <ReaderVolumeKey>[];
      final sub = seam.onVolumeKey.listen(received.add);

      await sendNativeVolumeKey('up');
      await sendNativeVolumeKey('down');

      expect(received, [ReaderVolumeKey.up, ReaderVolumeKey.down]);

      await sub.cancel();
      await seam.dispose();
    });

    test('an unknown/garbage arg emits nothing (degrades silently)', () async {
      final seam = VolumeKeyChannel.test(channel);
      final received = <ReaderVolumeKey>[];
      final sub = seam.onVolumeKey.listen(received.add);

      await sendNativeVolumeKey('sideways');

      expect(received, isEmpty);

      await sub.cancel();
      await seam.dispose();
    });

    test(
        'off-Android: no native handler is installed, so the stream stays '
        'silent', () async {
      final seam = VolumeKeyChannel.test(channel, isAndroid: false);
      final received = <ReaderVolumeKey>[];
      final sub = seam.onVolumeKey.listen(received.add);

      // Even if a stray native message arrives, no handler was installed for it.
      await sendNativeVolumeKey('up');

      expect(received, isEmpty);

      await sub.cancel();
      await seam.dispose();
    });
  });
}
