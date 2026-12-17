import AppKit
import Foundation
import Synchronization
import Testing

@testable import IgniteroCore

// MARK: - モック実装

/// テスト用モック CacheDatabase
private final class MockCacheDB: CacheDatabaseProtocol, @unchecked Sendable {
  var isEmptyResult = true
  var saveAppsCalled = false
  var loadAppsCalled = false
  var saveDirectoriesCalled = false
  var loadDirectoriesCalled = false
  var clearCacheCalled = false
  var savedApps: [AppItem] = []
  var loadedApps: [AppItem] = []
  var savedDirectories: [DirectoryItem] = []
  var loadedDirectories: [DirectoryItem] = []

  init(isEmpty: Bool = true) {
    self.isEmptyResult = isEmpty
  }

  func isEmpty() throws -> Bool { isEmptyResult }

  func saveApps(_ apps: [AppItem]) throws {
    saveAppsCalled = true
    savedApps = apps
  }

  func loadApps() async throws -> [AppItem] {
    loadAppsCalled = true
    return loadedApps
  }

  func saveDirectories(_ dirs: [DirectoryItem]) throws {
    saveDirectoriesCalled = true
    savedDirectories = dirs
  }

  func loadDirectories() async throws -> [DirectoryItem] {
    loadDirectoriesCalled = true
    return loadedDirectories
  }

  func saveAppsAndDirectories(apps: [AppItem], directories: [DirectoryItem]) throws {
    try saveApps(apps)
    try saveDirectories(directories)
  }

  func clearCache() throws {
    clearCacheCalled = true
  }
}

/// テスト用モック AppScanner
private struct MockAppScanner: AppScannerProtocol {
  let apps: [AppItem]

  init(apps: [AppItem] = []) {
    self.apps = apps
  }

  func scanApplications(excludedApps: [String]) throws -> [AppItem] {
    apps.filter { !excludedApps.contains($0.path) }
  }
}

/// テスト用モック DirectoryScanner
private struct MockDirScanner: DirectoryScannerProtocol {
  let result: ScanResult

  init(result: ScanResult = ScanResult(directories: [], apps: [])) {
    self.result = result
  }

  func scan(directories: [RegisteredDirectory]) throws -> ScanResult {
    result
  }
}

/// テスト用モック IMEController（AppCoordinator テスト用）
private struct CoordinatorMockIMEController: IMEControlling {
  func switchToASCII() {
    // テスト用: 何もしない
  }
}

/// テスト用モック LaunchService
private final class MockLaunchService: Launching, Sendable {
  private struct Calls: Sendable {
    var launchAppCalledWith: String?
    var openDirectoryCalledWith: (path: String, editor: EditorType?)?
    var openInTerminalCalledWith: (path: String, terminal: TerminalType)?
    var executeCommandCalledWith:
      (command: String, workingDirectory: String?, terminal: TerminalType)?
  }

  private let calls = Mutex(Calls())

  var launchAppCalledWith: String? {
    calls.withLock { $0.launchAppCalledWith }
  }

  var openDirectoryCalledWith: (path: String, editor: EditorType?)? {
    calls.withLock { $0.openDirectoryCalledWith }
  }

  var openInTerminalCalledWith: (path: String, terminal: TerminalType)? {
    calls.withLock { $0.openInTerminalCalledWith }
  }

  var executeCommandCalledWith:
    (command: String, workingDirectory: String?, terminal: TerminalType)?
  {
    calls.withLock { $0.executeCommandCalledWith }
  }

  func launchApp(at path: String) async throws {
    calls.withLock { $0.launchAppCalledWith = path }
  }

  func openDirectory(_ path: String, editor: EditorType?) async throws {
    calls.withLock { $0.openDirectoryCalledWith = (path, editor) }
  }

  func openInTerminal(_ path: String, terminal: TerminalType) async throws {
    calls.withLock { $0.openInTerminalCalledWith = (path, terminal) }
  }

  func executeCommand(
    _ command: String, workingDirectory: String?, terminal: TerminalType
  ) async throws {
    calls.withLock {
      $0.executeCommandCalledWith = (command, workingDirectory, terminal)
    }
  }

  func availableEditors() -> [EditorInfo] {
    EditorType.allCases.map { editor in
      EditorInfo(
        id: editor,
        name: editor.rawValue,
        appName: "\(editor.rawValue).app",
        installed: true
      )
    }
  }

  func availableTerminals() -> [TerminalInfo] {
    TerminalType.allCases.map { terminal in
      TerminalInfo(
        id: terminal,
        name: terminal.rawValue,
        appName: "\(terminal.rawValue).app",
        installed: true
      )
    }
  }
}

@MainActor
private func waitUntil(
  timeout: Duration = .seconds(5),
  _ condition: () -> Bool
) async -> Bool {
  let clock = ContinuousClock()
  let deadline = clock.now.advanced(by: timeout)

  while clock.now < deadline {
    if condition() {
      return true
    }
    await Task.yield()
  }

  return condition()
}

@Suite("LaunchService モックの並行安全性")
struct MockLaunchServiceConcurrencyTests {
  @Test("呼び出し記録の並行読み書きでデータ競合を起こさない")
  func concurrentCallRecording() async {
    let service = MockLaunchService()

    await withTaskGroup(of: Void.self) { group in
      for index in 0..<100 {
        group.addTask {
          try? await service.openDirectory("/tmp/\(index)", editor: .vscode)
        }
        group.addTask {
          _ = service.openDirectoryCalledWith
        }
      }
    }

    #expect(service.openDirectoryCalledWith != nil)
  }
}

/// テスト用モック URLSession（アップデートチェック用）
private struct MockURLSession: URLSessionProtocol {
  let responseData: Data
  let statusCode: Int

  init(responseData: Data = "[]".data(using: .utf8)!, statusCode: Int = 200) {
    self.responseData = responseData
    self.statusCode = statusCode
  }

  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    let response = HTTPURLResponse(
      url: request.url!,
      statusCode: statusCode,
      httpVersion: nil,
      headerFields: nil
    )!
    return (responseData, response)
  }
}

// MARK: - テスト補助

@MainActor
private func makeTempSettingsManager() -> SettingsManager {
  let dir = FileManager.default.temporaryDirectory
    .appendingPathComponent("ignitero-coord-test-\(UUID().uuidString)")
  return SettingsManager(configDirectory: dir)
}

private func makeTempSelectionHistory() -> SelectionHistory {
  let path = FileManager.default.temporaryDirectory
    .appendingPathComponent("ignitero-history-test-\(UUID().uuidString).json").path
  return SelectionHistory(filePath: path)
}

/// 設定ウィンドウを実際には出さず、呼ばれた回数だけ数えるスパイ。
/// 本物の `SettingsWindowController` はテストのプロセスの活性化ポリシーを変えてしまう。
@MainActor
final class SpySettingsPresenter: SettingsPresenting {
  private(set) var presentCount = 0
  private(set) var closeCount = 0
  /// present() が呼ばれた時点でランチャーが表示中だったか
  private(set) var launcherVisibleAtPresent: [Bool] = []
  var isLauncherVisible: (() -> Bool)?
  var isOpen = false

  func present() {
    presentCount += 1
    launcherVisibleAtPresent.append(isLauncherVisible?() ?? false)
    isOpen = true
  }

  func close() {
    closeCount += 1
    isOpen = false
  }
}

@MainActor
private func makeCoordinator(
  settingsManager: SettingsManager? = nil,
  cacheDatabase: (any CacheDatabaseProtocol)? = nil,
  imeController: (any IMEControlling)? = nil,
  launchService: (any Launching)? = nil,
  appScanner: (any AppScannerProtocol)? = nil,
  directoryScanner: (any DirectoryScannerProtocol)? = nil,
  selectionHistory: SelectionHistory? = nil,
  urlSession: (any URLSessionProtocol)? = nil,
  settingsPresenter: (any SettingsPresenting)? = nil
) -> AppCoordinator {
  AppCoordinator(
    settingsManager: settingsManager ?? makeTempSettingsManager(),
    cacheDatabase: cacheDatabase ?? MockCacheDB(isEmpty: true),
    imeController: imeController ?? CoordinatorMockIMEController(),
    launchService: launchService ?? MockLaunchService(),
    appScanner: appScanner ?? MockAppScanner(),
    directoryScanner: directoryScanner ?? MockDirScanner(),
    selectionHistory: selectionHistory ?? makeTempSelectionHistory(),
    urlSession: urlSession ?? MockURLSession(),
    settingsPresenter: settingsPresenter ?? SpySettingsPresenter(),
    shortcutDebounceInterval: .zero
  )
}

/// ランチャーのキー監視へ渡すキーイベントを作る。
@MainActor
private func makeKeyEvent(
  characters: String, keyCode: UInt16, modifiers: NSEvent.ModifierFlags = [],
  isARepeat: Bool = false
) -> NSEvent? {
  NSEvent.keyEvent(
    with: .keyDown,
    location: .zero,
    modifierFlags: modifiers,
    timestamp: 0,
    windowNumber: 0,
    context: nil,
    characters: characters,
    charactersIgnoringModifiers: characters,
    isARepeat: isARepeat,
    keyCode: keyCode
  )
}

// MARK: - 初期化テスト

@Suite("AppCoordinator Initialization")
struct AppCoordinatorInitTests {

