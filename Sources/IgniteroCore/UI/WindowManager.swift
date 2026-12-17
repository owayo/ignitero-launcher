import AppKit
import Foundation

/// ランチャーの高さに影響する表示状態。同じスナップショットで通知と計算を行う。
public struct LauncherLayoutState: Equatable, Sendable {
  public let resultCount: Int
  public let showsCalculator: Bool
  public let showsUpdateBanner: Bool

  public init(
    resultCount: Int, showsCalculator: Bool = false, showsUpdateBanner: Bool = false
  ) {
    self.resultCount = resultCount
    self.showsCalculator = showsCalculator
    self.showsUpdateBanner = showsUpdateBanner
  }
}

/// ランチャーウィンドウの表示/非表示、リサイズを統括するマネージャ。
///
/// `@MainActor` でスレッド安全性を保証し、`@Observable` で SwiftUI バインディングに対応。
/// パネルは表示のたびにカーソルのあるスクリーンの中央上部へ配置する（Spotlight 風）。
@MainActor
@Observable
public final class WindowManager {

  // MARK: - 定数

  /// 検索バーのみ表示時の最小ウィンドウ高さ (px)
  ///
  /// searchField(68pt) + タイトルバー(.titled + .fullSizeContentView)
  public static let minHeight: CGFloat = 108

  /// 検索結果表示時の最大ウィンドウ高さ (px)
  public static let maxHeight: CGFloat = 500

  /// 検索結果 1 行あたりの高さ (px)
  ///
  /// 行コンテンツ: 名前(17pt) + spacing(2) + サブタイトル(12pt) + padding(6×2) = ~43pt
  /// 選択時やエディタ行ありではさらに高くなるため、余裕を持たせる。
  public static let rowHeight: CGFloat = 52

  /// 計算結果行と更新バナーの高さ。SwiftUI の表示にも同じ値を使う。
  public static let calculatorRowHeight: CGFloat = 36
  public static let updateBannerHeight: CGFloat = 32

  /// ランチャーウィンドウの幅 (px)
  public static let width: CGFloat = 680

  // MARK: - 公開状態

  /// ランチャーウィンドウが表示中かどうか
  public private(set) var isLauncherVisible: Bool = false

  /// エディタ/ターミナルピッカーが表示中かどうか
  public private(set) var isPickerVisible: Bool = false

  /// 現在のウィンドウ高さ
  public private(set) var currentHeight: CGFloat = WindowManager.minHeight

  /// ランチャーパネルへの参照
  public var launcherPanel: NSPanel?

  /// モニター経由でランチャーが自動非表示になった際のコールバック。
  public var onAutoDismiss: (() -> Void)?

  /// ランチャー表示直前のコールバック（検索クリアなど）。
  public var onShowLauncher: (() -> Void)?

  /// ランチャーパネルのキーダウンイベントハンドラ。
  /// `true` を返すとイベントを消費する。
  public var onKeyEvent: ((NSEvent) -> Bool)?

  /// ピッカー表示中にショートカットが押された際のコールバック。
  /// ピッカーを閉じるために AppCoordinator から設定される。
  public var onCloseAllPickers: (() -> Void)?

  // MARK: - 非公開

  /// クリック外イベント監視トークン
  private var clickMonitor: Any?

  /// 自アプリの別のウィンドウ（設定画面など）のクリック監視トークン
  private var localClickMonitor: Any?

  /// アプリ切り替え通知監視トークン
  private var appSwitchObserver: (any NSObjectProtocol)?

  /// キーダウンイベントのローカルモニター
  private var keyEventMonitor: Any?

  /// SwiftUI の更新コールスタックからウィンドウのリサイズを切り離す。
  /// テストでは手動スケジューラーを渡し、延期と要求の集約を検証する。
  typealias ResizeScheduler = (@escaping @MainActor @Sendable () -> Void) -> Void
  @ObservationIgnored private let scheduleResize: ResizeScheduler
  @ObservationIgnored private var isResizeScheduled = false
  @ObservationIgnored private var needsResize = false

