package com.mediabrah.mediabrah

import android.app.PictureInPictureParams
import android.os.Build
import android.util.Rational
import android.view.WindowManager
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Extends [AudioServiceFragmentActivity] so the activity runs on the same
/// cached Flutter engine as the background audio service. Without this the
/// audio service refuses the connection and playback stops when the app is
/// backgrounded.
///
/// It still extends FlutterFragmentActivity under the hood, which biometric
/// authentication requires.
class MainActivity : AudioServiceFragmentActivity() {
    private val channelName = "mediabrah/native"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enterPip" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            try {
                                enterPictureInPictureMode(
                                    PictureInPictureParams.Builder()
                                        .setAspectRatio(Rational(16, 9))
                                        .build()
                                )
                                result.success(true)
                            } catch (error: Exception) {
                                result.error("pip_failed", error.message, null)
                            }
                        } else {
                            result.success(false)
                        }
                    }

                    "setBrightness" -> {
                        val args = call.arguments as? Map<String, Any?> ?: emptyMap()
                        val value = (args["value"] as? Double) ?: -1.0
                        runOnUiThread {
                            val params = window.attributes
                            params.screenBrightness =
                                if (value < 0) {
                                    WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                                } else {
                                    value.toFloat().coerceIn(0.01f, 1f)
                                }
                            window.attributes = params
                        }
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
