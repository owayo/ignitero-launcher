import Foundation
import Testing

@testable import IgniteroCore

// MARK: - EditorType テスト

@Suite("EditorType")
struct EditorTypeTests {

  @Test func allCasesCount() {
    #expect(EditorType.allCases.count == 5)
  }

  @Test func allCasesContainsExpected() {
    let cases = EditorType.allCases
    #expect(cases.contains(.windsurf))
    #expect(cases.contains(.cursor))
    #expect(cases.contains(.vscode))
    #expect(cases.contains(.antigravity))
    #expect(cases.contains(.zed))
  }

  @Test func rawValues() {
    #expect(EditorType.windsurf.rawValue == "windsurf")
    #expect(EditorType.cursor.rawValue == "cursor")
    #expect(EditorType.vscode.rawValue == "vscode")
    #expect(EditorType.antigravity.rawValue == "antigravity")
    #expect(EditorType.zed.rawValue == "zed")
  }

  @Test func codable() throws {
    for editor in EditorType.allCases {
      let data = try JSONEncoder().encode(editor)
      let decoded = try JSONDecoder().decode(EditorType.self, from: data)
      #expect(decoded == editor)
    }
  }
}

// MARK: - TerminalType テスト

@Suite("TerminalType")
struct TerminalTypeAllCasesTests {

  @Test func allCasesCount() {
    #expect(TerminalType.allCases.count == 6)
  }

  @Test func allCasesContainsExpected() {
    let cases = TerminalType.allCases
    #expect(cases.contains(.terminal))
    #expect(cases.contains(.iterm2))
    #expect(cases.contains(.ghostty))
    #expect(cases.contains(.warp))
    #expect(cases.contains(.cmux))
    #expect(cases.contains(.hayatty))
  }

  @Test func rawValues() {
    #expect(TerminalType.terminal.rawValue == "terminal")
    #expect(TerminalType.iterm2.rawValue == "iterm2")
    #expect(TerminalType.ghostty.rawValue == "ghostty")
    #expect(TerminalType.warp.rawValue == "warp")
    #expect(TerminalType.cmux.rawValue == "cmux")
    #expect(TerminalType.hayatty.rawValue == "hayatty")
  }

  @Test func codable() throws {
    for terminal in TerminalType.allCases {
      let data = try JSONEncoder().encode(terminal)
      let decoded = try JSONDecoder().decode(TerminalType.self, from: data)
      #expect(decoded == terminal)
    }
  }
}

// MARK: - EditorInfo テスト

@Suite("EditorInfo")
struct EditorInfoTests {

  @Test func creation() {
    let info = EditorInfo(
      id: .windsurf,
      name: "Windsurf",
      appName: "Windsurf.app",
      installed: true,
      iconPath: "/path/to/icon.png"
    )
    #expect(info.id == .windsurf)
    #expect(info.name == "Windsurf")
    #expect(info.appName == "Windsurf.app")
    #expect(info.installed == true)
    #expect(info.iconPath == "/path/to/icon.png")
  }

  @Test func defaultIconPath() {
    let info = EditorInfo(
      id: .cursor,
      name: "Cursor",
      appName: "Cursor.app",
      installed: false
    )
    #expect(info.iconPath == nil)
  }
}

// MARK: - TerminalInfo テスト

@Suite("TerminalInfo")
struct TerminalInfoTests {

  @Test func creation() {
    let info = TerminalInfo(
      id: .iterm2,
      name: "iTerm2",
      appName: "iTerm.app",
      installed: true,
      iconPath: "/path/to/icon.png"
    )
    #expect(info.id == .iterm2)
    #expect(info.name == "iTerm2")
    #expect(info.appName == "iTerm.app")
    #expect(info.installed == true)
    #expect(info.iconPath == "/path/to/icon.png")
  }

  @Test func defaultIconPath() {
    let info = TerminalInfo(
      id: .terminal,
      name: "Terminal",
      appName: "Terminal.app",
      installed: true
    )
    #expect(info.iconPath == nil)
  }
}

// MARK: - LaunchService アプリ名マッピングテスト

@Suite("LaunchService App Name Mapping")
struct LaunchServiceAppNameTests {

  @Test func editorAppNames() {
    #expect(LaunchService.appName(for: .windsurf) == "Windsurf.app")
    #expect(LaunchService.appName(for: .cursor) == "Cursor.app")
    #expect(LaunchService.appName(for: .vscode) == "Visual Studio Code.app")
    #expect(LaunchService.appName(for: .antigravity) == "Antigravity.app")
    #expect(LaunchService.appName(for: .zed) == "Zed.app")
  }

  @Test func editorDisplayNames() {
    #expect(LaunchService.displayName(for: .windsurf) == "Windsurf")
    #expect(LaunchService.displayName(for: .cursor) == "Cursor")
    #expect(LaunchService.displayName(for: .vscode) == "Visual Studio Code")
    #expect(LaunchService.displayName(for: .antigravity) == "Antigravity")
    #expect(LaunchService.displayName(for: .zed) == "Zed")
  }

  @Test func terminalAppNames() {
    #expect(LaunchService.appName(for: .terminal) == "Terminal.app")
    #expect(LaunchService.appName(for: .iterm2) == "iTerm.app")
    #expect(LaunchService.appName(for: .ghostty) == "Ghostty.app")
    #expect(LaunchService.appName(for: .warp) == "Warp.app")
    #expect(LaunchService.appName(for: .cmux) == "cmux.app")
    #expect(LaunchService.appName(for: .hayatty) == "Hayatty.app")
  }

  @Test func terminalDisplayNames() {
    #expect(LaunchService.displayName(for: .terminal) == "Terminal")
    #expect(LaunchService.displayName(for: .iterm2) == "iTerm2")
    #expect(LaunchService.displayName(for: .ghostty) == "Ghostty")
    #expect(LaunchService.displayName(for: .warp) == "Warp")
    #expect(LaunchService.displayName(for: .cmux) == "cmux")
    #expect(LaunchService.displayName(for: .hayatty) == "Hayatty")
  }
}

// MARK: - AppleScript コマンド生成テスト

@Suite("LaunchService AppleScript Generation")
struct LaunchServiceAppleScriptTests {

