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
  private var notificationActionsReady = false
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
        } else if call.method == "actionsReady" {
          self?.notificationActionsReady = true
          result(nil)
        } else if call.method == "setBadge", let count = call.arguments as? Int {
          if #available(iOS 16.0, *) {
            UNUserNotificationCenter.current().setBadgeCount(max(0, count)) { _ in
              DispatchQueue.main.async { result(nil) }
            }
          } else {
            UIApplication.shared.applicationIconBadgeNumber = max(0, count)
            result(nil)
          }
        } else if call.method == "hasRemoteNotification", let data = call.arguments as? [String: String],
                  let uid = data["recipientUserId"], let id = data["notificationId"] {
          UNUserNotificationCenter.current().getDeliveredNotifications { notifications in
            let exists = notifications.contains { item in
              let info = item.request.content.userInfo
              return info["recipientUserId"] as? String == uid && info["notificationId"] as? String == id
            }
            DispatchQueue.main.async { result(exists) }
          }
        } else if call.method == "clearRemoteNotifications", let data = call.arguments as? [String: String],
                  let uid = data["recipientUserId"] {
          let center = UNUserNotificationCenter.current()
          let explicitIds = data["notificationIds"].map { Set($0.split(separator: ",").map(String.init)) }
          center.getDeliveredNotifications { notifications in
            let ids = notifications.filter { item in
              let info = item.request.content.userInfo
              guard info["recipientUserId"] as? String == uid else { return false }
              if data["clearAccount"] == "true" { return true }
              if let id = data["notificationId"] { return info["notificationId"] as? String == id }
              if let explicitIds, let id = info["notificationId"] as? String { return explicitIds.contains(id) }
              if let through = data["readThroughCursor"] {
                guard let cutoff = Int64(through), let raw = info["createdCursor"] as? String,
                      let created = Int64(raw), created > 0 else { return false }
                return created <= cutoff
              }
              if data["readAll"] != "true" {
                let keys = ["invitationId", "messageId", "outingId"]
                guard let key = keys.first(where: { data[$0] != nil }),
                      info[key] as? String == data[key] else { return false }
              }
              if let cutoff = data["readAt"] ?? data["createdAt"], let created = info["createdAt"] as? String {
                return created <= cutoff
              }
              return true
            }.map { $0.request.identifier }
            center.removeDeliveredNotifications(withIdentifiers: ids)
            DispatchQueue.main.async { result(nil) }
          }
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
    let supported = ["reply_action": "reply", "mark_read_action": "mark_read", "accept_action": "accept", "decline_action": "decline"]
    if ["outing_chat", "invitations"].contains(content.categoryIdentifier), content.userInfo["payload"] == nil,
       let actionType = supported[action] {
      var data: [String: Any] = [:]
      for (key, value) in content.userInfo { if let key = key as? String { data[key] = value } }
      data["actionType"] = actionType
      let formatter = ISO8601DateFormatter()
      formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      data["actionStartedAt"] = formatter.string(from: Date())
      if let reply = response as? UNTextInputNotificationResponse { data["replyText"] = reply.userText }
      if notificationActionsReady, let channel = chatActions {
        channel.invokeMethod("chatAction", arguments: data)
      } else { pendingChatAction = data }
      completionHandler()
      return
    }
    super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
  }
}
