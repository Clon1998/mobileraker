/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

package com.mobileraker.widget

import android.content.Context
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Intent
import android.os.SystemClock
import android.widget.RemoteViews
import androidx.compose.ui.graphics.toArgb
import androidx.glance.appwidget.AndroidRemoteViews
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.action.Action
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.LinearProgressIndicator
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.background
import androidx.glance.color.ColorProvider
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider as GlanceColorProvider
import com.mobileraker.MainActivity
import com.mobileraker.R
import androidx.glance.ColorFilter
import androidx.glance.layout.Spacer
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/** Redraws all widgets after the snapshot changed */
object HomeWidgets {
    /** Changed in each widget's state, so Glance composes it again and reads the new snapshot */
    val snapshotVersionKey = longPreferencesKey("snapshot_version")

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    fun updateAll(context: Context, onDone: () -> Unit = {}) {
        val appContext = context.applicationContext
        scope.launch {
            try {
                redrawAll(appContext)
            } finally {
                onDone()
            }
        }
    }

    /** Broadcast of the alarm that redraws the widgets when what they show changes without new data */
    const val ACTION_REFRESH = "com.mobileraker.widget.REFRESH"

    /**
     * One inexact alarm for the next time a widget changes on its own: a print reaches its ETA (the countdown would go
     * negative) or its data becomes outdated. Glance can not schedule that itself.
     */
    private fun scheduleNextRefresh(context: Context) {
        val snapshot = WidgetSnapshotStore.read(context)
        val now = WidgetFormat.nowSeconds()
        val next = snapshot?.printers.orEmpty()
            .filter { it.status.isActive }
            .flatMap { listOfNotNull(it.eta, it.updatedAt + WidgetPrinter.OUTDATED_AFTER_SECONDS + 1) }
            .filter { it > now }
            .minOrNull()
        val intent = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, HomeWidgetRefreshReceiver::class.java).setAction(ACTION_REFRESH),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        if (next == null) alarms.cancel(intent) else alarms.set(AlarmManager.RTC, next * 1000, intent)
    }

    private suspend fun redrawAll(appContext: Context) {
        val version = System.currentTimeMillis()
        val manager = GlanceAppWidgetManager(appContext)
        for (widget in listOf(PrintProgressWidget(), PrinterFleetWidget())) {
            for (id in manager.getGlanceIds(widget.javaClass)) {
                updateAppWidgetState(appContext, id) { it[snapshotVersionKey] = version }
                widget.update(appContext, id)
            }
        }
        scheduleNextRefresh(appContext)
    }

    /** Opens the app on the printer */
    fun openPrinter(context: Context, machineUUID: String?): Action {
        val intent = Intent(context, MainActivity::class.java)
            .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (machineUUID != null) intent.putExtra(HomeWidgetBridge.EXTRA_MACHINE, machineUUID)
        return actionStartActivity(intent)
    }
}

/** Day and night palettes, Glance switches between them without composing again */
class WidgetColors(snapshot: WidgetSnapshot?, context: Context) {
    val light = WidgetPalette(snapshot, dark = false)
    val dark = WidgetPalette(snapshot, dark = true)

    /** For things drawn into bitmaps, which can not follow the system on their own */
    val current = WidgetPalette.of(context, snapshot)

    fun provider(pick: (WidgetPalette) -> Color): GlanceColorProvider = ColorProvider(day = pick(light), night = pick(dark))

    val background get() = provider { it.background }
    val surface get() = provider { it.surface }
    val track get() = provider { it.track }
    val text get() = provider { it.text }
    val secondaryText get() = provider { it.secondaryText }
    fun status(status: WidgetPrinterStatus) = provider { it.color(status) }
}

@Composable
fun WidgetText(
    text: String,
    color: GlanceColorProvider,
    size: Int,
    weight: FontWeight = FontWeight.Normal,
    maxLines: Int = 1,
    modifier: GlanceModifier = GlanceModifier,
) {
    Text(text = text, modifier = modifier, maxLines = maxLines, style = TextStyle(color = color, fontSize = size.sp, fontWeight = weight))
}

@Composable
fun WidgetProgressBar(progress: Float, color: GlanceColorProvider, track: GlanceColorProvider, height: Dp = 6.dp) {
    LinearProgressIndicator(
        progress = progress.coerceIn(0f, 1f),
        modifier = GlanceModifier.fillMaxWidth().height(height).cornerRadius(height / 2),
        color = color,
        backgroundColor = track,
    )
}

