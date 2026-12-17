import Foundation
import ServiceManagement

// MARK: - ログイン項目管理

/// ログイン項目の状態取得と更新を抽象化する。
public protocol LaunchAtLoginManaging: Sendable {
  func isEnabled() async -> Bool
  func setEnabled(_ enabled: Bool) async throws
}

/// SMAppService を使うログイン項目マネージャ。
public struct SMAppServiceLaunchAtLoginManager: LaunchAtLoginManaging {

  public init() {}

  public func isEnabled() async -> Bool {
    await Task.detached(priority: .userInitiated) {
      SMAppService.mainApp.status == .enabled
    }.value
  }

  public func setEnabled(_ enabled: Bool) async throws {
    try await Task.detached(priority: .userInitiated) {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
    }.value
  }
}

// MARK: - 設定タブ

/// 設定画面のタブ種別。
public enum SettingsTab: String, CaseIterable, Sendable {
  case general
  case directories
  case commands
  case excludedApps
}

// MARK: - 設定変更種別

/// 設定変更の種別。変更内容に応じてランチャー側で必要な反映処理が異なる。
public enum SettingsChange: Sendable, Equatable {
  /// ViewModel の再読み込みのみで反映できる変更（エディタ/ターミナル/コマンド）
  case reloadOnly
  /// キャッシュ再スキャンが必要な変更（ディレクトリ/除外アプリ）
  case cacheInvalidated
  /// 自動更新タイマーの再起動が必要な変更（キャッシュ更新設定）
  case updateScheduleChanged
}

// MARK: - 設定画面ビューモデル

/// 設定画面のビューモデル。
///
/// `SettingsManager` をラップし、設定の読み書きロジックを提供する。
/// SwiftUI ビューはこの ViewModel を介して設定を操作する。
@MainActor
@Observable
public final class SettingsViewModel {

  // MARK: - 依存関係

  /// 設定の永続化を担う SettingsManager
  public let settingsManager: SettingsManager

  /// ログイン項目を操作するマネージャ
  private let launchAtLoginManager: any LaunchAtLoginManaging

  // MARK: - コールバック

  /// 設定が保存された後に呼ばれるコールバック
  public var onSettingsChanged: ((SettingsChange) -> Void)?

  // MARK: - 状態

  /// 現在選択中のタブ
  public var selectedTab: SettingsTab = .general

  /// 除外アプリタブで表示する全アプリ一覧（外部から設定）
  public var allApps: [AppItem] = []

  /// インストール済みエディタ一覧（外部から設定）
  public var installedEditors: [EditorInfo] = []

  /// インストール済みターミナル一覧（外部から設定）
  public var installedTerminals: [TerminalInfo] = []

  /// ログイン時に起動するかどうか。
  public private(set) var launchAtLogin = false

  /// ログイン項目の状態を取得・更新しているかどうか。
  public private(set) var isUpdatingLaunchAtLogin = false

  // MARK: - 算出プロパティ

  /// 現在の設定（SettingsManager のプロキシ）
  public var settings: Settings {
    settingsManager.settings
  }

  /// アプリケーションバージョン（`.app` 以外で起動した場合は開発ビルドとして表示する）
  public var version: String {
    Ignitero.version ?? "開発ビルド"
  }

  // MARK: - 初期化

  /// SettingsViewModel を初期化する。
  ///
  /// - Parameter settingsManager: 設定の永続化を担う SettingsManager
  /// - Parameter launchAtLoginManager: ログイン項目を操作するマネージャ
  public init(
    settingsManager: SettingsManager,
    launchAtLoginManager: any LaunchAtLoginManaging = SMAppServiceLaunchAtLoginManager()
  ) {
    self.settingsManager = settingsManager
    self.launchAtLoginManager = launchAtLoginManager
  }

  // MARK: - ログイン時起動

  /// ログイン項目の現在状態を読み込む。
  public func refreshLaunchAtLogin() async {
    isUpdatingLaunchAtLogin = true
    let enabled = await launchAtLoginManager.isEnabled()
    launchAtLogin = enabled
    isUpdatingLaunchAtLogin = false
  }

  /// ログイン時起動の有効/無効を切り替える。
  ///
  /// - Parameter enabled: `true` で有効化、`false` で無効化
  /// - Throws: SMAppService の register/unregister に失敗した場合
  public func setLaunchAtLogin(_ enabled: Bool) async throws {
    let previousValue = launchAtLogin
    launchAtLogin = enabled
    isUpdatingLaunchAtLogin = true
    do {
      try await launchAtLoginManager.setEnabled(enabled)
      launchAtLogin = await launchAtLoginManager.isEnabled()
      isUpdatingLaunchAtLogin = false
    } catch {
      launchAtLogin = previousValue
      isUpdatingLaunchAtLogin = false
      throw error
    }
  }

  // MARK: - 全般タブ

  /// デフォルトエディタを変更する。
  ///
  /// - Parameter editor: 新しいデフォルトエディタ
  /// - Throws: 設定の保存に失敗した場合
  public func setDefaultEditor(_ editor: EditorType) throws {
    try settingsManager.updateSettings { $0.defaultEditor = editor }
    onSettingsChanged?(.reloadOnly)
  }

  /// デフォルトターミナルを変更する。
  ///
  /// - Parameter terminal: 新しいデフォルトターミナル
  /// - Throws: 設定の保存に失敗した場合
  public func setDefaultTerminal(_ terminal: TerminalType) throws {
    try settingsManager.updateSettings { $0.defaultTerminal = terminal }
    onSettingsChanged?(.reloadOnly)
  }

