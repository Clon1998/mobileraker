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
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.lazy.items
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight

/** All printers, sorted by what needs attention first. The list scrolls when there are more. */
class PrinterFleetWidget : GlanceAppWidget() {
    companion object {
        private val SMALL = DpSize(110.dp, 110.dp)
        private val LIST = DpSize(250.dp, 110.dp)
    }

    override val sizeMode = SizeMode.Responsive(setOf(SMALL, LIST))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            // Subscribes to the version, so a new snapshot composes the widget again
            currentState<Preferences>()[HomeWidgets.snapshotVersionKey]
            FleetContent(WidgetSnapshotStore.read(LocalContext.current))
        }
    }
}

class PrinterFleetWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget = PrinterFleetWidget()
}

@Composable
private fun FleetContent(snapshot: WidgetSnapshot?) {
    val context = LocalContext.current
    val colors = WidgetColors(snapshot, context)
    val size = LocalSize.current
    val modifier = GlanceModifier
        .fillMaxSize()
        .appWidgetBackground()
        .background(colors.background)
        .cornerRadius(24.dp)
        .padding(14.dp)

    Column(modifier = modifier) {
        when {
            snapshot?.supporter != true -> WidgetLocked(snapshot, colors)
            snapshot.printers.isEmpty() -> WidgetEmpty(snapshot, colors)
            size.width < 240.dp -> FleetSummary(snapshot, colors)
            else -> FleetList(snapshot, colors)
        }
    }
}

@Composable
private fun FleetSummary(snapshot: WidgetSnapshot, colors: WidgetColors) {
    val context = LocalContext.current
    val printers = snapshot.printersByAttention
    val printing = printers.count { it.status == WidgetPrinterStatus.PRINTING }
    val attention = printers.count { it.status.attentionRank <= 1 }
    val nextDone = printers.filter { it.status == WidgetPrinterStatus.PRINTING && it.eta != null }.minByOrNull { it.eta!! }

    Column(modifier = GlanceModifier.fillMaxSize().clickable(HomeWidgets.openPrinter(context, null))) {
        // One segment per printer, in its state's color
        Row(modifier = GlanceModifier.fillMaxWidth()) {
            printers.take(6).forEachIndexed { index, printer ->
                if (index > 0) Spacer(GlanceModifier.width(4.dp))
                Box(
                    modifier = GlanceModifier.defaultWeight().height(8.dp).cornerRadius(4.dp)
                        .background(if (printer.status == WidgetPrinterStatus.OFFLINE) colors.track else colors.status(printer.status)),
                ) {}
            }
        }
        Spacer(GlanceModifier.height(10.dp))
        if (printing > 0 || attention > 0) {
            Row(verticalAlignment = Alignment.Bottom) {
                WidgetText("$printing", colors.text, 30, FontWeight.Bold)
                Spacer(GlanceModifier.width(4.dp))
                WidgetText(snapshot.label("printing_count", "printing"), colors.secondaryText, 14, FontWeight.Medium,
                    modifier = GlanceModifier.padding(bottom = 5.dp))
            }
            if (attention > 0) {
                WidgetText("$attention ${snapshot.label("needs_attention", "need attention")}",
                    colors.status(WidgetPrinterStatus.PAUSED), 12, FontWeight.Medium)
            }
        } else {
            // Nothing running: how many printers there are and which
            Row(verticalAlignment = Alignment.Bottom) {
                WidgetText("${printers.size}", colors.text, 30, FontWeight.Bold)
                Spacer(GlanceModifier.width(4.dp))
                WidgetText(snapshot.label("printers", "Printers"), colors.secondaryText, 14, FontWeight.Medium,
                    modifier = GlanceModifier.padding(bottom = 5.dp))
            }
            WidgetText(snapshot.label("all_idle", "All printers idle"), colors.secondaryText, 12, FontWeight.Medium)
            Spacer(GlanceModifier.defaultWeight())
            printers.take(3).forEach { printer ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    WidgetStatusDot(printer.status, colors, 7.dp)
                    Spacer(GlanceModifier.width(6.dp))
                    WidgetText(printer.name,
                        if (printer.status == WidgetPrinterStatus.OFFLINE) colors.secondaryText else colors.text, 12, FontWeight.Medium)
                }
            }
        }
        Spacer(GlanceModifier.defaultWeight())
        if (nextDone?.eta != null) {
            WidgetText(snapshot.label("next_done", "Next done"), colors.secondaryText, 11)
            WidgetText("${nextDone.name} · ${WidgetFormat.time(context, nextDone.eta)}", colors.text, 13, FontWeight.Bold)
        }
    }
}

