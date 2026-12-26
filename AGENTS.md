# Ignitero Launcher

macOS向けメニューバー常駐型ランチャーアプリケーション。Swift 6.2 以上 + SwiftUI + AppKit で構築。macOS 26+ ネイティブ。

## AI利用枠

`ai` はAI利用枠を開く。
`EmbeddedToolsModel` が要求IDとキャンセルを管理し、閉じた後や次の要求へ古い結果を反映しない。
`EmbeddedToolsCoordinator` と `WindowManager` でピッカー状態を共有する。

`Native/ai-usage` のRustライブラリAPIを呼び、CLI自体は起動しない。認証・共有キャッシュはai-usageと共通。
`Native/LauncherBridge` がOCRとai-usageを1つの `IgniteroNative` XCFrameworkへまとめ、
SQLiteは同梱せずシステム版に揃える。`make native` が依存ツールと生成物を準備する。
`IGNITERO_NATIVE_TESTS=1 make native` はホスト向けのC ABI契約テストも実行する。

WebページをMarkdownへ変換するget-md連携 (`md URL`・メニュー項目・`Native/get-md`) は2026-11-01に削除した。
C ABIの `kind` は1 (AI利用枠) だけを受け付け、旧Markdown取得の2を含むほかの値は開始前に拒否する。
Swiftからの拒否は `EmbeddedToolsIntegrationTests` が確かめる。

AI利用枠の色分けは ai-usage (`render/palette.rs`・`reset.rs`・`manual_resets.rs`) と同じ規則にする。
判定は `AIUsageStyle.swift` (使用率60/80/90%、周期ごとの残り時間のしきい値、手動リセットの集計と7日未満の期限)、
色の値は `AIUsageColors.swift` が外観 (ライト/ダーク/コントラストを上げる設定) ごとに持つ。
しきい値ちょうどの扱い・`kind` の無い旧キャッシュの周期・未知の `kind` (色を推測せず灰色) は ai-usage と同じ境界値で
`AIUsageStyleTests` が固定し、色は実際の `windowBackgroundColor` に対して文字4.5:1・アイコン3:1以上かを検査する。
一覧は親の `TimelineView` が渡す1つの `now` で全行の残り時間と色を計算する (行ごとに時計を持つと境界で行ごとに判定が食い違う)。

ai-usage v26.11.100 に合わせた規則は次のとおり。境界値は `AIUsageStyleTests` が ai-usage のテストと同じ値で固定する。

- 手動リセットは、週間枠を回復する `full` と `weekly` だけを種類名なしの1つの回数にまとめる (`AIUsageResetKind.restoresWeeklyWindow`、
  ai-usage の `restores_weekly_window`)。Claude は同じ付与を、5時間枠を使っていないアカウントでは `weekly` として返すため、
  種類で分けるとアカウントごとに表記が変わる。`fable`・`five_hour`・`other` (未知の種類を含む) は数えない。
  利用できる分と一時停止中の分は別に数え、0回のグループは出さない。回数不明は「不明」。
  詳細は合計が不明なら付与分ごとの期限を出さず (table・TUI と同じ)、一覧の期限は既知のものを出す (statusline と同じ)。
  列の見出しは table の "Weekly resets" に合わせて「週間枠の手動リセット」(2行)
- 使用率が不明な枠はバーを描かずに「使用率不明」と書く。消灯したバーは実測の0%と見分けられない
- リセット日時は残り時間と同じ段階色で塗る (`AIUsageWindowReset.level` を一覧と詳細で共有)。日時・期限・拒否の時刻は
  `AIUsageDate.dateTimeText` で `12/21 月 09:00` のように曜日を付け、年は別の年だけ出す。暦はグレゴリオ暦に固定する
- Grok の24時間枠の拒否の記録 (`limit_observation`) は `AIUsageRefusal` が0〜86400秒 (両端を含む) の間だけ、
  短期枠の列と詳細に「5分前に拒否」と出す。過去の出来事なので、赤ではなく ai-usage の REFUSAL と同じ Caution の黄にする。
  Grok Free は使用率を返さず長期枠も無いので、記録が無ければ両方の枠が「—」になる
- `↻` の印とそのティール、TUI の既定の並び順 (weekly-reset) とスクロール位置の保持、statusline の幅調整は、
  パネルに対応する要素が無いので移していない

`Native/ai-usage` の版を上げたら、`Native/LauncherBridge/Cargo.lock` の `ai-usage` の版も合わせる
(`cargo update -p ai-usage --offline --manifest-path Native/LauncherBridge/Cargo.toml`)。`make native` は `--locked` で
ビルドするため、古いままだと lock file を更新できずに止まる。

ブランドアイコンは ai-status-font と同じSVG (lobe-icons と自作のPixelLab)。lobe-icons のSVGはコミットせず、
`make bundle` / `make dev` が `scripts/setup_provider_logos.py` で `Resources/provider-logos.lock.json` の版とSHA-256を確かめ、
正規化 (width/height を viewBox と同じ数値に、塗りを黒に。`1em` のままだと `NSImage.size` が1×1ptになる) して
`Contents/Resources/ProviderLogos/` へ署名前に置く。SwiftPM のリソースではないので `ProviderLogoStore` が
`Bundle.main.resourceURL` から読み、読めなければ provider 名の文字だけで表示する (fail-open)。
`verify-bundle` が6ファイル、`--self-test-resources` が全アイコンの描画を確かめる。
`make dev` もこの配置で Python を呼ぶため `NO_MISE_TARGETS` から外した (mise が無い環境では `SYSTEM_TOOLS=1`)。
画面は `IGNITERO_AI_USAGE_SNAPSHOT_DIR=<出力先> IGNITERO_PROVIDER_LOGO_DIR=<SVGの置き場所> swift test --filter AIUsageSnapshotTests`
でライト・ダークのPNGに書き出して確認する。一覧のほかに、詳細ボタンで開く内容 (`UsageAccountDetails`) も3アカウントぶん書き出す。
設計の判断は `docs/ai-usage-brand-colors-2026-11-01.md`。

## 技術スタック

OCRは `Native/ocrus` サブモジュールの `ocrus-ffi` をXCFrameworkにして静的リンクする。
SwiftPMの前に `make native` が必要。通常は `make build-debug` / `make test` が依存を準備する。
Rustを変更したらネイティブライブラリも作り直す。開発中の別作業ツリーは `OCRUS_SOURCE_DIR` で指定できる。
画像は画素のまま渡し、OCRのためにCLIやPythonを起動しない。モデルはアクター内で再利用する。
推論は専用executorで直列に実行し、キャンセル時にはC側のトークンも停止させる。
結果を返した要求が現在の要求かを確認し、閉じた画面や次の要求へ古い結果を反映しない。
OCR結果パネルも `SafeHostingView.makeContainer` を使う。画面取得にはScreenCaptureKitを使い、
範囲選択前に撮った画面と実際の画像寸法で座標を変換する。
配布時は `OcrusModels/rec.ocnn` と `dict.txt` を同梱し、自己診断はホーム側へフォールバックせず読み込む。
モデル、画面の画像、認識結果は公開リポジトリに追加しない。
同じ範囲の画像をVisionとocrusへ並行して渡し、結果とエラーは各列へ独立して反映する。
片方の終了を待ってからもう片方を開始したり、両方の終了まで表示を待ったりしない。

- **言語**: Swift 6.2 (Strict Concurrency)
- **UI**: SwiftUI + AppKit (NSPanel)
- **データ**: GRDB.swift (SQLite), JSON 永続化
- **検索**: Fuse-Swift (ファジー検索)
- **ショートカット**: KeyboardShortcuts (Option+Space)
- **テスト**: Swift Testing (`import Testing`, `@Test`, `@Suite`, `#expect`)
- **パッケージ**: Swift Package Manager
- **ツール管理**: mise（`mise.toml` で Python と GNU Make を固定。Swift は Xcode のツールチェーンを使う）
- **最小OS**: macOS 26

## ターミナルと選択操作の検証（2026-12-26）

- iTerm2 は `create window with default profile` が返した窓を保持し、その窓のセッションへ送る。入力時に `current window` を引き直すと、間に前面へ出てきた別の窓へ送ってしまう。
- Terminal、iTerm2、Ghostty の `osascript` と cmux CLI は `LaunchService.commandInput` で入力を渡す。引数に本文を載せるとプロセス一覧に表示され、長いスクリプトでは起動に失敗する。標準エラーの詳細は公開ログに出さない。Hayatty は辞書の命令を同じ PID に Apple Events で送る。
- Warp と Ghostty 用の `.command` は権限 0700 で作り、開けなければ即時削除する。成功直後に削除すると端末が読み込めないため、期限切れの掃除に任せる。`LaunchServiceTests` では実際の端末に送信せず、標準入力の長さ、エラー、権限、削除を検証する。
- エディタとターミナルの選択位置は移動前にも範囲を検査する。範囲外なら下移動で先頭、上移動で末尾を選ぶ。`SelectionIndexBoundaryTests` に整数の上下限を含める。

