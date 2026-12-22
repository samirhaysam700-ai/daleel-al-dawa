package com.samirhaysam.daleelaldawa

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import java.util.Calendar
import java.util.Locale

object AlarmScheduler {

    fun ensureNotificationChannels(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val alarmChannel = NotificationChannel(
            JoraaConstants.CHANNEL_ID_ALARM,
            "منبه مواعيد العلاج",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "تنبيه بصوت عالٍ وشاشة كاملة في موعد الجرعة"
            setSound(null, null)
            enableVibration(false)
            enableLights(true)
            setBypassDnd(true)
            lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
        }
        nm.createNotificationChannel(alarmChannel)

        val waitingChannel = NotificationChannel(
            JoraaConstants.CHANNEL_ID_WAITING,
            "جرعات بانتظار التأكيد",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "تذكير هادئ أثناء فترة الانتظار حتى تأكيد أخذ الجرعة"
            setSound(null, null)
            enableVibration(false)
            lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
        }
        nm.createNotificationChannel(waitingChannel)
    }

    private fun initialRequestCode(medId: Long): Int = (100_000L + (medId and 0x7FFF)).toInt()

    private fun repeatRequestCode(doseKey: String): Int =
        500_000 + ((doseKey.hashCode() and 0x0FFFFFFF) % 400_000_000)

    fun alarmNotificationId(doseKey: String): Int =
        JoraaConstants.NOTIFICATION_ID_ALARM_BASE + ((doseKey.hashCode() and 0x0FFFFFFF) % 2900)

    fun waitingNotificationId(doseKey: String): Int =
        JoraaConstants.NOTIFICATION_ID_WAITING_BASE + ((doseKey.hashCode() and 0x0FFFFFFF) % 4000)

    fun scheduleExact(context: Context, triggerAtMillis: Long, pendingIntent: PendingIntent) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val showIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val showPi = PendingIntent.getActivity(
            context,
            900_001,
            showIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.canScheduleExactAlarms()
        } else {
            true
        }