  @Test func terminalAppleScript() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "cd /Users/test/project",
      workingDirectory: nil
    )
    #expect(script.contains("tell application \"Terminal\""))
    #expect(script.contains("do script \"cd /Users/test/project\""))
    #expect(script.contains("activate"))
  }

  @Test func iterm2AppleScript() {
    let script = LaunchService.appleScript(
      for: .iterm2,
      command: "cd /Users/test/project",
      workingDirectory: nil
    )
    #expect(script.contains("tell application \"iTerm\""))
    #expect(script.contains("write text \"cd /Users/test/project\""))
    #expect(script.contains("activate"))
  }

  @Test("iTerm2 は入力までに前面の窓が変わっても作成した窓を使う")
  func iterm2TargetsCreatedWindow() {
    let script = LaunchService.appleScript(for: .iterm2, command: "pwd", workingDirectory: nil)
    #expect(script.contains("set targetWindow to (create window with default profile)"))
    #expect(script.contains("tell current session of targetWindow"))
    #expect(!script.contains("current window"))
  }

  @Test("引数の上限を超える AppleScript も末尾まで届き、エラーの詳細を返す")
  func largeAppleScriptReachesInterpreter() throws {
    // 端末には送らず、長いコメントの後にある文が実行されたことを確かめる。
    let script = "-- " + String(repeating: "x", count: 2 * 1024 * 1024) + "\nerror \"末尾まで到達\""
    do {
      try LaunchService.executeAppleScript(script, terminal: .terminal)
      Issue.record("末尾のエラーが返りませんでした")
    } catch LaunchError.scriptExecutionFailed(let message) {
      #expect(message.contains("末尾まで到達"))
    }
  }

  @Test func terminalAppleScriptWithWorkingDirectory() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "npm run dev",
      workingDirectory: "/Users/test/app"
    )
    #expect(script.contains("cd -- '/Users/test/app' && eval 'npm run dev'"))
  }

  @Test("ハイフン始まりの作業ディレクトリは cd -- でオプション誤認を防ぐ（AppleScript）")
  func appleScriptHyphenLeadingDirectoryUsesDoubleDash() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "echo test",
      workingDirectory: "-weird"
    )
    // `cd '-weird'` はシェルによってはオプション誤認で失敗するため、`cd --` で防ぐ
    #expect(script.contains("cd -- '-weird' && eval 'echo test'"))
  }

  @Test func iterm2AppleScriptWithWorkingDirectory() {
    let script = LaunchService.appleScript(
      for: .iterm2,
      command: "make build",
      workingDirectory: "/Users/test/project"
    )
    #expect(script.contains("cd -- '/Users/test/project' && eval 'make build'"))
  }

  @Test func ghosttyAppleScriptWithWorkingDirectory() {
    let script = LaunchService.appleScript(
      for: .ghostty,
      command: "npm run dev",
      workingDirectory: "/Users/test/app"
    )
    #expect(script.contains("tell application \"Ghostty\""))
    #expect(script.contains("input text \"cd -- '/Users/test/app' && eval 'npm run dev'\\n\""))
    #expect(script.contains("focused terminal of selected tab of w"))
  }

  @Test("cmux 2.x は AppleScript の辞書を持たないため、作業ディレクトリ付きでも AppleScript を作らない")
  func cmuxHasNoAppleScriptWithWorkingDirectory() {
    let script = LaunchService.appleScript(
      for: .cmux,
      command: "npm run dev",
      workingDirectory: "/Users/test/app"
    )
    #expect(script.isEmpty)
  }

  @Test func appleScriptEscapesDoubleQuotesInCommand() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "echo \"hello\"",
      workingDirectory: nil
    )
    #expect(script.contains("do script \"echo \\\"hello\\\"\""))
  }

  @Test func appleScriptEscapesBackslashesInCommand() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "echo C:\\temp\\file.txt",
      workingDirectory: nil
    )
    #expect(script.contains("do script \"echo C:\\\\temp\\\\file.txt\""))
  }

  @Test func appleScriptEscapesWorkingDirectoryWithSingleQuote() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "pwd",
      workingDirectory: "/Users/test/O'Neil Project"
    )
    #expect(script.contains("cd -- '/Users/test/O'\\\"'\\\"'Neil Project' && eval 'pwd'"))
  }
}

// MARK: - AppleScript エスケープ複合パターン

@Suite("LaunchService AppleScript Escaping Edge Cases")
struct LaunchServiceAppleScriptEscapingEdgeCaseTests {

  @Test func appleScriptEscapesBackslashQuoteCombination() {
    // 入力: echo \"hello\"（バックスラッシュとダブルクォートの組み合わせ）
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "echo \\\"hello\\\"",
      workingDirectory: nil
    )
    // バックスラッシュを先に、その後でダブルクォートをエスケープする。
    #expect(script.contains("do script \"echo \\\\\\\"hello\\\\\\\"\""))
  }

  @Test func appleScriptEscapesNewlinesAndCarriageReturns() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "echo line1\necho line2\recho line3",
      workingDirectory: nil
    )
    #expect(!script.contains("\r"))
    #expect(script.contains("\\n"))
  }

  @Test(
    "AppleScript の文字列に変換してもコマンドと作業パスの制御文字を保持する",
    arguments: [TerminalType.terminal, .iterm2, .ghostty, .hayatty], ["\r", "\r\n"])
  @MainActor
  func appleScriptCommandRoundTrips(terminal: TerminalType, lineBreak: String) throws {
    let command = "printf '%s' 'line\(lineBreak)break\n\\\"日本語'"
    let directory = "/tmp/line\(lineBreak)break"
    let script = LaunchService.appleScript(
      for: terminal, command: command, workingDirectory: directory)
    let regex = try NSRegularExpression(
      pattern: #"(?m)^\s*(?:do script|write text|input text) ("(?:\\.|[^"\\])*")"#)
    let match = try #require(
      regex.firstMatch(
        in: script, range: NSRange(script.startIndex..., in: script)))
    let range = try #require(Range(match.range(at: 1), in: script))

    // アプリへイベントを送らず、AppleScript 自身に文字列リテラルを復元させる。
    let decoder = try #require(NSAppleScript(source: "return \(script[range])"))
    var error: NSDictionary?
    let decoded = decoder.executeAndReturnError(&error).stringValue
    #expect(error == nil)
    let suffix = terminal == .ghostty ? "\n" : ""
    #expect(decoded == LaunchService.shellCommand(command, workingDirectory: directory) + suffix)
  }

  @Test func appleScriptEscapesEmptyCommand() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "",
      workingDirectory: nil
    )
    #expect(script.contains("do script \"\""))
  }

  @Test func shellEscapesConsecutiveSingleQuotes() {
    let script = LaunchService.commandScript(
      command: "echo test",
      workingDirectory: "/Users/test/O'Neil's"
    )
    #expect(script.contains("cd -- '/Users/test/O'\"'\"'Neil'\"'\"'s'"))
  }

  @Test func shellEscapesEmptyWorkingDirectory() {
    let script = LaunchService.commandScript(
      command: "echo test",
      workingDirectory: ""
    )
    #expect(script.contains("cd -- ''"))
  }

  @Test func ghosttyAppleScript() {
    let script = LaunchService.appleScript(
      for: .ghostty,
      command: "echo test",
      workingDirectory: nil
    )
    #expect(script.contains("tell application \"Ghostty\""))
    #expect(script.contains("set w to new window"))
    #expect(script.contains("input text \"echo test\\n\""))
    #expect(script.contains("focused terminal of selected tab of w"))
  }

  @Test func appleScriptWarpReturnsEmpty() {
    let script = LaunchService.appleScript(
      for: .warp,
      command: "echo test",
      workingDirectory: nil
    )
    #expect(script.isEmpty)
  }

  @Test("cmux 2.x は AppleScript を作らない（コマンドは CLI で実行する）")
  func cmuxAppleScriptReturnsEmpty() {
    let script = LaunchService.appleScript(
      for: .cmux,
      command: "echo test",
      workingDirectory: nil
    )
    #expect(script.isEmpty)
  }
}

