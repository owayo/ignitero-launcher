import AppKit
import Foundation
import SwiftUI
import Testing

@testable import IgniteroCore

// MARK: - 設定画面のフォルダ選択

/// 実際のパネルは出さず、`init(present:)` で表示処理を差し替えて確かめる。
@Suite("DirectoryChooser", .timeLimit(.minutes(1)))
@MainActor
struct DirectoryChooserTests {

  /// 表示処理に渡された内容を記録し、完了ハンドラを後から呼べるようにする。
  @MainActor
  private final class PresentSpy {
    private(set) var panels: [NSOpenPanel] = []
    private(set) var parents: [NSWindow?] = []
    private var completions: [@MainActor (URL?) -> Void] = []

    func present(
      _ panel: NSOpenPanel,
      _ parent: NSWindow?,
      _ completion: @escaping @MainActor (URL?) -> Void
    ) {
      panels.append(panel)
      parents.append(parent)
      completions.append(completion)
    }

    /// index 番目の表示を閉じたことにする。nil は取り消し。
    func complete(_ index: Int, with url: URL?) {
      completions[index](url)
    }
  }

  /// onSelection に渡された URL を記録する。
  @MainActor
  private final class SelectionRecorder {
    private(set) var urls: [URL] = []

    func record(_ url: URL) {
      urls.append(url)
    }
  }

  private let chosenURL = URL(fileURLWithPath: "/tmp/ignitero-chosen", isDirectory: true)
  private let lateURL = URL(fileURLWithPath: "/tmp/ignitero-late", isDirectory: true)

  private func makeChooser(_ spy: PresentSpy) -> DirectoryChooser {
    DirectoryChooser(present: { spy.present($0, $1, $2) })
  }

