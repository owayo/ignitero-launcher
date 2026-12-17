import AppKit
import SwiftUI

// MARK: - フォルダ選択

/// 設定画面でフォルダを 1 つ選ばせる。
///
/// `NSOpenPanel` は設定ウィンドウのシートとして出す。`runModal()` のアプリモーダルだと、
/// 選び終わるまでランチャーなど他のウィンドウも操作できなくなるため。
/// 親ウィンドウが無い・表示されていないときだけ `runModal()` で出す
/// (ウィンドウの外で `SettingsView` を表示しても選べるようにする)。
///
/// 一度に出すパネルは 1 つだけで、表示中の要求は無視する。完了ハンドラは要求ごとの ID と
/// 照合し、`cancel()` の後や次の要求に古い結果を反映しない。
@MainActor
public final class DirectoryChooser {

  /// 表示中の要求。完了ハンドラは ID が一致するときだけ結果を反映する。
  private struct Request {
    let id: UInt64
    let panel: NSOpenPanel
  }

  /// シートを付ける設定ウィンドウ。nil のときはアプリモーダル (runModal) で出す。
  public weak var parentWindow: NSWindow?

  /// 表示中かどうか（二重表示を防ぐ）
  public private(set) var isPresenting = false

  /// パネルを出す処理。親ウィンドウと、選ばれた URL (取り消しは nil) を受け取る完了ハンドラを渡す。
  typealias Present =
    @MainActor (NSOpenPanel, NSWindow?, @escaping @MainActor (URL?) -> Void) -> Void

  private let present: Present

  private var request: Request? {
    didSet { isPresenting = request != nil }
  }

  /// 要求ごとの ID の採番に使う。
  private var lastRequestID: UInt64 = 0

  public init() {
    self.present = DirectoryChooser.presentPanel
  }

  /// テスト用。実際のパネルを出さずに表示処理を差し替える。
  init(present: @escaping Present) {
    self.present = present
  }

  /// フォルダを 1 つ選ばせる。OK で選ばれたときだけ onSelection を呼ぶ。表示中の要求は無視する。
  public func chooseDirectory(
    message: String,
    prompt: String? = nil,
    initialDirectory: URL? = nil,
    onSelection: @escaping @MainActor (URL) -> Void
  ) {
    guard request == nil else { return }
    let panel = Self.makePanel(message: message, prompt: prompt, initialDirectory: initialDirectory)
    lastRequestID &+= 1
    let id = lastRequestID
    // runModal() は完了ハンドラを同期で呼ぶため、表示中の状態は表示より先に立てる
    request = Request(id: id, panel: panel)
    present(panel, parentWindow) { [weak self] url in
      self?.finish(id, url: url, onSelection: onSelection)
    }
  }

  /// 表示中のシートを閉じる（設定ウィンドウを閉じるときに呼ぶ）。onSelection は呼ばない。
  public func cancel() {
    guard let panel = request?.panel else { return }
    // 閉じる途中で届く完了 (同期で呼ばれることもある) を無視させるため、先に要求を外す
    request = nil
    panel.cancel(nil)
  }

  /// 完了を反映する。取り消した要求・別の要求の完了は無視する。
  private func finish(_ id: UInt64, url: URL?, onSelection: @MainActor (URL) -> Void) {
    guard request?.id == id else { return }
    request = nil
    if let url { onSelection(url) }
  }

  /// フォルダを 1 つだけ選べるパネルを作る。
  private static func makePanel(
    message: String, prompt: String?, initialDirectory: URL?
  ) -> NSOpenPanel {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    panel.message = message
    if let prompt { panel.prompt = prompt }
    if let initialDirectory { panel.directoryURL = initialDirectory }
    return panel
  }

  /// 実際の表示。表示中の親ウィンドウがあればシート、無ければアプリモーダルで出す。
  private static func presentPanel(
    _ panel: NSOpenPanel,
    parentWindow: NSWindow?,
    completion: @escaping @MainActor (URL?) -> Void
  ) {
    guard let parentWindow, parentWindow.isVisible else {
      completion(panel.runModal() == .OK ? panel.url : nil)
      return
    }
    panel.beginSheetModal(for: parentWindow) { response in
      completion(response == .OK ? panel.url : nil)
    }
  }
}

extension EnvironmentValues {
  /// 設定画面のフォルダ選択。設定ウィンドウの所有者が注入する。
  @Entry var directoryChooser: DirectoryChooser? = nil
}
