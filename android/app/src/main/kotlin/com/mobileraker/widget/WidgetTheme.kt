/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

package com.mobileraker.widget

import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.RectF
import android.text.format.DateFormat
import android.text.format.DateUtils
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.core.graphics.ColorUtils
import java.util.Date
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Colors of the home widgets. Derived from the app's theme, so they look like Mobileraker and follow custom themes:
 * dark widgets sit on a deep shade of the theme's primary color, light ones on a white surface tinted with it.
 * Same rules as `WidgetPalette` on iOS.
 */
class WidgetPalette(snapshot: WidgetSnapshot?, val dark: Boolean) {
    private val primaryLight = snapshot?.colorLight ?: 0xFF0B3444.toInt()
    private val primaryDark = snapshot?.colorDark ?: 0xFF2196F3.toInt()

    val accent = Color(if (dark) primaryDark else primaryLight)
    val background: Color
    val surface: Color
    val track: Color
    val text: Color
    val secondaryText: Color

    init {
        if (dark) {
            val base = deepShade(primaryLight)
            background = Color(base)
            surface = Color(ColorUtils.blendARGB(base, android.graphics.Color.WHITE, 0.08f))
            track = Color.White.copy(alpha = 0.16f)
            text = Color.White
            secondaryText = Color.White.copy(alpha = 0.66f)
        } else {
            background = Color(ColorUtils.blendARGB(android.graphics.Color.WHITE, primaryLight, 0.03f))
            surface = Color(ColorUtils.blendARGB(android.graphics.Color.WHITE, primaryLight, 0.08f))
            track = Color(ColorUtils.blendARGB(android.graphics.Color.WHITE, primaryLight, 0.14f))
            text = Color(0xFF12202A)
            secondaryText = Color(0xFF52626D)
        }
    }

    fun color(status: WidgetPrinterStatus): Color = when (status) {
        WidgetPrinterStatus.PRINTING -> accent
        WidgetPrinterStatus.PAUSED -> Color(if (dark) 0xFFF29A1F else 0xFFB86400)
        WidgetPrinterStatus.COMPLETE -> Color(if (dark) 0xFF3DBA6A else 0xFF1F8A47)
        WidgetPrinterStatus.ERROR, WidgetPrinterStatus.SHUTDOWN -> Color(if (dark) 0xFFE5483B else 0xFFC62828)
        else -> secondaryText
    }

    companion object {
        fun of(context: Context, snapshot: WidgetSnapshot?): WidgetPalette {
            val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            return WidgetPalette(snapshot, night == Configuration.UI_MODE_NIGHT_YES)
        }

        /** A dark, slightly desaturated shade that keeps the hue, e.g. the navy of Mobileraker's theme */
        private fun deepShade(color: Int): Int {
            val hsv = FloatArray(3)
            android.graphics.Color.colorToHSV(color, hsv)
            hsv[1] = min(hsv[1], 0.7f)
            hsv[2] = min(hsv[2], 0.24f)
            return android.graphics.Color.HSVToColor(hsv)
        }
    }
}

/** Texts and formats shared by the widgets */
object WidgetFormat {
    fun nowSeconds() = System.currentTimeMillis() / 1000

    fun duration(seconds: Long): String {
        val minutes = max(seconds / 60, 1)
        val hours = minutes / 60
        return if (hours > 0) "${hours}h ${minutes % 60}m" else "${minutes}m"
    }

    /** The time, with the weekday if it is not today */
    fun time(context: Context, seconds: Long): String {
        val millis = seconds * 1000
        val time = DateFormat.getTimeFormat(context).format(Date(millis))
        return if (DateUtils.isToday(millis)) time else "${DateFormat.format("EEE", millis)} $time"
    }

    fun percent(progress: Double) = "${(progress.coerceIn(0.0, 1.0) * 100).toInt()}%"

    fun temperature(value: Double?) = value?.let { "${it.roundToInt()}°" } ?: "–"

    /** A target of 0 means the heater is off */
    fun temperature(value: Double?, target: Double?): String =
        if (target == null || target <= 0) temperature(value) else "${temperature(value)} / ${target.roundToInt()}°"
}

/**
 * Glance has no determinate circular progress, so the ring is drawn into a bitmap.
 * [progress] null draws the track only, dashed for printers that can not be reached.
 */
fun progressRingBitmap(sizePx: Int, strokePx: Float, progress: Float?, color: Color, track: Color, dashed: Boolean): Bitmap {
    val bitmap = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    val inset = strokePx / 2
    val bounds = RectF(inset, inset, sizePx - inset, sizePx - inset)
    val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = strokePx
        strokeCap = Paint.Cap.ROUND
    }
    paint.color = track.toArgb()
    if (dashed) paint.pathEffect = DashPathEffect(floatArrayOf(strokePx * 0.6f, strokePx), 0f)
    canvas.drawArc(bounds, 0f, 360f, false, paint)
    if (progress != null && progress > 0f) {
        paint.pathEffect = null
        paint.color = color.toArgb()
        canvas.drawArc(bounds, -90f, 360f * progress.coerceIn(0f, 1f), false, paint)
    }
    return bitmap
}
