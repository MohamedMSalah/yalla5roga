import Flutter
import Foundation

/// iOS owns HTTP transport and can finish a response while Flutter is suspended.
/// Dart owns the manifest, SHA-256 verification, checkpoints, and installation.
final class CatalogBackgroundTransfer: NSObject, URLSessionDownloadDelegate {
  static let shared = CatalogBackgroundTransfer()
  static let identifier = "com.yalla5roga.public-catalog.transfer.v1"

  private struct Request: Codable, Equatable {
    let artifact: String
    let url: URL
    let offset: Int
    let expectedBytes: Int
    let etag: String?

    var key: String { "\(artifact).\(offset)" }

    init?(arguments: [String: Any]) {
      guard let artifact = arguments["artifact"] as? String,
            artifact.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil,
            let rawURL = arguments["url"] as? String, let url = URL(string: rawURL),
            url.scheme == "https", url.host != nil, url.user == nil,
            url.password == nil, url.fragment == nil,
            let offset = arguments["offset"] as? Int,
            let expectedBytes = arguments["expectedBytes"] as? Int,
            expectedBytes > 0, expectedBytes <= 64 * 1024 * 1024,
            offset >= 0, offset < expectedBytes else { return nil }
      self.artifact = artifact
      self.url = url
      self.offset = offset
      self.expectedBytes = expectedBytes
      self.etag = arguments["etag"] as? String
    }

    var urlRequest: URLRequest {
      var request = URLRequest(url: url)
      request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
      if offset > 0 {
        request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range")
        if let etag = etag { request.setValue(etag, forHTTPHeaderField: "If-Range") }
      }
      return request
    }

    func hasSameOrigin(as responseURL: URL?) -> Bool {
      responseURL?.scheme == "https" &&
        url.host?.lowercased() == responseURL?.host?.lowercased() &&
        (url.port ?? 443) == (responseURL?.port ?? 443)
    }
  }

  private struct Response: Codable {
    let request: Request
    let status: Int
    let bodyBytes: Int
    let range: String?
    let etag: String?

    func payload(for target: Request, fileURL: URL) -> [String: Any]? {
      if request == target {
        return responseData(status: status, fileURL: fileURL, count: bodyBytes, range: range, start: 0)
      }
      let sourceOffset = status == 200 ? 0 : request.offset
      guard request.url == target.url, request.artifact == target.artifact,
            request.expectedBytes == target.expectedBytes,
            target.offset >= sourceOffset,
            target.etag == nil || target.etag == etag,
            bodyBytes == target.expectedBytes - sourceOffset else { return nil }
      return responseData(
        status: 206, fileURL: fileURL, count: target.expectedBytes - target.offset,
        range: "bytes \(target.offset)-\(target.expectedBytes - 1)/\(target.expectedBytes)",
        start: target.offset - sourceOffset
      )
    }

    private func responseData(
      status: Int, fileURL: URL, count: Int, range: String?, start: Int
    ) -> [String: Any] {
      var data: [String: Any] = [
        "status": status, "path": fileURL.path, "contentLength": count, "readOffset": start,
      ]
      data["contentRange"] = range
      data["etag"] = etag
      return data
    }
  }

  private struct ResumeData: Codable {
    let request: Request
    let data: Data
  }

  private let queue = DispatchQueue(label: "com.yalla5roga.catalog-transport")
  private let files = FileManager.default
  private var channel: FlutterMethodChannel?
  private var results: [String: FlutterResult] = [:]
  private var attachedTask: [String: Int] = [:]
  private var cancelRequested: Set<String> = []
  private var canceling: Set<Int> = []
  private var lastProgress: [Int: TimeInterval] = [:]
  private var activeArtifact: String?
  private var backgroundCompletion: (() -> Void)?
  private lazy var session: URLSession = {
    let config = URLSessionConfiguration.background(withIdentifier: Self.identifier)
    config.isDiscretionary = false
    config.sessionSendsLaunchEvents = true
    config.httpCookieStorage = nil
    config.httpShouldSetCookies = false
    config.urlCredentialStorage = nil
    config.urlCache = nil
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    config.timeoutIntervalForResource = 3_600
    let delegates = OperationQueue()
    delegates.maxConcurrentOperationCount = 1
    delegates.underlyingQueue = queue
    return URLSession(configuration: config, delegate: self, delegateQueue: delegates)
  }()

