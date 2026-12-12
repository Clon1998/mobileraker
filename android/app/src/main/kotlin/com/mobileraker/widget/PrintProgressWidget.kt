/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

package com.mobileraker.widget

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.layout.size
import com.mobileraker.R
import androidx.glance.ImageProvider
import androidx.glance.Image
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight

/** One printer, picked when the widget is added. Without a pick, the printer that matters most right now. */
class PrintProgressWidget : GlanceAppWidget() {
    companion object {
        val printerKey = stringPreferencesKey("printer_uuid")

        private val SMALL = DpSize(110.dp, 110.dp)
        private val MEDIUM = DpSize(250.dp, 110.dp)
        private val LARGE = DpSize(250.dp, 260.dp)
    }

    override val sizeMode = SizeMode.Responsive(setOf(SMALL, MEDIUM, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val state = currentState<Preferences>()
            // Subscribes to the version, so a new snapshot composes the widget again
            state[HomeWidgets.snapshotVersionKey]
            val snapshot = WidgetSnapshotStore.read(LocalContext.current)
            val printerUUID = state[printerKey]
            ProgressContent(snapshot, snapshot?.printer(printerUUID) ?: snapshot?.mostRelevantPrinter)
        }
    }
}

class PrintProgressWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget = PrintProgressWidget()
}

@Composable
private fun ProgressContent(snapshot: WidgetSnapshot?, printer: WidgetPrinter?) {
    val context = LocalContext.current
    val colors = WidgetColors(snapshot, context)
    val size = LocalSize.current
    val modifier = GlanceModifier
        .fillMaxSize()
        .appWidgetBackground()
        .background(colors.background)
        .cornerRadius(24.dp)
        .padding(14.dp)
        .clickable(HomeWidgets.openPrinter(context, printer?.uuid))

    Column(modifier = modifier) {
        when {
            snapshot?.supporter != true -> WidgetLocked(snapshot, colors)
            printer == null -> WidgetEmpty(snapshot, colors)
            size.height >= 240.dp -> LargeProgress(snapshot, printer, colors)
            size.width >= 240.dp -> MediumProgress(snapshot, printer, colors)
            else -> SmallProgress(snapshot, printer, colors)
        }
    }
}

/** Texts under the progress: time left and ETA, or how the job ended */
private class ProgressTexts(val context: Context, val snapshot: WidgetSnapshot, val printer: WidgetPrinter) {
    val now = WidgetFormat.nowSeconds()
    val outdated = printer.isOutdated(now)

    private val temperatures: String
        get() = "${snapshot.label("nozzle", "Nozzle")} ${WidgetFormat.temperature(printer.nozzle)} · " +
            "${snapshot.label("bed", "Bed")} ${WidgetFormat.temperature(printer.bed)}"

    private val lastSeen: String
        get() = snapshot.lastSeen(context, printer)

    /** Replaces the stats of the large widget when they would all be empty */
    val notice: String?
        get() = when (printer.status) {
            WidgetPrinterStatus.ERROR, WidgetPrinterStatus.SHUTDOWN -> printer.message
            WidgetPrinterStatus.OFFLINE -> lastSeen
            else -> null
        }

    val remaining: String?
        get() = printer.eta?.takeIf { printer.status == WidgetPrinterStatus.PRINTING && it > now }
            ?.let { "${WidgetFormat.duration(it - now)} ${snapshot.label("left", "left")}" }

    /** ETA of a print whose time left is counted down live */
    val countdownEta: Long?
        get() = printer.eta?.takeIf { printer.status == WidgetPrinterStatus.PRINTING && !outdated && it > now }

    val eta: String?
        get() = printer.eta?.takeIf { printer.status.isActive }
            ?.let { "${snapshot.label("eta", "ETA")} ${WidgetFormat.time(context, it)}" }

    val headline: String
        get() = if (printer.status == WidgetPrinterStatus.PRINTING) WidgetFormat.percent(printer.progress) else printer.statusLabel

