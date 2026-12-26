# Ignitero Launcher の開発

[README に戻る](../README.md)

## ビルド環境

- macOS 26 以降の Apple Silicon 搭載 Mac
- Swift 6.2以降
- Xcode 26以降
- [mise](https://mise.jdx.dev)（Python と GNU Make を `mise.toml` で固定し、ネイティブ依存が指定する Rust と CMake も準備します）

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

プロジェクトの `mise.toml` と `mise.lock` で Python と GNU Make を固定しています。更新後は `mise install` を実行してください。CMake が `gmake` を選んだ場合でも、ネイティブ依存のコンパイルに使えます。Swift は Xcode のツールチェーンを使います。

Python は `mise exec --` 経由で呼びます。`SYSTEM_TOOLS=1` を付けると PATH の `python3` を使いますが、ネイティブ依存の準備には引き続き mise が必要です。CI も `jdx/mise-action` で同じロックファイルを使います。

検索の比較方法と計測条件は [検索性能の比較](search-performance.md) を参照してください。

## 実装と変更の記録

- [組み込みツール](embedded-tools-2026-10-31.md)
- [AI 利用枠のブランドカラー](ai-usage-brand-colors-2026-11-01.md)
- [画面の文字認識](ocr-2026-10-31.md)
- [保守記録（2026 年 10 月）](maintenance-2026-10-31.md)
- [保守記録（2026 年 11 月）](maintenance-2026-11-12.md)
- [ターミナル連携と選択操作の検証（2026 年 12 月）](maintenance-2026-12-26.md)
- [更新履歴](history.md)

## 貢献

Issue、Pull Requestを歓迎します。