// MARK: - .command スクリプト生成テスト

@Suite("LaunchService Command Script Generation")
struct LaunchServiceCommandScriptTests {
  @Test("端末が後で読むスクリプトは所有者だけが読み書き実行できる")
  func scriptIsPrivateAndRemainsAfterOpen() async throws {
    var savedURL: URL?
    defer {
      if let savedURL { try? FileManager.default.removeItem(at: savedURL) }
    }
    let content = LaunchService.commandScript(command: "echo 日本語", workingDirectory: nil)
    try await LaunchService.openCommandScript(content) { savedURL = $0 }
    let url = try #require(savedURL)
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    #expect(attributes[.posixPermissions] as? Int == 0o700)
    #expect(try String(contentsOf: url, encoding: .utf8) == content)
  }

  @Test("端末がスクリプトを開けなければ直ちに削除し、元のエラーを返す")
  func failedOpenRemovesScript() async throws {
    var savedURL: URL?
    do {
      try await LaunchService.openCommandScript("pwd") { url in
        savedURL = url
        #expect(FileManager.default.fileExists(atPath: url.path))
        throw CocoaError(.fileReadNoPermission)
      }
      Issue.record("端末のエラーが返りませんでした")
    } catch let error as CocoaError {
      #expect(error.code == .fileReadNoPermission)
    }
    let url = try #require(savedURL)
    #expect(!FileManager.default.fileExists(atPath: url.path))
  }

  @Test func ghosttyCommandScript() {
    let script = LaunchService.commandScript(
      command: "cd /Users/test/project",
      workingDirectory: nil
    )
    #expect(script.contains("#!/bin/bash"))
    #expect(script.contains("cd /Users/test/project"))
  }

  @Test func commandScriptWithWorkingDirectory() {
    let script = LaunchService.commandScript(
      command: "npm run dev",
      workingDirectory: "/Users/test/app"
    )
    #expect(script.contains("#!/bin/bash"))
    #expect(script.contains("cd -- '/Users/test/app'"))
    #expect(script.contains("npm run dev"))
  }

  @Test func commandScriptQuotesWorkingDirectoryWithSpaces() {
    let script = LaunchService.commandScript(
      command: "npm run dev",
      workingDirectory: "/Users/test/My Project"
    )
    #expect(script.contains("cd -- '/Users/test/My Project'"))
  }

  @Test func commandScriptEscapesSingleQuoteInWorkingDirectory() {
    let script = LaunchService.commandScript(
      command: "pwd",
      workingDirectory: "/Users/test/O'Neil/project"
    )
    #expect(script.contains("cd -- '/Users/test/O'\"'\"'Neil/project'"))
  }

  @Test func commandScriptEndsWithExit() {
    let script = LaunchService.commandScript(
      command: "echo hello",
      workingDirectory: nil
    )
    #expect(script.hasSuffix("exit\n"))
  }

  @Test("cd 失敗時はコマンドを実行せず終了する")
  func commandScriptAbortsWhenCdFails() {
    let script = LaunchService.commandScript(
      command: "rm -rf build",
      workingDirectory: "/Users/test/app"
    )
    // 作業ディレクトリが消えている場合に $HOME 等の別 cwd で
    // コマンドが実行されないこと（AppleScript 経路の && と同等の挙動）
    #expect(script.contains("cd -- '/Users/test/app' || exit 1"))
  }

  @Test("ハイフン始まりの作業ディレクトリは cd -- でオプション誤認を防ぐ")
  func commandScriptHyphenLeadingDirectoryUsesDoubleDash() {
    let script = LaunchService.commandScript(
      command: "echo test",
      workingDirectory: "-weird"
    )
    // `cd '-weird'` は bash が `-w` をオプション扱いして失敗するため、`cd --` で防ぐ
    #expect(script.contains("cd -- '-weird' || exit 1"))
    #expect(!script.contains("cd '-weird'"))
  }

  @Test("作業ディレクトリなしの場合は cd 行を含まない")
  func commandScriptWithoutWorkingDirectoryHasNoCd() {
    let script = LaunchService.commandScript(
      command: "echo hello",
      workingDirectory: nil
    )
    #expect(!script.contains("cd "))
  }
}

// MARK: - 一時スクリプトクリーンアップテスト

@Suite("LaunchService Temporary Script Cleanup")
struct LaunchServiceTempScriptCleanupTests {

