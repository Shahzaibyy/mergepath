package io.github.shahzaibyy.kingtile

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter UI and a tiny vibration channel. Flutter's built-in
 * HapticFeedback depends on the system "touch feedback" setting and is barely
 * felt on many budget phones, so gameplay buzzes go through Vibrator
 * directly with explicit amplitudes.
 */
class MainActivity : FlutterActivity() {
    private val vibrator: Vibrator? by lazy {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)
                ?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "merge_path/haptics")
            .setMethodCallHandler { call, result ->
                val v = vibrator
                if (v == null || !v.hasVibrator()) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                try {
                    when (call.method) {
                        "effect" -> predefined(v, call.argument<String>("id") ?: "click")
                        "oneShot" -> {
                            val ms = (call.argument<Int>("ms") ?: 20).toLong()
                            val amp = amplitude(v, call.argument<Int>("amp") ?: 128)
                            v.vibrate(VibrationEffect.createOneShot(ms, amp))
                        }
                        "waveform" -> {
                            val timings = call.argument<List<Int>>("timings")!!
                                .map { it.toLong() }.toLongArray()
                            val amps = call.argument<List<Int>>("amps")!!
                                .map { if (it == 0) 0 else amplitude(v, it) }.toIntArray()
                            v.vibrate(VibrationEffect.createWaveform(timings, amps, -1))
                        }
                        else -> {
                            result.notImplemented()
                            return@setMethodCallHandler
                        }
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            }
    }

    private fun amplitude(v: Vibrator, amp: Int): Int =
        if (v.hasAmplitudeControl()) amp.coerceIn(1, 255) else VibrationEffect.DEFAULT_AMPLITUDE

    private fun predefined(v: Vibrator, id: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val effect = when (id) {
                "tick" -> VibrationEffect.EFFECT_TICK
                "heavy" -> VibrationEffect.EFFECT_HEAVY_CLICK
                "double" -> VibrationEffect.EFFECT_DOUBLE_CLICK
                else -> VibrationEffect.EFFECT_CLICK
            }
            v.vibrate(VibrationEffect.createPredefined(effect))
        } else {
            val (ms, amp) = when (id) {
                "tick" -> 8L to 60
                "heavy" -> 30L to 220
                "double" -> 20L to 160
                else -> 14L to 120
            }
            v.vibrate(VibrationEffect.createOneShot(ms, amplitude(v, amp)))
        }
    }
}