  @Test("All components are wired correctly")
  @MainActor
  func allComponentsWired() {
    let settings = makeTempSettingsManager()
    let mockDB = MockCacheDB()
    let mockIME = CoordinatorMockIMEController()
    let mockLaunch = MockLaunchService()
    let mockAppScanner = MockAppScanner()
    let mockDirScanner = MockDirScanner()
    let history = makeTempSelectionHistory()

    let coordinator = AppCoordinator(
      settingsManager: settings,
      cacheDatabase: mockDB,
      imeController: mockIME,
      launchService: mockLaunch,
      appScanner: mockAppScanner,
      directoryScanner: mockDirScanner,
      selectionHistory: history,
      urlSession: MockURLSession()
    )

    // コアサービスを確認する
    #expect(coordinator.settingsManager === settings)
    #expect(coordinator.selectionHistory === history)

    // UI コンポーネントの存在を確認する
    #expect(coordinator.windowManager.launcherPanel === coordinator.launcherPanel)
    #expect(coordinator.launcherViewModel.searchQuery == "")
    #expect(coordinator.settingsViewModel.settingsManager === settings)

    // アプリ層コーディネーターを確認する
    #expect(coordinator.globalShortcut.windowManager === coordinator.windowManager)
    #expect(coordinator.menuBarActions.windowManager === coordinator.windowManager)
    #expect(coordinator.menuBarActions.settingsManager === settings)
  }

  @Test("Default initialization succeeds")
  @MainActor
  func defaultInitializationSucceeds() {
    // ファイルシステムアクセスを避けるためモック DB を使う
    let coordinator = makeCoordinator()
    #expect(coordinator.launcherViewModel.searchQuery == "")
    #expect(coordinator.launcherViewModel.searchResults.isEmpty)
  }

  @Test("Launcher panel is configured on window manager")
  @MainActor
  func launcherPanelConfigured() {
    let coordinator = makeCoordinator()
    #expect(coordinator.windowManager.launcherPanel != nil)
    #expect(coordinator.windowManager.launcherPanel === coordinator.launcherPanel)
  }
}

// MARK: - 起動・終了テスト

@Suite("AppCoordinator Lifecycle")
struct AppCoordinatorLifecycleTests {

  @Test("start() runs without crash")
  @MainActor
  func startRunsWithoutCrash() async {
    let coordinator = makeCoordinator()
    await coordinator.start()
    // ここまで到達すれば start() はクラッシュせず完了している
    #expect(Bool(true))
  }

  @Test("start() loads settings")
  @MainActor
  func startLoadsSettings() async {
    let settings = makeTempSettingsManager()
    settings.settings.defaultTerminal = .iterm2
    try? settings.save()

    let coordinator = makeCoordinator(settingsManager: settings)
    await coordinator.start()

    #expect(coordinator.settingsManager.settings.defaultTerminal == .iterm2)
  }

  @Test("start() loads selection history")
  @MainActor
  func startLoadsSelectionHistory() async {
    let history = makeTempSelectionHistory()
    let testApp = AppItem(name: "TestApp", path: "/Applications/TestApp.app")
    history.record(keyword: "test", path: testApp.path)
    try? history.save()

    let coordinator = makeCoordinator(
      appScanner: MockAppScanner(apps: [testApp]),
      selectionHistory: history
    )
    await coordinator.start()

    #expect(coordinator.selectionHistory.allEntries.count == 1)
    #expect(coordinator.launcherViewModel.history.count == 1)
  }

  @Test("start() loads commands from settings into view model")
  @MainActor
  func startLoadsCommandsIntoViewModel() async {
    let settings = makeTempSettingsManager()
    settings.settings.customCommands = [
      CustomCommand(alias: "build", command: "make build")
    ]
    try? settings.save()

    let coordinator = makeCoordinator(settingsManager: settings)
    await coordinator.start()

    #expect(coordinator.launcherViewModel.commands.count == 1)
    #expect(coordinator.launcherViewModel.commands[0].alias == "build")
  }

  @Test("start() loads cached apps and directories through CacheDatabaseProtocol")
  @MainActor
  func startLoadsCachedItemsThroughProtocol() async {
    let settings = makeTempSettingsManager()
    settings.settings.cacheUpdate = CacheUpdateSettings(
      updateOnStartup: false,
      autoUpdateEnabled: false,
      autoUpdateIntervalHours: 6
    )
    try? settings.save()

    let mockDB = MockCacheDB(isEmpty: false)
    mockDB.loadedApps = [
      AppItem(name: "CachedApp", path: "/Applications/CachedApp.app")
    ]
    mockDB.loadedDirectories = [
      DirectoryItem(name: "cached-project", path: "/Users/dev/cached-project")
    ]

    let coordinator = makeCoordinator(
      settingsManager: settings,
      cacheDatabase: mockDB
    )
    await coordinator.start()

    #expect(mockDB.loadAppsCalled == true)
    #expect(mockDB.loadDirectoriesCalled == true)
    #expect(coordinator.launcherViewModel.apps.map(\.name) == ["CachedApp"])
    #expect(coordinator.launcherViewModel.directories.map(\.name) == ["cached-project"])
  }

  @Test("start() preserves command selection history")
  @MainActor
  func startPreservesCommandSelectionHistory() async throws {
    let settings = makeTempSettingsManager()
    let commandID = try #require(UUID(uuidString: "33333333-3333-3333-3333-333333333333"))
    let command = CustomCommand(id: commandID, alias: "build", command: "make build")
    settings.settings.customCommands = [command]
    try? settings.save()

    let history = makeTempSelectionHistory()
    history.record(keyword: "build", path: command.historyIdentifier)
    try? history.save()

    let coordinator = makeCoordinator(
      settingsManager: settings,
      selectionHistory: history
    )
    await coordinator.start()

    coordinator.launcherViewModel.searchQuery = ""
    coordinator.launcherViewModel.updateSearch()

    #expect(coordinator.selectionHistory.allEntries.count == 1)
    #expect(coordinator.launcherViewModel.searchResults.count == 1)
    #expect(coordinator.launcherViewModel.searchResults[0].kind == .command)
    #expect(coordinator.launcherViewModel.searchResults[0].name == "build")
  }

  @Test("shutdown() does not crash")
  @MainActor
  func shutdownDoesNotCrash() async {
    let coordinator = makeCoordinator()
    await coordinator.start()
    coordinator.shutdown()
    #expect(Bool(true))
  }

  @Test("shutdown() saves selection history")
  @MainActor
  func shutdownSavesHistory() async throws {
    let path = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-shutdown-history-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: path) }
    let history = SelectionHistory(filePath: path.path)
    let coordinator = makeCoordinator(selectionHistory: history)
    await coordinator.start()

    // 履歴を追加する
    history.record(keyword: "chrome", path: "/Applications/Chrome.app")

    coordinator.shutdown()

    let reloaded = SelectionHistory(filePath: path.path)
    try reloaded.load()
    #expect(reloaded.allEntries.count == 1)
    let entry = try #require(reloaded.allEntries.first)
    #expect(entry.keyword == "chrome")
    #expect(entry.selectedPath == "/Applications/Chrome.app")
    #expect(entry.count == 1)
  }

  @Test("終了時に外部で編集・削除した設定を上書きしない", arguments: [false, true])
  @MainActor
  func shutdownPreservesExternalSettingsChanges(deleted: Bool) async throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-shutdown-settings-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }
    let settings = SettingsManager(configDirectory: directory)
    try settings.save()
    let coordinator = makeCoordinator(settingsManager: settings)
    await coordinator.start()
    defer { coordinator.shutdown() }

    let path = directory.appendingPathComponent("settings.json")
    var externalSettings = settings.settings
    externalSettings.defaultTerminal = .warp
    let externalData = try JSONEncoder().encode(externalSettings)
    if deleted {
      try FileManager.default.removeItem(at: path)
    } else {
      try externalData.write(to: path, options: .atomic)
    }

    coordinator.shutdown()

    if deleted {
      #expect(!FileManager.default.fileExists(atPath: path.path))
    } else {
      #expect(try Data(contentsOf: path) == externalData)
    }
  }
}

// MARK: - 検索フローテスト

@Suite("AppCoordinator Search Flow")
struct AppCoordinatorSearchFlowTests {

  @Test("Search query updates search results")
  @MainActor
  func searchQueryUpdatesResults() async {
    let coordinator = makeCoordinator()

    // データを準備する
    coordinator.launcherViewModel.apps = [
      AppItem(name: "Safari", path: "/Applications/Safari.app"),
      AppItem(name: "Xcode", path: "/Applications/Xcode.app"),
    ]

    // 検索を実行する
    coordinator.launcherViewModel.searchQuery = "saf"
    coordinator.launcherViewModel.updateSearch()

    #expect(!coordinator.launcherViewModel.searchResults.isEmpty)
    #expect(coordinator.launcherViewModel.searchResults[0].name == "Safari")
  }

  @Test("Search with empty query returns no results")
  @MainActor
  func searchEmptyQueryReturnsNoResults() async {
    let coordinator = makeCoordinator()

    coordinator.launcherViewModel.apps = [
      AppItem(name: "Safari", path: "/Applications/Safari.app")
    ]

    coordinator.launcherViewModel.searchQuery = ""
    coordinator.launcherViewModel.updateSearch()

    #expect(coordinator.launcherViewModel.searchResults.isEmpty)
  }

