import AppKit
import Carbon.HIToolbox
import KeyboardShortcuts
import os

// MARK: - ショートカット名の定義

extension KeyboardShortcuts.Name {
  /// ランチャーの表示/非表示を切り替えるグローバルショートカット名。
  /// デフォルトは Option+Space（⌥Space）。
  public static let toggleLauncher = Self(
    "toggleLauncher",
    initial: .init(.space, modifiers: .option)
  )
}

// MARK: - CarbonホットキーのCコールバック

/// Carbon イベントハンドラ。`@convention(c)` 互換のトップレベル関数。
private func carbonHotKeyEventHandler(
  _: EventHandlerCallRef?,
  event: EventRef?,
  _: UnsafeMutableRawPointer?
) -> OSStatus {
  guard let event else { return OSStatus(eventNotHandledErr) }

  var hotKeyID = EventHotKeyID()
  let err = GetEventParameter(
    event,
    UInt32(kEventParamDirectObject),
    UInt32(typeEventHotKeyID),
    nil,
    MemoryLayout<EventHotKeyID>.size,
    nil,
    &hotKeyID
  )
  guard err == noErr else { return err }

  guard hotKeyID.signature == GlobalShortcutManager.hotKeySignature else {
    return OSStatus(eventNotHandledErr)
  }

  // MainActor のエグゼキュータへ確実にディスパッチする。
  Task { @MainActor in
    GlobalShortcutManager.handleHotKeyEvent()
  }

  return noErr
}

// MARK: - GlobalShortcutManager関連

/// グローバルキーボードショートカットを管理するマネージャ。
///
/// Carbon `RegisterEventHotKey` を直接使用して Option+Space ショートカットを登録し、
/// ランチャーの表示/非表示トグルと IME の英数切り替えを行う。
@MainActor
public final class GlobalShortcutManager {

  // MARK: - 定数

  /// Carbonホットキーのシグネチャは"IGNT"
  nonisolated static let hotKeySignature: UInt32 = 0x4947_4E54

  /// Carbon の `RegisterEventHotKey` に渡すキーコードと修飾キーを返す。
  ///
  /// ショートカットは UserDefaults に整数のまま保存され、値の範囲は検証されない。
  /// 壊れて負の値などになっていると `UInt32(_:)` が停止し、起動のたびにアプリが落ち続けるため、
  /// `UInt32` に収まらない値は `nil`（登録しない）として扱う。
  nonisolated static func carbonHotKeyParameters(
    for shortcut: KeyboardShortcuts.Shortcut
  ) -> (keyCode: UInt32, modifiers: UInt32)? {
    guard let keyCode = UInt32(exactly: shortcut.carbonKeyCode),
      let modifiers = UInt32(exactly: shortcut.carbonModifiers)
    else {
      return nil
    }
    return (keyCode, modifiers)
  }

  // MARK: - プロパティ

  /// ランチャーウィンドウの表示/非表示を管理する WindowManager
  public let windowManager: WindowManager

  /// IME 制御を行うコントローラ
  private let imeController: any IMEControlling

  /// Carbon hotkey 参照
  private var carbonHotKeyRef: EventHotKeyRef?

  /// Carbon イベントハンドラ参照
  private var carbonEventHandlerRef: EventHandlerRef?

  /// ショートカット変更通知の監視トークン
  private var shortcutChangeObserver: (any NSObjectProtocol)?
  private let notificationCenter: NotificationCenter
  private let shortcutProvider: () -> KeyboardShortcuts.Shortcut?

  /// C コールバックから MainActor にブリッジするための static 参照
  nonisolated(unsafe) private static weak var activeInstance: GlobalShortcutManager?

  /// キーリピート抑制用のタイムスタンプ
  private var lastShortcutTime: ContinuousClock.Instant = .now - .milliseconds(500)

  /// キーリピート抑制の最小間隔
  private let debounceInterval: Duration

  private static let logger = Logger(
    subsystem: "com.ignitero.launcher", category: "GlobalShortcut")

  // MARK: - 初期化

  /// GlobalShortcutManager を初期化する。
  ///
  /// - Parameters:
  ///   - windowManager: ランチャーウィンドウの管理を行う WindowManager
  ///   - imeController: IME の切り替えを行うコントローラ
  ///   - debounceInterval: キーリピート抑制の最小間隔。テスト時は `.zero` を指定可能。
  public init(
    windowManager: WindowManager,
    imeController: any IMEControlling,
    debounceInterval: Duration = .milliseconds(300),
    notificationCenter: NotificationCenter = .default,
    shortcutProvider: @escaping () -> KeyboardShortcuts.Shortcut? = {
      KeyboardShortcuts.Name.toggleLauncher.shortcut
        ?? KeyboardShortcuts.Name.toggleLauncher.initialShortcut
    }
  ) {
    self.windowManager = windowManager
    self.imeController = imeController
    self.debounceInterval = debounceInterval
    self.notificationCenter = notificationCenter
    self.shortcutProvider = shortcutProvider
  }