/** Progress ring with the state in its center */
@Composable
fun WidgetProgressRing(printer: WidgetPrinter, colors: WidgetColors, size: Dp, outdated: Boolean) {
    val context = LocalContext.current
    val density = context.resources.displayMetrics.density
    val palette = colors.current
    val progress = when (printer.status) {
        WidgetPrinterStatus.OFFLINE, WidgetPrinterStatus.STANDBY, WidgetPrinterStatus.STARTUP -> null
        WidgetPrinterStatus.COMPLETE -> 1f
        else -> printer.progress.toFloat()
    }
    val statusColor = palette.color(printer.status).let { if (outdated) it.copy(alpha = 0.5f) else it }
    val bitmap = progressRingBitmap(
        sizePx = (size.value * density).toInt(),
        strokePx = size.value * density * 0.1f,
        progress = progress,
        color = statusColor,
        track = palette.track,
        dashed = printer.status == WidgetPrinterStatus.OFFLINE,
    )
    Box(modifier = GlanceModifier.size(size), contentAlignment = Alignment.Center) {
        Image(provider = ImageProvider(bitmap), contentDescription = null, modifier = GlanceModifier.fillMaxSize())
        val center = when (printer.status) {
            WidgetPrinterStatus.PRINTING -> WidgetFormat.percent(printer.progress)
            WidgetPrinterStatus.PAUSED -> "II"
            WidgetPrinterStatus.COMPLETE -> "✓"
            WidgetPrinterStatus.CANCELLED -> "✕"
            WidgetPrinterStatus.ERROR, WidgetPrinterStatus.SHUTDOWN -> "!"
            WidgetPrinterStatus.OFFLINE -> "–"
            WidgetPrinterStatus.STANDBY, WidgetPrinterStatus.STARTUP -> printer.statusLabel
        }
        val isPercent = printer.status == WidgetPrinterStatus.PRINTING
        WidgetText(
            text = center,
            color = if (isPercent) colors.text else colors.status(printer.status),
            size = when {
                isPercent -> (size.value * 0.24f).toInt()
                printer.status == WidgetPrinterStatus.STANDBY || printer.status == WidgetPrinterStatus.STARTUP -> (size.value * 0.17f).toInt()
                else -> (size.value * 0.3f).toInt()
            },
            weight = FontWeight.Bold,
        )
    }
}

/**
 * Time left until [etaSeconds], counted down by the launcher every second without waking the app.
 * Glance has no timer text, so it is a RemoteViews Chronometer. Its color can not follow day/night on its own.
 */
@Composable
fun WidgetCountdown(etaSeconds: Long, color: Color, bold: Boolean, suffix: String? = null) {
    val context = LocalContext.current
    val views = RemoteViews(context.packageName, if (bold) R.layout.home_widget_countdown_bold else R.layout.home_widget_countdown)
    val base = SystemClock.elapsedRealtime() + (etaSeconds * 1000 - System.currentTimeMillis())
    views.setChronometer(R.id.home_widget_countdown, base, suffix?.let { "%s $it" }, true)
    views.setChronometerCountDown(R.id.home_widget_countdown, true)
    views.setTextColor(R.id.home_widget_countdown, color.toArgb())
    AndroidRemoteViews(views)
}

/** Dot in the state's color */
@Composable
fun WidgetStatusDot(status: WidgetPrinterStatus, colors: WidgetColors, size: Dp = 8.dp) {
    Box(modifier = GlanceModifier.size(size).cornerRadius(size / 2).background(colors.status(status))) {}
}

/** Thumbnail of the printer's file on a tile, the printer's initial if there is none */
@Composable
fun WidgetThumbnail(printer: WidgetPrinter, colors: WidgetColors, size: Dp, cornerRadius: Dp = 16.dp) {
    // No job: the app's logo instead of the last print
    val bitmap = if (printer.status.showsJob) WidgetThumbnails.load(LocalContext.current, printer) else null
    Box(
        modifier = GlanceModifier.size(size).cornerRadius(cornerRadius).background(colors.surface).padding(size * 0.08f),
        contentAlignment = Alignment.Center,
    ) {
        if (!printer.status.showsJob) {
            Image(provider = ImageProvider(R.drawable.res_mobileraker_logo), contentDescription = null,
                contentScale = ContentScale.Fit, modifier = GlanceModifier.fillMaxSize().padding(size * 0.12f))
        } else if (bitmap != null) {
            Image(provider = ImageProvider(bitmap), contentDescription = printer.fileTitle,
                contentScale = ContentScale.Fit, modifier = GlanceModifier.fillMaxSize())
        } else {
            WidgetText(printer.name.take(1).uppercase(), colors.secondaryText, (size.value * 0.4f).toInt(), FontWeight.Bold)
        }
    }
}

/** Shown instead of the content for non supporters */
@Composable
fun WidgetLocked(snapshot: WidgetSnapshot?, colors: WidgetColors) {
    Column(modifier = GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.Bottom) {
        Image(
            provider = ImageProvider(R.drawable.ic_widget_lock),
            contentDescription = null,
            colorFilter = ColorFilter.tint(colors.provider { it.accent }),
            modifier = GlanceModifier.size(22.dp),
        )
        Spacer(modifier = GlanceModifier.defaultWeight())
        WidgetText(snapshot?.label("locked_title", "Supporter feature") ?: "Supporter feature", colors.text, 15, FontWeight.Bold)
        WidgetText(
            snapshot?.label("locked_body", "Become a supporter in Mobileraker to use widgets")
                ?: "Become a supporter in Mobileraker to use widgets",
            colors.secondaryText, 12, maxLines = 3,
        )
    }
}

/** Shown if there is no printer (yet) */
@Composable
fun WidgetEmpty(snapshot: WidgetSnapshot?, colors: WidgetColors) {
    Column(modifier = GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.Bottom) {
        WidgetText(snapshot?.label("no_printers", "Add a printer in Mobileraker") ?: "Add a printer in Mobileraker",
            colors.text, 14, FontWeight.Medium, maxLines = 3)
    }
}
