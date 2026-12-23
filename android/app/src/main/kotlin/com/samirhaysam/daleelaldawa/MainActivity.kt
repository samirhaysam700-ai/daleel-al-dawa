package com.samirhaysam.daleelaldawa

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val OCR_CHANNEL = "com.samirhaysam.daleelaldawa/ocr"
        private const val UPDATER_CHANNEL = "com.samirhaysam.daleelaldawa/updater"
        private const val ALARMS_CHANNEL = "com.samirhaysam.daleelaldawa/alarms"
        private const val ALARM_EVENTS_CHANNEL = "com.samirhaysam.daleelaldawa/alarm_events"
        private const val REQ_POST_NOTIFICATIONS = 9001
        private const val REQ_ALARM_NOTIFICATIONS = 4401
        private const val REQ_PICK_RINGTONE = 4402
        private const val REQ_PICK_AUDIO_FILE = 4403
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var updaterChannel: MethodChannel? = null
    private var alarmEventSink: EventChannel.EventSink? = null
    private var pendingNotifResult: MethodChannel.Result? = null
    private var pendingSoundResult: MethodChannel.Result? = null
    private var previewPlayer: MediaPlayer? = null
    @Volatile private var pendingInstallFromNotification = false

    override fun onCreate(savedInstanceState: Bundle?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { splashScreenView ->
                splashScreenView.remove()
            }
        }
        super.onCreate(savedInstanceState)
        AlarmScheduler.ensureNotificationChannels(this)
        handleUpdateNotificationIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (handleUpdateNotificationIntent(intent)) {
            updaterChannel?.invokeMethod("onInstallFromNotification", null)
        }
        AlarmEventBus.emitRefresh()
    }

    private fun handleUpdateNotificationIntent(intent: Intent?): Boolean {
        if (intent?.getBooleanExtra(UpdateManager.EXTRA_INSTALL_READY_UPDATE, false) == true) {
            pendingInstallFromNotification = true
            intent.removeExtra(UpdateManager.EXTRA_INSTALL_READY_UPDATE)
            return true
        }
        return false
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                try {
                    requestPermissions(
                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                        REQ_POST_NOTIFICATIONS
                    )
                } catch (_: Exception) {}
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Clean up any already-installed cached APKs & ensure periodic background checks are active
        Thread {
            try {
                UpdateManager.cleanupObsoleteUpdates(applicationContext)
                UpdateManager.schedulePeriodicChecks(applicationContext)
            } catch (_: Exception) {}
        }.start()

        // 1. On-Device Bilingual Arabic+English PaddleOCR PP-OCRv5 ONNX Channel
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            OCR_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "recognizeImageText" -> {
                    val imagePath = call.argument<String>("imagePath") ?: ""
                    val detModelPath = call.argument<String>("detModelPath") ?: ""
                    val recModelPath = call.argument<String>("recModelPath") ?: ""
                    val applyBidi = call.argument<Boolean>("applyBidi") ?: true
                    ImageOcrHelper.recognizeImageText(
                        context = applicationContext,
                        imagePath = imagePath,
                        detModelPath = detModelPath,
                        recModelPath = recModelPath,
                        applyBidi = applyBidi,
                        onSuccess = { res -> runOnUiThread { result.success(res) } },
                        onError = { msg -> runOnUiThread { result.error("OCR_ERR", msg, null) } }
                    )
                }
                else -> result.notImplemented()
            }
        }

        // 2. Native Android PackageInstaller, Persistent Cache & Background Updater Channel
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UPDATER_CHANNEL
        )
        updaterChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "openExternalUrl" -> {
                    val url = call.argument<String>("url") ?: ""
                    if (url.isBlank()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "getUpdateState" -> {
                    Thread {
                        val snapshot = UpdateManager.getStateSnapshot(applicationContext)
                        runOnUiThread { result.success(snapshot) }
                    }.start()
                }

                "consumeNotificationInstallTrigger" -> {
                    val triggered = pendingInstallFromNotification
                    pendingInstallFromNotification = false
                    result.success(triggered)
                }

                "setAutoBackgroundDownload" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    UpdateManager.setAutoBackgroundDownloadEnabled(applicationContext, enabled)
                    result.success(true)
                }

                "clearReadyUpdate" -> {
                    Thread {
                        UpdateManager.clearReadyUpdate(applicationContext)
                        runOnUiThread { result.success(true) }
                    }.start()
                }

                "startBackgroundDownload" -> {
                    val versionName = call.argument<String>("versionName") ?: ""
                    val releaseNotes = call.argument<String>("releaseNotes") ?: ""
                    val fullApkUrl = call.argument<String>("fullApkUrl") ?: ""
                    val fullApkSize = (call.argument<Number>("fullApkSize") ?: 0).toLong()
                    val deltaUrl = call.argument<String>("deltaUrl")
                    val deltaSize = (call.argument<Number>("deltaSize") ?: 0).toLong()
                    val expectedSha256 = call.argument<String>("expectedSha256")

                    if (versionName.isBlank() || fullApkUrl.isBlank()) {
                        result.error("INVALID_ARGS", "versionName and fullApkUrl are required", null)
                        return@setMethodCallHandler
                    }

                    val existing = UpdateManager.getReadyUpdate(applicationContext)
                    if (existing != null && UpdateManager.compareSemVer(existing.versionName, versionName) >= 0) {
                        result.success("already_ready")
                        return@setMethodCallHandler
                    }

                    requestNotificationPermissionIfNeeded()

                    val svcIntent = Intent(this, UpdateDownloadService::class.java).apply {
                        putExtra(UpdateDownloadService.EXTRA_VERSION, versionName)
                        putExtra(UpdateDownloadService.EXTRA_NOTES, releaseNotes)
                        putExtra(UpdateDownloadService.EXTRA_FULL_URL, fullApkUrl)
                        putExtra(UpdateDownloadService.EXTRA_FULL_SIZE, fullApkSize)
                        if (!deltaUrl.isNullOrBlank()) {
                            putExtra(UpdateDownloadService.EXTRA_DELTA_URL, deltaUrl)
                        }
                        putExtra(UpdateDownloadService.EXTRA_DELTA_SIZE, deltaSize)
                        if (!expectedSha256.isNullOrBlank()) {
                            putExtra(UpdateDownloadService.EXTRA_EXPECTED_SHA, expectedSha256)
                        }
                    }

                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(svcIntent)
                        } else {
                            startService(svcIntent)
                        }
                        result.success("started")
                    } catch (e: Exception) {
                        result.error("SERVICE_ERR", e.message, null)
                    }
                }

                "prepareShareApk" -> {
                    val fileName = call.argument<String>("fileName") ?: "daleel-al-dawa.apk"
                    Thread {
                        try {
                            val srcFile = File(applicationInfo.sourceDir)
                            if (!srcFile.exists()) {
                                runOnUiThread { result.success(null) }
                                return@Thread
                            }
                            val shareDir = File(cacheDir, "share_plus")
                            if (!shareDir.exists()) shareDir.mkdirs()
                            shareDir.listFiles()?.forEach { f ->
                                if (f.name != fileName && f.name.endsWith(".apk")) {
                                    try { f.delete() } catch (_: Exception) {}
                                }
                            }
                            val outFile = File(shareDir, fileName)
                            if (!outFile.exists() || outFile.length() != srcFile.length()) {
                                srcFile.inputStream().use { input ->
                                    outFile.outputStream().use { output ->
                                        input.copyTo(output, 65536)
                                    }
                                }
                            }
                            runOnUiThread { result.success(outFile.absolutePath) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("SHARE_APK_ERR", e.message, null) }
                        }
                    }.start()
                }

                "getInstalledApkInfo" -> {
                    Thread {
                        try {
                            val srcPath = applicationInfo.sourceDir
                            val srcFile = File(srcPath)
                            if (!srcFile.exists()) {
                                runOnUiThread { result.success(null) }
                                return@Thread
                            }
                            val sha = DeltaPatcher.sha256OfFile(srcFile)
                            val payload = mapOf(
                                "path" to srcPath,
                                "size" to srcFile.length(),
                                "sha256" to sha
                            )
                            runOnUiThread { result.success(payload) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("APK_INFO_ERR", e.message, null) }
                        }
                    }.start()
                }

                "applyDeltaPatch" -> {
                    val patchPath = call.argument<String>("patchPath")
                    val outputApkPath = call.argument<String>("outputApkPath")
                    val expectedSha256 = call.argument<String>("expectedSha256")
                    if (patchPath.isNullOrBlank() || outputApkPath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "patchPath and outputApkPath required", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val oldApk = File(applicationInfo.sourceDir)
                            val res = DeltaPatcher.applyPatch(
                                oldFile = oldApk,
                                patchFile = File(patchPath),
                                outFile = File(outputApkPath),
                                expectedSha256 = expectedSha256
                            )
                            runOnUiThread {
                                result.success(
                                    mapOf(
                                        "ok" to res.ok,
                                        "sha256" to res.sha256,
                                        "error" to res.error
                                    )
                                )
                            }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.success(
                                    mapOf(
                                        "ok" to false,
                                        "sha256" to "",
                                        "error" to (e.message ?: "Patch failed")
                                    )
                                )
                            }
                        }
                    }.start()
                }

                "installApk" -> {
                    val path = call.argument<String>("path") ?: ""
                    val apkFile = File(path)
                    if (!UpdateManager.isApkValidForThisApp(applicationContext, apkFile, null)) {
                        try {
                            if (apkFile.exists()) apkFile.delete()
                        } catch (_: Exception) {}
                        UpdateManager.clearReadyUpdate(applicationContext)
                        result.success("corrupt_apk")
                        return@setMethodCallHandler
                    }

                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !packageManager.canRequestPackageInstalls()
                    ) {
                        try {
                            val permIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(permIntent)
                            result.success("needs_permission")
                        } catch (e: Exception) {
                            result.error("PERM_FAILED", e.message, null)
                        }
                        return@setMethodCallHandler
                    }

                    Thread {
                        var session: PackageInstaller.Session? = null
                        try {
                            val installer = packageManager.packageInstaller
                            val params = PackageInstaller.SessionParams(
                                PackageInstaller.SessionParams.MODE_FULL_INSTALL
                            )
                            params.setSize(apkFile.length())
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                params.setRequireUserAction(
                                    PackageInstaller.SessionParams.USER_ACTION_REQUIRED
                                )
                            }
                            val sessionId = installer.createSession(params)
                            val activeSession = installer.openSession(sessionId)
                            session = activeSession

                            FileInputStream(apkFile).use { input ->
                                activeSession.openWrite("daleel_update.apk", 0, apkFile.length()).use { output ->
                                    input.copyTo(output, 65536)
                                    activeSession.fsync(output)
                                }
                            }

                            val callbackIntent = Intent(this, UpdateInstallReceiver::class.java)
                            val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
                            } else {
                                PendingIntent.FLAG_UPDATE_CURRENT
                            }
                            val pendingIntent = PendingIntent.getBroadcast(
                                this,
                                sessionId,
                                callbackIntent,
                                piFlags
                            )
                            activeSession.commit(pendingIntent.intentSender)
                            activeSession.close()
                            session = null
                            runOnUiThread { result.success("opened") }
                        } catch (e: Exception) {
                            try {
                                session?.abandon()
                            } catch (_: Exception) {}
                            runOnUiThread {
                                result.error("INSTALL_FAILED", e.message, null)
                            }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }

        // 3. Joraa Medication Alarm & 5-Minute Repeat Reminder Channels
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, ALARM_EVENTS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    alarmEventSink = events
                    AlarmEventBus.listener = {
                        mainHandler.post {
                            alarmEventSink?.success("refresh")
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    AlarmEventBus.listener = null
                    alarmEventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ALARMS_CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    val db = JoraaDatabase.getInstance(this)
                    when (call.method) {
                        "getMedications" -> {
                            result.success(db.getAllMedications().map { it.toMap() })
                        }

                        "saveMedication" -> {
                            val id = (call.argument<Number>("id"))?.toLong()
                            val name = call.argument<String>("name") ?: ""
                            val dose = call.argument<String>("dose") ?: ""
                            @Suppress("UNCHECKED_CAST")
                            val times = (call.argument<List<String>>("times")) ?: emptyList()
                            val rawTimeSounds = call.argument<Map<String, Any?>>("timeSounds") ?: emptyMap()
                            val timeSounds = mutableMapOf<String, Map<String, Any?>>()
                            for ((k, v) in rawTimeSounds) {
                                val vm = v as? Map<*, *> ?: continue
                                val inner = mutableMapOf<String, Any?>()
                                for ((sk, sv) in vm) {
                                    if (sk != null) inner[sk.toString()] = sv
                                }
                                timeSounds[k] = inner
                            }
                            val mealTiming = call.argument<String>("mealTiming") ?: "anytime"
                            val guidance = call.argument<String>("guidance") ?: ""
                            val drugImageUrl = call.argument<String>("drugImageUrl") ?: ""
                            val daysMask = call.argument<Int>("daysMask") ?: 127
                            val startDate = call.argument<String>("startDate")
                            val endDate = call.argument<String>("endDate")
                            val enabled = call.argument<Boolean>("enabled") ?: true

                            if (name.trim().isEmpty() || dose.trim().isEmpty() || times.isEmpty() || daysMask == 0) {
                                result.error("INVALID_INPUT", "برجاء استكمال بيانات العلاج", null)
                                return@setMethodCallHandler
                            }

                            val saved = db.saveMedication(
                                id = id,
                                name = name,
                                dose = dose,
                                times = times,
                                timeSounds = timeSounds,
                                mealTiming = mealTiming,
                                guidance = guidance,
                                drugImageUrl = drugImageUrl,
                                daysMask = daysMask,
                                startDate = startDate,
                                endDate = endDate,
                                enabled = enabled,
                            )
                            AlarmScheduler.scheduleNextForMedication(this, saved)
                            AlarmScheduler.notifyStateChanged(this, null, "med_saved")
                            result.success(saved.toMap())
                        }

                        "toggleMedication" -> {
                            val id = (call.argument<Number>("id"))?.toLong() ?: -1L
                            val enabled = call.argument<Boolean>("enabled") ?: true
                            val med = db.toggleMedication(id, enabled)
                            if (med != null) {
                                if (enabled) {
                                    AlarmScheduler.scheduleNextForMedication(this, med)
                                } else {
                                    AlarmScheduler.cancelMedicationInitialAlarm(this, med.id)
                                }
                            }
                            AlarmScheduler.notifyStateChanged(this, null, "med_toggled")
                            result.success(med?.toMap())
                        }

                        "deleteMedication" -> {
                            val id = (call.argument<Number>("id"))?.toLong() ?: -1L
                            AlarmScheduler.cancelMedicationInitialAlarm(this, id)
                            val activeKeys = db.deleteMedication(id)
                            for (key in activeKeys) {
                                AlarmScheduler.cancelRepeatForDose(this, key)
                                AlarmScheduler.cancelDoseNotifications(this, key)
                            }
                            AlarmForegroundService.stopMultipleDoses(activeKeys)
                            AlarmScheduler.notifyStateChanged(this, null, "med_deleted")
                            result.success(true)
                        }

                        "getTodayDoses" -> {
                            result.success(db.getTodayDoses().map { it.toMap() })
                        }

                        "getHistoryDoses" -> {
                            val filter = call.argument<String>("filter")
                            result.success(db.getHistoryDoses(filter).map { it.toMap() })
                        }

                        "getDashboardStats" -> {
                            result.success(db.getDashboardStats())
                        }

                        "markDoseTaken" -> {
                            val doseKey = call.argument<String>("doseKey") ?: ""
                            val transitioned = db.markDoseTaken(doseKey)
                            AlarmScheduler.cancelRepeatForDose(this, doseKey)
                            AlarmScheduler.cancelDoseNotifications(this, doseKey)
                            AlarmForegroundService.stopDoseIfActive(doseKey)
                            AlarmScheduler.notifyStateChanged(this, doseKey, "taken")
                            result.success(transitioned)
                        }

                        "snoozeDose" -> {
                            val doseKey = call.argument<String>("doseKey") ?: ""
                            AlarmForegroundService.stopDoseIfActive(doseKey)
                            AlarmScheduler.cancelDoseNotifications(this, doseKey)
                            AlarmScheduler.rescheduleRepeatWithCutoff(
                                context = this,
                                doseKey = doseKey,
                                incrementSnooze = true,
                            )
                            result.success(true)
                        }

                        "getPermissionStatus" -> {
                            result.success(getPermissionStatusMap())
                        }

                        "requestNotificationPermission" -> {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                val granted = ContextCompat.checkSelfPermission(
                                    this,
                                    Manifest.permission.POST_NOTIFICATIONS
                                ) == PackageManager.PERMISSION_GRANTED
                                if (granted) {
                                    result.success(true)
                                } else {
                                    pendingNotifResult = result
                                    ActivityCompat.requestPermissions(
                                        this,
                                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                        REQ_ALARM_NOTIFICATIONS
                                    )
                                }
                            } else {
                                val enabled = NotificationManagerCompat.from(this).areNotificationsEnabled()
                                if (!enabled) openNotificationSettings()
                                result.success(enabled)
                            }
                        }

                        "openNotificationSettings" -> {
                            openNotificationSettings()
                            result.success(true)
                        }

                        "openExactAlarmSettings" -> {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                try {
                                    val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                                        data = Uri.parse("package:$packageName")
                                    }
                                    startActivity(intent)
                                } catch (_: Exception) {
                                    openAppDetailsSettings()
                                }
                            }
                            result.success(true)
                        }

                        "openFullScreenIntentSettings" -> {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                                try {
                                    val intent = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                                        data = Uri.parse("package:$packageName")
                                    }
                                    startActivity(intent)
                                } catch (_: Exception) {
                                    openAppDetailsSettings()
                                }
                            } else {
                                openNotificationSettings()
                            }
                            result.success(true)
                        }

                        "requestIgnoreBatteryOptimizations" -> {
                            requestBatteryExemption()
                            result.success(true)
                        }

                        "openAppSettings" -> {
                            openAppDetailsSettings()
                            result.success(true)
                        }

                        "triggerTestAlarm" -> {
                            val delay = call.argument<Int>("delaySeconds") ?: 3
                            AlarmScheduler.scheduleTestAlarm(this, delay)
                            result.success(true)
                        }

                        "getSoundSettings" -> {
                            result.success(AlarmSoundPrefs.toSettingsMap(this))
                        }

                        "setGlobalSound" -> {
                            @Suppress("UNCHECKED_CAST")
                            val soundMap = (call.argument<Map<String, Any?>>("sound")) ?: emptyMap()
                            AlarmSoundPrefs.setGlobalSound(this, soundMap)
                            result.success(AlarmSoundPrefs.toSettingsMap(this))
                        }

                        "setVibrationEnabled" -> {
                            val enabled = call.argument<Boolean>("enabled") ?: true
                            AlarmSoundPrefs.setVibrationEnabled(this, enabled)
                            result.success(AlarmSoundPrefs.toSettingsMap(this))
                        }

                        "resetCustomSound" -> {
                            stopPreviewSound()
                            AlarmSoundPrefs.setGlobalSound(
                                this,
                                mapOf(
                                    "type" to "default",
                                    "id" to "default",
                                    "label" to "النغمة الافتراضية للمنبه",
                                )
                            )
                            result.success(AlarmSoundPrefs.toSettingsMap(this))
                        }

                        "isSoundFilePresent" -> {
                            val id = call.argument<String>("id") ?: ""
                            result.success(AlarmSoundPrefs.isSoundFilePresent(this, id))
                        }

                        "pickSystemRingtone" -> {
                            stopPreviewSound()
                            pendingSoundResult?.success(null)
                            pendingSoundResult = result
                            val currentUri = AlarmSoundPrefs.resolveUriForChoice(
                                this,
                                AlarmSoundPrefs.getGlobalSoundMap(this)
                            ) ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                            val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
                                putExtra(
                                    RingtoneManager.EXTRA_RINGTONE_TYPE,
                                    RingtoneManager.TYPE_ALARM or RingtoneManager.TYPE_RINGTONE or RingtoneManager.TYPE_NOTIFICATION
                                )
                                putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "اختر نغمة المنبه")
                                putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                                putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                                putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, currentUri)
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, REQ_PICK_RINGTONE)
                        }

                        "pickAudioFile" -> {
                            stopPreviewSound()
                            pendingSoundResult?.success(null)
                            pendingSoundResult = result
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "audio/*"
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, REQ_PICK_AUDIO_FILE)
                        }

                        "previewAlarmSound" -> {
                            val rawChoice = call.argument<Map<String, Any?>>("sound")
                            startPreviewSound(rawChoice)
                            result.success(true)
                        }

                        "stopPreviewSound" -> {
                            stopPreviewSound()
                            result.success(true)
                        }

                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("NATIVE_ERROR", e.message ?: "حدث خطأ غير متوقع", null)
                }
            }
    }

    private fun getPermissionStatusMap(): Map<String, Any> {
        val notificationsEnabled = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED &&
                NotificationManagerCompat.from(this).areNotificationsEnabled()
        } else {
            NotificationManagerCompat.from(this).areNotificationsEnabled()
        }

        val exactAlarmGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
            am.canScheduleExactAlarms()
        } else {
            true
        }

        val fullScreenGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.canUseFullScreenIntent()
        } else {
            true
        }

        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        val batteryOptimizationIgnored = pm.isIgnoringBatteryOptimizations(packageName)

        return mapOf(
            "notifications" to notificationsEnabled,
            "exactAlarm" to exactAlarmGranted,
            "fullScreenIntent" to fullScreenGranted,
            "batteryIgnored" to batteryOptimizationIgnored,
            "sdkInt" to Build.VERSION.SDK_INT,
        )
    }

    private fun openNotificationSettings() {
        try {
            val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            }
            startActivity(intent)
        } catch (_: Exception) {
            openAppDetailsSettings()
        }
    }

    private fun openAppDetailsSettings() {
        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.parse("package:$packageName")
        }
        startActivity(intent)
    }

    @SuppressLint("BatteryLife")
    private fun requestBatteryExemption() {
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (pm.isIgnoringBatteryOptimizations(packageName)) return
        try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:$packageName")
            }
            startActivity(intent)
        } catch (_: Exception) {
            try {
                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            } catch (_: Exception) {
                openAppDetailsSettings()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_ALARM_NOTIFICATIONS) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNotifResult?.success(granted)
            pendingNotifResult = null
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_PICK_RINGTONE) {
            val res = pendingSoundResult
            pendingSoundResult = null
            if (resultCode == Activity.RESULT_OK && data != null) {
                val uri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI, Uri::class.java)
                } else {
                    data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
                }
                if (uri != null) {
                    val defaultAlarm = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    val choice = if (uri == defaultAlarm) {
                        mapOf(
                            "type" to "default",
                            "id" to "default",
                            "label" to "النغمة الافتراضية للمنبه",
                        )
                    } else {
                        AlarmSoundPrefs.buildRingtoneChoice(this, uri)
                    }
                    res?.success(choice)
                } else {
                    res?.success(null)
                }
            } else {
                res?.success(null)
            }
        } else if (requestCode == REQ_PICK_AUDIO_FILE) {
            val res = pendingSoundResult
            pendingSoundResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                try {
                    val choice = AlarmSoundPrefs.copyPickedAudioFile(this, data.data!!)
                    res?.success(choice)
                } catch (e: Exception) {
                    res?.error("AUDIO_COPY_ERROR", e.message ?: "تعذر حفظ الملف الصوتي", null)
                }
            } else {
                res?.success(null)
            }
        }
    }

    private fun startPreviewSound(choice: Map<String, Any?>? = null) {
        stopPreviewSound()
        val candidates = mutableListOf<Uri>()
        if (choice != null && choice["type"] != "global") {
            AlarmSoundPrefs.resolveUriForChoice(this, choice)?.let { candidates.add(it) }
        }
        AlarmSoundPrefs.resolveUriForChoice(this, AlarmSoundPrefs.getGlobalSoundMap(this))?.let {
            candidates.add(it)
        }
        listOfNotNull(
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
        ).forEach { candidates.add(it) }

        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        for (uri in candidates.distinct()) {
            try {
                val mp = MediaPlayer().apply {
                    setAudioAttributes(attrs)
                    setDataSource(this@MainActivity, uri)
                    isLooping = true
                    setVolume(1.0f, 1.0f)
                    prepare()
                    start()
                }
                previewPlayer = mp
                return
            } catch (_: Exception) {
            }
        }
    }

    private fun stopPreviewSound() {
        try {
            previewPlayer?.let {
                if (it.isPlaying) it.stop()
                it.reset()
                it.release()
            }
        } catch (_: Exception) {
        }
        previewPlayer = null
    }

    override fun onPause() {
        stopPreviewSound()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        AlarmEventBus.emitRefresh()
    }

    override fun onDestroy() {
        stopPreviewSound()
        AlarmEventBus.listener = null
        super.onDestroy()
    }
}