        try {
            if (canExact) {
                val info = AlarmManager.AlarmClockInfo(triggerAtMillis, showPi)
                am.setAlarmClock(info, pendingIntent)
            } else {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            }
        } catch (_: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
        }
    }

    fun scheduleNextForMedication(
        context: Context,
        med: Medication,
        afterMillis: Long = System.currentTimeMillis(),
    ) {
        cancelMedicationInitialAlarm(context, med.id)
        if (!med.enabled) return

        val next = JoraaDatabase.getInstance(context).findNextScheduledSlot(med, afterMillis) ?: return
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = JoraaConstants.ACTION_ALARM_INITIAL
            data = Uri.parse("daleel://med/${med.id}")
            putExtra(JoraaConstants.EXTRA_MED_ID, med.id)
            putExtra(JoraaConstants.EXTRA_MED_NAME, med.name)
            putExtra(JoraaConstants.EXTRA_MED_DOSE, med.dose)
            putExtra(JoraaConstants.EXTRA_SCHEDULED_DATE, next.dateStr)
            putExtra(JoraaConstants.EXTRA_SCHEDULED_TIME, next.timeStr)
            putExtra(JoraaConstants.EXTRA_SCHEDULED_AT, next.millis)
        }
        val pi = PendingIntent.getBroadcast(
            context,
            initialRequestCode(med.id),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        scheduleExact(context, next.millis, pi)
    }

    fun cancelMedicationInitialAlarm(context: Context, medId: Long) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = JoraaConstants.ACTION_ALARM_INITIAL
            data = Uri.parse("daleel://med/$medId")
        }
        val pi = PendingIntent.getBroadcast(
            context,
            initialRequestCode(medId),
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        )
        if (pi != null) {
            am.cancel(pi)
            pi.cancel()
        }
    }

    fun scheduleRepeatForDose(
        context: Context,
        dose: DoseRecord,
        triggerAtMillis: Long,
    ) {
        cancelRepeatForDose(context, dose.doseKey)
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = JoraaConstants.ACTION_ALARM_REPEAT
            data = Uri.parse("daleel://dose/${Uri.encode(dose.doseKey)}")
            putExtra(JoraaConstants.EXTRA_DOSE_KEY, dose.doseKey)
            putExtra(JoraaConstants.EXTRA_MED_ID, dose.medicationId)
            putExtra(JoraaConstants.EXTRA_MED_NAME, dose.medName)
            putExtra(JoraaConstants.EXTRA_MED_DOSE, dose.medDose)
            putExtra(JoraaConstants.EXTRA_SCHEDULED_DATE, dose.scheduledDate)
            putExtra(JoraaConstants.EXTRA_SCHEDULED_TIME, dose.scheduledTime)
            putExtra(JoraaConstants.EXTRA_SCHEDULED_AT, dose.scheduledAt)
            putExtra(JoraaConstants.EXTRA_PHASE, 1)
        }
        val pi = PendingIntent.getBroadcast(
            context,
            repeatRequestCode(dose.doseKey),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        scheduleExact(context, triggerAtMillis, pi)
    }

    fun cancelRepeatForDose(context: Context, doseKey: String) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = JoraaConstants.ACTION_ALARM_REPEAT
            data = Uri.parse("daleel://dose/${Uri.encode(doseKey)}")
        }
        val pi = PendingIntent.getBroadcast(
            context,
            repeatRequestCode(doseKey),
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        )
        if (pi != null) {
            am.cancel(pi)
            pi.cancel()
        }
    }

    fun cancelDoseNotifications(context: Context, doseKey: String) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(alarmNotificationId(doseKey))
        nm.cancel(waitingNotificationId(doseKey))
    }

    fun rescheduleRepeatWithCutoff(
        context: Context,
        doseKey: String,
        incrementSnooze: Boolean,
        nowMillis: Long = System.currentTimeMillis(),
    ) {
        val db = JoraaDatabase.getInstance(context)
        val dose = db.getDoseByKey(doseKey) ?: return
        if (dose.status == JoraaConstants.STATUS_TAKEN || dose.status == JoraaConstants.STATUS_MISSED) {
            cancelRepeatForDose(context, doseKey)
            cancelDoseNotifications(context, doseKey)
            return
        }

        val nextDoseAt = if (dose.medicationId > 0) {
            val med = db.getMedication(dose.medicationId)
            med?.let { db.findNextScheduledSlot(it, dose.scheduledAt)?.millis }
        } else {
            null
        }

        if (nextDoseAt != null && nowMillis >= nextDoseAt) {
            db.markDoseMissed(doseKey, nowMillis)
            cancelRepeatForDose(context, doseKey)
            cancelDoseNotifications(context, doseKey)
            notifyStateChanged(context, doseKey, "missed")
            return
        }

        val desiredRepeatAt = nowMillis + JoraaConstants.REPEAT_INTERVAL_MS
        if (nextDoseAt != null && desiredRepeatAt >= nextDoseAt) {
            db.markDoseWaitingConfirm(doseKey, nextDoseAt, incrementSnooze, nowMillis)
            cancelRepeatForDose(context, doseKey)
            postWaitingNotification(context, dose, nextDoseAt, willExpireAtNextDose = true)
        } else {
            db.markDoseWaitingConfirm(doseKey, desiredRepeatAt, incrementSnooze, nowMillis)
            scheduleRepeatForDose(context, dose, desiredRepeatAt)
            postWaitingNotification(context, dose, desiredRepeatAt, willExpireAtNextDose = false)
        }
        notifyStateChanged(context, doseKey, "waiting")
    }

    fun buildAlarmActivityPendingIntent(
        context: Context,
        doseKey: String,
        medName: String,
        medDose: String,
        scheduledTime: String,
        phase: Int,
    ): PendingIntent {
        val intent = Intent(context, AlarmActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_NO_USER_ACTION
            data = Uri.parse("daleel://alarm/${Uri.encode(doseKey)}/$phase")
            putExtra(JoraaConstants.EXTRA_DOSE_KEY, doseKey)
            putExtra(JoraaConstants.EXTRA_MED_NAME, medName)
            putExtra(JoraaConstants.EXTRA_MED_DOSE, medDose)
            putExtra(JoraaConstants.EXTRA_SCHEDULED_TIME, scheduledTime)
            putExtra(JoraaConstants.EXTRA_PHASE, phase)
        }
        return PendingIntent.getActivity(
            context,
            (doseKey.hashCode() and 0x0FFFFFFF) % 90_000 + 10_000,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun buildReceiverActionPendingIntent(
        context: Context,
        action: String,
        doseKey: String,
        requestOffset: Int,
    ): PendingIntent {
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            this.action = action
            data = Uri.parse("daleel://act/$action/${Uri.encode(doseKey)}")
            putExtra(JoraaConstants.EXTRA_DOSE_KEY, doseKey)
        }
        return PendingIntent.getBroadcast(
            context,
            ((doseKey.hashCode() and 0x0FFFFFFF) % 80_000) + requestOffset,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun buildRingingNotification(
        context: Context,
        doseKey: String,
        medName: String,
        medDose: String,
        scheduledTime: String,
        phase: Int,
    ): android.app.Notification {
        ensureNotificationChannels(context)
        val fullScreenPi = buildAlarmActivityPendingIntent(
            context, doseKey, medName, medDose, scheduledTime, phase
        )
        val dismissPi = buildReceiverActionPendingIntent(
            context, JoraaConstants.ACTION_DISMISS, doseKey, 100_000
        )

        val title = if (phase == 0) {
            "حان موعد: $medName"
        } else {
            "تذكير: هل أخذت $medName؟"
        }
        val content = if (phase == 0) {
            "$medDose • ميعاد ${formatArabicTime(scheduledTime)}"
        } else {
            "$medDose • أكد أخذ الجرعة لإيقاف التكرار"
        }

        val builder = NotificationCompat.Builder(context, JoraaConstants.CHANNEL_ID_ALARM)
            .setSmallIcon(R.drawable.ic_stat_joraa)
            .setContentTitle(title)
            .setContentText(content)
            .setStyle(NotificationCompat.BigTextStyle().bigText(content))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setColor(0xFF1976D2.toInt())
            .setContentIntent(fullScreenPi)
            .setFullScreenIntent(fullScreenPi, true)
            .setDeleteIntent(dismissPi)

        if (phase == 0) {
            val stopPi = buildReceiverActionPendingIntent(
                context, JoraaConstants.ACTION_STOP_SOUND, doseKey, 200_000
            )
            builder.addAction(0, "إيقاف الصوت", stopPi)
        } else {
            val takenPi = buildReceiverActionPendingIntent(
                context, JoraaConstants.ACTION_TAKEN, doseKey, 300_000
            )
            val notYetPi = buildReceiverActionPendingIntent(
                context, JoraaConstants.ACTION_NOT_YET, doseKey, 400_000
            )
            builder.addAction(0, "أخدته ✓", takenPi)
            builder.addAction(0, "لسه مأخدتوش", notYetPi)
        }

        return builder.build()
    }

    fun postWaitingNotification(
        context: Context,
        dose: DoseRecord,
        nextAtMillis: Long,
        willExpireAtNextDose: Boolean,
    ) {
        ensureNotificationChannels(context)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPi = PendingIntent.getActivity(
            context,
            ((dose.doseKey.hashCode() and 0x0FFFFFFF) % 80_000) + 500_000,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val takenPi = buildReceiverActionPendingIntent(
            context, JoraaConstants.ACTION_TAKEN, dose.doseKey, 300_000
        )

        val cal = Calendar.getInstance().apply { timeInMillis = nextAtMillis }
        val nextTimeStr = formatArabicTime(
            String.format(Locale.US, "%02d:%02d", cal.get(Calendar.HOUR_OF_DAY), cal.get(Calendar.MINUTE))
        )
        val body = if (willExpireAtNextDose) {
            "${dose.medDose} • اضغط \"أخدته\" قبل ميعاد الجرعة التالية ($nextTimeStr)"
        } else {
            "${dose.medDose} • سيعود المنبه الساعة $nextTimeStr"
        }

        val notif = NotificationCompat.Builder(context, JoraaConstants.CHANNEL_ID_WAITING)
            .setSmallIcon(R.drawable.ic_stat_joraa)
            .setContentTitle("بانتظار تأكيد: ${dose.medName}")
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setColor(0xFFD97706.toInt())
            .setContentIntent(openPi)
            .addAction(0, "أخدته ✓", takenPi)
            .build()

        try {
            nm.notify(waitingNotificationId(dose.doseKey), notif)
        } catch (_: SecurityException) {
        }
    }

    fun scheduleTestAlarm(context: Context, delaySeconds: Int = 3) {
        val now = System.currentTimeMillis()
        val triggerAt = now + delaySeconds * 1000L
        val testDose = JoraaDatabase.getInstance(context).createTestDose(triggerAt)
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = JoraaConstants.ACTION_TEST_ALARM
            data = Uri.parse("daleel://test/${Uri.encode(testDose.doseKey)}")
            putExtra(JoraaConstants.EXTRA_DOSE_KEY, testDose.doseKey)
            putExtra(JoraaConstants.EXTRA_MED_NAME, testDose.medName)
            putExtra(JoraaConstants.EXTRA_MED_DOSE, testDose.medDose)
            putExtra(JoraaConstants.EXTRA_SCHEDULED_TIME, testDose.scheduledTime)
        }
        val pi = PendingIntent.getBroadcast(
            context,
            999_123,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        scheduleExact(context, triggerAt, pi)
    }

    fun rescheduleAll(context: Context) {
        val db = JoraaDatabase.getInstance(context)
        val now = System.currentTimeMillis()

        val expired = db.reconcileMissedDoses(now)
        for (key in expired) {
            cancelRepeatForDose(context, key)
            cancelDoseNotifications(context, key)
        }

        db.syncTodayDoses(now)

        for (med in db.getAllMedications()) {
            if (med.enabled) {
                scheduleNextForMedication(context, med, now)
            } else {
                cancelMedicationInitialAlarm(context, med.id)
            }
        }

        val active = db.getActiveDoses().filter { it.medicationId > 0 }
        for (dose in active) {
            val nextAt = dose.nextAlarmAt
            if (nextAt == null || nextAt <= now) {
                scheduleRepeatForDose(context, dose, now + 10_000L)
            } else {
                scheduleRepeatForDose(context, dose, nextAt)
            }
        }

        notifyStateChanged(context, null, "rescheduled")
    }

    fun notifyStateChanged(context: Context, doseKey: String?, reason: String) {
        val intent = Intent(JoraaConstants.ACTION_ALARM_STATE_CHANGED).apply {
            setPackage(context.packageName)
            putExtra(JoraaConstants.EXTRA_DOSE_KEY, doseKey)
            putExtra(JoraaConstants.EXTRA_CLOSE_REASON, reason)
        }
        context.sendBroadcast(intent)
        AlarmEventBus.emitRefresh()
    }

    fun formatArabicTime(hhmm: String): String {
        val parts = hhmm.split(":")
        if (parts.size != 2) return hhmm
        val h24 = parts[0].toIntOrNull() ?: return hhmm
        val m = parts[1].toIntOrNull() ?: return hhmm
        val period = if (h24 < 12) "ص" else "م"
        val h12 = when {
            h24 == 0 -> 12
            h24 > 12 -> h24 - 12
            else -> h24
        }
        return String.format(Locale.US, "%d:%02d %s", h12, m, period)
    }
}

object AlarmEventBus {
    @Volatile
    var listener: (() -> Unit)? = null

    fun emitRefresh() {
        listener?.invoke()
    }
}
