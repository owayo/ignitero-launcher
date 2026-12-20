# Ignitero Launcher の開発

[README に戻る](../README.md)

## ビルド環境

- macOS 26 以降の Apple Silicon 搭載 Mac
- Swift 6.2以降
- Xcode 26以降
- [mise](https://mise.jdx.dev)（`make build` / `make bundle` / `make install` / `make dev` が絵文字キーワード辞書の生成とブランドアイコンの同梱に使う Python の版を `mise.toml` で固定している。mise を使わない場合は `SYSTEM_TOOLS=1` を付けると PATH の `python3` を使う）

## 技術スタック

- **言語**: Swift 6.2 (Strict Concurrency)
- **UI**: SwiftUI + AppKit (NSPanel)
- **データ**: GRDB.swift (SQLite), JSON 永続化
- **検索**: Fuse-Swift（ファジー検索）
- **ショートカット**: KeyboardShortcuts (`Option` + `Space`)
- **テスト**: Swift Testing
- **パッケージ**: Swift Package Manager
- **最小OS**: macOS 26

## ソースからビルドする

`make help` でコマンド一覧を表示し、`make ci` でテストとアプリに同梱したリソースの検証を実行します。ソースからのビルドには OCR ライブラリのリポジトリへの読み取り権限が必要です。

### 開発環境での実行

```bash
# リポジトリをクローン
git clone --recurse-submodules https://github.com/owayo/ignitero-launcher.git
cd ignitero-launcher
make setup
make setup-ocr-models

# デバッグビルド＆直接実行
make dev
```

### プロダクションビルド

```bash
# リリースビルド
make build

# .appバンドル作成
make bundle
```

`make build` は Swift 6.3.2 の release optimizer が KeyboardShortcuts 3.0.0 のビルド中にクラッシュする環境を避けるため、Swift 最適化を無効化して release 出力を生成します。

### アプリケーションのインストール

```bash
# /Applications にインストール＆起動
make install
```

## テストと保守

```bash
# デバッグビルド
make build-debug

# テスト実行
make test

# ログストリーム
make log

# ビルドキャッシュ削除
make clean
```

ツールの版は `mise.toml` が正です（Python のみ。Swift は Xcode のツールチェーンを使います）。Makefile は Python を `mise exec --` 経由で呼ぶため、シェルで `mise activate` していなくても固定した版で動きます。mise が見つからない場合は Python を使うターゲットが停止するので、PATH のツールを使うときは `make build SYSTEM_TOOLS=1` のように明示してください。CI も `jdx/mise-action` で同じ `mise.toml` と `mise.lock`（取得元 URL と checksum）を使います。

検索の比較方法と計測条件は [検索性能の比較](search-performance.md) を参照してください。

## 実装と変更の記録

- [組み込みツール](embedded-tools-2026-10-31.md)
- [AI 利用枠のブランドカラー](ai-usage-brand-colors-2026-11-01.md)
- [画面の文字認識](ocr-2026-10-31.md)
- [保守記録（2026 年 10 月）](maintenance-2026-10-31.md)
- [保守記録（2026 年 11 月）](maintenance-2026-11-12.md)
- [更新履歴](history.md)

## 貢献

Issue、Pull Requestを歓迎します。
