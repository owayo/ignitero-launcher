import AppKit
import Foundation
import os

// MARK: - Launching プロトコル

public protocol Launching: Sendable {
  func launchApp(at path: String) async throws
  func openDirectory(_ path: String, editor: EditorType?) async throws
  func openInTerminal(_ path: String, terminal: TerminalType) async throws
  func executeCommand(
    _ command: String, workingDirectory: String?, terminal: TerminalType
  ) async throws
  func availableEditors() -> [EditorInfo]
  func availableTerminals() -> [TerminalInfo]
}

// MARK: - LaunchService 本体

public struct LaunchService: Launching, Sendable {
  private static let logger = Logger(subsystem: "com.ignitero.launcher", category: "Launch")
  private static let commandScriptPrefix = "ignitero-"
  private static let commandScriptExtension = "command"
  private static let staleCommandScriptTTL: TimeInterval = 5 * 60
  private static let terminalSystemPath = "/System/Applications/Utilities/Terminal.app"
  private static let terminalLegacyPath = "/Applications/Utilities/Terminal.app"
  private static var cmuxCLIPath: String {
    // 起動後のインストールと ~/Applications 配置にも、アプリの探索結果に合わせて追従する。
    resolveCmuxCLIPath(applicationPath: applicationPath(for: .cmux))
  }

  static func resolveCmuxCLIPath(
    applicationPath: String,
    preferredPaths: [String] = ["/opt/homebrew/bin/cmux", "/usr/local/bin/cmux"]
  ) -> String {
    let bundledPath = (applicationPath as NSString)
      .appendingPathComponent("Contents/Resources/bin/cmux")
    // Homebrew（Apple Silicon → Intel）を優先し、実行できない候補は飛ばす。
    return (preferredPaths + [bundledPath]).first {
      FileManager.default.isExecutableFile(atPath: $0)
    } ?? bundledPath
  }

  public init() {}

  // MARK: - エディタアプリ名マッピング

  public static func appName(for editor: EditorType) -> String {
    switch editor {
    case .windsurf: "Windsurf.app"
    case .cursor: "Cursor.app"
    case .vscode: "Visual Studio Code.app"
    case .antigravity: "Antigravity.app"
    case .zed: "Zed.app"
    }
  }

  /// エディタの表示名（対応表は `EditorType.displayName`）。
  public static func displayName(for editor: EditorType) -> String {
    editor.displayName
  }

  // MARK: - ターミナルアプリ名マッピング

  public static func appName(for terminal: TerminalType) -> String {
    switch terminal {
    case .terminal: "Terminal.app"
    case .iterm2: "iTerm.app"
    case .ghostty: "Ghostty.app"
    case .warp: "Warp.app"
    case .cmux: "cmux.app"
    }
  }

  public static func displayName(for terminal: TerminalType) -> String {
    switch terminal {
    case .terminal: "Terminal"
    case .iterm2: "iTerm2"
    case .ghostty: "Ghostty"
    case .warp: "Warp"
    case .cmux: "cmux"
    }
  }

  // MARK: - アプリケーションパス

  /// `/Applications` → `~/Applications` の順に探し、どちらにも無ければ既定パスを返す。
  ///
  /// アプリスキャン（`AppScanner.defaultScanTargets`）は `~/Applications` も対象に
  /// しているため、ここだけ `/Applications` 固定だと「ランチャーの検索結果には出るのに、
  /// エディタ／ターミナルとして開こうとすると `editorNotFound` で失敗する」という
  /// 不整合が起きる（管理者権限の無い環境ではホーム配下へインストールするのが普通）。
  /// 起動後にインストールされる場合があるため結果はキャッシュしない。
  private static func resolveApplicationPath(_ appName: String) -> String {
    let candidates = [
      "/Applications/\(appName)",
      NSString(string: "~/Applications/\(appName)").expandingTildeInPath,
    ]
    let fm = FileManager.default
    return candidates.first { fm.fileExists(atPath: $0) } ?? candidates[0]
  }