  private func makeWindow() -> NSWindow {
    // 画面には出さない (orderFront しない)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 320, height: 240),
      styleMask: [.titled, .closable],
      backing: .buffered,
      defer: true
    )
    window.isReleasedWhenClosed = false
    return window
  }

  // MARK: - パネルの設定

  @Test func configuresPanelToChooseOneDirectory() throws {
    let spy = PresentSpy()
    let chooser = makeChooser(spy)
    let initialDirectory = FileManager.default.homeDirectoryForCurrentUser

    chooser.chooseDirectory(
      message: "作業ディレクトリを選択してください",
      prompt: "選択",
      initialDirectory: initialDirectory
    ) { _ in }

    #expect(spy.panels.count == 1)
    let panel = try #require(spy.panels.first)
    #expect(panel.canChooseDirectories)
    #expect(!panel.canChooseFiles)
    #expect(!panel.allowsMultipleSelection)
    #expect(panel.message == "作業ディレクトリを選択してください")
    #expect(panel.prompt == "選択")
    #expect(
      panel.directoryURL?.standardizedFileURL.path == initialDirectory.standardizedFileURL.path)
  }

  @Test func keepsDefaultPromptWhenOmitted() throws {
    let spy = PresentSpy()
    let chooser = makeChooser(spy)

    chooser.chooseDirectory(message: "登録するディレクトリを選択してください") { _ in }

    let panel = try #require(spy.panels.first)
    #expect(panel.message == "登録するディレクトリを選択してください")
    #expect(panel.prompt == NSOpenPanel().prompt)
    #expect(panel.canChooseDirectories)
    #expect(!panel.canChooseFiles)
    #expect(!panel.allowsMultipleSelection)
  }

  // MARK: - 親ウィンドウ

  @Test func passesParentWindowToPresentation() throws {
    let spy = PresentSpy()
    let chooser = makeChooser(spy)
    let window = makeWindow()
    chooser.parentWindow = window

    chooser.chooseDirectory(message: "m") { _ in }

    let parent = try #require(spy.parents.first)
    #expect(parent === window)
  }

  @Test func passesNilWithoutParentWindow() throws {
    let spy = PresentSpy()
    let chooser = makeChooser(spy)

    chooser.chooseDirectory(message: "m") { _ in }

    let parent = try #require(spy.parents.first)
    #expect(parent == nil)
  }

  // MARK: - 結果の反映

  @Test func callsOnSelectionOnlyWhenChosen() {
    let spy = PresentSpy()
    let chooser = makeChooser(spy)
    let recorder = SelectionRecorder()

    chooser.chooseDirectory(message: "m") { recorder.record($0) }
    #expect(chooser.isPresenting)
    spy.complete(0, with: chosenURL)
    #expect(recorder.urls == [chosenURL])
    #expect(!chooser.isPresenting)

    // 取り消し (nil) では呼ばない
    chooser.chooseDirectory(message: "m") { recorder.record($0) }
    #expect(chooser.isPresenting)
    spy.complete(1, with: nil)
    #expect(recorder.urls == [chosenURL])
    #expect(!chooser.isPresenting)
  }

  @Test func appliesDuplicateCompletionOnce() {
    let spy = PresentSpy()
    let chooser = makeChooser(spy)
    let recorder = SelectionRecorder()

    chooser.chooseDirectory(message: "m") { recorder.record($0) }
    spy.complete(0, with: chosenURL)
    spy.complete(0, with: lateURL)

    #expect(recorder.urls == [chosenURL])
    #expect(!chooser.isPresenting)
  }

  /// `runModal()` のように表示処理の中で完了が同期で届いても、要求を終えて次を受け付ける。
  @Test func handlesSynchronousCompletion() {
    let url = chosenURL
    let chooser = DirectoryChooser(present: { _, _, completion in completion(url) })
    let recorder = SelectionRecorder()

    chooser.chooseDirectory(message: "m") { recorder.record($0) }
    #expect(recorder.urls == [url])
    #expect(!chooser.isPresenting)

    chooser.chooseDirectory(message: "m") { recorder.record($0) }
    #expect(recorder.urls == [url, url])
    #expect(!chooser.isPresenting)
  }

  // MARK: - 二重表示の防止

  @Test func ignoresRequestWhilePresenting() {
    let spy = PresentSpy()
    let chooser = makeChooser(spy)
    let first = SelectionRecorder()
    let second = SelectionRecorder()

    chooser.chooseDirectory(message: "1") { first.record($0) }
    chooser.chooseDirectory(message: "2") { second.record($0) }

    #expect(spy.panels.count == 1)
    #expect(spy.panels.first?.message == "1")
    #expect(chooser.isPresenting)

    spy.complete(0, with: chosenURL)
    #expect(first.urls == [chosenURL])
    #expect(second.urls.isEmpty)
    #expect(!chooser.isPresenting)
  }

  // MARK: - 取り消し

  @Test func cancelDropsLateCompletionAndAcceptsNextRequest() {
    let spy = PresentSpy()
    let chooser = makeChooser(spy)
    let first = SelectionRecorder()
    let second = SelectionRecorder()

    chooser.chooseDirectory(message: "1") { first.record($0) }
    chooser.cancel()
    #expect(!chooser.isPresenting)

    // 取り消した後に届いた完了は反映しない
    spy.complete(0, with: lateURL)
    #expect(first.urls.isEmpty)
    #expect(!chooser.isPresenting)

    chooser.chooseDirectory(message: "2") { second.record($0) }
    #expect(spy.panels.count == 2)
    #expect(chooser.isPresenting)

    // 次の要求の表示中に古い完了が届いても、次の要求は終わらせない
    spy.complete(0, with: lateURL)
    #expect(chooser.isPresenting)
    #expect(first.urls.isEmpty)
    #expect(second.urls.isEmpty)

    spy.complete(1, with: chosenURL)
    #expect(second.urls == [chosenURL])
    #expect(first.urls.isEmpty)
    #expect(!chooser.isPresenting)
  }

  @Test func cancelWithoutPresentationDoesNothing() {
    let spy = PresentSpy()
    let chooser = makeChooser(spy)
    let recorder = SelectionRecorder()

    chooser.cancel()
    #expect(!chooser.isPresenting)
    #expect(spy.panels.isEmpty)

    // 完了した後の cancel() も結果を変えない
    chooser.chooseDirectory(message: "m") { recorder.record($0) }
    spy.complete(0, with: chosenURL)
    chooser.cancel()
    #expect(recorder.urls == [chosenURL])
    #expect(!chooser.isPresenting)

    chooser.chooseDirectory(message: "m") { recorder.record($0) }
    #expect(spy.panels.count == 2)
    #expect(chooser.isPresenting)
  }

  /// 完了ハンドラは選択の持ち主を延命しない。解放後に届いた完了は何もしない。
  @Test func ignoresCompletionAfterChooserIsReleased() {
    let spy = PresentSpy()
    let recorder = SelectionRecorder()
    var chooser: DirectoryChooser? = makeChooser(spy)
    weak let released = chooser

    chooser?.chooseDirectory(message: "m") { recorder.record($0) }
    chooser = nil
    #expect(released == nil)

    spy.complete(0, with: chosenURL)
    #expect(recorder.urls.isEmpty)
  }

  // MARK: - 環境

  @Test func environmentDefaultsToNilAndCarriesInjectedChooser() {
    var environment = EnvironmentValues()
    #expect(environment.directoryChooser == nil)

    let chooser = DirectoryChooser()
    environment.directoryChooser = chooser
    #expect(environment.directoryChooser === chooser)
    #expect(!chooser.isPresenting)
    #expect(chooser.parentWindow == nil)
  }
}
