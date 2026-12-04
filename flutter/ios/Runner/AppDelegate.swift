import Flutter
import UIKit
import UserNotifications
#if canImport(MapLibre)
import MapLibre
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var chatActions: FlutterMethodChannel?
  private var pendingChatAction: [String: Any]?
  private let catalogNotifications = CatalogNotificationBridge()
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PublicCatalogBackground") {
      catalogNotifications.attach(to: registrar.messenger())
      CatalogBackgroundTransfer.shared.attach(to: registrar.messenger())
    }
    #if canImport(MapLibre)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MapResourceCache") {
      let channel = FlutterMethodChannel(name: "yalla5roga/map_resource_cache", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "setLimit", let size = call.arguments as? Int, size >= 0 else {
          result(FlutterMethodNotImplemented)
          return
        }
        MLNOfflineStorage.shared.setMaximumAmbientCacheSize(UInt(size)) { error in
          if error == nil { result(nil) }
          else { result(FlutterError(code: "map_cache_limit", message: nil, details: nil)) }
        }
      }
    }
    #endif
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PlacesBackupPolicy") {
      let channel = FlutterMethodChannel(name: "yalla5roga/places_backup", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "excludeDirectory", let path = call.arguments as? String else {
          result(FlutterMethodNotImplemented)
          return
        }
        do {
          var directory = URL(fileURLWithPath: path, isDirectory: true)
          try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try directory.setResourceValues(values)
          result(nil)
        } catch {
          result(FlutterError(code: "backup_policy", message: nil, details: nil))
        }
      }
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "OutingChatActions") {
      let channel = FlutterMethodChannel(name: "yalla5roga/chat_notification_actions", binaryMessenger: registrar.messenger())
      chatActions = channel
      channel.setMethodCallHandler { [weak self] call, result in
        if call.method == "takeInitialAction" {
          result(self?.pendingChatAction)
          self?.pendingChatAction = nil
        } else { result(FlutterMethodNotImplemented) }
      }
    }
  }

  override func application(
    _ application: UIApplication,
    handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    if identifier == CatalogBackgroundTransfer.identifier {
      CatalogBackgroundTransfer.shared.reconnect(completion: completionHandler)
    } else {
      super.application(application, handleEventsForBackgroundURLSession: identifier, completionHandler: completionHandler)
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if catalogNotifications.isCatalog(notification.request) {
      completionHandler([.list])
      return
    }
    super.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler)
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if catalogNotifications.handle(response) {
      completionHandler()
      return
    }
    let content = response.notification.request.content
    let action = response.actionIdentifier
    // Local notifications already carry their serialized payload and use the plugin.
    if content.categoryIdentifier == "outing_chat", content.userInfo["payload"] == nil,
       action == "reply_action" || action == "mark_read_action" {
      var data: [String: Any] = [:]
      for (key, value) in content.userInfo { if let key = key as? String { data[key] = value } }
      data["actionType"] = action == "reply_action" ? "reply" : "mark_read"
      if let reply = response as? UNTextInputNotificationResponse { data["replyText"] = reply.userText }
      pendingChatAction = data
      chatActions?.invokeMethod("chatAction", arguments: data)
      completionHandler()
      return
    }
    super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
  }
}
