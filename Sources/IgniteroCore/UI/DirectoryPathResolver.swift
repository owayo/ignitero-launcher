import Foundation

/// 設定画面のディレクトリ選択で使うパス解決ヘルパー。
enum DirectoryPathResolver {

  /// 指定 URL 自体を含めて遡り、実在する最も近いディレクトリを返す。見つからなければ `nil`。
  ///
  /// `URL.deletingLastPathComponent()` は `..` を解決しない。そのため
  /// `/nonexistent/../foo` のように「実在しない要素 + `..`」を含むパスでは
  /// `/nonexistent/..` が不動点になり、素朴な `while` ループが永久に回る。
  /// この処理は `NSOpenPanel` を開くボタンから同期実行されるため、
  /// ループに入るとメインスレッドごと固まり強制終了しか手段がなくなる。
  ///
  /// 先に `..` を畳んだうえで、遡上が進まなくなったら打ち切ることで停止性を保証する。
  static func nearestDirectory(to url: URL) -> URL? {
    var current = url.standardizedFileURL
    while true {
      var isDirectory: ObjCBool = false
      if FileManager.default.fileExists(atPath: current.path, isDirectory: &isDirectory),
        isDirectory.boolValue
      {
        return current
      }
      let parent = current.deletingLastPathComponent().standardizedFileURL
      guard parent.path != current.path else { return nil }
      current = parent
    }
  }
}