## プロジェクト構造

```
Package.swift               # Swift Package 定義
Makefile                    # ビルド・インストール
Resources/                  # Info.plist, AppIcon.icns, entitlements
Sources/
  IgniteroCore/             # コアモジュール (テスト可能なライブラリ)
    Ignitero.swift          # アプリバージョンの解決口（正本は Resources/Info.plist の CFBundleShortVersionString ただ 1 つ。Swift 側に定数を置くとリリース CI の bump 対象から漏れて二重管理になる。取得できない場合は "0.0.0" 等へ潰さず nil を返し、呼び出し側が更新確認を諦める）
    App/                    # AppCoordinator（SettingsChange で設定変更を reloadOnly / cacheInvalidated / updateScheduleChanged に振り分けて即時反映。バナー dismiss は updateCache.dismissedVersion へ永続化し、書き込みは必ず SettingsManager.updateSettings 経由で行う — 素の代入 + save() だと保存失敗時にメモリだけ dismiss 済みになり、次の設定変更でユーザーが許可していない値が巻き込まれて永続化される。ランチャー表示時（onShowLauncher）は clearSearch の後に updateSearch を明示的に呼ぶ — 空クエリの検索結果 = 最近使った項目だが、SwiftUI の onChange は searchQuery が既に空のときは発火しないため、呼ばないと「起動直後は履歴が出ず、一度入力して消したときだけ出る」挙動になる。checkForUpdates は Ignitero.version が nil（`.app` 以外での起動）なら確認自体をスキップする。キャッシュ読込失敗時は履歴 purge をスキップ。executeResult は履歴復元可能な app/directory/command のみ選択履歴に記録し、emoji/カラーピッカー/Web検索は一過性アクションとして記録しない（網羅的 switch で種別追加時の記録漏れを防ぐ）。空パス/URL 履歴が累積し正規履歴を押し出すのを防止。ディレクトリ結果の開き先は SearchResult.directoryEditorRawValue で解決し、Finder 指定（opensInFinder）は editor: nil で LaunchService.openDirectory の Finder 分岐へ渡す — editor == nil は「既定エディタ」を意味するため、Finder 指定を editor だけで表すと区別できず既定エディタで開いてしまう（2026-03 の既定エディタ適用で入った回帰を 2026-10 に修正）。「〜で開く」表示とアイコンのバッジも同じ規則を使う。履歴 purge は設定ファイルの読込失敗中（SettingsManager.loadFailed）は行わない（登録ディレクトリとコマンドが既定値＝空のまま validPaths が作られ、終了時の保存で消失が永続化されるため）。キャッシュに配下の項目が 1 件も無い登録ディレクトリは「前回のスキャンで中身を確かめられなかった」（外付けドライブ未接続・権限拒否）とみなし、その配下の履歴を purge しない（historyPathsUnderUnverifiedRoots。キャッシュだけを読む起動経路でも同じ判定になり、未接続ボリュームへの I/O も発生しない）。カラーピッカーの HEX は四捨五入（hexString）— 切り捨てると sRGB 変換の誤差で 1 小さくなる）, GlobalShortcutManager（Carbon ホットキー C コールバックとショートカット変更通知は `Task { @MainActor in }` で確実に MainActor へディスパッチ。保存済みショートカットのキーコードは UserDefaults 上で範囲が検証されないため、carbonHotKeyParameters で UInt32 に収まるか確かめてから登録する — `UInt32(_:)` のままだと壊れた値で起動のたびに停止する）, MenuBarActions（キャッシュ再構築は onRebuildCache コールバックで AppCoordinator.rebuildCacheAndReload に、設定を開く操作は onOpenSettings で AppCoordinator.openSettings に委譲）, ApplicationActivation（ApplicationActivating で NSApplication の活性化ポリシーとアクティブ化を包む。SystemApplicationActivator.bringToFront は設定・AI 利用枠・OCR の結果の窓を前に出してから `activate(ignoringOtherApps: true)` を呼ぶ共通の口）, SettingsActivation（SettingsActivationSession が設定を開いている間だけ .regular にする。詳細は補足（2026-12-17、設定ウィンドウ））, CacheBootstrap（スキャン中に届いた再構築要求（設定変更・メニュー・自動更新）は捨てずに rescanRequested として予約し、走行中のスキャンが終わったあとに最新の設定で 1 回だけ再スキャンする — 走行中のスキャンは開始時点の設定のコピーで動くため、要求を捨てるとスキャン中に変えた除外アプリ・登録ディレクトリが次の起動・自動更新までキャッシュへ反映されない。設定ファイルの読込失敗中（SettingsManager.loadFailed）はスキャンせず既存キャッシュを保持する — 既定設定でスキャンすると登録ディレクトリ・除外アプリの無いキャッシュで置き換えてしまう。スキャン完了は onScanCompleted で全アプリ一覧ごと通知し、起動時・自動更新・手動再構築すべてで ViewModel 再読込を一本化。アプリとディレクトリの保存は CacheDatabase.saveAppsAndDirectories で 1 つのトランザクションに束ねており、片方だけ成功して片方が失敗した瞬間に「新世代の apps + 旧世代の directories」という不整合キャッシュが残るのを防ぐ。事前 clearCache はせず、スキャン失敗時は既存キャッシュを保持。DB 保存失敗時は ViewModel への完了通知を抑止し false を返すことで、スキャン結果と古いキャッシュの不整合が「成功」として伝搬するのを防止。lastScanDate は「最後にキャッシュ更新が成功した時刻」を意味するため defer 内では更新せず、保存成功後にのみ更新する（失敗時にも更新するとメニュー表示で「直前に成功した」かのように振る舞ってしまう）。startAutoUpdate は冒頭で必ず stop して設定変更を反映。runScan は isScanning ガードで再入防止。登録ディレクトリ由来のアプリ（scanForApps）は mergeableDirectoryApps を通してから合流させる — 除外フィルタを適用しないと除外済みアプリが登録ディレクトリ経由で復活し、同一パスを弾かないと saveAppsAndDirectories の INSERT OR REPLACE 後勝ちで DirectoryScanner の情報の薄い AppItem がアプリスキャン側のアイコン・ローカライズ名・originalName を上書きする。自動更新ループは `guard let self else { break }` で所有者の解放時に必ず終了する — 非構造化 Task は参照が消えても自動キャンセルされないため、`self?.runScan()` のままだとプロセス終了まで空回りするタスクが残る）, PerformanceMonitor
    Data/                   # CacheDatabase (GRDB), SettingsManager, SelectionHistory（CacheDatabase のマイグレーション v2 で directories に opens_in_finder 列を追加し、Finder 指定を持たない v1 のキャッシュは空にして「キャッシュが空なら必ずスキャン」で作り直させる（キャッシュは再生成できるため、起動時更新を無効にしている環境でも次の起動で正しい値になる）。CacheDatabaseProtocol は保存・読み込みの両方を公開し、AppCoordinator は具象 CacheDatabase に依存せずキャッシュを ViewModel へ反映。プロトコルは全メソッドを `async` にし、実装も GRDB の async API（`try await dbQueue.write/read`）を使う — 同期メソッドにすると `@MainActor` の呼び出し元（CacheBootstrap）からはアクターホップが起きず、数百件の INSERT と WAL の fsync がそのままメインスレッドで走って UI が止まる。saveApps/saveDirectories は単体置換用、CacheBootstrap のスキャン経路では saveAppsAndDirectories(apps:directories:) を必ず使い、両テーブルを 1 つの SQLite トランザクションで置換して世代不整合を防ぐ。設定JSON破損時はバックアップ復旧、バックアップ作成失敗は warning ログを残してデフォルト復元を継続、I/Oエラーは呼び出し側へ伝播。SettingsManager と SelectionHistory は読込失敗後の保存を拒否し、起動継続後の終了処理がデフォルト設定・空履歴で既存ファイルを上書きするのを防ぐ。外部復旧後の再読込に成功した場合だけ保存を再開する。SettingsManager.updateSettings は設定変更と保存を一体化し、保存失敗時はメモリ上の設定も変更前へ戻して未保存値との不整合を防ぐ。カスタムコマンド履歴は command://UUID 識別子で管理。purgeInvalidPaths は allowlist 方式で、validPaths（アプリ/ディレクトリのパス + command://UUID）に含まれないエントリと空パス・Web検索URLを起動時に削除）
    Models/                 # AppItem, DirectoryItem（editor == nil は既定エディタ、Finder 指定は opensInFinder で別に持つ）, EditorType（エディタのショートカットキー w/c/v/a/z と表示名の唯一の対応表。EditorPickerState / RadialPickerItemFactory / LaunchService.displayName はここへ委譲する — 対応表を別々に持つと、ラジアル表示に出たキーを押しても選べない食い違いが起きる）, TerminalType, EditorInfo, TerminalInfo
    Services/               # SearchService（クエリ長は maxQueryLength=64 で打ち切る — fuse-swift 1.4.0 の Bitap は `bitArr[finish + 1] = (1 << i) - 1` で i==63 に到達すると Int.min - 1 の算術オーバーフローでプロセスごと SIGTRAP し、threshold=0.4 では 158 文字の貼り付けでアプリが落ちる（157 文字までは安全なことを実測済み）。ライブラリ側の maxPatternLength は宣言だけで検査に使われていないため呼び出し側で必ず制限する。Fuse.Pattern は createPattern で 1 度だけ作って全項目で使い回す。空クエリ履歴は使用回数+最終利用日時で優先し、同 count・同 lastUsed・同名の場合は path で tie-break して Dictionary 反復順による非決定的な並びを防止。選択履歴のキーワードは記録時・比較時とも SearchQueryNormalizer で正規化し、大文字/全角/前後空白でも履歴ブーストが効く。applyHistoryBoost はクエリに一致した履歴を完全一致・前方一致ごとのパス別辞書へ索引化し、結果ごとの履歴全走査を避ける。同じ一致種別では入力順の先頭の count を使い、完全一致は前方一致より優先する。count が 0 や負数でもこの優先順位を変えない。fuseScore は Fuse の内部 lowercased（isCaseSensitive=false デフォルト）と重複するため外側で text.lowercased() を呼ばない）, LaunchService（カスタムコマンド履歴は command://UUID 識別子で管理。Web検索特殊アクションのクエリ値は `&` / `=` / `+` 等を値としてパーセントエンコード。実行ディレクトリはシェルエスケープし、`cd --` でハイフン始まりディレクトリがオプションと誤認されるのを防ぐ。.command スクリプトは `cd -- ... || exit 1` で作業ディレクトリ消失時に別 cwd でのコマンド実行を防止（AppleScript 経路の `&&` と同等）。Terminal/iTerm2/GhosttyはAppleScript。Ghostty 1.3.1 で `new window` + `input text + \\n` を確認し、辞書に `send key` もあるが改行込みの `input text` で実行を確定する。executeAppleScript は osascript の stderr Pipe ハンドルを取得直後 defer で close し、AppleScript 経路でも FD リークを防止（cmux CLI 経路と同方針）。GhosttyでAppleScript失敗時は.commandへフォールバック。cmux は 2.x の CLI だけで操作する（2.0.0 で AppleScript の辞書が標準スイートだけになり、0.x の CLI も削除された。経緯は補足（2026-12-17））。ディレクトリは `cmux open <dir> --focus`、カスタムコマンドは `--json workspace create --focus` で作った端末へ `terminal <term_id> send --text - --wait none` で入力する（stdout/stderr/標準入力を一時ファイルで受け渡し、出力のデッドロックと入力パイプの SIGPIPE を防ぐ。一時ファイル削除はハンドル取得前、各 FileHandle の close は取得直後に defer 登録し、2 本目のハンドル取得失敗でも FD と一時ファイルを残さない。各操作は 10 秒で打ち切り、再実行しない。準備確認は `app ping` と `session current ping` の両方で、実行ファイルの存在と実行権限を確認してから各 5 秒上限で待機し、無応答時は terminate して false を返し、正常終了のみ成功扱い（stdout/stderr 破棄には FileHandle.nullDevice ではなく各プロセス専用の書き込み用 /dev/null ハンドルを使う））。Warpは.command（Warp は AppleScript 辞書を取得できないため URL Scheme/Launch Configuration 方式と `.command` 実行を採る）、Terminal.appは/Systemパス優先。`.command` 経路は端末の存在確認をファイル生成より先に行う — 逆順だと未インストールの端末指定時に書き出し済みの一時ファイルが削除されないまま throw して $TMPDIR に残る。エディタ/ターミナルのパスは resolveApplicationPath が `/Applications` → `~/Applications` の順で探す — AppScanner.defaultScanTargets は `~/Applications` も走査しているため、`/Applications` 固定だと「検索結果には出るのに開こうとすると editorNotFound で失敗する」不整合になる）, AppScanner（scanApplications は `@concurrent async` でバックグラウンド実行されメインスレッドを塞がない。ローカライズ名は per-app の mdls spawn ではなく URLResourceValues.localizedNameKey で取得。Info.plist はスキャンループ内で loadInfoPlist により 1 回だけ読み込み・パースし、除外判定・名前抽出・アイコン解決で共有してアプリ 1 件あたりの plist 二重・三重読込を排除（public な plistNames/iconFilePath/extractAppInfo は読み込み済み plist を受け取る private 版へ委譲し、既存 API と挙動を維持）。除外アプリはパス・表示名・バンドル名で照合し、isExcluded(app:excludedApps:) でスキャン後の再フィルタも可能。一覧まとめての再フィルタは `@concurrent` の excluding(_:excludedApps:) を使う — isExcluded は Info.plist を読む同期 I/O のため、MainActor 上で直接 filter するとアプリ数に比例して UI が止まる（実測: 158 アプリで約 90ms）。excluding は Set を 1 度だけ構築して isExcluded(_:excludedSet:) へ渡す — 配列版を要素ごとに呼ぶと Set がアプリ数ぶん再構築されて O(アプリ数 × 除外数) になる）, DirectoryScanner（`DirectoryScannerProtocol.scan` は `@concurrent async` で登録ディレクトリ走査中もメインスレッドを塞がない。親ディレクトリは parent_search_keyword を検索名に反映。`.app` 拡張子の通常ファイルは isDirectory チェックで AppItem 登録を防止。結果はパスで一意化し、明示登録の親エントリを別登録の子エントリより優先する — directories テーブルの主キーは path で保存は配列順の INSERT OR REPLACE（後勝ち）のため、重複したまま返すと個別登録した検索キーワードとエディタ指定が、親ディレクトリをまとめて登録しただけで無音で消える）, UpdateChecker（GitHub Releases: owayo/ignitero-launcher。安定版はAPI配列順ではなくVersionComparatorで最大バージョンを選択。VersionComparatorはプレリリース(-)/ビルドメタ(+)を除いたコア部分を0埋めで比較し、1.2.0-beta.1を1.2.1と誤認しない。await 中の dismissedVersion 変更を反映するため判定直前に最新値を再取得。updateCache の設定保存失敗は warning ログを残す。キャッシュの有効判定は経過時間を `(0..<cacheExpiry)` の範囲で行う — 上限だけで判定すると checkedAt が未来日時（時計ずれ・他マシンの settings.json 持ち込み）のとき負値が常に上限未満となって無条件でキャッシュヒットし、この分岐は checkedAt を更新しないため実時刻が追いつくまでアップデート確認が黙って止まる。HTTPURLResponse のステータスコードを早期に検証し、200 番台以外（GitHub API のレート制限超過で返る 403 を含む）は配列ではないエラー JSON 本文を JSONDecoder に渡す前に弾いて、ステータスコードを含む warning を残す）, IMEController（TIS APIはメインスレッド実行）, CalculatorEngine（括弧付き式は再帰下降でパースするため、`(((…` のように極端に深くネストした入力（演算子を含む文字列を検索欄へ大量貼り付けすると checkForCalculatorExpression 経由で evaluate が呼ばれる）はスタックオーバーフローでアプリ全体が SIGSEGV クラッシュする。maxParenDepth=128 の深さ上限を超えたら無効な式として nil を返す。`+`/`*`/単項マイナスは既にループ化してスタック消費を抑えている）, IconCacheManager（自動更新と手動再構築の並行書き込みからファイル破損を守るため `.atomic` で書き込み。アプリ更新で .icns の中身だけ変わった場合に古いキャッシュを返さないよう、ソース mtime とキャッシュ mtime を比較してソースが新しければ再生成。ソース mtime が取得できない場合は既存キャッシュをそのまま使い無用な再生成を抑制）, EmojiKeywordSearch（EmojiKit の `Emoji.matches(_:)` は最後に `localizedName(in:)` → `Bundle.module` を辿り `.app` 配置でアプリ全体を落とすため呼ばない。自前 standardMatches が char → unicodeName → EmojiLocalizedNames の辞書引きの順で判定し、安価なキーワード辞書を先に短絡させる）, EmojiLocalizedNames（`ResourceBundle.emojiKit` で解決した `EmojiKit_EmojiKit.bundle` の `<lang>.lproj/Localizable.strings` を辞書として一度だけ読む。未解決なら空辞書で縮退）, ResourceBundle（SwiftPM リソースバンドルの唯一の解決口。`Contents/Resources` → 実行ファイル同階層の 2 段で探し、失敗時は `nil` を返す。`Bundle.module` は `.app` では構造的に解決できないため使わない）, HapticService
    UI/                     # LauncherPanel, LauncherView（アプリアイコンは static let で 1 度だけ読み込む — body は打鍵・選択移動のたびに再評価されるため、その都度 `.icns` を読み直すと入力のたびにヒッチが出る）, LauncherViewModel（選択確定時は searchResults.indices で負値を含む範囲外 selectedIndex を拒否し、公開状態へ不正値が設定されても配列範囲外クラッシュを防ぐ）, DirectoryPathResolver（設定画面のフォルダ選択で、実在する祖先ディレクトリを遡って探す。`URL.deletingLastPathComponent()` は `..` を解決せず末尾が `..` の URL では同じ URL を返す（不動点）ため、正規化せずに遡るとループが停止せずメインスレッドごと固まる。`standardizedFileURL` で畳んでから、遡上が進まなくなったら打ち切る）, WindowManager（OperationQueue.main から発火するアプリ切替通知は `Task { @MainActor in }` で確実に MainActor へディスパッチ。パネルは表示のたびに中央配置するため位置永続化は持たない。グローバルのクリック監視には自アプリのクリックが届かないため、ランチャー表示中はローカル監視も置き、設定画面などランチャー以外の自分のウィンドウを押したら閉じる）, SettingsView（ディレクトリ一覧は id: \.path と firstIndex(path:) 再検索で行を識別し、削除・並び替え時の index ずれによる誤更新/削除を防止。addDirectory は path を一意キーとして重複登録を防ぐ。ログイン時起動 Toggle は LaunchAtLoginManaging の非同期キャッシュを読み、body/getter で SMAppService.mainApp.status を同期取得しない。フォルダ選択は環境値 directoryChooser の DirectoryChooser を通す）, SettingsWindowController（設定ウィンドウを AppKit で持つ。SwiftUI の Window シーンと openWindow は使わない。中身は SettingsView を SafeHostingView のコンテナに埋める。開いている間だけ .regular、閉じ終えてから .accessory。詳細は補足（2026-12-17、設定ウィンドウ））, DirectoryChooser（設定画面のフォルダ選択。NSOpenPanel を設定ウィンドウのシートで出し、親が無い・非表示のときだけ runModal。表示中の要求は無視し、cancel() 後や次の要求に古い完了を反映しない）, SettingsViewModel（ログイン項目状態は LaunchAtLoginManaging 経由で Task.detached に逃がし、SettingsView の描画中に SMAppService の同期 I/O で UI スレッドをハングさせない。保存に成功した CRUD だけが onSettingsChanged(SettingsChange) を発火し、ランチャーへの反映漏れを防ぐ）, ShortcutRecorderSettingRow（KeyboardShortcuts.Recorder/RecorderCocoa は SwiftPM の Bundle.module へ依存し .app 配置時にクラッシュするため使用禁止。自前 NSButton で記録し、表示は必ず ShortcutDisplayFormatter 経由で行う）, ShortcutDisplayFormatter（`String(describing: shortcut)` / `KeyboardShortcuts.Shortcut.description` は SpecialKey.space の `"space_key".localized` で Bundle.module を初期化し assertionFailure を起こすため代替フォーマッタを必須化。modifier 表示順 ⌃⌥⇧⌘ と Carbon キーコード→記号マップ＋UCKeyTranslate で Bundle.module を一切踏まない。UInt16 に収まらないキーコード（壊れた保存値）は停止せず「?」と表示する）, EditorPickerPanel（確定通知は Terminal と同じ onSelect コールバック方式。ポーリング監視は廃止済み）, TerminalPickerPanel（選択確定時は terminals.indices で負値を含む範囲外 highlightedIndex を拒否する）, RadialPickerView, EmojiPickerPanel（AppCoordinator は Editor/Terminal ピッカーと同様に WindowManager.showPicker/hidePicker で isPickerVisible を管理し、表示中の Option+Space でも確実に閉じる。× ボタンによる onDismiss 未通知での状態固着を防ぐため styleMask に .closable を含めず、Escape / 絵文字選択 / Option+Space で閉じる）
  IgniteroLauncher/         # 実行可能ターゲット (@main エントリ)
    IgniteroApp.swift
Tests/
  IgniteroCoreTests/        # Swift Testing
.backup/                    # Tauri v2 旧実装 (参照用)
```

補足（2026-12-17）: cmux 2.0.0 への自動更新で、ディレクトリを cmux で開けなくなった。カスタムコマンドも同じ原因で失敗していた。2.0 は作り直された版（cmux NEXT。バンドル ID は `com.cmuxterm.app` のまま）で、Swift 版の CLI を削除した。`new-workspace` は `unknown resource scope "new-workspace"` で失敗し、`sdef` も標準スイートだけになったため、AppleScript 経路と CLI のフォールバックが両方とも失敗していた（置き換えの一覧は [CLI 契約の Removed](https://github.com/manaflow-ai/cmux/blob/v2.0.0/docs/cli-contract.md#removed)）。cmux は 2.x の CLI だけで操作し、0.x への互換経路は残さない。失敗してから別世代の経路を試すと、応答だけ失われた作成・送信が二重に実行され得るため。

- ディレクトリは `cmux open <dir> --focus` で開く。フォルダ名のワークスペースができ、端末の cwd もそのフォルダになる。`open` はファイルも開くため、`cmuxDirectoryPath` で先にディレクトリか確かめる。`--focus` は値（true/false）を省略できる書式なので、パスより後ろに置く
- カスタムコマンドは `--json workspace create --focus` で作った端末へ、`terminal <term_id> send --text - --wait none` で入力する。`--cwd` は付けず、打ち込む `cd -- … && eval …`（`shellCommand`）で移動する。相対パスと `~` の扱いを他の端末とそろえ、移動できなければ端末にエラーを出すため
- 送信前にプロンプトを待たない。`terminal wait --until prompt` は OSC 133 のシェル統合に頼り、この環境の zsh ではシェルの起動後も時間切れになった。作成直後に送った入力は、シェルが起動後に読んで実行した
- CLI は解決した cmux.app の `Contents/Resources/bin/cmux` だけを使う。CLI はアプリ向けの操作の送り先を自分を含むアプリバンドルから求め、PATH 上の `cmux` は別のビルドを指すことがあるため
- 子プロセスには `CMUX_*` / `ACPMUX_*` を渡さない（`cmuxCLIEnvironment`）。`make dev` を cmux の端末から起動するとこれらを受け継ぎ、送り先が呼び出し元の端末やセッションになる。環境変数が無ければ、デーモン向けの操作はアプリのセッション `cmux-app` に届くので、`--session` は指定しない
- 準備確認は `app ping` と `session current ping` の両方。各操作は 10 秒で打ち切り、再実行しない。終了コードは 0 成功 / 1 操作の失敗 / 2 使い方の誤り / 3 接続できない / 124 待ちの時間切れ。`--json` の失敗は stderr に `{"code","message"}` で出るので、`cmuxErrorMessage` が message と code を取り出す
- 最前面化は従来どおり osascript の `activate` を使う（辞書が標準スイートだけでも `activate` は効く）
- 実機での確認は `IGNITERO_CMUX_LIVE=1 swift test --filter CmuxLiveSmokeTests`。本物の CLI へ中継するスクリプトで `--focus` を外し（`open` には `--no-focus` を付ける）、作ったワークスペースは最後に閉じる。利用者のフォーカスを動かさないため。cmux を更新したら走らせて、CLI の変更に気付けるようにする

補足（2026-12-17、設定ウィンドウ）: 設定ウィンドウがランチャーや他アプリの背面に回る問題を直した。ランチャーの歯車から開くと、`.statusBar` レベルのランチャーが設定ウィンドウの上に残り、キーボードの入力もランチャーに残っていた。メニューバー常駐（`.accessory`）のままでは Dock にも ⌘Tab にも出ないので、一度他アプリの背面に回ると、メニューから開き直すしか戻る手段がなかった。

- 設定ウィンドウは SwiftUI の `Window` シーン（`openWindow` を `MenuBarLabel.onChange` の Bool で迂回していた）をやめ、`SettingsWindowController` が AppKit の `NSWindow` で持つ。中身は `SettingsView` を `SafeHostingView.makeContainer` に埋める。`SafeHostingView` は SwiftUI の最小サイズを伝えないので、`contentMinSize`（520×400）を窓に設定する
- メニューバー・ランチャーの歯車・ランチャーの ⌘, は、すべて `AppCoordinator.openSettings()` を通す。ランチャー・ピッカー・AI 利用枠・OCR を先に閉じてから表示する（Option+Space で閉じるのと同じ扱い）
- 開いている間だけ `.regular` にし、Dock・⌘Tab・ウインドウメニューから戻れるようにする。`.accessory` へは `windowWillClose` の後、メインアクターの次の周回で戻す（閉じる処理の途中でアプリの状態を変えない）。閉じた直後に開き直した場合は、古い復帰を ID で無効にする。Dock のアイコンを押したら `applicationShouldHandleReopen` で設定を手前に出す
- アクティブ化は `SystemApplicationActivator.bringToFront()`（`activate(ignoringOtherApps: true)`）を、窓を `makeKeyAndOrderFront` で前に出した後に呼ぶ。macOS 27.3 の実機で、Ghostty が前面の状態からランチャーの ⌘, で開くと、`NSApp.activate()` は同期・次の周回・100ms 後のどれでも通らず、設定ウィンドウが Ghostty の背面に出た。`ignoringOtherApps: true` は通った。ただし `.accessory` のまま、見えている窓が無い状態（ランチャーを閉じた直後）で呼ぶと通らない。ランチャーの `ai` で開く AI 利用枠のパネルは、この順（アクティブ化 → 窓）と `NSApp.activate()` のせいで、作られても画面に出なかった（`NSPanel` は非アクティブの間は隠れる）。窓 → アクティブ化の順にすると出る。OCR の結果のパネルも同じ順にそろえた。`.regular` にするだけでは前面に出ない。将来この API が効かなくなっても、設定は `.regular` なので Dock と ⌘Tab から戻れる
- `collectionBehavior` は `[.managed, .moveToActiveSpace, .auxiliary, .fullScreenNone]`。`.auxiliary` は Apple が設定ウィンドウ向けとする値。`.moveToActiveSpace` を単独で設定すると macOS 26.5 で `_validateCollectionBehavior` が落ちるので組み合わせる。最小化は styleMask から外し、拡大は `windowShouldZoom` で断る（HIG の設定ウィンドウの作法）。`isRestorable = false` で終了時に開いていても復元しない
- 位置と大きさは `IgniteroSettingsWindow` の名前で記憶する。記憶した位置のタイトルバーがポインタのある画面に見えなければ、その画面の中央に出す。閉じたらウィンドウを破棄し、次に開くときに作り直す（編集途中のフォームを持ち越さない。選んでいたタブは `SettingsViewModel` が持つ）
- フォルダ選択は `DirectoryChooser` が設定ウィンドウのシートで出し、設定を閉じるときに `cancel()` する
- ランチャー表示中に自分の別のウィンドウ（設定画面など）を押したときも、ランチャーを閉じる。グローバルのクリック監視は自アプリのクリックを拾わないので、ローカル監視を足した
- テストは `ApplicationActivating` のスパイで活性化ポリシーの切り替えを記録し、テストのプロセスのポリシーは変えない。設定ウィンドウは `constrainFrameRect` を上書きした窓を `windowFactory` で渡して画面外に置く（タイトル付きの窓は手前に出すときに AppKit が画面内へ寄せる）。`AppCoordinator` のテストは `SettingsPresenting` のスパイを渡す
- 実機（macOS 27.3）では、⌘, と歯車で前面に出てキー入力を受けること、他アプリへ切り替えると背面に回り Dock に残ること、Dock のアイコン・歯車で同じ窓が前面に戻ること、フォルダ選択が設定ウィンドウのシートになること、ランチャーを重ねて Escape またはクリックで設定に戻ること、閉じると `.accessory` に戻り前のアプリにフォーカスが返ること、ランチャーの `ai` で AI 利用枠のパネルが画面に出てアプリがアクティブになることを、アクセシビリティ API と `CGWindowListCopyWindowInfo` の重なり順で確認した。メニューバーの「設定…」は、この環境ではステータス項目が AX に出ず自動で押せなかった（同じ `openSettings()` を通る）

補足（2026-10-15）: 作業ディレクトリ付きのコマンドは `LaunchService.shellCommand` で組み立て、AppleScript と cmux CLI から共用する。`cd ... && <コマンド>` と直接連結すると、移動に失敗しても `;`・`||`・改行以降が別のディレクトリで実行されるため、`cd ... && eval <shellEscaped(command)>` としてコマンド全体を条件付き実行する。サブシェルを使わず、`export` や `cd` の効果を対話シェルに残す。`.command` は子シェルなので `cd ... || exit 1` を維持する。全経路の cd は `directoryChangeCommand` を通し、入力例の `~/Projects` を実行時に展開してから引用する（引用符内ではシェルが `~` を展開しない）。cmux の CLI は固定の `/Applications` 配下にせず、現在の `applicationPath(for:)` が解決したアプリの同梱 CLI を候補に含め、実行権限まで確認する。起動後のインストールに追従するため `static let` で探索結果を固定しない。`EmojiLocalizedNames.localeCandidates` は元の識別子に加えて BCP 47・地域・文字体系の候補を作る。`zh_CN` / `pt_BR` を言語コードだけへ落とすと `zh-Hans.lproj` / `pt-BR.lproj` に届かず検索名を失う。未対応言語は空辞書へ縮退し、`zh_TW` を `zh-Hans` へ落とさない。端末辞書は Terminal.app 2.15 / iTerm2 3.7.1 / Ghostty 1.3.1 / cmux 0.65.1 で再確認し、Warp 0.2026.09.16.08.27.02 は引き続き非対応。Python は `mise.toml` で 3.14.8 に固定し、`mise.lock` の書式2を維持する。

補足（2026-09-26）: 選択履歴の `count` は JSON から `Int.max` を読み込める。再記録時の `count += 1` と、空クエリ検索時に同一パスの複数履歴を合算する `existing.count + entry.count` は算術オーバーフローでアプリを落とすため、上限・下限で飽和させる。履歴を記録する経路と検索結果を集約する経路の両方を境界値テストで守る。端末辞書は Terminal.app 2.15 / iTerm2 3.7.1 / Ghostty 1.3.1 / cmux 0.64.25 でコマンド入力 API を再確認。Warp 0.2026.09.16.08.27.02 は `sdef` がエラー -192 で、AppleScript 要望 Issue #3364 も未完了のため `.command` 方式を維持する。

補足（2026-09-22）: 検索欄への長文貼り付けでアプリが落ちる致命的な不具合を修正した。fuse-swift 1.4.0 の Bitap 実装は `bitArr[finish + 1] = (1 << i) - 1` で `i == 63` に到達すると `1 << 63` が `Int.min` になり、続く `- 1` が算術オーバーフローでプロセスごと SIGTRAP する。`i` は `floor(threshold * pattern.len)` まで伸びるため threshold=0.4 では 158 文字が境界（157 文字までは安全、158 文字で exit 133 を実測）。ライブラリ側の `maxPatternLength` は宣言されるだけで検査に使われていないため、`SearchService` 側で `maxQueryLength=64` の上限を設けた。バージョンの正本は `Resources/Info.plist` だけになり、`Ignitero.version` は `Bundle.main` から読む Optional になった（`make verify-bundle` が Info.plist と `--print-version` の一致を検査する）。SwiftPM のリソースバンドルは debug が flat（`<bundle>/ja.lproj`）、release が macOS バンドル（`<bundle>/Contents/Resources/ja.lproj`）と配置が異なるため、`Makefile` の検証とテストは両方を許容する（読み出しは `Bundle` API 経由なのでどちらでも成立する）。Terminal.app 2.15 / iTerm2 3.7.1 / Ghostty 1.3.1 / cmux 0.64.25 の AppleScript 辞書を再確認し、Warp 0.2026.07.01.09.21.01 は引き続き非対応（要望 Issue warpdotdev/warp#3364 は 2026-05-20 の更新を最後に `enhancement` / `triaged` / `area:window-tabs-panes` ラベルが付いたまま未対応）。

補足（2026-08-28）: Warp が AppleScript 非対応であることは `sdef` のエラー -192 だけでなく、`Info.plist` に `NSAppleScriptEnabled` / `OSAScriptingDefinition` がなく `Contents/Resources` に `.sdef` も無いことで確定している（標準スイートすら定義されていない）。要望 Issue warpdotdev/warp#3364 は 2023-07 起票のまま未対応。`Bundle.module` を踏む EmojiKit / KeyboardShortcuts の API を「呼んでよい」側へ格下げしないこと。`.app` 配置では **`Bundle.module` は構造的に解決できない**（詳細は後述「`Bundle.module` は `.app` では解決できない」）。`Makefile` が `.bundle` を `Contents/Resources` / `Contents/MacOS` へコピーしても SwiftPM の accessor はそのどちらも見ないため、これまで動いていたのは `.build` の絶対パス fallback が生きている開発マシンだけだった。リソースバンドルの解決は必ず `ResourceBundle.resolve(named:)` 経由で行い、`Bundle.module` は書かない。

補足（2026-08-13）: Warp 0.2026.07.01.09.21.01 は `sdef /Applications/Warp.app` がエラー -192 で AppleScript 辞書を取得できないため、引き続き `.command` ファイル方式を維持する。Terminal.app 2.15 / iTerm2 3.6.11 / Ghostty 1.3.1 / cmux 0.64.22 はローカル辞書で AppleScript 対応を確認済み。アプリと登録ディレクトリの走査は `@concurrent` で MainActor 外へ移し、起動時・自動更新・手動再構築中の UI 停止を防ぐ。

補足（2026-08-02）: `CacheDatabase` のインメモリ生成は `inMemory()` ファクトリで意図を明示する。`Settings` / `RegisteredDirectory` は未知の enum rawValue だけを既定値へ落とし、他の設定を保持する。`SelectionHistory` は上限超過時に追加直後の新規エントリを削除候補から除外し、既存履歴のうち保持スコアが最低のものを削除する。

補足（2026-06-29）: LaunchService の `runCmuxPing` は macOS 26 の SwiftPM テスト環境で短命プロセスの終了検出が 1 秒を超えることがあるため、5 秒上限で待機する。`Process` の stdout/stderr 破棄には `FileHandle.nullDevice` を使わず、各プロセス専用に書き込み用 `/dev/null` ハンドルを開いて終了後に閉じる（`FileHandle.nullDevice` を stdout/stderr に渡すと子プロセス終了検出が進まず false negative になる環境がある）。

補足（2026-10-04）: macOS 27.0.1 で `NSHostingView.windowDidLayout` → `updateAnimatedWindowSize` → ウィンドウリサイズ → `AppKitScrollView.didChangeValue(forKey:)` → `_postWindowNeedsLayout` の再入により SIGABRT が発生した。クラッシュ時のパネルは 680×4528pt まで膨張していた（本来の最大高さは 500pt）。`sizingOptions = []`・`noIntrinsicMetric`・autoresizing の設定だけではこの直接リサイズ経路を防げないため、hosting view を `NSWindow.contentView` に直接設定しない。Launcher/Editor/Terminal/Emoji の全パネルは `SafeHostingView.makeContainer(rootView:in:)` で AppKit コンテナの子へ埋め込む。Emoji は `NSVisualEffectView` を渡して背景を保持し、四辺の Auto Layout 制約を作らず autoresizing で追従させる。ウィンドウのサイズ管理は AppKit 側に任せる。

`WindowManager.resizeForResults` は高さの状態を即時更新し、実フレームの変更は MainActor の次の処理へ延期して連続要求を集約する。SwiftUI の `onChange` 内で同期 `setFrame(display: true)` を実行しない。同じ実フレーム高さなら何もせず、変更時も `display: false, animate: false` とし、反映時点の上端を保つ。表示直前は最新の高さを同期反映してから中央配置し、非表示時は保留要求を捨てる。延期だけで CATransaction の外へ出る保証はないため、コンテナ構造が主対策。回帰検証は同期 `layoutIfNeeded` だけで済ませず、実際の LauncherView を表示し、検索件数変更・選択スクロール・アニメーション・非同期表示サイクルを通して途中のリサイズも上限内に収まるか確認する。短時間の負荷テストでは元の SIGABRT 自体は再現していないため、テスト成功を長時間常駐後の再発がない証明とは扱わない。

補足（2026-10-15、配布リソース検証）: Swift 6.4 の新ビルド方式では `.build/debug` / `.build/release` が `.build/out/Products/Debug` / `Release` へのリンクとなる。`smoke_resources.sh` が旧配置の `.build/*/*/*.bundle` だけを探すと、退避0件のまま検証が成功してしまう。新配置の `.build/out/Products/*/*.bundle` も復旧・退避対象に含め、0件なら検証未実施として失敗させる。`.app/Contents/Resources` は退避しない。新方式の accessor は `Bundle.main.resourceURL` も探索するが、対応対象の Swift 6.2 / 6.3 の旧方式では解決できないため、ライブラリ API の使用禁止と `ResourceBundle` 経由の解決は緩めない。`SmokeResourcesTests` は旧・新配置でビルド側だけが隠れることと、自己診断の成功・失敗のどちらでも復元されることを検証する。

補足（2026-10-22）: キャッシュ・コマンドの再読込ではデータ一覧の差し替えだけで終えず、ランチャー表示中なら現在のクエリで `refreshSearchResults()` を呼ぶ。選択中の項目が更新後もあれば種別とパスで選択を引き継ぎ、自動更新による選択の先頭リセットを防ぐ。検索文字列の `onChange` はデータ変更では発火しないため、呼ばないと削除済みの項目や編集前のコマンドを実行できてしまう。キャッシュ再読込では履歴 purge と ViewModel の履歴反映を済ませてから再検索し、空クエリの履歴も最新にする。非表示中は `clearSearch()` の状態を保持する。`LaunchService.appleScriptEscaped` は CR を削除せず `\r` にエスケープし、コマンドと作業パスを保持する。回帰テストでは生成した文字列リテラルだけを AppleScript で復元し、端末へイベントを送らず一致を確かめる。端末辞書は cmux 0.65.2 で再確認済み。Terminal.app / iTerm2 / Ghostty / cmux は AppleScript、Warp は辞書非対応のため `.command` を維持する。

## 開発コマンド

2026-12-03 の点検で GRDB.swift を 7.12.1 に更新した。SwiftPM の依存を解決する前に `make native` で XCFramework を作る。
端末5種の実機辞書と AppleScript 対応4種の構文確認結果は [端末対応表](docs/features.md#ターミナル自動化方式) に記載した。

- `SettingsManager.load()` は、ID が欠落または null の旧形式のコマンドに割り当てた UUID を元の JSON に一度だけ書き込む。既存 ID と未知のフィールドは保持する。
- フォルダ追加画面で登録済みのパスを選び直した場合は、設定の保存とキャッシュの再構築を省く。末尾のスラッシュはスキャンと同じ規則で扱う。
- 親子両方が登録されていると、親から列挙した子のパスだけでは子の中身を読めたと判断できない。子の配下を確認できるまで履歴を保つ。
- コマンドのフォルダ選択には `DirectoryPathResolver.nearestDirectory(to:)` を使う。更新通知のキャッシュも `SettingsManager.updateSettings` で保存し、失敗時は次回の取得を許す。

補足（2026-11-12）: GRDB.swift は 7.12.0、Python は mise.toml の 3.15.2 を使用する。
mise.lock は書式2と macOS arm64・x64 の URL・チェックサムを維持する。
端末辞書は Terminal.app 2.15 / iTerm2 3.7.1 / Ghostty 1.4.0 / cmux 0.65.2 で再確認し、
対応する4端末のテンプレートは osacompile で構文を確認した。Warp は辞書非対応のため .command を維持する。
OCRGeometryTests は四方向のドラッグと、画面端で切り取った後の最小4ptの境界も検証する。
終了時は選択履歴を保存し、設定は再保存しない。設定は変更時に保存済みであり、終了時に書き戻すと
起動中の外部編集を上書きし、削除した設定ファイルも再作成してしまう。
GlobalShortcutManager はキーコードの検証前に変更監視を登録し、不正値から設定画面で復旧できるようにする。
通知から MainActor へ渡した処理は監視の継続を確認し、teardown 後にホットキーを復活させない。
通知センターとショートカット取得処理を注入し、テストではユーザーの保存設定を変更しない。
Rustの検査もビルドと同じツールチェーンのrustc・cargo・cargo-clippyを絶対パスで揃える。
Homebrew版が混在すると同じ版番号でもE0514になる。混在した場合は生成メタデータを削除して再検査する。

```bash
make build        # リリースビルド（Swift 6.3.2 の optimizer クラッシュ回避で -Xswiftc -Onone を付与）
make build-debug  # デバッグビルド
make test         # テスト実行 (swift test)
make bundle       # .app バンドル作成
make install      # /Applications にインストール＆起動
make run          # ビルド後に .app を起動
make dev          # デバッグビルド＆直接実行
make verify-bundle     # .app に必要なリソースバンドルが揃っているか検証 (bundle/dev が自動実行)
make smoke-resources   # .build の .bundle を退避して .app のリソース解決を自己診断
make verify-sign  # インストール済み .app の署名を確認
make log          # ログストリーム (Logger の subsystem com.ignitero.launcher。バンドル ID とは別)
make clean        # ビルドキャッシュ削除
```

Hayatty のフォルダ起動は、署名済みのランチャーを送信元にして確認する。
`open -n -W -a /Applications/IgniteroLauncher.app --args --self-test-hayatty-folder "$PWD"`
で検索結果の右矢印と同じ処理を呼び、開いたタブで `pwd -P` を確認する。
起動中の Hayatty を更新すると、旧プロセスの実行ファイルを macOS が識別できず、許可画面の前に
Apple Events が -1743 で失敗することがある。送り先と前面表示には同じ有効な PID を使う。

### ツールの版（mise）

GNU Make はネイティブ依存のビルドで CMake が選ぶ `gmake` のために固定する。mise の shim が PATH にあって版が未設定だと、C コンパイラの動作確認で止まる。更新時はルートで `mise install` を実行する。

Python の版は `mise.toml` が正（`scripts/update_emoji_keywords.py` 用）。Makefile は `$(RUN) python3`（= `mise exec -- python3`）で呼ぶ。`mise install` は PATH に載せないため、素の `python3` だと `mise activate` していない環境（IDE・GUI から起動した make）で別の版が動く。mise が見つからないと Python を使うターゲットは `$(error ...)` で止まる（黙って PATH のツールへ落とさない）。PATH のツールを使うときは `SYSTEM_TOOLS=1` を明示する。mise.toml のツールを呼ばないターゲットは `NO_MISE_TARGETS` に足す（判定は make がファイルを読む時点で動くため、後ろで `+=` しても効かない）。

- `mise.lock` は CI（`jdx/mise-action`、`minimum_release_age: 14d`、`MISE_LOCKED=1`）が使う mise で読める書式にする。手元の新しい mise で新規作成すると書式 3（mise 2026.9.16 で導入）になり、CI の mise が 2026.9.16 未満のうちは読めずに `--locked` が落ちる。既存の lock は書き込み時に書式が保たれるので、版を変えたら既存の `mise.lock` を残したまま `mise lock --platform macos-arm64` で更新する（作り直す場合は CI と同じ版の mise を使う）
- GitHub Actions の `uses:` はコミット SHA に固定し、版をコメントに残す（例: `actions/checkout@<SHA> # v7.0.1`）。`depup --github-actions` が、同じメジャーの中で公開から一定期間たった版へ更新する。タグ（`@v7`）の指定に戻さない。未認証だと GitHub API の回数制限で失敗するので、`GH_TOKEN=$(gh auth token)` を付けて実行する
- Swift は Xcode のツールチェーン（macOS 26 SDK）を使うため mise では管理しない

### ビルドと配布

- macOS は Apple Silicon のみ。`make setup` で依存を準備し、`make ci` でテストと同梱リソースの検証を行う。
- GitHub Actions では非公開サブモジュール `Native/ocrus` の取得に `OCRUS_READ_TOKEN` が必要。対象リポジトリの Contents 読み取りだけを許可する。CI と Release は親リポジトリに記録されたコミットを取得する。
- リリースの版更新は `chore(release): v<version>` の 1 行。DMG と SHA-256 の一覧には版を付ける。

### コード署名とアクセシビリティ権限

`bundle` / `dev` は `CODESIGN_IDENTITY` で署名する。この変数は「ローカルの自己署名 identity が
あればそれ、無ければ ad-hoc (`-`)」に解決されるため、証明書を持たない CI や他マシンでも
ビルドは止まらない。

ad-hoc 署名 (`codesign --sign -`) は再ビルドのたびに cdhash が変わる。macOS の TCC は
「bundle ID + 署名」の組で権限を記憶しているため、ad-hoc のままだと `make install` のたびに
別アプリ扱いになり、**アクセシビリティ権限（グローバルショートカット Option+Space に必須）が
黙って無効化される**。システム設定のチェックは入ったまま残るので「許可しているのに効かない」
という分かりにくい壊れ方をする。ローカル開発では固定 identity で署名してこれを避ける。

- 署名が ad-hoc に落ちていないかの確認: `make verify-sign`（`Authority=` があれば固定署名、
  `Signature=adhoc` なら fallback 中）
- ad-hoc から固定署名へ切り替えた直後は、**一度だけ**権限を許可し直す必要がある
  （システム設定 > プライバシーとセキュリティ > アクセシビリティ でチェックを外す → 付け直す →
  アプリ再起動。効かなければ `−` で削除してから追加し直す）
- 一時的に別 identity を使う場合は `make CODESIGN_IDENTITY="別の名前" install`
- リリース成果物（`.github/workflows/release.yml`）は配布用のため ad-hoc のままで、この仕組みの
  対象外（Gatekeeper を通すには Developer ID + notarization が別途必要）

## 検索の性能計測

`IGNITERO_SEARCH_BENCHMARK=1 swift test --arch arm64 --filter SearchBenchmarkTests` で任意のベンチマークを実行する。
通常のテストではスキップし、時間の合否判定は行わない。20・500・2,000 アプリと履歴50件を使い、
各ケースのウォームアップ5回後に7標本を出力する。比較は同じビルド条件で別プロセスを3回起動し、
スレッドCPU時間を主指標にする。経過時間、結果の署名、テストプロセス自身の最大RSSも記録する。
2026-10-31 の測定条件と採否は `docs/maintenance-2026-10-31.md` を参照する。

SelectionHistory の保持スコアは、対数へ渡す count だけを 0 以上へ収める。負数の JSON も読めるため、
NaN や負の無限大で削除候補の比較を壊さない。保存値と検索の補正値は従来の仕様を保つ。
Python と GNU Make の更新時は mise.lock の書式2と macos-arm64 の取得元・チェックサムを維持する。

## テスト規約

- Swift Testing フレームワーク (`import Testing`) を使用、XCTest は不使用
- テストファイルは `Tests/IgniteroCoreTests/` に配置
- `@Suite` でグループ化、`@Test` でテスト関数をマーク
- `#expect` でアサーション
- プロトコルベースの DI でモック差し替え可能 (AppScannerProtocol, CacheDatabaseProtocol, IMEControlling, Launching, LaunchAtLoginManaging, URLSessionProtocol)

## アーキテクチャ

- **MVVM**: LauncherViewModel, SettingsViewModel でUIロジックを分離
- **AppCoordinator**: 全コンポーネントを統合するメインコーディネーター
- **Protocol-based DI**: テスト容易性のためプロトコル経由で依存注入
- **@MainActor + @Observable**: SwiftUI/AppKit の状態管理
- **Sendable**: Swift 6.2 Strict Concurrency 準拠
- **@MainActor**: SettingsManager, WindowManager 等の状態管理クラスはメインアクター隔離で保護

## ライブラリ使用上の制約（クラッシュ回避ルール）

### 旧 SwiftPM の `Bundle.module` は `.app` では解決できない（全ライブラリ共通）

SwiftPM の旧ビルド方式が生成する `resource_bundle_accessor.swift` の探索先は次の 2 つだけ。

1. `Bundle.main.bundleURL` 直下（= `.app/` のルート、`Contents/` と同階層）
2. ビルド時に焼き込まれた `.build/<triple>/<config>/` の**絶対パス**

`.app/Contents/Resources` も `Contents/MacOS` も候補に入らない。1 を満たすには `.app` の
ルート直下へリソースを置く必要があるが、それは `codesign` が
"unsealed contents present in the bundle root" で拒否する。つまり `.app` では
**`Bundle.module` は 2（ビルドディレクトリの絶対パス）でしか解決できない**。

結果として `Bundle.module` を踏む経路は次の条件で必ずクラッシュする（`Bundle.module` は
非 Optional なので呼び出し側で握れない）。

- `make clean` や容量確保で `.build` を消した
- 他マシン / CI ビルドの配布物を使った（`.github/workflows/release.yml` の成果物を含む）

実例（2026-09-01、`app_version` 26.6.0）: `.build` の生成物が消えた状態で絵文字ピッカーの
検索欄に入力したところ、`EmojiKeywordSearch.search` → `EmojiKit.Emoji.matches(_:)` →
`localizedName(in:)` → `Bundle.module` で SIGTRAP。unified log に
`EmojiKit/resource_bundle_accessor.swift:12: Fatal error: could not load resource bundle:
from /Applications/IgniteroLauncher.app/EmojiKit_EmojiKit.bundle or
/Users/.../.build/arm64-apple-macosx/release/EmojiKit_EmojiKit.bundle` が残っていた。
`.ips` の `asi` は空なので、この種のクラッシュはメッセージ本文を unified log
（`/usr/bin/log show --predicate 'process == "IgniteroLauncher"'`）で拾う。

**規則**: リソースバンドルの解決は必ず `ResourceBundle.resolve(named:)` を通す
（`Contents/Resources` → 実行ファイル同階層の 2 段で探し、失敗時は `nil`）。
`Bundle.module` および `Bundle.module` をデフォルト引数に持つライブラリ API は書かない。
バンドルが解決できない場合は機能を縮退させる（fail-open）——絵文字検索であれば
ローカライズ名による一致だけを落とし、Unicode 名とキーワード辞書で検索を続ける。

`Makefile` の `bundle` / `dev` が `.bundle` を `Contents/Resources` へ置くのは、この
`ResourceBundle.resolve(named:)` が読むため（`Bundle.module` のためではない）。
`Contents/MacOS` へのコピーは標準の探索経路（`Bundle.main.resourceURL` /
`Bundle.main.url(forResource:)` / `Bundle(for:).resourceURL` / SwiftPM の accessor）の
どれからも参照されないため削除した。

**再発の検出**（3 層）:

1. `make verify-bundle`（`bundle` / `dev` が自動実行、CI も通る）——
   `.app/Contents/Resources` に代表ファイル（`EmojiKit_EmojiKit.bundle/ja.lproj/Localizable.strings`、
   `IgniteroLauncher_IgniteroCore.bundle/emoji_keywords_ja.json`）があるかを見る。
   `Bundle(url:)` は空ディレクトリでも成功するので、バンドルの有無ではなく中身で判定する。
2. `make smoke-resources`（`ci.yml` / `release.yml` のゲート）—— `.build/<triple>/<config>/*.bundle`
   を一時退避して `Bundle.module` の fallback を無効化し、`.app` を `--self-test-resources`
   で起動して `ResourceSelfTest`（`Sources/IgniteroCore/App/`）を走らせる。
   **開発マシンでこの障害を再現できる唯一の手段**。`Emoji.matches` を呼ぶ実装へ戻すと
   同じ `fatalError` で `make` が Error 133 (SIGTRAP) になることを確認済み。
   過去にクラッシュした 3 経路（絵文字検索・ショートカット表示・絵文字カテゴリ名）を通す。
3. ユニットテスト —— 疑似バンドルでの fail-open と、実リソースに対する EmojiKit の
   レイアウト前提（`<lang>.lproj/Localizable.strings`、キー = 絵文字そのもの）の検証。
   **EmojiKit を更新したらこのテストが落ちないか確認する**（前提が変わるとテーブルが
   無音で空になり、ローカライズ名検索だけが静かに死ぬ）。

バンドルを解決できなかった場合は `EmojiLocalizedNames` / `EmojiKeywordSearch.init` が
warning を残す（`make log`）。無音で機能が消えるのを避けるため、縮退は必ず記録する。

未実装の強化候補: 引数ラベルまで見て `localizedName(in:)` と `localizedName(in:bundle:)` を
区別する構造的 lint。`self-test` が通らない新規経路で危険 API を呼ぶと 2 では検出できない。

### KeyboardShortcuts（過去 2 度の設定画面クラッシュ原因）

以下の API を呼ぶと SwiftPM の `Bundle.module` 解決が `.app` 内で失敗し `assertionFailure` で SIGTRAP（設定画面を開いた瞬間にアプリ全体クラッシュ）。**いかなる呼び出しも禁止**。

- `KeyboardShortcuts.Recorder`（SwiftUI ビュー）— `record_shortcut`.localized 等
- `KeyboardShortcuts.RecorderCocoa`（NSView）— 同上
- `KeyboardShortcuts.Shortcut.description` および `String(describing: shortcut)` — `SpecialKey.space` で `"space_key".localized`
- `print(shortcut)` / `"\(shortcut)"` / Logger の `\(shortcut)` 補間 — `CustomStringConvertible` 経由で同じ

代替実装:
- ショートカット記録 UI: 自前の `ShortcutRecorderSettingRow`（`Sources/IgniteroCore/UI/`）
- ショートカット表示文字列: 自前の `ShortcutDisplayFormatter`（`Sources/IgniteroCore/UI/`）
- ログ出力: `shortcut.carbonKeyCode` / `shortcut.carbonModifiers` の数値のみを出力

呼んでよい API:
- `KeyboardShortcuts.getShortcut(for:)` / `setShortcut(_:for:)` / `reset(_:)`
- `KeyboardShortcuts.Shortcut.init(event:)` / `init(carbonKeyCode:carbonModifiers:)` / `init(_:modifiers:)`
- `Shortcut.key` / `Shortcut.modifiers` / `Shortcut.carbonKeyCode` / `Shortcut.carbonModifiers` / `Shortcut.nsMenuItemKeyEquivalent` / `Shortcut.isTakenBySystem`
- `KeyboardShortcuts.Name.toggleLauncher.initialShortcut`

回帰テスト: `Tests/IgniteroCoreTests/ShortcutDisplayFormatterTests.swift` が Option+Space を含む全特殊キー組み合わせで `Bundle.module` 経由のクラッシュが起きないことを保証する。

### EmojiKit（Emoji ピッカー起動時 1 度・絵文字検索時 1 度のクラッシュ原因）

以下の API を呼ぶと EmojiKit 内の `Localizable.localizedName` / `localizedText` がデフォルト引数の `Bundle.module` を解決しに行き、`.app` 配置時の SwiftPM リソースバンドル解決失敗で `assertionFailure` → SIGTRAP（Emoji ピッカーを開いた瞬間にアプリ全体クラッシュ）。**いかなる呼び出しも禁止**。

- `EmojiCategory.localizedName` / `localizedName(in:)` — 既定 `bundle: .module`
- `EmojiCategory.labelText` / `labelText(for:)` — 内部で `localizedName` を呼ぶ
- `EmojiCategory.label` / `label(for:)` — 同上
- `Emoji.GridSectionTitle(_:)` — 内部で `category.labelText(for:)` を呼ぶ
- `EmojiGrid(..., sectionTitle: { $0.view })` — デフォルト `view` は `GridSectionTitle`
- `Localizable.localizedText(for:in:)`（バンドル省略形） — 全 `Localizable` 適合型で同根
- `Emoji.localizedName` / `localizedName(in:)` — 既定 `bundle: .module`
- `Emoji.matches(_:in:)` / `Collection<Emoji>.matching(_:in:)` — 内部で最後に `localizedName(in:)` を呼ぶ（2026-09-01 に絵文字検索でこれを踏んでクラッシュ）

代替実装:
- カテゴリ表示名: 自前の `EmojiCategoryDisplayName`（`Sources/IgniteroCore/UI/`）
- セクションタイトル: `Text(EmojiCategoryDisplayName.text(for: params.category).uppercased())` を `sectionTitle:` クロージャで直接構築
- 絵文字のローカライズ名: 自前の `EmojiLocalizedNames`（`Sources/IgniteroCore/Services/`）。`ResourceBundle.emojiKit` 経由で `EmojiKit_EmojiKit.bundle` を解決し、`<lang>.lproj/Localizable.strings`（キー = 絵文字、日本語 1,885 件）を辞書として一度だけ読む。解決できなければ空辞書で縮退する
- 絵文字の一致判定: 自前の `EmojiKeywordSearch.standardMatches(_:query:)`。`char` 一致 → `unicodeName` 部分一致 → `EmojiLocalizedNames` の辞書引きの順で、`Bundle.module` を一切踏まない。EmojiKit の実装が絵文字 1 件ごとに `Bundle(path:)` と `NSLocalizedString` を呼んでいたのに対し辞書引き 1 回で済むため、検索も速くなる

呼んでよい API:
- `EmojiCategory.id` / `symbolIconName` / `symbolIcon` / `emojis` / `hasEmojis` / `hasEmoji(_:)`
- `EmojiCategory.smileysAndPeople` 等の standard ケース、`.persisted(_:)` / `.custom(...)`
- `Collection.standardGrid` / `standardCategories`
- `EmojiGrid` 本体（`sectionTitle:` を自前 View で渡せば安全）
- `Localizable.localizedName(in:bundle:)` / `localizedText(for:in:bundle:)` — bundle を明示すれば `.module` を踏まない

回帰テスト:
- `Tests/IgniteroCoreTests/EmojiCategoryDisplayNameTests.swift` が `standardGrid` 全カテゴリで `Bundle.module` を踏まずに表示名が返ることを保証する
- `Tests/IgniteroCoreTests/EmojiLocalizedNamesTests.swift` が、バンドル未解決でも空辞書に縮退すること・疑似バンドルの `Localizable.strings` を読めること・`standardMatches` が辞書なしでも Unicode 名で一致することを保証する
