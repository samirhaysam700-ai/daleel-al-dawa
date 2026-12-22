package com.samirhaysam.daleelaldawa

import android.content.Context
import android.database.Cursor
import android.media.RingtoneManager
import android.net.Uri
import android.provider.OpenableColumns
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

data class BuiltinTone(
    val id: String,
    val label: String,
    val rawName: String,
)

object AlarmSoundPrefs {
    private const val PREFS_NAME = "daleel_joraa_sound_prefs"
    private const val KEY_GLOBAL_SOUND_JSON = "global_sound_json"
    private const val KEY_VIBRATION_ENABLED = "vibration_enabled"
    private const val SOUNDS_DIR_NAME = "joraa_sounds"

    val BUILTIN_TONES = listOf(
        BuiltinTone("bell", "جرس صباحي", "joraa_tone_bell"),
        BuiltinTone("gentle", "تنبيه هادئ", "joraa_tone_gentle"),
        BuiltinTone("classic", "منبه واضح", "joraa_tone_classic"),
    )

    fun getBuiltinTonesList(): List<Map<String, String>> =
        BUILTIN_TONES.map { mapOf("type" to "builtin", "id" to it.id, "label" to it.label) }

    fun isVibrationEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_VIBRATION_ENABLED, true)

    fun setVibrationEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit()
            .putBoolean(KEY_VIBRATION_ENABLED, enabled)
            .apply()
    }

    fun getGlobalSoundMap(context: Context): Map<String, Any?> {
        val raw = prefs(context).getString(KEY_GLOBAL_SOUND_JSON, null)
        return parseSoundJson(raw) ?: mapOf(
            "type" to "default",
            "id" to "default",
            "label" to "النغمة الافتراضية للمنبه",
        )
    }

    fun setGlobalSound(context: Context, soundMap: Map<String, Any?>) {
        val sanitized = sanitizeSoundMap(soundMap)
        val json = JSONObject(sanitized).toString()
        prefs(context).edit()
            .putString(KEY_GLOBAL_SOUND_JSON, json)
            .apply()
    }

    fun isGlobalSoundFileMissing(context: Context): Boolean {
        val g = getGlobalSoundMap(context)
        if (g["type"] != "file") return false
        val id = (g["id"] as? String).orEmpty()
        return !isSoundFilePresent(context, id)
    }

    fun isSoundFilePresent(context: Context, fileId: String): Boolean {
        if (fileId.isBlank()) return false
        val f = File(soundsDir(context), "$fileId.audio")
        return f.exists() && f.length() > 0L
    }

    fun copyPickedAudioFile(context: Context, sourceUri: Uri): Map<String, Any?> {
        val displayName = resolveDisplayName(context, sourceUri) ?: "ملف صوتي مخصص"
        val fileId = "snd_${UUID.randomUUID().toString().replace("-", "").take(12)}"
        val dir = soundsDir(context)
        if (!dir.exists()) dir.mkdirs()

        val destFile = File(dir, "$fileId.audio")
        val tmpFile = File(dir, "$fileId.tmp")

        context.contentResolver.openInputStream(sourceUri)?.use { input ->
            FileOutputStream(tmpFile).use { output ->
                input.copyTo(output)
            }
        } ?: throw IllegalStateException("تعذر قراءة الملف الصوتي المختار")

        if (tmpFile.length() == 0L) {
            tmpFile.delete()
            throw IllegalStateException("الملف الصوتي فارغ")
        }

        if (destFile.exists()) destFile.delete()
        if (!tmpFile.renameTo(destFile)) {
            tmpFile.copyTo(destFile, overwrite = true)
            tmpFile.delete()
        }

        return mapOf(
            "type" to "file",
            "id" to fileId,
            "label" to displayName,
        )
    }

    fun buildRingtoneChoice(context: Context, uri: Uri): Map<String, Any?> {
        val title = try {
            RingtoneManager.getRingtone(context, uri)?.getTitle(context)?.takeIf { it.isNotBlank() }
        } catch (_: Exception) {
            null
        } ?: "نغمة من الموبايل"
        return mapOf(
            "type" to "ringtone",
            "id" to uri.toString(),
            "label" to title,
            "uri" to uri.toString(),
        )
    }

    fun resolveUriForChoice(context: Context, choice: Map<String, Any?>?): Uri? {
        if (choice == null) return null
        return when ((choice["type"] as? String) ?: "") {
            "builtin" -> {
                val id = (choice["id"] as? String).orEmpty()
                val tone = BUILTIN_TONES.firstOrNull { it.id == id } ?: return null
                val resId = context.resources.getIdentifier(tone.rawName, "raw", context.packageName)
                if (resId == 0) null else Uri.parse("android.resource://${context.packageName}/$resId")
            }
            "file" -> {
                val id = (choice["id"] as? String).orEmpty()
                if (isSoundFilePresent(context, id)) {
                    Uri.fromFile(File(soundsDir(context), "$id.audio"))
                } else {
                    null
                }
            }
            "ringtone" -> {
                val raw = ((choice["uri"] as? String) ?: (choice["id"] as? String)).orEmpty()
                if (raw.isNotBlank()) Uri.parse(raw) else null
            }
            else -> null
        }
    }

    fun resolveCandidatesForDose(context: Context, doseKey: String?): List<Uri> {
        val candidates = mutableListOf<Uri>()

        if (!doseKey.isNullOrBlank() && !doseKey.startsWith("test_")) {
            try {
                val db = JoraaDatabase.getInstance(context)
                val dose = db.getDoseByKey(doseKey)
                if (dose != null && dose.medicationId > 0) {
                    val med = db.getMedication(dose.medicationId)
                    val perTime = med?.timeSounds?.get(dose.scheduledTime)
                    if (perTime != null && perTime["type"] != "global") {
                        resolveUriForChoice(context, perTime)?.let { candidates.add(it) }
                    }
                }
            } catch (_: Exception) {
            }
        }

        resolveUriForChoice(context, getGlobalSoundMap(context))?.let { candidates.add(it) }

        listOfNotNull(
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
        ).forEach { candidates.add(it) }

        return candidates.distinct()
    }

    fun toSettingsMap(context: Context): Map<String, Any?> {
        val global = getGlobalSoundMap(context)
        return mapOf(
            "globalSound" to global,
            "vibrationEnabled" to isVibrationEnabled(context),
            "fileMissing" to isGlobalSoundFileMissing(context),
            "builtinTones" to getBuiltinTonesList(),
        )
    }

    fun parseSoundJson(raw: String?): Map<String, Any?>? {
        if (raw.isNullOrBlank()) return null
        return try {
            val obj = JSONObject(raw)
            val map = mutableMapOf<String, Any?>()
            obj.keys().forEach { k -> map[k] = obj.opt(k) }
            map
        } catch (_: Exception) {
            null
        }
    }

    fun sanitizeSoundMap(raw: Map<String, Any?>): Map<String, Any?> {
        val type = (raw["type"] as? String)?.ifBlank { "default" } ?: "default"
        val id = (raw["id"] as? String) ?: type
        val label = (raw["label"] as? String) ?: "النغمة الافتراضية للمنبه"
        val out = mutableMapOf<String, Any?>(
            "type" to type,
            "id" to id,
            "label" to label,
        )
        if (type == "ringtone") {
            val uri = (raw["uri"] as? String) ?: id
            out["uri"] = uri
        }
        return out
    }

    private fun soundsDir(context: Context): File = File(context.filesDir, SOUNDS_DIR_NAME)

    private fun resolveDisplayName(context: Context, uri: Uri): String? {
        var cursor: Cursor? = null
        return try {
            cursor = context.contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null
            )
            if (cursor != null && cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) cursor.getString(idx) else null
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            cursor?.close()
        }
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
}
