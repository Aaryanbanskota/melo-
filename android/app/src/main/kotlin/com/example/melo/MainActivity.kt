package com.example.melo

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val permChannelName = "com.example.melo/permissions"
    private val audioChannelName = "com.example.melo/background_audio"
    private val requestCodeMedia = 9001
    private var pendingPermResult: MethodChannel.Result? = null
    private var audioChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, permChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "requestMediaPermissions") {
                    requestMediaPermissions(result)
                } else {
                    result.notImplemented()
                }
            }

        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, audioChannelName)
        audioChannel = ch
        MeloPlaybackService.onEventCallback = { event, args ->
            runOnUiThread {
                ch.invokeMethod(event, args)
            }
        }

        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    val path = call.argument<String>("path") ?: ""
                    val title = call.argument<String>("title") ?: "Melo"
                    val artist = call.argument<String>("artist") ?: "Local Media"
                    val loop = call.argument<Boolean>("loop") ?: false
                    val intent = Intent(this, MeloPlaybackService::class.java).apply {
                        action = MeloPlaybackService.ACTION_PLAY
                        putExtra(MeloPlaybackService.EXTRA_PATH, path)
                        putExtra(MeloPlaybackService.EXTRA_TITLE, title)
                        putExtra(MeloPlaybackService.EXTRA_ARTIST, artist)
                        putExtra(MeloPlaybackService.EXTRA_LOOP, loop)
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(null)
                }
                "toggle" -> {
                    val svc = MeloPlaybackService.instance
                    if (svc != null) {
                        val intent = Intent(this, MeloPlaybackService::class.java)
                            .setAction(MeloPlaybackService.ACTION_TOGGLE)
                        startService(intent)
                    }
                    result.success(null)
                }
                "seek" -> {
                    val ms = call.argument<Int>("ms") ?: 0
                    MeloPlaybackService.instance?.seekTo(ms)
                    result.success(null)
                }
                "setSpeed" -> {
                    val speed = (call.argument<Double>("speed") ?: 1.0).toFloat()
                    MeloPlaybackService.instance?.setPlaybackSpeed(speed)
                    result.success(null)
                }
                "setLoop" -> {
                    val loop = call.argument<Boolean>("loop") ?: false
                    MeloPlaybackService.instance?.setLooping(loop)
                    result.success(null)
                }
                "position" -> {
                    val pos = MeloPlaybackService.instance?.currentPositionMs() ?: 0
                    val dur = MeloPlaybackService.instance?.durationMs() ?: 0
                    result.success(mapOf("positionMs" to pos, "durationMs" to dur))
                }
                "stop" -> {
                    MeloPlaybackService.instance?.stopPlayback()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun requiredPermissions(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            arrayOf(
                Manifest.permission.READ_MEDIA_AUDIO,
                Manifest.permission.READ_MEDIA_VIDEO,
                Manifest.permission.READ_MEDIA_IMAGES,
                Manifest.permission.POST_NOTIFICATIONS,
            )
        } else {
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
    }

    private fun requestMediaPermissions(result: MethodChannel.Result) {
        val perms = requiredPermissions()
        val missing = perms.filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
            result.success(true)
            return
        }
        if (pendingPermResult != null) {
            result.success(false)
            return
        }
        pendingPermResult = result
        ActivityCompat.requestPermissions(this, missing.toTypedArray(), requestCodeMedia)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == requestCodeMedia) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermResult?.success(granted)
            pendingPermResult = null
        }
    }
}