  public static func applicationPath(for editor: EditorType) -> String {
    resolveApplicationPath(appName(for: editor))
  }

  public static func applicationPath(for terminal: TerminalType) -> String {
    switch terminal {
    case .terminal:
      // Terminal.app は macOS 標準アプリなので /System を優先する。
      if FileManager.default.fileExists(atPath: terminalSystemPath) {
        terminalSystemPath
      } else {
        terminalLegacyPath
      }
    case .iterm2, .ghostty, .warp, .cmux:
      resolveApplicationPath(appName(for: terminal))
    }
  }

  // MARK: - ワークスペース検出

  private func findWorkspaceFile(in directoryPath: String) -> String? {
    let fm = FileManager.default
    let normalized = Self.normalizedDirectoryPath(directoryPath)
    guard let contents = try? fm.contentsOfDirectory(atPath: normalized) else {
      return nil
    }
    return contents.first { $0.hasSuffix(".code-workspace") }
      .map { (normalized as NSString).appendingPathComponent($0) }
  }

  // MARK: - AppleScript 生成

  public static func appleScript(
    for terminal: TerminalType,
    command: String,
    workingDirectory: String?
  ) -> String {
    let fullCommand = shellCommand(command, workingDirectory: workingDirectory)
    let scriptCommand = appleScriptEscaped(fullCommand)

    switch terminal {
    case .terminal:
      return """
        tell application "Terminal"
          do script "\(scriptCommand)"
          activate
        end tell
        """
    case .iterm2:
      return """
        tell application "iTerm"
          create window with default profile
          tell current session of current window
            write text "\(scriptCommand)"
          end tell
          activate
        end tell
        """
    case .ghostty:
      // Ghostty 1.4.0 で再確認した AppleScript API を使用する。
      return """
        tell application "Ghostty"
          activate
          set w to new window
          set term to focused terminal of selected tab of w
          input text "\(scriptCommand)\\n" to term
        end tell
        """
    case .cmux:
      // cmux 0.65.2 で再確認した AppleScript API を使用する。
      // cmux の sdef には Ghostty のような `send key` が無いため、`input text` に改行を含めて確定する。
      return """
        tell application "cmux"
          activate
          set w to new window
          set term to focused terminal of selected tab of w
          input text "\(scriptCommand)\\n" to term
        end tell
        """
    case .warp:
      return ""
    }
  }

  // MARK: - .command スクリプト生成

  public static func commandScript(
    command: String,
    workingDirectory: String?
  ) -> String {
    var lines = ["#!/bin/bash"]
    if let wd = workingDirectory {
      // 作業ディレクトリが消えている場合に別の cwd（通常 $HOME）でコマンドが
      // 実行されるのを防ぐ。AppleScript 経路の `cd ... && ...` と挙動を揃える。
      // `cd --` で `-` 始まりのディレクトリ名が bash で cd のオプションと誤認されるのを防ぐ。
      lines.append("\(directoryChangeCommand(wd)) || exit 1")
    }
    lines.append(command)
    lines.append("exit")
    return lines.joined(separator: "\n") + "\n"
  }

  private static func shellEscaped(_ value: String) -> String {
    // POSIX シェル向けに単一引用符でラップし、内部の単一引用符を安全にエスケープする。
    let escaped = value.replacingOccurrences(of: "'", with: "'\"'\"'")
    return "'\(escaped)'"
  }

  /// AppleScript と cmux CLI に渡すシェル入力を組み立てる。
  static func shellCommand(_ command: String, workingDirectory: String?) -> String {
    guard let workingDirectory else { return command }
    // 本体を eval の引数にまとめ、cd 失敗時に `;`・`||`・改行以降も実行されるのを防ぐ。
    // サブシェルを使わないため、export や cd の効果は対話シェルに残る。
    return "\(directoryChangeCommand(workingDirectory)) && eval \(shellEscaped(command))"
  }