/** Design: header, one row per printer; the ones that need attention are tinted and say why */
@Composable
private fun FleetList(snapshot: WidgetSnapshot, colors: WidgetColors) {
    val context = LocalContext.current
    val now = WidgetFormat.nowSeconds()
    Row(modifier = GlanceModifier.fillMaxWidth().padding(bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        WidgetText(snapshot.label("printers", "Printers"), colors.text, 15, FontWeight.Bold, modifier = GlanceModifier.defaultWeight())
        WidgetText(WidgetFormat.time(context, snapshot.writtenAt), colors.secondaryText, 11)
    }
    LazyColumn(modifier = GlanceModifier.fillMaxSize()) {
        items(snapshot.printersByAttention, itemId = { it.uuid.hashCode().toLong() }) { printer ->
            FleetRow(printer, snapshot, colors, now)
        }
    }
}

@Composable
private fun FleetRow(printer: WidgetPrinter, snapshot: WidgetSnapshot, colors: WidgetColors, now: Long) {
    val context = LocalContext.current
    val outdated = printer.isOutdated(now)
    val attention = printer.status.attentionRank <= 1
    val trailing = when {
        printer.status == WidgetPrinterStatus.PRINTING ->
            listOfNotNull(WidgetFormat.percent(printer.progress), printer.eta?.let { WidgetFormat.time(context, it) }).joinToString(" · ")
        printer.status == WidgetPrinterStatus.COMPLETE && printer.hasBeenSeen ->
            "${printer.statusLabel} ${WidgetFormat.time(context, printer.updatedAt)}"
        attention -> ""
        else -> printer.statusLabel
    }
    // Why it needs attention, or that the data is old
    val detail = when {
        outdated -> "${snapshot.label("outdated", "Outdated")} · ${WidgetFormat.time(context, printer.updatedAt)}"
        printer.status == WidgetPrinterStatus.PAUSED ->
            listOfNotNull(printer.message, WidgetFormat.percent(printer.progress)).joinToString(" · ")
        attention -> printer.message
        printer.status == WidgetPrinterStatus.OFFLINE -> snapshot.lastSeen(context, printer)
        else -> null
    }
    val background = if (attention) colors.provider { it.color(printer.status).copy(alpha = 0.16f) } else colors.surface

    Column(modifier = GlanceModifier.fillMaxWidth().padding(bottom = 8.dp)) {
        Column(
            modifier = GlanceModifier.fillMaxWidth().cornerRadius(16.dp).background(background)
                .padding(horizontal = 12.dp, vertical = 10.dp)
                .clickable(HomeWidgets.openPrinter(context, printer.uuid)),
        ) {
            Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                WidgetText(
                    if (attention) "${printer.name} · ${printer.statusLabel}" else printer.name,
                    if (attention) colors.status(printer.status) else colors.text,
                    14, FontWeight.Bold, modifier = GlanceModifier.defaultWeight(),
                )
                WidgetText(
                    trailing,
                    when (printer.status) {
                        WidgetPrinterStatus.PRINTING -> colors.text
                        WidgetPrinterStatus.STANDBY, WidgetPrinterStatus.OFFLINE, WidgetPrinterStatus.STARTUP -> colors.secondaryText
                        else -> colors.status(printer.status)
                    },
                    13, FontWeight.Bold,
                )
            }
            if (detail != null) WidgetText(detail, colors.secondaryText, 12)
            if (printer.status.showsJob && !attention) {
                Spacer(GlanceModifier.height(6.dp))
                val progress = if (printer.status == WidgetPrinterStatus.COMPLETE) 1f else printer.progress.toFloat()
                WidgetProgressBar(progress, colors.status(printer.status), colors.track, 5.dp)
            }
        }
    }
}
