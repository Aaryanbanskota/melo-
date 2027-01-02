package com.example.melo

import android.Manifest
import android.app.Activity
import android.app.PictureInPictureParams
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.PresetReverb
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val permChannelName = "com.example.melo/permissions"
    private val audioChannelName = "com.example.melo/background_audio"
    private val requestCodeMedia = 9001
    private val requestCodeLyrics = 9002
    private var pendingPermResult: MethodChannel.Result? = null
    private var pendingLyricsResult: MethodChannel.Result? = null
    private var audioChannel: MethodChannel? = null
    private var fallbackEq: Equalizer? = null
    private var fallbackBass: BassBoost? = null
    private var fallbackReverb: PresetReverb? = null
    private var screenshotObserver: ContentObserver? = null
    private var lastSharedScreenshotId: Long = -1L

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
                "setEqualizer" -> {
                    val preset = call.argument<String>("preset") ?: "Flat"
                    val bass = call.argument<Int>("bass") ?: 0
                    val reverb = call.argument<String>("reverb") ?: "None"
                    val bandGains = call.argument<List<Double>>("bandGains")
                    val svc = MeloPlaybackService.instance
                    if (svc != null) {
                        releaseFallbackEffects()
                        svc.applyEqualizer(preset, bass, reverb, bandGains)
                    } else {
                        applyFallbackEffects(preset, bass, reverb, bandGains)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.melo/system_ui")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "showVolumeBar" -> {
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        am.adjustStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            AudioManager.ADJUST_SAME,
                            AudioManager.FLAG_SHOW_UI
                        )
                        result.success(null)
                    }
                    "setVolume" -> {
                        val level = (call.argument<Double>("level") ?: 1.0).coerceIn(0.0, 1.0)
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                        am.setStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            (level * max).toInt().coerceIn(0, max),
                            0
                        )
                        result.success(null)
                    }
                    "setBrightness" -> {
                        val b = (call.argument<Double>("level") ?: -1.0).toFloat()
                        val lp = window.attributes
                        lp.screenBrightness = b
                        window.attributes = lp
                        result.success(null)
                    }
                    "enterPip" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            try {
                                enterPictureInPictureMode(
                                    PictureInPictureParams.Builder().build()
                                )
                            } catch (_: Exception) {}
                        }
                        result.success(null)
                    }
                    "inspectVideoTracks" -> {
                        val path = call.argument<String>("path") ?: ""
                        result.success(inspectTracks(path))
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        if (url.isNotEmpty()) {
                            try {
                                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                                startActivity(intent)
                            } catch (_: Exception) {}
                        }
                        result.success(null)
                    }
                    "getAudioOutput" -> {
                        result.success(detectAudioOutput())
                    }
                    "pickLyricsFile" -> {
                        if (pendingLyricsResult != null) {
                            result.success(null)
                        } else {
                            pendingLyricsResult = result
                            try {
                                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = "*/*"
                                    putExtra(
                                        Intent.EXTRA_MIME_TYPES,
                                        arrayOf("text/*", "application/octet-stream"),
                                    )
                                }
                                startActivityForResult(intent, requestCodeLyrics)
                            } catch (_: Exception) {
                                pendingLyricsResult?.success(null)
                                pendingLyricsResult = null
                            }
                        }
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

    private fun inspectTracks(path: String): Map<String, Any> {
        val audioTracks = mutableListOf<Map<String, Any>>()
        val subtitleTracks = mutableListOf<Map<String, Any>>()
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(path)
            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: ""
                val lang = if (fmt.containsKey(MediaFormat.KEY_LANGUAGE)) {
                    fmt.getString(MediaFormat.KEY_LANGUAGE) ?: "und"
                } else {
                    "und"
                }
                if (mime.startsWith("audio/")) {
                    audioTracks.add(mapOf("index" to i, "language" to lang, "mime" to mime))
                } else if (mime.startsWith("text/") || mime.contains("subtitle") || mime.contains("cea")) {
                    subtitleTracks.add(mapOf("index" to i, "language" to lang, "mime" to mime))
                }
            }
        } catch (_: Exception) {
        } finally {
            try { extractor.release() } catch (_: Exception) {}
        }
        return mapOf(
            "audioTracks" to audioTracks,
            "subtitleTracks" to subtitleTracks,
        )
    }

    private fun applyFallbackEffects(
        preset: String,
        bassStrength: Int,
        reverbPreset: String,
        bandGains: List<Double>?,
    ) {
        val hasCustomBands = bandGains?.any { kotlin.math.abs(it) > 0.1 } == true
        try {
            fallbackEq?.release()
            fallbackEq = Equalizer(100, 0).apply {
                val bands = numberOfBands.toInt()
                val range = bandLevelRange
                val minLvl = range[0].toInt()
                val maxLvl = range[1].toInt()
                val mid = (minLvl + maxLvl) / 2
                for (i in 0 until bands) {
                    val customDb = bandGains?.getOrNull(i)
                    val level = if (customDb != null && hasCustomBands) {
                        val norm = (customDb / 12.0).coerceIn(-1.0, 1.0)
                        if (norm >= 0) mid + ((maxLvl - mid) * norm).toInt()
                        else mid + ((mid - minLvl) * norm).toInt()
                    } else {
                        mid
                    }
                    setBandLevel(i.toShort(), level.coerceIn(minLvl, maxLvl).toShort())
                }
                enabled = preset != "Flat" || bassStrength > 0 || hasCustomBands
            }
        } catch (_: Exception) {}

        try {
            fallbackBass?.release()
            fallbackBass = BassBoost(100, 0).apply {
                if (strengthSupported) setStrength(bassStrength.coerceIn(0, 1000).toShort())
                enabled = bassStrength > 0
            }
        } catch (_: Exception) {}

        try {
            fallbackReverb?.release()
            val code = when (reverbPreset) {
                "Small Room" -> PresetReverb.PRESET_SMALLROOM
                "Medium Room" -> PresetReverb.PRESET_MEDIUMROOM
                "Large Hall" -> PresetReverb.PRESET_LARGEHALL
                "Plate" -> PresetReverb.PRESET_PLATE
                else -> PresetReverb.PRESET_NONE
            }
            fallbackReverb = PresetReverb(100, 0).apply {
                this.preset = code
                enabled = code != PresetReverb.PRESET_NONE
            }
        } catch (_: Exception) {}
    }

    private fun releaseFallbackEffects() {
        try { fallbackEq?.release() } catch (_: Exception) {}
        fallbackEq = null
        try { fallbackBass?.release() } catch (_: Exception) {}
        fallbackBass = null
        try { fallbackReverb?.release() } catch (_: Exception) {}
        fallbackReverb = null
    }

    override fun onResume() {
        super.onResume()
        registerScreenshotObserver()
    }

    override fun onPause() {
        unregisterScreenshotObserver()
        super.onPause()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == requestCodeLyrics) {
            val res = pendingLyricsResult
            pendingLyricsResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val uri = data.data!!
                Thread {
                    val content = try {
                        contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                    } catch (_: Exception) {
                        null
                    }
                    runOnUiThread { res?.success(content) }
                }.start()
            } else {
                res?.success(null)
            }
        }
    }

    private fun detectAudioOutput(): Map<String, String> {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            for (d in devices) {
                val type = d.type
                val name = d.productName?.toString()?.trim().orEmpty()
                if (type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                    type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                    type == 26 || // TYPE_BLE_HEADSET (API 31+)
                    type == 27    // TYPE_BLE_SPEAKER (API 31+)
                ) {
                    val label = if (name.isNotEmpty()) name else "Wireless Earbuds"
                    return mapOf("kind" to "airpods", "label" to label)
                }
            }
            for (d in devices) {
                val type = d.type
                val name = d.productName?.toString()?.trim().orEmpty()
                if (type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                    type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                    (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        type == AudioDeviceInfo.TYPE_USB_HEADSET)
                ) {
                    val label = if (name.isNotEmpty()) name else "Wired Earphones"
                    return mapOf("kind" to "earphones", "label" to label)
                }
            }
        } else {
            @Suppress("DEPRECATION")
            if (am.isBluetoothA2dpOn) {
                return mapOf("kind" to "airpods", "label" to "Wireless Earbuds")
            }
            @Suppress("DEPRECATION")
            if (am.isWiredHeadsetOn) {
                return mapOf("kind" to "earphones", "label" to "Wired Earphones")
            }
        }
        return mapOf("kind" to "speaker", "label" to "Speaker")
    }

    private fun registerScreenshotObserver() {
        if (screenshotObserver != null) return
        val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean, uri: Uri?) {
                super.onChange(selfChange, uri)
                checkLatestScreenshot()
            }
        }
        screenshotObserver = observer
        try {
            contentResolver.registerContentObserver(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                true,
                observer,
            )
        } catch (_: Exception) {}
    }

    private fun unregisterScreenshotObserver() {
        val obs = screenshotObserver ?: return
        screenshotObserver = null
        try {
            contentResolver.unregisterContentObserver(obs)
        } catch (_: Exception) {}
    }

    private fun checkLatestScreenshot() {
        Thread {
            try {
                val projection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    arrayOf(
                        MediaStore.Images.Media._ID,
                        MediaStore.Images.Media.DISPLAY_NAME,
                        MediaStore.Images.Media.RELATIVE_PATH,
                        MediaStore.Images.Media.DATE_ADDED,
                    )
                } else {
                    arrayOf(
                        MediaStore.Images.Media._ID,
                        MediaStore.Images.Media.DISPLAY_NAME,
                        MediaStore.Images.Media.DATA,
                        MediaStore.Images.Media.DATE_ADDED,
                    )
                }
                contentResolver.query(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    projection,
                    null,
                    null,
                    "${MediaStore.Images.Media.DATE_ADDED} DESC",
                )?.use { cursor ->
                    if (!cursor.moveToFirst()) return@use
                    val id = cursor.getLong(cursor.getColumnIndexOrThrow(MediaStore.Images.Media._ID))
                    if (id == lastSharedScreenshotId) return@use
                    val name = cursor.getString(
                        cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME),
                    ) ?: ""
                    val pathCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        MediaStore.Images.Media.RELATIVE_PATH
                    } else {
                        MediaStore.Images.Media.DATA
                    }
                    val path = cursor.getString(cursor.getColumnIndexOrThrow(pathCol)) ?: ""
                    val dateAdded = cursor.getLong(
                        cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_ADDED),
                    )
                    val nowSec = System.currentTimeMillis() / 1000L
                    val isScreenshot = name.contains("screenshot", ignoreCase = true) ||
                        path.contains("screenshot", ignoreCase = true)
                    if (isScreenshot && (nowSec - dateAdded) in -2..8) {
                        lastSharedScreenshotId = id
                        val contentUri = ContentUris.withAppendedId(
                            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                            id,
                        )
                        runOnUiThread {
                            try {
                                val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                    type = "image/*"
                                    putExtra(Intent.EXTRA_STREAM, contentUri)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                startActivity(Intent.createChooser(shareIntent, "Share screenshot"))
                            } catch (_: Exception) {}
                        }
                    }
                }
            } catch (_: Exception) {}
        }.start()
    }

    override fun onDestroy() {
        releaseFallbackEffects()
        super.onDestroy()
    }
}
