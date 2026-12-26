# 更新履歴

### 2026年12月26日の更新

- iTerm2 でカスタムコマンドを実行するとき、入力までに別の窓が前面に出ても、新しく作った窓に送るようにしました。
- 長い AppleScript が OS の引数上限を超えて起動できない問題を修正しました。`.command` ファイルは所有者だけが使えるようにし、端末を開けなかった場合はすぐに削除します。
- エディタとターミナルの選択位置が範囲外でも、矢印キーで先頭または末尾に移動できるようにしました。
- Python を 3.15.3、Rust の serde を 1.0.230、serde_json を 1.0.157、tokio を 1.54.2 に更新し、GNU Make 4.4.1 を mise の管理対象に加えました。

### 2026年12月17日の更新

設定ウィンドウが、ランチャーやほかのアプリの後ろに回る問題を直しました。ランチャーの⚙️から開くと、ランチャーが設定ウィンドウの上に残り、キー入力もランチャーに入ったままでした。一度ほかのアプリの後ろに回ると、メニューから開き直すしか戻る方法がありませんでした。

- 設定を開くときは、ランチャーを閉じてから設定ウィンドウを手前に出します。ランチャーで `⌘` + `,` を押しても開けます。
- 設定ウィンドウを開いている間だけ、Dock と `⌘` + `Tab` にアプリのアイコンが出ます。ほかのアプリの後ろに隠れても、Dock のアイコンか `⌘` + `Tab` で戻れます。閉じるとメニューバー常駐に戻ります。
- 設定ウィンドウを開いたままランチャーを出したときは、設定ウィンドウをクリックするとランチャーが閉じます。
- フォルダの選択は、設定ウィンドウに付くシートで開きます。
- ウィンドウの位置と大きさを次回も使います。ポインタが前回と別の画面にあるときは、その画面の中央に開きます。
- ランチャーの `ai` で開く AI利用枠のパネルも、同じ原因で画面に出ないことがあったので直しました。画面の文字を読み取った結果のパネルも、同じ方法で前に出します。

依存関係を更新しました。

- 同梱の ai-usage を v26.11.100 に更新し、AI利用枠の表示を ai-usage と同じ規則にそろえました。手動リセットは、週間枠を回復するものだけを1つの回数にまとめ、Fable のリセットと5時間枠だけのリセットは数えません。使用率を取得できない枠はバーを描かずに「使用率不明」と表示します。リセット日時には曜日を付けて残り時間と同じ色にし、Grok の Free 枠で拒否された記録は「5分前に拒否」のように黄色で表示します。
- GitHub Actions の `uses:` を、同じメジャー内の版のコミット SHA に固定しました（`actions/checkout` v7.0.1 など）。
- Swift の依存（GRDB.swift 7.12.1 ほか）と Python 3.15.2 は最新でした。

cmux 2.0.0 に更新すると、ディレクトリを cmux で開けなくなる問題を修正しました。カスタムコマンドも cmux で実行できなくなっていました。2.0 で、ランチャーが使っていた CLI のコマンド（`new-workspace` など）と AppleScript の辞書が削除されたためです。

