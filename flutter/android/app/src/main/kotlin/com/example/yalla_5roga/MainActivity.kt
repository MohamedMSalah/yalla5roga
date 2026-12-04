package com.example.yalla_5roga

import android.content.Context
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine? =
        CatalogNotificationBridge.retainedEngine

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MapResourceCache.register(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        CatalogNotificationBridge.attach(this, flutterEngine)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        CatalogNotificationBridge.handleIntent(this, intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        CatalogNotificationBridge.handleIntent(this, intent)
    }

    override fun onStart() {
        super.onStart()
        CatalogNotificationBridge.setVisible(this, true)
    }

    override fun onStop() {
        CatalogNotificationBridge.setVisible(this, false)
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        CatalogNotificationBridge.detach(this)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun shouldDestroyEngineWithHost(): Boolean =
        !CatalogNotificationBridge.isKeepingEngine
}
