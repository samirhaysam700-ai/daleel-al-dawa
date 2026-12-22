package com.samirhaysam.daleelaldawa

object JoraaConstants {
    const val CHANNEL_ID_ALARM = "daleel_joraa_alarm_channel_v1"
    const val CHANNEL_ID_WAITING = "daleel_joraa_waiting_channel_v1"

    const val NOTIFICATION_ID_ALARM_BASE = 2000
    const val NOTIFICATION_ID_WAITING_BASE = 5000
    const val FOREGROUND_SERVICE_NOTIFICATION_ID = 1001

    const val REPEAT_INTERVAL_MS = 5L * 60L * 1000L // 5 minutes
    const val TEST_MEDICATION_ID = -1L

    const val ACTION_ALARM_INITIAL = "com.samirhaysam.daleelaldawa.ACTION_ALARM_INITIAL"
    const val ACTION_ALARM_REPEAT = "com.samirhaysam.daleelaldawa.ACTION_ALARM_REPEAT"
    const val ACTION_START_RING = "com.samirhaysam.daleelaldawa.ACTION_START_RING"
    const val ACTION_STOP_SOUND = "com.samirhaysam.daleelaldawa.ACTION_STOP_SOUND"
    const val ACTION_NOT_YET = "com.samirhaysam.daleelaldawa.ACTION_NOT_YET"
    const val ACTION_DISMISS = "com.samirhaysam.daleelaldawa.ACTION_DISMISS"
    const val ACTION_TAKEN = "com.samirhaysam.daleelaldawa.ACTION_TAKEN"
    const val ACTION_STOP_IF_MATCH = "com.samirhaysam.daleelaldawa.ACTION_STOP_IF_MATCH"
    const val ACTION_ALARM_STATE_CHANGED = "com.samirhaysam.daleelaldawa.ACTION_ALARM_STATE_CHANGED"
    const val ACTION_TEST_ALARM = "com.samirhaysam.daleelaldawa.ACTION_TEST_ALARM"

    const val EXTRA_DOSE_KEY = "extra_dose_key"
    const val EXTRA_MED_ID = "extra_med_id"
    const val EXTRA_MED_NAME = "extra_med_name"
    const val EXTRA_MED_DOSE = "extra_med_dose"
    const val EXTRA_SCHEDULED_DATE = "extra_scheduled_date"
    const val EXTRA_SCHEDULED_TIME = "extra_scheduled_time"
    const val EXTRA_SCHEDULED_AT = "extra_scheduled_at"
    const val EXTRA_PHASE = "extra_phase" // 0 = initial (Stop Sound), 1 = repeat (Taken / Not Yet)
    const val EXTRA_CLOSE_REASON = "extra_close_reason"

    const val STATUS_UPCOMING = "upcoming"
    const val STATUS_RINGING = "ringing"
    const val STATUS_WAITING_CONFIRM = "waiting_confirm"
    const val STATUS_TAKEN = "taken"
    const val STATUS_MISSED = "missed"
}
