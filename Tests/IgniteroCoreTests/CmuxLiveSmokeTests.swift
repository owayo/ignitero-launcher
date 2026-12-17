import Foundation
import Testing

@testable import IgniteroCore

/// 実際の cmux 2.x に、ランチャーと同じ CLI の呼び出しが通るかを確かめる（任意実行）。
///
/// `IGNITERO_CMUX_LIVE=1 swift test --filter CmuxLiveSmokeTests` で実行する。cmux の更新で
/// CLI が変わったときに気付くためのもので、通常のテストと CI では実行しない。
/// 利用者のフォーカスを動かさないよう、本物の CLI へ中継するスクリプトで `--focus` を外し
/// （`open` には `--no-focus` を付ける）、作ったワークスペースは最後に閉じる。
@Suite(
  "cmux 2.x 実機スモークテスト", .serialized,
  .enabled(if: ProcessInfo.processInfo.environment["IGNITERO_CMUX_LIVE"] == "1"))
struct CmuxLiveSmokeTests {
  private let realCLI = LaunchService.bundledCmuxCLIPath(
    applicationPath: LaunchService.applicationPath(for: .cmux))

  /// 本物の CLI へ中継するスクリプトを作る。`workspace create` の出力は create.json にも残す。
  private func makeRelay(in directory: URL) throws -> String {
    let quotedCLI = "'" + realCLI.replacingOccurrences(of: "'", with: "'\\''") + "'"
    let script = """
      #!/bin/sh
      dir=$(dirname "$0")
      for arg do
        shift
        [ "$arg" = "--focus" ] && continue
        set -- "$@" "$arg"
      done
      [ "$1" = open ] && set -- "$@" --no-focus
      case " $* " in
        *" workspace create "*)
          \(quotedCLI) "$@" > "$dir/create.json"
          status=$?
          cat "$dir/create.json"
          exit $status
          ;;
      esac
      exec \(quotedCLI) "$@"
      """
    let url = directory.appendingPathComponent("cmux")
    try script.write(to: url, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    return url.path
  }

  private func jsonArray(_ arguments: [String]) throws -> [[String: Any]] {
    let output = try LaunchService.executeCmuxCLI(arguments, cliPath: realCLI)
    return try #require(
      try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [[String: Any]])
  }

  @Test("フォルダを開き、作業ディレクトリでコマンドを実行できる")
  func opensDirectoryAndRunsCommand() async throws {
    try #require(FileManager.default.isExecutableFile(atPath: realCLI))
    let suffix = UUID().uuidString.prefix(8)
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-live-\(suffix)")
    let openDirectory = root.appendingPathComponent("ignitero-open-\(suffix)")
    let commandDirectory = root.appendingPathComponent("ignitero command 日本語 \(suffix)")
    for directory in [root, openDirectory, commandDirectory] {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    var createdWorkspaces: [String] = []
    defer {
      for workspace in createdWorkspaces {
        _ = try? LaunchService.executeCmuxCLI(
          ["--json", "workspace", workspace, "close"], cliPath: realCLI)
      }
      try? FileManager.default.removeItem(at: root)
    }
    let relay = try makeRelay(in: root)

    #expect(LaunchService.runCmuxPing(cliPath: relay))

    // ディレクトリ: フォルダ名のワークスペースができ、端末がそのフォルダで開く。
    try LaunchService.openDirectoryWithCmuxCLI(openDirectory.path, cliPath: relay)
    let opened = try jsonArray([
      "--json", "workspace", "list", "--name", openDirectory.lastPathComponent,
    ])
    let openedID = try #require(opened.first?["id"] as? String)
    createdWorkspaces.append(openedID)
    let terminals = try jsonArray(["--json", "terminal", "list", "--workspace", openedID])
    // 一時ディレクトリは /var → /private/var のリンクを含むため、解決してから比べる。
    let expectedCwd = openDirectory.resolvingSymlinksInPath().path
    #expect(
      terminals.contains { terminal in
        (terminal["cwd"] as? String).map {
          URL(fileURLWithPath: $0).resolvingSymlinksInPath().path == expectedCwd
        } ?? false
      })

    // カスタムコマンド: 作業ディレクトリへ移動してから実行する。
    try LaunchService.runCommandWithCmuxCLI(
      "touch ignitero-marker", workingDirectory: commandDirectory.path, cliPath: relay)
    let created = try Data(contentsOf: root.appendingPathComponent("create.json"))
    let reply = try #require(
      try JSONSerialization.jsonObject(with: created) as? [String: Any])
    let value = try #require(reply["value"] as? [String: Any])
    createdWorkspaces.append(try #require(value["workspace_id"] as? String))

    let marker = commandDirectory.appendingPathComponent("ignitero-marker")
    for _ in 0..<75 where !FileManager.default.fileExists(atPath: marker.path) {
      try await Task.sleep(for: .milliseconds(200))
    }
    #expect(FileManager.default.fileExists(atPath: marker.path))
  }
}
