/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

package com.mobileraker.widget

import android.app.Activity
import android.app.AlertDialog
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.state.updateAppWidgetState
import com.mobileraker.R
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** Picks the printer of a Print progress widget, when it is added or reconfigured */
class PrintProgressConfigureActivity : Activity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        appWidgetId = intent?.extras?.getInt(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        // Backing out cancels adding the widget
        setResult(RESULT_CANCELED, resultIntent())
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        val printers = WidgetSnapshotStore.read(this)?.printers.orEmpty()
        val options = listOf(getString(R.string.home_widget_most_relevant_printer)) + printers.map { it.name }
        val night = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        val theme = if (night) android.R.style.Theme_DeviceDefault_Dialog_Alert else android.R.style.Theme_DeviceDefault_Light_Dialog_Alert
        AlertDialog.Builder(this, theme)
            .setTitle(R.string.home_widget_choose_printer)
            .setItems(options.toTypedArray()) { _, index -> select(printers.getOrNull(index - 1)?.uuid) }
            .setOnCancelListener { finish() }
            .show()
    }

    private fun select(printerUUID: String?) {
        val context = applicationContext
        CoroutineScope(Dispatchers.Main).launch {
            val glanceId = GlanceAppWidgetManager(context).getGlanceIdBy(appWidgetId)
            updateAppWidgetState(context, glanceId) { prefs ->
                if (printerUUID == null) prefs.remove(PrintProgressWidget.printerKey) else prefs[PrintProgressWidget.printerKey] = printerUUID
            }
            PrintProgressWidget().update(context, glanceId)
            setResult(RESULT_OK, resultIntent())
            finish()
        }
    }

    private fun resultIntent() = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
}