  /// キャッシュ更新設定を変更する。
  ///
  /// - Parameter cacheSettings: 新しいキャッシュ更新設定
  /// - Throws: 設定の保存に失敗した場合
  public func setCacheUpdateSettings(_ cacheSettings: CacheUpdateSettings) throws {
    try settingsManager.updateSettings { $0.cacheUpdate = cacheSettings }
    onSettingsChanged?(.updateScheduleChanged)
  }

  // MARK: - ディレクトリタブ

  /// フォルダ選択画面から初期設定で登録する。登録済みなら個別設定を保持する。
  func registerDirectory(at path: String) throws -> Bool {
    let normalized = DirectoryScanner.normalizedRegisteredPath(path)
    guard
      !settings.registeredDirectories.contains(where: {
        DirectoryScanner.normalizedRegisteredPath($0.path) == normalized
      })
    else { return false }

    try addDirectory(
      path: path, parentOpenMode: .editor, subdirsOpenMode: .editor, scanForApps: false)
    return true
  }

  /// ディレクトリを追加する。
  ///
  /// - Parameters:
  ///   - path: ディレクトリパス
  ///   - parentOpenMode: 親ディレクトリのオープンモード
  ///   - subdirsOpenMode: サブディレクトリのオープンモード
  ///   - scanForApps: アプリスキャンを行うかどうか
  /// - Throws: 設定の保存に失敗した場合
  public func addDirectory(
    path: String,
    parentOpenMode: OpenMode,
    subdirsOpenMode: OpenMode,
    scanForApps: Bool
  ) throws {
    let dir = RegisteredDirectory(
      path: path,
      parentOpenMode: parentOpenMode,
      subdirsOpenMode: subdirsOpenMode,
      scanForApps: scanForApps
    )
    try settingsManager.addDirectory(dir)
    onSettingsChanged?(.cacheInvalidated)
  }

  /// 指定インデックスのディレクトリを削除する。
  ///
  /// - Parameter index: 削除するディレクトリのインデックス
  /// - Throws: 設定の保存に失敗した場合
  public func removeDirectory(at index: Int) throws {
    guard settingsManager.settings.registeredDirectories.indices.contains(index) else { return }
    try settingsManager.updateSettings {
      $0.registeredDirectories.remove(at: index)
    }
    onSettingsChanged?(.cacheInvalidated)
  }

  /// 指定インデックスのディレクトリを更新する。
  ///
  /// - Parameters:
  ///   - index: 更新するディレクトリのインデックス
  ///   - directory: 新しいディレクトリ設定
  /// - Throws: 設定の保存に失敗した場合
  public func updateDirectory(at index: Int, _ directory: RegisteredDirectory) throws {
    guard settingsManager.settings.registeredDirectories.indices.contains(index) else { return }
    try settingsManager.updateSettings {
      $0.registeredDirectories[index] = directory
    }
    onSettingsChanged?(.cacheInvalidated)
  }

  // MARK: - コマンドタブ

  /// カスタムコマンドを追加する。
  ///
  /// - Parameters:
  ///   - alias: コマンドのエイリアス
  ///   - command: 実行するコマンド
  ///   - workingDirectory: 作業ディレクトリ（省略可）
  /// - Throws: 設定の保存に失敗した場合
  public func addCommand(
    alias: String,
    command: String,
    workingDirectory: String?
  ) throws {
    let cmd = CustomCommand(
      alias: alias,
      command: command,
      workingDirectory: workingDirectory
    )
    try settingsManager.addCommand(cmd)
    onSettingsChanged?(.reloadOnly)
  }

  /// 指定インデックスのコマンドを削除する。
  ///
  /// - Parameter index: 削除するコマンドのインデックス
  /// - Throws: 設定の保存に失敗した場合
  public func removeCommand(at index: Int) throws {
    guard settingsManager.settings.customCommands.indices.contains(index) else { return }
    try settingsManager.updateSettings {
      $0.customCommands.remove(at: index)
    }
    onSettingsChanged?(.reloadOnly)
  }

  /// 指定インデックスのコマンドを更新する。
  ///
  /// - Parameters:
  ///   - index: 更新するコマンドのインデックス
  ///   - command: 新しいコマンド設定
  /// - Throws: 設定の保存に失敗した場合
  public func updateCommand(at index: Int, _ command: CustomCommand) throws {
    guard settingsManager.settings.customCommands.indices.contains(index) else { return }
    try settingsManager.updateSettings {
      $0.customCommands[index] = command
    }
    onSettingsChanged?(.reloadOnly)
  }

  // MARK: - 除外アプリタブ

  /// アプリの除外状態をトグルする。
  ///
  /// 除外リストに含まれている場合は削除し、含まれていない場合は追加する。
  /// - Parameter appName: アプリ表示名またはバンドル名（例: "Safari" / "Safari.app"）
  /// - Throws: 設定の保存に失敗した場合
  public func toggleExcludedApp(_ appName: String) throws {
    try settingsManager.updateSettings { settings in
      if let index = settings.excludedApps.firstIndex(of: appName) {
        settings.excludedApps.remove(at: index)
      } else {
        settings.excludedApps.append(appName)
      }
    }
    onSettingsChanged?(.cacheInvalidated)
  }

  /// アプリが除外リストに含まれているかどうかを返す。
  ///
  /// - Parameter appName: アプリ表示名またはバンドル名（例: "Safari" / "Safari.app"）
  /// - Returns: 除外リストに含まれている場合は `true`
  public func isAppExcluded(_ appName: String) -> Bool {
    settingsManager.settings.excludedApps.contains(appName)
  }
}
