import IgniteroCore
import Testing

@Suite("選択インデックス境界値テスト")
@MainActor
struct SelectionIndexBoundaryTests {
  @Test("範囲外の選択位置から下移動で先頭、上移動で末尾を選ぶ", arguments: [Int.min, -3, -1, 2, Int.max])
  func pickerNavigationFromInvalidIndex(_ index: Int) {
    let editor = EditorPickerState(availableEditors: [.cursor, .vscode])
    let terminal = TerminalPickerState()
    terminal.reset(terminals: [
      TerminalInfo(id: .terminal, name: "Terminal", appName: "Terminal.app", installed: true),
      TerminalInfo(id: .iterm2, name: "iTerm2", appName: "iTerm.app", installed: true),
    ])

    editor.selectedIndex = index
    terminal.highlightedIndex = index
    editor.moveDown()
    terminal.moveDown()
    #expect(editor.selectedIndex == 0)
    #expect(terminal.highlightedIndex == 0)

    editor.selectedIndex = index
    terminal.highlightedIndex = index
    editor.moveUp()
    terminal.moveUp()
    #expect(editor.selectedIndex == 1)
    #expect(terminal.highlightedIndex == 1)
  }

  @Test("ランチャーの負の選択位置は未選択として扱う")
  func launcherNegativeSelectionReturnsNil() {
    let viewModel = LauncherViewModel()
    viewModel.apps = [AppItem(name: "Safari", path: "/Applications/Safari.app")]
    viewModel.searchQuery = "Safari"
    viewModel.updateSearch()
    viewModel.selectedIndex = -1

    #expect(viewModel.confirmSelection() == nil)
  }

  @Test("ターミナルピッカーの負の選択位置は未選択として扱う")
  func terminalPickerNegativeSelectionKeepsNil() {
    let state = TerminalPickerState()
    state.reset(terminals: [
      TerminalInfo(
        id: .terminal,
        name: "Terminal",
        appName: "Terminal.app",
        installed: true
      )
    ])
    state.highlightedIndex = -1

    state.confirmSelection()

    #expect(state.selectedTerminal == nil)
  }
}
