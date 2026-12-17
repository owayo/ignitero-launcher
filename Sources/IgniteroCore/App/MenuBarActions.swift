import AppKit
import Foundation
import os

// MARK: - MenuBarItem関連

/// メニューバーの各メニュー項目を表す構造体。
public struct MenuBarItem: Sendable, Identifiable {
  public let id: String
  public let title: String
  public let action: @MainActor @Sendable () -> Void

  public init(id: String, title: String, action: @MainActor @Sendable @escaping () -> Void) {
    self.id = id
    self.title = title
    self.action = action
  }
}

// MARK: - MenuBar操作

/// メニューバーのコンテキストメニュー操作を管理するクラス。
///
/// `MenuBarExtra` のクリック時に表示されるメニュー項目のアクションを提供する。
/// - ウィンドウを表示
/// - キャッシュを再構築
/// - 設定
/// - 終了
@MainActor
@Observable
public final class MenuBarActions {

  private static let logger = Logger(
    subsystem: "com.ignitero.launcher", category: "MenuBarActions")

  // MARK: - 依存関係

  /// ランチャーウィンドウの表示制御
  public let windowManager: WindowManager

  /// 設定の永続化管理
  public let settingsManager: SettingsManager

  /// キャッシュ再構築の実体処理（AppCoordinator が注入し、スキャン結果を DB に保存・ビューモデルへ反映する）。
  public var onRebuildCache: (@MainActor @Sendable () async -> Void)?
  public var onShowAIUsage: (@MainActor @Sendable () -> Void)?
  public var onCaptureText: (@MainActor @Sendable () -> Void)?
  /// 設定画面を開く実体処理（AppCoordinator が注入し、ランチャーを閉じてから設定ウィンドウを出す）。
  public var onOpenSettings: (@MainActor @Sendable () -> Void)?

  // MARK: - 状態

  /// キャッシュ再構築中かどうか
  public private(set) var isRebuildingCache: Bool = false

  // MARK: - 初期化

  /// MenuBarActions を初期化する。
  ///
  /// - Parameters:
  ///   - windowManager: ランチャーウィンドウの表示制御
  ///   - settingsManager: 設定の永続化管理
  public init(
    windowManager: WindowManager,
    settingsManager: SettingsManager
  ) {
    self.windowManager = windowManager
    self.settingsManager = settingsManager
  }

  // MARK: - メニュー項目

  /// メニュー項目の一覧を返す。
  public var menuItems: [MenuBarItem] {
    [
      MenuBarItem(id: "show-window", title: "ウィンドウを表示") { [weak self] in
        self?.showWindow()
      },
      MenuBarItem(
        id: "rebuild-cache",
        title: isRebuildingCache ? "キャッシュを再構築中..." : "キャッシュを再構築"
      ) { [weak self] in
        guard let self else { return }
        Task { @MainActor in
          await self.rebuildCache()
        }
      },
      MenuBarItem(id: "settings", title: "設定…") { [weak self] in
        self?.openSettings()
      },
      MenuBarItem(id: "ai-usage", title: "AI利用枠…") { [weak self] in self?.onShowAIUsage?() },
      MenuBarItem(id: "capture-text", title: "画面の文字を読み取り…") { [weak self] in
        self?.onCaptureText?()
      },
      MenuBarItem(id: "quit", title: "終了") { [weak self] in
        self?.quit()
      },
    ]
  }

  // MARK: - 操作

  /// ランチャーウィンドウを表示する。
  public func showWindow() {
    windowManager.showLauncher()
  }

  /// キャッシュを再構築する。
  ///
  /// 実体処理は `onRebuildCache` で注入された `AppCoordinator` のフローに委譲する。
  /// スキャン結果を DB に保存し、ビューモデルへ再読み込みするまでが含まれる。
  /// スキャン中は `isRebuildingCache` が `true` になり、終了時（エラー時も含め）に `false` に戻る。
  public func rebuildCache() async {
    isRebuildingCache = true
    defer { isRebuildingCache = false }

    Self.logger.info("Starting cache rebuild")

    if let onRebuildCache {
      await onRebuildCache()
    } else {
      Self.logger.error("onRebuildCache is not configured; cache rebuild skipped")
    }

    Self.logger.info("Cache rebuild completed")
  }

  /// 設定ウィンドウを開く。
  ///
  /// 実体は `onOpenSettings` で注入された `AppCoordinator.openSettings()`。
  /// メニューバー・ランチャーの歯車・ランチャーの ⌘, は同じ入口を通る。
  public func openSettings() {
    if let onOpenSettings {
      onOpenSettings()
    } else {
      Self.logger.error("onOpenSettings is not configured; settings not opened")
    }
  }

  /// アプリケーションを終了する。
  public func quit() {
    NSApplication.shared.terminate(nil)
  }
}
