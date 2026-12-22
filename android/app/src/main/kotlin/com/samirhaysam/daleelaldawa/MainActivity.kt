package com.samirhaysam.daleelaldawa

import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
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
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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

        // 2. Native Android PackageInstaller & Smart Delta Patch Updater Channel
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UPDATER_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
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
                    if (!apkFile.exists() || apkFile.length() < 1024 * 1024) {
                        result.success("corrupt_apk")
                        return@setMethodCallHandler
                    }

                    val pkgInfo = try {
                        @Suppress("DEPRECATION")
                        packageManager.getPackageArchiveInfo(apkFile.absolutePath, 0)
                    } catch (_: Exception) {
                        null
                    }
                    if (pkgInfo == null) {
                        apkFile.delete()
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
