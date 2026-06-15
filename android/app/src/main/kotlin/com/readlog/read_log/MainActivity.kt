package com.readlog.read_log

import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The Android host (P1 / AC-P1 — the documented TODO-A3 fallback).
 *
 * The pure-Dart `HardwareKeyboard` handler can read volume keys but cannot
 * suppress the system volume HUD on a real device. This activity intercepts the
 * volume rocker at the native level: while [volumeInterceptionEnabled] is on
 * (the reader turns it on/off through the `readlog/volume_keys` channel), a
 * volume up/down `ACTION_DOWN` is forwarded to Dart (`onVolumeKey` "up"/"down")
 * and **consumed** (`return true`) so the OS never changes the volume or flashes
 * the HUD; the matching `ACTION_UP` is consumed too (no beep/flash on release).
 *
 * Interception is **state-gated** and defaults OFF, so volume works normally
 * everywhere outside the reader (and when the reader's master switch is off). The
 * existing intent-filters / launch config in the manifest are untouched.
 */
class MainActivity : FlutterActivity() {
    /** The channel name shared with the Dart `VolumeKeyChannel` seam. */
    private val channelName = "readlog/volume_keys"

    /** State-gated by the reader via `setInterception(bool)`; default off. */
    private var volumeInterceptionEnabled = false

    private var methodChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName,
        )
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setInterception" -> {
                    volumeInterceptionEnabled = (call.arguments as? Boolean) ?: false
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        methodChannel = channel
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (volumeInterceptionEnabled) {
            val keyCode = event.keyCode
            val isVolumeKey =
                keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
                    keyCode == KeyEvent.KEYCODE_VOLUME_DOWN
            if (isVolumeKey) {
                if (event.action == KeyEvent.ACTION_DOWN) {
                    val direction =
                        if (keyCode == KeyEvent.KEYCODE_VOLUME_UP) "up" else "down"
                    methodChannel?.invokeMethod("onVolumeKey", direction)
                }
                // Consume BOTH down and up while intercepting, so the system
                // never changes the volume nor flashes/beeps on release.
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }
}
