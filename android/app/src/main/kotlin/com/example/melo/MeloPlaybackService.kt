package com.example.melo

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.MediaPlayer
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.PresetReverb
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager

class MeloPlaybackService : Service(), AudioManager.OnAudioFocusChangeListener {
    companion object {
        const val CHANNEL_ID = "melo_playback_channel"
        const val NOTIF_ID = 4101
        const val ACTION_PLAY = "com.example.melo.ACTION_PLAY"
        const val ACTION_TOGGLE = "com.example.melo.ACTION_TOGGLE"
        const val ACTION_NEXT = "com.example.melo.ACTION_NEXT"
        const val ACTION_PREV = "com.example.melo.ACTION_PREV"
        const val ACTION_STOP = "com.example.melo.ACTION_STOP"
        const val ACTION_SEEK = "com.example.melo.ACTION_SEEK"

        const val EXTRA_PATH = "path"
        const val EXTRA_TITLE = "title"
        const val EXTRA_ARTIST = "artist"
        const val EXTRA_SEEK_MS = "seek_ms"
        const val EXTRA_LOOP = "loop"

        var onEventCallback: ((String, Map<String, Any>) -> Unit)? = null
        var instance: MeloPlaybackService? = null
    }

    private var mediaPlayer: MediaPlayer? = null
    private var equalizer: Equalizer? = null
    private var bassBoost: BassBoost? = null
    private var presetReverb: PresetReverb? = null
    private var currentEqPreset: String = "Flat"
    private var currentBassStrength: Int = 0
    private var currentReverbPreset: String = "None"
    private var customBandGains: DoubleArray? = null
    private var mediaSession: MediaSession? = null
    private lateinit var audioManager: AudioManager
    private var focusRequest: AudioFocusRequest? = null
    private val handler = Handler(Looper.getMainLooper())
    private var pausedByTransientFocus = false
    private var isLoopingOne = false
    private var defaultArtBitmap: Bitmap? = null

    private val tickRunnable = object : Runnable {
        override fun run() {
            if (mediaPlayer?.isPlaying == true) {
                updateNotificationAndSession(true)
                handler.postDelayed(this, 1000)
            }
        }
    }

    private var currentPath: String? = null
    private var currentTitle: String = "Melo"
    private var currentArtist: String = "Local Media"
    private var lastPositionMs: Int = 0

