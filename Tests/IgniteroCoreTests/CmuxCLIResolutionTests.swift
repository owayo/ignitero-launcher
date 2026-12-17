import Foundation
import Testing

@testable import IgniteroCore

@Suite("cmux CLI の探索")
struct CmuxCLIResolutionTests {
  private func makeCLI(at url: URL, executable: Bool) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try "#!/bin/sh\nexit 0\n".write(to: url, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes(
      [.posixPermissions: executable ? 0o755 : 0o644], ofItemAtPath: url.path)
  }

  @Test("Applications 以外の配置と起動後の CLI 追加を認識する")
  func bundledCLIOutsideSystemApplicationsBecomesAvailable() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let app = root.appendingPathComponent("Home/Applications/cmux.app")
    let cli = app.appendingPathComponent("Contents/Resources/bin/cmux")

    let resolved = LaunchService.bundledCmuxCLIPath(applicationPath: app.path)
    #expect(resolved == cli.path)
    #expect(!LaunchService.runCmuxPing(cliPath: resolved))
    try makeCLI(at: cli, executable: true)
    #expect(LaunchService.runCmuxPing(cliPath: resolved))
  }

  @Test("PATH 上の cmux ではなく、解決したアプリに同梱された CLI を使う")
  func usesCLIBundledInResolvedApplication() {
    // cmux 2.x の CLI は、アプリ向けの操作の送り先を自分を含むアプリバンドルから求める。
    #expect(
      LaunchService.bundledCmuxCLIPath(applicationPath: "/Applications/cmux.app")
        == "/Applications/cmux.app/Contents/Resources/bin/cmux")
    #expect(
      LaunchService.bundledCmuxCLIPath(applicationPath: "/Users/someone/Applications/cmux.app")
        == "/Users/someone/Applications/cmux.app/Contents/Resources/bin/cmux")
  }

  @Test("同梱 CLI に実行権限がなければ ping は失敗する")
  func nonExecutableBundledCLIFailsPing() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-cmux-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let app = root.appendingPathComponent("cmux.app")
    let cli = app.appendingPathComponent("Contents/Resources/bin/cmux")
    try makeCLI(at: cli, executable: false)

    #expect(
      !LaunchService.runCmuxPing(
        cliPath: LaunchService.bundledCmuxCLIPath(applicationPath: app.path)))
  }
}
