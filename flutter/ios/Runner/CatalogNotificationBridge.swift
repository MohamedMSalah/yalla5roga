import Flutter
import UIKit
import UserNotifications

final class CatalogNotificationBridge {
  private let identifier = "yalla5roga.public_catalog"
  private let center = UNUserNotificationCenter.current()
  private var channel: FlutterMethodChannel?
  private var pending: [String] = []
  private var listening = false
  private var lastNotice: String?
  private var sequence = 0
  private var assertion: UIBackgroundTaskIdentifier = .invalid

  func attach(to messenger: FlutterBinaryMessenger) {
    listening = false
    let channel = FlutterMethodChannel(name: "yalla5roga/catalog_notifications", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "takeActions":
        self.listening = true
        result(self.pending)
        self.pending.removeAll()
      case "update":
        if let update = call.arguments as? [String: Any] { self.update(update) }
        result(nil)
      case "clear":
        self.clear()
        result(nil)
      case "requestPermission":
        self.center.getNotificationSettings { settings in
          if settings.authorizationStatus == .notDetermined {
            self.center.requestAuthorization(options: [.alert]) { _, _ in }
          }
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func isCatalog(_ request: UNNotificationRequest) -> Bool {
    request.identifier == identifier
  }

  func handle(_ response: UNNotificationResponse) -> Bool {
    guard isCatalog(response.notification.request) else { return false }
    let raw = response.actionIdentifier
    if raw == UNNotificationDefaultActionIdentifier {
      DispatchQueue.main.async { self.dispatch("open") }
    } else if raw.hasPrefix(identifier + ".") {
      let action = String(raw.dropFirst(identifier.count + 1))
      if ["open", "pause", "resume", "retry"].contains(action) {
        DispatchQueue.main.async { self.dispatch(action) }
      }
    }
    return true
  }

  private func update(_ arguments: [String: Any]) {
    if arguments["extendIosExecution"] as? Bool == true {
      if assertion == .invalid {
        assertion = UIApplication.shared.beginBackgroundTask(withName: "Verify Discover catalog") { [weak self] in
          self?.finishExecution()
          self?.dispatch("backgroundExpired")
        }
      }
    } else {
      finishExecution()
    }

    guard let title = arguments["title"] as? String, let body = arguments["body"] as? String,
          let openLabel = arguments["openLabel"] as? String else { return }
    let action = arguments["action"] as? String
    let terminal = arguments["announceOnIos"] as? Bool == true
    let active = arguments["keepRunning"] as? Bool == true
    let notice: String
    if terminal {
      notice = "outcome:" + body
    } else if let action = action {
      notice = action
    } else if active && (lastNotice == nil || lastNotice == "pause") {
      notice = "active"
    } else {
      return
    }
    guard notice != lastNotice else { return }
    lastNotice = notice
    sequence += 1
    let batch = sequence

    center.getNotificationSettings { [weak self] settings in
      guard let self = self,
            [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
      self.center.getNotificationCategories { categories in
        DispatchQueue.main.async {
          guard self.sequence == batch else { return }
          let content = UNMutableNotificationContent()
          content.title = title
          content.body = body
          content.categoryIdentifier = self.identifier
          var actions: [UNNotificationAction] = []
          if let action = action, let label = arguments["actionLabel"] as? String,
             ["pause", "resume", "retry"].contains(action) {
            actions.append(UNNotificationAction(identifier: self.identifier + "." + action, title: label, options: [.foreground]))
          }
          actions.append(UNNotificationAction(identifier: self.identifier + ".open", title: openLabel, options: [.foreground]))
          let category = UNNotificationCategory(identifier: self.identifier, actions: actions, intentIdentifiers: [])
          var updated = Set(categories.filter { $0.identifier != self.identifier })
          updated.insert(category)
          self.center.setNotificationCategories(updated)
          self.center.removeDeliveredNotifications(withIdentifiers: [self.identifier])
          self.center.add(UNNotificationRequest(identifier: self.identifier, content: content, trigger: nil))
        }
      }
    }
  }

  private func clear() {
    finishExecution()
    sequence += 1
    lastNotice = nil
    center.removePendingNotificationRequests(withIdentifiers: [identifier])
    center.removeDeliveredNotifications(withIdentifiers: [identifier])
  }

  private func dispatch(_ action: String) {
    if listening, let channel = channel {
      channel.invokeMethod("action", arguments: action)
    } else {
      if pending.count >= 8 { pending.removeFirst() }
      pending.append(action)
    }
  }

  private func finishExecution() {
    guard assertion != .invalid else { return }
    UIApplication.shared.endBackgroundTask(assertion)
    assertion = .invalid
  }
}