  @Test("Calculator expression is evaluated")
  @MainActor
  func calculatorExpressionEvaluated() async {
    let coordinator = makeCoordinator()

    coordinator.launcherViewModel.searchQuery = "2 + 3"
    coordinator.launcherViewModel.updateSearch()

    #expect(coordinator.launcherViewModel.calculatorResult == "5")
  }

  @Test("Selection navigation works")
  @MainActor
  func selectionNavigationWorks() async {
    let coordinator = makeCoordinator()

    coordinator.launcherViewModel.apps = [
      AppItem(name: "Safari", path: "/Applications/Safari.app"),
      AppItem(name: "Slack", path: "/Applications/Slack.app"),
    ]

    coordinator.launcherViewModel.searchQuery = "s"
    coordinator.launcherViewModel.updateSearch()

    #expect(coordinator.launcherViewModel.selectedIndex == 0)

    coordinator.launcherViewModel.moveSelectionDown()
    #expect(coordinator.launcherViewModel.selectedIndex == 1)

    coordinator.launcherViewModel.moveSelectionUp()
    #expect(coordinator.launcherViewModel.selectedIndex == 0)
  }
}

// MARK: - 実行結果テスト

@Suite("AppCoordinator Execute Result")
struct AppCoordinatorExecuteResultTests {

  @Test("Execute app result launches app")
  @MainActor
  func executeAppResultLaunchesApp() async throws {
    let mockLaunch = MockLaunchService()
    let coordinator = makeCoordinator(launchService: mockLaunch)

    let result = SearchResult(
      appItem: AppItem(name: "Safari", path: "/Applications/Safari.app"),
      score: 0.0
    )

    coordinator.executeResult(result)

    // 非同期タスクの完了を待つ
    let completed = await waitUntil { mockLaunch.launchAppCalledWith != nil }
    #expect(completed)

    #expect(mockLaunch.launchAppCalledWith == "/Applications/Safari.app")
  }

  @Test("Execute command result executes command")
  @MainActor
  func executeCommandResultExecutesCommand() async throws {
    let mockLaunch = MockLaunchService()
    let settings = makeTempSettingsManager()
    settings.settings.defaultTerminal = .iterm2
    let coordinator = makeCoordinator(
      settingsManager: settings,
      launchService: mockLaunch
    )

    let cmd = CustomCommand(alias: "build", command: "make build", workingDirectory: "/project")
    let result = SearchResult(customCommand: cmd, score: 0.0)

    coordinator.executeResult(result)

    // 非同期タスクの完了を待つ
    let completed = await waitUntil { mockLaunch.executeCommandCalledWith != nil }
    #expect(completed)

    #expect(mockLaunch.executeCommandCalledWith?.command == "make build")
    #expect(mockLaunch.executeCommandCalledWith?.workingDirectory == "/project")
    #expect(mockLaunch.executeCommandCalledWith?.terminal == .iterm2)
  }

  @Test("Execute result records selection history")
  @MainActor
  func executeResultRecordsHistory() async {
    let history = makeTempSelectionHistory()
    let coordinator = makeCoordinator(
      launchService: MockLaunchService(),
      selectionHistory: history
    )

    coordinator.launcherViewModel.searchQuery = "safari"

    let result = SearchResult(
      appItem: AppItem(name: "Safari", path: "/Applications/Safari.app"),
      score: 0.0
    )

    coordinator.executeResult(result)

    #expect(history.allEntries.count == 1)
    #expect(history.allEntries[0].keyword == "safari")
    #expect(history.allEntries[0].selectedPath == "/Applications/Safari.app")
  }

  @Test("Execute result normalizes history keyword")
  @MainActor
  func executeResultNormalizesHistoryKeyword() async {
    let history = makeTempSelectionHistory()
    let coordinator = makeCoordinator(
      launchService: MockLaunchService(),
      selectionHistory: history
    )

    // 大文字・全角・前後空白を含む生クエリで実行する
    coordinator.launcherViewModel.searchQuery = " Ｘｃｏｄｅ "

    let result = SearchResult(
      appItem: AppItem(name: "Xcode", path: "/Applications/Xcode.app"),
      score: 0.0
    )

    coordinator.executeResult(result)

    // 検索時の比較（applyHistoryBoost）と一致させるため、履歴 keyword は正規化済み "xcode" で保存される
    #expect(history.allEntries.count == 1)
    #expect(history.allEntries[0].keyword == "xcode")
    #expect(history.allEntries[0].selectedPath == "/Applications/Xcode.app")
  }

  @Test("Execute command result records command history identifier")
  @MainActor
  func executeCommandResultRecordsCommandHistoryIdentifier() async throws {
    let history = makeTempSelectionHistory()
    let coordinator = makeCoordinator(
      launchService: MockLaunchService(),
      selectionHistory: history
    )
    let commandID = try #require(UUID(uuidString: "44444444-4444-4444-4444-444444444444"))
    let command = CustomCommand(id: commandID, alias: "build", command: "make build")

    coordinator.launcherViewModel.searchQuery = "build"
    coordinator.executeResult(SearchResult(customCommand: command, score: 0.0))

    #expect(history.allEntries.count == 1)
    #expect(history.allEntries[0].keyword == "build")
    #expect(history.allEntries[0].selectedPath == command.historyIdentifier)
  }

  @Test("Emoji 結果の実行は選択履歴に記録しない")
  @MainActor
  func executeEmojiResultDoesNotRecordHistory() async {
    let history = makeTempSelectionHistory()
    let coordinator = makeCoordinator(
      launchService: MockLaunchService(),
      selectionHistory: history
    )

    // emoji は keyword ごとに別の空パスエントリを作るため、記録すると履歴枠を圧迫する。
    // 一過性アクション（emoji/カラーピッカー/Web検索）は履歴に記録しないことを検証する。
    coordinator.launcherViewModel.searchQuery = "emoji cat"
    coordinator.executeResult(SearchResult(name: "Emoji ピッカー", kind: .emoji, score: -10))

    #expect(history.allEntries.isEmpty)
    #expect(coordinator.launcherViewModel.history.isEmpty)
  }

  @Test("Execute result clears search")
  @MainActor
  func executeResultClearsSearch() async {
    let coordinator = makeCoordinator(launchService: MockLaunchService())

    coordinator.launcherViewModel.searchQuery = "safari"
    coordinator.launcherViewModel.apps = [
      AppItem(name: "Safari", path: "/Applications/Safari.app")
    ]
    coordinator.launcherViewModel.updateSearch()

    let result = SearchResult(
      appItem: AppItem(name: "Safari", path: "/Applications/Safari.app"),
      score: 0.0
    )

    coordinator.executeResult(result)

    #expect(coordinator.launcherViewModel.searchQuery == "")
    #expect(coordinator.launcherViewModel.searchResults.isEmpty)
  }
}

// MARK: - ランチャー非表示テスト

@Suite("AppCoordinator Dismiss Launcher")
struct AppCoordinatorDismissLauncherTests {

  @Test("dismissLauncher clears search and hides window")
  @MainActor
  func dismissLauncherClearsAndHides() {
    let coordinator = makeCoordinator()

    // 先にランチャーを表示する
    coordinator.windowManager.showLauncher()
    #expect(coordinator.windowManager.isLauncherVisible == true)

    coordinator.launcherViewModel.searchQuery = "test"
    coordinator.dismissLauncher()

    #expect(coordinator.launcherViewModel.searchQuery == "")
    #expect(coordinator.windowManager.isLauncherVisible == false)
  }
}

// MARK: - ターミナル起動テスト

@Suite("AppCoordinator Open In Terminal")
struct AppCoordinatorOpenInTerminalTests {

  @Test("openInTerminal uses default terminal from settings")
  @MainActor
  func openInTerminalUsesDefaultTerminal() async throws {
    let mockLaunch = MockLaunchService()
    let settings = makeTempSettingsManager()
    settings.settings.defaultTerminal = .ghostty

    let coordinator = makeCoordinator(
      settingsManager: settings,
      launchService: mockLaunch
    )

    coordinator.openInTerminal("/Users/dev/project")

    // 非同期タスクの完了を待つ
    let completed = await waitUntil { mockLaunch.openInTerminalCalledWith != nil }
    #expect(completed)

    #expect(mockLaunch.openInTerminalCalledWith?.path == "/Users/dev/project")
    #expect(mockLaunch.openInTerminalCalledWith?.terminal == .ghostty)
  }
}

// MARK: - 設定連携テスト

@Suite("AppCoordinator Settings Integration")
struct AppCoordinatorSettingsIntegrationTests {

  @Test("Settings changes propagate to view model commands")
  @MainActor
  func settingsChangesPropagate() throws {
    let settings = makeTempSettingsManager()
    let coordinator = makeCoordinator(settingsManager: settings)

    // 初期状態では空
    #expect(coordinator.launcherViewModel.commands.isEmpty)

    // 設定経由でコマンドを追加する
    settings.settings.customCommands = [
      CustomCommand(alias: "deploy", command: "npm run deploy")
    ]

    // 再読み込みを実行する
    coordinator.reloadDataFromSettings()

    #expect(coordinator.launcherViewModel.commands.count == 1)
    #expect(coordinator.launcherViewModel.commands[0].alias == "deploy")
  }

