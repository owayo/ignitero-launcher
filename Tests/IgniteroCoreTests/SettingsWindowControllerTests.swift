import AppKit
import Foundation
import Testing

@testable import IgniteroCore

// MARK: - テスト補助

/// `NSApplication` の代わりに、活性化ポリシーとアクティブ化の要求を記録するスパイ。
@MainActor
private final class ApplicationSpy: ApplicationActivating {
  enum Event: Equatable {
    case regular
    case accessory
    case activate
    case unhide
  }

  var activationPolicy: NSApplication.ActivationPolicy = .accessory
  var isActive = false
  var isHidden = false
  /// false にすると setActivationPolicy が失敗する
  var allowsPolicyChange = true
  private(set) var events: [Event] = []

  func setActivationPolicy(_ policy: NSApplication.ActivationPolicy) -> Bool {
    switch policy {
    case .regular: events.append(.regular)
    case .accessory: events.append(.accessory)
    default: break
    }
    guard allowsPolicyChange else { return false }
    activationPolicy = policy
    return true
  }

  func activate() {
    events.append(.activate)
  }

  func unhideWithoutActivation() {
    events.append(.unhide)
    isHidden = false
  }
}

/// 予約された処理を手で流すスケジューラー。
@MainActor
private final class ManualScheduler {
  private var operations: [@MainActor @Sendable () -> Void] = []
  var pendingCount: Int { operations.count }

  func schedule(_ operation: @escaping @MainActor @Sendable () -> Void) {
    operations.append(operation)
  }

  func runAll() {
    let current = operations
    operations.removeAll()
    for operation in current { operation() }
  }
}

/// 画面に出さないよう、カーソルのある画面として返す画面外の領域。
private let offscreenVisibleFrame = NSRect(x: -20_000, y: -20_000, width: 1_440, height: 900)

/// 手前に出しても画面内へ寄せられないウィンドウ。テスト中に設定ウィンドウを画面に出さない。
private final class UnconstrainedWindow: NSWindow {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

@MainActor
private func makeSettingsViewModel() -> SettingsViewModel {
  let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent("ignitero-settings-window-test-\(UUID().uuidString)")
  return SettingsViewModel(settingsManager: SettingsManager(configDirectory: directory))
}

@MainActor
private func makeController(
  application: ApplicationSpy,
  scheduler: ManualScheduler,
  directoryChooser: DirectoryChooser = DirectoryChooser()
) -> SettingsWindowController {
  SettingsWindowController(
    viewModel: makeSettingsViewModel(),
    application: application,
    directoryChooser: directoryChooser,
    frameAutosaveName: nil,
    pointerScreenFrame: { offscreenVisibleFrame },
    schedule: { scheduler.schedule($0) },
    windowFactory: { contentRect, styleMask in
      UnconstrainedWindow(
        contentRect: contentRect, styleMask: styleMask, backing: .buffered, defer: true)
    }
  )
}

// MARK: - 活性化ポリシー

@Suite("設定を開いている間の活性化ポリシー")
@MainActor
struct SettingsActivationSessionTests {

  @Test("regular に変えてからアクティブ化を要求する")
  func switchesToRegularBeforeActivation() {
    let app = ApplicationSpy()
    let session = SettingsActivationSession(application: app)

    session.begin()
    session.requestActivation()

    #expect(app.events == [.regular, .activate])
    #expect(session.isOpen)
  }

  @Test("開き直してもポリシーを切り替え直さない")
  func repeatedBeginKeepsSinglePolicyChange() {
    let app = ApplicationSpy()
    let session = SettingsActivationSession(application: app)

    session.begin()
    session.begin()

    #expect(app.events == [.regular])
  }

  @Test("既にアクティブならアクティブ化を要求しない")
  func skipsActivationWhenAlreadyActive() {
    let app = ApplicationSpy()
    app.isActive = true
    let session = SettingsActivationSession(application: app)

    session.begin()
    session.requestActivation()

    #expect(app.events == [.regular])
  }

  @Test("閉じ終えたら accessory に戻す")
  func restoresAccessoryAfterClose() throws {
    let app = ApplicationSpy()
    let session = SettingsActivationSession(application: app)

    session.begin()
    let id = try #require(session.prepareClose())
    #expect(app.activationPolicy == .regular)
    session.finishClose(id)

    #expect(app.events == [.regular, .accessory])
    #expect(app.activationPolicy == .accessory)
    #expect(session.isOpen == false)
  }

  @Test("閉じた直後に開き直したら、古い復帰を適用しない")
  func staleCloseIsIgnoredAfterReopen() throws {
    let app = ApplicationSpy()
    let session = SettingsActivationSession(application: app)

    session.begin()
    let oldID = try #require(session.prepareClose())
    session.begin()
    session.finishClose(oldID)

    #expect(session.isOpen)
    #expect(app.activationPolicy == .regular)
    #expect(app.events == [.regular])
  }