  // MARK: - 静的コールバックの入口

  /// Carbon イベントハンドラから呼び出されるエントリポイント。
  static func handleHotKeyEvent() {
    activeInstance?.handleShortcut()
  }

  // MARK: - セットアップ／破棄

  /// Carbon API を使用してグローバルショートカットを登録する。
  ///
  /// Option+Space が押されたとき、`handleShortcut()` を呼び出す。
  public func setup() {
    Self.activeInstance = self

    // 登録値が壊れている場合や Carbon の登録に失敗した場合も、設定変更から復旧できるようにする。
    // OperationQueue.main と MainActor のエグゼキュータは同一とは限らないため、Task で渡す。
    if shortcutChangeObserver == nil {
      shortcutChangeObserver = notificationCenter.addObserver(
        forName: .init("KeyboardShortcuts_shortcutByNameDidChange"),
        object: nil,
        queue: .main
      ) { [weak self] notification in
        guard
          let name = notification.userInfo?["name"] as? KeyboardShortcuts.Name,
          name == .toggleLauncher
        else { return }
        Task { @MainActor in
          // teardown 後に届いた保留通知でホットキーを復活させない。
          guard let self, self.shortcutChangeObserver != nil else { return }
          self.reregister()
        }
      }
    }

    // KeyboardShortcuts の設定からショートカットを取得
    let shortcut = shortcutProvider()

    guard let shortcut else {
      Self.logger.error("No shortcut configured for toggleLauncher")
      return
    }

    guard let parameters = Self.carbonHotKeyParameters(for: shortcut) else {
      Self.logger.error(
        "Invalid shortcut values: keyCode=\(shortcut.carbonKeyCode), modifiers=\(shortcut.carbonModifiers)"
      )
      return
    }
    let keyCode = parameters.keyCode
    let modifiers = parameters.modifiers

    Self.logger.notice(
      "Registering Carbon hotkey: keyCode=\(keyCode), modifiers=\(modifiers)")

    // Carbon イベントハンドラをインストール
    var eventTypes = [
      EventTypeSpec(
        eventClass: OSType(kEventClassKeyboard),
        eventKind: UInt32(kEventHotKeyPressed)
      )
    ]

    let handlerStatus = InstallEventHandler(
      GetApplicationEventTarget(),
      carbonHotKeyEventHandler,
      eventTypes.count,
      &eventTypes,
      nil,
      &carbonEventHandlerRef
    )

    Self.logger.notice(
      "InstallEventHandler status: \(handlerStatus) (0=success)")

    guard handlerStatus == noErr else {
      Self.logger.error(
        "Failed to install Carbon event handler: \(handlerStatus)")
      return
    }

    // ホットキーを登録
    let hotKeyID = EventHotKeyID(signature: Self.hotKeySignature, id: 1)
    let regStatus = RegisterEventHotKey(
      keyCode,
      modifiers,
      hotKeyID,
      GetApplicationEventTarget(),
      0,
      &carbonHotKeyRef
    )

    Self.logger.notice(
      "RegisterEventHotKey status: \(regStatus) (0=success)")

    if regStatus != noErr {
      Self.logger.error("Failed to register Carbon hotkey: \(regStatus)")
    }
  }

  /// グローバルショートカットのハンドラを解除する。
  public func teardown() {
    if let observer = shortcutChangeObserver {
      notificationCenter.removeObserver(observer)
      shortcutChangeObserver = nil
    }
    if let ref = carbonHotKeyRef {
      UnregisterEventHotKey(ref)
      carbonHotKeyRef = nil
    }
    if let ref = carbonEventHandlerRef {
      RemoveEventHandler(ref)
      carbonEventHandlerRef = nil
    }
    Self.activeInstance = nil
  }

  /// Carbon ホットキーを再登録する。
  ///
  /// ショートカット変更時に `teardown()` → `setup()` を呼び出し、
  /// 新しいキーの組み合わせで Carbon ホットキーを再登録する。
  public func reregister() {
    Self.logger.notice("Reregistering Carbon hotkey due to shortcut change")
    teardown()
    setup()
  }

  // MARK: - ハンドラー

  /// ショートカット発火時の処理。
  ///
  /// `windowManager.toggleLauncher()` を呼び出し、
  /// ランチャーが表示状態になった場合は `imeController.switchToASCII()` で英数入力に切り替える。
  public func handleShortcut() {
    // キーリピートによる連射を抑制
    let now = ContinuousClock.now
    guard now - lastShortcutTime >= debounceInterval else { return }
    lastShortcutTime = now

    windowManager.toggleLauncher()
    if windowManager.isLauncherVisible {
      imeController.switchToASCII()
    }
  }
}