    override fun onCreate() {
        super.onCreate()
        instance = this
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        defaultArtBitmap = BitmapFactory.decodeResource(resources, R.mipmap.ic_launcher)
        createNotificationChannel()

        mediaSession = MediaSession(this, "MeloMediaSession").apply {
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() { resumePlayback() }
                override fun onPause() { pausePlayback() }
                override fun onSkipToNext() {
                    onEventCallback?.invoke("next", emptyMap())
                }
                override fun onSkipToPrevious() {
                    onEventCallback?.invoke("previous", emptyMap())
                }
                override fun onStop() { stopPlayback() }
                override fun onSeekTo(pos: Long) { seekTo(pos.toInt()) }
            })
            isActive = true
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_PLAY -> {
                val path = intent.getStringExtra(EXTRA_PATH) ?: return START_NOT_STICKY
                currentTitle = intent.getStringExtra(EXTRA_TITLE) ?: "Melo"
                currentArtist = intent.getStringExtra(EXTRA_ARTIST) ?: "Local Media"
                isLoopingOne = intent.getBooleanExtra(EXTRA_LOOP, isLoopingOne)
                startTrack(path)
            }
            ACTION_TOGGLE -> {
                if (mediaPlayer?.isPlaying == true) pausePlayback() else resumePlayback()
            }
            ACTION_NEXT -> onEventCallback?.invoke("next", emptyMap())
            ACTION_PREV -> onEventCallback?.invoke("previous", emptyMap())
            ACTION_STOP -> stopPlayback()
            ACTION_SEEK -> {
                val ms = intent.getIntExtra(EXTRA_SEEK_MS, 0)
                seekTo(ms)
            }
        }
        return START_STICKY
    }

    private fun requestAudioFocus(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .setOnAudioFocusChangeListener(this)
                .build()
            focusRequest = req
            audioManager.requestAudioFocus(req) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        } else {
            @Suppress("DEPRECATION")
            audioManager.requestAudioFocus(
                this,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN
            ) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        }
    }

    override fun onAudioFocusChange(focusChange: Int) {
        when (focusChange) {
            AudioManager.AUDIOFOCUS_LOSS -> {
                pausedByTransientFocus = false
                if (mediaPlayer?.isPlaying == true) {
                    pausePlayback()
                }
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                if (mediaPlayer?.isPlaying == true) {
                    pausedByTransientFocus = true
                    pausePlayback()
                }
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                mediaPlayer?.setVolume(0.25f, 0.25f)
            }
            AudioManager.AUDIOFOCUS_GAIN -> {
                mediaPlayer?.setVolume(1.0f, 1.0f)
                if (pausedByTransientFocus) {
                    pausedByTransientFocus = false
                    resumePlayback()
                }
            }
        }
    }

    private fun abandonFocus() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
        } else {
            @Suppress("DEPRECATION")
            audioManager.abandonAudioFocus(this)
        }
    }

    private fun startTrack(path: String) {
        if (!requestAudioFocus()) return
        currentPath = path
        lastPositionMs = 0
        try {
            val oldMp = mediaPlayer
            mediaPlayer = null
            if (oldMp != null) {
                Thread {
                    try { oldMp.release() } catch (_: Exception) {}
                }.start()
            }
            mediaPlayer = MediaPlayer().apply {
                setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                isLooping = isLoopingOne
                setDataSource(path)
                setOnErrorListener { _, _, _ ->
                    onEventCallback?.invoke("error", emptyMap())
                    true
                }
                setOnPreparedListener { mp ->
                    if (lastPositionMs > 0) {
                        mp.seekTo(lastPositionMs)
                    }
                    mp.setVolume(0.5f, 0.5f)
                    mp.start()
                    fadeInVolume(mp)
                    handler.postDelayed({
                        if (mediaPlayer === mp) attachAudioEffects(mp.audioSessionId)
                    }, 120)
                    mediaSession?.setMetadata(
                        MediaMetadata.Builder()
                            .putString(MediaMetadata.METADATA_KEY_TITLE, currentTitle)
                            .putString(MediaMetadata.METADATA_KEY_ARTIST, currentArtist)
                            .putLong(MediaMetadata.METADATA_KEY_DURATION, mp.duration.toLong())
                            .putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, defaultArtBitmap)
                            .build()
                    )
                    handler.removeCallbacks(tickRunnable)
                    handler.postDelayed(tickRunnable, 1000)
                    updateNotificationAndSession(true)
                    onEventCallback?.invoke(
                        "state",
                        mapOf("playing" to true, "durationMs" to mp.duration)
                    )
                }
                setOnCompletionListener {
                    if (!isLoopingOne) {
                        onEventCallback?.invoke("completed", emptyMap())
                    }
                }
                prepareAsync()
            }
        } catch (_: Exception) {
            onEventCallback?.invoke("error", emptyMap())
        }
    }

    fun setLooping(loop: Boolean) {
        isLoopingOne = loop
        try {
            mediaPlayer?.isLooping = loop
        } catch (_: Exception) {}
    }

    private fun fadeInVolume(mp: MediaPlayer) {
        val steps = 3
        for (i in 1..steps) {
            handler.postDelayed({
                try {
                    if (mediaPlayer === mp && mp.isPlaying) {
                        val v = 0.5f + (0.5f * i / steps)
                        mp.setVolume(v, v)
                    }
                } catch (_: Exception) {}
            }, (i * 25).toLong())
        }
    }

    fun pausePlayback() {
        handler.removeCallbacks(tickRunnable)
        mediaPlayer?.let {
            if (it.isPlaying) {
                it.pause()
                updateNotificationAndSession(false)
                onEventCallback?.invoke("state", mapOf("playing" to false))
            }
        }
    }

    fun resumePlayback() {
        if (!requestAudioFocus()) return
        val mp = mediaPlayer
        if (mp == null) {
            currentPath?.let { startTrack(it) }
            return
        }
        if (!mp.isPlaying) {
            if (lastPositionMs > 0 && kotlin.math.abs(mp.currentPosition - lastPositionMs) > 500) {
                mp.seekTo(lastPositionMs)
            }
            mp.setVolume(0.5f, 0.5f)
            mp.start()
            fadeInVolume(mp)
            handler.removeCallbacks(tickRunnable)
            handler.postDelayed(tickRunnable, 1000)
            updateNotificationAndSession(true)
            onEventCallback?.invoke("state", mapOf("playing" to true))
        }
    }

    fun seekTo(ms: Int) {
        lastPositionMs = ms
        mediaPlayer?.seekTo(ms)
        updateNotificationAndSession(mediaPlayer?.isPlaying == true)
    }

    fun setPlaybackSpeed(speed: Float) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            mediaPlayer?.let { mp ->
                try {
                    mp.playbackParams = mp.playbackParams.setSpeed(speed)
                } catch (_: Exception) {}
            }
        }
    }

    fun currentPositionMs(): Int = mediaPlayer?.currentPosition ?: 0
    fun durationMs(): Int = mediaPlayer?.duration ?: 0

    fun applyEqualizer(
        preset: String,
        bassStrength: Int,
        reverbPreset: String = "None",
        bandGains: List<Double>? = null,
    ) {
        currentEqPreset = preset
        currentBassStrength = bassStrength.coerceIn(0, 1000)
        currentReverbPreset = reverbPreset
        customBandGains = bandGains?.toDoubleArray()
        val mp = mediaPlayer ?: return
        attachAudioEffects(mp.audioSessionId)
    }

    private fun attachAudioEffects(sessionId: Int) {
        val hasCustomBands = customBandGains?.any { kotlin.math.abs(it) > 0.1 } == true
        try {
            equalizer?.release()
            equalizer = Equalizer(100, sessionId).apply {
                val bands = numberOfBands.toInt()
                val range = bandLevelRange
                val minLvl = range[0].toInt()
                val maxLvl = range[1].toInt()
                val mid = (minLvl + maxLvl) / 2
                val strongBoost = ((maxLvl - mid) * 0.92).toInt()
                val boost = ((maxLvl - mid) * 0.70).toInt()
                val cut = ((mid - minLvl) * 0.45).toInt()

                for (i in 0 until bands) {
                    val customDb = customBandGains?.getOrNull(i)
                    val level = if (customDb != null && hasCustomBands) {
                        val norm = (customDb / 12.0).coerceIn(-1.0, 1.0)
                        if (norm >= 0) {
                            mid + ((maxLvl - mid) * norm).toInt()
                        } else {
                            mid + ((mid - minLvl) * norm).toInt()
                        }
                    } else {
                        when (currentEqPreset) {
                            "Bass Boost" -> if (i == 0) mid + strongBoost else if (i == 1) mid + boost else mid - (cut / 2)
                            "Vocal" -> if (i in 1..2) mid + boost else mid - cut
                            "Rock" -> if (i == 0 || i == bands - 1) mid + strongBoost else mid - (cut / 2)
                            "Pop" -> if (i == 1 || i == bands - 2) mid + boost else mid
                            "Electronic" -> if (i == 0 || i == bands - 1) mid + strongBoost else if (i == 2) mid + (boost / 2) else mid
                            "Cinema" -> if (i == 0) mid + boost else if (i == 2) mid + boost else mid
                            else -> mid
                        }
                    }
                    setBandLevel(i.toShort(), level.coerceIn(minLvl, maxLvl).toShort())
                }
                if (currentBassStrength > 0 && bands > 0) {
                    val extra = ((maxLvl - mid) * (currentBassStrength / 1000.0)).toInt()
                    val cur0 = getBandLevel(0).toInt()
                    setBandLevel(0.toShort(), (cur0 + extra).coerceIn(minLvl, maxLvl).toShort())
                    if (bands > 1) {
                        val cur1 = getBandLevel(1.toShort()).toInt()
                        setBandLevel(1.toShort(), (cur1 + (extra * 0.6).toInt()).coerceIn(minLvl, maxLvl).toShort())
                    }
                }
                enabled = currentEqPreset != "Flat" || currentBassStrength > 0 || hasCustomBands
            }
        } catch (_: Exception) {}

        try {
            bassBoost?.release()
            bassBoost = BassBoost(100, sessionId).apply {
                if (strengthSupported) {
                    setStrength(currentBassStrength.toShort())
                }
                enabled = currentBassStrength > 0
            }
        } catch (_: Exception) {}

        try {
            presetReverb?.release()
            val reverbCode = when (currentReverbPreset) {
                "Small Room" -> PresetReverb.PRESET_SMALLROOM
                "Medium Room" -> PresetReverb.PRESET_MEDIUMROOM
                "Large Hall" -> PresetReverb.PRESET_LARGEHALL
                "Plate" -> PresetReverb.PRESET_PLATE
                else -> PresetReverb.PRESET_NONE
            }
            presetReverb = PresetReverb(100, sessionId).apply {
                preset = reverbCode
                enabled = reverbCode != PresetReverb.PRESET_NONE
            }
        } catch (_: Exception) {}
    }

    fun stopPlayback() {
        handler.removeCallbacks(tickRunnable)
        pausedByTransientFocus = false
        abandonFocus()
        try { equalizer?.release() } catch (_: Exception) {}
        equalizer = null
        try { bassBoost?.release() } catch (_: Exception) {}
        bassBoost = null
        try { presetReverb?.release() } catch (_: Exception) {}
        presetReverb = null
        mediaPlayer?.stop()
        mediaPlayer?.release()
        mediaPlayer = null
        mediaSession?.setPlaybackState(
            PlaybackState.Builder()
                .setState(PlaybackState.STATE_STOPPED, 0, 1f)
                .build()
        )
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        onEventCallback?.invoke("stopped", emptyMap())
    }

    private fun updateNotificationAndSession(isPlaying: Boolean) {
        val pos = (mediaPlayer?.currentPosition ?: 0).toLong()
        val stateCode = if (isPlaying) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED
        mediaSession?.setPlaybackState(
            PlaybackState.Builder()
                .setActions(
                    PlaybackState.ACTION_PLAY or
                        PlaybackState.ACTION_PAUSE or
                        PlaybackState.ACTION_SKIP_TO_NEXT or
                        PlaybackState.ACTION_SKIP_TO_PREVIOUS or
                        PlaybackState.ACTION_SEEK_TO or
                        PlaybackState.ACTION_STOP
                )
                .setState(stateCode, pos, 1f)
                .build()
        )

        val openAppIntent = packageManager.getLaunchIntentForPackage(packageName)
        val contentPi = PendingIntent.getActivity(
            this,
            0,
            openAppIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        fun actionPi(action: String, code: Int): PendingIntent {
            val i = Intent(this, MeloPlaybackService::class.java).setAction(action)
            return PendingIntent.getService(
                this,
                code,
                i,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
        }

        val durMs = mediaPlayer?.duration ?: 0
        val remMs = (durMs - pos).coerceAtLeast(0)
        val remSec = (remMs / 1000).toInt()
        val remStr = String.format("%02d:%02d left", remSec / 60, remSec % 60)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val notif = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(currentTitle)
            .setContentText("$currentArtist • $remStr")
            .setContentIntent(contentPi)
            .setOngoing(isPlaying)
            .addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_media_previous,
                    "Previous",
                    actionPi(ACTION_PREV, 1)
                ).build()
            )
            .addAction(
                Notification.Action.Builder(
                    if (isPlaying) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                    if (isPlaying) "Pause" else "Play",
                    actionPi(ACTION_TOGGLE, 2)
                ).build()
            )
            .addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_media_next,
                    "Next",
                    actionPi(ACTION_NEXT, 3)
                ).build()
            )
            .addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_menu_close_clear_cancel,
                    "Stop",
                    actionPi(ACTION_STOP, 4)
                ).build()
            )
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(mediaSession?.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2)
            )
            .build()

        startForeground(NOTIF_ID, notif)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "Melo Background Playback",
                NotificationManager.IMPORTANCE_LOW
            )
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(ch)
        }
    }

    override fun onDestroy() {
        handler.removeCallbacks(tickRunnable)
        abandonFocus()
        instance = null
        mediaPlayer?.release()
        mediaPlayer = null
        mediaSession?.release()
        mediaSession = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
