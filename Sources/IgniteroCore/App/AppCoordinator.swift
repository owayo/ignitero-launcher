import AppKit
import Foundation
import SwiftUI
import os

/// アプリケーション全体のコンポーネントを統合し、ライフサイクルを管理するコーディネーター。
///
/// 構成: `AppDelegate` → `GlobalShortcutManager` → `WindowManager` → `LauncherPanel` →
/// `LauncherView` → `SearchService` の全フローを接続し、
/// ランチャー表示・検索・起動・設定変更の一連の動作を統括する。
@MainActor
@Observable
public final class AppCoordinator {

  private static let logger = Logger(
    subsystem: "com.ignitero.launcher", category: "AppCoordinator")

  // MARK: - コアサービス

  /// 設定の永続化管理
  public let settingsManager: SettingsManager

  /// キャッシュデータベース
  public let cacheDatabase: any CacheDatabaseProtocol

  /// ウィンドウ表示/非表示管理
  public let windowManager: WindowManager

  /// ファジー検索サービス
  public let searchService: SearchService

  /// 計算式評価エンジン
  public let calculatorEngine: CalculatorEngine

  /// IME 制御コントローラ
  public let imeController: any IMEControlling

  /// アプリ/ディレクトリ/コマンド起動サービス
  public let launchService: any Launching

  /// アイコンキャッシュ管理
  public let iconCacheManager: IconCacheManager

  /// アプリケーションスキャナー
  public let appScanner: any AppScannerProtocol

  /// ディレクトリスキャナー
  public let directoryScanner: any DirectoryScannerProtocol

  /// 選択履歴
  public let selectionHistory: SelectionHistory

  // MARK: - アプリ層コーディネーター

  /// グローバルショートカット管理
  public let globalShortcut: GlobalShortcutManager

  /// メニューバーアクション
  public let menuBarActions: MenuBarActions

  /// キャッシュ初期スキャン/自動更新
  public let cacheBootstrap: CacheBootstrap

  /// アップデートチェッカー
  public let updateChecker: UpdateChecker

  // MARK: - UIコンポーネント

  /// ランチャービューモデル
  public let launcherViewModel: LauncherViewModel

  /// 設定ビューモデル
  public let settingsViewModel: SettingsViewModel

  /// 設定ウィンドウの表示（テスト時はスパイに差し替える）
  public let settingsPresenter: any SettingsPresenting

  /// ランチャーパネル
  public let launcherPanel: LauncherPanel

  /// エディタピッカーパネル
  public let editorPickerPanel: EditorPickerPanel

  /// ターミナルピッカーパネル
  public let terminalPickerPanel: TerminalPickerPanel

  /// Emoji ピッカーパネル
  public let emojiPickerPanel: EmojiPickerPanel

  public let ocrCoordinator = OCRCoordinator()
  public let embeddedToolsCoordinator = EmbeddedToolsCoordinator()

  /// 起動処理がすべて完了し、操作可能な状態かどうか
  public private(set) var isReady: Bool = false

  // MARK: - 初期化

