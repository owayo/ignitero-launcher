import Foundation
import Testing

@testable import IgniteroCore

// MARK: - URLSession モック

private final class MockURLSession: URLSessionProtocol, @unchecked Sendable {
  var dataToReturn: Data?
  var responseToReturn: URLResponse?
  var errorToThrow: Error?
  var requestedURL: URL?
  var delaySeconds: TimeInterval = 0

  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    requestedURL = request.url

    if delaySeconds > 0 {
      try await Task.sleep(for: .seconds(delaySeconds))
    }

    if let error = errorToThrow {
      throw error
    }

    let data = dataToReturn ?? Data()
    let response =
      responseToReturn
      ?? HTTPURLResponse(
        url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
    return (data, response)
  }
}

// MARK: - ヘルパー関数

private func makeReleasesJSON(_ releases: [[String: Any]]) -> Data {
  try! JSONSerialization.data(withJSONObject: releases)
}

private func makeRelease(
  tagName: String, prerelease: Bool = false, htmlURL: String = "https://github.com/test/releases"
) -> [String: Any] {
  [
    "tag_name": tagName,
    "prerelease": prerelease,
    "html_url": htmlURL,
  ]
}

private func makeTempConfigDir() -> URL {
  FileManager.default.temporaryDirectory
    .appendingPathComponent("ignitero-update-test-\(UUID().uuidString)")
}

// MARK: - GitHubRelease モデルテスト

@Suite("GitHubRelease Model")
struct GitHubReleaseModelTests {

  @Test func decodesFromJSON() throws {
    let json = """
      {
        "tag_name": "v1.2.3",
        "prerelease": false,
        "html_url": "https://github.com/test/releases/tag/v1.2.3"
      }
      """
    let data = json.data(using: .utf8)!
    let release = try JSONDecoder().decode(GitHubRelease.self, from: data)

    #expect(release.tagName == "v1.2.3")
    #expect(release.prerelease == false)
    #expect(release.htmlURL == "https://github.com/test/releases/tag/v1.2.3")
  }

  @Test func decodesPrerelease() throws {
    let json = """
      {
        "tag_name": "v2.0.0-beta.1",
        "prerelease": true,
        "html_url": "https://github.com/test/releases/tag/v2.0.0-beta.1"
      }
      """
    let data = json.data(using: .utf8)!
    let release = try JSONDecoder().decode(GitHubRelease.self, from: data)

    #expect(release.tagName == "v2.0.0-beta.1")
    #expect(release.prerelease == true)
  }
}

// MARK: - UpdateCheckResult テスト

@Suite("UpdateCheckResult Model")
struct UpdateCheckResultModelTests {

  @Test func hasVersionAndURL() {
    let result = UpdateCheckResult(
      latestVersion: "2.0.0",
      downloadURL: "https://github.com/test/releases/tag/v2.0.0"
    )
    #expect(result.latestVersion == "2.0.0")
    #expect(result.downloadURL == "https://github.com/test/releases/tag/v2.0.0")
  }
}

// MARK: - UpdateCache モデルテスト

@Suite("UpdateCache Model")
struct UpdateCacheModelTests {

  @Test func downloadURLFieldStoredCorrectly() {
    let cache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date(),
      downloadURL: "https://github.com/test/releases/tag/v2.0.0"
    )
    #expect(cache.downloadURL == "https://github.com/test/releases/tag/v2.0.0")
  }

  @Test func downloadURLDefaultsToNil() {
    let cache = UpdateCache(latestVersion: "1.0.0")
    #expect(cache.downloadURL == nil)
  }

  @Test func downloadURLEncodesAndDecodes() throws {
    let original = UpdateCache(
      latestVersion: "3.0.0",
      checkedAt: Date(timeIntervalSince1970: 1_700_000_000),
      dismissedVersion: nil,
      downloadURL: "https://github.com/test/releases/tag/v3.0.0"
    )
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(UpdateCache.self, from: data)
    #expect(decoded.latestVersion == original.latestVersion)
    #expect(decoded.downloadURL == original.downloadURL)
  }

  @Test func equalityIncludesDownloadURL() {
    let a = UpdateCache(latestVersion: "1.0.0", downloadURL: "https://example.com/a")
    let b = UpdateCache(latestVersion: "1.0.0", downloadURL: "https://example.com/b")
    let c = UpdateCache(latestVersion: "1.0.0", downloadURL: "https://example.com/a")
    #expect(a != b)
    #expect(a == c)
  }
}