  @Test("SettingsViewModel shares same SettingsManager")
  @MainActor
  func settingsViewModelSharesManager() {
    let settings = makeTempSettingsManager()
    let coordinator = makeCoordinator(settingsManager: settings)

    #expect(coordinator.settingsViewModel.settingsManager === settings)
    #expect(coordinator.menuBarActions.settingsManager === settings)
  }

  @Test("Default terminal change affects command execution")
  @MainActor
  func defaultTerminalChangeAffectsExecution() async throws {
    let mockLaunch = MockLaunchService()
    let settings = makeTempSettingsManager()
    settings.settings.defaultTerminal = .terminal

    let coordinator = makeCoordinator(
      settingsManager: settings,
      launchService: mockLaunch
    )

    // 設定経由で既定ターミナルを変更する
    settings.settings.defaultTerminal = .warp

    coordinator.openInTerminal("/test")

    let completed = await waitUntil { mockLaunch.openInTerminalCalledWith != nil }
    #expect(completed)

    #expect(mockLaunch.openInTerminalCalledWith?.terminal == .warp)
  }
}

// MARK: - キーボードショートカット連携テスト

@Suite("AppCoordinator Keyboard Shortcut Integration")
struct AppCoordinatorShortcutIntegrationTests {

  @Test("GlobalShortcutManager is wired to WindowManager")
  @MainActor
  func globalShortcutWiredToWindowManager() {
    let coordinator = makeCoordinator()

    // ショートカット管理は同じ WindowManager を使う
    #expect(coordinator.globalShortcut.windowManager === coordinator.windowManager)
  }

  @Test("Shortcut handler toggles launcher visibility")
  @MainActor
  func shortcutHandlerTogglesVisibility() {
    let coordinator = makeCoordinator()

    #expect(coordinator.windowManager.isLauncherVisible == false)

    // ショートカット押下をシミュレートする
    coordinator.globalShortcut.handleShortcut()

    #expect(coordinator.windowManager.isLauncherVisible == true)

    // もう一度トグルする
    coordinator.globalShortcut.handleShortcut()

    #expect(coordinator.windowManager.isLauncherVisible == false)
  }
}

// MARK: - メニューバー連携テスト

@Suite("AppCoordinator Menu Bar Integration")
struct AppCoordinatorMenuBarIntegrationTests {

  @Test("Menu bar showWindow shows launcher")
  @MainActor
  func menuBarShowWindow() {
    let coordinator = makeCoordinator()

    #expect(coordinator.windowManager.isLauncherVisible == false)

    coordinator.menuBarActions.showWindow()

    #expect(coordinator.windowManager.isLauncherVisible == true)
  }

  @Test("メニューバーの「設定…」は設定ウィンドウを開く")
  @MainActor
  func menuBarOpenSettingsPresentsSettings() {
    let spy = SpySettingsPresenter()
    let coordinator = makeCoordinator(settingsPresenter: spy)

    coordinator.menuBarActions.openSettings()

    #expect(spy.presentCount == 1)
  }

  @Test("設定を開く前にランチャーを閉じる（ランチャーが設定ウィンドウの上に残らない）")
  @MainActor
  func openSettingsDismissesLauncherFirst() {
    let spy = SpySettingsPresenter()
    let coordinator = makeCoordinator(settingsPresenter: spy)
    spy.isLauncherVisible = { [weak coordinator] in
      coordinator?.windowManager.isLauncherVisible ?? false
    }
    coordinator.launcherViewModel.searchQuery = "saf"
    coordinator.windowManager.showLauncher()
    #expect(coordinator.windowManager.isLauncherVisible)

    coordinator.openSettings()

    #expect(spy.presentCount == 1)
    #expect(spy.launcherVisibleAtPresent == [false])
    #expect(coordinator.windowManager.isLauncherVisible == false)
    #expect(coordinator.launcherViewModel.searchQuery == "")
  }

  @Test("設定を開くとピッカー表示中の状態も解除する")
  @MainActor
  func openSettingsClearsPickerState() {
    let spy = SpySettingsPresenter()
    let coordinator = makeCoordinator(settingsPresenter: spy)
    coordinator.windowManager.showPicker()

    coordinator.openSettings()

    #expect(coordinator.windowManager.isPickerVisible == false)
    #expect(spy.presentCount == 1)
  }

  @Test("ランチャーで ⌘, を押すと設定を開く")
  @MainActor
  func commandCommaInLauncherOpensSettings() throws {
    let spy = SpySettingsPresenter()
    let coordinator = makeCoordinator(settingsPresenter: spy)
    coordinator.windowManager.showLauncher()
    let event = try #require(makeKeyEvent(characters: ",", keyCode: 43, modifiers: .command))

    let consumed = coordinator.windowManager.onKeyEvent?(event)

    #expect(consumed == true)
    #expect(spy.presentCount == 1)
    #expect(coordinator.windowManager.isLauncherVisible == false)
  }

  @Test("⌘, の押しっぱなしでは開き直さない")
  @MainActor
  func repeatedCommandCommaIsConsumedWithoutReopening() throws {
    let spy = SpySettingsPresenter()
    let coordinator = makeCoordinator(settingsPresenter: spy)
    let event = try #require(
      makeKeyEvent(characters: ",", keyCode: 43, modifiers: .command, isARepeat: true))

    let consumed = coordinator.windowManager.onKeyEvent?(event)

    #expect(consumed == true)
    #expect(spy.presentCount == 0)
  }

  @Test("修飾キーなしのカンマや別の修飾キーとの組み合わせは検索欄へ渡す")
  @MainActor
  func commaWithoutCommandIsNotSettingsShortcut() throws {
    let spy = SpySettingsPresenter()
    let coordinator = makeCoordinator(settingsPresenter: spy)
    let plain = try #require(makeKeyEvent(characters: ",", keyCode: 43))
    let shifted = try #require(
      makeKeyEvent(characters: ",", keyCode: 43, modifiers: [.command, .shift]))
    let optioned = try #require(
      makeKeyEvent(characters: ",", keyCode: 43, modifiers: [.command, .option]))

    #expect(coordinator.windowManager.onKeyEvent?(plain) == false)
    #expect(coordinator.windowManager.onKeyEvent?(shifted) == false)
    #expect(coordinator.windowManager.onKeyEvent?(optioned) == false)
    #expect(spy.presentCount == 0)
  }

  @Test("⌘, はキーの位置ではなく入力文字で判定する")
  @MainActor
  func settingsShortcutUsesCharactersNotKeyCode() throws {
    // Dvorak ではキーコード 43 の位置に w がある。⌘W をランチャーの設定ショートカットにしない
    let dvorakW = try #require(makeKeyEvent(characters: "w", keyCode: 43, modifiers: .command))
    // 別の位置のキーでもカンマが入るなら設定を開く
    let comma = try #require(makeKeyEvent(characters: ",", keyCode: 13, modifiers: .command))

    #expect(AppCoordinator.isOpenSettingsShortcut(dvorakW) == false)
    #expect(AppCoordinator.isOpenSettingsShortcut(comma) == true)
  }

  @Test("Menu bar rebuildCache completes without error")
  @MainActor
  func menuBarRebuildCache() async {
    let coordinator = makeCoordinator()

    await coordinator.menuBarActions.rebuildCache()

    #expect(coordinator.menuBarActions.isRebuildingCache == false)
  }

  @Test("Menu items contain expected entries")
  @MainActor
  func menuItemsContainExpectedEntries() {
    let coordinator = makeCoordinator()
    let items = coordinator.menuBarActions.menuItems

    #expect(items.count == 6)
    #expect(items[0].id == "show-window")
    #expect(items[1].id == "rebuild-cache")
    #expect(items[2].id == "settings")
    #expect(items[3].id == "ai-usage")
    #expect(items[4].id == "capture-text")
    #expect(items[5].id == "quit")
  }
}

// MARK: - キャッシュブートストラップ連携テスト

@Suite("AppCoordinator Cache Bootstrap Integration")
struct AppCoordinatorCacheBootstrapTests {

  @Test("Cache bootstrap performs initial scan")
  @MainActor
  func cacheBootstrapPerformsInitialScan() async {
    let mockDB = MockCacheDB(isEmpty: true)
    let testApps = [
      AppItem(name: "Safari", path: "/Applications/Safari.app")
    ]
    let mockAppScanner = MockAppScanner(apps: testApps)

    let coordinator = makeCoordinator(
      cacheDatabase: mockDB,
      appScanner: mockAppScanner
    )

    await coordinator.cacheBootstrap.performInitialScan()

    #expect(mockDB.saveAppsCalled)
    #expect(mockDB.saveDirectoriesCalled)
  }

  @Test("Cache bootstrap auto-update starts when enabled")
  @MainActor
  func cacheBootstrapAutoUpdateStarts() async {
    let settings = makeTempSettingsManager()
    settings.settings.cacheUpdate.autoUpdateEnabled = true
    settings.settings.cacheUpdate.autoUpdateIntervalHours = 1

    let coordinator = makeCoordinator(settingsManager: settings)

    coordinator.cacheBootstrap.startAutoUpdate()

    #expect(coordinator.cacheBootstrap.autoUpdateTask != nil)

    coordinator.cacheBootstrap.stopAutoUpdate()
  }
}

