import Foundation
import Testing

@testable import IgniteroCore

/// 受け取った引数・標準入力・cmux の環境変数を記録する偽の cmux CLI。
///
/// 実際の cmux にはワークスペースを作らせないため、CLI の呼び出し順と渡し方だけをここで固定する。
private struct FakeCmuxCLI {
  let directory: URL

  var path: String { directory.appendingPathComponent("cmux").path }

  /// - Parameter body: 記録の後に実行するシェルスクリプト（`$dir` で記録先のディレクトリを参照できる）。
  init(body: String) throws {
    directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-fake-cmux-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let script = """
      #!/bin/sh
      dir=$(dirname "$0")
      { for arg in "$@"; do printf '%s\\037' "$arg"; done; printf '\\n'; } >> "$dir/calls.log"
      env | grep -E '^(CMUX_|ACPMUX_)' >> "$dir/env.log"
      \(body)
      """
    let url = directory.appendingPathComponent("cmux")
    try script.write(to: url, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
  }

  /// 呼び出しごとの引数の列（呼ばれた順）。
  func calls() -> [[String]] {
    guard
      let text = try? String(
        contentsOf: directory.appendingPathComponent("calls.log"), encoding: .utf8)
    else { return [] }
    return text.split(separator: "\n").map { line in
      line.split(separator: "\u{1F}", omittingEmptySubsequences: false).dropLast().map(String.init)
    }
  }

  /// `send` が標準入力から受け取った文字列。
  func sentInput() -> String? {
    try? String(contentsOf: directory.appendingPathComponent("stdin.txt"), encoding: .utf8)
  }

  /// 子プロセスに渡った `CMUX_*` / `ACPMUX_*` の環境変数。
  func leakedEnvironment() -> String {
    (try? String(contentsOf: directory.appendingPathComponent("env.log"), encoding: .utf8)) ?? ""
  }

  func remove() {
    try? FileManager.default.removeItem(at: directory)
  }
}

/// 2026-12-17 に cmux 2.0.0 の `workspace create --json` が返した出力（ID は例に置き換えた）。
private let workspaceCreateOutput = """
  {"generation":"53cc522a-b29e-4773-b92a-50eb6def5f5a","replayed":false,"revision":"265",\
  "value":{"kind":"terminal","pane_id":"pane_cb7a","screen_id":"screen_375c",\
  "tab_id":"tab_fb6b","terminal_id":"term_test123","workspace_id":"ws_test"}}
  """

/// 作成に成功し、`send` の標準入力を `stdin.txt` へ書き出す偽 CLI の本体。
private let succeedingCreateAndSendBody = """
  case "$*" in
    *"workspace create"*)
      cat <<'JSON'
  \(workspaceCreateOutput)
  JSON
      ;;
    *" send "*)
      cat > "$dir/stdin.txt"
      ;;
  esac
  exit 0
  """

// MARK: - 引数

@Suite("cmux 2.x の CLI 引数")
struct CmuxCLIArgumentTests {

  @Test("フォルダは cmux open で開き、パスは空白や日本語を含んでも 1 つの引数として渡す")
  func openDirectoryArguments() {
    #expect(
      LaunchService.cmuxOpenDirectoryArguments("/Users/test/日本語 dir")
        == ["open", "/Users/test/日本語 dir", "--focus"])
  }

