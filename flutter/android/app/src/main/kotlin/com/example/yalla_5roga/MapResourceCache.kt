package com.example.yalla_5roga

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.maplibre.android.MapLibre
import org.maplibre.android.offline.OfflineManager

internal object MapResourceCache {
    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "yalla5roga/map_resource_cache").setMethodCallHandler { call, result ->
            val size = (call.arguments as? Number)?.toLong()
            if (call.method != "setLimit" || size == null || size < 0) {
                result.notImplemented()
                return@setMethodCallHandler
            }

            MapLibre.getInstance(context)
            OfflineManager.getInstance(context).setMaximumAmbientCacheSize(
                size,
                object : OfflineManager.FileSourceCallback {
                    override fun onSuccess() = result.success(null)

                    override fun onError(message: String) {
                        result.error("map_cache_limit", null, null)
                    }
                },
            )
        }
    }
}