// MARK: - バージョン比較テスト

@Suite("Version Comparison")
struct VersionComparisonTests {

  @Test func newerVersionIsGreater() {
    #expect(VersionComparator.isNewer("2.0.0", than: "1.0.0") == true)
  }

  @Test func sameVersionIsNotGreater() {
    #expect(VersionComparator.isNewer("1.0.0", than: "1.0.0") == false)
  }

  @Test func olderVersionIsNotGreater() {
    #expect(VersionComparator.isNewer("1.0.0", than: "2.0.0") == false)
  }

  @Test func newerMinorVersion() {
    #expect(VersionComparator.isNewer("1.2.0", than: "1.1.0") == true)
  }

  @Test func newerPatchVersion() {
    #expect(VersionComparator.isNewer("1.0.2", than: "1.0.1") == true)
  }

  @Test func handlesVPrefix() {
    #expect(VersionComparator.isNewer("v2.0.0", than: "1.0.0") == true)
    #expect(VersionComparator.isNewer("2.0.0", than: "v1.0.0") == true)
    #expect(VersionComparator.isNewer("v2.0.0", than: "v1.0.0") == true)
  }

  @Test func handlesDifferentLengths() {
    #expect(VersionComparator.isNewer("1.0.0.1", than: "1.0.0") == true)
    #expect(VersionComparator.isNewer("1.0.0", than: "1.0.0.1") == false)
  }

  @Test func handlesMultiDigitVersions() {
    #expect(VersionComparator.isNewer("27.0.0", than: "26.1.105") == true)
    #expect(VersionComparator.isNewer("26.1.105", than: "27.0.0") == false)
  }

  @Test func handlesLeadingZerosInVersionSegments() {
    // "01" は Int("01") = 1 として扱われるため、"1.2.3" と等価
    #expect(VersionComparator.isNewer("v01.02.03", than: "1.2.3") == false)
    #expect(VersionComparator.isNewer("1.2.4", than: "v01.02.03") == true)
  }

  @Test func handlesCapitalVPrefix() {
    #expect(VersionComparator.isNewer("V2.0.0", than: "1.0.0") == true)
    #expect(VersionComparator.isNewer("V2.0.0", than: "V1.0.0") == true)
    #expect(VersionComparator.isNewer("v2.0.0", than: "V1.0.0") == true)
  }

  @Test func nonNumericSegmentsAreDropped() {
    // "v1.2.beta" の "beta" は数値化できず 0 埋めされ [1, 2, 0] となる
    // 計算例: "v1.2.3" → [1, 2, 3]
    // 比較: 1==1, 2==2, 0 < 3 → false（candidate は新しくない）
    #expect(VersionComparator.isNewer("v1.2.beta", than: "v1.2.3") == false)
  }

  @Test func emptyVersionAfterStrippingPrefix() {
    // "v" のみ → parseVersion は空配列 → maxLength 0 → false
    #expect(VersionComparator.isNewer("v", than: "1.0.0") == false)
    #expect(VersionComparator.isNewer("1.0.0", than: "v") == true)
  }

  @Test func singleSegmentVersion() {
    // "1" vs "1.0.0" → [1] vs [1,0,0] → パディングで [1,0,0] vs [1,0,0] → 同じ
    #expect(VersionComparator.isNewer("1", than: "1.0.0") == false)
    #expect(VersionComparator.isNewer("2", than: "1.0.0") == true)
  }

  @Test func bothEmptyVersions() {
    // 両方とも空文字列 → 両方空配列 → maxLength 0 → 同じ → false
    #expect(VersionComparator.isNewer("", than: "") == false)
  }

