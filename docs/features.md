# 主な機能

### AI利用枠の確認

検索欄で `ai`、`ai usage`、または `利用枠` と入力してEnterを押すと、アカウント別の
使用率・リセット予定・手動リセットを表示します。メニューの「AI利用枠…」からも開けます。
`⌘` + `R`で更新できます。取得に失敗したアカウントは個別にエラーを表示します。

[ai-usage](https://github.com/owayo/ai-usage) の設定・認証・共有キャッシュを使います。
初回にKeychainのアクセス確認が表示される場合があります。

一覧では1アカウントを1行にまとめ、短期枠・長期枠の使用率とリセットまでの時間を横に表示します。
プラン・手動リセットの期限・エラー全文は各行の詳細ボタンから確認できます。

各行の左端には、プロバイダのブランドアイコン (Claude・Codex・Antigravity・PixelLab・Grok) を表示します。
アイコンの色はai-usageのstatuslineに合わせ、白黒のブランドであるCodexとGrokは文字と同じ色にします。
PixelLabの黄緑は白い背景で見えにくいため、ライトモードでは濃い緑にします。「コントラストを上げる」設定では、すべて文字と同じ色です。

使用率・リセットまでの残り時間・手動リセットの期限は、ai-usageと同じ基準で色分けします。
使用率の数字とバーは次の色になり、80%以上は数字を太字にします。

| 色 | 使用率 |
|----|--------|
| 緑 | 60%未満 |
| 黄 | 60%以上80%未満 |
| 橙 | 80%以上90%未満 |
| 赤 | 90%以上 |

リセットまでの残り時間は、枠の周期ごとに次の色で表示します。1日以上残っている枠は「あと3日23時間」のように日数で表します。

| 周期 | 緑 | 黄 | 橙 | 赤 |
|------|----|----|----|----|
| 5時間 | 3時間以上 | 2時間以上3時間未満 | 1時間以上2時間未満 | 1時間未満 |
| 1日 | 12時間以上 | 8時間以上12時間未満 | 4時間以上8時間未満 | 4時間未満 |
| 1週間 | 4日以上 | 2日以上4日未満 | 1日以上2日未満 | 1日未満 |
| 1か月 | 14日以上 | 7日以上14日未満 | 3日以上7日未満 | 3日未満 |

リセット時刻を過ぎた枠は緑、時刻が不明な枠は灰色です。詳細に出すリセット日時は `12/21 月 09:00` のように曜日を付け、
残り時間と同じ色にします。使用率を取得できない枠は、0%と見分けられるようにバーを描かず、「使用率不明」と表示します。
取得に失敗したアカウントの表示は赤です。

手動リセットの列には、週間枠を回復する手動リセットの残回数と、最も近い有効期限を表示します。
完全リセットと週間枠だけのリセットは、種類名を付けずに1つの回数にまとめます。Fableのリセットと5時間枠だけのリセットは数えません。
一時停止中の分は「停止中 1回」と分けて表示します。残りが無い行は「—」、回数を取得できない行は「不明」です。
期限まで7日未満なら日付を赤にします。

Grok CLIが直近24時間にモデル別のFree枠で拒否されていれば、短期枠の列に「5分前に拒否」のように黄色で表示します。
これは過去の拒否の記録で、現在の残量ではありません。

ダークモードではai-usageの端末と同じ色を使います。赤だけは背景との差が足りないため、少し明るくしています。
ライトモードと「コントラストを上げる」設定では、同じ色相のまま背景に対して読める濃さに変えます。

ブランドアイコンは [lobe-icons](https://github.com/lobehub/lobe-icons) (MIT) のSVGと、PixelLab用に作成したSVGです。
lobe-icons のSVGはリポジトリに含めません。`make bundle` と `make dev` が `Resources/provider-logos.lock.json` の
版とSHA-256を確認してから `.app` に同梱します。取得したSVGは `~/.cache/ignitero-launcher/provider-logos` に残すため、
2回目以降のビルドではネットワークに接続しません。オフラインでビルドする前に取得だけを済ませる場合は、
`make setup-provider-logos` を実行します。アイコンを読めないときは、プロバイダ名の文字だけで表示します。

Chromeのアカウントが表示されずmacOSにブロックされた場合は、「ヘルプ」→「アクセス設定…」から
「プライバシーとセキュリティ」→「フルディスクアクセス」を確認してください。
すでに許可済みでも、古い署名の登録が残っている場合は現在のアプリを登録し直し、
ランチャーを完全終了して起動し直す必要があります。

### 画面の文字を読み取り

検索欄で `ocr` と入力してEnterを押すか、メニューの「画面の文字を読み取り…」を選びます。
読み取りたい範囲をドラッグすると、macOS Visionとocrusが同じ画像を並行して読み取ります。
結果は左右に表示され、先に終わった方から確認・修正・コピーできます。
`⌘` + `1` でVision、`⌘` + `2` でocrusの結果をコピーします。Escで範囲選択や認識を中止します。
初回はmacOSの「画面収録」の許可が必要です。

VisionはmacOS標準の認識機能を使います。OCRusのRustエンジンは静的リンクし、画像をメモリで渡します。モデルはアプリに同梱するため、
認識時の通信・CLIの起動・Pythonのインストールは不要です。認識結果と画像は履歴へ保存せず、
コピー操作を選ぶまでクリップボードを書き換えません。

片方が失敗しても、もう片方の結果は表示したままにします。両方の認識時間も表示します。

開発時はサブモジュールを初期化し、モデルを準備してください。

```bash
git submodule update --init --recursive
make setup-ocr-models
make build-debug  # XCFrameworkも生成する
make test
```

Rustの版はOCRus側の `mise.toml` に従います。`make native` でネイティブライブラリだけを再生成できます。
OCRusを別の作業ツリーで変更する場合は `make native OCRUS_SOURCE_DIR=../ocrus` と指定します。
モデルの配置先を変える場合は `OCRUS_MODEL_DIR` を各makeコマンドへ渡してください。
既存モデルは上書きしません。新規取得では `Resources/ocr-model.lock.json` のリビジョンとSHA-256を確認します。
モデル変換時にはPythonを使いますが、生成済みアプリの実行には不要です。

実モデルを使う追加テストは `IGNITERO_OCR_INTEGRATION=1 swift test --filter OCRNativeTests`、
配布バンドル内のモデルを使う認識の検証は次のコマンドで実行できます。

```bash
.build/IgniteroLauncher.app/Contents/MacOS/IgniteroLauncher --self-test-ocr image.png
```

### 計算機能
- 検索欄に計算式を入力すると、自動的に計算結果を表示
- 対応演算子: `+` `-` `*` `/` `%`（剰余）
- 括弧 `()` による優先順位の指定をサポート
- 128段を超える括弧ネストは無効な式として扱い、極端な入力によるスタックオーバーフローを防止
- 小数点、負数、単項演算子にも対応
- `Enter`キーで計算結果をクリップボードにコピー
- 例: `(100+50)*1.08` → `= 162`

### Web検索アクション
- `g swift concurrency` → Google 検索
- `x swift` → X 検索
- 検索語に `&` / `=` / `+` が含まれても、追加クエリパラメータとして解釈されないよう値としてエンコード

### カスタムコマンド
- よく使うコマンドをエイリアス（短縮名）で登録
- 検索欄にエイリアスを入力して`Enter`でコマンドを実行
- 実行ディレクトリを指定可能（オプション）
- 実行ディレクトリはシェルエスケープして処理（スペースや`'`を含むパスに対応）
- 空クエリでは最近使ったカスタムコマンドも履歴候補として再表示
- カスタムコマンド履歴は `command://UUID` 識別子で管理し、現在登録されているコマンドだけ起動時クリーンアップで保持
- AppleScript実行失敗時はエラーを検出し、Ghostty は `.command` 方式へ自動フォールバック
- cmux CLI は実行ファイルの存在と実行権限を確認してから、アプリ（`app ping`）と端末を受け持つデーモン（`session current ping`）の両方に ping する。CLI 起動失敗時や無応答時もアプリ本体がクラッシュ・ハングしないように処理（ping は短命プロセスの終了検出遅延を考慮して 5 秒、ワークスペースの作成などの操作は 10 秒で打ち切る）
- cmux CLI の stdout/stderr は一時ファイルに分けて回収し、大きな stderr 出力でもデッドロックしないように処理。実行するコマンドは引数に載せず、本人だけが読める一時ファイルから標準入力で渡す（パイプで渡すと、CLI が先に終わったときに SIGPIPE でランチャーが落ちるため）。削除処理をファイルハンドル取得前に予約し、stderr 側のハンドル取得失敗時も FD と一時ファイルを残さない
- AppleScript 実行（`osascript`）の stderr Pipe ハンドルは取得直後に `defer` で close し、cmux CLI 経路と同じく FD リークを防止
- `Process` の stdout/stderr 破棄には `FileHandle.nullDevice` を使わず、各プロセス専用の書き込み用 `/dev/null` ハンドルを使って短命 CLI の false negative を防止
- デフォルトターミナル（macOSターミナル / iTerm2 / Warp / Ghostty / cmux / Hayatty）で実行
- Terminal.app は `/System/Applications/Utilities/Terminal.app` を優先し、存在しない環境では従来パスにフォールバック
- 例: `dev` → `pnpm dev`、`build` → `pnpm build`

<a id="ターミナル自動化方式2026-11-12確認"></a>

#### ターミナル自動化方式

Terminal.app・iTerm2・Ghostty・Warp は2026年12月3日、cmux は12月17日、Hayatty は12月20日に確認しました。[Terminal の辞書を開く手順](https://support.apple.com/guide/terminal/trml1003/mac)

| ターミナル | 実機のバージョン | コマンド実行方式 |
|---|---|---|
| Terminal.app | 2.15 | AppleScript の `do script` |
| iTerm2 | 3.7.1 | AppleScript の `create window with default profile` + `write text` |
| Ghostty | 1.4.0 | AppleScript の `new window` + `input text "...\n"`。失敗時は `.command` |
| Hayatty | 開発版（112bc86、b11e129） | AppleScript の `create workspace` で作成したワークスペースのタブを指定して `do script` |
| cmux | 2.0.0 | AppleScript の辞書がないため CLI。`workspace create --focus` で作った端末へ `terminal send` で入力 |
| Warp | 0.2026.09.16.08.27.02 | AppleScript 辞書がないため `.command` |

[iTerm2 の公式資料](https://iterm2.com/documentation-scripting.html)では AppleScript はメンテナンスモードですが、上記 API は利用できます。[Ghostty の公式資料](https://ghostty.org/docs/features/applescript)と 1.4.0 の実機辞書で、現行の `new window` / `input text` を再確認しました。Terminal.app・iTerm2・Ghostty のテンプレートは `osacompile` でも構文を確認しました。この調査では端末へコマンドを送信していません。

cmux 2.0.0 は作り直された版です。AppleScript の辞書は標準スイートだけになり、`new window` や `input text` はなくなりました。0.x の CLI のコマンド（`new-workspace`、`select-workspace` など）も削除されています（[cmux の CLI 契約](https://github.com/manaflow-ai/cmux/blob/v2.0.0/docs/cli-contract.md#removed)）。そのため cmux は CLI だけで操作します。ディレクトリは `cmux open <ディレクトリ> --focus` で開き、フォルダ名のワークスペースができます。カスタムコマンドは、`cmux workspace create --focus` で作った端末へ `cmux terminal <端末ID> send --text - --wait none` で入力します。どちらも、フォーカスを動かさない指定で作ったワークスペースで、作業ディレクトリと送ったコマンドの実行結果を確かめ、確認後に閉じました。

Warp は実機の `sdef` がエラー -192 となり、`Info.plist` の `NSAppleScriptEnabled` / `OSAScriptingDefinition` と `.sdef` ファイルもありません。[AppleScript の対応要望](https://github.com/warpdotdev/warp/issues/3364)は未完了です。[URI Scheme](https://docs.warp.dev/terminal/more-features/uri-scheme)は任意のコマンドを実行せず、[制御 CLI の仕様](https://github.com/warpdotdev/warp/blob/master/specs/warp-control-cli/PRODUCT.md)も入力の確定を対象外としているため、既存の `.command` 方式を維持します。

- 作業ディレクトリの `~` は実行時に展開します。移動に失敗した場合、`;`・`||`・改行を含む複合コマンドも全体を実行しません。
- AppleScript へ渡すコマンドと作業パスは、CR（復帰文字）もエスケープして保持します。
- cmux は 2.0 以降が必要です。2.0 には Socket Control Mode の設定項目がなく、cmux 側の設定の変更は要りません。
- cmux の CLI は、見つけた cmux.app（`/Applications` → `~/Applications` の順）に同梱された `Contents/Resources/bin/cmux` を使います。2.0 の CLI は、アプリ向けの操作の送り先を自分を含むアプリから決めるため、PATH 上の `cmux`（Homebrew の配置など）は使いません。起動後のインストールにも追従します。
- cmux へのカスタムコマンドは、シェルの起動を待たずに送ります。入力は端末に残り、シェルが起動後に読みます。cmux のプロンプト検出（`terminal wait --until prompt`）はシェル統合（OSC 133）に頼っており、統合が効かない環境では時間切れになるためです。
- cmux の端末から起動したランチャー（`make dev` など）が受け継ぐ `CMUX_*` / `ACPMUX_*` は、CLI に渡しません。渡すと、操作の送り先が呼び出し元の端末に変わるためです。

### アップデート通知
- GitHub Releases（`owayo/ignitero-launcher`）を確認し、新バージョンがあれば起動後に通知
- 複数の安定版リリースが返った場合は、API の配列順ではなくセマンティックバージョン比較で最新を選択
- 結果は12時間キャッシュし、非表示にしたバージョンは再通知しない
- API フェッチ中にユーザーがバナーを「非表示」にした場合も、判定直前に最新の `dismissedVersion` を再取得して反映する

### アプリケーション検索・起動
- `/Applications`、`/System/Applications`、`~/Applications`配下のアプリケーションを自動スキャン
  - システムアプリケーション（/Applications、/System/Applications）
  - ユーザーアプリケーション（~/Applications）
  - Chrome Apps、PWAなども自動検出
- 登録ディレクトリ配下の`.app`ファイルも検索対象に追加可能
  - 除外設定は登録ディレクトリ経由で見つかったアプリにも適用される
  - `~/Applications` のようにアプリスキャン対象と重なるディレクトリを登録しても、アイコン・ローカライズ名・原名を持つアプリスキャン側の情報が優先される
- ファジーマッチングによる柔軟な検索
- **自動IME制御**: ウィンドウ表示時に自動的に英字入力モードへ切り替え
- **アプリ除外機能**: 設定画面から不要なアプリを検索結果から除外可能（表示名・バンドル名・パスの既存設定に対応）

### ディレクトリ管理
- **柔軟な設定**:
  - ディレクトリ自身の開き方を選択（表示しない / Finder / エディタ）
  - 配下のディレクトリの開き方を選択（表示しない / Finder / エディタ）
  - ディレクトリごとに異なるエディタを設定可能
  - 親ディレクトリにカスタム検索キーワードを設定可能
  - 末尾スラッシュ付きパスやルートディレクトリ`/`も正規化して扱う
- **エディタ自動検出**: インストール済みエディタを自動検出
  - 対応エディタ: Antigravity、Cursor、VS Code、Windsurf、Zed
  - `/Applications`と`~/Applications`の両方をチェック
  - インストール済みのエディタのみが選択肢に表示される
- **エディタ選択ランチャー**: ディレクトリ選択時に`←`キーでエディタを選択
  - インストール済みエディタから選んで開く
  - 設定されたデフォルトエディタを上書きできる
  - **頭文字キーで即座に起動**: `W`(Windsurf)、`C`(Cursor)、`V`(VS Code)、`A`(Antigravity)、`Z`(Zed)
  - 対応エディタ: Antigravity、Cursor、VS Code、Windsurf、Zed
- **ターミナル統合**: ディレクトリ選択時に`→`キーでターミナルを開く
  - 対応ターミナル: macOSターミナル（常に利用可能）、iTerm2、Warp、Ghostty、cmux、Hayatty
  - インストール済みのターミナルのみが選択肢に表示される

### キャッシュ管理
- SQLiteによる高速なキャッシュ
- キャッシュ保存・読み込みは `CacheDatabaseProtocol` 経由で統一し、テスト用モックや将来の別実装でも AppCoordinator が同じ経路で ViewModel へ反映
- アプリと登録ディレクトリのファイル走査は `@concurrent` でメインアクター外へ移し、起動時・自動更新・手動再構築中も UI 操作を阻害しない
- 更新タイミングを細かく設定可能：
  - 起動時に更新
  - 自動更新（1〜24時間間隔で設定可能）
  - 手動更新（ステータスバーまたは設定画面から）
- ステータスバーの「キャッシュを再構築」もスキャン結果を確実に DB へ保存し、ビューモデルへ再読込
- ランチャー表示中にキャッシュやコマンド設定が更新されたら、入力中のクエリで検索結果も再計算。空クエリの履歴表示にも反映し、削除済みの項目や編集前のコマンドが残るのを防止
- 更新後も同じ項目があれば選択を引き継ぎ、自動更新による選択位置のリセットを防止
- アイコンキャッシュは自動更新と手動再構築が並行しても破損しないよう原子的書き込み（`Data.write(options: .atomic)`）で保護

### UI/UX
- シンプルで直感的な検索インターフェース
- **キーボードナビゲーション**:
  - `↑` `↓`キーで項目選択（選択項目を自動スクロール）
  - `Enter`で起動（計算結果表示時はクリップボードにコピー）
  - `→`キーでディレクトリをターミナルで開く
  - `←`キーでディレクトリのエディタを選択
  - `Escape`で閉じる
  - `⌘` + `,`で設定を開く
- `Option` + `Space`で即座にアクセス
- **ドラッグ移動**: ウィンドウをドラッグして好きな位置に移動可能（次回表示時は画面中央へ戻る）
- macOS標準のぼかし効果（window-vibrancy）
- ツールチップ付きアイコンボタン（キャッシュ更新・設定）