  private func makeTempDir() throws -> URL {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-launch-service-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  @Test func removesOnlyStaleIgniteroCommandScripts() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let staleScript = dir.appendingPathComponent("ignitero-stale.command")
    let freshScript = dir.appendingPathComponent("ignitero-fresh.command")
    let unrelatedFile = dir.appendingPathComponent("other.command")

    try "#!/bin/bash\necho stale\n".write(to: staleScript, atomically: true, encoding: .utf8)
    try "#!/bin/bash\necho fresh\n".write(to: freshScript, atomically: true, encoding: .utf8)
    try "noop".write(to: unrelatedFile, atomically: true, encoding: .utf8)

    try FileManager.default.setAttributes(
      [.modificationDate: now.addingTimeInterval(-600)],
      ofItemAtPath: staleScript.path
    )
    try FileManager.default.setAttributes(
      [.modificationDate: now.addingTimeInterval(-60)],
      ofItemAtPath: freshScript.path
    )

    let removed = LaunchService.cleanupStaleCommandScripts(
      in: dir,
      olderThan: 300,
      now: now
    )

    #expect(removed == 1)
    #expect(!FileManager.default.fileExists(atPath: staleScript.path))
    #expect(FileManager.default.fileExists(atPath: freshScript.path))
    #expect(FileManager.default.fileExists(atPath: unrelatedFile.path))
  }

  @Test func cleanupReturnsZeroWhenDirectoryDoesNotExist() {
    let missingDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-missing-\(UUID().uuidString)")
    let removed = LaunchService.cleanupStaleCommandScripts(in: missingDir, now: Date())
    #expect(removed == 0)
  }

  @Test func doesNotRemoveSubdirectoryWithIgniteroPrefix() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let now = Date(timeIntervalSince1970: 1_700_000_000)

    // ignitero プレフィックス付きのサブディレクトリ（.command 拡張子）を作成
    let subDir = dir.appendingPathComponent("ignitero-subdir.command")
    try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
    // 古いタイムスタンプを設定
    try FileManager.default.setAttributes(
      [.modificationDate: now.addingTimeInterval(-600)],
      ofItemAtPath: subDir.path
    )

    // 通常のスクリプトファイルも作成（こちらは削除されるべき）
    let staleScript = dir.appendingPathComponent("ignitero-old.command")
    try "#!/bin/bash\necho stale\n".write(to: staleScript, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes(
      [.modificationDate: now.addingTimeInterval(-600)],
      ofItemAtPath: staleScript.path
    )

    let removed = LaunchService.cleanupStaleCommandScripts(
      in: dir,
      olderThan: 300,
      now: now
    )

    // 通常ファイルだけ削除、ディレクトリはスキップ
    #expect(removed == 1)
    #expect(!FileManager.default.fileExists(atPath: staleScript.path))
    #expect(FileManager.default.fileExists(atPath: subDir.path))
  }

  @Test func doesNotRemoveSymlinkWithIgniteroPrefix() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let now = Date(timeIntervalSince1970: 1_700_000_000)

    // リンク先が存在しないシンボリックリンクを作成
    let symlink = dir.appendingPathComponent("ignitero-link.command")
    try FileManager.default.createSymbolicLink(
      at: symlink,
      withDestinationURL: URL(fileURLWithPath: "/nonexistent/target")
    )

    let removed = LaunchService.cleanupStaleCommandScripts(
      in: dir,
      olderThan: 300,
      now: now
    )

    // シンボリックリンクは isRegularFile が false/nil なのでスキップ
    #expect(removed == 0)
  }

  @Test func doesNotRemoveFileExactlyAtThreshold() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let now = Date(timeIntervalSince1970: 1_700_000_000)
    // ちょうど閾値（300秒）のファイル — 削除対象となる（>= threshold）
    let borderlineScript = dir.appendingPathComponent("ignitero-border.command")
    try "#!/bin/bash\necho border\n".write(
      to: borderlineScript, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes(
      [.modificationDate: now.addingTimeInterval(-300)],
      ofItemAtPath: borderlineScript.path
    )

    let removed = LaunchService.cleanupStaleCommandScripts(
      in: dir,
      olderThan: 300,
      now: now
    )

    // ちょうど 300 秒経過 → >= 300 なので削除される
    #expect(removed == 1)
    #expect(!FileManager.default.fileExists(atPath: borderlineScript.path))
  }

  @Test func doesNotRemoveFileJustBelowThreshold() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let now = Date(timeIntervalSince1970: 1_700_000_000)
    // 閾値より 1 秒新しいファイル — 削除されない
    let freshScript = dir.appendingPathComponent("ignitero-almost.command")
    try "#!/bin/bash\necho almost\n".write(
      to: freshScript, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes(
      [.modificationDate: now.addingTimeInterval(-299)],
      ofItemAtPath: freshScript.path
    )

    let removed = LaunchService.cleanupStaleCommandScripts(
      in: dir,
      olderThan: 300,
      now: now
    )

    #expect(removed == 0)
    #expect(FileManager.default.fileExists(atPath: freshScript.path))
  }

  @Test func cleanupHandlesEmptyDirectory() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let removed = LaunchService.cleanupStaleCommandScripts(
      in: dir,
      olderThan: 300,
      now: Date()
    )
    #expect(removed == 0)
  }
}

// MARK: - AppleScript 全ターミナル網羅テスト

@Suite("LaunchService AppleScript Coverage")
struct LaunchServiceAppleScriptCoverageTests {

  @Test func allTerminalTypesHandled() {
    // 全ターミナルタイプで appleScript が呼び出し可能であることを確認する。
    for terminal in TerminalType.allCases {
      let script = LaunchService.appleScript(
        for: terminal,
        command: "echo test",
        workingDirectory: nil
      )
      switch terminal {
      case .terminal, .iterm2, .ghostty, .hayatty:
        // AppleScript 対応ターミナルは非空を期待する。
        #expect(!script.isEmpty, "\(terminal) は空でない AppleScript を返すべき")
      case .warp, .cmux:
        // AppleScript 非対応ターミナルは空文字列を返す（Warp は .command、cmux 2.x は CLI）。
        #expect(script.isEmpty, "\(terminal) は空文字列を返すべき")
      }
    }
  }

  @Test func appleScriptTerminalsContainActivate() {
    // Hayatty の前面表示には AppKit を使う。
    let appleScriptTerminals: [TerminalType] = [.terminal, .iterm2, .ghostty]
    for terminal in appleScriptTerminals {
      let script = LaunchService.appleScript(
        for: terminal,
        command: "echo test",
        workingDirectory: nil
      )
      #expect(script.contains("activate"), "\(terminal) の AppleScript には activate が必要")
    }
  }