// MARK: - 特殊キーアクションテスト

@Suite("AppCoordinator Special Key Actions")
struct AppCoordinatorSpecialKeyActionTests {

  @Test("Escape key triggers dismiss")
  @MainActor
  func escapeKeyTriggersDismiss() {
    let coordinator = makeCoordinator()

    let action = coordinator.launcherViewModel.handleSpecialKey(.escape, modifiers: [])

    #expect(action == .dismiss)
  }

  @Test("Enter key with results triggers execute")
  @MainActor
  func enterKeyWithResultsTriggersExecute() {
    let coordinator = makeCoordinator()

    coordinator.launcherViewModel.apps = [
      AppItem(name: "Safari", path: "/Applications/Safari.app")
    ]
    coordinator.launcherViewModel.searchQuery = "safari"
    coordinator.launcherViewModel.updateSearch()

    let action = coordinator.launcherViewModel.handleSpecialKey(.enter, modifiers: [])

    #expect(action == .execute)
  }

  @Test("Left arrow on directory triggers editor picker")
  @MainActor
  func leftArrowOnDirectoryTriggersEditorPicker() {
    let coordinator = makeCoordinator()

    coordinator.launcherViewModel.directories = [
      DirectoryItem(name: "project", path: "/Users/dev/project")
    ]
    coordinator.launcherViewModel.searchQuery = "project"
    coordinator.launcherViewModel.updateSearch()

    // ディレクトリ結果が選択されていることを確認する
    guard
      let firstResult = coordinator.launcherViewModel.searchResults.first,
      firstResult.kind == .directory
    else {
      // ディレクトリ結果がなければこのテストは終了する
      return
    }

    let action = coordinator.launcherViewModel.handleSpecialKey(.left, modifiers: [])

    #expect(action == .showEditorPicker)
  }

  @Test("Right arrow on directory triggers terminal open")
  @MainActor
  func rightArrowOnDirectoryTriggersTerminalOpen() {
    let coordinator = makeCoordinator()

    coordinator.launcherViewModel.directories = [
      DirectoryItem(name: "project", path: "/Users/dev/project")
    ]
    coordinator.launcherViewModel.searchQuery = "project"
    coordinator.launcherViewModel.updateSearch()

    guard
      let firstResult = coordinator.launcherViewModel.searchResults.first,
      firstResult.kind == .directory
    else {
      return
    }

    let action = coordinator.launcherViewModel.handleSpecialKey(.right, modifiers: [])

    #expect(action == .openInTerminal)
  }

  @Test("Cmd+Right arrow on directory triggers terminal picker")
  @MainActor
  func cmdRightArrowOnDirectoryTriggersTerminalPicker() {
    let coordinator = makeCoordinator()

    coordinator.launcherViewModel.directories = [
      DirectoryItem(name: "project", path: "/Users/dev/project")
    ]
    coordinator.launcherViewModel.searchQuery = "project"
    coordinator.launcherViewModel.updateSearch()

    guard
      let firstResult = coordinator.launcherViewModel.searchResults.first,
      firstResult.kind == .directory
    else {
      return
    }

    let action = coordinator.launcherViewModel.handleSpecialKey(.right, modifiers: .command)

    #expect(action == .showTerminalPicker)
  }
}

// MARK: - エディタ・ターミナルピッカー連携テスト

@Suite("AppCoordinator Picker Integration")
struct AppCoordinatorPickerIntegrationTests {

  @Test("EditorPickerPanel exists on coordinator")
  @MainActor
  func editorPickerPanelExists() {
    let coordinator = makeCoordinator()
    #expect(coordinator.editorPickerPanel.pickerState.availableEditors.count > 0)
  }

  @Test("TerminalPickerPanel exists on coordinator")
  @MainActor
  func terminalPickerPanelExists() {
    let coordinator = makeCoordinator()
    // TerminalPickerPanel は空の端末一覧で開始する
    #expect(coordinator.terminalPickerPanel.state.terminals.isEmpty)
  }

  @Test("showEditorPicker sets picker visible")
  @MainActor
  func showEditorPickerSetsPickerVisible() {
    let coordinator = makeCoordinator()

    coordinator.showEditorPicker(for: "/Users/dev/project")

    #expect(coordinator.windowManager.isPickerVisible == true)
  }

  @Test("showTerminalPicker sets picker visible")
  @MainActor
  func showTerminalPickerSetsPickerVisible() {
    let coordinator = makeCoordinator()

    coordinator.showTerminalPicker(for: "/Users/dev/project")

    #expect(coordinator.windowManager.isPickerVisible == true)
  }

  @Test("Execute emoji result sets picker visible")
  @MainActor
  func executeEmojiResultSetsPickerVisible() {
    let coordinator = makeCoordinator()

    // emoji 特殊アクションの実行で Emoji ピッカーが表示され picker 状態が立つ。
    // これを怠ると emoji 表示中の Option+Space で onCloseAllPickers が呼ばれず二重表示になる。
    coordinator.executeResult(SearchResult(name: "Emoji ピッカー", kind: .emoji, score: -10))

    #expect(coordinator.windowManager.isPickerVisible == true)
  }

  @Test("Emoji picker dismiss clears picker visible")
  @MainActor
  func emojiPickerDismissClearsPickerVisible() {
    let coordinator = makeCoordinator()

    coordinator.executeResult(SearchResult(name: "Emoji ピッカー", kind: .emoji, score: -10))
    #expect(coordinator.windowManager.isPickerVisible == true)

    // パネルを閉じると onDismiss 経由で picker 状態が解除される
    coordinator.emojiPickerPanel.dismissPanel()
    #expect(coordinator.windowManager.isPickerVisible == false)
  }
}

// MARK: - アップデートチェッカー連携テスト

@Suite("AppCoordinator Update Checker Integration")
struct AppCoordinatorUpdateCheckerTests {

  @Test("Update checker with no new version shows no banner")
  @MainActor
  func noNewVersionShowsNoBanner() async {
    let coordinator = makeCoordinator(urlSession: MockURLSession())

    await coordinator.start()

    // 空の releases 配列はアップデートなしを意味する
    #expect(coordinator.launcherViewModel.updateBannerVersion == nil)
  }

  @Test("Update banner can be shown")
  @MainActor
  func updateBannerCanBeShown() {
    let coordinator = makeCoordinator()

    coordinator.launcherViewModel.showUpdateBanner(version: "99.0.0")

    #expect(coordinator.launcherViewModel.shouldShowUpdateBanner == true)
    #expect(coordinator.launcherViewModel.updateBannerVersion == "99.0.0")
  }

  @Test("Update banner can be dismissed")
  @MainActor
  func updateBannerCanBeDismissed() {
    let coordinator = makeCoordinator()

    coordinator.launcherViewModel.showUpdateBanner(version: "99.0.0")
    coordinator.launcherViewModel.dismissUpdateBanner(version: "99.0.0")

    #expect(coordinator.launcherViewModel.shouldShowUpdateBanner == false)
  }
}

// MARK: - エンドツーエンドフローテスト

@Suite("AppCoordinator End-to-End Flows")
struct AppCoordinatorEndToEndFlowTests {

  @Test("Full launcher flow: search -> select -> execute")
  @MainActor
  func fullLauncherFlow() async throws {
    let mockLaunch = MockLaunchService()
    let history = makeTempSelectionHistory()
    let coordinator = makeCoordinator(
      launchService: mockLaunch,
      selectionHistory: history
    )

    // 1. アプリデータを準備する
    coordinator.launcherViewModel.apps = [
      AppItem(name: "Safari", path: "/Applications/Safari.app"),
      AppItem(name: "Xcode", path: "/Applications/Xcode.app"),
      AppItem(name: "Slack", path: "/Applications/Slack.app"),
    ]

    // 2. ランチャーを表示する
    coordinator.windowManager.showLauncher()
    #expect(coordinator.windowManager.isLauncherVisible == true)

    // 3. 検索クエリを入力する
    coordinator.launcherViewModel.searchQuery = "xco"
    coordinator.launcherViewModel.updateSearch()
    #expect(!coordinator.launcherViewModel.searchResults.isEmpty)
    #expect(coordinator.launcherViewModel.searchResults[0].name == "Xcode")

    // 4. 選択項目を実行する
    let selected = coordinator.launcherViewModel.confirmSelection()!
    coordinator.executeResult(selected)

    // 5. 非同期実行の完了を待つ
    let completed = await waitUntil { mockLaunch.launchAppCalledWith != nil }
    #expect(completed)

    // 6. アプリが起動されたことを確認する
    #expect(mockLaunch.launchAppCalledWith == "/Applications/Xcode.app")

    // 7. 検索状態がクリアされたことを確認する
    #expect(coordinator.launcherViewModel.searchQuery == "")

    // 8. 履歴が記録されたことを確認する
    #expect(history.allEntries.count == 1)
    #expect(history.allEntries[0].keyword == "xco")
  }

