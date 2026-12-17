import AppKit

// MARK: - アプリの活性化

/// アプリの活性化ポリシーとアクティブ化を抽象化する。
///
/// テストでは `NSApplication` を触らないスパイに差し替える。テストのプロセスのポリシーを
/// `.regular` に変えると、Dock にテストランナーのアイコンが出てしまう。
@MainActor
public protocol ApplicationActivating: AnyObject {
  /// 現在の活性化ポリシー
  var activationPolicy: NSApplication.ActivationPolicy { get }
  /// アプリがアクティブかどうか
  var isActive: Bool { get }
  /// アプリが隠されている (⌘H) かどうか
  var isHidden: Bool { get }
  /// 活性化ポリシーを変える。失敗すると `false` を返す。
  @discardableResult
  func setActivationPolicy(_ policy: NSApplication.ActivationPolicy) -> Bool
  /// 自分をアクティブにする。
  func activate()
  /// アクティブ化せずに、隠したウィンドウを表示に戻す。
  func unhideWithoutActivation()
}

/// `NSApplication.shared` を操作する実装。
@MainActor
public final class SystemApplicationActivator: ApplicationActivating {

  public init() {}

  public var activationPolicy: NSApplication.ActivationPolicy {
    NSApplication.shared.activationPolicy()
  }

  public var isActive: Bool { NSApplication.shared.isActive }

  public var isHidden: Bool { NSApplication.shared.isHidden }

  @discardableResult
  public func setActivationPolicy(_ policy: NSApplication.ActivationPolicy) -> Bool {
    NSApplication.shared.setActivationPolicy(policy)
  }

  public func activate() {
    Self.bringToFront()
  }

  public func unhideWithoutActivation() {
    NSApplication.shared.unhideWithoutActivation()
  }

  /// 利用者が開いた自分のウィンドウ (設定・AI 利用枠・OCR の結果) を出すときに、他アプリが
  /// アクティブでも自分をアクティブにする。窓を `makeKeyAndOrderFront` で前に出してから呼ぶ。
  ///
  /// macOS 14 以降の `NSApp.activate()` は要求で、前のアプリが譲らない限り通らない。
  /// macOS 27.3 の実機では、ランチャー (非活性化パネル) で ⌘, を押した直後に呼んでも、
  /// 呼ぶ時機を次の周回・100ms 後にずらしても通らず、設定ウィンドウが前のアプリの背面に出た。
  /// `activate(ignoringOtherApps: true)` は「将来非推奨」の扱いだが、同じ条件で前に出せた
  /// (2026-12-17 確認)。ただし `.accessory` のまま、見えている窓が無い状態 (ランチャーを閉じた直後)
  /// で呼ぶと通らない。`NSPanel` は既定で非アクティブの間は隠れる (`hidesOnDeactivate`) ため、
  /// AI 利用枠のパネルは作られても画面に出なかった。窓を前に出してから呼ぶと通る。
  /// 将来効かなくなっても、設定を開いている間は `.regular` なので Dock と ⌘Tab から戻れる。
  public static func bringToFront() {
    NSApplication.shared.activate(ignoringOtherApps: true)
  }
}