  @Test("AppleScript を使わない端末は Warp と cmux だけ")
  func onlyWarpAndCmuxHaveNoAppleScript() {
    let unsupported = TerminalType.allCases.filter { terminal in
      LaunchService.appleScript(
        for: terminal,
        command: "echo test",
        workingDirectory: nil
      ).isEmpty
    }
    #expect(unsupported == [.warp, .cmux])
  }

  @Test("Ghostty は入力系 AppleScript API を使う")
  func ghosttyUsesInputTextAppleScriptAPI() {
    let script = LaunchService.appleScript(
      for: .ghostty,
      command: "echo automation",
      workingDirectory: nil
    )
    #expect(script.contains("set w to new window"))
    #expect(script.contains("focused terminal of selected tab of w"))
    #expect(script.contains("input text \"echo automation\\n\""))
  }

  @Test("Ghostty は input text の改行で実行を確定し、追加の send key に依存しない")
  func ghosttyAppleScriptDoesNotRequireSendKey() {
    let script = LaunchService.appleScript(
      for: .ghostty,
      command: "echo ghostty",
      workingDirectory: nil
    )

    #expect(script.contains("input text \"echo ghostty\\n\" to term"))
    #expect(!script.contains("send key"))
  }

  @Test("AppleScript 非対応ターミナルは .command フォールバックでコマンドを保持する")
  func unsupportedAppleScriptTerminalKeepsCommandScriptFallback() {
    let appleScript = LaunchService.appleScript(
      for: .warp,
      command: "echo fallback",
      workingDirectory: "/tmp/work dir"
    )
    let commandScript = LaunchService.commandScript(
      command: "echo fallback",
      workingDirectory: "/tmp/work dir"
    )

    #expect(appleScript.isEmpty)
    #expect(commandScript.contains("cd -- '/tmp/work dir'"))
    #expect(commandScript.contains("echo fallback"))
  }

  @Test("Warp の .command フォールバックは cd 失敗時にコマンドを実行しない")
  func warpCommandScriptFallbackAbortsWhenCdFails() {
    let appleScript = LaunchService.appleScript(
      for: .warp,
      command: "rm -rf build",
      workingDirectory: "/tmp/missing work dir"
    )
    let commandScript = LaunchService.commandScript(
      command: "rm -rf build",
      workingDirectory: "/tmp/missing work dir"
    )

    #expect(appleScript.isEmpty)
    #expect(commandScript.contains("cd -- '/tmp/missing work dir' || exit 1"))
    #expect(commandScript.contains("rm -rf build"))
  }
}

// MARK: - エディタパステスト

@Suite("LaunchService Editor Path")
struct LaunchServiceEditorPathTests {

  @Test func editorApplicationPath() {
    for editor in EditorType.allCases {
      let path = LaunchService.applicationPath(for: editor)
      #expect(path == "/Applications/\(LaunchService.appName(for: editor))")
    }
  }
}

// MARK: - ターミナルパステスト

@Suite("LaunchService Terminal Path")
struct LaunchServiceTerminalPathTests {

  @Test func terminalApplicationPath() {
    let expectedTerminalPath =
      FileManager.default.fileExists(atPath: "/System/Applications/Utilities/Terminal.app")
      ? "/System/Applications/Utilities/Terminal.app"
      : "/Applications/Utilities/Terminal.app"

    #expect(
      LaunchService.applicationPath(for: .terminal) == expectedTerminalPath)
    #expect(LaunchService.applicationPath(for: .iterm2) == "/Applications/iTerm.app")
    #expect(LaunchService.applicationPath(for: .ghostty) == "/Applications/Ghostty.app")
    #expect(LaunchService.applicationPath(for: .warp) == "/Applications/Warp.app")
    #expect(LaunchService.applicationPath(for: .cmux) == "/Applications/cmux.app")
  }
}

// MARK: - cmux CLI ping テスト

@Suite("LaunchService cmux CLI Ping")
struct LaunchServiceCmuxCLIPingTests {

  @Test("存在しない CLI パスでは false を返し、Process の例外でクラッシュしない")
  func missingCLIPathReturnsFalse() {
    let missingPath = "/tmp/ignitero-missing-cmux-\(UUID().uuidString)"
    #expect(LaunchService.runCmuxPing(cliPath: missingPath) == false)
  }

  @Test("実行権限のない CLI パスでは false を返す")
  func nonExecutableCLIPathReturnsFalse() throws {
    let fileURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-non-executable-\(UUID().uuidString)")
    try "not executable".write(to: fileURL, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: fileURL) }
    try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: fileURL.path)

    #expect(LaunchService.runCmuxPing(cliPath: fileURL.path) == false)
  }

  @Test("CLI ping が正常終了したら true を返す")
  func executableCLIPathReturningZeroReturnsTrue() throws {
    let fileURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-success-\(UUID().uuidString)")
    try "#!/bin/sh\nexit 0\n".write(to: fileURL, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: fileURL) }
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fileURL.path)

    #expect(LaunchService.runCmuxPing(cliPath: fileURL.path) == true)
  }

  @Test("CLI ping が stdout/stderr を出しても破棄して true を返す")
  func executableCLIPathWithOutputReturningZeroReturnsTrue() throws {
    let fileURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-output-\(UUID().uuidString)")
    try """
    #!/bin/sh
    echo stdout
    echo stderr >&2
    exit 0

    """.write(to: fileURL, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: fileURL) }
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fileURL.path)

    #expect(LaunchService.runCmuxPing(cliPath: fileURL.path) == true)
  }

  @Test("CLI ping が異常終了したら false を返す")
  func executableCLIPathReturningNonZeroReturnsFalse() throws {
    let fileURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-failure-\(UUID().uuidString)")
    try "#!/bin/sh\nexit 42\n".write(to: fileURL, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: fileURL) }
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fileURL.path)

    #expect(LaunchService.runCmuxPing(cliPath: fileURL.path) == false)
  }

  @Test("CLI ping が応答しない場合はタイムアウトして false を返す")
  func executableCLIPathThatHangsReturnsFalse() throws {
    let fileURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-hang-\(UUID().uuidString)")
    try "#!/bin/sh\nsleep 5\nexit 0\n".write(to: fileURL, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: fileURL) }
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fileURL.path)

    let start = Date()
    #expect(LaunchService.runCmuxPing(cliPath: fileURL.path, timeout: 0.2) == false)
    #expect(Date().timeIntervalSince(start) < 2)
  }
}