  @Test("元から regular なら変えず、閉じても戻さない")
  func leavesExistingRegularPolicyAlone() throws {
    let app = ApplicationSpy()
    app.activationPolicy = .regular
    let session = SettingsActivationSession(application: app)

    session.begin()
    let id = try #require(session.prepareClose())
    session.finishClose(id)

    #expect(app.events.isEmpty)
    #expect(app.activationPolicy == .regular)
  }

  @Test("regular に変えられなくても、アクティブ化の要求は続ける")
  func continuesWhenPolicyChangeFails() {
    let app = ApplicationSpy()
    app.allowsPolicyChange = false
    let session = SettingsActivationSession(application: app)

    session.begin()
    session.requestActivation()

    #expect(app.events == [.regular, .activate])
    #expect(app.activationPolicy == .accessory)
  }

  @Test("accessory に戻せなかったら、次に閉じたときにもう一度戻す")
  func retriesRestoreAfterFailure() throws {
    let app = ApplicationSpy()
    let session = SettingsActivationSession(application: app)

    session.begin()
    app.allowsPolicyChange = false
    let first = try #require(session.prepareClose())
    session.finishClose(first)
    #expect(app.activationPolicy == .regular)

    app.allowsPolicyChange = true
    session.begin()
    let second = try #require(session.prepareClose())
    session.finishClose(second)

    #expect(app.activationPolicy == .accessory)
  }

  @Test("隠されていたら、アクティブ化せずに表示へ戻す")
  func unhidesHiddenApplication() {
    let app = ApplicationSpy()
    app.isHidden = true
    let session = SettingsActivationSession(application: app)

    session.begin()

    #expect(app.events == [.regular, .unhide])
  }

  @Test("開いていないときの prepareClose は何もしない")
  func prepareCloseWithoutBeginReturnsNil() {
    let app = ApplicationSpy()
    let session = SettingsActivationSession(application: app)

    #expect(session.prepareClose() == nil)
    #expect(app.events.isEmpty)
  }
}

// MARK: - 設定ウィンドウ

@Suite("設定ウィンドウ", .serialized)
@MainActor
struct SettingsWindowControllerTests {

  @Test("通常レベルの設定ウィンドウを 1 つ作り、regular にしてから手前に出す")
  func presentCreatesConfiguredWindow() throws {
    let app = ApplicationSpy()
    let scheduler = ManualScheduler()
    let controller = makeController(application: app, scheduler: scheduler)
    defer { controller.close() }

    controller.present()

    let window = try #require(controller.window)
    #expect(controller.isOpen)
    #expect(window.isVisible)
    #expect(app.events == [.regular, .activate])
    #expect(window.title == "設定 - Ignitero")
    #expect(window.level == .normal)
    #expect(window.styleMask == [.titled, .closable, .resizable])
    #expect(!window.styleMask.contains(.miniaturizable))
    #expect(!window.styleMask.contains(.nonactivatingPanel))
    // `.moveToActiveSpace` を単独で設定すると macOS 26.5 で例外になる。組み合わせで設定できること
    #expect(
      window.collectionBehavior == [.managed, .moveToActiveSpace, .auxiliary, .fullScreenNone])
    #expect(!window.collectionBehavior.contains(.canJoinAllSpaces))
    #expect(!window.collectionBehavior.contains(.transient))
    #expect(window.contentMinSize == NSSize(width: 520, height: 400))
    #expect(window.isRestorable == false)
    #expect(window.isReleasedWhenClosed == false)
    #expect(window.standardWindowButton(.zoomButton)?.isEnabled == false)
    #expect(window.delegate === controller)
  }

