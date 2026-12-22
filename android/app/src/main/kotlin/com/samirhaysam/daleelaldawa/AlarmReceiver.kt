package com.samirhaysam.daleelaldawa

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat

class AlarmReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val db = JoraaDatabase.getInstance(context)
        val now = System.currentTimeMillis()

        when (intent.action) {
            JoraaConstants.ACTION_ALARM_INITIAL -> {
                val medId = intent.getLongExtra(JoraaConstants.EXTRA_MED_ID, -1L)
                val dateStr = intent.getStringExtra(JoraaConstants.EXTRA_SCHEDULED_DATE) ?: return
                val timeStr = intent.getStringExtra(JoraaConstants.EXTRA_SCHEDULED_TIME) ?: return
                val scheduledAt = intent.getLongExtra(JoraaConstants.EXTRA_SCHEDULED_AT, now)

                val med = db.getMedication(medId) ?: return
                if (!med.enabled) return

                // Always schedule the next dose of this medication right away so the chain never breaks
                AlarmScheduler.scheduleNextForMedication(context, med, scheduledAt)

                // Mark any earlier unconfirmed doses of the SAME medication as MISSED
                val earlierMissed = db.markEarlierUnconfirmedAsMissed(medId, scheduledAt, now)
                for (oldKey in earlierMissed) {
                    AlarmScheduler.cancelRepeatForDose(context, oldKey)
                    AlarmScheduler.cancelDoseNotifications(context, oldKey)
                }
                if (earlierMissed.isNotEmpty()) {
                    AlarmForegroundService.stopMultipleDoses(earlierMissed)
                    AlarmScheduler.notifyStateChanged(context, earlierMissed.first(), "missed")
                }

                val dose = db.ensureDoseExists(
                    medicationId = med.id,
                    medName = med.name,
                    medDose = med.dose,
                    scheduledDate = dateStr,
                    scheduledTime = timeStr,
                    scheduledAt = scheduledAt,
                    nowMillis = now,
                )

                if (dose.status == JoraaConstants.STATUS_TAKEN ||
                    dose.status == JoraaConstants.STATUS_MISSED
                ) {
                    return
                }

                db.markDoseRinging(dose.doseKey, phase = 0, nowMillis = now)
                startRingingService(context, dose.doseKey, med.name, med.dose, timeStr, phase = 0)
            }

            JoraaConstants.ACTION_ALARM_REPEAT -> {
                val doseKey = intent.getStringExtra(JoraaConstants.EXTRA_DOSE_KEY) ?: return
                val dose = db.getDoseByKey(doseKey) ?: return

                if (dose.status == JoraaConstants.STATUS_TAKEN ||
                    dose.status == JoraaConstants.STATUS_MISSED
                ) {
                    AlarmScheduler.cancelRepeatForDose(context, doseKey)
                    AlarmScheduler.cancelDoseNotifications(context, doseKey)
                    return
                }

                if (dose.medicationId > 0) {
                    val med = db.getMedication(dose.medicationId)
                    if (med != null) {
                        val nextSlot = db.findNextScheduledSlot(med, dose.scheduledAt)
                        if (nextSlot != null && now >= nextSlot.millis) {
                            db.markDoseMissed(doseKey, now)
                            AlarmScheduler.cancelRepeatForDose(context, doseKey)
                            AlarmScheduler.cancelDoseNotifications(context, doseKey)
                            AlarmForegroundService.stopDoseIfActive(doseKey)
                            AlarmScheduler.notifyStateChanged(context, doseKey, "missed")
                            return
                        }
                    }
                }

                AlarmScheduler.cancelDoseNotifications(context, doseKey)
                db.markDoseRinging(doseKey, phase = 1, nowMillis = now)
                startRingingService(
                    context = context,
                    doseKey = dose.doseKey,
                    medName = dose.medName,
                    medDose = dose.medDose,
                    scheduledTime = dose.scheduledTime,
                    phase = 1,
                )
            }

            JoraaConstants.ACTION_STOP_SOUND -> {
                val doseKey = intent.getStringExtra(JoraaConstants.EXTRA_DOSE_KEY) ?: return
                AlarmForegroundService.stopDoseIfActive(doseKey)
                AlarmScheduler.cancelDoseNotifications(context, doseKey)
                AlarmScheduler.rescheduleRepeatWithCutoff(
                    context = context,
                    doseKey = doseKey,
                    incrementSnooze = false,
                    nowMillis = now,
                )
                AlarmScheduler.notifyStateChanged(context, doseKey, "close_alarm")
            }

            JoraaConstants.ACTION_NOT_YET, JoraaConstants.ACTION_DISMISS -> {
                val doseKey = intent.getStringExtra(JoraaConstants.EXTRA_DOSE_KEY) ?: return
                AlarmForegroundService.stopDoseIfActive(doseKey)
                AlarmScheduler.cancelDoseNotifications(context, doseKey)
                AlarmScheduler.rescheduleRepeatWithCutoff(
                    context = context,
                    doseKey = doseKey,
                    incrementSnooze = true,
                    nowMillis = now,
                )
                AlarmScheduler.notifyStateChanged(context, doseKey, "close_alarm")
            }

            JoraaConstants.ACTION_TAKEN -> {
                val doseKey = intent.getStringExtra(JoraaConstants.EXTRA_DOSE_KEY) ?: return
                db.markDoseTaken(doseKey, now)
                AlarmScheduler.cancelRepeatForDose(context, doseKey)
                AlarmScheduler.cancelDoseNotifications(context, doseKey)
                AlarmForegroundService.stopDoseIfActive(doseKey)
                AlarmScheduler.notifyStateChanged(context, doseKey, "taken")
            }

            JoraaConstants.ACTION_TEST_ALARM -> {
                val doseKey = intent.getStringExtra(JoraaConstants.EXTRA_DOSE_KEY) ?: return
                val medName = intent.getStringExtra(JoraaConstants.EXTRA_MED_NAME) ?: "تجربة منبه الجرعات"
                val medDose = intent.getStringExtra(JoraaConstants.EXTRA_MED_DOSE) ?: "جرعة تجريبية"
                val timeStr = intent.getStringExtra(JoraaConstants.EXTRA_SCHEDULED_TIME) ?: "00:00"
                db.markDoseRinging(doseKey, phase = 0, nowMillis = now)
                startRingingService(context, doseKey, medName, medDose, timeStr, phase = 0)
            }
        }
    }

    private fun startRingingService(
        context: Context,
        doseKey: String,
        medName: String,
        medDose: String,
        scheduledTime: String,
        phase: Int,
    ) {
        val serviceIntent = Intent(context, AlarmForegroundService::class.java).apply {
            action = JoraaConstants.ACTION_START_RING
            putExtra(JoraaConstants.EXTRA_DOSE_KEY, doseKey)
            putExtra(JoraaConstants.EXTRA_MED_NAME, medName)
            putExtra(JoraaConstants.EXTRA_MED_DOSE, medDose)
            putExtra(JoraaConstants.EXTRA_SCHEDULED_TIME, scheduledTime)
            putExtra(JoraaConstants.EXTRA_PHASE, phase)
        }
        ContextCompat.startForegroundService(context, serviceIntent)
    }
}
