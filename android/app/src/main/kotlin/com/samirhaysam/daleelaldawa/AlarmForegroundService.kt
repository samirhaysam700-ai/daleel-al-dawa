package com.samirhaysam.daleelaldawa

import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

class AlarmForegroundService : Service() {

    data class ActiveAlarm(
        val doseKey: String,
        val medName: String,
        val medDose: String,
        val scheduledTime: String,
        val phase: Int,
    )

    companion object {
        @Volatile
        private var activeInstance: AlarmForegroundService? = null

        @Volatile
        var currentDoseKey: String? = null
            private set

        @Volatile
        var currentPhase: Int = 0
            private set

        fun isRunning(): Boolean = activeInstance != null

        fun stopDoseIfActive(doseKey: String) {
            val svc = activeInstance ?: return
            svc.mainHandler.post { svc.removeDoseAndAdvance(doseKey) }
        }

        fun stopMultipleDoses(doseKeys: Collection<String>) {
            if (doseKeys.isEmpty()) return
            val svc = activeInstance ?: return
            svc.mainHandler.post {
                for (k in doseKeys) {
                    svc.alarmQueue.remove(k)
                }
                if (svc.alarmQueue.isEmpty()) {
                    svc.stopAllAndShutdown()
                } else {
                    svc.presentFrontAlarm()
                }
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val alarmQueue = LinkedHashMap<String, ActiveAlarm>()

    private var mediaPlayer: MediaPlayer? = null
    private var toneGenerator: ToneGenerator? = null
    private var toneRunnable: Runnable? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var audioManager: AudioManager? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var isSoundPlaying = false
    private var playingDoseKey: String? = null

    override fun onCreate() {
        super.onCreate()
        activeInstance = this
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
            vm.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            stopAllAndShutdown()
            return START_NOT_STICKY
        }

        when (intent.action) {
            JoraaConstants.ACTION_START_RING -> {
                val doseKey = intent.getStringExtra(JoraaConstants.EXTRA_DOSE_KEY) ?: run {
                    if (alarmQueue.isEmpty()) stopAllAndShutdown()
                    return START_NOT_STICKY
                }
                val medName = intent.getStringExtra(JoraaConstants.EXTRA_MED_NAME) ?: "علاج"
                val medDose = intent.getStringExtra(JoraaConstants.EXTRA_MED_DOSE) ?: ""
                val scheduledTime = intent.getStringExtra(JoraaConstants.EXTRA_SCHEDULED_TIME) ?: "00:00"
                val phase = intent.getIntExtra(JoraaConstants.EXTRA_PHASE, 0)

                val item = ActiveAlarm(doseKey, medName, medDose, scheduledTime, phase)
                alarmQueue[doseKey] = item

                promoteToForeground(item)
                presentFrontAlarm()
            }

            JoraaConstants.ACTION_STOP_IF_MATCH -> {
                val doseKey = intent.getStringExtra(JoraaConstants.EXTRA_DOSE_KEY)
                if (doseKey != null) {
                    removeDoseAndAdvance(doseKey)
                }
            }
        }

        return START_NOT_STICKY
    }

    private fun promoteToForeground(item: ActiveAlarm) {
        val notification = AlarmScheduler.buildRingingNotification(
            context = this,
            doseKey = item.doseKey,
            medName = item.medName,
            medDose = item.medDose,
            scheduledTime = item.scheduledTime,
            phase = item.phase,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                JoraaConstants.FOREGROUND_SERVICE_NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            )
        } else {
            startForeground(JoraaConstants.FOREGROUND_SERVICE_NOTIFICATION_ID, notification)
        }
    }

    private fun presentFrontAlarm() {
        val front = alarmQueue.values.firstOrNull() ?: run {
            stopAllAndShutdown()
            return
        }
        currentDoseKey = front.doseKey
        currentPhase = front.phase

        val notification = AlarmScheduler.buildRingingNotification(
            context = this,
            doseKey = front.doseKey,
            medName = front.medName,
            medDose = front.medDose,
            scheduledTime = front.scheduledTime,
            phase = front.phase,
        )
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        try {
            nm.notify(JoraaConstants.FOREGROUND_SERVICE_NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
        }

        acquireWakeLock()
        startAlarmSoundAndVibration(front.doseKey)

        try {
            val activityIntent = Intent(this, AlarmActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_NO_USER_ACTION
                data = Uri.parse("daleel://alarm/${Uri.encode(front.doseKey)}/${front.phase}")
                putExtra(JoraaConstants.EXTRA_DOSE_KEY, front.doseKey)
                putExtra(JoraaConstants.EXTRA_MED_NAME, front.medName)
                putExtra(JoraaConstants.EXTRA_MED_DOSE, front.medDose)
                putExtra(JoraaConstants.EXTRA_SCHEDULED_TIME, front.scheduledTime)
                putExtra(JoraaConstants.EXTRA_PHASE, front.phase)
            }
            startActivity(activityIntent)
        } catch (_: Exception) {
        }

        AlarmScheduler.notifyStateChanged(this, front.doseKey, "ringing")
    }

    private fun removeDoseAndAdvance(doseKey: String) {
        alarmQueue.remove(doseKey)
        if (alarmQueue.isEmpty()) {
            stopAllAndShutdown()
        } else {
            presentFrontAlarm()
        }
    }

    private fun acquireWakeLock() {
        try {
            if (wakeLock?.isHeld == true) return
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "daleel:alarm_wakelock"
            ).apply {
                setReferenceCounted(false)
                acquire(30L * 60L * 1000L)
            }
        } catch (_: Exception) {
        }
    }

    private fun releaseWakeLock() {
        try {
            wakeLock?.let {
                if (it.isHeld) it.release()
            }
        } catch (_: Exception) {
        }
        wakeLock = null
    }

    private fun requestAudioFocus() {
        try {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
                .setAudioAttributes(attrs)
                .setAcceptsDelayedFocusGain(false)
                .setOnAudioFocusChangeListener { }
                .build()
            audioFocusRequest = req
            audioManager?.requestAudioFocus(req)
        } catch (_: Exception) {
        }
    }

    private fun abandonAudioFocus() {
        try {
            audioFocusRequest?.let { audioManager?.abandonAudioFocusRequest(it) }
        } catch (_: Exception) {
        }
        audioFocusRequest = null
    }

    private fun startAlarmSoundAndVibration(doseKey: String) {
        if (isSoundPlaying && playingDoseKey == doseKey) return
        if (isSoundPlaying) {
            stopSoundAndVibration()
        }
        isSoundPlaying = true
        playingDoseKey = doseKey

        requestAudioFocus()
        startLoopingAudio(doseKey)
        startLoopingVibration()
    }

    private fun startLoopingAudio(doseKey: String) {
        val candidates = AlarmSoundPrefs.resolveCandidatesForDose(this, doseKey)

        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        for (uri in candidates) {
            try {
                val mp = MediaPlayer().apply {
                    setAudioAttributes(attrs)
                    setDataSource(this@AlarmForegroundService, uri)
                    isLooping = true
                    setVolume(1.0f, 1.0f)
                    prepare()
                    start()
                }
                mediaPlayer = mp
                return
            } catch (_: Exception) {
            }
        }

        try {
            toneGenerator = ToneGenerator(AudioManager.STREAM_ALARM, 100)
            val runnable = object : Runnable {
                override fun run() {
                    if (!isSoundPlaying) return
                    try {
                        toneGenerator?.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 600)
                    } catch (_: Exception) {
                    }
                    mainHandler.postDelayed(this, 1000L)
                }
            }
            toneRunnable = runnable
            mainHandler.post(runnable)
        } catch (_: Exception) {
        }
    }