  // MARK: - 初期化

  public convenience init() {
    self.init(scheduleResize: { operation in
      Task { @MainActor in operation() }
    })
  }

  init(scheduleResize: @escaping ResizeScheduler) {
    self.scheduleResize = scheduleResize
  }

  // MARK: - ランチャーの表示状態

  /// ランチャーの表示/非表示をトグルする。
  ///
  /// ピッカー表示中の場合はピッカーを閉じてランチャーを表示する。
  public func toggleLauncher() {
    if isPickerVisible {
      // ピッカーが開いている → 閉じてランチャーを表示
      onCloseAllPickers?()
      isPickerVisible = false
      showLauncher()
    } else if isLauncherVisible {
      hideLauncher()
    } else {
      showLauncher()
    }
  }

  /// ランチャーを表示し、カーソルがあるスクリーンの中央最前面に配置する。
  public func showLauncher() {
    onShowLauncher?()
    // 表示・中央配置には最新の高さを使う。予約済み処理は後で何もしない。
    applyCurrentHeight()
    isLauncherVisible = true
    centerOnScreen()
    launcherPanel?.makeKeyAndOrderFront(nil)
    startDismissMonitors()
    startKeyEventMonitor()
  }

  // MARK: - 画面中央への配置

  /// カーソルがあるスクリーンの上部寄りにパネルを配置する。
  private func centerOnScreen() {
    guard let panel = launcherPanel else { return }

    let mouseNS = NSEvent.mouseLocation
    let screen =
      NSScreen.screens.first { NSMouseInRect(mouseNS, $0.frame, false) }
      ?? NSScreen.main
    guard let screen else { return }

    let vis = screen.visibleFrame
    let x = vis.midX - panel.frame.width / 2
    // 画面上端から約 1/4 の位置に配置（Spotlight 風）
    let y = vis.maxY - vis.height * 0.25 - panel.frame.height / 2
    panel.setFrameOrigin(NSPoint(x: x, y: y))
  }

  /// ランチャーを非表示にする。
  public func hideLauncher() {
    isLauncherVisible = false
    needsResize = false
    stopKeyEventMonitor()
    stopDismissMonitors()
    launcherPanel?.orderOut(nil)
  }

  // MARK: - 終了監視

