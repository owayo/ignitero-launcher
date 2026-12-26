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
    bundledCmuxCLIPath(applicationPath: applicationPath(for: .cmux))
  }

  /// cmux.app に同梱された CLI のパスを返す。
  ///
  /// cmux 2.x の CLI は、アプリ向けの操作（`open` など）の送り先を、自分を含むアプリバンドルから
  /// 求める。PATH 上の `cmux`（Homebrew の配置など）は別のビルドを指していることがあるため使わない。
  static func bundledCmuxCLIPath(applicationPath: String) -> String {
    (applicationPath as NSString).appendingPathComponent("Contents/Resources/bin/cmux")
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
    case .hayatty: "Hayatty.app"
    }
  }

  public static func displayName(for terminal: TerminalType) -> String {
    switch terminal {
    case .terminal: "Terminal"
    case .iterm2: "iTerm2"
    case .ghostty: "Ghostty"
    case .warp: "Warp"
    case .cmux: "cmux"
    case .hayatty: "Hayatty"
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
    case .iterm2, .ghostty, .warp, .cmux, .hayatty:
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
      // 作成と入力の間に別の窓が前面に出ても、作成した窓にだけ送る。
      return """
        tell application "iTerm"
          set targetWindow to (create window with default profile)
          tell current session of targetWindow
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
    case .hayatty:
      return """
        tell application id "\(HayattyAutomation.bundleID)"
          set newWorkspace to (create workspace) as integer
          set targetTab to (current tab ID workspace ID newWorkspace) as integer
          do script "\(scriptCommand)" workspace ID newWorkspace tab ID targetTab
          return result as integer
        end tell
        """
    case .cmux, .warp:
      // cmux 2.0.0 の辞書は標準スイートだけで、`new window` や `input text` が無い。
      // cmux は CLI（`runCommandWithCmuxCLI`）、Warp は `.command` で実行する。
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
      // `cmux open` はファイルも開くため、cmux を起動する前にディレクトリであることを確かめる。
      let directory = try Self.cmuxDirectoryPath(path)
      try await Self.ensureCmuxRunning()
      try Self.openDirectoryWithCmuxCLI(directory)
      Self.activateCmux()
    case .hayatty:
      try await HayattyAutomation.openDirectory(path).perform()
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
    case .terminal, .iterm2, .ghostty:
      let script = Self.appleScript(
        for: terminal,
        command: command,
        workingDirectory: workingDirectory
      )
      do {
        try Self.executeAppleScript(script, terminal: terminal)
      } catch {
        guard terminal == .ghostty else { throw error }
        // Ghostty は設定やバージョン差分で AppleScript が無効な場合があるため .command 方式にフォールバックする。
        Self.logger.debug("Ghostty の AppleScript に失敗したため .command で実行します")
        try await Self.executeCommandViaCommandScript(
          command,
          workingDirectory: workingDirectory,
          terminal: terminal
        )
      }

    case .cmux:
      try await Self.ensureCmuxRunning()
      try Self.runCommandWithCmuxCLI(command, workingDirectory: workingDirectory)
      Self.activateCmux()

    case .hayatty:
      let input = Self.shellCommand(command, workingDirectory: workingDirectory)
      try await HayattyAutomation.runCommand(input).perform()

    case .warp:
      try await Self.executeCommandViaCommandScript(
        command,
        workingDirectory: workingDirectory,
        terminal: terminal
      )
    }
  }

  /// コマンドを引数に載せず、子プロセスが先に終了しても書き込み側に SIGPIPE が届かないようにする。
  private static func commandInput(_ data: Data?) throws -> FileHandle {
    guard let data else {
      return try FileHandle(forReadingFrom: URL(fileURLWithPath: "/dev/null"))
    }
    let fm = FileManager.default
    let url = fm.temporaryDirectory.appendingPathComponent("ignitero-stdin-\(UUID().uuidString)")
    guard fm.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: 0o600])
    else { throw CocoaError(.fileWriteUnknown) }
    // 開いたハンドルからは引き続き読める。起動に失敗してもファイル名を残さない。
    defer { try? fm.removeItem(at: url) }
    return try FileHandle(forReadingFrom: url)
  }

  static func executeAppleScript(_ script: String, terminal: TerminalType) throws {
    let input = try commandInput(Data(script.utf8))
    defer { try? input.close() }
    let process = Process()
    let stderrPipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = ["-"]
    process.standardInput = input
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
      // 標準エラーにはコマンドやパスが含まれるため、詳細は呼び出し元だけに返す。
      Self.logger.error(
        "AppleScript の実行失敗 (\(terminal.rawValue, privacy: .public), status: \(process.terminationStatus))"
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
    let terminalURL = URL(fileURLWithPath: terminalPath)
    try await openCommandScript(scriptContent) { scriptPath in
      try await NSWorkspace.shared.open(
        [scriptPath],
        withApplicationAt: terminalURL,
        configuration: NSWorkspace.OpenConfiguration()
      )
    }
  }

  static func openCommandScript(_ content: String, open: (URL) async throws -> Void) async throws {
    let fm = FileManager.default
    let scriptPath = fm.temporaryDirectory.appendingPathComponent(
      "\(Self.commandScriptPrefix)\(UUID().uuidString).\(Self.commandScriptExtension)"
    )
    guard
      fm.createFile(
        atPath: scriptPath.path, contents: Data(content.utf8),
        attributes: [.posixPermissions: 0o700])
    else { throw CocoaError(.fileWriteUnknown) }
    do {
      // 成功時は端末が後から開くため、期限切れの掃除に任せる。
      try await open(scriptPath)
    } catch {
      try? fm.removeItem(at: scriptPath)
      throw error
    }
  }

  // MARK: - cmux 2.x（CLI）

  private static let cmuxBundleID = "com.cmuxterm.app"
  private static let cmuxReadyTimeout: TimeInterval = 10
  // macOS 26 の SwiftPM 並列テスト環境では短命プロセスの終了検出が数秒遅れることがある。
  private static let cmuxPingTimeout: TimeInterval = 5
  // 実測では数十ミリ秒で終わる操作だが、アプリやデーモンが応答しないときに待ち続けないよう上限を置く。
  private static let cmuxCLITimeout: TimeInterval = 10
  private static let cmuxReadyPollInterval: useconds_t = 200_000  // 200ミリ秒

  /// 準備の確認に使う ping。`open` はアプリが、`workspace create` と `terminal send` は
  /// 端末を受け持つデーモン（アプリのセッション）が受けるため、両方の応答を確かめる。
  static let cmuxPingArguments: [[String]] = [["app", "ping"], ["session", "current", "ping"]]

  /// フォルダを新しいワークスペースとして開き、そのワークスペースを選ぶ（名前はフォルダ名）。
  /// `--focus` は値（true/false）を省略できる書式なので、パスの後ろに置く。
  static func cmuxOpenDirectoryArguments(_ directory: String) -> [String] {
    ["open", directory, "--focus"]
  }

  /// コマンド用のワークスペースを作って選ぶ。作られた端末の ID を読むため JSON で受け取る。
  ///
  /// `--cwd` は渡さない。作業ディレクトリへの移動は対話シェルへ打ち込む `cd` が受け持つため、
  /// 相対パスや `~` の扱いが他の端末と変わらず、移動できなければそのエラーが端末に表示される。
  static let cmuxCreateWorkspaceArguments = ["--json", "workspace", "create", "--focus"]

  /// 端末へ標準入力の文字列を入力して Enter を押す。入力した時点で戻る。
  static func cmuxSendArguments(terminalID: String) -> [String] {
    ["terminal", terminalID, "send", "--text", "-", "--wait", "none"]
  }

  /// cmux に渡すディレクトリの絶対パスを返す。
  ///
  /// `cmux open` はファイルも開くため、ディレクトリでなければ cmux を起動する前にエラーにする。
  static func cmuxDirectoryPath(_ path: String) throws -> String {
    let expanded = NSString(string: path).expandingTildeInPath
    let directory = URL(fileURLWithPath: expanded).standardizedFileURL.path
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory) else {
      throw LaunchError.scriptExecutionFailed("Directory not found: \(directory)")
    }
    guard isDirectory.boolValue else {
      throw LaunchError.scriptExecutionFailed("Not a directory: \(directory)")
    }
    return directory
  }

  /// cmux 2.x でディレクトリを開く。事前に `ensureCmuxRunning()` を呼ぶこと。
  static func openDirectoryWithCmuxCLI(_ directory: String, cliPath: String = cmuxCLIPath) throws {
    try executeCmuxCLI(cmuxOpenDirectoryArguments(directory), cliPath: cliPath)
  }

  /// 新しいワークスペースの対話シェルへコマンドを打ち込んで実行する。事前に `ensureCmuxRunning()` を呼ぶこと。
  ///
  /// 対話シェルへ入力するので、AppleScript で入力する端末と同じく `export` や `cd` の効果がシェルに残る。
  /// シェルの起動は待たずに送る。入力は端末の入力バッファに残り、シェルが起動後に読む。
  /// cmux のプロンプト検出（`terminal wait --until prompt`）は OSC 133 のシェル統合に頼り、
  /// 統合が効かないシェルでは時間切れになるため使わない（2026-12-17 に zsh で実測）。
  /// 送信に失敗しても再送しない。作成と送信は取り消せず、再送するとコマンドが二重に実行され得るため。
  static func runCommandWithCmuxCLI(
    _ command: String,
    workingDirectory: String?,
    cliPath: String = cmuxCLIPath
  ) throws {
    let output = try executeCmuxCLI(cmuxCreateWorkspaceArguments, cliPath: cliPath)
    let terminalID = try cmuxTerminalID(fromWorkspaceCreateOutput: output)
    // コマンドを argv に載せないよう、標準入力で渡す。
    let input = shellCommand(command, workingDirectory: workingDirectory)
    try executeCmuxCLI(
      cmuxSendArguments(terminalID: terminalID),
      standardInput: Data(input.utf8),
      cliPath: cliPath
    )
  }

  private struct CmuxWorkspaceCreateReply: Decodable {
    struct Value: Decodable {
      let terminalID: String

      enum CodingKeys: String, CodingKey {
        case terminalID = "terminal_id"
      }
    }

    let value: Value
  }

  /// `workspace create --json` の出力から、作られた端末の ID（`term_…`）を取り出す。
  static func cmuxTerminalID(fromWorkspaceCreateOutput output: String) throws -> String {
    guard
      let reply = try? JSONDecoder().decode(
        CmuxWorkspaceCreateReply.self, from: Data(output.utf8)),
      reply.value.terminalID.hasPrefix("term_")
    else {
      logger.error("cmux workspace create returned no terminal id")
      throw LaunchError.scriptExecutionFailed("cmux workspace create returned no terminal id")
    }
    return reply.value.terminalID
  }

  /// cmux CLI に渡す環境変数。
  ///
  /// cmux の端末から起動したランチャー（`make dev` など）は `CMUX_*` / `ACPMUX_*` を受け継ぐ。
  /// CLI はこれらで操作の送り先（呼び出し元の端末やセッション）を決めるため取り除き、
  /// 送り先を同梱 CLI の既定（そのアプリと、アプリのセッション）にそろえる。
  static func cmuxCLIEnvironment(
    from environment: [String: String] = ProcessInfo.processInfo.environment
  ) -> [String: String] {
    environment.filter { key, _ in !key.hasPrefix("CMUX_") && !key.hasPrefix("ACPMUX_") }
  }

  /// cmux が起動していなければ起動し、アプリとデーモンが応答するまで待つ。
  /// ソケットは同梱 CLI が自分を含むアプリバンドルから求めるため、パスのハードコードは不要。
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

    // 協調スレッドプールをブロックしないよう Task.sleep を使用する。
    let deadline = Date().addingTimeInterval(cmuxReadyTimeout)
    while Date() < deadline {
      if runCmuxPing(timeout: cmuxPingTimeout) {
        return
      }
      try? await Task.sleep(nanoseconds: UInt64(cmuxReadyPollInterval) * 1000)
    }
    throw LaunchError.scriptExecutionFailed(
      "cmux did not respond within \(Int(cmuxReadyTimeout))s"
    )
  }

  /// cmux のアプリと、端末を受け持つデーモンの両方が応答するかを確かめる。
  static func runCmuxPing(
    cliPath: String = cmuxCLIPath,
    timeout: TimeInterval = cmuxPingTimeout
  ) -> Bool {
    cmuxPingArguments.allSatisfy { runCmuxCheck($0, cliPath: cliPath, timeout: timeout) }
  }

  /// 出力を捨てて cmux CLI を実行し、上限時間内に正常終了したかを返す。
  ///
  /// `Process.run()` に失敗したタスクで `waitUntilExit()` や `terminationStatus` を呼ぶと
  /// Foundation の例外でプロセスが終了するため、起動成功時だけ終了状態を確認する。
  private static func runCmuxCheck(
    _ arguments: [String],
    cliPath: String,
    timeout: TimeInterval
  ) -> Bool {
    guard FileManager.default.isExecutableFile(atPath: cliPath) else {
      return false
    }

    let operation = arguments.joined(separator: " ")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: cliPath)
    process.arguments = arguments
    process.environment = cmuxCLIEnvironment()
    do {
      try discardOutput(for: process)
    } catch {
      logger.debug(
        "cmux \(operation, privacy: .public) failed to open /dev/null: \(error.localizedDescription, privacy: .public)"
      )
      return false
    }
    defer { closeDiscardedOutputHandles(for: process) }

    do {
      try process.run()
    } catch {
      logger.debug(
        "cmux \(operation, privacy: .public) failed to launch: \(error.localizedDescription, privacy: .public)"
      )
      return false
    }

    guard waitForExit(process, timeout: timeout) else {
      logger.debug(
        "cmux \(operation, privacy: .public) timed out after \(timeout, privacy: .public)s")
      return false
    }
    return process.terminationStatus == 0
  }

  /// 子プロセスの終了を上限時間まで待つ。上限を過ぎたら終了させて false を返す。
  private static func waitForExit(_ process: Process, timeout: TimeInterval) -> Bool {
    let deadline = Date().addingTimeInterval(max(timeout, 0.01))
    while process.isRunning {
      if Date() >= deadline {
        process.terminate()
        return false
      }
      Thread.sleep(forTimeInterval: 0.02)
    }
    return true
  }

  /// cmux CLI コマンドを実行し、stdout を返す。事前に ensureCmuxRunning() を呼ぶこと。
  ///
  /// stdout・stderr・標準入力は一時ファイルで受け渡す。出力をパイプで受けると読み手が遅れたときに
  /// 子プロセスが書き込みで止まり、入力をパイプで渡すと子プロセスが先に終わったときに
  /// このプロセスへ SIGPIPE が届くため。上限時間を過ぎたら子プロセスを終了させて失敗にする。
  /// 送ったリクエストは取り消せないので、失敗しても再実行しない。
  @discardableResult
  static func executeCmuxCLI(
    _ arguments: [String],
    standardInput: Data? = nil,
    cliPath: String = cmuxCLIPath,
    timeout: TimeInterval = cmuxCLITimeout,
    openOutputHandle: (URL) throws -> FileHandle = { try FileHandle(forWritingTo: $0) }
  ) throws -> String {
    guard FileManager.default.isExecutableFile(atPath: cliPath) else {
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
    // 入力が無い操作にも空の標準入力を渡し、端末から起動したランチャーの TTY を CLI に引き継がない。
    let stdinHandle = try commandInput(standardInput)
    defer { try? stdinHandle.close() }

    // ログには操作の種類だけを残し、パス・端末 ID・入力は残さない。
    let operation = arguments.first { !$0.hasPrefix("-") } ?? "cmux"
    let process = Process()
    process.executableURL = URL(fileURLWithPath: cliPath)
    process.arguments = arguments
    process.environment = cmuxCLIEnvironment()
    process.standardInput = stdinHandle
    process.standardOutput = stdoutHandle
    process.standardError = stderrHandle
    try process.run()
    guard waitForExit(process, timeout: timeout) else {
      let message = "cmux \(operation) timed out after \(String(format: "%g", timeout))s"
      logger.error("\(message, privacy: .public)")
      throw LaunchError.scriptExecutionFailed(message)
    }
    try? stdoutHandle.synchronize()
    try? stderrHandle.synchronize()
    let stdoutData = (try? Data(contentsOf: stdoutURL)) ?? Data()
    let stderrData = (try? Data(contentsOf: stderrURL)) ?? Data()
    guard process.terminationStatus == 0 else {
      let message = cmuxErrorMessage(
        fromStandardError: String(decoding: stderrData, as: UTF8.self),
        status: process.terminationStatus
      )
      logger.error(
        "cmux \(operation, privacy: .public) failed (status: \(process.terminationStatus))"
      )
      throw LaunchError.scriptExecutionFailed(message)
    }
    return String(decoding: stdoutData, as: UTF8.self)
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// cmux CLI の stderr から、呼び出し元に返すエラーの詳細を取り出す。
  ///
  /// `--json` を付けた呼び出しは失敗を `{"code": …, "message": …}` で返すため、message と code を使う。
  static func cmuxErrorMessage(fromStandardError text: String, status: Int32) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if let object = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8)) as? [String: Any],
      let message = object["message"] as? String, !message.isEmpty
    {
      if let code = object["code"] as? String, !code.isEmpty {
        return "\(message) (\(code))"
      }
      return message
    }
    return trimmed.isEmpty ? "cmux CLI exited with status \(status)" : trimmed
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
