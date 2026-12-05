package com.example.yalla_5roga

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference
import java.util.UUID

/** Runs on Android's main thread. Dart owns the operation and its durable state. */
internal object CatalogNotificationBridge {
    private const val channelName = "yalla5roga/catalog_notifications"
    private const val channelId = "offline_catalog_updates"
    const val notificationId = 0x5A1106
    private const val actionIntent = "com.example.yalla_5roga.CATALOG_ACTION"
    private const val actionKey = "catalog_action"
    private const val nonceKey = "catalog_nonce"
    private val main = Handler(Looper.getMainLooper())
    private val pendingActions = ArrayDeque<String>()
    private var activity: WeakReference<MainActivity>? = null
    private var visible = false
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var listening = false
    private var startingService = false
    private var serviceWanted = false
    private var pendingStartNotification: Notification? = null
    private var service: CatalogForegroundService? = null
    private var current: Notification? = null

    val isKeepingEngine: Boolean get() = startingService || service != null
    val retainedEngine: FlutterEngine? get() = if (isKeepingEngine || activity == null) engine else null

    fun attach(owner: MainActivity, flutterEngine: FlutterEngine) {
        activity = WeakReference(owner)
        if (engine === flutterEngine) return
        engine = flutterEngine
        val context = owner.applicationContext
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeActions" -> {
                        listening = true
                        result.success(pendingActions.toList())
                        pendingActions.clear()
                    }
                    "update" -> {
                        val args = call.arguments as? Map<*, *>
                        if (args == null || !update(context, args)) {
                            result.error("catalog_notification", "Invalid notification", null)
                        } else {
                            result.success(null)
                        }
                    }
                    "clear" -> {
                        serviceWanted = false
                        endService()
                        current = null
                        notifications(context).cancel(notificationId)
                        result.success(null)
                    }
                    "requestPermission" -> {
                        val host = activity?.get()
                        if (visible && host != null && Build.VERSION.SDK_INT >= 33 &&
                            host.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                                PackageManager.PERMISSION_GRANTED
                        ) {
                            host.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 5763)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    fun detach(owner: MainActivity) {
        if (activity?.get() !== owner) return
        activity = null
        visible = false
        if (!isKeepingEngine) forgetEngine()
    }

    fun setVisible(owner: MainActivity, isVisible: Boolean) {
        if (activity?.get() === owner) visible = isVisible
    }

    fun handleIntent(context: Context, intent: Intent?) {
        if (intent?.action != actionIntent || intent.getStringExtra(nonceKey) != nonce(context)) return
        val action = intent.getStringExtra(actionKey) ?: return
        intent.removeExtra(actionKey)
        if (action == "open" || action == "resume" || action == "retry") dispatch(action)
    }

    fun pause() = dispatch("pause")

    private fun dispatch(action: String) {
        val target = channel
        if (listening && target != null) {
            target.invokeMethod("action", action)
        } else {
            if (pendingActions.size >= 8) pendingActions.removeFirst()
            pendingActions.addLast(action)
        }
    }

    private fun update(context: Context, args: Map<*, *>): Boolean {
        val title = args["title"] as? String ?: return false
        val body = args["body"] as? String ?: return false
        val openLabel = args["openLabel"] as? String ?: return false
        val action = args["action"] as? String
        val actionLabel = args["actionLabel"] as? String
        val percent = (args["percent"] as? Number)?.toInt()?.coerceIn(0, 100)
        val percentLabel = args["percentLabel"] as? String
        val progressTitle = if (percent != null && !percentLabel.isNullOrBlank()) "$title · $percentLabel" else title
        val ongoing = args["ongoing"] == true
        serviceWanted = args["keepRunning"] == true
        val manager = notifications(context)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(channelId, "Offline Data & Catalog Updates", NotificationManager.IMPORTANCE_LOW),
            )
            Notification.Builder(context, channelId)
        } else {
            Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
        }
        val open = actionTarget(context, "open")
        val icon = when (args["state"]) {
            "download" -> R.drawable.ic_notification_download
            "sync" -> R.drawable.ic_notification_sync
            "paused" -> R.drawable.ic_notification_paused
            "completed" -> R.drawable.ic_notification_completed
            "error" -> R.drawable.ic_notification_error
            else -> R.drawable.ic_notification
        }
        builder.setSmallIcon(icon)
            .setContentTitle(progressTitle)
            .setContentText(body)
            .setContentIntent(open)
            .setOnlyAlertOnce(true)
            .setOngoing(ongoing)
            .setAutoCancel(!ongoing)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_PROGRESS)
        if (ongoing || percent != null) {
            builder.setProgress(100, percent ?: 0, percent == null)
        } else {
            builder.setStyle(Notification.BigTextStyle().bigText(body))
        }
        if (serviceWanted && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        if (actionLabel != null && (action == "pause" || action == "resume" || action == "retry")) {
            builder.addAction(Notification.Action.Builder(null, actionLabel, actionTarget(context, action)).build())
        }
        builder.addAction(Notification.Action.Builder(null, openLabel, open).build())
        val notification = builder.build()
        current = notification
        if (serviceWanted && !isKeepingEngine && visible) {
            val intent = Intent(context, CatalogForegroundService::class.java)
            try {
                startingService = true
                pendingStartNotification = notification
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: IllegalStateException) {
                startingService = false
                pendingStartNotification = null
            } catch (_: SecurityException) {
                startingService = false
                pendingStartNotification = null
            }
        } else if (!serviceWanted) {
            endService()
        }
        try {
            manager.notify(notificationId, notification)
        } catch (_: SecurityException) {
            // In-app progress and checkpointing are independent of notification permission.
        }
        return true
    }

    private fun endService() {
        val running = service ?: return
        service = null
        running.finish(removeNotification = false)
        releaseDetachedEngine()
    }

    fun start(running: CatalogForegroundService): Pair<Notification, Boolean>? {
        startingService = false
        val notification = current ?: pendingStartNotification
        pendingStartNotification = null
        if (notification == null) return null
        if (serviceWanted) service = running else releaseDetachedEngine()
        return notification to serviceWanted
    }

    fun hasNotification() = current != null

    fun stop(running: CatalogForegroundService, expired: Boolean) {
        if (service !== running) return
        service = null
        if (expired) dispatch("backgroundExpired")
        releaseDetachedEngine()
    }

    private fun releaseDetachedEngine() {
        if (activity?.get() != null) return
        // Allow the engine to finish its method-channel response and checkpoint.
        main.postDelayed({
            if (activity?.get() == null && !isKeepingEngine) {
                val detached = engine
                forgetEngine()
                detached?.destroy()
            }
        }, 1500)
    }

    private fun forgetEngine() {
        channel?.setMethodCallHandler(null)
        channel = null
        engine = null
        listening = false
    }

    private fun notifications(context: Context) =
        context.getSystemService(NotificationManager::class.java)

    private fun actionTarget(context: Context, action: String): PendingIntent {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        if (action == "pause") {
            val intent = Intent(context, CatalogNotificationActionReceiver::class.java)
            return PendingIntent.getBroadcast(context, 1, intent, flags)
        }
        val intent = Intent(context, MainActivity::class.java).apply {
            this.action = actionIntent
            putExtra(actionKey, action)
            putExtra(nonceKey, nonce(context))
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val requestCode = when (action) {
            "resume" -> 2
            "retry" -> 3
            else -> 4
        }
        return PendingIntent.getActivity(context, requestCode, intent, flags)
    }

    private fun nonce(context: Context): String {
        val preferences = context.getSharedPreferences("catalog_notification", Context.MODE_PRIVATE)
        return preferences.getString(nonceKey, null) ?: UUID.randomUUID().toString().also {
            preferences.edit().putString(nonceKey, it).apply()
        }
    }
}

class CatalogForegroundService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val launch = CatalogNotificationBridge.start(this)
        if (launch == null) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        val (notification, keepRunning) = launch
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(CatalogNotificationBridge.notificationId, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            } else {
                startForeground(CatalogNotificationBridge.notificationId, notification)
            }
            if (!keepRunning) finish(removeNotification = !CatalogNotificationBridge.hasNotification())
        } catch (_: SecurityException) {
            CatalogNotificationBridge.stop(this, expired = false)
            finish(removeNotification = false)
        } catch (_: IllegalStateException) {
            CatalogNotificationBridge.stop(this, expired = false)
            finish(removeNotification = false)
        }
        return START_NOT_STICKY
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        CatalogNotificationBridge.stop(this, expired = true)
        finish(removeNotification = true)
    }

    override fun onDestroy() {
        CatalogNotificationBridge.stop(this, expired = true)
        super.onDestroy()
    }

    fun finish(removeNotification: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(if (removeNotification) STOP_FOREGROUND_REMOVE else STOP_FOREGROUND_DETACH)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(removeNotification)
        }
        stopSelf()
    }
}

class CatalogNotificationActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        CatalogNotificationBridge.pause()
    }
}