  /// ランチャー外のクリックとアプリ切り替えを監視し、自動非表示を行う。
  private func startDismissMonitors() {
    stopDismissMonitors()

    // アプリ外（デスクトップ・他ウィンドウ）のクリックを検知
    // addGlobalMonitorForEvents のコールバックはメインスレッド保証がないため、
    // Task で MainActor にディスパッチする（assumeIsolated はデータレースの原因になる）。
    clickMonitor = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown]
    ) { [weak self] _ in
      Task { @MainActor in
        self?.autoDismiss()
      }
    }

    // グローバル監視には自アプリのクリックが届かない。設定画面を開いたままランチャーを出し、
    // 設定画面をクリックしたときも閉じる（閉じないと .statusBar レベルのランチャーが上に残る）。
    localClickMonitor = NSEvent.addLocalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown]
    ) { [weak self] event in
      guard let self else { return event }
      if self.shouldDismiss(forLocalClickIn: event.window) {
        self.autoDismiss()
      }
      return event
    }

    // Cmd+Tab 等で他アプリがアクティブになったことを検知
    // OperationQueue.main は MainActor のエグゼキュータと一致する保証がないため、
    // Task で MainActor に確実にディスパッチする（clickMonitor と同じパターン）。
    appSwitchObserver = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification,
      object: nil,
      queue: .main
    ) { [weak self] notification in
      guard
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
          as? NSRunningApplication,
        app.bundleIdentifier != Bundle.main.bundleIdentifier
      else { return }
      Task { @MainActor in
        self?.autoDismiss()
      }
    }
  }

  /// 自アプリ内のクリックでランチャーを閉じるか。
  ///
  /// ランチャー（とその子ウィンドウ）以外の自分のウィンドウ（設定画面・メニューバーの項目など）を
  /// 押したときだけ閉じる。
  func shouldDismiss(forLocalClickIn window: NSWindow?) -> Bool {
    guard isLauncherVisible, let window, let panel = launcherPanel else { return false }
    return window !== panel && window.parent !== panel
  }

  /// モニター検知による自動非表示。
  private func autoDismiss() {
    guard isLauncherVisible else { return }
    onAutoDismiss?()
    hideLauncher()
  }

  // MARK: - キーイベント監視

  /// ランチャーパネル向けのローカルキーイベントモニターを開始する。
  private func startKeyEventMonitor() {
    stopKeyEventMonitor()
    keyEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
      [weak self] event in
      guard let self else { return event }
      // ランチャーパネルのイベントのみ処理
      guard event.window === self.launcherPanel else { return event }
      if let handler = self.onKeyEvent, handler(event) {
        return nil  // イベント消費
      }
      return event  // TextField 等に通常通り渡す
    }
  }

  /// キーイベントモニターを停止する。
  private func stopKeyEventMonitor() {
    if let monitor = keyEventMonitor {
      NSEvent.removeMonitor(monitor)
      keyEventMonitor = nil
    }
  }

  /// 自動非表示監視を停止する。
  private func stopDismissMonitors() {
    if let monitor = clickMonitor {
      NSEvent.removeMonitor(monitor)
      clickMonitor = nil
    }
    if let monitor = localClickMonitor {
      NSEvent.removeMonitor(monitor)
      localClickMonitor = nil
    }
    if let observer = appSwitchObserver {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
      appSwitchObserver = nil
    }
  }

  // MARK: - ピッカーの表示状態

  /// ピッカー表示中フラグをセットする。
  public func showPicker() {
    isPickerVisible = true
  }

  /// ピッカー表示中フラグをクリアする。
  public func hidePicker() {
    isPickerVisible = false
  }

  // MARK: - ウィンドウサイズ変更

  /// 検索結果と、計算結果行・更新バナーを含むウィンドウ高さを計算する。
  ///
  /// - Parameter layout: 高さに影響する表示状態
  /// - Returns: 計算されたウィンドウ高さ。`minHeight` 以上 `maxHeight` 以下。
  public func heightForContent(_ layout: LauncherLayoutState) -> CGFloat {
    let effectiveCount = max(0, layout.resultCount)
    let computed =
      Self.minHeight + CGFloat(effectiveCount) * Self.rowHeight
      + (layout.showsCalculator ? Self.calculatorRowHeight : 0)
      + (layout.showsUpdateBanner ? Self.updateBannerHeight : 0)
    return min(computed, Self.maxHeight)
  }

  /// 表示内容に応じたウィンドウのリサイズを予約する。
  ///
  /// 高さの状態は即時更新し、フレームは SwiftUI の更新処理が戻ってから反映する。
  /// 連続した要求は最新の高さへまとめ、同じ高さへの再描画を避ける。
  /// - Parameter layout: 高さに影響する表示状態
  public func resizeForContent(_ layout: LauncherLayoutState) {
    currentHeight = heightForContent(layout)
    guard launcherPanel != nil else { return }
    needsResize = true
    guard !isResizeScheduled else { return }
    isResizeScheduled = true
    scheduleResize { [weak self] in
      guard let self else { return }
      self.isResizeScheduled = false
      guard self.needsResize else { return }
      self.applyCurrentHeight()
    }
  }

  /// ウィンドウの上端を保ち、強制描画やアニメーションをせず高さを反映する。
  private func applyCurrentHeight() {
    needsResize = false
    guard let panel = launcherPanel else { return }
    var frame = panel.frame
    guard frame.height != currentHeight else { return }
    frame.origin.y = frame.maxY - currentHeight
    frame.size.height = currentHeight
    panel.setFrame(frame, display: false, animate: false)
  }
}