  /// AppCoordinator を初期化し、全コンポーネントを接続する。
  ///
  /// - Parameters:
  ///   - settingsManager: 設定管理（テスト時に差し替え可能）
  ///   - cacheDatabase: キャッシュ DB（テスト時に差し替え可能）
  ///   - imeController: IME 制御（テスト時に差し替え可能）
  ///   - launchService: 起動サービス（テスト時に差し替え可能）
  ///   - appScanner: アプリスキャナー（テスト時に差し替え可能）
  ///   - directoryScanner: ディレクトリスキャナー（テスト時に差し替え可能）
  ///   - selectionHistory: 選択履歴（テスト時に差し替え可能）
  ///   - urlSession: HTTP セッション（テスト時に差し替え可能）
  ///   - settingsPresenter: 設定ウィンドウの表示（テスト時に差し替え可能。nil なら
  ///     `SettingsWindowController` を作り、アプリの活性化ポリシーを実際に操作する）
  public init(
    settingsManager: SettingsManager? = nil,
    cacheDatabase: (any CacheDatabaseProtocol)? = nil,
    imeController: (any IMEControlling)? = nil,
    launchService: (any Launching)? = nil,
    appScanner: (any AppScannerProtocol)? = nil,
    directoryScanner: (any DirectoryScannerProtocol)? = nil,
    selectionHistory: SelectionHistory? = nil,
    urlSession: (any URLSessionProtocol)? = nil,
    settingsPresenter: (any SettingsPresenting)? = nil,
    shortcutDebounceInterval: Duration = .milliseconds(300)
  ) {
    // コアサービスを初期化する
    let settings = settingsManager ?? SettingsManager()
    self.settingsManager = settings

    if let db = cacheDatabase {
      self.cacheDatabase = db
    } else {
      let dbPath = Self.defaultDatabasePath()
      do {
        self.cacheDatabase = try CacheDatabase(path: dbPath)
      } catch {
        Self.logger.error("Failed to open cache database: \(error.localizedDescription)")
        // インメモリデータベースへフォールバックする
        do {
          self.cacheDatabase = try CacheDatabase.inMemory()
        } catch {
          fatalError("Failed to create in-memory cache database: \(error)")
        }
      }
    }

    self.searchService = SearchService()
    self.calculatorEngine = CalculatorEngine()
    self.imeController = imeController ?? IMEController()
    self.launchService = launchService ?? LaunchService()
    self.iconCacheManager = IconCacheManager()

    let scanner = appScanner ?? AppScanner(iconCacheManager: self.iconCacheManager)
    self.appScanner = scanner

    let dirScanner = directoryScanner ?? DirectoryScanner()
    self.directoryScanner = dirScanner

    let history =
      selectionHistory
      ?? SelectionHistory(filePath: Self.defaultHistoryPath())
    self.selectionHistory = history

    // WindowManager を初期化する
    let wm = WindowManager()
    self.windowManager = wm

    // グローバルショートカット管理を初期化する
    self.globalShortcut = GlobalShortcutManager(
      windowManager: wm,
      imeController: self.imeController,
      debounceInterval: shortcutDebounceInterval
    )

    // メニューバー操作を初期化する
    self.menuBarActions = MenuBarActions(
      windowManager: wm,
      settingsManager: settings
    )

    // キャッシュ更新制御を初期化する
    self.cacheBootstrap = CacheBootstrap(
      settingsManager: settings,
      cacheDatabase: self.cacheDatabase,
      appScanner: scanner,
      directoryScanner: dirScanner
    )

    // アップデートチェッカーを初期化する
    self.updateChecker = UpdateChecker(
      session: urlSession ?? URLSession.shared,
      settingsManager: settings
    )

    // ViewModel 群を初期化する
    let launcherVM = LauncherViewModel(
      searchService: self.searchService,
      calculatorEngine: self.calculatorEngine
    )
    self.launcherViewModel = launcherVM

    let settingsVM = SettingsViewModel(settingsManager: settings)
    // インストール済みエディタ/ターミナルを設定
    settingsVM.installedEditors = self.launchService.availableEditors().filter { $0.installed }
    settingsVM.installedTerminals = self.launchService.availableTerminals().filter { $0.installed }
    self.settingsViewModel = settingsVM
    self.settingsPresenter = settingsPresenter ?? SettingsWindowController(viewModel: settingsVM)

    // パネル群を初期化する
    self.launcherPanel = LauncherPanel()
    self.editorPickerPanel = EditorPickerPanel()
    self.terminalPickerPanel = TerminalPickerPanel()
    self.emojiPickerPanel = EmojiPickerPanel()

    // ランチャーパネルを WindowManager に接続する
    wm.launcherPanel = self.launcherPanel
    embeddedToolsCoordinator.model.onActivityChanged = { [weak wm] active in
      if active { wm?.showPicker() } else { wm?.hidePicker() }
    }
    ocrCoordinator.onActivityChanged = { [weak wm] active in
      if active { wm?.showPicker() } else { wm?.hidePicker() }
    }

    // 設定変更時に変更種別へ応じた反映を行う
    // - reloadOnly: コマンド/エディタ/ターミナル変更 → ViewModel 再読込のみ
    // - cacheInvalidated: ディレクトリ/除外アプリ変更 → キャッシュ再構築
    // - updateScheduleChanged: 自動更新設定変更 → タイマー再起動 + 再読込
    settingsViewModel.onSettingsChanged = { [weak self] change in
      guard let self else { return }
      switch change {
      case .reloadOnly:
        self.reloadDataFromSettings()
      case .cacheInvalidated:
        Task { await self.rebuildCacheAndReload() }
      case .updateScheduleChanged:
        self.reloadDataFromSettings()
        self.cacheBootstrap.startAutoUpdate()
      }
    }

    // スキャン完了（起動時・自動更新・手動再構築すべて）でビューモデルへ再読込する
    // スキャン済みの全アプリ一覧を受け取るため、設定画面用の再スキャンは発生しない
    cacheBootstrap.onScanCompleted = { [weak self] scannedAllApps in
      await self?.loadCacheDataIntoViewModel(scannedAllApps: scannedAllApps)
    }

    // アップデートバナーの非表示操作を設定へ永続化する（再起動時の再表示を防ぐ）
    launcherVM.onUpdateBannerDismissed = { [weak self] version in
      self?.persistDismissedUpdateVersion(version)
    }

    // メニューバーからのキャッシュ再構築要求は AppCoordinator の再構築フローに委譲する
    // （これによりスキャン結果が DB に保存され、ビューモデルへ再反映される）
    menuBarActions.onRebuildCache = { [weak self] in
      await self?.rebuildCacheAndReload()
    }
    menuBarActions.onShowAIUsage = { [weak self] in self?.showAIUsage() }
    menuBarActions.onCaptureText = { [weak self] in self?.startOCR() }
    menuBarActions.onOpenSettings = { [weak self] in self?.openSettings() }

    wm.onShowLauncher = { [weak self] in
      guard let self else { return }
      self.embeddedToolsCoordinator.close()
      self.launcherViewModel.clearSearch()
      // 空クエリの検索結果 = 最近使った項目。SwiftUI の onChange は searchQuery が
      // 既に空のときは発火しないため、ここで明示的に実行しないと
      // 「起動直後は履歴が出ず、一度入力して消したときだけ出る」という挙動になる。
      self.launcherViewModel.updateSearch()
      self.windowManager.resizeForContent(self.launcherViewModel.layoutState)
      self.launcherViewModel.focusTrigger += 1
    }

    // モニター経由の自動非表示時に検索もクリアする
    wm.onAutoDismiss = { [weak self] in
      self?.launcherViewModel.clearSearch()
    }

    // キーイベントモニターのハンドラ設定
    wm.onKeyEvent = { [weak self] event -> Bool in
      guard let self else { return false }
      return self.handleLauncherKeyEvent(event)
    }

    // ピッカーを全て閉じるコールバック（ショートカットでトグル時に使用）
    wm.onCloseAllPickers = { [weak self] in
      self?.closeTransientPanels()
    }
  }

