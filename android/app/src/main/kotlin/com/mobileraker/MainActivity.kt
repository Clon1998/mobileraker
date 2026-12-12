/*
 * Copyright (c) 2025-2026. Patrick Schmidt.
 * All rights reserved.
 */

package com.mobileraker

import android.content.Intent
import android.os.Bundle
import com.mobileraker.widget.HomeWidgetBridge
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private val homeWidgetBridge by lazy { HomeWidgetBridge(applicationContext) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        homeWidgetBridge.register(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        homeWidgetBridge.unregister(flutterEngine.dartExecutor.binaryMessenger)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        HomeWidgetBridge.stripWidgetRoute(intent)
        super.onCreate(savedInstanceState)
        // Opened by a tap on a home widget
        if (savedInstanceState == null) homeWidgetBridge.handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        HomeWidgetBridge.stripWidgetRoute(intent)
        super.onNewIntent(intent)
        setIntent(intent)
        homeWidgetBridge.handleIntent(intent)
    }
}
