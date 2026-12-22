package com.samirhaysam.daleelaldawa

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters

/**
 * Periodic WorkManager task that checks for newer releases and silently downloads & patches
 * them into persistent app storage so the user can install anytime without waiting.
 */
class UpdateCheckWorker(
    context: Context,
    params: WorkerParameters
) : Worker(context, params) {
    override fun doWork(): Result {
        return try {
            UpdateManager.cleanupObsoleteUpdates(applicationContext)
            UpdateManager.checkRemoteReleaseAndDownloadIfNeeded(applicationContext)
            Result.success()
        } catch (_: Exception) {
            Result.retry()
        }
    }
}
