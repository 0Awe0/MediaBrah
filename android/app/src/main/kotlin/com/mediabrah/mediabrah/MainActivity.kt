package com.mediabrah.mediabrah

import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.ActivityInfo
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.util.Rational
import android.view.WindowManager
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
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
    private var shareChannel: MethodChannel? = null
    private var orientationBeforeVideo: Int? = null

    companion object {
        // Retain shares across activity recreation until Dart consumes them.
        private val pendingShares = mutableListOf<String>()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        receiveShare(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receiveShare(intent)
    }

    private fun receiveShare(intent: Intent?) {
        if (intent?.action != Intent.ACTION_SEND || intent.type != "text/plain") return
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.trim()
        intent.removeExtra(Intent.EXTRA_TEXT)
        if (text.isNullOrEmpty()) return
        pendingShares.add(text)
        shareChannel?.invokeMethod("sharesAvailable", null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        shareChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "mediabrah/share"
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "takeSharedTexts") {
                    val texts = pendingShares.toList()
                    pendingShares.clear()
                    result.success(texts)
                } else {
                    result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "prepareDownloader" -> {
                        val context = applicationContext
                        Thread {
                            val prepared = runCatching { AndroidDownloader.prepare(context) }
                            runOnUiThread {
                                prepared.fold(
                                    onSuccess = { result.success(it) },
                                    onFailure = { result.error("downloader_init", it.message, null) },
                                )
                            }
                        }.start()
                    }

                    "readMp3Cover" -> {
                        val path = call.arguments as? String
                        if (path.isNullOrBlank()) {
                            result.success(null)
                        } else {
                            Thread {
                                val picture = runCatching {
                                    val retriever = MediaMetadataRetriever()
                                    try {
                                        retriever.setDataSource(path)
                                        retriever.embeddedPicture?.takeIf { it.size <= 8 * 1024 * 1024 }
                                    } finally {
                                        retriever.release()
                                    }
                                }.getOrNull()
                                runOnUiThread { result.success(picture) }
                            }.start()
                        }
                    }

                    "removableStorageDirectories" -> {
                        val directories = getExternalFilesDirs(null).filterNotNull().filter {
                            Environment.isExternalStorageRemovable(it) &&
                                Environment.getExternalStorageState(it) == Environment.MEDIA_MOUNTED
                        }
                        result.success(directories.map { it.absolutePath })
                    }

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

                    "setFullscreen" -> {
                        val controller = WindowCompat.getInsetsController(window, window.decorView)
                        val bars = WindowInsetsCompat.Type.systemBars()
                        if (call.argument<Boolean>("enabled") == true) {
                            if (orientationBeforeVideo == null) {
                                orientationBeforeVideo = requestedOrientation
                            }
                            requestedOrientation = if (call.argument<Boolean>("landscape") == true) {
                                ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                            } else {
                                ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT
                            }
                            controller.systemBarsBehavior =
                                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                            controller.hide(bars)
                        } else {
                            orientationBeforeVideo?.let { requestedOrientation = it }
                            orientationBeforeVideo = null
                            controller.show(bars)
                            controller.systemBarsBehavior =
                                WindowInsetsControllerCompat.BEHAVIOR_DEFAULT
                        }
                        result.success(null)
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