  @Test func emptyVsNonEmpty() {
    // 計算例: "" → [] vs "1.0.0" → [1,0,0] → 0 < 1 → false
    #expect(VersionComparator.isNewer("", than: "1.0.0") == false)
    // 計算例: "1.0.0" → [1,0,0] vs "" → [] → 1 > 0 → true
    #expect(VersionComparator.isNewer("1.0.0", than: "") == true)
  }

  @Test func onlyDotsVersion() {
    // "..." → 空セグメントはすべて 0 埋めされ [0, 0, 0, 0] となる
    // [0,0,0,0] vs [1,0,0] → 先頭 0 < 1 → false
    #expect(VersionComparator.isNewer("...", than: "1.0.0") == false)
  }

  @Test func prereleaseSuffixDoesNotInflateVersion() {
    // "1.2.0-beta.1" は旧実装(compactMap)では "0-beta" が脱落して [1,2,1]（=1.2.1）と
    // 誤認されていたが、コア抽出により [1,2,0] となり 1.2.0 と同値（新しくない）になる。
    #expect(VersionComparator.isNewer("1.2.0-beta.1", than: "1.2.0") == false)
    #expect(VersionComparator.isNewer("v1.2.0-beta.1", than: "1.2.0") == false)
  }

  @Test func buildMetadataIsIgnored() {
    // "1.2.0+build.1" のビルドメタデータ(+...)は比較対象から除外される。
    #expect(VersionComparator.isNewer("1.2.0+build.1", than: "1.2.0") == false)
    #expect(VersionComparator.isNewer("1.2.0", than: "1.2.0+build.1") == false)
  }

  @Test func prereleaseIsOlderThanNextPatch() {
    // プレリリースのコアは元バージョンなので、次のパッチ版の方が新しい。
    #expect(VersionComparator.isNewer("1.2.1", than: "1.2.0-beta.1") == true)
  }
}

// MARK: - UpdateChecker 新バージョン検出テスト

@Suite("UpdateChecker New Version Detection")
@MainActor
struct UpdateCheckerNewVersionTests {

  @Test func detectsNewVersion() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(
        tagName: "v99.0.0",
        htmlURL: "https://github.com/test/releases/tag/v99.0.0"
      )
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")

    #expect(result != nil)
    #expect(result?.latestVersion == "99.0.0")
    #expect(result?.downloadURL == "https://github.com/test/releases/tag/v99.0.0")
  }

  @Test func returnsNilForOlderVersion() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v0.1.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }

  @Test func returnsNilForSameVersion() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v1.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }
}

// MARK: - UpdateChecker プレリリース除外テスト

@Suite("UpdateChecker Prerelease Filtering")
@MainActor
struct UpdateCheckerPrereleaseTests {

  @Test func skipsPrereleaseVersions() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v99.0.0-beta.1", prerelease: true),
      makeRelease(tagName: "v99.0.0-rc.1", prerelease: true),
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }

  @Test func selectsStableOverPrerelease() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v3.0.0-beta.1", prerelease: true),
      makeRelease(tagName: "v2.0.0", prerelease: false),
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result != nil)
    #expect(result?.latestVersion == "2.0.0")
  }

  @Test func selectsNewestStableVersionWhenAPIOrderIsNotSemantic() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v1.9.9", prerelease: false),
      makeRelease(tagName: "v2.0.0", prerelease: false),
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result != nil)
    #expect(result?.latestVersion == "2.0.0")
  }
}

// MARK: - UpdateChecker キャッシュテスト

@Suite("UpdateChecker Cache")
@MainActor
struct UpdateCheckerCacheTests {

  @Test func usesCachedResultWithin12Hours() async {
    let mockSession = MockURLSession()
    // API が呼ばれたら検出できるようにする
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v99.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // キャッシュを設定（6時間前にチェック済み）
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date().addingTimeInterval(-6 * 3600)  // 6時間前
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")

    // キャッシュから結果を返す
    #expect(result != nil)
    #expect(result?.latestVersion == "2.0.0")
    // API は呼ばれない
    #expect(mockSession.requestedURL == nil)
  }

