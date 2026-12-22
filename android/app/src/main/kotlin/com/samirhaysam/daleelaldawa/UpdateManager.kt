package com.samirhaysam.daleelaldawa

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Central native update manager:
 * - Persists verified APKs in `<filesDir>/updates/` so downloaded updates are NEVER re-downloaded.
 * - Auto-cleans obsolete cached APKs once installed.
 * - Supports Smart Binary Delta Patching (`.wdp1`) with automatic full APK fallback.
 * - Coordinates background WorkManager checks & Foreground Service downloads with status notifications.
 */
object UpdateManager {
    private const val PREFS_NAME = "daleel_updater_prefs"
    private const val KEY_READY_VERSION = "ready_version"
    private const val KEY_READY_APK_PATH = "ready_apk_path"
    private const val KEY_READY_APK_SHA256 = "ready_apk_sha256"
    private const val KEY_READY_NOTES = "ready_notes"
    private const val KEY_AUTO_BG_DOWNLOAD = "auto_bg_download"

    private const val LATEST_RELEASE_API =
        "https://api.github.com/repos/samirhaysam700-ai/daleel-al-dawa/releases/latest"
    private const val PERIODIC_WORK_NAME = "daleel_periodic_update_check"

    const val CHANNEL_PROGRESS = "daleel_update_progress"
    const val CHANNEL_READY = "daleel_update_ready"
    const val NOTIF_ID_PROGRESS = 4201
    const val NOTIF_ID_READY = 4202
    const val EXTRA_INSTALL_READY_UPDATE = "install_ready_update"

    private val downloadLock = AtomicBoolean(false)

    @Volatile var isDownloading: Boolean = false
    @Volatile var downloadingVersion: String = ""
    @Volatile var progress: Double = 0.0
    @Volatile var statusText: String = ""
    @Volatile var lastError: String? = null

    data class ReadyUpdate(
        val versionName: String,
        val apkPath: String,
        val fileSize: Long,
        val releaseNotes: String,
        val sha256: String
    ) {
        fun toMap(): Map<String, Any> = mapOf(
            "versionName" to versionName,
            "apkPath" to apkPath,
            "fileSize" to fileSize,
            "releaseNotes" to releaseNotes,
            "sha256" to sha256
        )
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun updatesDir(context: Context): File {
        val dir = File(context.applicationContext.filesDir, "updates")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    fun currentVersionName(context: Context): String {
        return try {
            @Suppress("DEPRECATION")
            val info = context.applicationContext.packageManager
                .getPackageInfo(context.applicationContext.packageName, 0)
            (info.versionName ?: "1.0.0").trim()
        } catch (_: Exception) {
            "1.0.0"
        }
    }

    fun compareSemVer(a: String, b: String): Int {
        fun parse(v: String): List<Int> {
            val clean = v.trim()
                .removePrefix("v").removePrefix("V")
                .substringBefore("+").substringBefore("-")
            return clean.split(".").map { it.toIntOrNull() ?: 0 }
        }
        val pa = parse(a)
        val pb = parse(b)
        val len = maxOf(pa.size, pb.size)
        for (i in 0 until len) {
            val va = if (i < pa.size) pa[i] else 0
            val vb = if (i < pb.size) pb[i] else 0
            if (va != vb) return va.compareTo(vb)
        }
        return 0
    }

    fun isAutoBackgroundDownloadEnabled(context: Context): Boolean {
        return prefs(context).getBoolean(KEY_AUTO_BG_DOWNLOAD, true)
    }

    fun setAutoBackgroundDownloadEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_AUTO_BG_DOWNLOAD, enabled).apply()
        if (enabled) {
            schedulePeriodicChecks(context)
        } else {
            try {
                WorkManager.getInstance(context.applicationContext)
                    .cancelUniqueWork(PERIODIC_WORK_NAME)
            } catch (_: Exception) {}
        }
    }

    fun schedulePeriodicChecks(context: Context) {
        if (!isAutoBackgroundDownloadEnabled(context)) return
        try {
            val constraints = Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .setRequiresBatteryNotLow(true)
                .build()
            val req = PeriodicWorkRequestBuilder<UpdateCheckWorker>(12, TimeUnit.HOURS)
                .setConstraints(constraints)
                .build()
            WorkManager.getInstance(context.applicationContext)
                .enqueueUniquePeriodicWork(
                    PERIODIC_WORK_NAME,
                    ExistingPeriodicWorkPolicy.KEEP,
                    req
                )
        } catch (_: Exception) {}
    }

