import Foundation
import KeyboardShortcuts
import Testing

@testable import IgniteroCore

// MARK: - IMEコントローラーのモック

@MainActor
final class MockIMEController: IMEControlling, @unchecked Sendable {
  private(set) var switchToASCIICallCount = 0

  nonisolated func switchToASCII() {
    // テストではGlobalShortcutManagerを介して@MainActorコンテキストから呼び出すため、
    // 単純なカウンターで呼び出し回数を追跡する。
    MainActor.assumeIsolated {
      switchToASCIICallCount += 1
    }
  }
}

// MARK: - KeyboardShortcuts.Name テスト

@Suite("KeyboardShortcuts.Name Extension")
struct KeyboardShortcutsNameTests {

  @Test func toggleLauncherNameExists() {
    let name = KeyboardShortcuts.Name.toggleLauncher
    #expect(name.rawValue == "toggleLauncher")
  }

  @Test func toggleLauncherHasInitialShortcut() {
    let name = KeyboardShortcuts.Name.toggleLauncher
    #expect(name.initialShortcut != nil)
  }

  @Test func toggleLauncherInitialShortcutIsOptionSpace() {
    let name = KeyboardShortcuts.Name.toggleLauncher
    guard let shortcut = name.initialShortcut else {
      Issue.record("Initial shortcut should not be nil")
      return
    }
    #expect(shortcut.key == .space)
    #expect(shortcut.modifiers == .option)
  }
}

// MARK: - GlobalShortcutManager 初期化 テスト

@Suite("GlobalShortcutManager Initialization")
struct GlobalShortcutManagerInitTests {

  @MainActor
  @Test func canBeCreatedWithDependencies() {
    let windowManager = WindowManager()
    let imeController = MockIMEController()
    let manager = GlobalShortcutManager(
      windowManager: windowManager,
      imeController: imeController,
      debounceInterval: .zero
    )
    #expect(type(of: manager) == GlobalShortcutManager.self)
  }

  @MainActor
  @Test func hasWindowManagerReference() {
    let windowManager = WindowManager()
    let imeController = MockIMEController()
    let manager = GlobalShortcutManager(
      windowManager: windowManager,
      imeController: imeController,
      debounceInterval: .zero
    )
    #expect(manager.windowManager === windowManager)
  }
}

// MARK: - GlobalShortcutManager再登録のテスト

@Suite("GlobalShortcutManager Reregister")
struct GlobalShortcutManagerReregisterTests {

  @MainActor
  @Test func reregisterCallsTeardownAndSetup() {
    let windowManager = WindowManager()
    let imeController = MockIMEController()
    let manager = GlobalShortcutManager(
      windowManager: windowManager,
      imeController: imeController,
      debounceInterval: .zero
    )

    // セットアップ→再登録の後もhandleShortcutが動作すること
    manager.setup()
    manager.reregister()
    manager.handleShortcut()

    #expect(windowManager.isLauncherVisible == true)
    manager.teardown()
  }

  @MainActor
  @Test func reregisterWithoutPriorSetup() {
    let windowManager = WindowManager()
    let imeController = MockIMEController()
    let manager = GlobalShortcutManager(
      windowManager: windowManager,
      imeController: imeController,
      debounceInterval: .zero
    )

    // 事前のセットアップなしで再登録してもクラッシュせず、その後も動作すること
    manager.reregister()
    manager.handleShortcut()

    #expect(windowManager.isLauncherVisible == true)
    manager.teardown()
  }
}

// MARK: - GlobalShortcutManager表示切替とIMEロジックのテスト

@Suite("GlobalShortcutManager Toggle + IME Logic")
struct GlobalShortcutManagerToggleIMETests {

  @MainActor
  @Test func handleShortcutTogglesToVisible() {
    let windowManager = WindowManager()
    let imeController = MockIMEController()
    let manager = GlobalShortcutManager(
      windowManager: windowManager,
      imeController: imeController,
      debounceInterval: .zero
    )
    #expect(windowManager.isLauncherVisible == false)

    manager.handleShortcut()

    #expect(windowManager.isLauncherVisible == true)
  }

  @MainActor
  @Test func handleShortcutCallsSwitchToASCIIWhenBecomingVisible() {
    let windowManager = WindowManager()
    let imeController = MockIMEController()
    let manager = GlobalShortcutManager(
      windowManager: windowManager,
      imeController: imeController,
      debounceInterval: .zero
    )

    manager.handleShortcut()

    #expect(windowManager.isLauncherVisible == true)
    #expect(imeController.switchToASCIICallCount == 1)
  }

  @MainActor
  @Test func handleShortcutDoesNotCallSwitchToASCIIWhenHiding() {
    let windowManager = WindowManager()
    let imeController = MockIMEController()
    let manager = GlobalShortcutManager(
      windowManager: windowManager,
      imeController: imeController,
      debounceInterval: .zero
    )

    // 1回目の切り替え: 表示（switchToASCIIを呼び出す）
    manager.handleShortcut()
    #expect(imeController.switchToASCIICallCount == 1)

    // 2回目の切り替え: 非表示（switchToASCIIを再度呼び出さない）
    manager.handleShortcut()
    #expect(windowManager.isLauncherVisible == false)
    #expect(imeController.switchToASCIICallCount == 1)
  }