  // MARK: - ライフサイクル

  /// アプリケーション起動時の初期化フローを実行する。
  ///
  /// 1. 設定の読み込み
  /// 2. 選択履歴の読み込み
  /// 3. グローバルショートカットの登録
  /// 4. ランチャーパネルへの SwiftUI ビュー設定
  /// 5. 初期キャッシュスキャン
  /// 6. アップデートチェック
  /// 7. 自動更新タイマーの開始（有効な場合）
  public func start() async {
    // 1. 設定を読み込む
    do {
      try settingsManager.load()
      Self.logger.info("Settings loaded")
    } catch {
      Self.logger.error("Failed to load settings: \(error.localizedDescription)")
    }

    // 2. 選択履歴を読み込む
    do {
      try selectionHistory.load()
      Self.logger.info("Selection history loaded")
    } catch {
      Self.logger.error("Failed to load selection history: \(error.localizedDescription)")
    }

    // 3. グローバルショートカットを設定する
    globalShortcut.setup()
    Self.logger.info("Global shortcut registered")

    // 4. LauncherView をランチャーパネルへ設定する
    setupLauncherView()

    // 5. 初回キャッシュスキャンを実行する
    // スキャンが走った場合は onScanCompleted 経由で再読込済みのため、
    // スキップされた場合のみ既存キャッシュから読み込む
    let didScan = await cacheBootstrap.performInitialScan()
    if !didScan {
      await loadCacheDataIntoViewModel()
    }
    Self.logger.info("Initial cache scan completed")

    // 6. アップデートを確認する
    await checkForUpdates()

    // 7. 必要なら自動更新タイマーを開始する
    cacheBootstrap.startAutoUpdate()

    // 起動完了
    isReady = true
    Self.logger.info("App coordinator started")
  }

  /// アプリケーション終了時のクリーンアップを実行する。
  ///
  /// ショートカットの解除、自動更新の停止、状態の保存を行う。
  public func shutdown() {
    embeddedToolsCoordinator.close()
    ocrCoordinator.cancel()
    // ショートカットを解除する
    globalShortcut.teardown()

    // 自動更新を停止する
    cacheBootstrap.stopAutoUpdate()

    // 選択履歴を保存する
    do {
      try selectionHistory.save()
    } catch {
      Self.logger.error("Failed to save selection history: \(error.localizedDescription)")
    }

    // 設定は変更時に保存済み。終了時の再保存で、起動中の外部編集・削除を上書きしない。

    Self.logger.info("App coordinator shut down")
  }

  // MARK: - ランチャーフロー