    val short: String
        get() = when {
            outdated -> "${snapshot.label("outdated", "Outdated")} · ${WidgetFormat.time(context, printer.updatedAt)}"
            printer.status == WidgetPrinterStatus.PRINTING ->
                // The absolute ETA never goes stale, a duration would until the next redraw
                eta ?: WidgetFormat.percent(printer.progress)
            printer.status == WidgetPrinterStatus.PAUSED -> "${printer.statusLabel} · ${WidgetFormat.percent(printer.progress)}"
            printer.status == WidgetPrinterStatus.COMPLETE -> "${snapshot.label("took", "Took")} ${WidgetFormat.duration(printer.printDuration)}"
            printer.status == WidgetPrinterStatus.OFFLINE -> lastSeen
            printer.status == WidgetPrinterStatus.STANDBY || printer.status == WidgetPrinterStatus.STARTUP -> temperatures
            else -> printer.message ?: printer.statusLabel
        }

    val pair: Pair<String, String>
        get() = when {
            outdated -> snapshot.label("outdated", "Outdated") to lastSeen
            printer.status == WidgetPrinterStatus.PRINTING -> (remaining ?: "") to (eta ?: "")
            printer.status == WidgetPrinterStatus.PAUSED ->
                (printer.layer?.let { "${snapshot.label("layer", "Layer")} $it/${printer.totalLayers ?: 0}" } ?: "") to (eta ?: "")
            printer.status == WidgetPrinterStatus.COMPLETE ->
                "${snapshot.label("took", "Took")} ${WidgetFormat.duration(printer.printDuration)}" to
                    "${snapshot.label("finished", "Finished")} ${WidgetFormat.time(context, printer.updatedAt)}"
            printer.status == WidgetPrinterStatus.OFFLINE -> "" to lastSeen
            else -> temperatures to (if (printer.hasBeenSeen) WidgetFormat.time(context, printer.updatedAt) else "")
        }

    val barProgress: Float
        get() = when (printer.status) {
            WidgetPrinterStatus.STANDBY, WidgetPrinterStatus.OFFLINE, WidgetPrinterStatus.STARTUP -> 0f
            WidgetPrinterStatus.COMPLETE -> 1f
            else -> printer.progress.toFloat()
        }
}

@Composable
private fun PrinterHeader(printer: WidgetPrinter, colors: WidgetColors, withStatus: Boolean) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = GlanceModifier.fillMaxWidth()) {
        WidgetStatusDot(printer.status, colors)
        Spacer(GlanceModifier.width(6.dp))
        WidgetText(
            text = if (withStatus) "${printer.name} · ${printer.statusLabel}" else printer.name,
            color = if (withStatus) colors.secondaryText else colors.text,
            size = 13,
            weight = FontWeight.Bold,
        )
    }
}

/** Design: name, big percentage (or state), ETA, progress bar at the bottom */
@Composable
private fun SmallProgress(snapshot: WidgetSnapshot, printer: WidgetPrinter, colors: WidgetColors) {
    val texts = ProgressTexts(LocalContext.current, snapshot, printer)
    val printing = printer.status == WidgetPrinterStatus.PRINTING
    Column(modifier = GlanceModifier.fillMaxSize()) {
        PrinterHeader(printer, colors, withStatus = false)
        Spacer(GlanceModifier.height(6.dp))
        WidgetText(
            texts.headline,
            if (printing) colors.text else colors.status(printer.status),
            if (printing) 40 else 24,
            FontWeight.Bold,
        )
        WidgetText(texts.short, colors.secondaryText, 12, maxLines = 2)
        Spacer(GlanceModifier.defaultWeight())
        if (printer.status.showsJob) {
            WidgetProgressBar(texts.barProgress, colors.status(printer.status), colors.track, 8.dp)
        } else {
            // No job: the app's logo fills the space of the progress
            Row(modifier = GlanceModifier.fillMaxWidth(), horizontalAlignment = Alignment.End) {
                Image(provider = ImageProvider(R.drawable.res_mobileraker_logo), contentDescription = null,
                    modifier = GlanceModifier.size(40.dp))
            }
        }
    }
}

@Composable
private fun MediumProgress(snapshot: WidgetSnapshot, printer: WidgetPrinter, colors: WidgetColors) {
    val texts = ProgressTexts(LocalContext.current, snapshot, printer)
    Row(modifier = GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
        WidgetThumbnail(printer, colors, 84.dp)
        Spacer(GlanceModifier.width(14.dp))
        Column(modifier = GlanceModifier.defaultWeight().fillMaxHeight()) {
            PrinterHeader(printer, colors, withStatus = true)
            if (printer.status.showsJob) MediumJob(snapshot, printer, colors, texts) else MediumIdle(snapshot, printer, colors, texts)
        }
    }
}

