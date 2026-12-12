/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

package com.mobileraker.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Redraws the widgets when what they show changed without a new snapshot: after an app update (otherwise they keep
 * Glance's loading view until the app is opened), when the clock, timezone or language changed (ETA and texts), and
 * when a print reaches its ETA or becomes outdated (alarm of [HomeWidgets]).
 */
class HomeWidgetRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_LOCALE_CHANGED,
            HomeWidgets.ACTION_REFRESH -> {
                val pending = goAsync()
                HomeWidgets.updateAll(context) { pending.finish() }
            }
        }
    }
}