  @Test func fetchesNewDataAfter12Hours() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(
        tagName: "v3.0.0",
        htmlURL: "https://github.com/test/releases/tag/v3.0.0"
      )
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // キャッシュを設定（13時間前にチェック済み）
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date().addingTimeInterval(-13 * 3600)  // 13時間前
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")

    // 新しいデータを取得
    #expect(result != nil)
    #expect(result?.latestVersion == "3.0.0")
    // API が呼ばれた
    #expect(mockSession.requestedURL != nil)
  }

  @Test func cachedOlderVersionReturnsNil() async {
    let mockSession = MockURLSession()

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // キャッシュにあるバージョンが現在のバージョンより古い
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "0.9.0",
      checkedAt: Date().addingTimeInterval(-1 * 3600)  // 1時間前
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }

  @Test func noCacheTriggersAPICall() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v2.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // キャッシュなし

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    _ = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(mockSession.requestedURL != nil)
  }

  @Test("キャッシュが12時間ちょうどであれば API 再取得（境界値: 期限以上は失効）")
  func exactlyTwelveHoursTriggersAPICall() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v3.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // キャッシュ期限と同じ (12時間ちょうど) のタイムスタンプ
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date().addingTimeInterval(-12 * 3600)
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    // 12時間ちょうど経過は失効とみなして API を呼ぶ
    #expect(mockSession.requestedURL != nil)
    #expect(result?.latestVersion == "3.0.0")
  }

  @Test("キャッシュが12時間未満なら API を呼ばない（境界値: 11時間59分59秒）")
  func justUnderTwelveHoursUsesCache() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v9.9.9")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // 12時間 - 1秒
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date().addingTimeInterval(-12 * 3600 + 1)
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    // キャッシュ有効: API は呼ばれない
    #expect(mockSession.requestedURL == nil)
    #expect(result?.latestVersion == "2.0.0")
  }
}

// MARK: - UpdateChecker 非表示バージョンテスト

@Suite("UpdateChecker Dismissed Version")
@MainActor
struct UpdateCheckerDismissedVersionTests {

  @Test func suppressesNotificationForDismissedVersion() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v2.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // ユーザーが v2.0.0 を非表示にしている
    settingsManager.settings.updateCache = UpdateCache(
      dismissedVersion: "2.0.0"
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }

  @Test func showsNotificationForDifferentVersionThanDismissed() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(
        tagName: "v3.0.0",
        htmlURL: "https://github.com/test/releases/tag/v3.0.0"
      )
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // ユーザーが v2.0.0 を非表示にしているが、最新は v3.0.0
    settingsManager.settings.updateCache = UpdateCache(
      dismissedVersion: "2.0.0"
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result != nil)
    #expect(result?.latestVersion == "3.0.0")
  }

  @Test("await 中に dismissedVersion が新規設定された場合、フェッチ後に再取得して反映する")
  func reflectsDismissedVersionUpdatedDuringAwait() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v2.0.0")
    ])
    // フェッチ完了までに数百ミリ秒の余裕を作り、その間に dismissedVersion を更新する
    mockSession.delaySeconds = 0.3

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // 初期状態では非表示バージョン未設定
    settingsManager.settings.updateCache = nil

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    // checkForUpdate を起動し、フェッチ中（await 中）に v2.0.0 を非表示に設定する
    async let resultTask = checker.checkForUpdate(currentVersion: "1.0.0")
    try? await Task.sleep(for: .milliseconds(150))
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: nil,
      checkedAt: nil,
      dismissedVersion: "2.0.0",
      downloadURL: nil
    )

    let result = await resultTask
    // await 後の判定で最新の dismissedVersion を再取得しているため、結果は nil になるべき
    #expect(result == nil)
  }
}

// MARK: - UpdateChecker エラーハンドリングテスト

@Suite("UpdateChecker Error Handling")
@MainActor
struct UpdateCheckerErrorHandlingTests {

  @Test func returnsNilOnNetworkError() async {
    let mockSession = MockURLSession()
    mockSession.errorToThrow = URLError(.notConnectedToInternet)

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }

  @Test func returnsNilOnInvalidJSON() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = "invalid json".data(using: .utf8)

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }

  @Test func returnsNilOnEmptyReleases() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }

  @Test func returnsNilOnTimeout() async {
    let mockSession = MockURLSession()
    mockSession.errorToThrow = URLError(.timedOut)

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }

  @Test func usesCachedValueOnNetworkError() async {
    let mockSession = MockURLSession()
    mockSession.errorToThrow = URLError(.notConnectedToInternet)

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // 期限切れのキャッシュがあるが、ネットワークエラー時はキャッシュを使用
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date().addingTimeInterval(-24 * 3600)  // 24時間前（期限切れ）
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    // ネットワークエラー時はキャッシュ値を返す
    #expect(result != nil)
    #expect(result?.latestVersion == "2.0.0")
  }

  // GitHub Releases API はレート制限超過時に HTTP 403 と JSON 辞書本文を返す。
  // 以前はステータスを検証せずにそのままデコードしていたため、配列ではない本文で
  // 「JSON エラー」が出るだけで、原因が分かりにくいログになっていた。
  // HTTPURLResponse のステータスコードを早期に確認することを保証する回帰テスト。
  @Test func returnsNilOnHTTP403RateLimit() async {
    let mockSession = MockURLSession()
    let url = URL(string: "https://api.github.com/repos/test/test-repo/releases")!
    mockSession.responseToReturn = HTTPURLResponse(
      url: url, statusCode: 403, httpVersion: nil, headerFields: nil)!
    // レート制限超過時に GitHub が返すような JSON 本文
    mockSession.dataToReturn = #"{"message":"API rate limit exceeded","documentation_url":"x"}"#
      .data(using: .utf8)

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    // 403 は HTTP ステータス検査でエラーとして扱われ、キャッシュも無いので nil
    #expect(result == nil)
  }

  @Test func returnsNilOnHTTP500ServerError() async {
    let mockSession = MockURLSession()
    let url = URL(string: "https://api.github.com/repos/test/test-repo/releases")!
    mockSession.responseToReturn = HTTPURLResponse(
      url: url, statusCode: 500, httpVersion: nil, headerFields: nil)!
    // 5xx でも JSON 本文が返るとは限らないため、空 Data を渡す
    mockSession.dataToReturn = Data()

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }

  @Test func usesCachedValueOnHTTPErrorStatus() async {
    let mockSession = MockURLSession()
    let url = URL(string: "https://api.github.com/repos/test/test-repo/releases")!
    mockSession.responseToReturn = HTTPURLResponse(
      url: url, statusCode: 403, httpVersion: nil, headerFields: nil)!
    mockSession.dataToReturn = #"{"message":"API rate limit exceeded"}"#.data(using: .utf8)

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // 期限切れキャッシュがある状態で HTTP 403 が返ってきた場合、
    // キャッシュ値が利用される（ネットワークエラー時と同等の挙動）
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "5.0.0",
      checkedAt: Date().addingTimeInterval(-24 * 3600)
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result != nil)
    #expect(result?.latestVersion == "5.0.0")
  }
}

// MARK: - UpdateChecker API URL テスト

@Suite("UpdateChecker API URL")
@MainActor
struct UpdateCheckerAPIURLTests {

  @Test func usesCorrectGitHubAPIURL() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "myorg",
      repo: "myrepo"
    )

    _ = await checker.checkForUpdate(currentVersion: "1.0.0")

    #expect(
      mockSession.requestedURL?.absoluteString
        == "https://api.github.com/repos/myorg/myrepo/releases")
  }

  @Test func usesProductionRepositoryDefaults() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager
    )

    _ = await checker.checkForUpdate(currentVersion: "1.0.0")

    #expect(
      mockSession.requestedURL?.absoluteString
        == "https://api.github.com/repos/owayo/ignitero-launcher/releases")
  }
}

// MARK: - UpdateChecker キャッシュ更新テスト

@Suite("UpdateChecker Cache Update")
@MainActor
struct UpdateCheckerCacheUpdateTests {