  /// 検索結果を選択実行する。
  ///
  /// 結果の種別に応じてアプリ起動、ディレクトリオープン、コマンド実行を行い、
  /// app/directory/command の選択履歴を記録してランチャーを非表示にする。
  /// Web検索・Emoji・カラーピッカーは一過性アクションのため履歴に記録しない。
  /// - Parameter result: 実行する検索結果
  public func executeResult(_ result: SearchResult) {
    // 即時アクション（Web検索・Emoji・カラーピッカー）はアプリがアクティブなうちに同期実行し、
    // 履歴には記録せず早期 return する。
    // これらは path が空または一過性の URL で、検索結果（appsByPath/dirsByPath/commandsByIdentifier）
    // へ復元できないため履歴ブースト・最近使った項目に出ない。記録すると keyword ごとに別エントリが
    // 際限なく蓄積し、最大 50 件の履歴枠を圧迫して正規のアプリ/ディレクトリ履歴を押し出してしまう。
    switch result.kind {
    case .aiUsage:
      showAIUsage()
      return
    case .ocr:
      startOCR()
      return
    case .webSearch:
      if let url = URL(string: result.path) {
        NSWorkspace.shared.open(url)
      }
      dismissLauncher()
      return
    case .emoji:
      dismissLauncher()
      showEmojiPicker()
      return
    case .colorPicker:
      dismissLauncher()
      Task {
        try? await Task.sleep(nanoseconds: 300_000_000)
        self.showColorPicker()
      }
      return
    case .app, .directory, .command:
      break
    }

    // 選択履歴を記録する（履歴で復元可能な app/directory/command のみ）。
    // 検索時の比較（applyHistoryBoost）と同じ正規化を施して保存する。
    // 生クエリのまま保存すると "Xcode" と正規化済みクエリ "xcode" が一致せず履歴ブーストが効かない。
    selectionHistory.record(
      keyword: SearchQueryNormalizer.normalize(launcherViewModel.searchQuery),
      path: result.path
    )

    // ViewModel 側の履歴も即時更新する
    launcherViewModel.history = selectionHistory.allEntries

    // 非同期アクション（アプリ、ディレクトリ、コマンド）を実行する
    Task {
      do {
        switch result.kind {
        case .app:
          try await launchService.launchApp(at: result.path)
        case .directory:
          // Finder 指定は editor: nil で openDirectory の Finder 分岐へ渡す。
          // 個別指定が無い・未知のエディタは既定エディタで開く。
          let defaultEditor = settingsManager.settings.defaultEditor
          let editorType: EditorType? = result.directoryEditorRawValue(
            defaultEditorRawValue: defaultEditor.rawValue
          ).map { EditorType(rawValue: $0) ?? defaultEditor }
          Self.logger.info(
            "Open directory: result.editor=\(result.editor ?? "nil", privacy: .public), opensInFinder=\(result.opensInFinder, privacy: .public), defaultEditor=\(defaultEditor.rawValue, privacy: .public), resolved=\(editorType?.rawValue ?? "finder", privacy: .public)"
          )
          try await launchService.openDirectory(result.path, editor: editorType)
        case .command:
          if let command = result.command {
            let terminal = settingsManager.settings.defaultTerminal
            try await launchService.executeCommand(
              command,
              workingDirectory: result.workingDirectory,
              terminal: terminal
            )
          }
        case .webSearch, .emoji, .colorPicker, .ocr, .aiUsage:
          break
        }
      } catch {
        Self.logger.error("Failed to execute result: \(error.localizedDescription)")
      }
    }

    // 検索状態をクリアしてランチャーを閉じる
    dismissLauncher()
  }

  /// ランチャーパネルのキーダウンイベントを処理する。
  ///
  /// TextField がキーを消費する前にインターセプトし、
  /// 矢印キー・Escape・左右キー（エディタ/ターミナルピッカー）を処理する。
  /// - Parameter event: キーダウンイベント
  /// - Returns: イベントを消費した場合は `true`
  private func handleLauncherKeyEvent(_ event: NSEvent) -> Bool {
    Self.logger.debug(
      "Key event: keyCode=\(event.keyCode), modifiers=\(event.modifierFlags.rawValue)")
    if Self.isOpenSettingsShortcut(event) {
      // 押しっぱなしの連続入力では開き直さない
      if !event.isARepeat {
        openSettings()
      }
      return true
    }
    switch event.keyCode {
    case 126:  // 上矢印キー
      launcherViewModel.moveSelectionUp()
      HapticService.selectionChanged()
      return true
    case 125:  // 下矢印キー
      launcherViewModel.moveSelectionDown()
      HapticService.selectionChanged()
      return true
    case 53:  // Escキー
      dismissLauncher()
      return true
    case 123:  // 左矢印キー
      Self.logger.debug(
        "Left arrow: results=\(self.launcherViewModel.searchResults.count), index=\(self.launcherViewModel.selectedIndex)"
      )
      if let action = launcherViewModel.handleSpecialKey(.left, modifiers: event.modifierFlags) {
        Self.logger.debug("Left arrow action: \(String(describing: action))")
        handleSpecialKeyAction(action)
        return true
      }
      Self.logger.debug("Left arrow: no action (no directory selected?)")
      return false
    case 124:  // 右矢印キー
      Self.logger.debug(
        "Right arrow: results=\(self.launcherViewModel.searchResults.count), index=\(self.launcherViewModel.selectedIndex)"
      )
      if let action = launcherViewModel.handleSpecialKey(.right, modifiers: event.modifierFlags) {
        Self.logger.debug("Right arrow action: \(String(describing: action))")
        handleSpecialKeyAction(action)
        return true
      }
      Self.logger.debug("Right arrow: no action (no directory selected?)")
      return false
    default:
      return false
    }
  }

  /// ⌘, （macOS の「設定を開く」の標準ショートカット）かどうか。
  ///
  /// キーコードではなく入力文字で判定する。Dvorak などの配列ではカンマのキーの位置が違う。
  static func isOpenSettingsShortcut(_ event: NSEvent) -> Bool {
    let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
    return modifiers == .command && event.charactersIgnoringModifiers == ","
  }

