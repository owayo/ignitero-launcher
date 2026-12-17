import AppKit
import Foundation
import Testing

@testable import IgniteroCore

@Suite("Embedded launcher tools", .timeLimit(.minutes(1)))
@MainActor
struct EmbeddedToolsTests {
  @Test func aiUsageQueriesShowTheAction() {
    let model = LauncherViewModel()
    for query in ["ai", "AI usage", "利用枠", "AI利用枠"] {
      model.searchQuery = query
      model.updateSearch()
      #expect(model.searchResults.first?.kind == .aiUsage)
    }
  }
  @Test func inactiveToolsCannotStartRequestsOrDismissAnotherPicker() async throws {
    let service = ControlledToolsService()
    let model = EmbeddedToolsModel(service: service)
    var events: [Bool] = []
    model.onActivityChanged = { events.append($0) }
    model.close()
    model.refreshUsage()
    #expect(events.isEmpty)
    #expect(await service.callCount == 0)
    model.openUsage()
    await service.waitForCalls(1)
    let request = model.request
    model.close()
    model.close()
    model.refreshUsage()
    await service.finishUsage(0, .success(try fixture()))
    await request?.value
    #expect(events == [true, false])
    #expect(await service.callCount == 1)
    #expect(model.usage == nil)
  }
  @Test func nullAndZeroUsageRemainDistinct() throws {
    let snapshot = try fixture()
    #expect(snapshot.report.accounts.count == 3)
    #expect(snapshot.report.accounts[0].five_hour?.used_percent == 0)
    #expect(snapshot.report.accounts[0].weekly?.used_percent == nil)
    #expect(snapshot.report.accounts[0].displayName == "Home")
    let unknown = try JSONDecoder().decode(
      AIUsageWindow.self, from: Data("{\"used_percent\":null}".utf8))
    #expect(unknown.title(fallback: "短期枠") == "短期枠")
    #expect(unknown.title(fallback: "長期枠") == "長期枠")
    #expect(snapshot.report.accounts[1].ok == false)
    #expect(snapshot.report.accounts[1].error == "Session expired")
  }
  @Test func grokRefusalAndFableResetsDecodeLikeAIUsage() throws {
    // Rust 側のテストも同じ JSON を ai-usage の Report として読む。
    let snapshot = try fixture()
    let now = try #require(AIUsageDate.parse("2026-10-31T10:00:00Z"))
    // Fable の付与は JSON に残るが、週間枠を回復しないので手動リセットとして数えない。
    let claude = snapshot.report.accounts[0]
    #expect(claude.manual_resets?.map(\.kind) == ["five_hour", "fable"])
    #expect(AIUsageManualResets.summarize(claude.manual_resets ?? [], now: now).isEmpty)
    // 使用率を返さない Grok Free は枠を持たず、24 時間枠の拒否の記録だけを持つ。
    let grok = snapshot.report.accounts[2]
    #expect(grok.five_hour == nil && grok.weekly == nil)
    let observation = try #require(grok.limit_observation)
    #expect(observation.model == "grok-test")
    #expect(observation.used_tokens == 615_636 && observation.limit_tokens == 600_000)
    #expect(AIUsageRefusal(observation, now: now)?.ageText == "5分前に拒否")
  }
  @Test func closeAndReplacementRejectLateUsageResults() async throws {
    let service = ControlledToolsService()
    let model = EmbeddedToolsModel(service: service)
    let snapshot = try fixture()
    model.openUsage()
    await service.waitForCalls(1)
    let oldRequest = model.request
    model.openUsage()
    await service.waitForCalls(2)
    await service.finishUsage(1, .failure(EmbeddedToolsError.failure("new")))
    await model.waitForIdle()
    #expect(model.errorMessage == "new")
    await service.finishUsage(0, .success(snapshot))
    await oldRequest?.value
    #expect(model.usage == nil)
    #expect(model.errorMessage == "new")
    model.openUsage()
    await service.waitForCalls(3)
    let closingRequest = model.request
    model.close()
    await service.finishUsage(2, .success(snapshot))
    await closingRequest?.value
    #expect(model.isActive == false)
    #expect(model.isLoading == false)
    #expect(model.usage == nil)
  }
  @Test func failedRefreshRetainsPreviousUsage() async throws {
    let service = ControlledToolsService()
    let model = EmbeddedToolsModel(service: service)
    model.openUsage()
    await service.waitForCalls(1)
    await service.finishUsage(0, .success(try fixture()))
    await model.waitForIdle()
    model.refreshUsage()
    await service.waitForCalls(2)
    await service.finishUsage(1, .failure(EmbeddedToolsError.failure("offline")))
    await model.waitForIdle()
    #expect(model.usage?.report.accounts.count == 3)
    #expect(model.errorMessage == "offline")
    #expect(await service.refreshes == [false, true])
  }

  private func fixture() throws -> AIUsageSnapshot {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent(
      "Fixtures/EmbeddedTools.json")
    let envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
    let data = try JSONSerialization.data(withJSONObject: envelope["data"]!)
    return try JSONDecoder().decode(AIUsageSnapshot.self, from: data)
  }
}

private actor ControlledToolsService: EmbeddedToolsServing {
  var callCount = 0
  var refreshes: [Bool] = []
  private var calls: [(Int, CheckedContinuation<Void, Never>)] = []
  private var usageCalls: [CheckedContinuation<AIUsageSnapshot, any Error>] = []
  func usage(refresh: Bool) async throws -> AIUsageSnapshot {
    refreshes.append(refresh)
    return try await withCheckedThrowingContinuation { continuation in
      usageCalls.append(continuation)
      recordCall()
    }
  }
  private func recordCall() {
    callCount += 1
    let ready = calls.filter { $0.0 <= callCount }
    calls.removeAll { $0.0 <= callCount }
    for (_, continuation) in ready { continuation.resume() }
  }
  func waitForCalls(_ count: Int) async {
    if callCount >= count { return }
    await withCheckedContinuation { calls.append((count, $0)) }
  }
  /// 0 から数えて `index` 番目の要求を終える。要求の順番とは関係なく終えられる。
  func finishUsage(_ index: Int, _ result: Result<AIUsageSnapshot, any Error>) {
    usageCalls[index].resume(with: result)
  }
}

extension EmbeddedToolsModel {
  fileprivate func waitForIdle() async {
    await request?.value
  }
}