    private fun startLoopingVibration() {
        if (!AlarmSoundPrefs.isVibrationEnabled(this)) return
        try {
            val pattern = longArrayOf(0, 750, 350, 750, 350)
            val effect = VibrationEffect.createWaveform(pattern, 0)
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            @Suppress("DEPRECATION")
            vibrator?.vibrate(effect, attrs)
        } catch (_: Exception) {
        }
    }

    private fun stopSoundAndVibration() {
        isSoundPlaying = false
        playingDoseKey = null

        toneRunnable?.let { mainHandler.removeCallbacks(it) }
        toneRunnable = null

        try {
            toneGenerator?.stopTone()
            toneGenerator?.release()
        } catch (_: Exception) {
        }
        toneGenerator = null

        try {
            mediaPlayer?.let {
                if (it.isPlaying) it.stop()
                it.reset()
                it.release()
            }
        } catch (_: Exception) {
        }
        mediaPlayer = null

        try {
            vibrator?.cancel()
        } catch (_: Exception) {
        }

        abandonAudioFocus()
        releaseWakeLock()
    }

    private fun stopAllAndShutdown() {
        currentDoseKey = null
        alarmQueue.clear()
        stopSoundAndVibration()
        try {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Exception) {
        }
        stopSelf()
    }

    override fun onDestroy() {
        if (activeInstance === this) {
            activeInstance = null
        }
        currentDoseKey = null
        stopSoundAndVibration()
        super.onDestroy()
    }
}