@Composable
private fun androidx.glance.layout.ColumnScope.MediumJob(snapshot: WidgetSnapshot, printer: WidgetPrinter, colors: WidgetColors, texts: ProgressTexts) {
    val (left, right) = texts.pair
    WidgetText(printer.fileTitle ?: "", colors.text, 13, FontWeight.Medium, modifier = GlanceModifier.padding(top = 2.dp))
    WidgetText(
        texts.headline,
        if (printer.status == WidgetPrinterStatus.PRINTING) colors.text else colors.status(printer.status),
        if (printer.status == WidgetPrinterStatus.PRINTING) 32 else 24,
        FontWeight.Bold,
    )
    WidgetProgressBar(texts.barProgress, colors.status(printer.status), colors.track)
    Spacer(GlanceModifier.defaultWeight())
    Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        val countdownEta = texts.countdownEta
        if (countdownEta != null) {
            Box(modifier = GlanceModifier.defaultWeight()) {
                WidgetCountdown(countdownEta, colors.current.text, bold = false, suffix = snapshot.label("left", "left"))
            }
        } else {
            WidgetText(left, colors.secondaryText, 11, modifier = GlanceModifier.defaultWeight())
        }
        WidgetText(right, colors.secondaryText, 11, FontWeight.Medium)
    }
}

/** Printer without a job: its state and temperatures instead of the last print */
@Composable
private fun androidx.glance.layout.ColumnScope.MediumIdle(snapshot: WidgetSnapshot, printer: WidgetPrinter, colors: WidgetColors, texts: ProgressTexts) {
    val context = LocalContext.current
    WidgetText(
        printer.statusLabel,
        if (printer.status == WidgetPrinterStatus.STANDBY) colors.text else colors.status(printer.status),
        24, FontWeight.Bold, modifier = GlanceModifier.padding(top = 2.dp),
    )
    val notice = texts.notice
    if (notice != null) {
        WidgetText(notice, colors.secondaryText, 12, maxLines = 2)
    } else {
        Row {
            TemperatureStat(snapshot.label("nozzle", "Nozzle"), WidgetFormat.temperature(printer.nozzle, printer.nozzleTarget), colors)
            Spacer(GlanceModifier.width(18.dp))
            TemperatureStat(snapshot.label("bed", "Bed"), WidgetFormat.temperature(printer.bed, printer.bedTarget), colors)
        }
    }
    Spacer(GlanceModifier.defaultWeight())
    if (printer.hasBeenSeen && printer.status != WidgetPrinterStatus.OFFLINE) {
        WidgetText("${snapshot.label("updated", "Updated")} ${WidgetFormat.time(context, printer.updatedAt)}", colors.secondaryText, 11)
    }
}

@Composable
private fun TemperatureStat(label: String, value: String, colors: WidgetColors) {
    Column {
        WidgetText(label, colors.secondaryText, 11)
        WidgetText(value, colors.text, 15, FontWeight.Bold)
    }
}