    fun ensureNotificationChannels(context: Context) {
        val nm = context.applicationContext
            .getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return

        val progressCh = NotificationChannel(
            CHANNEL_PROGRESS,
            "تحميل التحديثات",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "يعرض تقدّم تحميل تحديثات التطبيق في الخلفية"
            setShowBadge(false)
        }
        val readyCh = NotificationChannel(
            CHANNEL_READY,
            "التحديثات الجاهزة للتثبيت",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "ينبّهك فور جاهزية التحديث للتثبيت في أي وقت"
        }
        nm.createNotificationChannel(progressCh)
        nm.createNotificationChannel(readyCh)
    }

    fun buildProgressNotification(
        context: Context,
        versionName: String,
        pct: Int,
        text: String,
        indeterminate: Boolean
    ): Notification {
        ensureNotificationChannels(context)
        val openIntent = Intent(context.applicationContext, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pi = PendingIntent.getActivity(
            context.applicationContext,
            NOTIF_ID_PROGRESS,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return Notification.Builder(context.applicationContext, CHANNEL_PROGRESS)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("تحديث دليل الدواء v$versionName")
            .setContentText(text)
            .setProgress(100, pct.coerceIn(0, 100), indeterminate)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setContentIntent(pi)
            .build()
    }

    fun showReadyNotification(context: Context, versionName: String) {
        try {
            ensureNotificationChannels(context)
            val appCtx = context.applicationContext
            val installIntent = Intent(appCtx, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(EXTRA_INSTALL_READY_UPDATE, true)
            }
            val pi = PendingIntent.getActivity(
                appCtx,
                NOTIF_ID_READY,
                installIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val notif = Notification.Builder(appCtx, CHANNEL_READY)
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentTitle("التحديث v$versionName جاهز للتثبيت")
                .setContentText("تم تحميل التحديث في الخلفية — اضغط للتثبيت في أي وقت بدون إعادة تحميل")
                .setAutoCancel(true)
                .setContentIntent(pi)
                .build()

            val nm = appCtx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.notify(NOTIF_ID_READY, notif)
        } catch (_: SecurityException) {
            // User denied POST_NOTIFICATIONS; silently skip
        } catch (_: Exception) {}
    }

    fun cancelReadyNotification(context: Context) {
        try {
            val nm = context.applicationContext
                .getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(NOTIF_ID_READY)
        } catch (_: Exception) {}
    }

    fun isApkValidForThisApp(context: Context, apkFile: File, expectedSha256: String? = null): Boolean {
        if (!apkFile.exists() || apkFile.length() < 1024 * 1024) return false
        val pkgInfo = try {
            @Suppress("DEPRECATION")
            context.applicationContext.packageManager
                .getPackageArchiveInfo(apkFile.absolutePath, 0)
        } catch (_: Exception) {
            null
        } ?: return false

        if (pkgInfo.packageName != context.applicationContext.packageName) return false

        val expected = expectedSha256?.trim()?.lowercase().orEmpty()
        if (expected.isNotEmpty()) {
            val actual = try {
                DeltaPatcher.sha256OfFile(apkFile).lowercase()
            } catch (_: Exception) {
                ""
            }
            if (actual != expected) return false
        }
        return true
    }

    fun getReadyUpdate(context: Context): ReadyUpdate? {
        val p = prefs(context)
        val ver = p.getString(KEY_READY_VERSION, null)?.trim().orEmpty()
        val path = p.getString(KEY_READY_APK_PATH, null)?.trim().orEmpty()
        if (ver.isEmpty() || path.isEmpty()) return null

        val currentVer = currentVersionName(context)
        if (compareSemVer(ver, currentVer) <= 0) {
            clearReadyUpdate(context)
            return null
        }

        val file = File(path)
        if (!isApkValidForThisApp(context, file, null)) {
            clearReadyUpdate(context)
            return null
        }

        return ReadyUpdate(
            versionName = ver,
            apkPath = file.absolutePath,
            fileSize = file.length(),
            releaseNotes = p.getString(KEY_READY_NOTES, "") ?: "",
            sha256 = p.getString(KEY_READY_APK_SHA256, "") ?: ""
        )
    }

    fun clearReadyUpdate(context: Context) {
        val p = prefs(context)
        val path = p.getString(KEY_READY_APK_PATH, null)
        if (!path.isNullOrBlank()) {
            try {
                File(path).delete()
            } catch (_: Exception) {}
        }
        p.edit()
            .remove(KEY_READY_VERSION)
            .remove(KEY_READY_APK_PATH)
            .remove(KEY_READY_APK_SHA256)
            .remove(KEY_READY_NOTES)
            .apply()
        cancelReadyNotification(context)
    }

    fun cleanupObsoleteUpdates(context: Context) {
        val ready = getReadyUpdate(context)
        val keepPath = ready?.apkPath
        val dir = updatesDir(context)
        dir.listFiles()?.forEach { f ->
            if (f.absolutePath != keepPath && !isDownloading) {
                try {
                    f.delete()
                } catch (_: Exception) {}
            }
        }
    }

    fun getStateSnapshot(context: Context): Map<String, Any?> {
        val ready = getReadyUpdate(context)
        return mapOf(
            "isDownloading" to isDownloading,
            "downloadingVersion" to downloadingVersion,
            "progress" to progress,
            "statusText" to statusText,
            "lastError" to lastError,
            "autoBgDownload" to isAutoBackgroundDownloadEnabled(context),
            "readyUpdate" to ready?.toMap()
        )
    }

    private fun openFollowingRedirects(urlStr: String, acceptHeader: String? = null): HttpURLConnection {
        var currentUrl = urlStr
        for (attempt in 0 until 10) {
            val conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                connectTimeout = 25_000
                readTimeout = 45_000
                instanceFollowRedirects = false
                setRequestProperty("User-Agent", "DaleelAlDawa-Updater")
                if (!acceptHeader.isNullOrEmpty()) {
                    setRequestProperty("Accept", acceptHeader)
                }
            }
            val code = conn.responseCode
            if (code in listOf(301, 302, 303, 307, 308)) {
                val loc = conn.getHeaderField("Location")
                conn.disconnect()
                if (loc.isNullOrBlank()) throw Exception("Redirect without location")
                currentUrl = URL(URL(currentUrl), loc).toString()
                continue
            }
            return conn
        }
        throw Exception("Too many redirects")
    }

    private fun downloadUrlToFile(
        urlStr: String,
        target: File,
        expectedBytes: Long,
        onBytes: (received: Long, total: Long) -> Unit
    ) {
        val tmp = File("${target.absolutePath}.tmp")
        if (tmp.exists()) tmp.delete()

        var conn: HttpURLConnection? = null
        try {
            conn = openFollowingRedirects(urlStr)
            if (conn.responseCode != HttpURLConnection.HTTP_OK) {
                throw Exception("HTTP ${conn.responseCode}")
            }
            val headerLen = conn.contentLengthLong
            val total = if (headerLen > 0) headerLen else expectedBytes
            val buf = ByteArray(32768)
            var received = 0L
            var lastNotify = 0L

            BufferedInputStream(conn.inputStream).use { input ->
                FileOutputStream(tmp).use { out ->
                    while (true) {
                        val r = input.read(buf)
                        if (r <= 0) break
                        out.write(buf, 0, r)
                        received += r
                        val now = System.currentTimeMillis()
                        if (now - lastNotify >= 150) {
                            lastNotify = now
                            onBytes(received, total)
                        }
                    }
                    out.flush()
                }
            }
            onBytes(received, total)

            if (target.exists()) target.delete()
            if (!tmp.renameTo(target)) {
                tmp.copyTo(target, overwrite = true)
                tmp.delete()
            }
        } catch (e: Exception) {
            try {
                if (tmp.exists()) tmp.delete()
            } catch (_: Exception) {}
            throw e
        } finally {
            try {
                conn?.disconnect()
            } catch (_: Exception) {}
        }
    }

    /**
     * Downloads (delta patch first, then full APK fallback), patches, verifies,
     * and persists the APK so the user can install it anytime without re-downloading.
     */
    fun performDownloadAndPrepare(
        context: Context,
        versionName: String,
        releaseNotes: String,
        fullApkUrl: String,
        fullApkSize: Long,
        deltaUrl: String?,
        deltaSize: Long,
        expectedSha256: String?,
        onProgress: ((pct: Int, status: String, indeterminate: Boolean) -> Unit)? = null
    ): Boolean {
        val appCtx = context.applicationContext
        val cleanVer = versionName.trim().removePrefix("v").removePrefix("V")

        // Already downloaded and valid? Never download again!
        val existing = getReadyUpdate(appCtx)
        if (existing != null && compareSemVer(existing.versionName, cleanVer) >= 0) {
            isDownloading = false
            progress = 1.0
            statusText = "التحديث v${existing.versionName} محمّل وجاهز للتثبيت"
            lastError = null
            return true
        }

        if (!downloadLock.compareAndSet(false, true)) {
            return false
        }

        isDownloading = true
        downloadingVersion = cleanVer
        progress = 0.0
        lastError = null
        statusText = "جاري بدء تحميل التحديث v$cleanVer..."

        fun emit(p: Double, text: String, indeterminate: Boolean = false) {
            progress = p.coerceIn(0.0, 1.0)
            statusText = text
            onProgress?.invoke((progress * 100).toInt(), text, indeterminate)
        }

        try {
            val dir = updatesDir(appCtx)
            val safeVer = cleanVer.replace(Regex("[^0-9A-Za-z._-]"), "_")
            val finalApk = File(dir, "daleel_update_v$safeVer.apk")
            var apkReady = false

            // 1. Try Smart Binary Delta Patch first
            if (!deltaUrl.isNullOrBlank()) {
                val patchFile = File(dir, "daleel_patch_v$safeVer.wdp1")
                try {
                    emit(0.0, "جاري تحميل التحديث الذكي في الخلفية...", false)
                    downloadUrlToFile(deltaUrl, patchFile, deltaSize) { rec, tot ->
                        if (tot > 0) {
                            val ratio = rec.toDouble() / tot.toDouble()
                            val pct = (ratio * 100).toInt().coerceIn(0, 100)
                            emit(ratio * 0.85, "جاري تحميل التحديث الجزئي... $pct%", false)
                        }
                    }

                    emit(0.90, "جاري دمج التحديث محليًا والتحقق من السلامة...", true)
                    val oldApk = File(appCtx.applicationInfo.sourceDir)
                    val res = DeltaPatcher.applyPatch(
                        oldFile = oldApk,
                        patchFile = patchFile,
                        outFile = finalApk,
                        expectedSha256 = expectedSha256
                    )
                    try {
                        if (patchFile.exists()) patchFile.delete()
                    } catch (_: Exception) {}

                    if (res.ok && isApkValidForThisApp(appCtx, finalApk, expectedSha256)) {
                        apkReady = true
                    }
                } catch (_: Exception) {
                    try {
                        if (patchFile.exists()) patchFile.delete()
                    } catch (_: Exception) {}
                }
            }

            // 2. Fallback to full APK if delta unavailable or failed
            if (!apkReady) {
                emit(0.0, "جاري تحميل التحديث v$cleanVer في الخلفية...", false)
                downloadUrlToFile(fullApkUrl, finalApk, fullApkSize) { rec, tot ->
                    if (tot > 0) {
                        val ratio = rec.toDouble() / tot.toDouble()
                        val pct = (ratio * 100).toInt().coerceIn(0, 100)
                        emit(ratio * 0.95, "جاري تحميل التحديث... $pct%", false)
                    }
                }
                emit(0.98, "جاري التحقق من سلامة ملف التحديث...", true)
                if (!isApkValidForThisApp(appCtx, finalApk, expectedSha256)) {
                    try {
                        finalApk.delete()
                    } catch (_: Exception) {}
                    throw Exception("Invalid APK after download")
                }
            }

            val finalSha = try {
                DeltaPatcher.sha256OfFile(finalApk)
            } catch (_: Exception) {
                expectedSha256 ?: ""
            }

            // Persist ready update metadata
            val oldPath = prefs(appCtx).getString(KEY_READY_APK_PATH, null)
            prefs(appCtx).edit()
                .putString(KEY_READY_VERSION, cleanVer)
                .putString(KEY_READY_APK_PATH, finalApk.absolutePath)
                .putString(KEY_READY_APK_SHA256, finalSha)
                .putString(KEY_READY_NOTES, releaseNotes)
                .apply()

            if (!oldPath.isNullOrBlank() && oldPath != finalApk.absolutePath) {
                try {
                    File(oldPath).delete()
                } catch (_: Exception) {}
            }

            emit(1.0, "التحديث v$cleanVer محمّل وجاهز للتثبيت في أي وقت", false)
            showReadyNotification(appCtx, cleanVer)
            return true
        } catch (_: Exception) {
            lastError = "تعذّر تحميل التحديث في الخلفية، حاول مرة أخرى لاحقًا"
            statusText = lastError ?: ""
            return false
        } finally {
            isDownloading = false
            downloadingVersion = ""
            downloadLock.set(false)
        }
    }

    /**
     * Used by periodic WorkManager job to silently check for updates and download
     * them in the background even when the app is closed.
     */
    fun checkRemoteReleaseAndDownloadIfNeeded(context: Context): Boolean {
        val appCtx = context.applicationContext
        if (!isAutoBackgroundDownloadEnabled(appCtx)) return false
        if (isDownloading) return false

        var conn: HttpURLConnection? = null
        try {
            conn = openFollowingRedirects(LATEST_RELEASE_API, "application/vnd.github+json")
            if (conn.responseCode != HttpURLConnection.HTTP_OK) return false
            val body = conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            val json = JSONObject(body)
            val rawTag = json.optString("tag_name", "").trim()
            val latestVer = rawTag.removePrefix("v").removePrefix("V")
            if (latestVer.isEmpty()) return false

            val currentVer = currentVersionName(appCtx)
            if (compareSemVer(latestVer, currentVer) <= 0) return false

            // Already downloaded this exact version? Stop immediately!
            val existing = getReadyUpdate(appCtx)
            if (existing != null && compareSemVer(existing.versionName, latestVer) >= 0) {
                return true
            }

            val notes = json.optString("body", "").trim()
            val assets = json.optJSONArray("assets") ?: return false

            var apkUrl = ""
            var apkSize = 0L
            var manifestUrl = ""
            val assetUrls = mutableMapOf<String, String>()
            val assetSizes = mutableMapOf<String, Long>()

            for (i in 0 until assets.length()) {
                val item = assets.optJSONObject(i) ?: continue
                val name = item.optString("name", "")
                val lower = name.lowercase()
                val dl = item.optString("browser_download_url", "")
                val sz = item.optLong("size", 0L)
                if (name.isNotEmpty() && dl.isNotEmpty()) {
                    assetUrls[name] = dl
                    assetSizes[name] = sz
                }
                if (lower.endsWith(".apk") && apkUrl.isEmpty()) {
                    apkUrl = dl
                    apkSize = sz
                } else if (lower == "daleel-delta-manifest.json") {
                    manifestUrl = dl
                }
            }
            if (apkUrl.isEmpty()) return false

            var deltaUrl: String? = null
            var deltaSize = 0L
            var targetSha: String? = null

            if (manifestUrl.isNotEmpty()) {
                try {
                    val localApk = File(appCtx.applicationInfo.sourceDir)
                    val localSha = DeltaPatcher.sha256OfFile(localApk).lowercase()
                    val mConn = openFollowingRedirects(manifestUrl)
                    try {
                        if (mConn.responseCode == HttpURLConnection.HTTP_OK) {
                            val mBody = mConn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                            val manifest = JSONObject(mBody)
                            val mTargetSha = manifest.optString("targetSha256", "").trim()
                            val patches = manifest.optJSONArray("patches")
                            if (patches != null) {
                                for (j in 0 until patches.length()) {
                                    val pObj = patches.optJSONObject(j) ?: continue
                                    val fromSha = pObj.optString("fromSha256", "").trim().lowercase()
                                    val patchFile = pObj.optString("patchFile", "").trim()
                                    if (fromSha == localSha && assetUrls.containsKey(patchFile)) {
                                        deltaUrl = assetUrls[patchFile]
                                        deltaSize = pObj.optLong("patchSize", assetSizes[patchFile] ?: 0L)
                                        targetSha = mTargetSha
                                        break
                                    }
                                }
                            }
                        }
                    } finally {
                        mConn.disconnect()
                    }
                } catch (_: Exception) {}
            }

            return performDownloadAndPrepare(
                context = appCtx,
                versionName = latestVer,
                releaseNotes = notes,
                fullApkUrl = apkUrl,
                fullApkSize = apkSize,
                deltaUrl = deltaUrl,
                deltaSize = deltaSize,
                expectedSha256 = targetSha
            )
        } catch (_: Exception) {
            return false
        } finally {
            try {
                conn?.disconnect()
            } catch (_: Exception) {}
        }
    }
}
