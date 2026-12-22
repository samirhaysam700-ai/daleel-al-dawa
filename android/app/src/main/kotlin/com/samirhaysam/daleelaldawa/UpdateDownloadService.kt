package com.samirhaysam.daleelaldawa

import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Android Foreground Service (`dataSync`) that downloads & patches updates reliably
 * in the background even if the user minimizes the app, switches apps, or locks the screen.
 */
class UpdateDownloadService : Service() {
    companion object {
        const val EXTRA_VERSION = "versionName"
        const val EXTRA_NOTES = "releaseNotes"
        const val EXTRA_FULL_URL = "fullApkUrl"
        const val EXTRA_FULL_SIZE = "fullApkSize"
        const val EXTRA_DELTA_URL = "deltaUrl"
        const val EXTRA_DELTA_SIZE = "deltaSize"
        const val EXTRA_EXPECTED_SHA = "expectedSha256"
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            stopSelf(startId)
            return START_NOT_STICKY
        }

        val versionName = intent.getStringExtra(EXTRA_VERSION).orEmpty()
        val releaseNotes = intent.getStringExtra(EXTRA_NOTES).orEmpty()
        val fullApkUrl = intent.getStringExtra(EXTRA_FULL_URL).orEmpty()
        val fullApkSize = intent.getLongExtra(EXTRA_FULL_SIZE, 0L)
        val deltaUrl = intent.getStringExtra(EXTRA_DELTA_URL)
        val deltaSize = intent.getLongExtra(EXTRA_DELTA_SIZE, 0L)
        val expectedSha = intent.getStringExtra(EXTRA_EXPECTED_SHA)

        if (versionName.isBlank() || fullApkUrl.isBlank()) {
            stopSelf(startId)
            return START_NOT_STICKY
        }

        val initialNotif = UpdateManager.buildProgressNotification(
            context = this,
            versionName = versionName,
            pct = 0,
            text = "جاري بدء تحميل التحديث في الخلفية...",
            indeterminate = true
        )

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    UpdateManager.NOTIF_ID_PROGRESS,
                    initialNotif,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                )
            } else {
                startForeground(UpdateManager.NOTIF_ID_PROGRESS, initialNotif)
            }
        } catch (_: Exception) {
            // Continue download gracefully even if foreground promotion was restricted
        }

        Thread {
            var lastNotifAt = 0L
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            try {
                UpdateManager.performDownloadAndPrepare(
                    context = applicationContext,
                    versionName = versionName,
                    releaseNotes = releaseNotes,
                    fullApkUrl = fullApkUrl,
                    fullApkSize = fullApkSize,
                    deltaUrl = deltaUrl,
                    deltaSize = deltaSize,
                    expectedSha256 = expectedSha
                ) { pct, status, indeterminate ->
                    val now = System.currentTimeMillis()
                    if (now - lastNotifAt >= 450 || pct >= 100 || indeterminate) {
                        lastNotifAt = now
                        try {
                            val updated = UpdateManager.buildProgressNotification(
                                context = this,
                                versionName = versionName,
                                pct = pct,
                                text = status,
                                indeterminate = indeterminate
                            )
                            nm?.notify(UpdateManager.NOTIF_ID_PROGRESS, updated)
                        } catch (_: SecurityException) {}
                    }
                }
            } finally {
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        stopForeground(STOP_FOREGROUND_REMOVE)
                    } else {
                        @Suppress("DEPRECATION")
                        stopForeground(true)
                    }
                } catch (_: Exception) {}
                stopSelf(startId)
            }
        }.start()

        return START_NOT_STICKY
    }
}
