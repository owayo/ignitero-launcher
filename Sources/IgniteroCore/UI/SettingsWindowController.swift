import AppKit
import SwiftUI
import os

// MARK: - 設定画面の表示

/// 設定画面を開く操作。`AppCoordinator` はこのプロトコル越しに使い、テストではスパイに差し替える。
@MainActor
public protocol SettingsPresenting: AnyObject {
  /// 設定ウィンドウを開いているかどうか
  var isOpen: Bool { get }
  /// 設定ウィンドウを開いて手前に出す。開いていれば同じウィンドウを手前に出す。
  func present()
  /// 設定ウィンドウを閉じる。
  func close()
}

// MARK: - 設定ウィンドウ

/// 設定ウィンドウを AppKit 側で持ち、表示・前面化・クローズを管理する。
///
/// SwiftUI の `Window` シーンと `openWindow` は使わない。開いている間だけ活性化ポリシーを
/// 変える、フォルダ選択のシートを付ける、といった制御にウィンドウそのものが要るため。
/// 中身は既存の `SettingsView` を `SafeHostingView` のコンテナに埋める
/// (hosting view を contentView に直接置くと macOS 27 で再入クラッシュする)。
///
/// - レベルは `.normal`。他アプリへ切り替えれば背面に回り、Dock・⌘Tab・ウインドウメニューから戻る
/// - `collectionBehavior` は、Apple が設定ウィンドウ向けとする `.auxiliary` と、アクティブ化したときに
///   今の操作スペースへ移す `.moveToActiveSpace`
/// - 最小化と拡大は使わない (HIG の設定ウィンドウの作法)。大きさは手で変えられる
/// - 位置と大きさは記憶する。記憶した位置がカーソルのある画面に無ければ、その画面の中央に出す
/// - 閉じたらウィンドウを破棄し、次に開くときに作り直す (編集途中のフォームを持ち越さない)。
///   選んでいたタブは `SettingsViewModel` が持つので、次も同じタブで開く
@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate, SettingsPresenting {

  // MARK: - 定数

  static let title = "設定 - Ignitero"
  static let contentMinSize = NSSize(width: 520, height: 400)
  static let initialContentSize = NSSize(width: 640, height: 480)
  static let styleMask: NSWindow.StyleMask = [.titled, .closable, .resizable]
  /// `.moveToActiveSpace` を単独で指定すると macOS 26.5 で `_validateCollectionBehavior` が
  /// 例外を投げるため、`.managed` と組み合わせる。
  static let collectionBehavior: NSWindow.CollectionBehavior = [
    .managed, .moveToActiveSpace, .auxiliary, .fullScreenNone,
  ]
  /// 位置と大きさを保存する名前 (UserDefaults の `NSWindow Frame <名前>`)
  public static let frameAutosaveName = "IgniteroSettingsWindow"

  /// 閉じ終えたあとの処理を予約する。テストでは手動のスケジューラーを渡す。
  typealias Scheduler = (@escaping @MainActor @Sendable () -> Void) -> Void

  /// 設定ウィンドウそのものを作る。テストでは画面外に置いたままにできるウィンドウを渡す
  /// (タイトル付きのウィンドウは手前に出すときに AppKit が画面内へ寄せる)。
  typealias WindowFactory = @MainActor (NSRect, NSWindow.StyleMask) -> NSWindow

  private static let logger = Logger(
    subsystem: "com.ignitero.launcher", category: "SettingsWindow")

  // MARK: - 依存関係

  private let viewModel: SettingsViewModel
  private let session: SettingsActivationSession
  private let directoryChooser: DirectoryChooser
  private let frameAutosaveName: String?
  private let pointerScreenFrame: @MainActor () -> NSRect?
  private let schedule: Scheduler
  private let windowFactory: WindowFactory

  // MARK: - 状態

  /// 表示中の設定ウィンドウ。閉じると nil に戻す。
  public private(set) var window: NSWindow?

  public var isOpen: Bool { session.isOpen }

  // MARK: - 初期化

  /// アプリ本体で使う初期化。`NSApplication.shared` の活性化ポリシーを操作する。
  public convenience init(viewModel: SettingsViewModel) {
    self.init(viewModel: viewModel, application: SystemApplicationActivator())
  }

  /// - Parameters:
  ///   - application: 活性化ポリシーとアクティブ化を操作する口 (テストではスパイ)
  ///   - frameAutosaveName: 位置と大きさの保存名。nil なら保存しない (テストで既定値を汚さない)
  ///   - pointerScreenFrame: カーソルのある画面の表示可能領域。テストでは画面外の領域を返す
  ///   - schedule: ウィンドウが閉じ終わったあとの処理を予約する
  ///   - windowFactory: 設定ウィンドウそのものを作る
  init(
    viewModel: SettingsViewModel,
    application: any ApplicationActivating,
    directoryChooser: DirectoryChooser = DirectoryChooser(),
    frameAutosaveName: String? = SettingsWindowController.frameAutosaveName,
    pointerScreenFrame: @escaping @MainActor () -> NSRect? = SettingsWindowController
      .visibleFrameUnderPointer,
    schedule: @escaping Scheduler = { operation in Task { @MainActor in operation() } },
    windowFactory: @escaping WindowFactory = { contentRect, styleMask in
      NSWindow(contentRect: contentRect, styleMask: styleMask, backing: .buffered, defer: true)
    }
  ) {
    self.viewModel = viewModel
    self.session = SettingsActivationSession(application: application)
    self.directoryChooser = directoryChooser
    self.frameAutosaveName = frameAutosaveName
    self.pointerScreenFrame = pointerScreenFrame
    self.schedule = schedule
    self.windowFactory = windowFactory
    super.init()
  }

  // MARK: - 表示

  /// 設定ウィンドウを開いて手前に出す。
  ///
  /// 順序: 通常のアプリにする → ウィンドウを用意する → キーにして手前へ → アクティブにする。
  /// 窓を先に出してからアクティブにする。`.accessory` のアプリは、見えている窓が無い状態で
  /// アクティブ化を求めても通らない (macOS 27.3 の実機で確認。`.regular` にできなかった場合の備え)。
  /// 時間待ちや一時的な `.floating` への昇格はしない。
  public func present() {
    Self.logger.info("Settings open requested")
    session.begin()
    let window = self.window ?? makeWindow()
    window.makeKeyAndOrderFront(nil)
    session.requestActivation()
  }

  public func close() {
    window?.close()
  }

  // MARK: - NSWindowDelegate

  public func windowWillClose(_ notification: Notification) {
    guard let closing = notification.object as? NSWindow, closing === window else { return }
    directoryChooser.cancel()
    directoryChooser.parentWindow = nil
    closing.delegate = nil
    window = nil
    Self.logger.info("Settings window closed")
    guard let id = session.prepareClose() else { return }
    // 閉じる処理の途中でアプリ全体の状態を変えないよう、閉じ終わってから戻す
    schedule { [weak self] in
      self?.session.finishClose(id)
    }
  }

  /// 拡大 (緑のボタン・タイトルバーのダブルクリック・ウインドウメニュー) は使わない。
  public func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool {
    false
  }

  public func windowDidBecomeKey(_ notification: Notification) {
    Self.logger.debug("Settings window became key")
  }

  // MARK: - 非公開

  private func makeWindow() -> NSWindow {
    let window = windowFactory(NSRect(origin: .zero, size: Self.initialContentSize), Self.styleMask)
    window.title = Self.title
    window.identifier = NSUserInterfaceItemIdentifier("settings")
    window.isReleasedWhenClosed = false
    // 終了時に開いていても、次の起動で勝手に復元しない
    window.isRestorable = false
    window.tabbingMode = .disallowed
    window.level = .normal
    window.collectionBehavior = Self.collectionBehavior
    // SafeHostingView は SwiftUI の最小サイズを AppKit に伝えないため、ここで決める
    window.contentMinSize = Self.contentMinSize
    window.contentView = SafeHostingView.makeContainer(
      rootView: SettingsView(viewModel: viewModel)
        .environment(\.directoryChooser, directoryChooser))
    window.standardWindowButton(.zoomButton)?.isEnabled = false
    window.delegate = self
    directoryChooser.parentWindow = window
    place(window)
    self.window = window
    return window
  }

  /// 記憶した位置に出す。カーソルのある画面に見えていなければ、その画面の中央に出す。
  private func place(_ window: NSWindow) {
    var restored = false
    if let frameAutosaveName {
      restored = window.setFrameUsingName(frameAutosaveName)
      window.setFrameAutosaveName(frameAutosaveName)
    }
    guard let visibleFrame = pointerScreenFrame() else {
      if !restored { window.center() }
      return
    }
    if restored, Self.titleBarIsVisible(of: window.frame, in: visibleFrame) { return }
    window.setFrame(
      Self.centeredFrame(size: window.frame.size, in: visibleFrame), display: false)
  }

  /// カーソルのある画面の表示可能領域 (メニューバーと Dock を除く)。
  static func visibleFrameUnderPointer() -> NSRect? {
    let mouse = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    return screen?.visibleFrame
  }

  /// 領域の中央に置いた枠。領域より大きければ領域に収まるよう縮める。
  nonisolated static func centeredFrame(size: NSSize, in visibleFrame: NSRect) -> NSRect {
    let width = min(size.width, visibleFrame.width)
    let height = min(size.height, visibleFrame.height)
    return NSRect(
      x: (visibleFrame.midX - width / 2).rounded(),
      y: (visibleFrame.midY - height / 2).rounded(),
      width: width,
      height: height
    )
  }

  /// タイトルバー (上端の帯) が領域の中に掴める大きさで見えているか。
  nonisolated static func titleBarIsVisible(of frame: NSRect, in visibleFrame: NSRect) -> Bool {
    let titleBar = NSRect(x: frame.minX, y: frame.maxY - 28, width: frame.width, height: 28)
    let overlap = titleBar.intersection(visibleFrame)
    return overlap.width >= 100 && overlap.height >= 20
  }
}
