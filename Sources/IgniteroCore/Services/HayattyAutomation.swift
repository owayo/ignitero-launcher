import AppKit
import Carbon

/// Hayatty.sdef の操作を、選んだ 1 つのプロセスに送る。
enum HayattyAutomation {
  static let bundleID = "dev.owayo.hayatty"

  case openDirectory(String)
  case runCommand(String)

  @MainActor private static var pendingLaunch: Task<NSRunningApplication, Error>?

  @MainActor
  private static func application(at url: URL) async throws -> NSRunningApplication {
    if let pendingLaunch { return try await pendingLaunch.value }
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    let candidates = running.filter { app in
      guard !app.isTerminated, app.bundleURL?.standardizedFileURL == url.standardizedFileURL else {
        return false
      }
      // アップデートで実行ファイルが削除された旧プロセスも Launch Services の一覧に残る。
      // その PID は macOS が Apple Events の許可対象として識別できない。
      var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
      return proc_pidpath(app.processIdentifier, &path, UInt32(path.count)) > 0
    }
    if let current = candidates.first(where: { $0.isActive })
      ?? candidates.max(by: { ($0.launchDate ?? .distantPast) < ($1.launchDate ?? .distantPast) })
    {
      return current
    }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    config.createsNewApplicationInstance = !running.isEmpty
    let launch = Task {
      try await NSWorkspace.shared.openApplication(at: url, configuration: config)
    }
    pendingLaunch = launch
    defer { pendingLaunch = nil }
    return try await launch.value
  }

  func perform() async throws {
    let path = LaunchService.applicationPath(for: .hayatty)
    guard FileManager.default.fileExists(atPath: path) else {
      throw LaunchError.terminalNotFound(.hayatty)
    }
    let app = try await Self.application(at: URL(fileURLWithPath: path, isDirectory: true))
    try await send(to: app.processIdentifier)
    await MainActor.run {
      NSApplication.shared.yieldActivation(to: app)
      app.activate(options: [])
    }
  }

  @concurrent
  func send(
    to pid: pid_t,
    deliver: @Sendable (NSAppleEventDescriptor) throws -> NSAppleEventDescriptor = {
      try $0.sendEvent(options: [.waitForReply, .canInteract], timeout: 60)
    }
  ) async throws {
    let target = NSAppleEventDescriptor(processIdentifier: pid)
    func request(_ code: String, _ params: [(String, NSAppleEventDescriptor)] = []) throws
      -> NSAppleEventDescriptor
    {
      let event = NSAppleEventDescriptor(
        eventClass: Self.fourCharCode("Hyty"), eventID: Self.fourCharCode(code),
        targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID),
        transactionID: AETransactionID(kAnyTransactionID))
      for (key, value) in params { event.setParam(value, forKeyword: Self.fourCharCode(key)) }
      let reply = try deliver(event)
      if let number = reply.paramDescriptor(forKeyword: keyErrorNumber)?.int32Value, number != 0 {
        let message = reply.paramDescriptor(forKeyword: keyErrorString)?.stringValue
        throw NSError(
          domain: NSOSStatusErrorDomain, code: Int(number),
          userInfo: message.map { [NSLocalizedDescriptionKey: $0] })
      }
      guard
        let id = reply.paramDescriptor(forKeyword: keyDirectObject)?.coerce(
          toDescriptorType: typeSInt32)
      else { throw LaunchError.scriptExecutionFailed("Hayatty が ID を返しませんでした。") }
      return id
    }
    switch self {
    case .openDirectory(let path):
      let directory = URL(fileURLWithPath: NSString(string: path).expandingTildeInPath).path
      _ = try request("NewW", [("Wdir", NSAppleEventDescriptor(string: directory))])
    case .runCommand(let command):
      let workspace = try request("NewW")
      let tab = try request("CurT", [("Wsid", workspace)])
      _ = try request(
        "Exec",
        [
          ("----", NSAppleEventDescriptor(string: command)), ("Wsid", workspace), ("Tbid", tab),
        ])
    }
  }

  private static func fourCharCode(_ string: String) -> UInt32 {
    string.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
  }
}
