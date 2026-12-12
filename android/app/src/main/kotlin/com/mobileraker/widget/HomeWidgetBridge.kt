/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

package com.mobileraker.widget

import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/** Native side of `HomeWidgetService`: stores the snapshot the widgets render and opens the printer of a tapped widget */
class HomeWidgetBridge(private val context: Context) : HomeWidgetHostApi {
    private var flutterApi: HomeWidgetFlutterApi? = null

    fun register(messenger: BinaryMessenger) {
        HomeWidgetHostApi.setUp(messenger, this)
        flutterApi = HomeWidgetFlutterApi(messenger)
    }

    fun unregister(messenger: BinaryMessenger) {
        HomeWidgetHostApi.setUp(messenger, null)
        flutterApi = null
    }

    override fun setSnapshot(json: String) {
        if (WidgetSnapshotStore.readJson(context) == json) return
        WidgetSnapshotStore.write(context, json)
        HomeWidgets.updateAll(context)
    }

    override fun getSnapshot(): String? = WidgetSnapshotStore.readJson(context)

    override fun hasThumbnail(machineUUID: String, fileName: String): Boolean =
        WidgetThumbnails.has(context, machineUUID, fileName)

    override fun setThumbnail(machineUUID: String, fileName: String, image: ByteArray, callback: (Result<Unit>) -> Unit) {
        scope.launch {
            val result = runCatching { WidgetThumbnails.store(context, machineUUID, fileName, image) }
            launch(Dispatchers.Main) { callback(result) }
        }
    }

    override fun takeLaunchMachine(): String? = launchMachine.also { launchMachine = null }

    /** The activity was opened (or brought to front) by a tap on a widget */
    fun handleIntent(intent: Intent?) {
        val machine = intent?.getStringExtra(EXTRA_MACHINE) ?: return
        // Only once, the activity keeps its intent across configuration changes
        intent.removeExtra(EXTRA_MACHINE)
        launchMachine = machine
        // Dart might not listen yet (cold start), then it takes the machine on startup
        flutterApi?.openMachine(machine) { result -> if (result.isSuccess) launchMachine = null }
    }

    companion object {
        const val EXTRA_MACHINE = "com.mobileraker.widget.MACHINE"

        /**
         * Glance makes each widget's intent unique with a `glance-action:` URI. Flutter's deep linking would hand it to
         * the router as a route (Page not found), so it is removed before Flutter reads the intent.
         */
        fun stripWidgetRoute(intent: Intent?) {
            if (intent?.hasExtra(EXTRA_MACHINE) == true || intent?.data?.scheme == "glance-action") intent?.data = null
        }

        private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

        /** Tapped before Dart was ready, it asks for it once it is */
        private var launchMachine: String? = null
    }
}
