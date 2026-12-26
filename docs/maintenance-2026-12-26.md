# ターミナル連携と選択操作の検証（2026年12月26日）

## カスタムコマンドの送り先

[iTerm2 の辞書](https://iterm2.com/documentation-scripting.html)では、窓の作成命令が作成した窓を返す。以前はその戻り値を使わず、入力時に前面の窓を取得していた。作成と入力の間に別の窓を前面にすると、その窓のセッションが入力先になる。

[LaunchService.swift](../Sources/IgniteroCore/Services/LaunchService.swift) では、返された窓を次のように参照する。

```applescript
tell application "iTerm"
  set targetWindow to (create window with default profile)
  tell current session of targetWindow
    write text "pwd"
  end tell
end tell
```

調査した6種類の辞書と実行方法は[ターミナル自動化方式](features.md#ターミナル自動化方式)にまとめた。Warp には実行命令を定義した辞書がなく、cmux 2.0.0 は標準スイートだけなので、今回新たに AppleScript に切り替えた端末はない。

## 長い入力と一時ファイル

検証環境の `kern.argmax` は 1,048,576 バイトだった。1 MiB のコメントと末尾の `return 123` を `osascript -e` の引数にすると、起動時に `Argument list too long` で失敗した。同じ内容を `osascript -` の標準入力に渡すと 123 が返った。回帰テストは 2 MiB のコメントの後で明示的にエラーを起こし、末尾まで実行されたこととエラー詳細の伝達を確かめる。

実行内容をプロセスの引数に残さないため、`osascript` と cmux CLI で標準入力の作り方を共通化した。標準エラーに含まれる文字列も公開ログから外した。コマンドの登録内容や端末の履歴には本文が残り得る。

Warp と Ghostty のフォールバックでは、以前は `.command` を 0755 に設定し、端末を開く処理が失敗しても残していた。現在は 0700 で作り、失敗時に削除する。成功時は端末が後で読むので、次回以降の実行時に更新から5分以上たったファイルを掃除する。

## 選択位置の境界値

エディタとターミナルのピッカーには、外部から選択位置を設定できる。空でない一覧で `Int.max` から下へ、または `Int.min` から上へ移動すると、剰余を取る前の加減算でオーバーフローする。移動前に範囲を検査し、無効な位置からは下移動で先頭、上移動で末尾を選ぶ。通常の画面操作で上下限に到達することは確認していない。

## 検証方法

```sh
make setup
IGNITERO_NATIVE_TESTS=1 make test
swift test --arch arm64 --filter 'LaunchService|CmuxCLI|HayattyAutomation|SelectionIndexBoundary|EditorPicker|TerminalPicker'
```

`astro-sight metrics --dir Sources` で Swift の60ファイルを計測した。最大の複雑度は特殊キーを記号に対応付ける `specialKeySymbol` の39だった。対応表は維持し、テストで各キーを確認した。Swift のファイル間の依存解決はこの版の計測対象外なので、呼び出し箇所は `refs` とビルドで確認した。
