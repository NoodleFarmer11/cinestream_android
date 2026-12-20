package io.qzz.kawaihost.cinestream

import android.content.Context
import android.media.AudioManager
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "io.qzz.kawaihost.cinestream/device_controls"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getBrightness" -> {
                        try {
                            val current = window.attributes.screenBrightness
                            val value = if (current >= 0f) {
                                current.toDouble()
                            } else {
                                Settings.System.getInt(
                                    contentResolver,
                                    Settings.System.SCREEN_BRIGHTNESS,
                                    128
                                ).toDouble() / 255.0
                            }
                            result.success(value.coerceIn(0.01, 1.0))
                        } catch (e: Exception) {
                            result.success(0.5)
                        }
                    }

                    "setBrightness" -> {
                        try {
                            val value = (call.argument<Double>("value") ?: 0.5).coerceIn(0.01, 1.0)
                            val lp = window.attributes
                            lp.screenBrightness = value.toFloat()
                            window.attributes = lp
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    "resetBrightness" -> {
                        try {
                            val lp = window.attributes
                            lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                            window.attributes = lp
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    "getVolume" -> {
                        try {
                            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                            val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                            val cur = am.getStreamVolume(AudioManager.STREAM_MUSIC)
                            result.success(cur.toDouble() / max.toDouble())
                        } catch (e: Exception) {
                            result.success(0.5)
                        }
                    }

                    "setVolume" -> {
                        try {
                            val value = (call.argument<Double>("value") ?: 0.5).coerceIn(0.0, 1.0)
                            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                            val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                            val target = (value * max).toInt().coerceIn(0, max)
                            am.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