  private static func directoryChangeCommand(_ directory: String) -> String {
    // 引用符内ではシェルが ~ を展開しないため、保存値を変えず実行時だけ展開する。
    let expanded = NSString(string: directory).expandingTildeInPath
    return "cd -- \(shellEscaped(expanded))"
  }

  static func normalizedDirectoryPath(_ path: String) -> String {
    if path != "/", path.hasSuffix("/") {
      return String(path.dropLast())
    }
    return path
  }

  private static func appleScriptEscaped(_ value: String) -> String {
    value
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "\"", with: "\\\"")
      .replacingOccurrences(of: "\n", with: "\\n")
      // CR も文字列の一部なので削除せず、AppleScript のエスケープで保持する。
      .replacingOccurrences(of: "\r", with: "\\r")
  }

  /// Process の stdout/stderr 破棄用に、各プロセス専用の書き込みハンドルを開く。
  ///
  /// `FileHandle.nullDevice` は読み取り用ハンドルとして扱われる環境があり、stdout/stderr
  /// に渡すと子プロセスが終了しないことがあるため使わない。
  private static func nullDeviceForWriting() throws -> FileHandle {
    try FileHandle(forWritingTo: URL(fileURLWithPath: "/dev/null"))
  }

  private static func discardedOutputHandles() throws -> (
    standardOutput: FileHandle, standardError: FileHandle
  ) {
    let standardOutput = try nullDeviceForWriting()
    do {
      let standardError = try nullDeviceForWriting()
      return (standardOutput, standardError)
    } catch {
      try? standardOutput.close()
      throw error
    }
  }

  private static func discardOutput(for process: Process) throws {
    let handles = try discardedOutputHandles()
    process.standardOutput = handles.standardOutput
    process.standardError = handles.standardError
  }

  private static func closeFileHandle(_ handle: Any?) {
    if let handle = handle as? FileHandle {
      try? handle.close()
    }
  }

  private static func closeDiscardedOutputHandles(for process: Process) {
    closeFileHandle(process.standardOutput)
    closeFileHandle(process.standardError)
  }

  /// 一時 .command ファイルの増殖を防ぐため、古いスクリプトを削除する。
  @discardableResult
  static func cleanupStaleCommandScripts(
    in directory: URL = FileManager.default.temporaryDirectory,
    olderThan threshold: TimeInterval = staleCommandScriptTTL,
    now: Date = Date()
  ) -> Int {
    let fm = FileManager.default
    guard
      let files = try? fm.contentsOfDirectory(
        at: directory,
        includingPropertiesForKeys: [
          .isRegularFileKey, .contentModificationDateKey, .creationDateKey,
        ],
        options: [.skipsHiddenFiles]
      )
    else {
      return 0
    }

    var removedCount = 0
    for fileURL in files {
      let fileName = fileURL.lastPathComponent
      guard
        fileName.hasPrefix(commandScriptPrefix),
        fileURL.pathExtension == commandScriptExtension
      else { continue }

      guard
        let values = try? fileURL.resourceValues(forKeys: [
          .isRegularFileKey, .contentModificationDateKey, .creationDateKey,
        ]),
        values.isRegularFile ?? false
      else { continue }

      let modifiedAt = values.contentModificationDate ?? values.creationDate ?? now
      guard now.timeIntervalSince(modifiedAt) >= threshold else { continue }

      do {
        try fm.removeItem(at: fileURL)
        removedCount += 1
      } catch {
        Self.logger.debug(
          "Failed to remove stale command script: \(fileURL.path, privacy: .public)")
      }
    }

    return removedCount
  }

  // MARK: - 実行処理

  public func launchApp(at path: String) async throws {
    let url = URL(fileURLWithPath: path)
    let config = NSWorkspace.OpenConfiguration()
    try await NSWorkspace.shared.openApplication(at: url, configuration: config)
  }

  public func openDirectory(_ path: String, editor: EditorType?) async throws {
    if let editor {
      let editorPath = Self.applicationPath(for: editor)
      let editorURL = URL(fileURLWithPath: editorPath)
      let fm = FileManager.default

      guard fm.fileExists(atPath: editorPath) else {
        Self.logger.error("Editor not found: \(editorPath)")
        throw LaunchError.editorNotFound(editor)
      }

      // .code-workspace ファイルがあればそちらを開く（Zed は非対応のためディレクトリを直接開く）
      let targetURL: URL
      if editor.supportsCodeWorkspace, let workspacePath = findWorkspaceFile(in: path) {
        targetURL = URL(fileURLWithPath: workspacePath)
      } else {
        targetURL = URL(fileURLWithPath: path)
      }

      let config = NSWorkspace.OpenConfiguration()
      try await NSWorkspace.shared.open(
        [targetURL],
        withApplicationAt: editorURL,
        configuration: config
      )
    } else {
      let url = URL(fileURLWithPath: path)
      NSWorkspace.shared.open(url)
    }
  }

  public func openInTerminal(_ path: String, terminal: TerminalType) async throws {
    let terminalPath = Self.applicationPath(for: terminal)

    guard FileManager.default.fileExists(atPath: terminalPath) else {
      throw LaunchError.terminalNotFound(terminal)
    }

    switch terminal {
    case .cmux:
      // cmux を起動（未起動時）→ --cwd でワークスペース作成 → 選択 → 最前面化
      try await Self.ensureCmuxRunning()
      try Self.createCmuxWorkspaceWithCwd(path: path)
    default:
      let terminalURL = URL(fileURLWithPath: terminalPath)
      let dirURL = URL(fileURLWithPath: path)
      let config = NSWorkspace.OpenConfiguration()
      try await NSWorkspace.shared.open(
        [dirURL],
        withApplicationAt: terminalURL,
        configuration: config
      )
    }
  }

  public func executeCommand(
    _ command: String,
    workingDirectory: String?,
    terminal: TerminalType
  ) async throws {
    switch terminal {
    case .terminal, .iterm2, .ghostty, .cmux:
      let script = Self.appleScript(
        for: terminal,
        command: command,
        workingDirectory: workingDirectory
      )
      do {
        try Self.executeAppleScript(script, terminal: terminal)
      } catch {
        switch terminal {
        case .ghostty:
          // Ghostty は設定やバージョン差分で AppleScript が無効な場合があるため .command 方式にフォールバックする。
          Self.logger.debug(
            "Ghostty AppleScript failed. Falling back to command script: \(error.localizedDescription, privacy: .public)"
          )
          try await Self.executeCommandViaCommandScript(
            command,
            workingDirectory: workingDirectory,
            terminal: terminal
          )
        case .cmux:
          // cmux は古いバージョンや設定差分を考慮し、既存の CLI 実行へフォールバックする。
          Self.logger.debug(
            "cmux AppleScript failed. Falling back to CLI: \(error.localizedDescription, privacy: .public)"
          )
          try await Self.executeCommandViaCmuxCLI(
            command,
            workingDirectory: workingDirectory
          )
        default:
          throw error
        }
      }

    case .warp:
      try await Self.executeCommandViaCommandScript(
        command,
        workingDirectory: workingDirectory,
        terminal: terminal
      )
    }
  }

  private static func executeAppleScript(_ script: String, terminal: TerminalType) throws {
    let process = Process()
    let stderrPipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = ["-e", script]
    // stdout を破棄してカーネルバッファ溢れによるデッドロックを防ぐ
    process.standardOutput = try nullDeviceForWriting()
    defer { closeFileHandle(process.standardOutput) }
    process.standardError = stderrPipe
    // エラー時の FD リークを防ぐため、ハンドル取得直後に defer で閉じる（cmux CLI 経路と同じ方針）。
    let stderrHandle = stderrPipe.fileHandleForReading
    defer { try? stderrHandle.close() }
    try process.run()
    let stderrData = stderrHandle.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      let stderrText = String(data: stderrData, encoding: .utf8)?
        .trimmingCharacters(in: .whitespacesAndNewlines)
      let message =
        if let stderrText, !stderrText.isEmpty {
          stderrText
        } else {
          "osascript exited with status \(process.terminationStatus)"
        }
      Self.logger.error(
        "AppleScript execution failed (\(terminal.rawValue), status: \(process.terminationStatus)): \(message, privacy: .public)"
      )
      throw LaunchError.scriptExecutionFailed(message)
    }
  }

  private static func executeCommandViaCommandScript(
    _ command: String,
    workingDirectory: String?,
    terminal: TerminalType
  ) async throws {
    // 端末の存在確認を一時ファイルの作成より先に行う。逆順だと未インストールの端末を
    // 指定したとき、書き出し済みの `.command` が削除されないまま throw して
    // $TMPDIR にゴミが残る（cleanupStaleCommandScripts が拾うまで滞留する）。
    let terminalPath = Self.applicationPath(for: terminal)
    guard FileManager.default.fileExists(atPath: terminalPath) else {
      throw LaunchError.terminalNotFound(terminal)
    }

    _ = Self.cleanupStaleCommandScripts()
    let scriptContent = Self.commandScript(
      command: command,
      workingDirectory: workingDirectory
    )
    let tempDir = FileManager.default.temporaryDirectory
    let scriptPath = tempDir.appendingPathComponent(
      "\(Self.commandScriptPrefix)\(UUID().uuidString).\(Self.commandScriptExtension)"
    )
    try scriptContent.write(to: scriptPath, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o755],
      ofItemAtPath: scriptPath.path
    )

    let terminalURL = URL(fileURLWithPath: terminalPath)
    let config = NSWorkspace.OpenConfiguration()
    try await NSWorkspace.shared.open(
      [scriptPath],
      withApplicationAt: terminalURL,
      configuration: config
    )
  }

  private static func executeCommandViaCmuxCLI(
    _ command: String,
    workingDirectory: String?
  ) async throws {
    try await Self.ensureCmuxRunning()
    let fullCommand = shellCommand(command, workingDirectory: workingDirectory)
    try Self.createAndFocusCmuxWorkspace(command: fullCommand)
  }

  private static let cmuxBundleID = "com.cmuxterm.app"
  private static let cmuxSocketTimeout: TimeInterval = 10
  // macOS 26 の SwiftPM 並列テスト環境では短命プロセスの終了検出が数秒遅れることがある。
  private static let cmuxPingTimeout: TimeInterval = 5
  private static let cmuxSocketPollInterval: useconds_t = 200_000  // 200ミリ秒

  /// cmux が起動していなければ起動し、CLI の ping で疎通確認する。
  /// ソケットパスは cmux CLI が自動検出するため、パスのハードコードは不要。
  private static func ensureCmuxRunning() async throws {
    guard FileManager.default.isExecutableFile(atPath: cmuxCLIPath) else {
      throw LaunchError.terminalNotFound(.cmux)
    }

    let isRunning = !NSRunningApplication.runningApplications(
      withBundleIdentifier: cmuxBundleID
    ).isEmpty

    if !isRunning {
      let appPath = applicationPath(for: .cmux)
      guard FileManager.default.fileExists(atPath: appPath) else {
        throw LaunchError.terminalNotFound(.cmux)
      }
      let config = NSWorkspace.OpenConfiguration()
      config.activates = false
      try await NSWorkspace.shared.openApplication(
        at: URL(fileURLWithPath: appPath), configuration: config
      )
    }

    // cmux CLI の ping で疎通確認（CLI がソケットパスを自動検出する）
    // 協調スレッドプールをブロックしないよう Task.sleep を使用する。
    let deadline = Date().addingTimeInterval(cmuxSocketTimeout)
    while Date() < deadline {
      if runCmuxPing(timeout: cmuxPingTimeout) {
        return
      }
      try? await Task.sleep(nanoseconds: UInt64(cmuxSocketPollInterval) * 1000)
    }
    throw LaunchError.scriptExecutionFailed(
      "cmux socket did not become available within \(Int(cmuxSocketTimeout))s"
    )
  }

  /// cmux CLI の ping を安全に実行する。
  ///
  /// `Process.run()` に失敗したタスクで `waitUntilExit()` や `terminationStatus` を呼ぶと
  /// Foundation の例外でプロセスが終了するため、起動成功時だけ終了状態を確認する。
  static func runCmuxPing(
    cliPath: String = cmuxCLIPath,
    timeout: TimeInterval = cmuxPingTimeout
  ) -> Bool {
    guard FileManager.default.isExecutableFile(atPath: cliPath) else {
      return false
    }

    let process = Process()
    process.executableURL = URL(fileURLWithPath: cliPath)
    process.arguments = ["ping"]
    do {
      try discardOutput(for: process)
    } catch {
      logger.debug(
        "cmux ping failed to open /dev/null: \(error.localizedDescription, privacy: .public)")
      return false
    }
    defer { closeDiscardedOutputHandles(for: process) }

    do {
      try process.run()
    } catch {
      logger.debug("cmux ping failed to launch: \(error.localizedDescription, privacy: .public)")
      return false
    }

    let deadline = Date().addingTimeInterval(max(timeout, 0.01))
    while process.isRunning {
      if Date() >= deadline {
        logger.debug("cmux ping timed out after \(timeout, privacy: .public)s")
        process.terminate()
        return false
      }
      Thread.sleep(forTimeInterval: 0.02)
    }
    return process.terminationStatus == 0
  }

  /// cmux CLI コマンドを実行し、stdout を返す。事前に ensureCmuxRunning() を呼ぶこと。
  @discardableResult
  static func executeCmuxCLI(
    _ arguments: [String],
    cliPath: String = cmuxCLIPath,
    openOutputHandle: (URL) throws -> FileHandle = { try FileHandle(forWritingTo: $0) }
  ) throws -> String {
    guard FileManager.default.fileExists(atPath: cliPath) else {
      throw LaunchError.terminalNotFound(.cmux)
    }
    let fm = FileManager.default
    let tempDir = fm.temporaryDirectory
    let stdoutURL = tempDir.appendingPathComponent("ignitero-cmux-stdout-\(UUID().uuidString).log")
    let stderrURL = tempDir.appendingPathComponent("ignitero-cmux-stderr-\(UUID().uuidString).log")
    // ハンドル取得前に失敗しても、一時ファイルを必ず削除する。
    // 後から登録するハンドルの close が先に実行されるよう、この defer を最初に置く。
    defer {
      try? fm.removeItem(at: stdoutURL)
      try? fm.removeItem(at: stderrURL)
    }
    _ = fm.createFile(atPath: stdoutURL.path, contents: nil)
    _ = fm.createFile(atPath: stderrURL.path, contents: nil)
    // 各ハンドルは取得直後に close を登録し、途中の失敗でも FD を残さない。
    let stdoutHandle = try openOutputHandle(stdoutURL)
    defer { try? stdoutHandle.close() }
    let stderrHandle = try openOutputHandle(stderrURL)
    defer { try? stderrHandle.close() }

    let process = Process()
    process.executableURL = URL(fileURLWithPath: cliPath)
    process.arguments = arguments
    process.standardOutput = stdoutHandle
    process.standardError = stderrHandle
    try process.run()
    process.waitUntilExit()
    try? stdoutHandle.synchronize()
    try? stderrHandle.synchronize()
    let stdoutData = (try? Data(contentsOf: stdoutURL)) ?? Data()
    let stderrData = (try? Data(contentsOf: stderrURL)) ?? Data()
    guard process.terminationStatus == 0 else {
      let stderrText = String(data: stderrData, encoding: .utf8)?
        .trimmingCharacters(in: .whitespacesAndNewlines)
      let message =
        if let stderrText, !stderrText.isEmpty {
          stderrText
        } else {
          "cmux CLI exited with status \(process.terminationStatus)"
        }
      logger.error("cmux CLI failed: \(message, privacy: .public)")
      throw LaunchError.scriptExecutionFailed(message)
    }
    return String(data: stdoutData, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
  }

  /// new-workspace の出力（例: "OK <UUID>"）からワークスペース ID を抽出する。
  private static func parseWorkspaceID(from output: String) -> String? {
    // "OK <UUID>" 形式
    let parts = output.split(separator: " ", maxSplits: 1)
    guard parts.count == 2, parts[0] == "OK" else { return nil }
    return String(parts[1])
  }

  /// cmux で指定ディレクトリをカレントディレクトリとしてワークスペースを作成し、最前面にする。
  private static func createCmuxWorkspaceWithCwd(path: String) throws {
    let output = try executeCmuxCLI(["new-workspace", "--cwd", path])
    // 作成したワークスペースを選択
    if let wsID = parseWorkspaceID(from: output) {
      _ = try? executeCmuxCLI(["select-workspace", "--workspace", wsID])
    }
    activateCmux()
  }

  /// cmux でワークスペースを作成し、選択して最前面にする。
  private static func createAndFocusCmuxWorkspace(command: String) throws {
    let output = try executeCmuxCLI(["new-workspace", "--command", command])
    // 作成したワークスペースを選択
    if let wsID = parseWorkspaceID(from: output) {
      _ = try? executeCmuxCLI(["select-workspace", "--workspace", wsID])
    }
    activateCmux()
  }

  /// AppleScript で cmux を最前面化する（最小化解除含む）。
  private static func activateCmux() {
    let activateProcess = Process()
    activateProcess.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    activateProcess.arguments = ["-e", "tell application \"cmux\" to activate"]

    do {
      try discardOutput(for: activateProcess)
      defer { closeDiscardedOutputHandles(for: activateProcess) }
      try activateProcess.run()
      activateProcess.waitUntilExit()
    } catch {
      logger.debug(
        "cmux activation failed to launch: \(error.localizedDescription, privacy: .public)")
      return
    }
  }

  public func availableEditors() -> [EditorInfo] {
    let fm = FileManager.default
    return EditorType.allCases.map { editor in
      let appPath = Self.applicationPath(for: editor)
      let installed = fm.fileExists(atPath: appPath)
      let iconPath = installed ? Self.resolveIconPath(for: appPath) : nil
      return EditorInfo(
        id: editor,
        name: Self.displayName(for: editor),
        appName: Self.appName(for: editor),
        installed: installed,
        iconPath: iconPath
      )
    }
  }

  public func availableTerminals() -> [TerminalInfo] {
    let fm = FileManager.default
    return TerminalType.allCases.map { terminal in
      let appPath = Self.applicationPath(for: terminal)
      let installed = fm.fileExists(atPath: appPath)
      let iconPath = installed ? Self.resolveIconPath(for: appPath) : nil
      return TerminalInfo(
        id: terminal,
        name: Self.displayName(for: terminal),
        appName: Self.appName(for: terminal),
        installed: installed,
        iconPath: iconPath
      )
    }
  }

  /// アプリの Info.plist から CFBundleIconFile を読み取り、正しいアイコンパスを返す。
  private static func resolveIconPath(for appPath: String) -> String? {
    let plistPath = "\(appPath)/Contents/Info.plist"
    guard let plist = NSDictionary(contentsOfFile: plistPath),
      let iconFile = plist["CFBundleIconFile"] as? String
    else {
      // フォールバック: AppIcon.icns を試す
      let fallback = "\(appPath)/Contents/Resources/AppIcon.icns"
      return FileManager.default.fileExists(atPath: fallback) ? fallback : nil
    }
    let iconName = iconFile.hasSuffix(".icns") ? iconFile : "\(iconFile).icns"
    let fullPath = "\(appPath)/Contents/Resources/\(iconName)"
    return FileManager.default.fileExists(atPath: fullPath) ? fullPath : nil
  }
}

// MARK: - LaunchError 定義

public enum LaunchError: Error, Sendable {
  case editorNotFound(EditorType)
  case terminalNotFound(TerminalType)
  case scriptExecutionFailed(String)
}