  /// 特殊キーアクションを実行する。
  private func handleSpecialKeyAction(_ action: SpecialKeyAction) {
    switch action {
    case .dismiss:
      dismissLauncher()
    case .execute:
      if let result = launcherViewModel.confirmSelection() {
        executeResult(result)
      }
    case .copyCalculator:
      launcherViewModel.copyCalculatorResult()
    case .openInTerminal:
      if let result = launcherViewModel.confirmSelection() {
        openInTerminal(result.path)
      }
    case .showEditorPicker:
      if let result = launcherViewModel.confirmSelection() {
        let currentEditor = result.editor.flatMap { EditorType(rawValue: $0) }
        showEditorPicker(for: result.path, currentEditor: currentEditor)
      }
    case .showTerminalPicker:
      if let result = launcherViewModel.confirmSelection() {
        showTerminalPicker(for: result.path)
      }
    }
  }

  /// ランチャーを非表示にし、検索状態をクリアする。
  public func dismissLauncher() {
    launcherViewModel.clearSearch()
    windowManager.resizeForContent(launcherViewModel.layoutState)
    windowManager.hideLauncher()
  }

  /// 設定画面を開く。メニューバー・ランチャーの歯車・ランチャーの ⌘, の共通の入口。
  ///
  /// ランチャー（`.statusBar` レベル）とピッカー・AI 利用枠・OCR を先に閉じる。ランチャーを
  /// 残すと通常レベルの設定ウィンドウの上に重なり、キーボードの入力もランチャーに残る。
  /// ピッカー・AI 利用枠・OCR は Option+Space で閉じるのと同じく、一時的な画面として閉じる。
  public func openSettings() {
    dismissLauncher()
    closeTransientPanels()
    windowManager.hidePicker()
    settingsPresenter.present()
  }

  /// ピッカー・AI 利用枠・OCR を閉じる（ランチャーのトグル・設定を開くときに使う）。
  private func closeTransientPanels() {
    editorPickerPanel.dismissPanel()
    terminalPickerPanel.dismiss()
    emojiPickerPanel.dismissPanel()
    ocrCoordinator.cancel()
    embeddedToolsCoordinator.close()
  }

  public func startOCR() {
    embeddedToolsCoordinator.close()
    dismissLauncher()
    editorPickerPanel.dismissPanel()
    terminalPickerPanel.dismiss()
    emojiPickerPanel.dismissPanel()
    ocrCoordinator.start()
  }

  public func showAIUsage() {
    prepareEmbeddedTools()
    embeddedToolsCoordinator.showUsage()
  }

  private func prepareEmbeddedTools() {
    dismissLauncher()
    editorPickerPanel.dismissPanel()
    terminalPickerPanel.dismiss()
    emojiPickerPanel.dismissPanel()
    ocrCoordinator.cancel()
  }