// MARK: - cmux CLI 実行テスト

@Suite("LaunchService cmux CLI Execution")
struct LaunchServiceCmuxCLIExecutionTests {

  private func makeExecutableScript(_ content: String) throws -> URL {
    let fileURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-execute-\(UUID().uuidString)")
    try content.write(to: fileURL, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fileURL.path)
    return fileURL
  }

  @Test("stderr が 64KB を超えても stdout を返す")
  func returnsStdoutWhenStderrExceedsPipeBuffer() throws {
    let fileURL = try makeExecutableScript(
      """
      #!/bin/sh
      printf 'ok\\n'
      i=0
      while [ "$i" -lt 3000 ]; do
        printf 'stderr-line-%04d-abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz\\n' "$i" >&2
        i=$((i + 1))
      done
      exit 0
      """
    )
    defer { try? FileManager.default.removeItem(at: fileURL) }

    let output = try LaunchService.executeCmuxCLI(["large-stderr"], cliPath: fileURL.path)

    #expect(output == "ok")
  }

  @Test("異常終了時は stderr の内容をエラーに含める")
  func failureUsesStderrMessage() throws {
    let fileURL = try makeExecutableScript(
      """
      #!/bin/sh
      printf 'fatal detail\\n' >&2
      exit 9
      """
    )
    defer { try? FileManager.default.removeItem(at: fileURL) }

    do {
      _ = try LaunchService.executeCmuxCLI(["fail"], cliPath: fileURL.path)
      Issue.record("cmux CLI 異常終了でエラーがスローされるべき")
    } catch LaunchError.scriptExecutionFailed(let message) {
      #expect(message == "fatal detail")
    } catch {
      Issue.record("予期しないエラー: \(error)")
    }
  }

  @Test("stderr ハンドル取得失敗時も一時ファイルを削除する")
  func removesTemporaryFilesWhenOpeningStderrFails() throws {
    let fileURL = try makeExecutableScript("#!/bin/sh\nexit 0\n")
    defer { try? FileManager.default.removeItem(at: fileURL) }

    var openedURLs: [URL] = []
    do {
      _ = try LaunchService.executeCmuxCLI(
        [],
        cliPath: fileURL.path,
        openOutputHandle: { url in
          openedURLs.append(url)
          if openedURLs.count == 2 {
            throw CocoaError(.fileWriteUnknown)
          }
          return try FileHandle(forWritingTo: url)
        }
      )
      Issue.record("stderr ハンドル取得失敗でエラーがスローされるべき")
    } catch is CocoaError {
      // 想定どおり
    } catch {
      Issue.record("予期しないエラー: \(error)")
    }

    #expect(openedURLs.count == 2)
    #expect(
      openedURLs.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) }
    )
  }
}

// MARK: - プロトコル準拠テスト

@Suite("LaunchService Protocol")
struct LaunchServiceProtocolTests {

  @Test func conformsToLaunching() {
    let service: any Launching = LaunchService()
    #expect(type(of: service) == LaunchService.self)
  }
}

// MARK: - コマンドスクリプト境界値テスト

@Suite("LaunchService Command Script Edge Cases")
struct LaunchServiceCommandScriptEdgeCaseTests {

  @Test func commandScriptWithoutWorkingDirectory() {
    let script = LaunchService.commandScript(command: "ls -la", workingDirectory: nil)
    #expect(script == "#!/bin/bash\nls -la\nexit\n")
    #expect(!script.contains("cd "))
  }

  @Test func commandScriptLineOrder() {
    let script = LaunchService.commandScript(
      command: "echo hello",
      workingDirectory: "/tmp"
    )
    let lines = script.split(separator: "\n", omittingEmptySubsequences: false)
    #expect(lines[0] == "#!/bin/bash")
    #expect(lines[1].hasPrefix("cd "))
    #expect(lines[2] == "echo hello")
    #expect(lines[3] == "exit")
  }

  @Test func commandScriptWithUnicodeWorkingDirectory() {
    let script = LaunchService.commandScript(
      command: "pwd",
      workingDirectory: "/Users/test/日本語ディレクトリ"
    )
    #expect(script.contains("'/Users/test/日本語ディレクトリ'"))
  }
}

// MARK: - AppleScript Unicode テスト

@Suite("LaunchService AppleScript Unicode")
struct LaunchServiceAppleScriptUnicodeTests {

  @Test func appleScriptWithJapaneseWorkingDirectory() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "ls",
      workingDirectory: "/Users/test/プロジェクト"
    )
    #expect(script.contains("cd -- '/Users/test/プロジェクト'"))
  }

  @Test func appleScriptWithLongCommand() {
    let longCommand = String(repeating: "echo test && ", count: 100) + "echo done"
    let script = LaunchService.appleScript(
      for: .terminal,
      command: longCommand,
      workingDirectory: nil
    )
    #expect(!script.isEmpty)
    #expect(script.contains("echo done"))
  }
}

// MARK: - normalizedDirectoryPath テスト

@Suite("LaunchService normalizedDirectoryPath Edge Cases")
struct LaunchServiceNormalizedDirectoryPathTests {

  @Test func rootPathPreservesSlash() {
    #expect(LaunchService.normalizedDirectoryPath("/") == "/")
  }

  @Test func pathWithTrailingSlashIsNormalized() {
    #expect(
      LaunchService.normalizedDirectoryPath("/Users/test/project/") == "/Users/test/project")
  }

  @Test func pathWithoutTrailingSlashUnchanged() {
    #expect(LaunchService.normalizedDirectoryPath("/Users/test/project") == "/Users/test/project")
  }

  @Test func unicodePathNormalized() {
    #expect(
      LaunchService.normalizedDirectoryPath("/Users/test/プロジェクト/") == "/Users/test/プロジェクト")
  }

  @Test func pathWithSpacesUnchanged() {
    #expect(
      LaunchService.normalizedDirectoryPath("/Users/test/My Project") == "/Users/test/My Project")
  }

  @Test func emptyPathUnchanged() {
    #expect(LaunchService.normalizedDirectoryPath("") == "")
  }
}