  @Test("SettingsView を hosting view に直接置かず、AppKit のコンテナに埋める")
  func embedsSettingsViewInContainer() throws {
    let controller = makeController(application: ApplicationSpy(), scheduler: ManualScheduler())
    defer { controller.close() }

    controller.present()

    let content = try #require(controller.window?.contentView)
    // NSHostingView<Content> は総称型で `is` に使えないため、型名で確かめる
    #expect(!String(describing: type(of: content)).contains("HostingView"))
    #expect(
      content.subviews.contains { String(describing: type(of: $0)).hasPrefix("SafeHostingView") })
  }

  @Test("開いている設定を開き直しても、同じウィンドウを手前に出すだけ")
  func presentTwiceReusesWindow() throws {
    let app = ApplicationSpy()
    let controller = makeController(application: app, scheduler: ManualScheduler())
    defer { controller.close() }

    controller.present()
    let first = try #require(controller.window)
    controller.present()

    #expect(controller.window === first)
    // ポリシーの切り替えは 1 回。アクティブでなければ要求だけ出し直す
    #expect(app.events == [.regular, .activate, .activate])
  }

  @Test("閉じ終えてから accessory に戻し、ウィンドウを手放す")
  func closeRestoresAccessoryAfterScheduledHop() {
    let app = ApplicationSpy()
    let scheduler = ManualScheduler()
    let controller = makeController(application: app, scheduler: scheduler)

    controller.present()
    controller.close()

    #expect(controller.window == nil)
    #expect(controller.isOpen == false)
    // 閉じる処理の途中では戻さない
    #expect(app.activationPolicy == .regular)
    #expect(scheduler.pendingCount == 1)

    scheduler.runAll()

    #expect(app.activationPolicy == .accessory)
    #expect(app.events == [.regular, .activate, .accessory])
  }

  @Test("閉じた直後に開き直したら regular のまま、新しいウィンドウで開く")
  func reopenBeforeRestoreKeepsRegular() throws {
    let app = ApplicationSpy()
    let scheduler = ManualScheduler()
    let controller = makeController(application: app, scheduler: scheduler)
    defer { controller.close() }

    controller.present()
    let first = try #require(controller.window)
    controller.close()
    controller.present()
    scheduler.runAll()

    let second = try #require(controller.window)
    #expect(second !== first)
    #expect(controller.isOpen)
    #expect(app.activationPolicy == .regular)
    #expect(!app.events.contains(.accessory))
  }

  @Test("カーソルのある画面の中央に出す")
  func placesWindowAtCenterOfPointerScreen() throws {
    let controller = makeController(application: ApplicationSpy(), scheduler: ManualScheduler())
    defer { controller.close() }

    controller.present()

    let frame = try #require(controller.window?.frame)
    #expect(abs(frame.midX - offscreenVisibleFrame.midX) <= 1)
    #expect(abs(frame.midY - offscreenVisibleFrame.midY) <= 1)
    #expect(offscreenVisibleFrame.contains(frame))
  }

  @Test("フォルダ選択のシートは設定ウィンドウに付け、閉じたら外す")
  func directoryChooserFollowsSettingsWindow() throws {
    let chooser = DirectoryChooser()
    let controller = makeController(
      application: ApplicationSpy(), scheduler: ManualScheduler(), directoryChooser: chooser)

    controller.present()
    let window = try #require(controller.window)
    #expect(chooser.parentWindow === window)

    controller.close()
    #expect(chooser.parentWindow == nil)
  }

  @Test("拡大はさせない")
  func zoomIsRefused() throws {
    let controller = makeController(application: ApplicationSpy(), scheduler: ManualScheduler())
    defer { controller.close() }

    controller.present()
    let window = try #require(controller.window)

    #expect(controller.windowShouldZoom(window, toFrame: .zero) == false)
  }
}

// MARK: - 配置の計算

@Suite("設定ウィンドウの配置")
struct SettingsWindowPlacementTests {

  @Test("領域の中央に置く")
  func centersInVisibleFrame() {
    let visible = NSRect(x: 0, y: 25, width: 1_440, height: 875)
    let frame = SettingsWindowController.centeredFrame(
      size: NSSize(width: 640, height: 508), in: visible)

    #expect(frame.size == NSSize(width: 640, height: 508))
    #expect(abs(frame.midX - visible.midX) <= 1)
    #expect(abs(frame.midY - visible.midY) <= 1)
  }

  @Test("領域より大きければ収まるよう縮める")
  func shrinksToFitVisibleFrame() {
    let visible = NSRect(x: 0, y: 0, width: 800, height: 500)
    let frame = SettingsWindowController.centeredFrame(
      size: NSSize(width: 1_200, height: 900), in: visible)

    #expect(visible.contains(frame))
    #expect(frame.size == NSSize(width: 800, height: 500))
  }

  @Test("タイトルバーが画面に見えているか")
  func titleBarVisibility() {
    let visible = NSRect(x: 0, y: 0, width: 1_440, height: 875)

    #expect(
      SettingsWindowController.titleBarIsVisible(
        of: NSRect(x: 100, y: 100, width: 640, height: 508), in: visible))
    // 別の画面 (右隣) に保存されていた位置
    #expect(
      !SettingsWindowController.titleBarIsVisible(
        of: NSRect(x: 1_600, y: 100, width: 640, height: 508), in: visible))
    // タイトルバーが画面の上へはみ出している
    #expect(
      !SettingsWindowController.titleBarIsVisible(
        of: NSRect(x: 100, y: 870, width: 640, height: 508), in: visible))
    // 左端に少しだけ掛かっている
    #expect(
      !SettingsWindowController.titleBarIsVisible(
        of: NSRect(x: -600, y: 100, width: 640, height: 508), in: visible))
  }
}
