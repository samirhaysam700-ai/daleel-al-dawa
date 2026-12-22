package com.samirhaysam.daleelaldawa

import android.Manifest
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val OCR_CHANNEL = "com.samirhaysam.daleelaldawa/ocr"
        private const val UPDATER_CHANNEL = "com.samirhaysam.daleelaldawa/updater"
        private const val REQ_POST_NOTIFICATIONS = 9001
    }

    private var updaterChannel: MethodChannel? = null
    @Volatile private var pendingInstallFromNotification = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleUpdateNotificationIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (handleUpdateNotificationIntent(intent)) {
            updaterChannel?.invokeMethod("onInstallFromNotification", null)
        }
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

                    // Already downloaded & verified? Return immediately without starting download!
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
    }
}