  func attach(to messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "yalla5roga/catalog_transfer", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      self.queue.async {
        switch call.method {
        case "fetch":
          guard let args = call.arguments as? [String: Any], let request = Request(arguments: args) else {
            self.reply(result, FlutterError(code: "catalog_request", message: nil, details: nil))
            return
          }
          self.start(request, result: result)
        case "cancel":
          let args = call.arguments as? [String: Any]
          let artifact = args?["artifact"] as? String
          let offset = args?["offset"] as? Int
          if let artifact = artifact, let offset = offset {
            self.cancel(key: "\(artifact).\(offset)", result: result)
          } else {
            self.reply(result, nil)
          }
        case "discard":
          if let artifact = call.arguments as? String { self.removeFiles(artifact: artifact) }
          self.reply(result, nil)
        default:
          self.reply(result, FlutterMethodNotImplemented)
        }
      }
    }
  }

  func reconnect(completion: @escaping () -> Void) {
    queue.async {
      self.backgroundCompletion = completion
      _ = self.session
    }
  }

  private func start(_ request: Request, result: @escaping FlutterResult) {
    guard results[request.key] == nil else {
      reply(result, FlutterError(code: "catalog_transport_active", message: nil, details: nil))
      return
    }
    activeArtifact = request.artifact
    do {
      let directory = try transferDirectory()
      for existing in try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        where !existing.lastPathComponent.hasPrefix(request.artifact + ".") {
        try? files.removeItem(at: existing)
      }
      let fileURL = directory.appendingPathComponent(request.artifact + ".body")
      let metadata = directory.appendingPathComponent(request.artifact + ".response")
      if let data = try? Data(contentsOf: metadata),
         let response = try? JSONDecoder().decode(Response.self, from: data),
         let bytes = try? fileSize(fileURL), bytes == response.bodyBytes,
         let payload = response.payload(for: request, fileURL: fileURL) {
        reply(result, payload)
        return
      }
      results[request.key] = result
      session.getAllTasks { [weak self] allTasks in
        guard let self = self else { return }
        self.queue.async {
          guard self.results[request.key] != nil, !self.cancelRequested.contains(request.key) else { return }
          if let existing = allTasks.first(where: { self.original($0) == request &&
            ($0.state == .running || $0.state == .suspended) }) {
            self.attachedTask[request.key] = existing.taskIdentifier
            if existing.state == .suspended { existing.resume() }
            self.publish(request, received: existing.countOfBytesReceived, task: existing, force: true)
            return
          }
          for task in allTasks where self.original(task) != request { task.cancel() }
          let resumeURL = directory.appendingPathComponent(request.key + ".resume")
          let saved = (try? Data(contentsOf: resumeURL)).flatMap {
            try? JSONDecoder().decode(ResumeData.self, from: $0)
          }
          let task: URLSessionDownloadTask
          if let saved = saved, saved.request == request {
            task = self.session.downloadTask(withResumeData: saved.data)
          } else {
            task = self.session.downloadTask(with: request.urlRequest)
          }
          task.taskDescription = (try? JSONEncoder().encode(request)).flatMap { String(data: $0, encoding: .utf8) }
          task.countOfBytesClientExpectsToReceive = Int64(request.expectedBytes - request.offset)
          self.attachedTask[request.key] = task.taskIdentifier
          task.resume()
          try? self.files.removeItem(at: resumeURL)
        }
      }
    } catch {
      reply(result, transportError(error))
    }
  }

  private func cancel(key: String, result: @escaping FlutterResult) {
    cancelRequested.insert(key)
    session.getAllTasks { [weak self] allTasks in
      guard let self = self else { return }
      self.queue.async {
        let found = allTasks.compactMap { $0 as? URLSessionDownloadTask }
          .first { self.original($0)?.key == key && ($0.state == .running || $0.state == .suspended) }
        guard let task = found, let request = self.original(task) else {
          self.cancelRequested.remove(key)
          self.finish(key, value: FlutterError(code: "catalog_canceled", message: nil, details: nil))
          self.reply(result, nil)
          return
        }
        self.canceling.insert(task.taskIdentifier)
        task.cancel(byProducingResumeData: { data in
          self.queue.async {
            self.saveResume(data, for: request)
            self.canceling.remove(task.taskIdentifier)
            self.cancelRequested.remove(key)
            self.finish(key, value: FlutterError(code: "catalog_canceled", message: nil, details: nil))
            self.reply(result, nil)
          }
        })
      }
    }
  }

  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
  ) {
    guard let request = original(downloadTask) else { downloadTask.cancel(); return }
    guard ownsResult(request, task: downloadTask) else { return }
    guard totalBytesWritten <= request.expectedBytes else {
      downloadTask.cancel()
      finish(request.key, value: FlutterError(code: "catalog_size", message: nil, details: nil))
      return
    }
    publish(request, received: totalBytesWritten, task: downloadTask)
  }

  private func publish(_ request: Request, received: Int64, task: URLSessionTask, force: Bool = false) {
    guard results[request.key] != nil, received > 0,
          received <= request.expectedBytes - request.offset,
          request.offset == 0 || (task.response as? HTTPURLResponse)?.statusCode == 206 else { return }
    let now = ProcessInfo.processInfo.systemUptime
    if !force, let previous = lastProgress[task.taskIdentifier], now - previous < 0.5 { return }
    lastProgress[task.taskIdentifier] = now
    DispatchQueue.main.async {
      self.channel?.invokeMethod("progress", arguments: [
        "artifact": request.artifact, "offset": request.offset, "bytes": received,
      ])
    }
  }

  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
    guard let request = original(downloadTask), ownsResult(request, task: downloadTask),
          activeArtifact == nil || activeArtifact == request.artifact else { return }
    guard let response = downloadTask.response as? HTTPURLResponse, request.hasSameOrigin(as: response.url) else {
      finish(request.key, value: FlutterError(code: "catalog_origin", message: nil, details: nil))
      return
    }
    let serverStatus = response.statusCode
    let etag = response.value(forHTTPHeaderField: "ETag")
    guard serverStatus == 200 || serverStatus == 206 else {
      var errorResponse: [String: Any] = ["status": serverStatus]
      errorResponse["etag"] = etag
      errorResponse["contentRange"] = response.value(forHTTPHeaderField: "Content-Range")
      finish(request.key, value: errorResponse)
      return
    }
    do {
      let count = try fileSize(location)
      let start = serverStatus == 200 || count == request.expectedBytes ? 0 : request.offset
      if serverStatus == 206 {
        let value = response.value(forHTTPHeaderField: "Content-Range") ?? ""
        let expectedEnd = "-\(request.expectedBytes - 1)/\(request.expectedBytes)"
        guard value.hasPrefix("bytes "), value.hasSuffix(expectedEnd),
              let servedOffset = Int(value.dropFirst(6).dropLast(expectedEnd.count)),
              servedOffset >= start, servedOffset < request.expectedBytes,
              count == request.expectedBytes - start else {
          finish(request.key, value: FlutterError(code: "catalog_range", message: nil, details: nil))
          return
        }
      }
      guard count == request.expectedBytes - start else {
        finish(request.key, value: FlutterError(code: "catalog_size", message: nil, details: nil))
        return
      }
      let directory = try transferDirectory()
      let fileURL = directory.appendingPathComponent(request.artifact + ".body")
      let metadata = directory.appendingPathComponent(request.artifact + ".response")
      let savedResponse = Response(
        request: request, status: start == 0 ? 200 : 206, bodyBytes: count,
        range: start == 0 ? nil : "bytes \(start)-\(request.expectedBytes - 1)/\(request.expectedBytes)",
        etag: etag
      )
      try JSONEncoder().encode(savedResponse).write(to: metadata, options: .atomic)
      try? files.removeItem(at: fileURL)
      try files.moveItem(at: location, to: fileURL)
      finish(request.key, value: savedResponse.payload(for: request, fileURL: fileURL))
    } catch {
      finish(request.key, value: transportError(error))
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    lastProgress.removeValue(forKey: task.taskIdentifier)
    guard !canceling.contains(task.taskIdentifier), let request = original(task), ownsResult(request, task: task),
          let error = error else { return }
    let data = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data
    saveResume(data, for: request)
    finish(request.key, value: transportError(error))
  }

  func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    let completion = backgroundCompletion
    backgroundCompletion = nil
    if let completion = completion { DispatchQueue.main.async(execute: completion) }
  }

  private func original(_ task: URLSessionTask) -> Request? {
    guard let description = task.taskDescription else { return nil }
    return try? JSONDecoder().decode(Request.self, from: Data(description.utf8))
  }

  private func ownsResult(_ request: Request, task: URLSessionTask) -> Bool {
    guard let taskId = attachedTask[request.key] else { return true }
    return taskId == task.taskIdentifier
  }

  private func saveResume(_ data: Data?, for request: Request) {
    guard let data = data, activeArtifact == nil || activeArtifact == request.artifact,
          let directory = try? transferDirectory() else { return }
    let resume = ResumeData(request: request, data: data)
    try? JSONEncoder().encode(resume).write(to: directory.appendingPathComponent(request.key + ".resume"), options: .atomic)
  }

  private func transferDirectory() throws -> URL {
    let support = try files.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    var directory = support.appendingPathComponent("DiscoverCatalogTransport", isDirectory: true)
    if !files.fileExists(atPath: directory.path) {
      try files.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [
        .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication,
      ])
      var properties = URLResourceValues()
      properties.isExcludedFromBackup = true
      try directory.setResourceValues(properties)
    }
    return directory
  }

  private func removeFiles(artifact: String) {
    guard let directory = try? transferDirectory(),
          let contents = try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
    for file in contents where file.lastPathComponent.hasPrefix(artifact + ".") {
      try? files.removeItem(at: file)
    }
  }

  private func fileSize(_ file: URL) throws -> Int {
    try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
  }

  private func transportError(_ error: Error) -> FlutterError {
    let value = error as NSError
    let outOfSpace = value.domain == NSCocoaErrorDomain && value.code == NSFileWriteOutOfSpaceError
    return FlutterError(code: outOfSpace ? "catalog_storage" : "catalog_transport", message: nil, details: nil)
  }

  private func finish(_ key: String, value: Any?) {
    attachedTask.removeValue(forKey: key)
    if let result = results.removeValue(forKey: key) { reply(result, value) }
  }

  private func reply(_ result: @escaping FlutterResult, _ value: Any?) {
    DispatchQueue.main.async { result(value) }
  }
}