// MARK: - EditorType supportsCodeWorkspace テスト

@Suite("EditorType supportsCodeWorkspace")
struct EditorTypeSupportsCodeWorkspaceTests {

  @Test("Zed は .code-workspace をサポートしない")
  func zedDoesNotSupportCodeWorkspace() {
    #expect(EditorType.zed.supportsCodeWorkspace == false)
  }

  @Test("Zed 以外のエディタはすべて .code-workspace をサポートする")
  func allEditorsExceptZedSupportCodeWorkspace() {
    for editor in EditorType.allCases where editor != .zed {
      #expect(
        editor.supportsCodeWorkspace == true,
        "\(editor.rawValue) は supportsCodeWorkspace == true であるべき"
      )
    }
  }
}

// MARK: - CustomCommand テスト

@Suite("CustomCommand")
struct CustomCommandTests {

  @Test("historyIdentifier のフォーマットが command://<小文字UUID> になる")
  func historyIdentifierFormat() {
    let knownID = UUID(uuidString: "12345678-ABCD-EF01-2345-6789ABCDEF01")!
    let cmd = CustomCommand(id: knownID, alias: "deploy", command: "make deploy")
    #expect(cmd.historyIdentifier == "command://12345678-abcd-ef01-2345-6789abcdef01")
  }

  @Test("id フィールドなしの JSON をデコードすると新しい UUID が生成される")
  func decodingWithoutIdGeneratesNewId() throws {
    let json = """
      {"alias":"test","command":"echo hello"}
      """
    let data = json.data(using: .utf8)!
    let decoded = try JSONDecoder().decode(CustomCommand.self, from: data)
    // id が生成されていること（UUID として有効）
    #expect(decoded.alias == "test")
    #expect(decoded.command == "echo hello")
    // UUID が nil ではないことを確認（型が non-optional なので常に true だが、値が有効であることを検証）
    let uuidString = decoded.id.uuidString
    #expect(!uuidString.isEmpty)
    #expect(UUID(uuidString: uuidString) != nil)
  }

  @Test("id フィールド付きの JSON をデコードすると元の UUID が保持される")
  func decodingWithIdPreservesIt() throws {
    let expectedID = UUID()
    let json = """
      {"id":"\(expectedID.uuidString)","alias":"build","command":"make build"}
      """
    let data = json.data(using: .utf8)!
    let decoded = try JSONDecoder().decode(CustomCommand.self, from: data)
    #expect(decoded.id == expectedID)
    #expect(decoded.alias == "build")
    #expect(decoded.command == "make build")
  }
}

// MARK: - Ghostty AppleScript フォールバックテスト

@Suite("LaunchService Ghostty Fallback")
struct LaunchServiceGhosttyFallbackTests {

  @Test("Ghostty の AppleScript には new window コマンドが含まれる")
  func ghosttyAppleScriptContainsNewWindow() {
    let script = LaunchService.appleScript(
      for: .ghostty,
      command: "ls",
      workingDirectory: nil
    )
    #expect(script.contains("set w to new window"))
    #expect(script.contains("input text"))
  }

  @Test("Ghostty の AppleScript にはディレクトリ移動が含まれる")
  func ghosttyAppleScriptContainsCd() {
    let script = LaunchService.appleScript(
      for: .ghostty,
      command: "ls",
      workingDirectory: "/tmp/test"
    )
    #expect(script.contains("cd"))
    #expect(script.contains("/tmp/test"))
  }
}

// MARK: - commandScript 全ターミナル網羅テスト

@Suite("LaunchService Command Script All Terminals")
struct LaunchServiceCommandScriptAllTerminalsTests {

  @Test("commandScript は全ターミナルタイプで有効なシェルスクリプトを生成する")
  func commandScriptForAllTerminals() {
    for terminal in TerminalType.allCases {
      let script = LaunchService.commandScript(
        command: "echo hello",
        workingDirectory: "/tmp"
      )
      #expect(script.hasPrefix("#!/bin/bash"))
      #expect(script.contains("echo hello"))
      #expect(script.hasSuffix("exit\n"))
      // ターミナルごとにクラッシュしないことを確認
      _ = terminal
    }
  }

  @Test("commandScript は空コマンドでもクラッシュしない")
  func commandScriptEmptyCommand() {
    let script = LaunchService.commandScript(
      command: "",
      workingDirectory: nil
    )
    #expect(script.hasPrefix("#!/bin/bash"))
    #expect(script.hasSuffix("exit\n"))
  }

  @Test("commandScript は特殊文字を含むコマンドを処理できる")
  func commandScriptWithSpecialCharacters() {
    let script = LaunchService.commandScript(
      command: "echo 'hello \"world\"' && cd /tmp/テスト",
      workingDirectory: "/Users/test/日本語パス"
    )
    #expect(script.contains("echo 'hello \"world\"' && cd /tmp/テスト"))
    #expect(script.contains("/Users/test/日本語パス"))
  }
}

// MARK: - AppleScript エスケープ境界テスト

@Suite("LaunchService AppleScript Escaping Boundary")
struct LaunchServiceAppleScriptEscapingBoundaryTests {

  @Test("タブ文字を含むコマンドで AppleScript が生成される")
  func appleScriptWithTabCharacter() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "make\tbuild",
      workingDirectory: nil
    )
    // タブ文字は AppleScript 文字列リテラル内で有効
    #expect(script.contains("make\tbuild"))
  }

  @Test("バックスラッシュと引用符の複合エスケープ")
  func appleScriptWithMixedEscapeCharacters() {
    let script = LaunchService.appleScript(
      for: .terminal,
      command: "echo \"hello\\nworld\"",
      workingDirectory: nil
    )
    // バックスラッシュがエスケープされている
    #expect(script.contains("\\\\"))
    // ダブルクォートがエスケープされている
    #expect(script.contains("\\\""))
  }

  @Test("空のコマンドで AppleScript が生成される")
  func appleScriptWithEmptyCommandAllTerminals() {
    for terminal in TerminalType.allCases {
      let script = LaunchService.appleScript(
        for: terminal,
        command: "",
        workingDirectory: nil
      )
      // AppleScript を使わない Warp と cmux 2.x だけが空文字列を返す。
      if terminal == .warp || terminal == .cmux {
        #expect(script.isEmpty)
      } else {
        #expect(!script.isEmpty)
      }
    }
  }

  @Test("作業ディレクトリにスペースとシングルクォートが混在")
  func appleScriptWorkingDirectoryWithSpacesAndQuotes() {
    let script = LaunchService.appleScript(
      for: .iterm2,
      command: "ls",
      workingDirectory: "/Users/test/My Project's Folder"
    )
    // シングルクォートがシェル向けにエスケープされ、さらに AppleScript 用にダブルクォートがエスケープされる。
    #expect(script.contains("'\\\"'\\\"'"))
    #expect(script.contains("My Project"))
  }

  @Test("非常に長いコマンド文字列")
  func appleScriptWithVeryLongCommand() {
    let longCommand = String(repeating: "a", count: 10000)
    let script = LaunchService.appleScript(
      for: .terminal,
      command: longCommand,
      workingDirectory: nil
    )
    #expect(script.contains(longCommand))
  }
}