- ディレクトリは `cmux open` で、フォルダ名のワークスペースとして開きます。カスタムコマンドは、新しく作ったワークスペースの端末へ入力して実行します。
- cmux 2.0 以降が必要になりました。0.x の操作方法には対応しません。cmux 側の設定（Socket Control Mode）の変更は不要になりました。
- cmux の CLI は、cmux.app に同梱されたものだけを使います。詳しくは [ターミナル自動化方式](features.md#ターミナル自動化方式) にあります。

### 2026年12月3日の更新

- 旧形式のカスタムコマンドにも履歴用 ID を保存し、再起動後も「最近使った項目」から呼び出せるようにしました。
- 親子で登録したフォルダでは、親から子の名前だけが見える場合も、読めなかった子の配下の履歴を保持します。
- 登録済みフォルダを選び直しても個別設定を保持します。コマンドの作業フォルダを選ぶときは、入力したパスから最も近い実在ディレクトリを開きます。
- 更新通知のキャッシュを保存できなかった場合は、次の確認で再取得します。
- GRDB.swift を 7.12.1 に更新しました。5端末の実行方式も再確認しました。[ターミナル自動化方式](features.md#ターミナル自動化方式)

2026-11-12 追記（定期メンテナンス）:

- GRDB.swift を 7.11.1 から 7.12.0、Python を 3.15.0 から 3.15.2 へ更新。mise.lock の書式2と macOS arm64・x64 の取得元・チェックサムを維持
- 終了時に設定を再保存して外部編集を上書き・削除済みファイルを再作成する問題を修正。履歴の終了時保存は維持し、実ファイルの読み直しで検証
- ショートカットの保存値が不正でも設定変更を監視し、再起動なしで復旧できるように修正。監視解除後の保留通知による再登録も防止
- Terminal.app 2.15 / iTerm2 3.7.1 / Ghostty 1.4.0 / cmux 0.65.2 の実機辞書と、対応する4端末の AppleScript テンプレートの構文を確認。Warp は引き続き `.command` 方式。資料は [README.md の端末対応表](features.md#ターミナル自動化方式)を参照
- OCR の座標変換に、四方向のドラッグと画面端の最小選択サイズのテストを追加。OCR・AI利用枠・ネイティブ連携の英語の説明コメントを日本語化

2026-10-22 追記（定期メンテナンス）:

- `main` をリモートと同期。`depup --install --include-pinned` で Swift の4依存が最新版であることを確認。Python 3.15.0 は公開日を取得できず更新が保留されたため、`mise.toml` の 3.14.8 と書式2の `mise.lock` を維持
- Terminal.app 2.15 / iTerm2 3.7.1 / Ghostty 1.3.1 / cmux 0.65.2 の実機辞書を再確認。Warp は AppleScript 対応要望が未完了で辞書もなく、`.command` 方式を維持。資料は [README.md の端末対応表](features.md#ターミナル自動化方式)を参照
- 表示中にキャッシュやコマンド設定が更新されても、入力を変えるまで古い検索結果が残る問題を修正。現在のクエリで再検索し、空クエリの履歴にも反映。非表示中はクリア済みの状態を維持
- 再検索後も同じ項目があれば、種別とパス（コマンドは永続ID）で選択を引き継ぐ。削除された場合は先頭を選択し、全件削除では未選択にする
- AppleScript 生成時に CR（復帰文字）が消え、コマンドや作業パスが変わる問題を修正。対応する4端末について、生成した文字列を AppleScript 自身で復元する回帰テストを追加。端末へコマンドは送信しない
- astro-sight で全体の構造・複雑度・未参照シンボルを確認。大規模なリファクタリングは行わず、再現できる不具合の修正と回帰テストを追加。設定・配布スクリプトに残っていた英語の説明コメントを日本語化
- 既存の生成スクリプトで絵文字辞書を更新し、エントリ数は 2,318 → 2,327。既存142エントリのキーワードも更新
- 回帰テストを7件追加し、全1,130テストを逐次実行で成功。関連8テストの実行も成功。通常の並列実行では既存の非同期待機テスト1件が時間切れになったが、単独実行は成功
- Swift の整形検査、Actionlint、ShellCheck、Python 構文検査を通過。`make smoke-resources` ではビルド側のバンドル8件を退避し、配布用 `.app` のリソース自己診断がすべて成功

2026-10-15 追記（定期メンテナンス）:

- `main` をリモートと同期し、開始時にあったドキュメントの変更を保持。`depup --install --include-pinned` で Swift の4依存が最新版であることを確認し、Python を 3.12.14 → 3.14.8 へ更新。`mise.lock` は書式2を維持
- Terminal.app 2.15 / iTerm2 3.7.1 / Ghostty 1.3.1 / cmux 0.65.1 の実機辞書と公式資料を再確認。Warp は引き続き AppleScript 辞書を持たず `.command` 方式を維持。調査資料は [README.md の端末対応表](features.md#ターミナル自動化方式)に記載
- 作業ディレクトリが存在しないとき、`cd ... && a; b` の後半が別のディレクトリで実行される問題を修正。AppleScript と cmux CLI が同じ生成処理を使い、`cd ... && eval '<コマンド全体>'` で移動成功時だけ実行する。bash / zsh で修正前の実行漏れと修正後の抑止を確認
- 設定画面の入力例 `~/Projects` が引用符内で展開されず実行に失敗する問題を修正。AppleScript / CLI / `.command` の全経路で実行時にチルダを展開
- `~/Applications` にだけ cmux を置くと同梱 CLI を見つけられない問題を修正。CLI の探索をアプリの解決先に合わせ、実行権限のない候補を飛ばす。起動後の追加にも追従
- `zh_CN` / `pt_BR` のロケールで同梱の `zh-Hans` / `pt-BR` 辞書を読めず、絵文字名で検索できない問題を修正。地域・文字体系の候補を追加し、未対応言語や別の文字体系にはフォールバックしない
- astro-sight で全体の構造・複雑度・未参照シンボルを確認。特殊キー対応表の switch（複雑度39）は責務が一つのため維持し、確定バグに関係するコマンド生成だけを共通化。既存の英語コメントも日本語へ修正（ツール指示と DocC の構文は維持）
- Swift 6.4 の出力配置で配布リソース検証が退避0件のまま成功する問題を修正。旧・新配置の両方を対象にし、0件はエラーに変更。自己診断の成否にかかわらず復元されることもテスト

- Swift 6.4 / macOS 27.0.1 で全1,123テスト成功。リリースビルドと、ビルド側バンドル8件を退避した配布リソース自己診断も成功。Python の構文・基本 lint、ShellCheck を確認。Swift Format の既存の行長警告2件は処理の不具合ではないため維持

2026-09-26 追記（定期メンテナンス）:

- `main` を `origin/main` と同期し、`depup --install --include-pinned` で依存4件がすべて最新版であることを確認
- Terminal.app 2.15 / iTerm2 3.7.1 / Ghostty 1.3.1 / cmux 0.64.25 の AppleScript 辞書でコマンド入力 API を確認。Warp 0.2026.09.16.08.27.02 は `sdef` がエラー -192 で、要望 Issue #3364 も未完了のため `.command` 方式を維持
- astro-sight の構造・未参照シンボル・差分影響を確認し、リファクタリングを要する問題は見つからなかった
- 履歴 JSON の `count` が `Int.max` の場合、再記録時の加算と空クエリ検索時の同一パス集計が整数オーバーフローでクラッシュする問題を修正。両経路の境界値テストを追加し、1,055件すべて成功

2026-09-22 追記（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、未コミット変更のない `main` をリモート最新と同期
- `depup --install --include-pinned` を実行し、KeyboardShortcuts 3.0.1 → 3.1.0、EmojiKit 3.0.1 → 3.1.0（いずれもマイナー）へ更新。GRDB.swift 7.11.1 / Fuse-Swift 1.4.0 は最新のため据え置き。破壊的変更なし
- Terminal.app 2.15 / iTerm2 3.7.1 / Ghostty 1.3.1 / cmux 0.64.25 のローカル AppleScript dictionary を再確認。Warp 0.2026.07.01.09.21.01 は `Info.plist` に `NSAppleScriptEnabled` / `OSAScriptingDefinition` がなく `.sdef` も同梱していないため引き続き非対応で、要望 Issue warpdotdev/warp#3364 も 2026-05-20 の更新を最後に `enhancement` / `triaged` / `area:window-tabs-panes` ラベルが付いたまま未対応。URL scheme はディレクトリを開くだけで任意コマンドを実行できないため代替にならず、`.command` 方式を維持
- astro-sight で複雑度・未参照シンボル・変更影響を確認。100 行を超える関数は描画処理の 1 件のみ（121 行）、60 行超も 5 件で、挙動変更を伴うリファクタリングは不要と判断
- コードベース全体レビュー（プロセス実行系 / データ永続化系 / UI 層 / 検索・更新系の 4 観点）で、確実なバグ 10 件を修正
  - **検索欄への長文貼り付けでアプリが落ちる（致命的）**: fuse-swift 1.4.0 の Bitap 実装が `(1 << 63) - 1` の算術オーバーフローで SIGTRAP する。threshold=0.4 では 158 文字が境界で、157 文字までは安全なことを実測で確認。ライブラリ側の `maxPatternLength` は検査に使われていないため `SearchService` 側で上限を設けた
  - **設定画面のフォルダ選択で UI が固まる（致命的）**: `URL.deletingLastPathComponent()` が `..` を解決せず不動点になるため、`~/Projects/../Documents` のようなパスで遡上ループが停止しなかった
  - **登録ディレクトリの設定が無音で消える**: `DirectoryScanner` が同一パスを重複生成し、`INSERT OR REPLACE` の後勝ちで個別登録した検索キーワードとエディタ指定が上書きされていた
  - **アップデート通知が出ない**: `Ignitero.version` のハードコードが Info.plist と食い違っていた（リリース CI は Info.plist だけを bump する）。バージョンの正本を Info.plist 1 つに集約し、`make verify-bundle` で実行時の自己申告値との一致を検査するようにした
  - **キャッシュ保存がメインスレッドを塞ぐ**: `CacheDatabaseProtocol` が同期メソッドだったため、数百件の INSERT と WAL の fsync が `@MainActor` 上で実行されていた。全メソッドを `async` 化
  - 最近使った項目が起動直後に表示されない、`checkedAt` が未来日時だとアップデート確認が停止する、自動更新タスクが所有者解放後も空回りする、除外判定が O(アプリ数 × 除外数) になる、`~/Applications` のエディタを起動できない、の 5 件も併せて修正
- SwiftPM のリソースバンドルが debug は flat（`<bundle>/ja.lproj`）、release は macOS バンドル（`<bundle>/Contents/Resources/ja.lproj`）と配置が異なることが判明したため、`Makefile` の検証とテストを両形式に対応させた（読み出しは `Bundle` API 経由のため機能自体は両方で成立する）
- テスト数を 1029 → 1053 に増加（重複排除 4 件、長大クエリ 3 件、パス解決 5 件、バージョン解決 4 件、未来日時キャッシュ 3 件、除外セット 3 件、表示時の履歴 2 件）
- 全 1053 テスト（211 スイート）、リリースビルド、`make bundle`、`make smoke-resources` を実行して成功

2026-08-28 追記（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、未コミット変更のない `main` をリモート最新と同期
- `depup --install --include-pinned` を実行し、EmojiKit 3.0.0 → 3.0.1（パッチ）へ更新。GRDB.swift 7.11.1 / KeyboardShortcuts 3.0.1 / Fuse-Swift 1.4.0 は最新のため据え置き。破壊的変更なし
- Terminal.app 2.15 / iTerm2 3.6.11 / Ghostty 1.3.1 / cmux 0.64.22 のローカル AppleScript dictionary を再確認。Warp 0.2026.07.01.09.21.01 は `sdef` エラー -192 に加えて `Info.plist` に `NSAppleScriptEnabled` / `OSAScriptingDefinition` がなく `.sdef` も同梱していないため標準スイートすら未定義であることを確認し、要望 Issue warpdotdev/warp#3364 が 2023-07 から未対応のままであることも併せて確認して `.command` 方式を維持
- astro-sight で全体の複雑度・未参照シンボル・変更影響を確認。最大複雑度39は特殊キーの網羅的な単純マッピング、次点は11で、最大ファイルも935行のため挙動変更を伴うリファクタリングは不要と判断
- コードベース全体レビューで、登録ディレクトリ由来のアプリがキャッシュへ合流する経路の確実なバグ2件を修正
  - **除外設定の適用漏れ**: `scanForApps` で拾ったアプリは除外フィルタを通しておらず、ユーザーが除外したアプリが登録ディレクトリ経由で検索結果へ復活していた
  - **アプリ情報の劣化**: `DirectoryScanner` の `AppItem` は `.app` のファイル名しか持たないため、`~/Applications` のようにアプリスキャン対象と重なるディレクトリを登録すると `INSERT OR REPLACE` の後勝ちでアイコン・ローカライズ名・`originalName` が失われていた。同一パスはアプリスキャン側を優先するよう変更
  - あわせて、除外判定が Info.plist を読む同期 I/O（実測: 158 アプリで約90ms）を MainActor 上で実行していた問題を `AppScannerProtocol.excluding` の `@concurrent` 化で解消
- テスト数を 1006 → 1013 に増加（除外フィルタ適用・同一パスの優先・重複排除・除外なし時の保持と、`excluding` の既定実装 3 件）
- デバッグビルド・全1013テスト（199スイート）を実行して成功

2026-08-13 追記（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、未コミット変更のない `main` をリモート最新と同期
- `depup --install --include-pinned` を実行し、GRDB.swift 7.11.1 / KeyboardShortcuts 3.0.1 / EmojiKit 3.0.0 / Fuse-Swift 1.4.0 がすべて最新であることを確認
- Terminal.app 2.15 / iTerm2 3.6.11 / Ghostty 1.3.1 / cmux 0.64.22 のローカル AppleScript dictionary と公式情報を再確認。Warp 0.2026.07.01.09.21.01 は `sdef` エラー -192 で辞書を取得できないため、現行の `.command` 方式を維持
- astro-sight で全体の複雑度・未参照シンボル・変更影響を確認。最大複雑度39は特殊キーの網羅的な単純マッピング、次点は11の逐次処理と描画処理で、挙動変更を伴うリファクタリングは不要と判断
- コードベース全体レビューで、Swift 6.2 以降の実行規則により `async` のファイル走査が呼び出し元の MainActor 上で進み、起動時・自動更新・手動再構築中に UI を停止させる問題を修正
  - アプリスキャンと登録ディレクトリスキャンのプロトコル・実装を `@concurrent async` に統一
  - ブロッキング I/O 中にも MainActor が進行できることを実物の `DirectoryScanner` で検証する回帰テストを追加
- テスト数を 1005 → 1006 に増加。Swift フォーマット厳格 lint、全1006テスト（199スイート）、リリースビルドを実行して成功

2026-08-09 追記（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、既存の未コミット変更を退避・復元してリモート最新と同期
- `depup --install --include-pinned` を実行し、GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の4依存がすべて最新であることを確認
- Terminal.app 2.15 / iTerm2 3.6.11 / Ghostty 1.3.1 / cmux 0.64.22 のローカル AppleScript dictionary を確認。Warp 0.2026.07.01.09.21.01 は `sdef` エラー -192 で辞書がなく、公式の URI Scheme / Launch Configurations と `.command` 方式を維持
- astro-sight で全体の複雑度・未参照シンボル・変更影響を確認。最大複雑度39は特殊キーの網羅的な単純マッピング、次点は11で、挙動変更を伴うリファクタリングは不要と判断
- コードベース全体レビューで、読込失敗後の起動継続と終了時保存が組み合わさる確実なデータ消失経路を修正
  - `SettingsManager`: I/O 読込エラー後にデフォルト設定を既存 `settings.json` へ上書きしないよう保存を拒否し、再読込成功時だけ解除
  - `SelectionHistory`: JSON デコード・I/O 読込エラー後に空履歴を既存ファイルへ上書きしないよう保存を拒否し、再読込成功時だけ解除
- 読込失敗状態、保存拒否、既存ファイル保持、外部復旧後の保存再開を検証する回帰ケースを追加。Swift ソースとテスト内のコメント表記を日本語へ統一
- Swift フォーマット厳格 lint、通常の全1005テスト、性能系を除く Thread Sanitizer 付き986テスト、デバッグ・リリースビルドを実行して成功

2026-08-02 追記（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、リモート最新と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の4件すべて最新）を確認
- Terminal.app 2.15 / iTerm2 3.6.11 / Ghostty 1.3.1 / cmux 0.64.20 のローカル AppleScript dictionary と公式情報、Warp 0.2026.07.01.09.21.01 の `sdef` エラー -192 を再確認し、現行方式の変更が不要と判断
- astro-sight で全体の複雑度・未参照シンボル・変更影響を確認。最大複雑度40は特殊キーの網羅的な単純マッピングで、次点は12のため、挙動変更を伴うリファクタリングは不要と判断
- コードベース全体レビューで、cmux CLI の stderr 用ファイルハンドル取得に失敗すると、一時ファイル削除用 `defer` が未登録のまま終了してファイルが残る問題を修正
  - 一時ファイル削除をハンドル取得前、各ハンドルの close を取得直後に登録し、どの取得段階で失敗しても FD と一時ファイルを確実に解放
  - ファイルハンドル生成を注入可能にして2本目の取得失敗を再現し、一時ファイルが残らないことを検証する異常系テストを追加
- コンパイル時に成立するプロトコル適合性を実行時に検査して常に真となっていたテストと、常に成功する `#expect(true)` をコンパイル時検査へ置き換え、警告を解消
- テスト数を 1004 → 1005 に増加。Swift 6.3.3 / macOS 26.5.2 で全テストとコードカバレッジ計測を実施し、1005件すべて成功。astro-sight と CodeRabbit の差分レビューも指摘なし

2026-08-02 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、既存の未コミット変更を退避・復元してリモート最新と同期
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の4件すべて最新）を確認
- OSV API の `SwiftURL` エコシステムへ解決済み4依存の正確なバージョンを問い合わせ、既知脆弱性0件を確認（ローカルの `osv-scanner` はLinux x86_64バイナリのため実行不能）
- Terminal.app 2.15 / iTerm2 3.6.11 / Ghostty 1.3.1 / cmux 0.64.20 のローカル AppleScript dictionary と公式情報、Warp 0.2026.07.01.09.21.01 の `sdef` エラー -192 を再確認し、現行方式の変更が不要と判断
- astro-sight で全体の複雑度・未参照シンボル・変更影響を確認。最大複雑度40は特殊キーの網羅的な単純マッピングで、次点は12のため、挙動変更を伴うリファクタリングは不要と判断
- コードベース全体レビューで、再現条件を確定できた問題を修正
  - `SelectionHistory`: 上限50件がすべて高スコアの場合、51件目の新規履歴が追加直後に最低スコアとして自己削除され、以後新しい選択を学習できない問題を修正
  - `Settings` / `RegisteredDirectory`: 未知の enum rawValue 1件で設定ファイル全体がデフォルトへ戻り、登録ディレクトリ・カスタムコマンド・除外アプリまで失われる問題を修正
  - `CacheDatabase`: 常にインメモリDBを生成するのに真偽値を受け取っていた初期化APIを `inMemory()` ファクトリへ変更し、`false` でもインメモリになる無効な状態を排除
  - コンパイラが到達不能と判定した nil 合体演算子と、`nonisolated` DBメソッドへの不要な `await` を除去
- テスト数を 1002 → 1004 に増加（高スコア履歴満杯時の新規項目保持、未知enum値を含む設定の部分的フォールバックを追加）
- Swiftフォーマット厳格lint、コメント日本語化監査、デバッグ・リリースビルド、通常および Thread Sanitizer 付きの全テストを実施。CodeRabbit CLI は無料枠の rate limit で開始できなかったため、astro-sight・コンパイラ・テストで補完

2026-07-29 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、リモート最新と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の4件すべて最新）を確認
- Terminal.app 2.15 / iTerm2 3.6.11 / Ghostty 1.3.1 / cmux 0.64.20 のローカル AppleScript dictionary と公式情報、Warp 0.2026.07.01.09.21.01 の `sdef` エラー -192 を再確認し、現行方式の変更が不要と判断
- astro-sight で複雑度・未参照シンボル・変更影響を確認し、単純な網羅的マッピング以外にリファクタリング対象がないことを確認
- Thread Sanitizer で確実に再現した問題を修正
  - `CalculatorEngine` の括弧深度上限256では計測用コードを含む実行時に深さ219でスタック保護領域へ到達したため、上限を128へ変更
  - `MockLaunchService` の呼び出し記録を `Mutex` で保護し、並行読み書きのデータ競合を解消
  - 非同期処理を固定時間待つテストを完了条件待ちへ変更し、低速実行時の偽陰性を解消
- モックの並行読み書き回帰テストを追加し、テスト数を1001件から1002件へ更新
- Swiftソースとテストコード内のコメントが日本語であることを確認

2026-07-27 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、リモート最新と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査し、実装方針の変更が不要であることを確認
  - Terminal.app 2.15: ローカル辞書で `do script` を確認
  - iTerm2 3.6.11: 公式ドキュメントとローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.1: 公式辞書とローカル辞書で `new window` / `input text` / `send key` を確認し、現行の AppleScript 優先 + `.command` フォールバックを維持
  - cmux 0.64.20: 公式辞書とローカル辞書で `new window` / `input text` を確認。`send key` はないため、現行の AppleScript 優先 + CLI フォールバックを維持
  - Warp 0.2026.07.01.09.21.01: `sdef` がエラー -192 で辞書を取得できず、公式の URI Scheme / Launch Configurations と `.command` 方式を維持
- astro-sight で全体の複雑度と未参照シンボルを確認。最大値は網羅的なキー記号対応表の40で分岐の独立した単純マッピング、その他の主要処理は12以下、未参照シンボルはないためリファクタリング不要と判断
- コードベース全体レビューで、設定保存失敗後にメモリ上だけ変更済みとなる確実な不整合を修正
  - `SettingsManager.updateSettings` に設定更新と保存を集約し、保存エラー時は変更前の設定を復元
  - `SettingsViewModel` の設定変更・ディレクトリ・コマンド・除外アプリ操作を共通更新経路へ統一し、保存失敗時は変更通知を抑止
- 保存失敗時の値・配列・通知を検証する回帰テストを3件追加し、テスト数を998件から1001件へ更新
- Swiftソースとテストコード内のコメントが日本語であることを確認

2026-07-16 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、リモート差分がないことを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査し、実装方針の変更が不要であることを確認
  - Terminal.app 2.15: ローカル辞書で `do script` を確認
  - iTerm2 3.6.11: ローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.1: ローカル辞書で `new window` / `input text` / `send key` を確認し、現行の AppleScript 優先 + `.command` フォールバックを維持
  - cmux 0.64.19: ローカル辞書で `new window` / `input text` を確認。`send key` はないため、現行の AppleScript 優先 + CLI フォールバックを維持
  - Warp 0.2026.07.01.09.21.01: `sdef` がエラー -192 で辞書を取得できず、公式の URI Scheme / Launch Configurations と `.command` 方式を維持
- astro-sight で複雑度を確認し、最大9、複雑度10以上はゼロであるためリファクタリング不要と判断
- コードベース全体レビューで、負の公開選択インデックスを上限だけで検証して配列参照する確実なクラッシュ経路を2件修正
  - LauncherViewModel: `selectedIndex = -1` で `confirmSelection()` を呼ぶとクラッシュする問題を、配列の `indices` 検証で修正
  - TerminalPickerState: `highlightedIndex = -1` で `confirmSelection()` を呼ぶとクラッシュする問題を、配列の `indices` 検証で修正
- 負の選択インデックスを未選択として扱う境界値テストを2件追加し、テスト数を996件から998件へ更新
- Swiftソースとテストコード内の英語コメントを日本語へ統一

2026-07-06 追記（AppleScript 再確認）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新（`e7b174c`）と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の 4 件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app 2.15: ローカル辞書で `do script` を確認
  - iTerm2 3.6.11: 公式ドキュメントとローカル辞書で `create window with default profile` / `write text` を確認。AppleScript はメンテナンスモードだが現行 API として利用可能
  - Ghostty 1.3.1: 公式ドキュメントとローカル辞書で `new window` / `input text` / `send key` を確認。現行実装は cmux と同じく改行込みの `input text` で実行確定
  - cmux 0.64.17: ローカル辞書で `new window` / `input text` を確認。`send key` は辞書にないため、現行の AppleScript 優先 + CLI フォールバックを維持
  - Warp 0.2026.06.24.09.19.03: 公式ドキュメントは URI Scheme / Launch Configurations / Tab Configs を自動化手段として案内し、ローカルでも `sdef` がエラー -192 で辞書を取得できないため `.command` 方式を維持
- リファクタリング要否を astro-sight で確認。`AppCoordinator.loadCacheDataIntoViewModel` の複雑度 9 が最大だが、今回の確実な修正に不要な大規模リファクタリングは見送り
- コードベース全体レビューを astro-sight（`review` / `dead-code` / `calls`）とビルドログ確認で実施。実装挙動を変える確実なバグは検出されず
- テスト数を 992 → 993 に増加
  - LaunchService: ターミナルごとの AppleScript コマンド投入 API が調査結果どおりであることを行列テストで検証
- ドキュメント更新: README.md の Warp 確認結果、README.ja.md のメンテナンス履歴、AGENTS.md のテスト数と補足を更新

2026-07-06 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新（`e69972b`）と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の 4 件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: Apple Support とローカル辞書で `do script` を確認
  - iTerm2: 公式ドキュメントで `create window with default profile` / `write text` を確認。AppleScript はメンテナンスモードだが現行 API として利用可能
  - Ghostty: 公式ドキュメントで AppleScript は 1.3.0 導入済み、ローカル Ghostty 1.3.1 で `new window` / `input text` / `send key` を確認。現行実装は cmux と同じく改行込みの `input text` で実行確定
  - cmux 0.64.17: ローカル辞書で `new window` / `input text` を確認。公式の主経路は CLI / Socket API だが、現行の AppleScript 優先 + CLI フォールバックを維持
  - Warp: 公式ドキュメントは URI Scheme / Launch Configurations / Tab Configs を自動化手段として案内し、ローカル `Warp.app` でもコマンド実行向け AppleScript 辞書を確認できないため `.command` 方式を維持
- リファクタリング要否を astro-sight で確認（未参照公開シンボルなし、最大複雑度は既存の `AppCoordinator.loadCacheDataIntoViewModel`（9）で、今回の確実な修正に不要な大規模リファクタリングは見送り）
- コードベース全体レビューを astro-sight（`review` / `dead-code` / `refs` / `calls`）と既知クラッシュAPIの横断確認で実施。CodeRabbit CLI は free 枠の rate limit で利用できなかったため、手元の解析とテストで確認し、確実なバグ 1 件を修正:
  - SettingsView / SettingsViewModel: 設定画面の「ログイン時に開く」Toggle が Binding getter 経由で `SMAppService.mainApp.status` を View body 再評価中に同期取得していたため、ad-hoc 署名や未承認状態で ServiceManagement の内部 I/O がメインスレッドを塞ぎ、設定画面表示時にハングし得る問題を修正。`LaunchAtLoginManaging` を追加し、状態取得と register/unregister を `Task.detached` 経由の非同期処理に逃がし、View はキャッシュ済み状態だけを読むよう変更
- テスト数を 989 → 992 に増加
  - SettingsViewModel: ログイン項目状態の非同期読み込み、更新成功時のキャッシュ反映、更新失敗時のロールバックを検証する回帰テストを 3 件追加
- ドキュメント更新: AGENTS.md の SettingsView / SettingsViewModel 説明とテスト数、README.md のログイン時起動説明とターミナル自動化方式、README.ja.md のメンテナンス履歴を更新

2026-07-02 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新（`9b4ee3c`）と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の 4 件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 / Ghostty 1.3.1 / cmux 0.64.17: AppleScript 経由の `do script` / `input text` を維持
  - Ghostty: 公式ドキュメントで AppleScript は 1.3.0 導入・現行 1.3.1 であること、`focused terminal of selected tab of window` への `input text` が現行 API であることを再確認
  - Warp: 2026-07 時点でもネイティブ AppleScript 辞書は未提供。ローカルの Warp 0.2026.06.24 は `.sdef` / `NSAppleScriptEnabled` / `OSAScriptingDefinition` を持たず `sdef /Applications/Warp.app` も失敗し、GitHub の要望 Issue #3364 も OPEN のまま。公式は URI Scheme / Tab Configs / Launch Configurations を自動化手段として案内しているため `.command` 方式を維持（Web ドキュメント調査と別組織 AI モデルによるローカルバンドル検査でクロスチェック）
- リファクタリング要否を astro-sight で確認（cx≥8 の関数は `AppCoordinator.loadCacheDataIntoViewModel`（9）と `SearchService.search`（8）の 2 件のみ、cx≥10 はゼロ。いずれも直線的で責務分割済みのため大規模リファクタリングは見送り）
- コードベース全体レビューを astro-sight（`review` / `symbols` / `refs` / `calls`）と各コアロジックの精読で実施。`astro-sight review --dir . --git` は missing cochange / API 変更 / dead symbols なし。確実なバグ 1 件を修正:
  - CalculatorEngine: 再帰下降パーサーの括弧処理に深さ上限が無く、演算子を含む極端に深いネスト入力（例: 検索欄への `(((…1+1` の大量貼り付け。演算子を含むため `checkForCalculatorExpression` 経由で `evaluate` が呼ばれる）で `parseFactor`→`parseExpression` の再帰がスタックを溢れさせ、アプリ全体が SIGSEGV でクラッシュする問題を修正。`+`/`*`/単項マイナスは既にループ化済みだったが括弧だけ未対応だった。標準ツールチェーンのビルドで深さ 50000 の入力が exit 139（SIGSEGV）でクラッシュすること・深さ上限追加後は `nil` を返してクラッシュしないことを実測確認したうえで、`maxParenDepth = 256` を超えたら無効な式として `nil` を返すよう変更（正当な計算式のネストには影響しない）
- テスト数を 986 → 989 に増加
  - CalculatorEngine: 深くネストした開き括弧・開閉バランス括弧（各 10 万段）でクラッシュせず `nil` を返すこと、上限内（50 段）のネストは通常どおり評価されることの回帰テストを 3 件追加
- ドキュメント更新: AGENTS.md の CalculatorEngine 説明（括弧の深さ上限）とテスト数（989）を更新
- `swift build`（デバッグ）と `swift test --no-parallel`（989 テスト）、`make build`（`-Xswiftc -Onone`）の通過を確認

2026-06-29 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新であることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の 4 件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: ローカル辞書で `do script` を確認
  - iTerm2: ローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.1: ローカル辞書で `new window` / `input text` / `send key` を確認。現行実装は cmux と同じく改行込みの `input text` で実行確定
  - cmux 0.64.17: ローカル辞書で `new window` / `input text` を確認。`send key` は辞書にないため、改行込みの `input text` 方式を維持
  - Warp: `sdef /Applications/Warp.app` がエラー -192 で AppleScript 辞書を取得できず、公式は URI Scheme / Launch Configurations を自動化手段として案内しているため `.command` 方式を維持
- リファクタリング要否を astro-sight で確認（最大循環的複雑度 9 = `AppCoordinator.loadCacheDataIntoViewModel`、cx≥10 はゼロのため大規模リファクタリングは見送り）
- コードベース全体レビューを実施。`astro-sight review --dir . --git` は missing cochange / API 変更 / dead symbols なし。CodeRabbit CLI は free 枠の rate limit で利用できなかったため、手元の解析とテストで確認し、確実なバグ 1 件を修正:
  - LaunchService: `Process` の stdout/stderr 破棄に `FileHandle.nullDevice` を渡すと、macOS 26.5.1 / Swift 6.3.3 環境で短命の CLI プロセス終了検出が進まず `runCmuxPing` が正常終了スクリプトを false negative にする問題を修正。各プロセス専用に書き込み用 `/dev/null` ハンドルを開き、終了後に閉じるよう変更
  - LaunchService: `cmuxPingTimeout` を 1 秒から 5 秒へ拡張し、SwiftPM テスト環境で短命プロセスの終了検出が 1 秒を超えるケースでも正常終了を成功扱いできるようにした
- テスト数を 985 → 986 に増加
  - LaunchService: cmux CLI ping が stdout/stderr を出しても破棄して `true` を返す回帰テストを追加
- `swift-format lint --recursive Sources Tests`、`make test`、`make build` の通過を確認

2026-06-26 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、リベース対象のリモート差分がない（ローカル `main` が先行）ことを確認。push は git-sc フックに委譲
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の 4 件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 / Ghostty 1.3.1 / cmux 0.64.17: AppleScript 経由の `do script` / `input text` を維持
  - Warp: 2026-06 時点でもネイティブ AppleScript 辞書は未提供。`sdef /Applications/Warp.app`（Warp 0.2026.06.10）は失敗し、公式は URI Scheme / Launch Configuration / Tab Config を自動化手段として案内。`.command` 方式を維持（公開ドキュメント調査と別組織 AI モデルのクロスチェックで再確認）
- リファクタリング要否を astro-sight で確認（最大循環的複雑度 9 = `AppCoordinator.loadCacheDataIntoViewModel`、cx≥10 はゼロ、ファイル構成も責務分割済みのため大規模リファクタリングは見送り）
- コードベース全体レビューを security / correctness / error-handling・performance の 3 エージェントで並列実施し、各エージェントを別組織 AI モデルでクロスチェック。確実な正確性・セキュリティ・クラッシュ・リークのバグは検出されず、パフォーマンス改善 1 件を適用:
  - AppScanner: `scanApplications` がアプリ 1 件ごとに `Info.plist` を `plistNames`（名前抽出）と `iconFilePath`（アイコン解決）で別々に読み込み・パースし、除外設定時はさらに `isExcluded` でも読み込んでいたため、数百アプリの走査で同一ファイルに対し 2〜3N 回の重複ディスク I/O とパースが発生していた。スキャンループ内で `loadInfoPlist` により 1 回だけ読み込み・パースし、3 経路で共有するよう変更（public な `plistNames` / `iconFilePath` / `extractAppInfo` は読み込み済み plist を受け取る private 版へ委譲し、既存 API と全挙動を維持）
  - レビューで挙がった uncertain（`runCmuxPing` の協調スレッド上 `Thread.sleep`、`CacheDatabase.loadApps/loadDirectories` の actor 隔離同期 read 等）は「確実なバグではない」ため、方針どおり指摘のみで未修整
- テスト数 985（`swift test --no-parallel` 実測）。AppScanner の共有 `Info.plist` 読み込みで名前とアイコンの両方が解決されることの回帰テストを 1 件追加
- ドキュメント更新: AGENTS.md の AppScanner 説明・テスト数（985）と、LaunchService のコードコメント（cmux 0.64.16 → 0.64.17）を実態に合わせて更新

2026-06-25 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新（`ddcc14e`）と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（4 件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 / Ghostty / cmux: AppleScript 経由の `do script` / `input text` で実装維持
  - Ghostty 1.3.1: 公式ドキュメントとローカル辞書で `new window` / `input text` / `send key` を確認。現行実装は cmux と同じく改行込みの `input text` で実行確定
  - cmux 0.64.17: ローカル辞書で `new window` / `input text` を確認。`send key` は辞書にないため、改行込みの `input text` 方式を維持
  - Warp 0.2026.06.10.09.27.01: 公式ドキュメントは URI Scheme / Launch Configuration / Tab Config を自動化手段として案内し、ローカルの `Warp.app` は `sdef` がエラー -192 で AppleScript 辞書を取得できないため `.command` 方式を維持
- リファクタリング要否を astro-sight で確認（全体 `dead-code` は未参照公開シンボルゼロ、最大循環的複雑度 9 の既存構造は責務分割済みのため大規模リファクタリングは見送り）
- コードベース全体レビューを実施し、確実なバグ 1 件を修正:
  - LaunchService: `ensureCmuxRunning()` は 10 秒タイムアウトを持つ一方、内側の `runCmuxPing()` が `waitUntilExit()` で無期限待機していたため、`cmux ping` がハングするとタイムアウトが効かずアプリ側のコマンド実行も戻らない問題を修正。`runCmuxPing(timeout:)` を追加し、ping プロセスが応答しない場合は 1 秒で terminate して `false` を返すようにした
- テスト数を 975 → 976 に増加
  - LaunchService: cmux CLI ping が応答しない場合にタイムアウトして `false` を返す回帰テストを追加

2026-06-24 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新（`ea22218`）と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（4 件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 / Ghostty / cmux: AppleScript 経由の `do script` / `input text` で実装維持
  - Warp（2026 年時点）: AppleScript 辞書は未提供のまま。公式は URL Scheme / Launch Configuration を自動化手段として案内しており `.command` 方式を維持
- リファクタリング要否を astro-sight で確認（全体構造は責務分割済みで、最大複雑度の関数も既存のレビュー済み箇所のため大規模リファクタリングは見送り）
- コードベース全体レビューを root-cause-analyst エージェントで実施。報告された 7 件のうち、確実なバグと断定できる 3 件を修正:
  - CacheDatabase / CacheBootstrap: `saveApps` と `saveDirectories` を別 `dbQueue.write` で順に呼んでいたため、ディスク I/O 失敗などで片方だけ成功した瞬間に「新世代の apps + 旧世代の directories」という整合性のないキャッシュが残り得た問題を、`saveAppsAndDirectories(apps:directories:)` を CacheDatabaseProtocol に追加し 1 つの SQLite トランザクションで両テーブルを置換するよう修正。CacheBootstrap.runScan は新 API を使う
  - CacheBootstrap: `runScan` の `defer { isScanning = false; lastScanDate = Date() }` でスキャン失敗時にも `lastScanDate` を更新していたため、メニュー表示で「直前に成功した」かのように振る舞っていた問題を、保存成功後にのみ `lastScanDate` を更新するよう修正
  - UpdateChecker: GitHub Releases API のレスポンスを HTTP ステータス無検査で `JSONDecoder` に渡していたため、レート制限超過の HTTP 403 + 辞書本文が「不正な JSON」として失敗していた問題を、200 番台以外を `HTTPURLResponse.statusCode` で早期に検出してステータスコードを含む warning ログを残すよう修正
- テスト数を 968 → 975 に増加
  - CacheDatabase: `saveAppsAndDirectories` が両テーブルを 1 トランザクションで置換すること、空配列でもエラーにならないことを検証
  - CacheBootstrap: `saveApps` / `saveDirectories` 失敗時に `lastScanDate` が更新されないことを検証する回帰テスト 2 件を追加
  - UpdateChecker: HTTP 403 / HTTP 500 が返った場合に `nil` が返ること、HTTP エラー時もキャッシュ値にフォールバックすることを検証する回帰テスト 3 件を追加

2026-06-23 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新（`749b24e`）と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（4 件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: ローカル辞書で `do script` を確認
  - iTerm2 3.6.11: 公式ドキュメントとローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.1: 公式ドキュメントとローカル辞書で `new window` / `input text` / `send key` を確認。現行実装は cmux と同じく改行込みの `input text` で実行を確定する方式を維持
  - cmux 0.64.16: ローカル辞書で `new window` / `input text` を確認。`send key` は辞書にないため、改行込みの `input text` で実行を確定する方式を維持。公式 CLI ドキュメントでは `new-workspace --cwd --command` も自動化経路として案内されているが、現行コードは AppleScript 優先、失敗時とディレクトリオープンは CLI / Socket API のまま維持
  - Warp 0.2026.06.10.09.27.01: 公式ドキュメントは URI Scheme / Launch Configuration を自動化手段として案内し、ローカルの `Warp.app` は `sdef` がエラー -192 で AppleScript 辞書を取得できないため `.command` 方式を維持
- リファクタリング要否を astro-sight で確認（`dead-code` で未参照公開シンボルゼロ、最大循環的複雑度 9 は既存の `AppCoordinator.loadCacheDataIntoViewModel` で責務分割済みのため大規模リファクタリングは見送り）
- コードベース全体レビューを実施。確実な実装バグは検出されず、AppleScript 対応状況とフォールバック安全性の回帰テスト・ドキュメントを更新
- テスト数を 966 → 968 に増加
  - LaunchService: Ghostty が `send key` に依存せず、改行込みの `input text` でコマンド実行を確定することを検証
  - LaunchService: Warp の `.command` フォールバックが `cd -- ... || exit 1` を含み、作業ディレクトリ消失時に別 cwd で危険なコマンドを実行しないことを検証

2026-06-21 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新（`4a3315f`、v26.6.0 リリース反映）と同期済みであることを確認
- `depup --install --include-pinned` を実行し、GRDB.swift を 7.11.0 → 7.11.1（パッチ）へ更新。残り 3 件（KeyboardShortcuts / Fuse-Swift / EmojiKit）は最新。`make build` と全テスト通過を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 / Ghostty 1.3.1 / cmux 0.64.16: AppleScript 経由のコマンド実行を維持
  - Warp: 2026 年時点でも AppleScript 辞書は未提供。GitHub Issue #3364 は依然 Open で、公式は URL Scheme / Launch Configuration / Warp API を自動化手段として案内。Warp Bridge（VS Code 拡張）も MCP 経由で、AppleScript 辞書とは別系統。`.command` 方式を維持
- リファクタリング要否を astro-sight で確認（最大循環的複雑度 9 = `AppCoordinator.loadCacheDataIntoViewModel`、責務分割済みのため大規模リファクタリングは見送り）
- コードベース全体レビューを 4 並列のレビューエージェント（正確性 / セキュリティ / エラー & リソース管理 / パフォーマンス）で実施。報告された指摘を実コードで実証検証のうえ、誤検出（`AppCoordinator.start` 側で `if !didScan { loadCacheDataIntoViewModel() }` フォールバック済みの「runScan 失敗時の通知漏れ」、現状の呼び出し経路では起き得ない `IMEController.DispatchQueue.main.sync` デッドロック、メモリ逼迫時の `fatalError`、Carbon EventHandler の防御的二重解放等）を除外し、確実な性能ロス 2 件と握りつぶし 2 件を修正:
  - SearchService: `fuseScore` で `text.lowercased()` を呼んでから Fuse へ渡していたが、Fuse は `isCaseSensitive=false`（デフォルト）で内部でも `text.lowercased()` を呼ぶため lowercased が二重に走り、毎キー入力で R 件 × 2 種類（name / originalName）のホットパス上に無駄な String アロケーションが発生していた問題を、外側の lowercased を削除して解消
  - SearchService: `applyHistoryBoost` が結果 R 件 × 履歴 H 件の二重ループで `first(where:)` 述語内に `SearchQueryNormalizer.normalize($0.keyword)` を毎回呼んでいたため、最悪 R × 2 × H 回の正規化（500 件超）がキー 1 打ごとに走っていた問題を、入口で履歴を 1 回だけ正規化済みのタプル配列に変換してキャッシュするよう修正。挙動は変えず O(H) 回の正規化に圧縮
  - SettingsManager: `load()` で JSON 破損検出時のバックアップ作成（`try? fm.removeItem` / `try? fm.copyItem`）が失敗してもログ無しで黙殺していたため、ディスク満杯やパーミッションエラーで `settings.json.backup` が作れないケースを `do { ... } catch { logger.warning(...) }` でログに残すよう変更（既存テスト `loadFromCorruptedFileOverwritesExistingBackup` の挙動は維持）
  - UpdateChecker: `updateCache()` の `try? settingsManager.save()` で保存エラーを完全に黙殺していたため、`dismissedVersion` が永続化できずアップデートバナーが毎回再表示される原因がログに残らなかった問題を `do { ... } catch { logger.warning(...) }` へ修正
- テスト数を 955 → 957 に増加
  - PerformanceTests: 履歴 50 件 + アプリ 500 件の検索が許容時間内（3 秒未満）に収まることを検証するリグレッションテストを追加。`applyHistoryBoost` の事前正規化キャッシュが破綻すると失敗する想定
  - SearchServiceTests: 同一パスに対し `keyword="safari"`（完全一致候補）と `keyword="saf"`（前方一致候補）の両方の履歴がある場合、完全一致のブースト（スコア -1.0 以下）が選ばれることを検証する回帰テストを追加

2026-06-18 更新内容（定期メンテナンス、追加レビュー）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新（`fd63f54`）と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（4 件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 / Ghostty 1.3.1 / cmux 0.64.16: 現行コードのまま AppleScript を維持。Ghostty 1.4 は AppleScript API のブレーキング・チェンジが予告されているが、現時点（2026-06-18）で未リリースのため対応不要
  - Warp: GitHub Issue #3364 は依然 Open。AppleScript 辞書は未提供のため `.command` 方式を維持
- リファクタリング要否を astro-sight で確認（最大循環的複雑度 9 = `AppCoordinator.loadCacheDataIntoViewModel`、責務分割済みのため大規模リファクタリングは見送り）
- コードベース全体レビューを root-cause-analyst エージェントで実施。報告された指摘を実コードで実証検証のうえ、不確実な指摘を除外して確実なバグ 3 件を修正:
  - CacheBootstrap: `runScan` で `saveApps` / `saveDirectories` の失敗を `catch` で握りつぶし、その後の `onScanCompleted` 通知と `return true` まで継続していた。DB 保存に失敗してもスキャン結果は「成功」として扱われ、ViewModel が古いキャッシュをロードしつつ設定画面の `allApps` には新スキャン結果が入る整合性のない状態が発生し得たため、保存失敗時は `return false` で完了通知を抑止するよう修正
  - IconCacheManager: `cacheIcon` が同名キャッシュ PNG の存在チェックだけで早期 return していたため、アプリ更新で `.icns` の中身が変わってもキャッシュが無効化されず古いアイコンを表示し続けていた問題を、ソース mtime とキャッシュ mtime を比較してソースが新しければ再生成するロジックへ修正。ソース mtime が取得できない場合（テスト用の存在しないパス等）は既存キャッシュをそのまま使い、無用な再生成は行わない
  - SearchService: 空クエリ時の `recentHistoryResults` で集約後の sort が `score → lastUsed → name` の 3 段までで tie-break しており、同名で別パス（例: `/Applications/Slack.app` と `~/Applications/Slack.app`）かつ同 count・同 lastUsed の場合に Dictionary 反復順に依存して非決定的な順序になり得た問題を、最終 tie-break として `path` を追加して決定的な順序を保証するよう修正
- テスト数を 950 → 955 に増加
  - IconCacheManager: ソース .icns がキャッシュより新しい場合の再生成検証と、ソース mtime 取得不能時の既存キャッシュ保持の回帰テストを追加
  - CacheBootstrap: `saveApps` 失敗時に `onScanCompleted` が呼ばれず `false` を返すこと、`saveDirectories` 失敗時も同様であることの回帰テストを追加
  - SearchService: 同名・同 count・同 lastUsed の別パス 2 件で path 順に決定的に並び、複数回呼び出しても順序が変動しないことを検証する回帰テストを追加

2026-06-18 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新と同期済みであることを確認
- `depup --install --include-pinned` を実行し、KeyboardShortcuts を 3.0.0 → 3.0.1（パッチ）へ更新。残り 3 件（GRDB.swift / Fuse-Swift / EmojiKit）は最新。`make build` と全テスト通過を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2: 公式辞書で `do script` / `create window` を確認
  - Ghostty 1.3.0（2026-03-09 リリース）: 公式 AppleScript ドキュメントが拡張され `new terminal command "..." directory "..."` のような新 API が利用可能になったが、現行の `new window` + `input text` 方式は引き続き有効のため変更なし
  - cmux 0.64.16: 現行コードのまま AppleScript 優先、CLI / Socket フォールバック
  - Warp: GitHub Issue #3364 は Open のまま、AppleScript dictionary は依然非対応。`.command` 方式を維持
- リファクタリング要否を astro-sight で確認（最大循環的複雑度 9 = `AppCoordinator.loadCacheDataIntoViewModel`、責務分割済みのため大規模リファクタリングは見送り）
- コードベース全体レビューを 4 並列のレビューエージェント（LaunchService / AppCoordinator・GlobalShortcutManager・CacheBootstrap・MenuBarActions / Data 層 / Services・UI 層）で実施。報告された指摘を実コードで実証検証のうえ、誤検出（actor の async プロトコル準拠、AppleScript エスケープ順序、TOCTOU 等）を除外して確実なバグ 1 件を修正:
  - LaunchService: `executeAppleScript` で `stderrPipe.fileHandleForReading` を `defer` で close せず、`waitUntilExit` 後に明示的に閉じていなかったため、頻繁な AppleScript 実行で FD リークが発生し得る問題を修正。既存の cmux CLI 経路と同じ `defer { try? stderrHandle.close() }` パターンへ統一
- テスト数 950 件は維持（外部から観察される振る舞いに変更なしのため新規テスト追加なし）

2026-06-16 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: Apple Support とローカル辞書で `do script` を確認
  - iTerm2 3.6.11: 公式ドキュメントとローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.1: 公式 AppleScript ドキュメントとローカル辞書で `new window` / `input text` を確認
  - cmux 0.64.16: ローカル辞書で `new window` / `input text` を確認。`send key` は辞書にないため、改行込みの `input text` で実行確定する方式を維持
  - Warp 0.2026.06.10.09.27.01: 公式ドキュメントは URI Scheme を自動化手段として案内し、ローカルの Warp.app は AppleScript 辞書を取得できないため `.command` 方式を維持
- リファクタリング要否を astro-sight で確認（`dead-code` で未参照公開シンボルゼロ、`LaunchService` は複雑度が高いが責務分割済みのため大規模リファクタリングは見送り）
- コードベース全体レビューを実施。確実な実装バグは検出されず、現行実装とずれていた README のパネル位置説明を修正
- Swift 6.3.2 の release optimizer が KeyboardShortcuts 3.0.0 のビルド中に `swift-frontend` signal 11 でクラッシュすることを確認し、`make build` の release 出力生成時だけ `-Xswiftc -Onone` を付与して回避
- テスト数を 949 → 950 に増加
  - LaunchService: cmux の AppleScript が `send key` に依存せず、改行込みの `input text` でコマンド実行を確定することを検証

2026-06-15 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` がリモート最新と同期済みであることを確認
- `depup --install --include-pinned` を実行し、KeyboardShortcuts を 2.4.0 → 3.0.0（メジャー）へ更新。破壊的変更（`Name` の `default:` パラメータ → `initial:`、`defaultShortcut` → `initialShortcut`）に追従。残り 3 件（GRDB.swift / Fuse-Swift / EmojiKit）は最新。`make build` と全テスト通過を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 / Ghostty / cmux: AppleScript 経由のコマンド実行を維持
  - Warp: GitHub Issue #1228（AppleScript 要望）は General Scriptability の discussion への重複として Close、#3364 は Open のままで `do script` 相当は未提供。Web 調査でも AppleScript 辞書なしを再確認し `.command` 方式を維持
- リファクタリング要否を astro-sight で確認（`dead-code` で未参照シンボルゼロ、責務は分割済みのため大規模リファクタリングは不要）
- コードベース全体レビューを実施。codex が利用不可だったため agy（Gemini 3.1 Pro）でセカンドオピニオンを取得し、全指摘を実証検証のうえ確実なバグ 2 件を修正:
  - LaunchService: 作業ディレクトリがハイフン始まり（例: `-weird`）のとき `cd '-weird'` が bash で `-w` をオプション扱いして失敗する問題を、AppleScript / `.command` / cmux CLI の全経路で `cd --` を付与して修正
  - LaunchService: `executeCmuxCLI` で 2 つ目の `FileHandle` 生成が失敗すると 1 つ目のハンドルの `defer` が未登録となり FD・一時ファイルがリークする問題を、各ハンドル取得直後に `defer` を登録するよう修正
- テスト数を 947 → 949 に増加
  - LaunchService: ハイフン始まりの作業ディレクトリで `cd --` が付与されることを検証する回帰テストを `.command` / AppleScript 経路に 1 件ずつ追加（既存の `cd '...'` 期待値 17 箇所は `cd -- '...'` へ更新）

2026-06-12 更新内容（定期メンテナンス）:

- `git fetch origin` を実行し、`main` がリモート最新（`56520f4`）と同期済みであることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（GRDB.swift / KeyboardShortcuts / Fuse-Swift / EmojiKit の 4 件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 / Ghostty 1.3.x / cmux 0.64.14: AppleScript 経由のコマンド実行を維持。cmux は `sdef` に `send key` が無く `input text` への改行埋め込みが唯一の確定手段であることを再確認し、コード内コメントの版数を 0.64.10 → 0.64.14 に更新
  - Warp: 2026-04-28 にオープンソース化されたがソースに AppleScript 辞書（`.sdef`）は存在せず、GitHub Issue #3364 も Open のまま。`do script` 相当は提供されないため `.command` 方式を維持
- リファクタリング要否を astro-sight で確認（最大循環的複雑度 8、関数は適切に分割済み）。唯一の候補だったピッカーパネル（Editor / Terminal / Emoji）の基盤共通化は、EmojiPickerPanel の styleMask・collectionBehavior・表示処理が他 2 つと大きく異なり共通化がリークするため、過剰リファクタリング回避の観点から見送り
- コードベース全体レビューを 3 並列のレビューエージェント（ターミナル調査・リファクタ分析・バグ検出）で実施。codex(gpt-5.5) のセカンドオピニオンを併用し、確実なバグ 1 件を修正:
  - AppCoordinator / SelectionHistory: `executeResult` が結果種別の判定前に無条件で選択履歴を記録していたため、path が空の Emoji / カラーピッカー（および履歴に復元できない Web 検索 URL）まで記録され、`purgeInvalidPaths` が空パスを永久保持する旧仕様（カスタムコマンドが空パスだった頃の名残）と相まって、`emoji <keyword>` のように keyword が毎回変わるたび空パス履歴が際限なく蓄積し、最大 50 件の履歴枠を圧迫して正規のアプリ / ディレクトリ履歴を押し出していた問題を修正。`executeResult` を網羅的 `switch` にして履歴復元可能な app / directory / command のみ記録するよう変更し、`purgeInvalidPaths` を allowlist 方式（`validPaths` に無いエントリと空パス・URL を削除）へ変更して既存の汚染も掃除
- テスト数を 944 → 947 に増加
  - AppCoordinator: Emoji 結果の実行で選択履歴に記録しないことを検証する回帰テストを 1 件追加
  - SelectionHistory: Web 検索 URL のような validPaths 外のパスが purge で削除されることを検証するテストを 1 件追加（既存の「空パス保持」テスト 2 件は「空パス削除」へ期待値を変更）
  - SearchService: 空パス・Web 検索 URL の履歴が「最近使った項目」に出ないことを検証するテストを 1 件追加

2026-06-09 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` が最新であることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（4件すべて最新）を確認。`make build` と `make test` の通過も確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 3.6.10 / Ghostty 1.3.1 / cmux 0.64.14: AppleScript 経由のコマンド実行を維持
  - Warp 0.2026.06.03.09.49.01: 公式ドキュメントは URI Scheme / Launch Configurations を自動化手段として案内。ローカルの Warp.app は `sdef` がエラー -192 で AppleScript 辞書を取得できないため `.command` 方式を維持
- リファクタリング要否を astro-sight で確認（最大循環的複雑度 8）。`LaunchService.swift` の Swift 6 構文が astro-sight で解析不能になっていたため、cmux CLI の stdout/stderr 回収から `nonisolated(unsafe)` を除去
- コードベース全体レビューを実施。`astro-sight review --dir . --git` は missing cochange / API 変更 / dead symbols なし。CodeRabbit CLI は rate limit で利用不可だったため、手元の解析とテストで確認
- LaunchService: cmux CLI の stdout/stderr を一時ファイルに分離して回収し、共有可変状態とパイプ容量依存をなくすよう修正
- テスト数を 942 → 944 に増加
  - LaunchService: cmux CLI の stderr が 64KB を超えても stdout を返すことを検証
  - LaunchService: cmux CLI 異常終了時に stderr の内容を `scriptExecutionFailed` に含めることを検証

2026-06-03 更新内容（定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` が最新であることを確認
- `depup --install --include-pinned` を実行し、GRDB.swift を 7.10.0 → 7.11.0（マイナー）へ更新。残り 3 件は最新。ビルドと全テスト通過を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 / Ghostty 1.3.1 / cmux 0.64.10: AppleScript 経由のコマンド実行を維持
  - Warp 0.2026.05.20.09.21.03: GitHub Issue #3364 が Open のままで AppleScript 非対応。Tavily 検索・実機検証（`sdef` がエラー -10827、Info.plist に `NSAppleScriptEnabled` / `OSAScriptingDefinition` キーなし、`do script` / `input text` が構文エラー）で再確認し、`.command` 方式を維持
- リファクタリング要否を astro-sight で確認（最大循環的複雑度 8、関数は適切に分割済みのため大規模リファクタリングは不要）
- コードベース全体レビューを 5 並列のレビューエージェントで実施。報告された確信度=高の 8 件をすべて自己検証し、誤検出・実害なし・パフォーマンス領域の 6 件を除外、codex(gpt-5.5) のセカンドオピニオンを併用して確実なバグ 2 件を修正:
  - EmojiPickerPanel: styleMask に `.closable` が含まれ、タイトルバーの × ボタンで `close()` されると `dismissPanel()`（`orderOut` + `onDismiss`）を経由せず `onDismiss` が呼ばれないため、`WindowManager.isPickerVisible` が `true` のまま固着し以降の `Option` + `Space` でランチャー表示が壊れる問題を修正。EditorPickerPanel / TerminalPickerPanel と同様に `.closable` を除去し、閉じる操作を Escape / 絵文字選択 / `Option` + `Space` に統一
  - SettingsView (DirectoriesSettingsTab) / SettingsManager: ディレクトリ一覧が `ForEach(..., id: \.offset)` + キャプチャした index で更新・削除していたため、行の `@State`（`isEditing` / `editedDirectory`）が削除・並び替え後に別ディレクトリへ引き継がれ、誤った行を更新し得る問題を修正。CommandsSettingsTab と同様に `id: \.path` + `firstIndex(path:)` 再検索へ統一し、`addDirectory` を path 一意（重複時は置換）にして行 identity の重複を防止
- テスト数を 932 → 942 に増加
  - EmojiPickerPanel: styleMask に `.closable` を含まないことを検証する回帰テストを 1 件追加
  - SettingsManager: 同一 path の `addDirectory` が重複追加されず置き換えられることを検証する回帰テストを 1 件追加
  - LauncherViewModel: 特殊アクション（Google / X Web 検索、カラーピッカー、Emoji ピッカー）の挿入、クエリ値の `&` / `=` / `+` パーセントエンコード、空キーワード非挿入、全角プレフィックスの正規化を検証するテストを 8 件追加

2026-05-31 追加更新内容（同日2回目の定期メンテナンス）:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` が最新であることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 3.6.10 / Ghostty 1.3.1 / cmux 0.64.10: AppleScript 経由のコマンド実行を維持
  - Warp 0.2026.05.20.09.21.03: GitHub Issue #3364 が Open のままで AppleScript 非対応。`sdef` がエラー -10827、Info.plist に `NSAppleScriptEnabled` キーがないことをローカル確認し、`.command` 方式を維持
- リファクタリング要否を astro-sight で確認（最大循環的複雑度 8、関数は適切に分割済みのため大規模リファクタリングは不要）
- コードベース全体レビュー実施。codex(gpt-5.5) のセカンドオピニオンで 3 件とも確実なバグと確認し、以下を修正:
  - UpdateChecker: `VersionComparator.parseVersion` が `compactMap` でプレリリース/ビルドメタ付きセグメントを脱落させ、`1.2.0-beta.1` を `[1, 2, 1]`（=1.2.1）と誤認していた問題を修正。コア部分（`-` / `+` より前）のみを `omittingEmptySubsequences: false` で 0 埋めパースするようにした
  - SearchService / AppCoordinator: 選択履歴の keyword を生クエリのまま保存する一方、検索時は正規化済みクエリと比較していたため、大文字・全角・前後空白を含む検索語で履歴ブーストが効かない問題を修正。記録時に `SearchQueryNormalizer.normalize` を適用し、比較側でも正規化して既存履歴を救済
  - AppCoordinator: `showEmojiPicker` が `windowManager.showPicker()` を呼ばず `isPickerVisible` を立てないため、Emoji ピッカー表示中に `Option` + `Space` を押すと `onCloseAllPickers` が機能せず Emoji パネルが残ったままランチャーが二重表示される問題を修正。Editor / Terminal ピッカーと同様に `showPicker()` / `hidePicker()` で状態管理するよう統一
- テスト数を 924 → 932 に増加
  - VersionComparator: プレリリース（`1.2.0-beta.1`）/ ビルドメタ（`1.2.0+build.1`）が次パッチ版と誤認されない回帰テストを 3 件追加
  - SearchService: 大文字（`SAF`）・全角（`ｓａｆ`）の履歴 keyword でも正規化により履歴ブーストが効く回帰テストを 2 件追加
  - AppCoordinator: 生クエリ ` Ｘｃｏｄｅ ` が履歴 keyword `xcode` として正規化保存されること、Emoji 実行で `isPickerVisible` が立ち dismiss で解除される回帰テストを 3 件追加

2026-05-31 時点の更新内容:

- `git fetch origin` と `git pull --rebase origin main` を実行し、`main` が最新であることを確認
- `depup --install --include-pinned` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: ローカル辞書で `do script` を確認
  - iTerm2 3.6.10: ローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.1: 公式 AppleScript ドキュメントとローカル辞書で `new window` / `input text` を確認
  - cmux 0.64.10: ローカル辞書で `new window` / `input text` を確認。`new surface configuration` は辞書にないため、Ghostty 用 API を流用せず入力注入方式を維持
  - Warp 0.2026.05.20.09.21.03: 公式ドキュメントは URI Scheme / Launch Configurations と `.command` スクリプト実行を案内し、ローカルの Warp.app は AppleScript 辞書を取得できないため `.command` 方式を維持
- コードベース全体レビュー実施、実装挙動を変える確実なバグは検出されず
- テスト数を 923 → 924 に増加
  - LaunchService: cmux の AppleScript が Ghostty 専用の `new surface configuration` / `with configuration` に依存せず、cmux 0.64.10 の辞書にある `new window` + `input text` 方式に留まることを検証

2026-05-28 追加更新内容:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: Apple Support とローカル辞書で `do script` を確認
  - iTerm2: 公式ドキュメントとローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty: 公式 AppleScript ドキュメントとローカル辞書で `new window` / `input text` を確認
  - cmux 0.64.10: ローカル辞書で `new window` / `input text` を確認。公式ドキュメントは CLI / Socket API も自動化経路として案内
  - Warp: 公式ドキュメントは URI Scheme / Launch Configurations と `.command` スクリプト実行を案内し、ローカルの Warp.app は AppleScript 辞書を取得できないため `.command` 方式を維持
- コードベース全体レビュー実施、以下の確実なバグを修正:
  - AppCoordinator: `CacheDatabaseProtocol` を注入しているにもかかわらず、キャッシュ読み込み時だけ具象 `CacheDatabase` へキャストしていたため、モックや別実装のキャッシュ済みアプリ/ディレクトリが ViewModel に反映されない問題を修正。プロトコルへ `loadApps` / `loadDirectories` を追加し、保存・読み込みの両方を同じ抽象経由に統一
- テスト数を 922 → 923 に増加
  - AppCoordinator: `CacheDatabaseProtocol` 経由でキャッシュ済みアプリとディレクトリを読み込み、ViewModel へ反映する回帰テストを追加
- CodeRabbit CLI は認証済みだが、対象リポジトリが未インストール扱いの free CLI rate limit により今回の差分レビューは実行不可。`astro-sight review --dir . --git` / `astro-sight impact --dir . --git` は未解決影響なし

2026-05-28 時点の更新内容:

- `depup --install` を実行し、`EmojiKit` を 2.5.0 → 3.0.0 にメジャーバージョンアップ
  - 3.0 はデプロイメントターゲットを iOS 18 / aligned OS バージョンへ引き上げる変更のみで、本プロジェクトの macOS 26 では破壊的変更なし
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 3.6.10 / Ghostty 1.3.1 / cmux 0.64.10: AppleScript 経由のコマンド実行を維持
  - Warp: 2026-05 時点でも AppleScript 非対応（GitHub issue #3364 が未対応）。`.command` 方式を維持
- コードベース全体レビュー実施、以下の改善を行った:
  - DirectoryScanner: 登録ディレクトリ内に `.app` 拡張子の通常ファイルが存在する場合に `AppItem` として登録されてしまい、起動時に `NSWorkspace.open` が失敗する不具合を修正。`AppScanner` と同様に `isDirectory` チェックを追加
  - WindowManager: アプリ切替通知ハンドラを `MainActor.assumeIsolated` から `Task { @MainActor in }` に変更し、`OperationQueue.main` のクロージャから MainActor へ確実にディスパッチするように統一（clickMonitor 側と同じパターンで一貫性を確保）
  - GlobalShortcutManager: Carbon ホットキー C コールバックとショートカット変更通知も同様に `Task { @MainActor in }` に統一
- テスト数を 920 → 922 に増加
  - DirectoryScanner: `.app` 拡張子の通常ファイルが `AppItem` として登録されないことを検証する Mock テストと実ファイルシステムテストを追加

2026-05-25 時点の更新内容:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: Apple Support の案内とローカル辞書で `do script` を確認
  - iTerm2 3.6.10: 公式ドキュメントとローカル辞書で `create window with default profile` / `write` を確認
  - Ghostty 1.3.1: 公式 AppleScript ドキュメントとローカル辞書で `new window` / `input text` を確認
  - cmux 0.64.10: ローカル辞書で `new window` / `input text` を確認。公式ドキュメントは CLI / Socket API も自動化経路として案内
  - Warp 0.2026.05.20.09.21.02: 公式ドキュメントは URI Scheme / Launch Configurations と `.command` スクリプト実行を案内し、ローカルの Warp.app は AppleScript 辞書を取得できないため `.command` 方式を維持
- コードベース全体レビュー実施、実装挙動を変える確実なバグは検出されず
- テスト数を 918 → 920 に増加
  - LaunchService: Ghostty/cmux が `new window` + `input text` の AppleScript API を使うことを横断検証
  - LaunchService: AppleScript 非対応の Warp でも `.command` フォールバック用スクリプトが作業ディレクトリとコマンドを保持することを検証

2026-05-22 時点の更新内容:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 3.6.10 / Ghostty 1.3.1 / cmux 0.64.7: AppleScript 経由のコマンド実行を維持（公式ドキュメントとローカル辞書を再確認）
  - Warp 0.2026.05.20.09.21.02: 公式ドキュメントは URI Scheme / Launch Configurations と `.command` スクリプト実行を案内し、ローカルの Warp.app は AppleScript 辞書を取得できないため `.command` 方式を維持
- コードベース全体レビュー実施、以下の確実なバグを修正:
  - UpdateChecker: GitHub Releases API の安定版配列がセマンティックバージョン順でない場合に、先頭の古い安定版を最新として扱う問題を修正。全安定版から `VersionComparator` で最大バージョンを選択するようにした
- テスト数を 917 → 918 に増加
  - UpdateChecker: API の返却順が `v1.9.9` → `v2.0.0` の場合でも `v2.0.0` を最新安定版として選択する回帰テストを追加

2026-05-20 時点の更新内容:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app / iTerm2 3.6.10 / Ghostty 1.3.1 / cmux 0.64.6: AppleScript 経由のコマンド実行を維持（公式ドキュメントとローカル辞書を再確認）
  - Warp: 2026-05 時点でも AppleScript 非対応。`warp://action/new_window` / `warp://launch/<name>` の URL Scheme は提供されているがコマンド実行は不可のため、`.command` 方式を維持
- コードベース全体レビュー実施、実装挙動を変える確実なバグは検出されず
- テスト数を 907 → 917 に増加
  - UpdateChecker: API 取得成功で新バージョンなしの場合に `currentVersion` がキャッシュされ、期限内は API 再呼び出しが抑制されることを検証
  - CalculatorEngine: 単項マイナスが括弧付き式に直接適用されるパターン（`-(1+2)`, `-((1+2)*3)` など）を 5 件追加
  - LaunchService: AppleScript 対応ターミナルが空コマンドでも非空スクリプトを返すこと、`tell application` のアプリ名と作業ディレクトリ付与時の `cd` 含有を確認する横断テストを 3 件追加

2026-05-19 時点の更新内容:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: AppleScript 辞書の `do script` を確認
  - iTerm2 3.6.10: 公式ドキュメントとローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.1: 公式 AppleScript ドキュメントとローカル辞書で `new window` / `input text` を確認
  - cmux 0.64.6: ローカル辞書で `new window` / `input text` を確認。カスタムコマンドは AppleScript 優先、失敗時とディレクトリオープンは CLI / Socket API を維持
  - Warp 0.2026.05.13.09.15.03: 公式ドキュメントは URI Scheme / Launch Configurations と `.command` スクリプト実行を案内し、ローカルの Warp.app は AppleScript 辞書を取得できないため `.command` 方式を維持
- コードベース全体レビュー実施、実装挙動を変える確実なバグは検出されず
- テスト数を 905 → 907 に増加
  - TerminalType: 設定 JSON に永続化される raw value と Codable 往復を検証

2026-05-13 時点の更新内容:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: AppleScript 辞書の `do script` を確認
  - iTerm2 3.6.10: 公式ドキュメントとローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.x: 公式 AppleScript ドキュメントとローカル辞書で `new window` / `input text` を確認
  - cmux 0.64.x: ローカル辞書で `new window` / `input text` を確認。公式ドキュメントは CLI / Socket API も自動化経路として案内
  - Warp: 公式ドキュメントは URL Scheme / Launch Configuration と `.command` スクリプト実行を案内し、AppleScript 辞書を取得できないため `.command` 方式を維持
- コードベース全体レビュー実施、実装挙動を変える確実なバグは検出されず
  - レビューで指摘された AppleScript ダブルクォートエスケープ (`\"`) は `osascript` で実機検証し、AppleScript 文字列リテラル内の有効なエスケープであることを確認（誤検出）
  - `executeCmuxCLI` の `waitUntilExit` / `semaphore.wait` 順序の指摘は、stdout/stderr を並列 drain しているため実害がないことを確認（順序依存のデッドロックは発生しない）
- テスト数を 901 → 903 に増加
  - CalculatorEngine: `parseExpression` / `parseTerm` のループ実装に対する回帰防止テストを追加。10000 項の加算式・乗算式でスタックオーバーフローせずに評価できることを検証

2026-05-11 時点の更新内容:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: AppleScript 辞書の `do script` を確認
  - iTerm2 3.6.10: 公式ドキュメントとローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.1: 公式ドキュメントとローカル辞書で `new window` / `input text` を確認
  - cmux 0.64.3: ローカル辞書で `new window` / `input text` を確認。公式ドキュメントは CLI / Socket API も自動化経路として案内
  - Warp 0.2026.04.27.15.32.03: 公式ドキュメントは `.command` スクリプト実行を案内し、ローカルの Warp.app は AppleScript 辞書を取得できないため `.command` 方式を維持
- コードベース全体レビュー実施、以下の確実なバグを修正:
  - LauncherViewModel: `g` / `x` の Web 検索アクションで検索語に `&` / `=` / `+` が含まれると、検索語の一部が別クエリパラメータとして解釈される問題を修正。URL クエリ値としてパーセントエンコードするようにした
- テスト数を 899 → 901 に増加（Google / X 検索のクエリ区切り文字エンコード回帰テストを追加）

2026-05-09 時点の更新内容:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（実装方針の変更なし）
  - Terminal.app: AppleScript 辞書の `do script` を確認
  - iTerm2 3.6.10: 公式ドキュメントとローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.1: 公式 AppleScript ドキュメントとローカル辞書で `new window` / `input text` を確認
  - cmux 0.64.3: ローカル辞書で `new window` / `input text` を確認。公式ドキュメントは CLI / Socket API も自動化経路として案内
  - Warp 0.2026.04.27.15.32.03: 公式ドキュメントは URI Scheme / Launch Configurations と `.command` スクリプト実行を案内し、ローカルの Warp.app は AppleScript 辞書を取得できないため `.command` 方式を維持
- コードベース全体レビュー実施、実装挙動を変える確実なバグは検出されず
- `SelectionHistory` の `command://UUID` 履歴クリーンアップ仕様をコメントとテストで明確化
- テスト数を 898 → 899 に増加（`validPaths` に含まれる `command://UUID` だけ保持し、削除済みカスタムコマンド履歴は purge されることを検証）

2026-05-06 時点の更新内容:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（結論変更なし）
  - Terminal.app / iTerm2 / Ghostty 1.3.x / cmux 0.63.x: AppleScript 経由で実装済み
  - Warp: 2026年5月時点でも AppleScript 非対応が続くことを公式 Issue #3364 で確認。`.command` 方式を維持
- コードベース全体レビュー実施、以下の確実なバグを修正:
  - MenuBarActions: メニューバー経由の「キャッシュを再構築」がスキャン結果をログ出力するだけで保存していなかった経路を修正。`AppCoordinator.rebuildCacheAndReload` をコールバック (`onRebuildCache`) で呼び出すパターンに切り替え、スキャン結果の DB 保存とビューモデル再読込まで確実に行うようにした
  - UpdateChecker: GitHub API フェッチの `await` 中にユーザーがバナーを「非表示」にしても、ローカル変数で判定していたため反映されない問題を修正。判定直前および catch 経路でも `settingsManager.settings.updateCache?.dismissedVersion` を再取得するようにした
  - IconCacheManager: 自動更新スキャンと手動再構築が同じ出力パスに並行書き込みした場合にファイル破損が発生し得る問題を修正。`Data.write(to:options: .atomic)` で一時ファイル+リネームによる原子的書き込みに変更
- テスト数を 895 → 898 に増加
  - MenuBarActions: `onRebuildCache` コールバックの呼び出しと `isRebuildingCache` の遷移テストを追加
  - UpdateChecker: `await` 中に `dismissedVersion` が更新された場合、判定で最新値が反映されることを検証する回帰テストを追加
  - IconCacheManager: 8並列の `cacheIcon` 呼び出し後も PNG マジックナンバーを満たす破損のないファイルが残ることを検証するテストを追加

2026-05-02 時点の更新内容:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（結論変更なし）
  - Terminal.app: AppleScript 辞書の `do script` を確認
  - iTerm2 3.6.10: 公式ドキュメントとローカル辞書で `create window with default profile` / `write text` を確認
  - Ghostty 1.3.1: 公式 AppleScript ドキュメントとローカル辞書で `new window` / `input text` を確認
  - cmux 0.63.2: ローカル辞書で `new window` / `input text` を確認。公式ドキュメントは引き続き CLI / Socket API も自動化経路として案内
  - Warp 0.2026.04.27.15.32.03: 公式ドキュメントは URI Scheme を案内し、ローカルの Warp.app は AppleScript 辞書を取得できないため `.command` 方式を維持
- コードベース全体レビュー実施、以下の確実なバグを修正:
  - LaunchService: cmux CLI の ping で `Process.run()` に失敗した後に `terminationStatus` を参照し、Foundation 例外でクラッシュする経路を修正
  - LaunchService: cmux の最前面化 AppleScript でも `Process.run()` 成功時だけ `waitUntilExit()` するよう修正
  - emoji キーワード更新スクリプト: Python の既定 CA パスが存在しない macOS 環境でも、システムまたは Homebrew の CA バンドルで HTTPS 検証を継続するよう修正
- `emoji_keywords_ja.json` を最新データで再生成
- テスト数を 893 → 895 に増加（cmux CLI パスなし・実行権限なしの回帰テストを追加）
- CodeRabbit CLI は認証済みだが、組織の時間上限により今回の差分レビューは開始できず

2026-04-29 時点の更新内容（追加分）:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- 各ターミナルの AppleScript 対応状況を再調査（結論変更なし）
  - Warp: 公式 GitHub Issue #3364 で AppleScript 非対応を確認。URI Scheme `warp://launch/<name>` ではコマンド実行が無視される既知のバグ（Issue #9007）あり。`.command` 方式が引き続き最適
  - 他のターミナル（Terminal.app / iTerm2 / Ghostty / cmux）は AppleScript 対応で実装済み
- テスト数を 880 → 893 に増加
  - SearchService: 履歴ブーストのエッジケース（クエリと無関係な履歴・空クエリで該当パスなし・最大件数クランプ）を追加
  - CalculatorEngine: `formatResult` に NaN / 正負の Infinity を渡してもクラッシュしないことを確認するテスト追加
  - UpdateChecker: キャッシュ境界値（12時間ちょうどは失効、11時間59分59秒はキャッシュ採用）テスト追加
  - AppScanner: `InfoPlist.strings` のローカライズ名解決（CFBundleName のみ・displayName 優先・対象キーなし・バイナリ plist 形式・未知ロケール）テスト追加
- コメントの日本語化（CalculatorEngine の英語コメント `consume operator` などを日本語へ置き換え）
- コードベース全体レビュー実施、確実なバグは検出されず（前回までのコミットで既に修正済み）

2026-04-29 時点の更新内容（初回分）:

- `depup --install` を実行し、依存パッケージ更新なし（4件すべて最新）を確認
- テスト数を 876 → 880 に増加（DirectoryScanner の親検索キーワード、AppScanner の除外アプリ照合の回帰テストを追加）
- 各ターミナルの AppleScript 対応状況を 2026-04-29 時点で再調査
  - Terminal.app: AppleScript 辞書の `do script` を確認
  - iTerm2: AppleScript 辞書の `create window with default profile` / `write` を確認。現行ドキュメントでは AppleScript は Deprecated 扱いだが利用可能
  - Ghostty 1.3.1: 公式 AppleScript ドキュメントとローカル辞書で `new window` / `input text` を確認
  - cmux 0.63.2: ローカル辞書で `new window` / `input text` を確認。公式 changelog でも AppleScript 関連修正を確認
  - Warp: 公式ドキュメントは URI Scheme / Launch Configurations と `.command` スクリプト実行を案内。ローカルの Warp.app は AppleScript 辞書を取得できず `.command` 方式を維持
- コードベース全体レビュー実施、以下の確実なバグを修正:
  - DirectoryScanner: `parent_search_keyword` が読み書きされるだけで検索名に反映されず、親ディレクトリをカスタムキーワードで検索できない問題を修正
  - AppScanner: 設定画面が除外アプリを表示名で保存する一方、スキャン時はパスだけで照合していたため、UIから除外したアプリが検索結果に残る問題を修正

2026-04-23 時点の更新内容:

- EmojiKit を 2.3.5 → 2.4.0 に更新
- テスト数を 871 → 876 に増加（CalculatorEngine の連続単項マイナスと括弧付き式の回帰テストを追加）
- 各ターミナルの AppleScript 対応状況を 2026-04-23 時点で再調査
  - Terminal.app: AppleScript 辞書の `do script` を確認
  - iTerm2 3.6.10: AppleScript の `create window with default profile` を確認
  - Ghostty 1.3.1: AppleScript 辞書の `new window` / `input text` を確認
  - cmux 0.63.2: AppleScript 辞書の `new window` / `input text` を確認。カスタムコマンド実行は引き続き AppleScript 優先
  - Warp 0.2026.04.08.08.36.05: 公式ドキュメントは URI Scheme / Launch Configurations を案内し、AppleScript 辞書は確認できず `.command` 方式を維持
- コードベース全体レビュー実施。ビルドと 876 テストは通過し、今回の確実な修正は CalculatorEngine の連続単項マイナスで深い再帰が発生する経路のみ
  - CalculatorEngine: 単項マイナスを再帰からループ処理へ変更し、長い `---...` 入力でもスタック消費を一定に抑制

2026-04-13 時点の更新内容:

- テスト数を 869 → 871 に増加（LaunchService の cmux AppleScript サポート行列とシングルクォート作業ディレクトリエスケープの回帰テストを追加）
- 各ターミナルの AppleScript 対応状況を 2026-04-13 時点で再調査
  - Ghostty 1.3.1: AppleScript の `new window` と `input text` を確認
  - cmux 0.63.2: AppleScript 辞書と `input text` を確認。カスタムコマンド実行を AppleScript へ切り替え
  - Warp 0.2026.04.01.08.39.02: 公式ドキュメントは URI Scheme / Launch Configurations を案内し、AppleScript 辞書は確認できず `.command` 方式を維持
- コードベース全体レビュー実施、以下のバグを修正:
  - LaunchService: Ghostty の AppleScript 生成で `make new window` を使っていたのを、現行辞書に合わせて `new window` に修正
  - LaunchService: cmux のカスタムコマンド実行を AppleScript 優先に変更し、失敗時は既存の CLI 実行へフォールバックするよう修正

2026-04-09 時点の更新内容:

- テスト数を 822 → 829 に増加（AppCoordinator エディタピッカー観測タスク管理テスト、LaunchService Ghostty フォールバック・commandScript 全ターミナルテストを追加）
- 各ターミナルの AppleScript 対応状況を 2026-04-09 時点で再調査（変更なし: Warp/cmux は引き続き非対応）
- コードベース全体レビュー実施、以下のバグを修正:
  - LaunchService: cmux CLI の stdout/stderr 逐次読み取りを `readabilityHandler` による並列読み取りに変更（デッドロック防止）
  - TerminalPickerState: `@MainActor` を追加し EditorPickerState との一貫性を確保（データレース防止）
  - AppCoordinator: `setupEditorPickerObservation` で前回タスクをキャンセルするよう修正（タスクリーク防止）

2026-04-08 時点の更新内容:

- テスト数を 815 → 822 に増加（CacheBootstrap autoUpdateIntervalNanoseconds のインターバルクランプ境界値テスト7件を追加）
- 各ターミナルの AppleScript 対応状況を 2026-04-08 時点で再調査（変更なし: Warp/cmux は引き続き非対応）
- コードベース全体レビュー実施、以下のバグを修正:
  - CacheBootstrap: `startAutoUpdate` のインターバル計算で `UInt64` オーバーフロー防止のためクランプ処理を追加（1〜8760時間に制限）
  - LauncherPanel: `updateConstraints` の不要なガード分岐を削除しコメントを正確な記述に修正

2026-04-05 時点の更新内容:

- テスト数を 802 → 815 に増加（SelectionHistory maxEntries 切り詰めテスト、EditorPickerPanel dismissPanel 回帰テスト、EditorType supportsCodeWorkspace テスト、CustomCommand 後方互換デコードテスト、WindowManager 状態管理テストを追加）
- 各ターミナルの AppleScript 対応状況を 2026-04-05 時点で再調査（変更なし: Warp/cmux は引き続き非対応）
- コードベース全体レビュー実施、以下のバグを修正:
  - WindowManager: `addGlobalMonitorForEvents` コールバックでの `MainActor.assumeIsolated` を `Task { @MainActor in }` に修正（データレース防止）
  - EditorPickerPanel: `dismissPanel()` で `pickerState.dismiss()` を呼ぶよう修正（ポーリングタスクリーク防止）
  - AppScanner: `localizedNameViaMdls` のパイプ読み取り順序を修正（デッドロック防止）
  - LaunchService: `ensureCmuxRunning` の `usleep` を `Task.sleep` に修正（cooperative thread pool ブロック防止）
  - SelectionHistory: `load()` で `maxEntries` 制限を適用するよう修正（外部編集による無制限エントリ防止）
  - SettingsManager: `@MainActor` を追加しデータレースを防止

2026-04-04 時点の更新内容:

- テスト数を 778 → 802 に増加（CalculatorEngine 減算結合性・科学記法拒否・浮動小数点剰余、VersionComparator 先頭ゼロ・大文字V・非数値セグメント、LaunchService パス正規化エッジケース、SelectionHistory command://保持・複数空パスpurge・save/load上限維持テストを追加）
- 各ターミナルの AppleScript 対応状況を 2026-04-04 時点で再調査（変更なし: Warp/cmux は引き続き非対応）
- コードベース全体レビュー実施（確認されたバグなし）

2026-04-03 時点の更新内容:

- テスト数を 770 → 778 に増加（SearchService 履歴集約テスト、LauncherViewModel コマンドキー操作テストを追加）
- 各ターミナルの AppleScript 対応状況を 2026-04-03 時点で再調査（変更なし）

2026-04-02 時点の更新内容:

- cmux の AppleScript サポートを削除し、CLI 直接実行に変更（AppleScript 辞書を持たないため）
- テスト数を 763 → 770 に増加（cmux テスト修正、スクリプトクリーンアップ境界値テスト、AppleScript 網羅テストを追加）
- 各ターミナルの AppleScript 対応状況を 2026-04-02 時点で再調査
  - Ghostty: 公式 AppleScript ドキュメントあり（1.3.0 以降）
  - cmux: AppleScript 辞書なし。CLI / Socket API で制御
  - Warp: AppleScript 辞書なし。`.command` ファイル方式

2026-03-30 時点の更新内容:

- 空クエリ履歴の優先順位付けで、同じ使用回数なら最終利用日時が新しい項目を先に出すよう修正
- カスタムコマンド履歴を `command://<UUID>` 識別子で保持するよう修正し、空クエリ履歴表示と起動時クリーンアップで正しく残るように修正
- テスト数を 758 → 763 に増加（SearchService / AppCoordinator の履歴回帰テストを追加）
- 各ターミナルの AppleScript 対応状況を 2026-03-30 時点で再調査

2026-03-23 時点の更新内容:

- Ghostty AppleScript を公式 1.3.0 API に更新（`make new window` + `input text "...\n"`）
- cmux AppleScript を追加し、無効な環境では CLI へフォールバック
- Warp は AppleScript 非対応のため `.command` 方式を維持（2026-03-23 再確認済み）
- UpdateChecker の既定 GitHub リポジトリを `owayo/ignitero-launcher` に修正
- UpdateChecker キャッシュに downloadURL を保存するよう修正（キャッシュヒット時にURLが空になるバグを修正）
- ルートディレクトリ `/` と末尾スラッシュ付きパスの正規化不具合を修正
- cleanupStaleCommandScripts の isRegularFile デフォルト値修正（ディレクトリ誤削除防止）
- 特殊アクション検索で `g x foo` が Google と X 両方にマッチするバグを修正
- setCacheUpdateSettings の onSettingsChanged コールバック呼び出し欠落を修正
- テスト数を 711 → 712 に増加（cmux AppleScript 回帰テストを追加）
- テスト数を 712 → 751 に増加（HapticService, EmojiPickerPanel, CalculatorEngine 境界値, EmojiKeywordSearch エッジケース, SelectionHistory 並行テスト等を追加）
- 各ターミナルの AppleScript 対応状況を 2026-03-26 時点で再調査（変更なし）