  /// カラーピッカーを表示し、選択色の HEX をクリップボードにコピーする。
  private func showColorPicker() {
    NSColorSampler().show { selectedColor in
      guard let selectedColor else { return }
      guard let color = selectedColor.usingColorSpace(.sRGB) else { return }
      let hex = Self.hexString(
        red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
      Task { @MainActor in
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(hex, forType: .string)
      }
    }
  }

  /// Emoji ピッカーを表示し、選択された絵文字をクリップボードにコピーする。
  private func showEmojiPicker() {
    // 他ピッカー（Editor/Terminal）と同様に isPickerVisible を立てる。
    // これを怠ると emoji 表示中の Option+Space で toggleLauncher が onCloseAllPickers を
    // 呼ばず、emoji パネルが残ったままランチャーが二重表示される。
    windowManager.showPicker()
    emojiPickerPanel.show { emoji in
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(emoji, forType: .string)
      HapticService.confirmed()
    }
    emojiPickerPanel.onDismiss = { [weak self] in
      // 選択確定・Escape・外部クローズのいずれも dismissPanel → onDismiss を通るため、
      // ここで picker 状態を解除して isPickerVisible を false に戻す。
      self?.windowManager.hidePicker()
      self?.emojiPickerPanel.onDismiss = nil
    }
  }

  /// デフォルトターミナルで指定ディレクトリを開く。
  ///
  /// - Parameter path: ディレクトリパス
  public func openInTerminal(_ path: String) {
    let terminal = settingsManager.settings.defaultTerminal
    Task {
      do {
        try await launchService.openInTerminal(path, terminal: terminal)
      } catch {
        Self.logger.error("Failed to open in terminal: \(error.localizedDescription)")
      }
    }
    dismissLauncher()
  }

  /// エディタピッカーを表示する。
  ///
  /// Tauri と同様のフロー: ランチャーを隠す → ピッカーを最前面に表示。
  /// - Parameters:
  ///   - directoryPath: 開くディレクトリのパス
  ///   - currentEditor: 初期選択するエディタ（ディレクトリに紐づくエディタ）
  public func showEditorPicker(for directoryPath: String, currentEditor: EditorType? = nil) {
    let editors = launchService.availableEditors().filter { $0.installed }
    let frame = launcherPanel.frame

    // 既定選択: ディレクトリに紐づくエディタ → 設定の既定エディタの順でフォールバックする
    let defaultIndex =
      currentEditor.flatMap { editor in
        editors.firstIndex { $0.id == editor }
      } ?? editors.firstIndex { $0.id == settingsManager.settings.defaultEditor }

    // ピッカーを先に表示し、キーウィンドウを維持する
    windowManager.showPicker()
    editorPickerPanel.show(
      relativeTo: frame, editors: editors, directoryPath: directoryPath,
      defaultIndex: defaultIndex)

    // ピッカーがキーウィンドウになった後でランチャーを隠す
    windowManager.hideLauncher()

    // エディタ確定時のコールバック（TerminalPickerPanel と同方式）
    editorPickerPanel.onSelect = { [weak self] editor in
      guard let self else { return }
      Task {
        do {
          try await self.launchService.openDirectory(directoryPath, editor: editor)
        } catch {
          Self.logger.error("Failed to open in editor: \(error.localizedDescription)")
        }
      }
      // エディタ確定時はランチャーの検索もクリアする
      self.launcherViewModel.clearSearch()
      self.windowManager.resizeForContent(self.launcherViewModel.layoutState)
    }

    // ピッカーを閉じたときのコールバックを設定する
    editorPickerPanel.onDismiss = { [weak self] in
      self?.windowManager.hidePicker()
    }
  }

  /// ターミナルピッカーを表示する。
  ///
  /// Tauri と同様のフロー: ランチャーを隠す → ピッカーを最前面に表示。
  /// - Parameter directoryPath: 開くディレクトリのパス
  public func showTerminalPicker(for directoryPath: String) {
    let terminals = launchService.availableTerminals().filter { $0.installed }
    let frame = launcherPanel.frame

    // 既定ターミナルのインデックスを特定する
    let defaultTerminal = settingsManager.settings.defaultTerminal
    let defaultIndex = terminals.firstIndex { $0.id == defaultTerminal } ?? 0

    // ピッカーを先に表示し、キーウィンドウを維持する
    windowManager.showPicker()
    terminalPickerPanel.show(relativeTo: frame, terminals: terminals, defaultIndex: defaultIndex)

    // ピッカーがキーウィンドウになった後でランチャーを隠す
    windowManager.hideLauncher()
    Self.logger.info("showTerminalPicker: panel visible=\(self.terminalPickerPanel.isVisible)")

    // TerminalPickerPanel のコールバックを設定する
    terminalPickerPanel.onSelect = { [weak self] terminal in
      guard let self else { return }
      Task {
        do {
          try await self.launchService.openInTerminal(directoryPath, terminal: terminal)
        } catch {
          Self.logger.error(
            "Failed to open in terminal picker: \(error.localizedDescription)")
        }
      }
      self.windowManager.hidePicker()
    }

    terminalPickerPanel.onDismiss = { [weak self] in
      self?.windowManager.hidePicker()
    }
  }

  // MARK: - 設定連携

  /// 設定変更後にキャッシュデータを再読み込みする。
  ///
  /// 設定画面でディレクトリやコマンドが変更された際に呼び出す。
  public func reloadDataFromSettings() {
    launcherViewModel.commands = settingsManager.settings.customCommands
    launcherViewModel.defaultEditorRawValue = settingsManager.settings.defaultEditor.rawValue
    let terminalType = settingsManager.settings.defaultTerminal
    launcherViewModel.defaultTerminalName = LaunchService.displayName(for: terminalType)
    // データだけの変更では検索文字列の onChange が発火せず、古いコマンドが残る。
    if windowManager.isLauncherVisible {
      launcherViewModel.refreshSearchResults()
    }
  }

  // MARK: - 非公開ヘルパー

  /// ランチャーパネルに LauncherView を設定する。
  private func setupLauncherView() {
    let view = LauncherView(
      viewModel: launcherViewModel,
      onExecute: { [weak self] result in
        self?.executeResult(result)
      },
      onDismiss: { [weak self] in
        self?.dismissLauncher()
      },
      onShowEditorPicker: { [weak self] path in
        self?.showEditorPicker(for: path)
      },
      onShowTerminalPicker: { [weak self] path in
        self?.showTerminalPicker(for: path)
      },
      onOpenInTerminal: { [weak self] path in
        self?.openInTerminal(path)
      },
      onContentLayoutChanged: { [weak self] layout in
        self?.windowManager.resizeForContent(layout)
      },
      onRefreshCache: { [weak self] in
        guard let self else { return }
        Task { @MainActor in
          await self.rebuildCacheAndReload()
        }
      },
      onOpenSettings: { [weak self] in
        self?.openSettings()
      }
    )

    launcherPanel.setContentView(view)

    // 初期サイズを設定する
    let frame = NSRect(
      x: launcherPanel.frame.origin.x,
      y: launcherPanel.frame.origin.y,
      width: WindowManager.width,
      height: WindowManager.minHeight
    )
    launcherPanel.setFrame(frame, display: false, animate: false)
  }

  /// キャッシュを再構築し、ビューモデルにデータを再読み込みする。
  ///
  /// 再読込は CacheBootstrap.onScanCompleted 経由で行われる。
  /// 再構築中の要求（メニュー連打・設定変更・自動更新との並走）は捨てずに、
  /// 走行中のスキャンが終わったあとの再スキャンとして CacheBootstrap に予約する。
  /// 捨てると、スキャン中に変えた除外アプリ・登録ディレクトリがキャッシュへ反映されない。
  public func rebuildCacheAndReload() async {
    guard !cacheBootstrap.isScanning else {
      Self.logger.info("Cache rebuild already in progress; rescan scheduled")
      await cacheBootstrap.rebuildCache()
      return
    }
    launcherViewModel.isScanning = true
    defer { launcherViewModel.isScanning = false }
    await cacheBootstrap.rebuildCache()
  }

  /// キャッシュデータをビューモデルに読み込む。
  ///
  /// - Parameter scannedAllApps: スキャン直後に呼ばれる場合の全アプリ一覧
  ///   （除外フィルタ前）。nil の場合（起動時のスキャンスキップ時）は
  ///   設定画面用にバックグラウンドでスキャンする。
  private func loadCacheDataIntoViewModel(scannedAllApps: [AppItem]? = nil) async {
    var cacheLoadSucceeded = true
    do {
      let apps = try await cacheDatabase.loadApps()
      let directories = try await cacheDatabase.loadDirectories()
      launcherViewModel.apps = apps
      launcherViewModel.directories = directories
    } catch {
      cacheLoadSucceeded = false
      Self.logger.error("Failed to load cache data: \(error.localizedDescription)")
    }

    // 設定からコマンドを読み込む
    launcherViewModel.commands = settingsManager.settings.customCommands

    // エディタアイコンパスを読み込む
    let editors = launchService.availableEditors()
    var iconPaths: [String: String] = [:]
    for editor in editors where editor.installed {
      if let iconPath = editor.iconPath {
        iconPaths[editor.id.rawValue] = iconPath
      }
    }
    launcherViewModel.editorIconPaths = iconPaths
    launcherViewModel.defaultEditorRawValue = settingsManager.settings.defaultEditor.rawValue

    // 既定ターミナルの表示名を読み込む
    let terminalType = settingsManager.settings.defaultTerminal
    launcherViewModel.defaultTerminalName = LaunchService.displayName(for: terminalType)

    // 設定画面の除外アプリ一覧向けの全アプリ一覧（除外フィルタなし）
    if let scannedAllApps {
      settingsViewModel.allApps = scannedAllApps
    } else {
      do {
        settingsViewModel.allApps = try await appScanner.scanApplications(excludedApps: [])
      } catch {
        Self.logger.error("Failed to scan apps for settings: \(error.localizedDescription)")
      }
    }

    // 削除済みアプリやディレクトリの履歴を削除する
    // キャッシュ DB、スキャナー、カスタムコマンド識別子をすべて有効とみなす。
    // キャッシュ読込に失敗した場合は validPaths が不完全になり
    // 有効な履歴まで消してしまうため、purge をスキップする。
    // 設定ファイルを読めていない（I/O エラー）間も、登録ディレクトリとコマンドが既定値（空）の
    // まま validPaths が作られ、終了時の保存で履歴の消失が永続化されるため purge しない。
    if cacheLoadSucceeded, !settingsManager.loadFailed {
      var validPaths = Set<String>()
      for app in launcherViewModel.apps { validPaths.insert(app.path) }
      for dir in launcherViewModel.directories { validPaths.insert(dir.path) }
      for command in launcherViewModel.commands { validPaths.insert(command.historyIdentifier) }
      for app in settingsViewModel.allApps { validPaths.insert(app.path) }
      validPaths.formUnion(
        Self.historyPathsUnderUnverifiedRoots(
          registeredRoots: settingsManager.settings.registeredDirectories.map(\.path),
          cachedPaths: launcherViewModel.apps.map(\.path)
            + launcherViewModel.directories.map(\.path),
          history: selectionHistory.allEntries))
      selectionHistory.purgeInvalidPaths(validPaths)
    }

    // 履歴を読み込む
    launcherViewModel.history = selectionHistory.allEntries
    // 入力中のクエリと空クエリの履歴表示を、最新のキャッシュ・履歴で再計算する。
    // 非表示中は clearSearch でクリアした状態を維持する。
    if windowManager.isLauncherVisible {
      launcherViewModel.refreshSearchResults()
    }
  }

  /// アップデートチェックを実行する。
  private func checkForUpdates() async {
    // `.app` 以外（`swift run` 等）ではバージョンを特定できない。比較の基準が無い状態で
    // 判定すると「常に通知」か「二度と通知しない」のどちらかに倒れるため、確認自体を行わない。
    guard let currentVersion = Ignitero.version else {
      Self.logger.debug("Skipping update check: application version is unavailable")
      return
    }
    let result = await updateChecker.checkForUpdate(currentVersion: currentVersion)
    if let result {
      launcherViewModel.showUpdateBanner(version: result.latestVersion)
    }
  }

  /// 非表示にされたアップデートバージョンを設定へ永続化する。
  private func persistDismissedUpdateVersion(_ version: String) {
    do {
      // 保存に失敗したときメモリ上の設定も巻き戻すため、必ず updateSettings を通す。
      // 素の代入 + save() だと「メモリは dismiss 済み・ディスクは未 dismiss」で乖離し、
      // 次に別の設定変更が成功した際に未保存の値が一緒に永続化されてしまう。
      try settingsManager.updateSettings { settings in
        var cache = settings.updateCache ?? UpdateCache()
        cache.dismissedVersion = version
        settings.updateCache = cache
      }
    } catch {
      Self.logger.error(
        "Failed to persist dismissed update version: \(error.localizedDescription)")
    }
  }

  // MARK: - 既定パス

  /// デフォルトのデータベースファイルパスを返す。
  private static func defaultDatabasePath() -> String {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let dir = home.appendingPathComponent(".cache/ignitero-launcher")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.appendingPathComponent("cache.db").path
  }

  /// デフォルトの選択履歴ファイルパスを返す。
  private static func defaultHistoryPath() -> String {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let dir = home.appendingPathComponent(".config/ignitero-launcher")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.appendingPathComponent("selection_history.json").path
  }

  // MARK: - 履歴 purge の判定

  /// キャッシュで中身を確かめられない登録ディレクトリ配下の履歴パスを返す。
  ///
  /// DirectoryScanner は読めない登録ディレクトリ（外付けドライブ未接続・権限拒否）を丸ごと
  /// 飛ばすため、その配下はキャッシュにも validPaths にも入らない。消えたとみなして purge すると、
  /// ドライブを接続し直しても使用回数と最近使った項目が戻らない。
  /// キャッシュに配下の項目が 1 件も無い登録ディレクトリは「前回のスキャンで中身を
  /// 確かめられなかった」とみなし、その配下の履歴を残す。キャッシュだけを読む起動経路でも
  /// 同じ判定になり、未接続のボリュームへの I/O も発生しない。
  /// （本当に削除された登録ディレクトリの履歴も残るが、検索結果には復元されず、
  /// 履歴の上限超過時に保持スコアの低い順で追い出される。）
  /// - Parameters:
  ///   - registeredRoots: 設定に登録されたディレクトリのパス
  ///   - cachedPaths: キャッシュにあるアプリ・ディレクトリのパス
  ///   - history: 選択履歴
  /// - Returns: purge の対象から外す履歴パス
  nonisolated static func historyPathsUnderUnverifiedRoots(
    registeredRoots: [String],
    cachedPaths: [String],
    history: [SelectionHistoryEntry]
  ) -> Set<String> {
    func isUnder(_ path: String, root: String) -> Bool {
      path == root || path.hasPrefix(root == "/" ? "/" : root + "/")
    }

    let roots = Set(registeredRoots.map(DirectoryScanner.normalizedRegisteredPath))
    let unverifiedRoots = roots.filter { root in
      // 親も登録されていれば、子自身のパスは親の一覧から入る。子の中身を読めた証拠は配下の項目だけ。
      let parent = (root as NSString).deletingLastPathComponent
      let mayBeListedByParent = parent != root && roots.contains(parent)
      return !cachedPaths.contains { path in
        if path == root { return !mayBeListedByParent }
        return isUnder(path, root: root)
      }
    }
    guard !unverifiedRoots.isEmpty else { return [] }

    return Set(
      history.map(\.selectedPath).filter { path in
        unverifiedRoots.contains { isUnder(path, root: $0) }
      })
  }

  // MARK: - カラーピッカー

  /// sRGB の各成分（0〜1）を `#RRGGBB` に変換する。
  ///
  /// 8bit への変換は四捨五入する。切り捨てると、画面の色空間から sRGB へ変換したときの
  /// 誤差（例: 11/255 が 10.99999… になる）で元の色より 1 小さい値になる。
  /// 範囲外と NaN は 0〜255 に収める（`Int(_:)` は NaN で停止するため）。
  nonisolated static func hexString(red: CGFloat, green: CGFloat, blue: CGFloat) -> String {
    func byte(_ component: CGFloat) -> Int {
      guard !component.isNaN else { return 0 }
      return Int((min(max(component, 0), 1) * 255).rounded())
    }
    return String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue))
  }
}