  @Test("コマンド用のワークスペースは --cwd を付けずに作り、JSON で端末 ID を受け取る")
  func createWorkspaceArguments() {
    #expect(
      LaunchService.cmuxCreateWorkspaceArguments == ["--json", "workspace", "create", "--focus"])
    #expect(!LaunchService.cmuxCreateWorkspaceArguments.contains("--cwd"))
  }

  @Test("コマンドは標準入力から送り、入力したら待たずに戻る")
  func sendArguments() {
    #expect(
      LaunchService.cmuxSendArguments(terminalID: "term_abc")
        == ["terminal", "term_abc", "send", "--text", "-", "--wait", "none"])
  }

  @Test("準備の確認はアプリとデーモンの両方に ping する")
  func pingArguments() {
    #expect(LaunchService.cmuxPingArguments == [["app", "ping"], ["session", "current", "ping"]])
  }

  @Test("cmux 0.x の廃止されたコマンドを使わない")
  func doesNotUseRemovedClassicCommands() {
    let removed: Set<String> = ["new-workspace", "select-workspace", "--command", "--workspace"]
    let arguments =
      LaunchService.cmuxOpenDirectoryArguments("/tmp")
      + LaunchService.cmuxCreateWorkspaceArguments
      + LaunchService.cmuxSendArguments(terminalID: "term_abc")
      + LaunchService.cmuxPingArguments.flatMap { $0 }
    #expect(removed.isDisjoint(with: arguments))
  }
}

// MARK: - 入出力の解釈

@Suite("cmux 2.x の CLI 入出力")
struct CmuxCLIParsingTests {

  @Test("workspace create の出力から端末 ID を取り出す")
  func parsesTerminalID() throws {
    #expect(
      try LaunchService.cmuxTerminalID(fromWorkspaceCreateOutput: workspaceCreateOutput)
        == "term_test123")
  }

  @Test(
    "端末 ID を読めない出力はエラーにする",
    arguments: [
      "",
      "OK 1234",
      "{\"value\":{\"workspace_id\":\"ws_test\"}}",
      "{\"value\":{\"terminal_id\":\"ws_wrong\"}}",
      "{\"terminal_id\":\"term_test123\"}",
    ])
  func rejectsOutputWithoutTerminalID(output: String) {
    #expect(throws: LaunchError.self) {
      try LaunchService.cmuxTerminalID(fromWorkspaceCreateOutput: output)
    }
  }

  @Test("--json の失敗は message と code をエラー文にする")
  func errorMessageFromJSON() {
    let stderr = """
      {"code":"operation.failed","details":{},"message":"enter /nope: No such file or directory (os error 2)","retryable":false}

      """
    #expect(
      LaunchService.cmuxErrorMessage(fromStandardError: stderr, status: 1)
        == "enter /nope: No such file or directory (os error 2) (operation.failed)")
    #expect(
      LaunchService.cmuxErrorMessage(fromStandardError: "{\"message\":\"only message\"}", status: 1)
        == "only message")
  }

  @Test("JSON でない stderr はそのまま、空なら終了状態をエラー文にする")
  func errorMessageFromPlainText() {
    #expect(
      LaunchService.cmuxErrorMessage(
        fromStandardError: "file.open は利用できません\n", status: 1)
        == "file.open は利用できません")
    #expect(
      LaunchService.cmuxErrorMessage(fromStandardError: "{\"other\":1}", status: 1)
        == "{\"other\":1}")
    #expect(
      LaunchService.cmuxErrorMessage(fromStandardError: "  \n", status: 3)
        == "cmux CLI exited with status 3")
  }

  @Test("cmux の端末から受け継いだ送り先の環境変数を CLI に渡さない")
  func environmentDropsCmuxRoutingVariables() {
    let environment = LaunchService.cmuxCLIEnvironment(from: [
      "HOME": "/Users/test",
      "PATH": "/usr/bin:/bin",
      "CMUX_TUI_TERMINAL_ID": "term_caller",
      "CMUX_SOCKET_PATH": "/tmp/cmux.sock",
      "CMUX_BUNDLE_ID": "com.cmuxterm.app",
      "ACPMUX_HOME": "/Users/test/.acpmux",
      "MY_CMUX_SETTING": "kept",
    ])
    #expect(
      environment == [
        "HOME": "/Users/test",
        "PATH": "/usr/bin:/bin",
        "MY_CMUX_SETTING": "kept",
      ])
  }
}

// MARK: - ディレクトリの確認

@Suite("cmux に渡すディレクトリ")
struct CmuxDirectoryPathTests {