@Composable
private fun LargeProgress(snapshot: WidgetSnapshot, printer: WidgetPrinter, colors: WidgetColors) {
    val context = LocalContext.current
    val texts = ProgressTexts(context, snapshot, printer)
    val job = printer.status.showsJob
    Column(modifier = GlanceModifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = GlanceModifier.fillMaxWidth()) {
            WidgetStatusDot(printer.status, colors, 9.dp)
            Spacer(GlanceModifier.width(7.dp))
            WidgetText(printer.name, colors.text, 15, FontWeight.Bold)
            Spacer(GlanceModifier.width(7.dp))
            WidgetText(printer.statusLabel, colors.status(printer.status), 13, FontWeight.Medium,
                modifier = GlanceModifier.defaultWeight())
            WidgetText(
                when {
                    texts.outdated -> snapshot.label("outdated", "Outdated")
                    printer.hasBeenSeen -> WidgetFormat.time(context, printer.updatedAt)
                    else -> ""
                },
                colors.secondaryText, 11,
            )
        }
        Spacer(GlanceModifier.height(12.dp))
        Row(modifier = GlanceModifier.fillMaxWidth()) {
            WidgetThumbnail(printer, colors, 112.dp, 20.dp)
            Spacer(GlanceModifier.width(14.dp))
            Column(modifier = GlanceModifier.defaultWeight().height(112.dp)) {
                WidgetText(
                    texts.headline,
                    if (printer.status == WidgetPrinterStatus.PRINTING) colors.text else colors.status(printer.status),
                    if (printer.status == WidgetPrinterStatus.PRINTING) 44 else 28,
                    FontWeight.Bold,
                )
                if (job) {
                    WidgetText(printer.fileTitle ?: "", colors.text, 13, FontWeight.Medium, maxLines = 2)
                    Spacer(GlanceModifier.defaultWeight())
                    WidgetProgressBar(texts.barProgress, colors.status(printer.status), colors.track, 8.dp)
                }
            }
        }
        Spacer(GlanceModifier.height(14.dp))
        val notice = texts.notice
        if (notice != null) {
            WidgetText(notice, colors.text, 13, maxLines = 3,
                modifier = GlanceModifier.fillMaxWidth().cornerRadius(14.dp).background(colors.surface).padding(10.dp))
        } else {
            Row(modifier = GlanceModifier.fillMaxWidth()) {
                when {
                    !job -> {
                        // No job: what the printer is doing right now
                        Stat(snapshot.label("nozzle", "Nozzle"), WidgetFormat.temperature(printer.nozzle, printer.nozzleTarget), colors)
                        Stat(snapshot.label("bed", "Bed"), WidgetFormat.temperature(printer.bed, printer.bedTarget), colors)
                        Stat(snapshot.label("updated", "Updated"),
                            printer.updatedAt.takeIf { printer.hasBeenSeen }?.let { WidgetFormat.time(context, it) }, colors)
                    }
                    printer.status == WidgetPrinterStatus.COMPLETE -> {
                        // How the job went instead of empty countdowns
                        Stat(snapshot.label("took", "Took"), WidgetFormat.duration(printer.printDuration), colors)
                        Stat(snapshot.label("finished", "Finished"),
                            printer.updatedAt.takeIf { printer.hasBeenSeen }?.let { WidgetFormat.time(context, it) }, colors)
                        Stat(snapshot.label("layer", "Layer"), printer.totalLayers?.toString(), colors)
                    }
                    else -> {
                        val countdownEta = texts.countdownEta
                        if (countdownEta != null) {
                            Column(modifier = GlanceModifier.defaultWeight()) {
                                WidgetText(snapshot.label("left", "left").replaceFirstChar { it.uppercase() }, colors.secondaryText, 11)
                                WidgetCountdown(countdownEta, colors.current.text, bold = true)
                            }
                        } else {
                            Stat(snapshot.label("left", "left").replaceFirstChar { it.uppercase() }, null, colors)
                        }
                        Stat(snapshot.label("eta", "ETA"),
                            printer.eta?.takeIf { printer.status.isActive }?.let { WidgetFormat.time(context, it) }, colors)
                        Stat(snapshot.label("layer", "Layer"), printer.layer?.let { "$it / ${printer.totalLayers ?: 0}" }, colors)
                    }
                }
            }
        }
        Spacer(GlanceModifier.defaultWeight())
        if (job) {
            Row {
                Chip("${snapshot.label("nozzle", "Nozzle")} ${WidgetFormat.temperature(printer.nozzle, printer.nozzleTarget)}", colors)
                Spacer(GlanceModifier.width(6.dp))
                Chip("${snapshot.label("bed", "Bed")} ${WidgetFormat.temperature(printer.bed, printer.bedTarget)}", colors)
            }
        }
    }
}

@Composable
private fun androidx.glance.layout.RowScope.Stat(label: String, value: String?, colors: WidgetColors) {
    Column(modifier = GlanceModifier.defaultWeight()) {
        WidgetText(label, colors.secondaryText, 11)
        WidgetText(value ?: "–", colors.text, 16, FontWeight.Bold)
    }
}

@Composable
private fun Chip(text: String, colors: WidgetColors) {
    WidgetText(text, colors.text, 12, FontWeight.Medium,
        modifier = GlanceModifier.cornerRadius(14.dp).background(colors.surface).padding(horizontal = 10.dp, vertical = 6.dp))
}