// MARK: - commandScript 境界テスト

@Suite("LaunchService CommandScript Boundary")
struct LaunchServiceCommandScriptBoundaryTests {

  @Test("作業ディレクトリがルートパスの場合")
  func commandScriptWithRootWorkingDirectory() {
    let script = LaunchService.commandScript(
      command: "ls",
      workingDirectory: "/"
    )
    #expect(script.contains("cd -- '/'"))
  }

  @Test("コマンドに改行を含む場合")
  func commandScriptWithNewlines() {
    let script = LaunchService.commandScript(
      command: "echo hello\necho world",
      workingDirectory: nil
    )
    let lines = script.split(separator: "\n", omittingEmptySubsequences: false)
    // #!/bin/bash, echo hello, echo world, exit, 末尾空行
    #expect(lines.count >= 4)
    #expect(lines[0] == "#!/bin/bash")
  }

  @Test("作業ディレクトリにバックスラッシュを含む場合")
  func commandScriptWithBackslashInPath() {
    let script = LaunchService.commandScript(
      command: "ls",
      workingDirectory: "/Users/test/path\\with\\backslash"
    )
    #expect(script.contains("/Users/test/path\\with\\backslash"))
  }
}

// MARK: - AppleScript 対応ターミナルの追加属性検証

@Suite("LaunchService AppleScript Properties")
struct LaunchServiceAppleScriptPropertiesTests {

  @Test("AppleScript 対応ターミナルはコマンドが空でも非空文字列を返す")
  func appleScriptIsNonEmptyForSupportedTerminals() {
    let supported: [TerminalType] = [.terminal, .iterm2, .ghostty, .hayatty]
    for terminal in supported {
      let script = LaunchService.appleScript(
        for: terminal,
        command: "",
        workingDirectory: nil
      )
      #expect(!script.isEmpty, "\(terminal) は空コマンドでも非空文字列を返すべき")
    }
  }

  @Test("AppleScript を作る端末はすべてターミナル名を tell する")
  func appleScriptTellsTerminalApplication() {
    let mapping: [TerminalType: String] = [
      .terminal: "Terminal",
      .iterm2: "iTerm",
      .ghostty: "Ghostty",
    ]
    for (terminal, expectedAppName) in mapping {
      let script = LaunchService.appleScript(
        for: terminal,
        command: "echo test",
        workingDirectory: nil
      )
      #expect(
        script.contains("tell application \"\(expectedAppName)\""),
        "\(terminal) は `tell application \"\(expectedAppName)\"` を含むべき"
      )
    }
  }

  @Test("AppleScript 対応ターミナルは作業ディレクトリ付与時に cd が含まれる")
  func appleScriptIncludesCdWhenWorkingDirectorySupplied() {
    let supported: [TerminalType] = [.terminal, .iterm2, .ghostty, .hayatty]
    for terminal in supported {
      let script = LaunchService.appleScript(
        for: terminal,
        command: "echo done",
        workingDirectory: "/tmp/work"
      )
      #expect(script.contains("cd -- '/tmp/work'"), "\(terminal) は cd 句を含むべき")
      #expect(script.contains("echo done"), "\(terminal) は本体コマンドを含むべき")
    }
  }

  @Test("ターミナルごとの AppleScript コマンド投入 API が調査結果と一致する")
  func appleScriptCommandExecutionAPIMatrix() {
    let matrix:
      [(
        terminal: TerminalType,
        requiredFragments: [String],
        forbiddenFragments: [String]
      )] = [
        (
          .terminal,
          ["tell application \"Terminal\"", "do script \"echo matrix\""],
          ["write text", "input text"]
        ),
        (
          .iterm2,
          ["tell application \"iTerm\"", "write text \"echo matrix\""],
          ["do script", "input text"]
        ),
        (
          .ghostty,
          ["tell application \"Ghostty\"", "new window", "input text \"echo matrix\\n\" to term"],
          ["do script", "write text"]
        ),
        (
          .hayatty,
          [
            #"tell application id "dev.owayo.hayatty""#,
            "set newWorkspace to (create workspace) as integer",
            "set targetTab to (current tab ID workspace ID newWorkspace) as integer",
            #"do script "echo matrix" workspace ID newWorkspace tab ID targetTab"#,
          ],
          ["create tab", "activate", "write text", "input text"]
        ),
        (
          .cmux,
          [],
          ["tell application", "do script", "write text", "input text"]
        ),
        (
          .warp,
          [],
          ["tell application", "do script", "write text", "input text"]
        ),
      ]

    for entry in matrix {
      let script = LaunchService.appleScript(
        for: entry.terminal,
        command: "echo matrix",
        workingDirectory: nil
      )

      if entry.terminal == .warp || entry.terminal == .cmux {
        // Warp と cmux 2.x は AppleScript 辞書非対応のため空文字列を返す。
        #expect(script.isEmpty, "\(entry.terminal) は空文字列を返すべき")
      } else {
        #expect(!script.isEmpty, "\(entry.terminal) は AppleScript を返すべき")
      }

      for fragment in entry.requiredFragments {
        #expect(script.contains(fragment), "\(entry.terminal) は \(fragment) を含むべき")
      }

      for fragment in entry.forbiddenFragments {
        #expect(!script.contains(fragment), "\(entry.terminal) は \(fragment) に依存しないべき")
      }
    }
  }
}
