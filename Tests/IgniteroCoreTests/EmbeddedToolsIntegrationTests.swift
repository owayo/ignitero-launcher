import Foundation
import Testing

@testable import IgniteroCore

/// C ABI の結果が Swift へ届く経路を確かめる。開始時の拒否は実際に ABI を呼び、
/// poll で受け取る結果の封筒は固定の JSON で確かめる。どちらも ai-usage の設定や認証情報には触れない。
@Suite("Embedded tools native integration", .timeLimit(.minutes(1)))
struct EmbeddedToolsIntegrationTests {
  @Test func unsupportedKindsAreRejectedAcrossTheABI() async {
    // kind 2 は削除した Markdown 取得。同じ要求を送っても開始されない。
    do {
      let _: AIUsageSnapshot = try await EmbeddedToolsService.run(
        kind: 2, request: ["url": "https://example.com"])
      Issue.record("kind 2 は拒否されるべき")
    } catch EmbeddedToolsError.failure(let message) {
      #expect(message == "未対応の処理です。")
    } catch {
      Issue.record("想定外のエラー: \(error)")
    }
  }
  @Test func resultEnvelopesFollowTheABIContract() throws {
    // Rust 側のテストも同じ封筒を ai-usage の Report として読む。
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/EmbeddedTools.json")
    let snapshot: AIUsageSnapshot = try EmbeddedToolsService.decodeResult(
      Data(contentsOf: fixture))
    #expect(snapshot.report.accounts.count == 3)

    guard case .failure(let message)? = decodeError(#"{"schema_version":1,"error":"offline"}"#)
    else {
      Issue.record("エラーの封筒は failure になるべき")
      return
    }
    #expect(message == "offline")
    // 版が違えば、error が入っていてもその文言は信用しない。
    for json in [#"{"schema_version":2,"error":"offline"}"#, #"{"schema_version":1}"#] {
      guard case .invalidResponse? = decodeError(json) else {
        Issue.record("\(json) は invalidResponse になるべき")
        continue
      }
    }
  }

  private func decodeError(_ json: String) -> EmbeddedToolsError? {
    do {
      let _: AIUsageSnapshot = try EmbeddedToolsService.decodeResult(Data(json.utf8))
      return nil
    } catch {
      return error as? EmbeddedToolsError
    }
  }
}
