package com.samirhaysam.daleelaldawa

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

data class Medication(
    val id: Long,
    val name: String,
    val dose: String,
    val times: List<String>,
    val timeSounds: Map<String, Map<String, Any?>> = emptyMap(),
    val mealTiming: String = "anytime",
    val guidance: String = "",
    val drugImageUrl: String = "",
    val daysMask: Int,
    val startDate: String?,
    val endDate: String?,
    val enabled: Boolean,
    val createdAt: Long,
    val updatedAt: Long,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "name" to name,
        "dose" to dose,
        "times" to times,
        "timeSounds" to timeSounds,
        "mealTiming" to mealTiming,
        "guidance" to guidance,
        "drugImageUrl" to drugImageUrl,
        "daysMask" to daysMask,
        "startDate" to startDate,
        "endDate" to endDate,
        "enabled" to enabled,
        "createdAt" to createdAt,
        "updatedAt" to updatedAt,
    )

    fun isScheduledOnDate(dateStr: String, dayOfWeek: Int): Boolean {
        if (!enabled) return false
        val dayBit = 1 shl (dayOfWeek - 1)
        if ((daysMask and dayBit) == 0) return false
        if (!startDate.isNullOrBlank() && dateStr < startDate) return false
        if (!endDate.isNullOrBlank() && dateStr > endDate) return false
        return times.isNotEmpty()
    }
}

data class DoseRecord(
    val id: Long,
    val doseKey: String,
    val medicationId: Long,
    val medName: String,
    val medDose: String,
    val scheduledDate: String,
    val scheduledTime: String,
    val scheduledAt: Long,
    val status: String,
    val phase: Int,
    val snoozeCount: Int,
    val firstRangAt: Long?,
    val nextAlarmAt: Long?,
    val confirmedAt: Long?,
    val missedAt: Long?,
    val updatedAt: Long,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "doseKey" to doseKey,
        "medicationId" to medicationId,
        "medName" to medName,
        "medDose" to medDose,
        "scheduledDate" to scheduledDate,
        "scheduledTime" to scheduledTime,
        "scheduledAt" to scheduledAt,
        "status" to status,
        "phase" to phase,
        "snoozeCount" to snoozeCount,
        "firstRangAt" to firstRangAt,
        "nextAlarmAt" to nextAlarmAt,
        "confirmedAt" to confirmedAt,
        "missedAt" to missedAt,
        "updatedAt" to updatedAt,
    )
}