  @Test("保存失敗時も取得結果を返し、次回の確認を未保存のキャッシュで止めない")
  func failedCacheWriteAllowsRetry() async throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try Data().write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let manager = SettingsManager(configDirectory: file)
    let mock = MockURLSession()
    mock.dataToReturn = makeReleasesJSON([makeRelease(tagName: "v2.0.0")])
    let checker = UpdateChecker(session: mock, settingsManager: manager)
    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result?.latestVersion == "2.0.0")
    #expect(manager.settings.updateCache == nil)
    mock.dataToReturn = makeReleasesJSON([makeRelease(tagName: "v3.0.0")])
    let retry = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(retry?.latestVersion == "3.0.0")
  }

  @Test func updatesCacheAfterSuccessfulFetch() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v5.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    _ = await checker.checkForUpdate(currentVersion: "1.0.0")

    // キャッシュが更新されている
    #expect(settingsManager.settings.updateCache?.latestVersion == "5.0.0")
    #expect(settingsManager.settings.updateCache?.checkedAt != nil)
  }

  @Test func cacheIncludesDownloadURL() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(
        tagName: "v5.0.0",
        htmlURL: "https://github.com/test/releases/tag/v5.0.0"
      )
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    _ = await checker.checkForUpdate(currentVersion: "1.0.0")

    // キャッシュに downloadURL が保存されている
    #expect(
      settingsManager.settings.updateCache?.downloadURL
        == "https://github.com/test/releases/tag/v5.0.0")
  }

  @Test func cachedDownloadURLIsReturnedFromCache() async {
    let mockSession = MockURLSession()
    // API は呼ばれないはず
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v99.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // キャッシュに downloadURL を含めて設定
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date().addingTimeInterval(-6 * 3600),  // 6時間前（有効期間内）
      downloadURL: "https://github.com/test/releases/tag/v2.0.0"
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")

    // キャッシュから downloadURL が返される
    #expect(result != nil)
    #expect(result?.latestVersion == "2.0.0")
    #expect(result?.downloadURL == "https://github.com/test/releases/tag/v2.0.0")
    // API は呼ばれない
    #expect(mockSession.requestedURL == nil)
  }
}

// MARK: - ネットワークエラー時の downloadURL 保持テスト

@Suite("UpdateChecker Network Error DownloadURL")
@MainActor
struct UpdateCheckerNetworkErrorDownloadURLTests {

  @Test("ネットワークエラー時にキャッシュの downloadURL を保持する")
  func networkErrorPreservesCachedDownloadURL() async {
    let mockSession = MockURLSession()
    mockSession.errorToThrow = URLError(.notConnectedToInternet)

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "3.0.0",
      checkedAt: Date().addingTimeInterval(-24 * 3600),
      downloadURL: "https://github.com/test/releases/tag/v3.0.0"
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")

    #expect(result != nil)
    #expect(result?.latestVersion == "3.0.0")
    #expect(result?.downloadURL == "https://github.com/test/releases/tag/v3.0.0")
  }

  @Test("ネットワークエラー時にキャッシュに downloadURL がなければ空文字を返す")
  func networkErrorWithNoCachedDownloadURLReturnsEmpty() async {
    let mockSession = MockURLSession()
    mockSession.errorToThrow = URLError(.timedOut)

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date().addingTimeInterval(-24 * 3600)
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")

    #expect(result != nil)
    #expect(result?.latestVersion == "2.0.0")
    #expect(result?.downloadURL == "")
  }

  @Test("ネットワークエラー時にキャッシュが存在しなければ nil を返す")
  func networkErrorWithNoCacheReturnsNil() async {
    let mockSession = MockURLSession()
    mockSession.errorToThrow = URLError(.cannotConnectToHost)

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // キャッシュなし

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }

  @Test("ネットワークエラー時に非表示済みバージョンのキャッシュは nil を返す")
  func networkErrorWithDismissedCachedVersionReturnsNil() async {
    let mockSession = MockURLSession()
    mockSession.errorToThrow = URLError(.networkConnectionLost)

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "4.0.0",
      checkedAt: Date().addingTimeInterval(-24 * 3600),
      dismissedVersion: "4.0.0",
      downloadURL: "https://github.com/test/releases/tag/v4.0.0"
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result == nil)
  }
}