  @Test("Full directory flow: search -> right arrow -> terminal open")
  @MainActor
  func fullDirectoryTerminalFlow() async throws {
    let mockLaunch = MockLaunchService()
    let settings = makeTempSettingsManager()
    settings.settings.defaultTerminal = .iterm2

    let coordinator = makeCoordinator(
      settingsManager: settings,
      launchService: mockLaunch
    )

    // 1. ディレクトリデータを準備する
    coordinator.launcherViewModel.directories = [
      DirectoryItem(name: "my-project", path: "/Users/dev/my-project")
    ]

    // 2. ディレクトリを検索する
    coordinator.launcherViewModel.searchQuery = "my-proj"
    coordinator.launcherViewModel.updateSearch()

    guard
      let firstResult = coordinator.launcherViewModel.searchResults.first,
      firstResult.kind == .directory
    else {
      // ディレクトリ結果がなければこのテストは終了する
      return
    }

    // 3. 右矢印キー入力をシミュレートする
    let action = coordinator.launcherViewModel.handleSpecialKey(.right, modifiers: [])
    #expect(action == .openInTerminal)

    // 4. ターミナル起動を実行する
    coordinator.openInTerminal(firstResult.path)

    let completed = await waitUntil { mockLaunch.openInTerminalCalledWith != nil }
    #expect(completed)

    #expect(mockLaunch.openInTerminalCalledWith?.path == "/Users/dev/my-project")
    #expect(mockLaunch.openInTerminalCalledWith?.terminal == .iterm2)
  }

  @Test("Settings change reflects in search results")
  @MainActor
  func settingsChangeReflectsInSearch() async {
    let settings = makeTempSettingsManager()
    let coordinator = makeCoordinator(settingsManager: settings)

    // 初期状態ではコマンドがない
    #expect(coordinator.launcherViewModel.commands.isEmpty)

    // 設定経由でコマンドを追加する
    settings.settings.customCommands = [
      CustomCommand(alias: "deploy", command: "npm run deploy")
    ]
    coordinator.reloadDataFromSettings()

    // コマンドを検索する
    coordinator.launcherViewModel.searchQuery = "deploy"
    coordinator.launcherViewModel.updateSearch()

    #expect(!coordinator.launcherViewModel.searchResults.isEmpty)
    #expect(coordinator.launcherViewModel.searchResults[0].kind == .command)
    #expect(coordinator.launcherViewModel.searchResults[0].name == "deploy")
  }

  @Test("History boost affects search result ordering")
  @MainActor
  func historyBoostAffectsOrdering() async {
    let history = makeTempSelectionHistory()
    let coordinator = makeCoordinator(selectionHistory: history)

    // 2つのアプリを準備する
    coordinator.launcherViewModel.apps = [
      AppItem(name: "Safari", path: "/Applications/Safari.app"),
      AppItem(name: "Slack", path: "/Applications/Slack.app"),
    ]

    // キーワード "s" で Slack の履歴を記録する
    history.record(keyword: "s", path: "/Applications/Slack.app")
    history.record(keyword: "s", path: "/Applications/Slack.app")
    history.record(keyword: "s", path: "/Applications/Slack.app")
    coordinator.launcherViewModel.history = history.allEntries

    // "s" を検索する
    coordinator.launcherViewModel.searchQuery = "s"
    coordinator.launcherViewModel.updateSearch()

    // 履歴により Slack が先頭に来る
    #expect(!coordinator.launcherViewModel.searchResults.isEmpty)
    if coordinator.launcherViewModel.searchResults.count >= 2 {
      #expect(coordinator.launcherViewModel.searchResults[0].name == "Slack")
    }
  }
}

// MARK: - WindowManager 連携テスト

@Suite("AppCoordinator Window Manager Integration")
struct AppCoordinatorWindowManagerTests {

  @Test("Launcher can be hidden even when picker is visible")
  @MainActor
  func launcherCanBeHiddenWhenPickerVisible() {
    let coordinator = makeCoordinator()

    coordinator.windowManager.showLauncher()
    coordinator.windowManager.showPicker()

    // ピッカー表示中でもランチャーは隠せる（Tauri と同じフロー）
    coordinator.windowManager.hideLauncher()
    #expect(coordinator.windowManager.isLauncherVisible == false)
  }

  @Test("Window resize based on result count")
  @MainActor
  func windowResizeBasedOnResultCount() {
    let coordinator = makeCoordinator()

    let height0 = coordinator.windowManager.heightForContent(.init(resultCount: 0))
    let height5 = coordinator.windowManager.heightForContent(.init(resultCount: 5))
    let height100 = coordinator.windowManager.heightForContent(.init(resultCount: 100))

    #expect(height0 == WindowManager.minHeight)
    #expect(height5 > height0)
    #expect(height100 == WindowManager.maxHeight)
  }
}

// MARK: - エディタピッカー確定コールバックテスト

@Suite("AppCoordinator Editor Picker Selection")
struct AppCoordinatorEditorPickerSelectionTests {

  @Test("showEditorPicker の連続呼び出しでクラッシュしない")
  @MainActor
  func consecutiveShowEditorPickerDoesNotCrash() {
    let coordinator = makeCoordinator()

    coordinator.showEditorPicker(for: "/tmp/dir1")
    coordinator.showEditorPicker(for: "/tmp/dir2")
    coordinator.showEditorPicker(for: "/tmp/dir3")

    // クラッシュせずピッカーが表示されていることを確認
    #expect(coordinator.windowManager.isPickerVisible == true)
  }

  @Test("エディタ確定で openDirectory が呼ばれ、検索がクリアされる")
  @MainActor
  func editorSelectOpensDirectory() async throws {
    let launchService = MockLaunchService()
    let coordinator = makeCoordinator(launchService: launchService)

    coordinator.showEditorPicker(for: "/tmp/test")
    coordinator.launcherViewModel.searchQuery = "query"

    // Enter 確定相当の onSelect コールバックを発火する
    coordinator.editorPickerPanel.onSelect?(.vscode)

    // 非同期の openDirectory 完了をポーリングで待つ
    for _ in 0..<1000 where launchService.openDirectoryCalledWith == nil {
      await Task.yield()
    }
    #expect(launchService.openDirectoryCalledWith?.path == "/tmp/test")
    #expect(launchService.openDirectoryCalledWith?.editor == .vscode)
    #expect(coordinator.launcherViewModel.searchQuery.isEmpty)
  }

  @Test("dismissPanel で isPickerVisible が解除される")
  @MainActor
  func editorPickerDismissClearsPickerVisible() {
    let coordinator = makeCoordinator()

    coordinator.showEditorPicker(for: "/tmp/test")
    #expect(coordinator.windowManager.isPickerVisible == true)

    coordinator.editorPickerPanel.dismissPanel()

    #expect(coordinator.windowManager.isPickerVisible == false)
  }
}

// MARK: - 設定変更の反映テスト

@Suite("AppCoordinator Settings Change Propagation")
struct AppCoordinatorSettingsChangeTests {

  @Test("コマンド追加が即座にランチャーへ反映される")
  @MainActor
  func addCommandReflectsImmediately() async throws {
    let coordinator = makeCoordinator()
    await coordinator.start()

    try coordinator.settingsViewModel.addCommand(
      alias: "build", command: "make build", workingDirectory: nil)

    #expect(coordinator.launcherViewModel.commands.contains { $0.alias == "build" })
  }

  @Test("コマンド削除が即座にランチャーへ反映される")
  @MainActor
  func removeCommandReflectsImmediately() async throws {
    let coordinator = makeCoordinator()
    await coordinator.start()
    try coordinator.settingsViewModel.addCommand(
      alias: "build", command: "make build", workingDirectory: nil)

    try coordinator.settingsViewModel.removeCommand(at: 0)

    #expect(coordinator.launcherViewModel.commands.isEmpty)
  }

  @Test("ディレクトリ追加がキャッシュ再構築をトリガーする")
  @MainActor
  func addDirectoryTriggersCacheRebuild() async throws {
    let mockDB = MockCacheDB(isEmpty: true)
    let coordinator = makeCoordinator(cacheDatabase: mockDB)
    await coordinator.start()
    mockDB.saveAppsCalled = false

    try coordinator.settingsViewModel.addDirectory(
      path: "/tmp/projects", parentOpenMode: .finder, subdirsOpenMode: .editor,
      scanForApps: false)

    // cacheInvalidated は Task 経由で再構築するため完了をポーリングで待つ
    for _ in 0..<1000 where !mockDB.saveAppsCalled {
      await Task.yield()
    }
    #expect(mockDB.saveAppsCalled)
  }

  @Test("自動更新設定の変更がタイマーへ即時反映される")
  @MainActor
  func cacheUpdateSettingsRestartTimer() async throws {
    let coordinator = makeCoordinator()
    await coordinator.start()
    #expect(coordinator.cacheBootstrap.autoUpdateTask == nil)

    // 有効化 → タイマー起動
    try coordinator.settingsViewModel.setCacheUpdateSettings(
      CacheUpdateSettings(
        updateOnStartup: true, autoUpdateEnabled: true, autoUpdateIntervalHours: 6))
    #expect(coordinator.cacheBootstrap.autoUpdateTask != nil)

    // 無効化 → タイマー停止
    try coordinator.settingsViewModel.setCacheUpdateSettings(
      CacheUpdateSettings(
        updateOnStartup: true, autoUpdateEnabled: false, autoUpdateIntervalHours: 6))
    #expect(coordinator.cacheBootstrap.autoUpdateTask == nil)
  }

