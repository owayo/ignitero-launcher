import AppKit
import os

// MARK: - 設定を開いている間の通常アプリ化

/// 設定ウィンドウを開いている間だけ、アプリを通常のアプリ (`.regular`) にする。
///
/// メニューバー常駐 (`.accessory`) のアプリは Dock にも ⌘Tab にも出ない。設定ウィンドウが
/// 他アプリの背面に回ると、メニューから開き直す以外に戻る手段がない。設定を開いている間は
/// 通常のアプリとして Dock・⌘Tab・ウインドウメニューから戻れるようにし、閉じたらメニューバー
/// 常駐に戻す。前に出すのは `ApplicationActivating.activate()` の役目で、`.regular` にする
/// だけでは前に出ない (`SystemApplicationActivator.bringToFront` の説明を参照)。
///
/// `.accessory` への復帰は、ウィンドウが閉じ終わったあと (`finishClose`) に行う。閉じる処理の
/// 途中でアプリ全体の状態を変えないため。閉じた直後に開き直した場合は、古い復帰を無効にする。
@MainActor
final class SettingsActivationSession {

  private static let logger = Logger(
    subsystem: "com.ignitero.launcher", category: "SettingsWindow")

  private let application: any ApplicationActivating

  /// 設定を開いている (閉じ始めていない) かどうか
  private(set) var isOpen = false

  /// 自分が `.accessory` から `.regular` に変えたかどうか。変えた場合だけ戻す。
  private var ownsRegularPolicy = false

  /// 予約中の `.accessory` への復帰。開き直すと無効になる。
  private var pendingCloseID: UUID?

  init(application: any ApplicationActivating) {
    self.application = application
  }

  /// 設定を開く。`.accessory` なら `.regular` に切り替え、隠されていれば表示に戻す。
  func begin() {
    pendingCloseID = nil
    isOpen = true

    if application.activationPolicy == .accessory {
      if application.setActivationPolicy(.regular) {
        ownsRegularPolicy = true
        Self.logger.info("Activation policy: accessory -> regular (settings opened)")
      } else {
        // 切り替えられなくても、表示とアクティブ化の要求は続ける
        Self.logger.warning("Failed to switch activation policy to regular")
      }
    }

    if application.isHidden {
      application.unhideWithoutActivation()
    }
  }

  /// アクティブでなければアクティブ化を要求する。
  ///
  /// アクティブなアプリへの `activate()` は保留中のアクティブ化の譲渡を取り消すため、
  /// 既にアクティブなら呼ばない。
  func requestActivation() {
    guard isOpen, !application.isActive else { return }
    Self.logger.info("Activation requested for settings")
    application.activate()
  }

  /// 設定を閉じ始めた。閉じ終えたあとに `finishClose` へ渡す ID を返す。
  func prepareClose() -> UUID? {
    guard isOpen else { return nil }
    isOpen = false
    let id = UUID()
    pendingCloseID = id
    return id
  }

  /// 閉じ終えたあとで、自分が `.regular` にしていた場合だけ `.accessory` に戻す。
  /// 間に開き直していれば何もしない。
  func finishClose(_ id: UUID) {
    guard !isOpen, pendingCloseID == id else { return }
    pendingCloseID = nil
    guard ownsRegularPolicy else { return }
    // ほかの理由で既に変わっていれば触らない
    guard application.activationPolicy == .regular else {
      ownsRegularPolicy = false
      return
    }
    if application.setActivationPolicy(.accessory) {
      ownsRegularPolicy = false
      Self.logger.info("Activation policy: regular -> accessory (settings closed)")
    } else {
      // 次に閉じたときにもう一度戻す
      Self.logger.warning("Failed to restore activation policy to accessory")
    }
  }
}