  @Test("末尾のスラッシュと .. を畳んだ絶対パスを返す")
  func standardizesExistingDirectory() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-dir-\(UUID().uuidString)")
    let child = root.appendingPathComponent("日本語 dir")
    try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let resolved = try LaunchService.cmuxDirectoryPath(child.path + "/../日本語 dir/")
    #expect(resolved == child.standardizedFileURL.path)
  }

  @Test("~ をホームディレクトリに展開する")
  func expandsTilde() throws {
    #expect(try LaunchService.cmuxDirectoryPath("~") == NSHomeDirectory())
  }

  @Test("存在しないパスと通常のファイルは cmux へ渡さない")
  func rejectsMissingPathAndRegularFile() throws {
    let file = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-file-\(UUID().uuidString)")
    try "not a directory".write(to: file, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: file) }

    // ログで見分けられるよう、存在しない場合とファイルの場合で文を分ける。
    let missing = "/tmp/ignitero-missing-\(UUID().uuidString)"
    for (path, expected) in [
      (file.path, "Not a directory: \(file.standardizedFileURL.path)"),
      (missing, "Directory not found: \(missing)"),
    ] {
      do {
        _ = try LaunchService.cmuxDirectoryPath(path)
        Issue.record("\(path) は cmux へ渡さずエラーにするべき")
      } catch LaunchError.scriptExecutionFailed(let message) {
        #expect(message == expected)
      }
    }
  }
}

// MARK: - CLI の呼び出し順

@Suite("cmux 2.x の CLI 呼び出し")
struct CmuxCLIFlowTests {

  @Test("ディレクトリは open 1 回で開き、cmux の送り先の環境変数を渡さない")
  func openDirectoryRunsOpenOnce() throws {
    let cli = try FakeCmuxCLI(body: "exit 0")
    defer { cli.remove() }

    try LaunchService.openDirectoryWithCmuxCLI("/Users/test/日本語 dir", cliPath: cli.path)

    #expect(cli.calls() == [["open", "/Users/test/日本語 dir", "--focus"]])
    #expect(cli.leakedEnvironment().isEmpty)
  }

  @Test("open の失敗は stderr の内容でエラーにする")
  func openDirectoryFailureUsesStandardError() throws {
    let cli = try FakeCmuxCLI(
      body: """
        echo 'file.open は利用できません: /nope は cmux で開けるファイルではありません。' >&2
        exit 1
        """)
    defer { cli.remove() }

    do {
      try LaunchService.openDirectoryWithCmuxCLI("/nope", cliPath: cli.path)
      Issue.record("open の失敗でエラーがスローされるべき")
    } catch LaunchError.scriptExecutionFailed(let message) {
      #expect(message == "file.open は利用できません: /nope は cmux で開けるファイルではありません。")
    }
  }