  @Test("スキャン完了でビューモデルへ再読込される（自動更新経路の配線）")
  @MainActor
  func scanCompletionReloadsViewModel() async throws {
    let mockDB = MockCacheDB(isEmpty: false)
    let app = AppItem(name: "Safari", path: "/Applications/Safari.app")
    let coordinator = makeCoordinator(
      cacheDatabase: mockDB, appScanner: MockAppScanner(apps: [app]))
    await coordinator.start()

    // スキャン後の load で返すアプリを差し替えて、再読込されたことを観測する
    mockDB.loadedApps = [app]
    coordinator.launcherViewModel.apps = []

    // 自動更新と同じ経路（runScan）で再構築する
    await coordinator.cacheBootstrap.rebuildCache()

    #expect(coordinator.launcherViewModel.apps.map(\.path) == [app.path])
  }

  @Test("バナー dismiss が dismissedVersion として永続化される")
  @MainActor
  func bannerDismissPersistsDismissedVersion() async throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-dismiss-settings-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }
    let settings = SettingsManager(configDirectory: directory)
    let coordinator = makeCoordinator(settingsManager: settings)
    await coordinator.start()

    coordinator.launcherViewModel.showUpdateBanner(version: "99.0.0")
    coordinator.launcherViewModel.dismissUpdateBanner(version: "99.0.0")

    #expect(settings.settings.updateCache?.dismissedVersion == "99.0.0")
    // 終了時保存に頼らず、閉じた直後にファイルへ反映されていることを確認する。
    let reloaded = SettingsManager(configDirectory: directory)
    try reloaded.load()
    #expect(reloaded.settings.updateCache?.dismissedVersion == "99.0.0")
  }

  @Test("再構築中の要求は再スキャンとして予約され、状態が固着しない")
  @MainActor
  func rebuildReentryIsSkipped() async throws {
    let mockDB = MockCacheDB(isEmpty: true)
    let coordinator = makeCoordinator(cacheDatabase: mockDB)
    await coordinator.start()

    // 並行で2回起動しても再構築は完了し、状態固着が起きない
    // （2 回目は捨てられず、1 回目の終了後の再スキャンとして予約される）
    mockDB.saveAppsCalled = false
    async let first: Void = coordinator.rebuildCacheAndReload()
    async let second: Void = coordinator.rebuildCacheAndReload()
    _ = await (first, second)

    #expect(mockDB.saveAppsCalled)
    #expect(coordinator.launcherViewModel.isScanning == false)
  }
}

@Suite("AppCoordinator 表示中の検索結果更新")
struct AppCoordinatorVisibleSearchRefreshTests {
  @Test("キャッシュ更新後は入力を変えずに最新の検索結果を表示する", arguments: ["sample", ""])
  @MainActor
  func cacheCompletionRefreshesResults(query: String) async {
    let oldApp = AppItem(name: "Sample Old", path: "/Applications/SampleOld.app")
    let newApp = AppItem(name: "Sample New", path: "/Applications/SampleNew.app")
    let database = MockCacheDB(isEmpty: false)
    database.loadedApps = [oldApp]
    let history = makeTempSelectionHistory()
    history.record(keyword: "sample", path: oldApp.path)
    history.record(keyword: "sample", path: newApp.path)
    let coordinator = makeCoordinator(
      cacheDatabase: database, appScanner: MockAppScanner(apps: [oldApp, newApp]),
      selectionHistory: history)
    await coordinator.start()
    defer {
      coordinator.windowManager.hideLauncher()
      coordinator.shutdown()
    }
    coordinator.windowManager.showLauncher()
    coordinator.launcherViewModel.searchQuery = query
    coordinator.launcherViewModel.updateSearch()
    #expect(coordinator.launcherViewModel.searchResults.map(\.path) == [oldApp.path])

    database.loadedApps = [newApp]
    await coordinator.cacheBootstrap.rebuildCache()

    #expect(coordinator.launcherViewModel.searchQuery == query)
    #expect(coordinator.launcherViewModel.searchResults.map(\.path) == [newApp.path])
    #expect(coordinator.launcherViewModel.confirmSelection()?.path == newApp.path)
  }

  @Test("表示中のコマンド追加・編集・削除が検索結果にも即時反映される")
  @MainActor
  func commandChangesRefreshResults() async throws {
    let coordinator = makeCoordinator()
    await coordinator.start()
    defer {
      coordinator.windowManager.hideLauncher()
      coordinator.shutdown()
    }
    coordinator.windowManager.showLauncher()
    coordinator.launcherViewModel.searchQuery = "build"
    coordinator.launcherViewModel.updateSearch()
    #expect(coordinator.launcherViewModel.searchResults.isEmpty)

    try coordinator.settingsViewModel.addCommand(
      alias: "build", command: "echo before", workingDirectory: nil)
    #expect(coordinator.launcherViewModel.confirmSelection()?.command == "echo before")

    var command = try #require(coordinator.settingsManager.settings.customCommands.first)
    command.command = "echo after"
    try coordinator.settingsViewModel.updateCommand(at: 0, command)
    #expect(coordinator.launcherViewModel.confirmSelection()?.command == "echo after")

    try coordinator.settingsViewModel.removeCommand(at: 0)
    #expect(coordinator.launcherViewModel.searchResults.isEmpty)
    #expect(coordinator.launcherViewModel.searchQuery == "build")
  }

  @Test("非表示中のデータ更新ではクリア済みの検索結果を復活させない")
  @MainActor
  func hiddenLauncherKeepsResultsCleared() async throws {
    let coordinator = makeCoordinator()
    await coordinator.start()
    defer { coordinator.shutdown() }
    coordinator.launcherViewModel.searchQuery = "build"
    coordinator.dismissLauncher()

    try coordinator.settingsViewModel.addCommand(
      alias: "build", command: "echo done", workingDirectory: nil)
    await coordinator.cacheBootstrap.rebuildCache()

    #expect(coordinator.launcherViewModel.searchQuery.isEmpty)
    #expect(coordinator.launcherViewModel.searchResults.isEmpty)
  }
}

// MARK: - ランチャー表示時の履歴反映

@Suite("AppCoordinator ランチャー表示時の履歴")
@MainActor
struct AppCoordinatorShowLauncherHistoryTests {

  /// 空クエリの検索結果 = 最近使った項目。SwiftUI の onChange は searchQuery が
  /// 既に空のときは発火しないため、表示時に明示的に検索しないと
  /// 「起動直後は履歴が出ず、一度入力して消したときだけ出る」という挙動になる。
  @Test("表示時に空クエリの検索が走り履歴が反映される")
  func showLauncherPopulatesRecentHistory() async {
    let history = makeTempSelectionHistory()
    history.record(keyword: "saf", path: "/Applications/Safari.app")

    let coordinator = makeCoordinator(selectionHistory: history)
    coordinator.launcherViewModel.apps = [
      AppItem(name: "Safari", path: "/Applications/Safari.app"),
      AppItem(name: "Mail", path: "/Applications/Mail.app"),
    ]
    coordinator.launcherViewModel.history = history.allEntries
    coordinator.launcherViewModel.clearSearch()
    #expect(coordinator.launcherViewModel.searchResults.isEmpty)

    // WindowManager が表示時に呼ぶコールバックを実行する
    coordinator.windowManager.onShowLauncher?()

    #expect(coordinator.launcherViewModel.searchQuery.isEmpty)
    #expect(!coordinator.launcherViewModel.searchResults.isEmpty)
    #expect(coordinator.launcherViewModel.searchResults.contains { $0.name == "Safari" })
  }

  @Test("履歴が無ければ結果は空のまま")
  func showLauncherWithoutHistoryKeepsResultsEmpty() async {
    let coordinator = makeCoordinator()
    coordinator.launcherViewModel.apps = [
      AppItem(name: "Safari", path: "/Applications/Safari.app")
    ]
    coordinator.launcherViewModel.history = []

    coordinator.windowManager.onShowLauncher?()

    #expect(coordinator.launcherViewModel.searchResults.isEmpty)
  }
}

// MARK: - ディレクトリの開き先（Finder 指定）

@Suite("AppCoordinator ディレクトリの開き先")
@MainActor
struct AppCoordinatorDirectoryOpenTargetTests {

  private func openDirectory(
    _ item: DirectoryItem, defaultEditor: EditorType = .cursor
  ) async -> (path: String, editor: EditorType?)? {
    let settings = makeTempSettingsManager()
    settings.settings.defaultEditor = defaultEditor
    let launchService = MockLaunchService()
    let coordinator = makeCoordinator(settingsManager: settings, launchService: launchService)

    coordinator.executeResult(SearchResult(directoryItem: item, score: 0))
    _ = await waitUntil { launchService.openDirectoryCalledWith != nil }
    return launchService.openDirectoryCalledWith
  }

