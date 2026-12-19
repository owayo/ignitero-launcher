import AppKit
import IgniteroCore
import ImageIO
import SwiftUI

/// アプリケーション全体で共有する AppCoordinator。
@MainActor
let sharedCoordinator = AppCoordinator()

// MARK: - AppDelegate関連

@MainActor
final class IgniteroAppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApplication.shared.setActivationPolicy(.accessory)
    Task { @MainActor in
      await sharedCoordinator.start()
    }
  }

  func applicationWillTerminate(_ notification: Notification) {
    sharedCoordinator.shutdown()
  }

  /// 設定ウィンドウを閉じてもメニューバー常駐を続ける。
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }

  /// 設定を開いている間は Dock に出る。Dock のアイコンを押したら設定ウィンドウを手前に出す。
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool)
    -> Bool
  {
    guard sharedCoordinator.settingsPresenter.isOpen else { return true }
    sharedCoordinator.settingsPresenter.present()
    return false
  }
}

// MARK: - エントリポイント

/// `--self-test-resources` 付きで起動された場合はリソース解決の自己診断だけを実行して
/// 終了コードで結果を返す（`make smoke-resources` が `.app` に対して実行する）。
/// `--print-version` はバンドルの `Info.plist` と実行時の自己申告値が一致するかを
/// `make verify-bundle` が検証するための診断。
/// いずれも GUI を起動しないため `sharedCoordinator` は初期化されない。
@main
enum IgniteroLauncherMain {
  @MainActor
  static func main() async {
    if let index = CommandLine.arguments.firstIndex(of: "--self-test-hayatty-folder") {
      guard let path = CommandLine.arguments.dropFirst(index + 1).first, !path.isEmpty else {
        FileHandle.standardError.write(Data("Usage: --self-test-hayatty-folder <directory>\n".utf8))
        exit(EXIT_FAILURE)
      }
      do {
        try await LaunchService().openInTerminal(path, terminal: .hayatty)
        exit(EXIT_SUCCESS)
      } catch {
        FileHandle.standardError.write(Data("Hayatty: \(error.localizedDescription)\n".utf8))
        exit(EXIT_FAILURE)
      }
    }
    if let index = CommandLine.arguments.firstIndex(of: "--self-test-ocr") {
      guard CommandLine.arguments.indices.contains(index + 1),
        let source = CGImageSourceCreateWithURL(
          URL(fileURLWithPath: CommandLine.arguments[index + 1]) as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
        let models = Bundle.main.resourceURL?.appendingPathComponent("OcrusModels")
      else { exit(EXIT_FAILURE) }
      do {
        async let vision = VisionOCRService().recognize(image)
        async let ocrus = OCRService(modelDirectory: models).recognize(image)
        let (visionResult, ocrusResult) = try await (vision, ocrus)
        print("macOS Vision:\n\(visionResult.text)\n\nocrus:\n\(ocrusResult.text)")
        exit(EXIT_SUCCESS)
      } catch {
        FileHandle.standardError.write(
          Data("OCR self-test failed: \(error.localizedDescription)\n".utf8))
        exit(EXIT_FAILURE)
      }
    }
    if CommandLine.arguments.contains("--self-test-ai-usage") {
      do {
        let snapshot = try await EmbeddedToolsService().usage(refresh: false)
        let failures = snapshot.report.accounts.filter { !$0.ok }.count
        print("AI usage: \(snapshot.report.accounts.count) accounts, \(failures) failed")
        exit(
          failures == snapshot.report.accounts.count && failures > 0 ? EXIT_FAILURE : EXIT_SUCCESS)
      } catch {
        FileHandle.standardError.write(
          Data("AI usage self-test failed: \(error.localizedDescription)\n".utf8))
        exit(EXIT_FAILURE)
      }
    }
    if CommandLine.arguments.contains("--self-test-resources") {
      exit(ResourceSelfTest.run() ? EXIT_SUCCESS : EXIT_FAILURE)
    }
    if CommandLine.arguments.contains("--print-version") {
      guard let version = Ignitero.version else {
        FileHandle.standardError.write(
          Data("error: アプリケーションバージョンを取得できない\n".utf8))
        exit(EXIT_FAILURE)
      }
      print(version)
      exit(EXIT_SUCCESS)
    }
    IgniteroApp.main()
  }
}

// MARK: - アプリ

struct IgniteroApp: App {
  @NSApplicationDelegateAdaptor(IgniteroAppDelegate.self) var appDelegate

  // 設定ウィンドウは SwiftUI のシーンにせず、AppCoordinator の SettingsWindowController が持つ。
  // 開いている間だけ Dock に出す・フォルダ選択をシートにする等、ウィンドウそのものを扱うため。
  var body: some Scene {
    MenuBarExtra {
      Button("ウィンドウを表示") {
        sharedCoordinator.menuBarActions.showWindow()
      }
      .keyboardShortcut("o")

      Button("AI利用枠…") { sharedCoordinator.menuBarActions.onShowAIUsage?() }

      Button("画面の文字を読み取り…") {
        sharedCoordinator.menuBarActions.onCaptureText?()
      }

      Button("キャッシュを再構築") {
        Task {
          await sharedCoordinator.rebuildCacheAndReload()
        }
      }

      Divider()

      Button("設定…") {
        sharedCoordinator.menuBarActions.openSettings()
      }
      .keyboardShortcut(",")

      Divider()

      Button("終了") {
        NSApplication.shared.terminate(nil)
      }
      .keyboardShortcut("q")
    } label: {
      MenuBarLabel()
    }
  }

  fileprivate static func loadMenuBarIcon() -> NSImage? {
    guard let bundlePath = Bundle.main.resourcePath else { return nil }
    let url2x = URL(fileURLWithPath: bundlePath).appendingPathComponent("MenuBarIcon@2x.png")
    let url1x = URL(fileURLWithPath: bundlePath).appendingPathComponent("MenuBarIcon.png")
    let url = FileManager.default.fileExists(atPath: url2x.path) ? url2x : url1x
    guard let image = NSImage(contentsOf: url) else { return nil }
    image.size = NSSize(width: 18, height: 18)
    image.isTemplate = false
    return image
  }
}

// MARK: - メニューバー表示

/// メニューバーアイコン。起動処理完了までローディングアニメーションを表示する。
private struct MenuBarLabel: View {
  private var isLoading: Bool {
    !sharedCoordinator.isReady || sharedCoordinator.cacheBootstrap.isScanning
  }

  var body: some View {
    if isLoading {
      Image(systemName: "arrow.trianglehead.2.counterclockwise")
        .symbolEffect(.rotate, isActive: true)
    } else if let icon = IgniteroApp.loadMenuBarIcon() {
      Image(nsImage: icon)
    } else {
      Image(systemName: "magnifyingglass")
    }
  }
}