  @Test("コマンドはワークスペースを作ってから、その端末へ標準入力で送る")
  func commandCreatesWorkspaceThenSendsShellInput() throws {
    let cli = try FakeCmuxCLI(body: succeedingCreateAndSendBody)
    defer { cli.remove() }
    let command = "echo 'a'\necho b; export LAUNCH_TEST=1"
    let directory = "/tmp/O'Neil dir"

    try LaunchService.runCommandWithCmuxCLI(command, workingDirectory: directory, cliPath: cli.path)

    #expect(
      cli.calls() == [
        ["--json", "workspace", "create", "--focus"],
        ["terminal", "term_test123", "send", "--text", "-", "--wait", "none"],
      ])
    // cd に失敗したら何も実行しない入力を、対話シェルへそのまま打ち込む。
    #expect(cli.sentInput() == LaunchService.shellCommand(command, workingDirectory: directory))
    #expect(cli.leakedEnvironment().isEmpty)
  }

  @Test("作業ディレクトリが無いコマンドはそのまま送る")
  func commandWithoutWorkingDirectorySendsCommandAsIs() throws {
    let cli = try FakeCmuxCLI(body: succeedingCreateAndSendBody)
    defer { cli.remove() }

    try LaunchService.runCommandWithCmuxCLI("pnpm dev", workingDirectory: nil, cliPath: cli.path)

    #expect(cli.sentInput() == "pnpm dev")
  }

  @Test("ワークスペースを作れなければ送信しない")
  func createFailureSkipsSend() throws {
    let cli = try FakeCmuxCLI(
      body: """
        echo '{"code":"operation.failed","message":"daemon unavailable","retryable":false}' >&2
        exit 1
        """)
    defer { cli.remove() }

    do {
      try LaunchService.runCommandWithCmuxCLI(
        "rm -rf build", workingDirectory: nil, cliPath: cli.path)
      Issue.record("作成の失敗でエラーがスローされるべき")
    } catch LaunchError.scriptExecutionFailed(let message) {
      #expect(message == "daemon unavailable (operation.failed)")
    }
    #expect(cli.calls() == [["--json", "workspace", "create", "--focus"]])
    #expect(cli.sentInput() == nil)
  }

  @Test("作成の応答から端末 ID を読めなければ送信しない")
  func unreadableCreateOutputSkipsSend() throws {
    let cli = try FakeCmuxCLI(body: "echo 'OK 1234'\nexit 0")
    defer { cli.remove() }

    #expect(throws: LaunchError.self) {
      try LaunchService.runCommandWithCmuxCLI("make", workingDirectory: nil, cliPath: cli.path)
    }
    #expect(cli.calls().count == 1)
    #expect(cli.sentInput() == nil)
  }

  @Test("ping はアプリとデーモンの順に確かめ、アプリが応答しなければデーモンを確かめない")
  func pingChecksAppThenDaemon() throws {
    let healthy = try FakeCmuxCLI(body: "exit 0")
    defer { healthy.remove() }
    #expect(LaunchService.runCmuxPing(cliPath: healthy.path))
    #expect(healthy.calls() == [["app", "ping"], ["session", "current", "ping"]])

    let noDaemon = try FakeCmuxCLI(
      body: """
        [ "$1" = session ] && exit 3
        exit 0
        """)
    defer { noDaemon.remove() }
    #expect(!LaunchService.runCmuxPing(cliPath: noDaemon.path))

    let noApp = try FakeCmuxCLI(
      body: """
        [ "$1" = app ] && exit 3
        exit 0
        """)
    defer { noApp.remove() }
    #expect(!LaunchService.runCmuxPing(cliPath: noApp.path))
    #expect(noApp.calls() == [["app", "ping"]])
  }
}

// MARK: - CLI 実行の境界

@Suite("cmux CLI 実行の標準入力と上限時間")
struct CmuxCLIExecutionBoundaryTests {

  @Test("標準入力を一時ファイル経由で渡す")
  func passesStandardInput() throws {
    let cli = try FakeCmuxCLI(body: "cat\nexit 0")
    defer { cli.remove() }

    let output = try LaunchService.executeCmuxCLI(
      ["terminal", "term_x", "send", "--text", "-"],
      standardInput: Data("echo こんにちは\n".utf8),
      cliPath: cli.path)

    #expect(output == "echo こんにちは")
  }

  @Test("入力が無い操作には空の標準入力を渡し、読み込みで止まらない")
  func providesEmptyStandardInputByDefault() throws {
    let cli = try FakeCmuxCLI(body: "cat\nexit 0")
    defer { cli.remove() }

    #expect(
      try LaunchService.executeCmuxCLI(["open", "/tmp"], cliPath: cli.path, timeout: 5) == "")
  }

  @Test("応答しない CLI は上限時間で打ち切ってエラーにする")
  func timesOutHangingCLI() throws {
    let cli = try FakeCmuxCLI(body: "sleep 5\nexit 0")
    defer { cli.remove() }

    let start = Date()
    do {
      try LaunchService.executeCmuxCLI(
        ["open", "/tmp", "--focus"], cliPath: cli.path, timeout: 0.3)
      Issue.record("上限時間を過ぎたらエラーがスローされるべき")
    } catch LaunchError.scriptExecutionFailed(let message) {
      #expect(message == "cmux open timed out after 0.3s")
    }
    #expect(Date().timeIntervalSince(start) < 3)
  }
}