// MARK: - 新バージョンなし時のキャッシュ更新挙動

@Suite("UpdateChecker Cache Update No-Update Case")
@MainActor
struct UpdateCheckerCacheUpdateNoUpdateTests {

  @Test("API 取得成功で新バージョンなしの場合、キャッシュには currentVersion が記録される")
  func cacheStoresCurrentVersionWhenNoNewVersion() async {
    let mockSession = MockURLSession()
    // 現在バージョンと同じバージョンを返す
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v1.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    // 新バージョンなし → result は nil
    #expect(result == nil)
    // キャッシュは currentVersion で更新される（次回の判定で再度 nil を返せるようにする）
    #expect(settingsManager.settings.updateCache?.latestVersion == "1.0.0")
    #expect(settingsManager.settings.updateCache?.checkedAt != nil)
  }

  @Test("新バージョンなしのキャッシュがある場合、12時間以内は API を再呼び出ししない")
  func noUpdateCacheSkipsAPIWithinExpiry() async {
    let mockSession = MockURLSession()
    // 万一 API が呼ばれたら検出できるよう、新バージョンを返すデータを用意
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v9.9.9")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    // 1時間前に「新バージョンなし」と判定されたキャッシュ
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "1.0.0",
      checkedAt: Date().addingTimeInterval(-1 * 3600)
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    // 期限内はキャッシュを使う → result は nil（cachedVersion == currentVersion）
    #expect(result == nil)
    // API は呼ばれない
    #expect(mockSession.requestedURL == nil)
  }
}

// MARK: - checkedAt が未来日時のケース

@Suite("UpdateChecker 未来日時のキャッシュ")
@MainActor
struct UpdateCheckerFutureTimestampTests {

  /// 経過時間を上限だけで判定すると、`checkedAt` が未来のとき負値が常に上限未満となり
  /// 無条件でキャッシュヒットする。この分岐は `checkedAt` を更新しないため、
  /// 実時刻が追いつくまでアップデート確認が黙って止まる。
  /// 時計ずれや他マシンの settings.json 持ち込みで起こり得る。
  @Test("checkedAt が未来ならキャッシュを使わず再取得する")
  func refetchesWhenCheckedAtIsInFuture() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v3.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date().addingTimeInterval(24 * 3600)  // 24時間先
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")

    // 古いキャッシュ値ではなく API の結果が返る
    #expect(result?.latestVersion == "3.0.0")
    #expect(mockSession.requestedURL != nil)
    // 再取得時に checkedAt が現在時刻へ更新され、未来日時が解消される
    let updatedCheckedAt = settingsManager.settings.updateCache?.checkedAt
    #expect(updatedCheckedAt != nil)
    #expect(Date().timeIntervalSince(updatedCheckedAt ?? Date()) >= 0)
  }

  @Test("checkedAt がわずかに未来でも再取得する")
  func refetchesWhenCheckedAtIsSlightlyInFuture() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v3.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date().addingTimeInterval(60)  // 1分先
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    _ = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(mockSession.requestedURL != nil)
  }

  /// 境界（現在時刻ちょうど）は有効なキャッシュとして扱う。
  @Test("checkedAt が現在時刻ならキャッシュを使う")
  func usesCacheWhenCheckedAtIsNow() async {
    let mockSession = MockURLSession()
    mockSession.dataToReturn = makeReleasesJSON([
      makeRelease(tagName: "v99.0.0")
    ])

    let settingsManager = SettingsManager(configDirectory: makeTempConfigDir())
    settingsManager.settings.updateCache = UpdateCache(
      latestVersion: "2.0.0",
      checkedAt: Date()
    )

    let checker = UpdateChecker(
      session: mockSession,
      settingsManager: settingsManager,
      owner: "test",
      repo: "test-repo"
    )

    let result = await checker.checkForUpdate(currentVersion: "1.0.0")
    #expect(result?.latestVersion == "2.0.0")
    #expect(mockSession.requestedURL == nil)
  }
}