  @Test("Finder 指定は editor: nil（Finder で開く）で渡す")
  func finderDirectoryOpensInFinder() async throws {
    let call = try #require(
      await openDirectory(DirectoryItem(name: "p", path: "/tmp/p", opensInFinder: true)))
    #expect(call.path == "/tmp/p")
    #expect(call.editor == nil)
  }

  @Test("エディタ未指定は既定エディタで開く")
  func unspecifiedEditorUsesDefault() async throws {
    let call = try #require(
      await openDirectory(DirectoryItem(name: "p", path: "/tmp/p"), defaultEditor: .zed))
    #expect(call.editor == .zed)
  }

  @Test("個別指定のエディタで開く")
  func explicitEditorIsUsed() async throws {
    let call = try #require(
      await openDirectory(DirectoryItem(name: "p", path: "/tmp/p", editor: "vscode")))
    #expect(call.editor == .vscode)
  }

  @Test("未知のエディタ指定は既定エディタで開く")
  func unknownEditorFallsBackToDefault() async throws {
    let call = try #require(
      await openDirectory(
        DirectoryItem(name: "p", path: "/tmp/p", editor: "no-such-editor"), defaultEditor: .zed))
    #expect(call.editor == .zed)
  }
}

// MARK: - 設定ファイルの読込失敗時の保護

@Suite("AppCoordinator 設定の読込失敗時")
@MainActor
struct AppCoordinatorSettingsLoadFailureTests {

  /// settings.json の代わりに同名ディレクトリを置き、I/O エラーで読めない状態にする
  private func makeUnreadableSettingsManager() throws -> SettingsManager {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("ignitero-coord-unreadable-\(UUID().uuidString)")
    try FileManager.default.createDirectory(
      at: dir.appendingPathComponent("settings.json"), withIntermediateDirectories: true)
    return SettingsManager(configDirectory: dir)
  }

  @Test("既定設定でスキャンしてキャッシュを置き換えず、登録ディレクトリとコマンドの履歴も消さない")
  func startKeepsCacheAndHistoryWhenSettingsCannotBeRead() async throws {
    let settings = try makeUnreadableSettingsManager()
    // キャッシュが空なので、通常なら起動時に必ずスキャンして保存する
    let mockDB = MockCacheDB(isEmpty: true)
    let history = makeTempSelectionHistory()
    history.record(keyword: "proj", path: "/Users/dev/project")
    history.record(keyword: "dev", path: "command://abc-123")

    let coordinator = makeCoordinator(
      settingsManager: settings, cacheDatabase: mockDB, selectionHistory: history)
    await coordinator.start()

    #expect(settings.loadFailed)
    #expect(mockDB.saveAppsCalled == false)
    #expect(mockDB.saveDirectoriesCalled == false)
    let paths = Set(history.allEntries.map(\.selectedPath))
    #expect(paths.contains("/Users/dev/project"))
    #expect(paths.contains("command://abc-123"))
  }

  @Test("手動の再構築も既存キャッシュを保持する")
  func rebuildKeepsCacheWhenSettingsCannotBeRead() async throws {
    let settings = try makeUnreadableSettingsManager()
    let mockDB = MockCacheDB(isEmpty: false)
    let coordinator = makeCoordinator(settingsManager: settings, cacheDatabase: mockDB)
    await coordinator.start()

    await coordinator.rebuildCacheAndReload()

    #expect(mockDB.saveAppsCalled == false)
    #expect(coordinator.launcherViewModel.isScanning == false)
  }
}

// MARK: - 履歴 purge の判定

@Suite("AppCoordinator 読めない登録ディレクトリの履歴保護")
struct AppCoordinatorUnverifiedRootTests {

  private func entries(_ paths: [String]) -> [SelectionHistoryEntry] {
    paths.map { SelectionHistoryEntry(keyword: "k", selectedPath: $0) }
  }

  @Test("キャッシュに配下の項目が無い登録ディレクトリの履歴は残す（外付けドライブ未接続など）")
  func historyUnderRootWithoutCachedItemsIsProtected() {
    let protected = AppCoordinator.historyPathsUnderUnverifiedRoots(
      registeredRoots: ["/Volumes/External/Projects/"],
      cachedPaths: ["/Applications/Safari.app", "/Users/dev/other"],
      history: entries([
        "/Volumes/External/Projects/app",
        "/Volumes/External/Projects",
        "/Volumes/External/ProjectsArchive/x",
        "/Users/dev/deleted",
      ]))

    #expect(protected == ["/Volumes/External/Projects/app", "/Volumes/External/Projects"])
  }

  @Test("キャッシュに配下の項目がある登録ディレクトリは保護しない（削除済みの子は消してよい）")
  func historyUnderVerifiedRootIsNotProtected() {
    let protected = AppCoordinator.historyPathsUnderUnverifiedRoots(
      registeredRoots: ["/Users/dev/projects"],
      cachedPaths: ["/Users/dev/projects", "/Users/dev/projects/alive"],
      history: entries(["/Users/dev/projects/deleted", "/Users/dev/projects/alive"]))

    #expect(protected.isEmpty)
  }

  @Test("登録ディレクトリが無ければ何も保護しない")
  func noRegisteredRootsProtectsNothing() {
    let protected = AppCoordinator.historyPathsUnderUnverifiedRoots(
      registeredRoots: [],
      cachedPaths: [],
      history: entries(["/anything"]))

    #expect(protected.isEmpty)
  }

  @Test("親の一覧に名前だけ載った登録ディレクトリは中身を確認できていない")
  func nestedRootListedByItsParentKeepsHistory() async throws {
    var fs = MockFileSystemProvider()
    fs.directoryContents["/Projects"] = ["Work", "WorkArchive"]
    fs.directoryFlags = ["/Projects/Work", "/Projects/WorkArchive"]
    let roots = ["/Projects", "/Projects/Work"]
    let scanner = DirectoryScanner(fileSystemProvider: fs)
    // 親の一覧には Work が載るが、Work 自体の列挙は失敗する。
    let scan = try await scanner.scan(
      directories: roots.map {
        RegisteredDirectory(
          path: $0, parentOpenMode: .none, subdirsOpenMode: .finder, scanForApps: false)
      })
    #expect(scan.directories.map(\.path) == ["/Projects/Work", "/Projects/WorkArchive"])
    let protected = AppCoordinator.historyPathsUnderUnverifiedRoots(
      registeredRoots: roots,
      cachedPaths: scan.directories.map(\.path),
      history: entries(["/Projects/Work/report", "/Projects/deleted"]))

    #expect(protected == ["/Projects/Work/report"])
  }

  @Test("ルート / の登録はキャッシュに何かあれば確認済みとみなす")
  func rootSlashIsVerifiedByAnyCachedItem() {
    let protected = AppCoordinator.historyPathsUnderUnverifiedRoots(
      registeredRoots: ["/"],
      cachedPaths: ["/Applications/Safari.app"],
      history: entries(["/Users/dev/x"]))

    #expect(protected.isEmpty)
  }

  @Test("読めない登録ディレクトリの配下の履歴は起動時の purge で消えない")
  @MainActor
  func startDoesNotPurgeHistoryUnderUnreadableRoot() async throws {
    let settings = makeTempSettingsManager()
    settings.settings.registeredDirectories = [
      RegisteredDirectory(
        path: "/Volumes/External/Projects", parentOpenMode: .editor, subdirsOpenMode: .editor,
        scanForApps: false)
    ]
    // start() は設定ファイルを読み直すため、登録ディレクトリを保存しておく
    try settings.save()
    let history = makeTempSelectionHistory()
    history.record(keyword: "p", path: "/Volumes/External/Projects/app")
    history.record(keyword: "g", path: "/Users/dev/gone")

    // スキャナは読めない登録ディレクトリを丸ごと飛ばすため、配下は何も返らない
    let coordinator = makeCoordinator(
      settingsManager: settings, cacheDatabase: MockCacheDB(isEmpty: true),
      selectionHistory: history)
    await coordinator.start()

    let paths = Set(history.allEntries.map(\.selectedPath))
    #expect(paths.contains("/Volumes/External/Projects/app"))
    // 登録ディレクトリと無関係で存在しない項目は従来どおり消す
    #expect(!paths.contains("/Users/dev/gone"))
  }
}

// MARK: - カラーピッカーの HEX 変換

@Suite("AppCoordinator カラーピッカーの HEX 変換")
struct AppCoordinatorHexStringTests {

  @Test("8bit 値は四捨五入する（sRGB 変換の誤差で 1 小さくならない）")
  func roundsInsteadOfTruncating() {
    // 11/255 を色空間変換すると 10.99999… になる。切り捨てでは #0A になっていた
    let almostEleven = CGFloat(11) / 255 - 0.000_003
    #expect(AppCoordinator.hexString(red: almostEleven, green: 0, blue: 0) == "#0B0000")
  }

  @Test("端の値と中間値")
  func boundaryValues() {
    #expect(AppCoordinator.hexString(red: 0, green: 0, blue: 0) == "#000000")
    #expect(AppCoordinator.hexString(red: 1, green: 1, blue: 1) == "#FFFFFF")
    #expect(AppCoordinator.hexString(red: 0.5, green: 0.5, blue: 0.5) == "#808080")
  }

  @Test("範囲外と NaN は 0〜255 に収める（停止しない）")
  func outOfRangeAndNaNAreClamped() {
    #expect(AppCoordinator.hexString(red: -0.2, green: 1.4, blue: .nan) == "#00FF00")
  }

  @Test("8bit の全値が往復で一致する")
  func everyByteRoundTrips() {
    for value in 0...255 {
      let component = CGFloat(value) / 255
      let expected = String(format: "#%02X%02X%02X", value, value, value)
      #expect(
        AppCoordinator.hexString(red: component, green: component, blue: component) == expected)
    }
  }
}