  @MainActor
  @Test func handleShortcutMultipleToggles() {
    let windowManager = WindowManager()
    let imeController = MockIMEController()
    let manager = GlobalShortcutManager(
      windowManager: windowManager,
      imeController: imeController,
      debounceInterval: .zero
    )

    // 切り替え1: 表示→switchToASCIIを呼び出す（count=1）
    manager.handleShortcut()
    #expect(windowManager.isLauncherVisible == true)
    #expect(imeController.switchToASCIICallCount == 1)

    // 切り替え2: 非表示→switchToASCIIを呼び出さない（count=1）
    manager.handleShortcut()
    #expect(windowManager.isLauncherVisible == false)
    #expect(imeController.switchToASCIICallCount == 1)

    // 切り替え3: 表示→switchToASCIIを呼び出す（count=2）
    manager.handleShortcut()
    #expect(windowManager.isLauncherVisible == true)
    #expect(imeController.switchToASCIICallCount == 2)

    // 切り替え4: 非表示→switchToASCIIを呼び出さない（count=2）
    manager.handleShortcut()
    #expect(windowManager.isLauncherVisible == false)
    #expect(imeController.switchToASCIICallCount == 2)
  }
}

// MARK: - 登録失敗からの復旧

@Suite("GlobalShortcutManager 登録失敗からの復旧", .serialized)
@MainActor
struct GlobalShortcutRecoveryTests {
  @Test("不正な保存値や未設定から設定変更で登録を再試行する", arguments: [false, true])
  func correctedShortcutIsReloaded(wasMissing: Bool) async throws {
    let center = NotificationCenter()
    var providerCalls = 0
    var shortcut: KeyboardShortcuts.Shortcut? =
      wasMissing ? nil : .init(carbonKeyCode: -1, carbonModifiers: 0)
    let manager = GlobalShortcutManager(
      windowManager: WindowManager(), imeController: MockIMEController(),
      notificationCenter: center,
      shortcutProvider: {
        providerCalls += 1
        return shortcut
      })
    defer { manager.teardown() }
    manager.setup()
    #expect(providerCalls == 1)

    // 実際の保存設定を変えず、専用の通知センターで設定変更を再現する。
    shortcut = .init(.f19, modifiers: [.control, .option, .command])
    center.post(
      name: .init("KeyboardShortcuts_shortcutByNameDidChange"), object: nil,
      userInfo: ["name": KeyboardShortcuts.Name.toggleLauncher])
    let deadline = ContinuousClock.now + .seconds(10)
    while providerCalls < 2, ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(10))
    }
    // SwiftPM のテストプロセスでは Carbon 登録が拒否されるため、設定の再取得を検証する。
    #expect(providerCalls == 2)

    shortcut = .init(carbonKeyCode: -1, carbonModifiers: 0)
    center.post(
      name: .init("KeyboardShortcuts_shortcutByNameDidChange"), object: nil,
      userInfo: ["name": KeyboardShortcuts.Name.toggleLauncher])
    let invalidDeadline = ContinuousClock.now + .seconds(10)
    while providerCalls < 3, ContinuousClock.now < invalidDeadline {
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(providerCalls == 3)
  }

  @Test("破棄後は設定変更通知で再登録しない")
  func teardownStopsObservingChanges() async throws {
    let center = NotificationCenter()
    var providerCalls = 0
    let manager = GlobalShortcutManager(
      windowManager: WindowManager(), imeController: MockIMEController(),
      notificationCenter: center,
      shortcutProvider: {
        providerCalls += 1
        return .init(.f19, modifiers: [.control, .option, .command])
      })
    defer { manager.teardown() }
    manager.setup()
    center.post(
      name: .init("KeyboardShortcuts_shortcutByNameDidChange"), object: nil,
      userInfo: ["name": KeyboardShortcuts.Name.toggleLauncher])
    manager.teardown()
    center.post(
      name: .init("KeyboardShortcuts_shortcutByNameDidChange"), object: nil,
      userInfo: ["name": KeyboardShortcuts.Name.toggleLauncher])
    // 破棄前に届いて次の MainActor タスクへ渡った通知も、破棄後は再登録しない。
    try await Task.sleep(for: .milliseconds(50))
    #expect(providerCalls == 1)
  }
}

// MARK: - ホットキー登録値の変換

@Suite("GlobalShortcutManager ホットキー登録値")
struct GlobalShortcutHotKeyParameterTests {

  @Test("既定の Option+Space はそのまま Carbon の値になる")
  func validShortcutConverts() throws {
    let shortcut = KeyboardShortcuts.Shortcut(.space, modifiers: [.option])
    let parameters = try #require(GlobalShortcutManager.carbonHotKeyParameters(for: shortcut))
    #expect(parameters.keyCode == UInt32(shortcut.carbonKeyCode))
    #expect(parameters.modifiers == UInt32(shortcut.carbonModifiers))
  }

  /// UserDefaults の値が壊れて負になっていても、起動時の登録で停止しない。
  /// 修飾キーは KeyboardShortcuts の初期化時に正規化されるため、範囲外になり得るのはキーコードだけ。
  @Test(
    "UInt32 に収まらないキーコードは登録しない（nil）",
    arguments: [(-1, 2048), (Int.min, 0), (Int.max, 256)])
  func invalidValuesAreRejected(keyCode: Int, modifiers: Int) {
    let shortcut = KeyboardShortcuts.Shortcut(carbonKeyCode: keyCode, carbonModifiers: modifiers)
    #expect(GlobalShortcutManager.carbonHotKeyParameters(for: shortcut) == nil)
  }
}
