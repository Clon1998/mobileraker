/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

package com.mobileraker.widget

import android.content.Context
import org.json.JSONObject

/**
 * What the home screen widgets show, written by the app (`HomeWidgetService` in Dart).
 * Widgets can not connect to a printer, they only render the last snapshot.
 * Keys must match `HomeWidgetPrinter` in Dart and `WidgetSnapshot` on iOS.
 */
data class WidgetSnapshot(
    /** Widgets are a supporter feature, everyone else gets a hint */
    val supporter: Boolean,
    /** Seconds since epoch */
    val writtenAt: Long,
    /** Primary colors of the app's theme */
    val colorLight: Int,
    val colorDark: Int,
    /** Texts in the app's language */
    val labels: Map<String, String>,
    /** In the order of the app */
    val printers: List<WidgetPrinter>,
) {
    fun label(key: String, fallback: String): String = labels[key] ?: fallback

    /** When the app last had data of the printer. A printer it never reached has no time. */
    fun lastSeen(context: android.content.Context, printer: WidgetPrinter): String =
        if (printer.hasBeenSeen) "${label("last_seen", "Last seen")} ${WidgetFormat.time(context, printer.updatedAt)}"
        else label("open_app", "Open Mobileraker to refresh")

    fun printer(uuid: String?): WidgetPrinter? = uuid?.let { id -> printers.firstOrNull { it.uuid == id } }

    /** The printer a widget without a configured printer shows: the one that matters most right now */
    val mostRelevantPrinter: WidgetPrinter? get() = printers.minByOrNull { it.status.attentionRank }

    /** Printers by what needs attention first, then in the app's order */
    val printersByAttention: List<WidgetPrinter>
        get() = printers.withIndex().sortedWith(compareBy({ it.value.status.attentionRank }, { it.index })).map { it.value }

    companion object {
        const val SUPPORTED_VERSION = 1

        fun parse(json: String): WidgetSnapshot? = runCatching {
            val root = JSONObject(json)
            if (root.optInt("v") != SUPPORTED_VERSION) return null
            val labels = root.optJSONObject("labels")
            val printers = root.optJSONArray("printers")
            WidgetSnapshot(
                supporter = root.optBoolean("supporter"),
                writtenAt = root.optLong("writtenAt"),
                colorLight = root.optLong("colorLight", 0xFF0B3444).toInt(),
                colorDark = root.optLong("colorDark", 0xFF2196F3).toInt(),
                labels = labels?.keys()?.asSequence()?.associateWith { labels.getString(it) } ?: emptyMap(),
                printers = (0 until (printers?.length() ?: 0)).map { WidgetPrinter.parse(printers!!.getJSONObject(it)) },
            )
        }.getOrNull()
    }
}

/** Mirrors `HomeWidgetStatus` in Dart */
enum class WidgetPrinterStatus {
    PRINTING, PAUSED, COMPLETE, CANCELLED, ERROR, STANDBY, STARTUP, SHUTDOWN, OFFLINE;

    /** Lower needs more attention */
    val attentionRank: Int
        get() = when (this) {
            ERROR, SHUTDOWN -> 0
            PAUSED -> 1
            PRINTING -> 2
            COMPLETE, CANCELLED -> 3
            STANDBY, STARTUP -> 4
            OFFLINE -> 5
        }

    val isActive: Boolean get() = this == PRINTING || this == PAUSED

    /**
     * Whether the widgets show the job (file, thumbnail, progress). Idle printers keep the file of their last job,
     * showing it would look like it is still being printed.
     */
    val showsJob: Boolean get() = isActive || this == COMPLETE || this == CANCELLED || this == ERROR

    companion object {
        fun parse(value: String?): WidgetPrinterStatus =
            entries.firstOrNull { it.name.equals(value, ignoreCase = true) } ?: OFFLINE
    }
}

data class WidgetPrinter(
    val uuid: String,
    val name: String,
    val status: WidgetPrinterStatus,
    val statusLabel: String,
    /** Seconds since epoch, when the app last received data of the printer */
    val updatedAt: Long,
    val message: String?,
    val file: String?,
    val progress: Double,
    /** Seconds since epoch */
    val eta: Long?,
    val printDuration: Long,
    val layer: Int?,
    val totalLayers: Int?,
    val nozzle: Double?,
    val nozzleTarget: Double?,
    val bed: Double?,
    val bedTarget: Double?,
) {
    /** The file without its folder and extension */
    val fileTitle: String?
        get() = file?.substringAfterLast('/')?.let { if (it.endsWith(".gcode", ignoreCase = true)) it.dropLast(6) else it }

    /** False for a printer the app never reached */
    val hasBeenSeen: Boolean get() = updatedAt > 0

    /** The data is too old to be trusted: an active print that was not updated for a while */
    fun isOutdated(nowSeconds: Long): Boolean = status.isActive && nowSeconds - updatedAt > OUTDATED_AFTER_SECONDS

    companion object {
        /** Without an update for this long, an active print is shown as outdated */
        const val OUTDATED_AFTER_SECONDS = 15 * 60L

        fun parse(json: JSONObject): WidgetPrinter {
            fun optString(key: String) = if (json.has(key) && !json.isNull(key)) json.getString(key) else null
            fun optDouble(key: String) = if (json.has(key) && !json.isNull(key)) json.getDouble(key) else null
            fun optLong(key: String) = if (json.has(key) && !json.isNull(key)) json.getLong(key) else null
            fun optInt(key: String) = if (json.has(key) && !json.isNull(key)) json.getInt(key) else null

            return WidgetPrinter(
                uuid = json.getString("uuid"),
                name = json.optString("name"),
                status = WidgetPrinterStatus.parse(optString("status")),
                statusLabel = json.optString("statusLabel"),
                updatedAt = json.optLong("updatedAt"),
                message = optString("message"),
                file = optString("file"),
                progress = json.optDouble("progress", 0.0),
                eta = optLong("eta"),
                printDuration = json.optLong("printDuration"),
                layer = optInt("layer"),
                totalLayers = optInt("totalLayers"),
                nozzle = optDouble("nozzle"),
                nozzleTarget = optDouble("nozzleTarget"),
                bed = optDouble("bed"),
                bedTarget = optDouble("bedTarget"),
            )
        }
    }
}

/** Reads and writes the snapshot in the app's SharedPreferences */
object WidgetSnapshotStore {
    private const val PREFERENCES = "mobileraker_home_widgets"
    private const val KEY_SNAPSHOT = "snapshot"

    fun readJson(context: Context): String? =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getString(KEY_SNAPSHOT, null)

    fun read(context: Context): WidgetSnapshot? = readJson(context)?.let(WidgetSnapshot::parse)

    fun write(context: Context, json: String) {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().putString(KEY_SNAPSHOT, json).apply()
    }
}