class JoraaDatabase private constructor(context: Context) :
    SQLiteOpenHelper(context.applicationContext, DB_NAME, null, DB_VERSION) {

    companion object {
        private const val DB_NAME = "daleel_joraa.db"
        private const val DB_VERSION = 1

        private const val TABLE_MEDS = "medications"
        private const val TABLE_DOSES = "doses"

        @Volatile
        private var instance: JoraaDatabase? = null

        fun getInstance(context: Context): JoraaDatabase {
            return instance ?: synchronized(this) {
                instance ?: JoraaDatabase(context.applicationContext).also { instance = it }
            }
        }

        fun formatDate(millis: Long): String {
            val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            return sdf.format(Date(millis))
        }

        fun formatTime(hour: Int, minute: Int): String =
            String.format(Locale.US, "%02d:%02d", hour, minute)

        fun buildDoseKey(medicationId: Long, dateStr: String, timeStr: String): String =
            "${medicationId}_${dateStr}_${timeStr}"

        fun normalizeTimes(times: List<String>): List<String> {
            return times
                .mapNotNull { raw ->
                    val parts = raw.trim().split(":")
                    if (parts.size != 2) return@mapNotNull null
                    val h = parts[0].toIntOrNull() ?: return@mapNotNull null
                    val m = parts[1].toIntOrNull() ?: return@mapNotNull null
                    if (h !in 0..23 || m !in 0..59) return@mapNotNull null
                    formatTime(h, m)
                }
                .distinct()
                .sorted()
        }

        fun computeDateTimeMillis(dateStr: String, timeStr: String): Long? {
            val dParts = dateStr.split("-")
            val tParts = timeStr.split(":")
            if (dParts.size != 3 || tParts.size != 2) return null
            val year = dParts[0].toIntOrNull() ?: return null
            val month = dParts[1].toIntOrNull() ?: return null
            val day = dParts[2].toIntOrNull() ?: return null
            val hour = tParts[0].toIntOrNull() ?: return null
            val minute = tParts[1].toIntOrNull() ?: return null
            val cal = Calendar.getInstance()
            cal.clear()
            cal.set(year, month - 1, day, hour, minute, 0)
            cal.set(Calendar.MILLISECOND, 0)
            return cal.timeInMillis
        }
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE $TABLE_MEDS (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                dose TEXT NOT NULL,
                times_json TEXT NOT NULL,
                time_sounds_json TEXT,
                meal_timing TEXT NOT NULL DEFAULT 'anytime',
                guidance TEXT NOT NULL DEFAULT '',
                drug_image_url TEXT NOT NULL DEFAULT '',
                days_mask INTEGER NOT NULL DEFAULT 127,
                start_date TEXT,
                end_date TEXT,
                enabled INTEGER NOT NULL DEFAULT 1,
                deleted INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
            )
            """.trimIndent()
        )

        db.execSQL(
            """
            CREATE TABLE $TABLE_DOSES (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                dose_key TEXT NOT NULL UNIQUE,
                medication_id INTEGER NOT NULL,
                med_name TEXT NOT NULL,
                med_dose TEXT NOT NULL,
                scheduled_date TEXT NOT NULL,
                scheduled_time TEXT NOT NULL,
                scheduled_at INTEGER NOT NULL,
                status TEXT NOT NULL,
                phase INTEGER NOT NULL DEFAULT 0,
                snooze_count INTEGER NOT NULL DEFAULT 0,
                first_rang_at INTEGER,
                next_alarm_at INTEGER,
                confirmed_at INTEGER,
                missed_at INTEGER,
                updated_at INTEGER NOT NULL
            )
            """.trimIndent()
        )

        db.execSQL("CREATE INDEX IF NOT EXISTS idx_doses_date ON $TABLE_DOSES(scheduled_date, scheduled_at)")
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_doses_med_status ON $TABLE_DOSES(medication_id, status)")
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_doses_status_at ON $TABLE_DOSES(status, scheduled_at DESC)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // Non-destructive future migrations go here
    }

    fun getAllMedications(): List<Medication> {
        val list = mutableListOf<Medication>()
        readableDatabase.rawQuery(
            "SELECT * FROM $TABLE_MEDS WHERE deleted = 0 ORDER BY enabled DESC, name COLLATE NOCASE ASC",
            null
        ).use { c ->
            while (c.moveToNext()) list.add(cursorToMedication(c))
        }
        return list
    }

    fun getMedication(id: Long): Medication? {
        readableDatabase.rawQuery(
            "SELECT * FROM $TABLE_MEDS WHERE id = ? AND deleted = 0",
            arrayOf(id.toString())
        ).use { c ->
            return if (c.moveToFirst()) cursorToMedication(c) else null
        }
    }

    fun saveMedication(
        id: Long?,
        name: String,
        dose: String,
        times: List<String>,
        timeSounds: Map<String, Map<String, Any?>> = emptyMap(),
        mealTiming: String = "anytime",
        guidance: String = "",
        drugImageUrl: String = "",
        daysMask: Int,
        startDate: String?,
        endDate: String?,
        enabled: Boolean,
    ): Medication {
        val cleanName = name.trim()
        val cleanDose = dose.trim()
        val cleanTimes = normalizeTimes(times)
        val cleanStart = startDate?.trim()?.takeIf { it.isNotEmpty() }
        val cleanEnd = endDate?.trim()?.takeIf { it.isNotEmpty() }
        val now = System.currentTimeMillis()
        val timesJson = JSONArray(cleanTimes).toString()
        val soundsObj = JSONObject()
        for ((t, snd) in timeSounds) {
            if (t in cleanTimes && snd["type"] != "global") {
                soundsObj.put(t, JSONObject(AlarmSoundPrefs.sanitizeSoundMap(snd)))
            }
        }
        val soundsJson = if (soundsObj.length() > 0) soundsObj.toString() else null

        val values = ContentValues().apply {
            put("name", cleanName)
            put("dose", cleanDose)
            put("times_json", timesJson)
            if (soundsJson != null) put("time_sounds_json", soundsJson) else putNull("time_sounds_json")
            put("meal_timing", mealTiming.ifBlank { "anytime" })
            put("guidance", guidance.trim())
            put("drug_image_url", drugImageUrl.trim())
            put("days_mask", daysMask)
            if (cleanStart != null) put("start_date", cleanStart) else putNull("start_date")
            if (cleanEnd != null) put("end_date", cleanEnd) else putNull("end_date")
            put("enabled", if (enabled) 1 else 0)
            put("deleted", 0)
            put("updated_at", now)
        }

        val finalId: Long
        val db = writableDatabase
        db.beginTransaction()
        try {
            if (id != null && id > 0) {
                db.update(TABLE_MEDS, values, "id = ?", arrayOf(id.toString()))
                finalId = id
                db.delete(
                    TABLE_DOSES,
                    "medication_id = ? AND status = ?",
                    arrayOf(finalId.toString(), JoraaConstants.STATUS_UPCOMING)
                )
            } else {
                values.put("created_at", now)
                finalId = db.insertOrThrow(TABLE_MEDS, null, values)
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }

        syncTodayDoses(now)
        return getMedication(finalId)!!
    }

    fun toggleMedication(id: Long, enabled: Boolean): Medication? {
        val db = writableDatabase
        val now = System.currentTimeMillis()
        val values = ContentValues().apply {
            put("enabled", if (enabled) 1 else 0)
            put("updated_at", now)
        }
        db.update(TABLE_MEDS, values, "id = ? AND deleted = 0", arrayOf(id.toString()))
        if (!enabled) {
            db.delete(
                TABLE_DOSES,
                "medication_id = ? AND status = ?",
                arrayOf(id.toString(), JoraaConstants.STATUS_UPCOMING)
            )
        } else {
            syncTodayDoses(now)
        }
        return getMedication(id)
    }

    fun deleteMedication(id: Long): List<String> {
        val activeKeys = mutableListOf<String>()
        val now = System.currentTimeMillis()
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.rawQuery(
                "SELECT dose_key FROM $TABLE_DOSES WHERE medication_id = ? AND status IN (?, ?)",
                arrayOf(
                    id.toString(),
                    JoraaConstants.STATUS_RINGING,
                    JoraaConstants.STATUS_WAITING_CONFIRM
                )
            ).use { c ->
                while (c.moveToNext()) activeKeys.add(c.getString(0))
            }
            db.delete(
                TABLE_DOSES,
                "medication_id = ? AND status IN (?, ?, ?)",
                arrayOf(
                    id.toString(),
                    JoraaConstants.STATUS_UPCOMING,
                    JoraaConstants.STATUS_RINGING,
                    JoraaConstants.STATUS_WAITING_CONFIRM
                )
            )
            val tombstone = ContentValues().apply {
                put("deleted", 1)
                put("enabled", 0)
                put("updated_at", now)
            }
            db.update(TABLE_MEDS, tombstone, "id = ?", arrayOf(id.toString()))
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return activeKeys
    }

    data class ScheduledSlot(
        val dateStr: String,
        val timeStr: String,
        val millis: Long,
    )

    fun findNextScheduledSlot(med: Medication, afterMillis: Long): ScheduledSlot? {
        if (!med.enabled || med.times.isEmpty() || med.daysMask == 0) return null

        val cal = Calendar.getInstance()
        cal.timeInMillis = afterMillis
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)

        if (!med.startDate.isNullOrBlank()) {
            val todayStr = formatDate(cal.timeInMillis)
            if (med.startDate > todayStr) {
                val startMillis = computeDateTimeMillis(med.startDate, "00:00")
                if (startMillis != null && startMillis > cal.timeInMillis) {
                    cal.timeInMillis = startMillis
                }
            }
        }

        for (dayOffset in 0..400) {
            val dateStr = formatDate(cal.timeInMillis)
            if (!med.endDate.isNullOrBlank() && dateStr > med.endDate) return null

            val dayOfWeek = cal.get(Calendar.DAY_OF_WEEK)
            if (med.isScheduledOnDate(dateStr, dayOfWeek)) {
                for (timeStr in med.times) {
                    val slotMillis = computeDateTimeMillis(dateStr, timeStr) ?: continue
                    if (slotMillis > afterMillis) {
                        return ScheduledSlot(dateStr, timeStr, slotMillis)
                    }
                }
            }
            cal.add(Calendar.DAY_OF_MONTH, 1)
        }
        return null
    }

    fun syncTodayDoses(nowMillis: Long = System.currentTimeMillis()) {
        val cal = Calendar.getInstance().apply { timeInMillis = nowMillis }
        val todayStr = formatDate(nowMillis)
        val dayOfWeek = cal.get(Calendar.DAY_OF_WEEK)
        val meds = getAllMedications().filter { it.isScheduledOnDate(todayStr, dayOfWeek) }

        val db = writableDatabase
        db.beginTransaction()
        try {
            for (med in meds) {
                for (timeStr in med.times) {
                    val scheduledAt = computeDateTimeMillis(todayStr, timeStr) ?: continue
                    if (scheduledAt < med.updatedAt && scheduledAt < nowMillis - 60_000L) continue

                    val doseKey = buildDoseKey(med.id, todayStr, timeStr)
                    val values = ContentValues().apply {
                        put("dose_key", doseKey)
                        put("medication_id", med.id)
                        put("med_name", med.name)
                        put("med_dose", med.dose)
                        put("scheduled_date", todayStr)
                        put("scheduled_time", timeStr)
                        put("scheduled_at", scheduledAt)
                        put("status", JoraaConstants.STATUS_UPCOMING)
                        put("phase", 0)
                        put("snooze_count", 0)
                        put("updated_at", nowMillis)
                    }
                    db.insertWithOnConflict(TABLE_DOSES, null, values, SQLiteDatabase.CONFLICT_IGNORE)
                }
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    fun ensureDoseExists(
        medicationId: Long,
        medName: String,
        medDose: String,
        scheduledDate: String,
        scheduledTime: String,
        scheduledAt: Long,
        nowMillis: Long = System.currentTimeMillis(),
    ): DoseRecord {
        val doseKey = buildDoseKey(medicationId, scheduledDate, scheduledTime)
        val existing = getDoseByKey(doseKey)
        if (existing != null) return existing

        val values = ContentValues().apply {
            put("dose_key", doseKey)
            put("medication_id", medicationId)
            put("med_name", medName)
            put("med_dose", medDose)
            put("scheduled_date", scheduledDate)
            put("scheduled_time", scheduledTime)
            put("scheduled_at", scheduledAt)
            put("status", JoraaConstants.STATUS_UPCOMING)
            put("phase", 0)
            put("snooze_count", 0)
            put("updated_at", nowMillis)
        }
        writableDatabase.insertWithOnConflict(
            TABLE_DOSES,
            null,
            values,
            SQLiteDatabase.CONFLICT_IGNORE
        )
        return getDoseByKey(doseKey)!!
    }

    fun createTestDose(nowMillis: Long = System.currentTimeMillis()): DoseRecord {
        val doseKey = "test_${nowMillis}"
        val dateStr = formatDate(nowMillis)
        val cal = Calendar.getInstance().apply { timeInMillis = nowMillis }
        val timeStr = formatTime(cal.get(Calendar.HOUR_OF_DAY), cal.get(Calendar.MINUTE))
        val values = ContentValues().apply {
            put("dose_key", doseKey)
            put("medication_id", JoraaConstants.TEST_MEDICATION_ID)
            put("med_name", "تجربة منبه الجرعات")
            put("med_dose", "قرص تجريبي • بعد الأكل — لا يُحفظ في السجل")
            put("scheduled_date", dateStr)
            put("scheduled_time", timeStr)
            put("scheduled_at", nowMillis)
            put("status", JoraaConstants.STATUS_UPCOMING)
            put("phase", 0)
            put("snooze_count", 0)
            put("updated_at", nowMillis)
        }
        writableDatabase.insertWithOnConflict(
            TABLE_DOSES,
            null,
            values,
            SQLiteDatabase.CONFLICT_REPLACE
        )
        return getDoseByKey(doseKey)!!
    }

    fun deleteTestDoseIfTest(doseKey: String) {
        if (doseKey.startsWith("test_")) {
            writableDatabase.delete(TABLE_DOSES, "dose_key = ?", arrayOf(doseKey))
        }
    }

    fun getDoseByKey(doseKey: String): DoseRecord? {
        readableDatabase.rawQuery(
            "SELECT * FROM $TABLE_DOSES WHERE dose_key = ?",
            arrayOf(doseKey)
        ).use { c ->
            return if (c.moveToFirst()) cursorToDose(c) else null
        }
    }

    fun getTodayDoses(nowMillis: Long = System.currentTimeMillis()): List<DoseRecord> {
        reconcileMissedDoses(nowMillis)
        syncTodayDoses(nowMillis)
        val todayStr = formatDate(nowMillis)
        val list = mutableListOf<DoseRecord>()
        readableDatabase.rawQuery(
            """
            SELECT * FROM $TABLE_DOSES
            WHERE medication_id > 0 AND (
                scheduled_date = ?
                OR status IN (?, ?)
            )
            ORDER BY scheduled_at ASC
            """.trimIndent(),
            arrayOf(todayStr, JoraaConstants.STATUS_RINGING, JoraaConstants.STATUS_WAITING_CONFIRM)
        ).use { c ->
            while (c.moveToNext()) list.add(cursorToDose(c))
        }
        return list.sortedBy { it.scheduledAt }
    }

    fun getHistoryDoses(filterStatus: String? = null, nowMillis: Long = System.currentTimeMillis()): List<DoseRecord> {
        reconcileMissedDoses(nowMillis)
        val list = mutableListOf<DoseRecord>()
        val query: String
        val args: Array<String>
        when (filterStatus) {
            JoraaConstants.STATUS_TAKEN -> {
                query = "SELECT * FROM $TABLE_DOSES WHERE medication_id > 0 AND status = ? ORDER BY scheduled_at DESC LIMIT 500"
                args = arrayOf(JoraaConstants.STATUS_TAKEN)
            }
            JoraaConstants.STATUS_MISSED -> {
                query = "SELECT * FROM $TABLE_DOSES WHERE medication_id > 0 AND status = ? ORDER BY scheduled_at DESC LIMIT 500"
                args = arrayOf(JoraaConstants.STATUS_MISSED)
            }
            else -> {
                query = "SELECT * FROM $TABLE_DOSES WHERE medication_id > 0 AND status IN (?, ?) ORDER BY scheduled_at DESC LIMIT 500"
                args = arrayOf(JoraaConstants.STATUS_TAKEN, JoraaConstants.STATUS_MISSED)
            }
        }
        readableDatabase.rawQuery(query, args).use { c ->
            while (c.moveToNext()) list.add(cursorToDose(c))
        }
        return list
    }

    fun getActiveDoses(): List<DoseRecord> {
        val list = mutableListOf<DoseRecord>()
        readableDatabase.rawQuery(
            "SELECT * FROM $TABLE_DOSES WHERE status IN (?, ?) ORDER BY scheduled_at ASC",
            arrayOf(JoraaConstants.STATUS_RINGING, JoraaConstants.STATUS_WAITING_CONFIRM)
        ).use { c ->
            while (c.moveToNext()) list.add(cursorToDose(c))
        }
        return list
    }

    fun markDoseRinging(doseKey: String, phase: Int, nowMillis: Long = System.currentTimeMillis()): Boolean {
        val current = getDoseByKey(doseKey) ?: return false
        if (current.status == JoraaConstants.STATUS_TAKEN || current.status == JoraaConstants.STATUS_MISSED) {
            return false
        }
        val values = ContentValues().apply {
            put("status", JoraaConstants.STATUS_RINGING)
            put("phase", phase)
            if (current.firstRangAt == null) put("first_rang_at", nowMillis)
            putNull("next_alarm_at")
            put("updated_at", nowMillis)
        }
        val updated = writableDatabase.update(
            TABLE_DOSES,
            values,
            "dose_key = ? AND status NOT IN (?, ?)",
            arrayOf(doseKey, JoraaConstants.STATUS_TAKEN, JoraaConstants.STATUS_MISSED)
        )
        return updated > 0
    }

    fun markDoseWaitingConfirm(
        doseKey: String,
        nextAlarmAt: Long?,
        incrementSnooze: Boolean,
        nowMillis: Long = System.currentTimeMillis(),
    ): Boolean {
        val current = getDoseByKey(doseKey) ?: return false
        if (current.status == JoraaConstants.STATUS_TAKEN || current.status == JoraaConstants.STATUS_MISSED) {
            return false
        }
        val values = ContentValues().apply {
            put("status", JoraaConstants.STATUS_WAITING_CONFIRM)
            put("phase", 1)
            if (current.firstRangAt == null) put("first_rang_at", nowMillis)
            if (nextAlarmAt != null) put("next_alarm_at", nextAlarmAt) else putNull("next_alarm_at")
            if (incrementSnooze) put("snooze_count", current.snoozeCount + 1)
            put("updated_at", nowMillis)
        }
        val updated = writableDatabase.update(
            TABLE_DOSES,
            values,
            "dose_key = ? AND status NOT IN (?, ?)",
            arrayOf(doseKey, JoraaConstants.STATUS_TAKEN, JoraaConstants.STATUS_MISSED)
        )
        return updated > 0
    }

    fun markDoseTaken(doseKey: String, nowMillis: Long = System.currentTimeMillis()): Boolean {
        if (doseKey.startsWith("test_")) {
            deleteTestDoseIfTest(doseKey)
            return true
        }
        val values = ContentValues().apply {
            put("status", JoraaConstants.STATUS_TAKEN)
            put("confirmed_at", nowMillis)
            putNull("next_alarm_at")
            put("updated_at", nowMillis)
        }
        val updated = writableDatabase.update(
            TABLE_DOSES,
            values,
            "dose_key = ? AND status NOT IN (?, ?)",
            arrayOf(doseKey, JoraaConstants.STATUS_TAKEN, JoraaConstants.STATUS_MISSED)
        )
        return updated > 0
    }

    fun markDoseMissed(doseKey: String, nowMillis: Long = System.currentTimeMillis()): Boolean {
        if (doseKey.startsWith("test_")) {
            deleteTestDoseIfTest(doseKey)
            return true
        }
        val values = ContentValues().apply {
            put("status", JoraaConstants.STATUS_MISSED)
            put("missed_at", nowMillis)
            putNull("next_alarm_at")
            put("updated_at", nowMillis)
        }
        val updated = writableDatabase.update(
            TABLE_DOSES,
            values,
            "dose_key = ? AND status NOT IN (?, ?)",
            arrayOf(doseKey, JoraaConstants.STATUS_TAKEN, JoraaConstants.STATUS_MISSED)
        )
        return updated > 0
    }

    fun markEarlierUnconfirmedAsMissed(
        medicationId: Long,
        beforeMillis: Long,
        nowMillis: Long = System.currentTimeMillis(),
    ): List<String> {
        if (medicationId <= 0) return emptyList()
        val keys = mutableListOf<String>()
        readableDatabase.rawQuery(
            """
            SELECT dose_key FROM $TABLE_DOSES
            WHERE medication_id = ? AND scheduled_at < ? AND status IN (?, ?)
            """.trimIndent(),
            arrayOf(
                medicationId.toString(),
                beforeMillis.toString(),
                JoraaConstants.STATUS_RINGING,
                JoraaConstants.STATUS_WAITING_CONFIRM
            )
        ).use { c ->
            while (c.moveToNext()) keys.add(c.getString(0))
        }
        for (key in keys) {
            markDoseMissed(key, nowMillis)
        }
        return keys
    }

    fun reconcileMissedDoses(nowMillis: Long = System.currentTimeMillis()): List<String> {
        val expiredKeys = mutableListOf<String>()
        val active = getActiveDoses().filter { it.medicationId > 0 }
        for (dose in active) {
            val med = getMedication(dose.medicationId) ?: continue
            val nextSlot = findNextScheduledSlot(med, dose.scheduledAt)
            if (nextSlot != null && nextSlot.millis <= nowMillis) {
                if (markDoseMissed(dose.doseKey, nowMillis)) {
                    expiredKeys.add(dose.doseKey)
                }
            }
        }
        return expiredKeys
    }

    fun getDashboardStats(nowMillis: Long = System.currentTimeMillis()): Map<String, Any> {
        val today = getTodayDoses(nowMillis)
        val totalToday = today.size
        val takenToday = today.count { it.status == JoraaConstants.STATUS_TAKEN }
        val waitingToday = today.count {
            it.status == JoraaConstants.STATUS_WAITING_CONFIRM || it.status == JoraaConstants.STATUS_RINGING
        }
        val upcomingToday = today.count { it.status == JoraaConstants.STATUS_UPCOMING }
        val missedToday = today.count { it.status == JoraaConstants.STATUS_MISSED }

        var totalTakenAll = 0
        var totalMissedAll = 0
        readableDatabase.rawQuery(
            """
            SELECT status, COUNT(*) FROM $TABLE_DOSES
            WHERE medication_id > 0 AND status IN (?, ?)
            GROUP BY status
            """.trimIndent(),
            arrayOf(JoraaConstants.STATUS_TAKEN, JoraaConstants.STATUS_MISSED)
        ).use { c ->
            while (c.moveToNext()) {
                val st = c.getString(0)
                val cnt = c.getInt(1)
                if (st == JoraaConstants.STATUS_TAKEN) totalTakenAll = cnt
                if (st == JoraaConstants.STATUS_MISSED) totalMissedAll = cnt
            }
        }

        val totalResolved = totalTakenAll + totalMissedAll
        val adherencePercent = if (totalResolved > 0) {
            ((totalTakenAll * 100.0) / totalResolved).toInt()
        } else {
            100
        }

        return mapOf(
            "totalToday" to totalToday,
            "takenToday" to takenToday,
            "waitingToday" to waitingToday,
            "upcomingToday" to upcomingToday,
            "missedToday" to missedToday,
            "totalTakenAll" to totalTakenAll,
            "totalMissedAll" to totalMissedAll,
            "adherencePercent" to adherencePercent,
        )
    }

    private fun cursorToMedication(c: Cursor): Medication {
        val timesArr = JSONArray(c.getString(c.getColumnIndexOrThrow("times_json")))
        val times = mutableListOf<String>()
        for (i in 0 until timesArr.length()) {
            times.add(timesArr.getString(i))
        }
        val timeSoundsMap = mutableMapOf<String, Map<String, Any?>>()
        val tsIdx = c.getColumnIndex("time_sounds_json")
        if (tsIdx >= 0 && !c.isNull(tsIdx)) {
            val rawTs = c.getString(tsIdx)
            if (!rawTs.isNullOrBlank()) {
                try {
                    val obj = JSONObject(rawTs)
                    obj.keys().forEach { key ->
                        val child = obj.optJSONObject(key)
                        if (child != null) {
                            val inner = mutableMapOf<String, Any?>()
                            child.keys().forEach { ck -> inner[ck] = child.opt(ck) }
                            timeSoundsMap[key] = inner
                        }
                    }
                } catch (_: Exception) {
                }
            }
        }
        val startIdx = c.getColumnIndexOrThrow("start_date")
        val endIdx = c.getColumnIndexOrThrow("end_date")
        val mealIdx = c.getColumnIndex("meal_timing")
        val guidIdx = c.getColumnIndex("guidance")
        val imgIdx = c.getColumnIndex("drug_image_url")
        return Medication(
            id = c.getLong(c.getColumnIndexOrThrow("id")),
            name = c.getString(c.getColumnIndexOrThrow("name")),
            dose = c.getString(c.getColumnIndexOrThrow("dose")),
            times = times.sorted(),
            timeSounds = timeSoundsMap,
            mealTiming = if (mealIdx >= 0 && !c.isNull(mealIdx)) c.getString(mealIdx) else "anytime",
            guidance = if (guidIdx >= 0 && !c.isNull(guidIdx)) c.getString(guidIdx) else "",
            drugImageUrl = if (imgIdx >= 0 && !c.isNull(imgIdx)) c.getString(imgIdx) else "",
            daysMask = c.getInt(c.getColumnIndexOrThrow("days_mask")),
            startDate = if (c.isNull(startIdx)) null else c.getString(startIdx),
            endDate = if (c.isNull(endIdx)) null else c.getString(endIdx),
            enabled = c.getInt(c.getColumnIndexOrThrow("enabled")) == 1,
            createdAt = c.getLong(c.getColumnIndexOrThrow("created_at")),
            updatedAt = c.getLong(c.getColumnIndexOrThrow("updated_at")),
        )
    }

    private fun cursorToDose(c: Cursor): DoseRecord {
        fun optLong(col: String): Long? {
            val idx = c.getColumnIndexOrThrow(col)
            return if (c.isNull(idx)) null else c.getLong(idx)
        }
        return DoseRecord(
            id = c.getLong(c.getColumnIndexOrThrow("id")),
            doseKey = c.getString(c.getColumnIndexOrThrow("dose_key")),
            medicationId = c.getLong(c.getColumnIndexOrThrow("medication_id")),
            medName = c.getString(c.getColumnIndexOrThrow("med_name")),
            medDose = c.getString(c.getColumnIndexOrThrow("med_dose")),
            scheduledDate = c.getString(c.getColumnIndexOrThrow("scheduled_date")),
            scheduledTime = c.getString(c.getColumnIndexOrThrow("scheduled_time")),
            scheduledAt = c.getLong(c.getColumnIndexOrThrow("scheduled_at")),
            status = c.getString(c.getColumnIndexOrThrow("status")),
            phase = c.getInt(c.getColumnIndexOrThrow("phase")),
            snoozeCount = c.getInt(c.getColumnIndexOrThrow("snooze_count")),
            firstRangAt = optLong("first_rang_at"),
            nextAlarmAt = optLong("next_alarm_at"),
            confirmedAt = optLong("confirmed_at"),
            missedAt = optLong("missed_at"),
            updatedAt = c.getLong(c.getColumnIndexOrThrow("updated_at")),
        )
    }
}
