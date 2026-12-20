APP_NAME := IgniteroLauncher
EXEC_NAME := IgniteroLauncher
BUNDLE_ID := com.owayo.ignitero.launcher
LOG_SUBSYSTEM := com.ignitero.launcher
BUILD_DIR := .build
RELEASE_BIN := $(BUILD_DIR)/release/$(EXEC_NAME)
DEBUG_BIN := $(BUILD_DIR)/debug/$(EXEC_NAME)
BUNDLE_DIR := $(BUILD_DIR)/$(APP_NAME).app
INSTALL_DIR := /Applications
EMOJI_KEYWORDS := Sources/IgniteroCore/Resources/emoji_keywords_ja.json
ENTITLEMENTS := Resources/$(APP_NAME).entitlements
# Swift 6.3.2 の release 最適化で KeyboardShortcuts 3.0.0 のコンパイル中に
# swift-frontend がクラッシュするため、最適化だけを無効化して release 出力を生成する。
RELEASE_SWIFT_FLAGS := -Xswiftc -Onone
OCRUS_SOURCE_DIR ?= $(CURDIR)/Native/ocrus
AI_USAGE_SOURCE_DIR ?= $(CURDIR)/Native/ai-usage
OCRUS_MODEL_DIR ?= $(HOME)/.ocrus/models
# AI 利用枠のプロバイダーロゴ (第三者のブランドの SVG) を取得して置く場所。リポジトリには
# 入れず、scripts/setup_provider_logos.py が lock の SHA-256 と照合してから使う。
PROVIDER_LOGO_CACHE_DIR ?= $(HOME)/.cache/ignitero-launcher/provider-logos

.DEFAULT_GOAL := help

# ツールチェーン: mise.toml で固定したツール (python) は `$(RUN) <tool>` で呼ぶ。
# `mise install` は PATH に載せないため、素の `python3` だとシェルで mise を activate して
# いない環境 (IDE・GUI から起動した make など) で別の版が動く。`mise exec` は mise.toml を
# 自動で trust して解決するので、clone 直後でも手動の `mise trust` が要らない。
# mise が無いときに黙って PATH のツールへ落とすと版のずれに気付けないため止める。
# mise を使わない場合は SYSTEM_TOOLS=1 で PATH のツールを明示的に使う。
# Swift は Xcode のツールチェーンを使う (mise では管理しない) ため $(RUN) を付けない。
MISE_CANDIDATES ?= $(HOME)/.local/bin/mise /opt/homebrew/bin/mise /usr/local/bin/mise
# mise.toml のツールを呼ばないターゲット。判定は make がファイルを読む時点で動くため、
# 追加するときはこの行に足す (後ろで += しても効かない)。
# dev は bundle と同じくプロバイダーロゴの配置で python を呼ぶため、ここに入れない。
NO_MISE_TARGETS := help fmt-check build-debug test verify-bundle verify-sign log clean
ifeq ($(SYSTEM_TOOLS),1)
RUN :=
else
ifndef MISE
MISE := $(firstword $(shell command -v mise 2>/dev/null) $(wildcard $(MISE_CANDIDATES)))
endif
ifeq ($(MISE),)
ifneq ($(filter-out $(NO_MISE_TARGETS),$(or $(MAKECMDGOALS),$(.DEFAULT_GOAL))),)
$(error mise が見つかりません。https://mise.jdx.dev から導入するか、PATH のツールを使う場合は SYSTEM_TOOLS=1 を付けてください)
endif
endif
RUN := $(if $(MISE),$(MISE) exec --,)
endif

# ad-hoc 署名 (--sign -) は再ビルドのたびに cdhash が変わるため、TCC が
# 「別アプリ」と見なしてアクセシビリティ権限が毎回無効化される (設定のチェックは
# 残るので「許可しているのに Option+Space が効かない」という壊れ方をする)。
# ローカルの自己署名 identity があればそれで固定し、無い環境 (CI・他マシン) では
# ad-hoc に fallback してビルドが止まらないようにする。
CODESIGN_IDENTITY ?= $(shell \
	if security find-identity -v -p codesigning 2>/dev/null | grep -qF "owayo local dev"; \
	then echo "owayo local dev"; else echo "-"; fi)

# `.app` に必ず入っていなければならない SwiftPM のリソースバンドル。
# `Bundle.module` は `.app` では解決できない (探索先が `.app/` ルート直下と
# ビルド時に焼き込まれた `.build` の絶対パスの 2 つだけで、`Contents/Resources` を
# 見ない。ルート直下は codesign が unsealed contents として拒否する) ため、
# リソースは `ResourceBundle.resolve(named:)` が読む `Contents/Resources` に置く。
# ここに配置漏れがあると絵文字のローカライズ名とキーワード辞書が黙って失われる。
#
# バンドルのディレクトリ有無ではなく代表ファイルの有無で見る。`Bundle(url:)` は
# 空ディレクトリでも成功するため、中身が欠けた `.bundle` があると解決自体は通って
# しまい、機能だけが無音で消える。
REQUIRED_RESOURCES := \
	EmojiKit_EmojiKit.bundle/ja.lproj/Localizable.strings \
	IgniteroLauncher_IgniteroCore.bundle/emoji_keywords_ja.json

# AI 利用枠が読むプロバイダーロゴ。scripts/setup_provider_logos.py が lock の files・local を
# 正規化して書き出し、ライセンスを添える。
BUNDLE_PROVIDER_LOGO_DIR := $(BUNDLE_DIR)/Contents/Resources/ProviderLogos
PROVIDER_LOGO_FILES := \
	claude.svg openai.svg antigravity.svg grok.svg pixellab.svg LICENSE-lobe-icons.txt

.PHONY: help setup ci check lint fmt-check test-scripts test-ocr-ui

help: ## Show this help
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-22s\033[0m %s\n", $$1, $$2}'

setup: ## Install the toolchain (mise) and dependencies
ifneq ($(SYSTEM_TOOLS),1)
	$(MISE) install
endif
	@test -f Native/ocrus/Cargo.toml && test -f Native/ai-usage/Cargo.toml || git submodule update --init --recursive

fmt-check: ## Check Swift formatting (no changes)
	swift format lint --recursive Sources Tests Package.swift

test-scripts: ## Test Python packaging helpers
	$(RUN) python3 -m unittest discover -v -s scripts/tests

test-ocr-ui: native ## Test OCR range selection
	IGNITERO_OCR_UI=1 swift test --arch arm64 --filter OCRSelectionUITests

lint: ## Check shell syntax and Python scripts
	bash -n scripts/build_native.sh
	bash -n scripts/smoke_resources.sh
	$(RUN) python3 -m compileall -q scripts

check: fmt-check lint ## Run static checks

ifneq ($(filter ci,$(MAKECMDGOALS)),)
export IGNITERO_NATIVE_TESTS := 1
endif
ci: check test-scripts setup-ocr-models setup-provider-logos test test-ocr-ui smoke-resources ## Run the CI test suite and verify the bundle

.PHONY: build build-debug bundle install run dev clean test log emoji-keywords verify-sign verify-bundle smoke-resources native setup-ocr-models setup-provider-logos

native: ## Build the arm64 Rust XCFramework
	@test -f "$(OCRUS_SOURCE_DIR)/scripts/build-xcframework.sh" || { echo 'Run git submodule update --init --recursive first.' >&2; exit 1; }
	@OCRUS_SOURCE_DIR="$(OCRUS_SOURCE_DIR)" AI_USAGE_SOURCE_DIR="$(AI_USAGE_SOURCE_DIR)" bash scripts/build_native.sh

setup-ocr-models: ## Download and verify OCR models
	@OCRUS_SOURCE_DIR="$(OCRUS_SOURCE_DIR)" OCRUS_MODEL_DIR="$(OCRUS_MODEL_DIR)" $(RUN) python3 scripts/setup_ocr_models.py

# プロバイダーロゴを取得し、lock の SHA-256 と照合してキャッシュに置く (CI では事前の取得に使う)。
# bundle / dev は同じスクリプトに --dest を付け、正規化した SVG を .app へ書き出す。
setup-provider-logos: ## Download and verify provider logos
	@$(RUN) python3 scripts/setup_provider_logos.py --cache-dir "$(PROVIDER_LOGO_CACHE_DIR)"

emoji-keywords: ## Generate the emoji search dictionary
	@$(RUN) python3 scripts/update_emoji_keywords.py

build: native emoji-keywords ## Build a release binary for Apple silicon
	swift build --arch arm64 -c release $(RELEASE_SWIFT_FLAGS)
	@test "$$(lipo -archs "$(RELEASE_BIN)")" = arm64

build-debug: native ## Build a debug binary for Apple silicon
	swift build --arch arm64 -c debug

test: native ## Run the Swift tests
	swift test --arch arm64

bundle: build ## Create and sign the macOS app bundle
	@rm -rf "$(BUNDLE_DIR)"
	@mkdir -p "$(BUNDLE_DIR)/Contents/MacOS"
	@mkdir -p "$(BUNDLE_DIR)/Contents/Resources"
	@cp "$(RELEASE_BIN)" "$(BUNDLE_DIR)/Contents/MacOS/$(EXEC_NAME)"
	@cp "Resources/Info.plist" "$(BUNDLE_DIR)/Contents/Info.plist"
	@cp "Resources/AppIcon.icns" "$(BUNDLE_DIR)/Contents/Resources/AppIcon.icns"
	@cp "Resources/MenuBarIcon.png" "$(BUNDLE_DIR)/Contents/Resources/MenuBarIcon.png"
	@cp "Resources/MenuBarIcon@2x.png" "$(BUNDLE_DIR)/Contents/Resources/MenuBarIcon@2x.png"
	@cp "Resources/IgniteroLauncher.entitlements" "$(BUNDLE_DIR)/Contents/Resources/"
	@test -f "$(OCRUS_MODEL_DIR)/rec.ocnn" -a -f "$(OCRUS_MODEL_DIR)/dict.txt" || { echo 'Run make setup-ocr-models first.' >&2; exit 1; }
	@mkdir -p "$(BUNDLE_DIR)/Contents/Resources/OcrusModels"
	@cp "$(OCRUS_MODEL_DIR)/rec.ocnn" "$(OCRUS_MODEL_DIR)/dict.txt" "$(BUNDLE_DIR)/Contents/Resources/OcrusModels/"
	@cp "$(OCRUS_SOURCE_DIR)/LICENSE" "$(BUNDLE_DIR)/Contents/Resources/OcrusModels/LICENSE-OCRus.txt"
	@cp Resources/LICENSE-PaddleOCR.txt "$(BUNDLE_DIR)/Contents/Resources/OcrusModels/"
	@cp "$(AI_USAGE_SOURCE_DIR)/LICENSE" "$(BUNDLE_DIR)/Contents/Resources/LICENSE-ai-usage.txt"
	@# 署名より前に置く (署名の後に足すと seal が壊れる)。
	@$(RUN) python3 scripts/setup_provider_logos.py --cache-dir "$(PROVIDER_LOGO_CACHE_DIR)" --dest "$(BUNDLE_PROVIDER_LOGO_DIR)"
	@# リソースバンドルは Contents/Resources にのみ置く。ResourceBundle.resolve(named:)
	@# がここを読む。Contents/MacOS へのコピーはどの探索経路からも参照されない
	@# (Bundle.main.resourceURL / url(forResource:) / Bundle(for:).resourceURL /
	@# SwiftPM の accessor のいずれも見ない) ため、署名対象とサイズを増やすだけだった。
	@for b in $(BUILD_DIR)/release/*.bundle; do \
		[ -d "$$b" ] || continue; \
		cp -R "$$b" "$(BUNDLE_DIR)/Contents/Resources/"; \
	done
	@# ネストしたリソースバンドルを内側から先に署名する (ルートを先に署名すると seal violation)。
	@# Info.plist を持たない .bundle は codesign から見るとバンドルではないので除外する。
	@find "$(BUNDLE_DIR)/Contents" -depth -name "*.bundle" -type d \
		| while IFS= read -r nested; do \
			[ -f "$$nested/Info.plist" ] || continue; \
			codesign --force --sign "$(CODESIGN_IDENTITY)" "$$nested"; \
		done
	@codesign --force --sign "$(CODESIGN_IDENTITY)" --entitlements "$(ENTITLEMENTS)" "$(BUNDLE_DIR)"
	@$(MAKE) --no-print-directory verify-bundle
	@echo "Signed with: $(CODESIGN_IDENTITY)"
	@echo "Bundle created: $(BUNDLE_DIR)"

# `.app` に必要なリソースが揃っているか、バージョンが一意かを検証する。
verify-bundle: ## Verify the app bundle contents
	@test -s "$(BUNDLE_DIR)/Contents/Resources/OcrusModels/rec.ocnn" -a -s "$(BUNDLE_DIR)/Contents/Resources/OcrusModels/dict.txt" || { echo 'error: OCR model files are missing' >&2; exit 1; }
	@for f in $(PROVIDER_LOGO_FILES); do \
		if [ ! -s "$(BUNDLE_PROVIDER_LOGO_DIR)/$$f" ]; then \
			echo "error: $$f が $(BUNDLE_PROVIDER_LOGO_DIR) に無いか空" >&2; \
			echo "       bundle / dev の scripts/setup_provider_logos.py --dest を確認する。" >&2; \
			exit 1; \
		fi; \
	done
	@echo "Provider logos: OK"
	@# SwiftPM のリソースバンドルは配置が 2 通りある。
	@#   flat          : <name>.bundle/ja.lproj/Localizable.strings
	@#   macOS バンドル: <name>.bundle/Contents/Resources/ja.lproj/Localizable.strings
	@# どちらになるかはビルドシステム (debug/release) と SwiftPM の版で変わる
	@# (2026-09-22 時点で debug は flat、release は Contents/Resources)。
	@# 読み出しは Bundle API 経由なのでどちらでも解決できるため、検証も両方を許容する。
	@for r in $(REQUIRED_RESOURCES); do \
		bundle_name="$${r%%/*}"; \
		rel="$${r#*/}"; \
		base="$(BUNDLE_DIR)/Contents/Resources/$$bundle_name"; \
		if [ ! -e "$$base/$$rel" ] && [ ! -e "$$base/Contents/Resources/$$rel" ]; then \
			echo "error: $$rel が $$base (直下または Contents/Resources) に無い" >&2; \
			echo "       ResourceBundle.resolve(named:) が中身を読めず、絵文字のローカライズ名や" >&2; \
			echo "       キーワード辞書が黙って失われる。bundle ターゲットの配置処理を確認する。" >&2; \
			exit 1; \
		fi; \
	done
	@echo "Resource bundles: OK"
	@# バージョンの正本は Info.plist の CFBundleShortVersionString ただ 1 つ
	@# (release.yml が bump するのもここだけ)。アプリが別の値を自己申告すると
	@# アップデート判定が誤ったバージョンで行われ、通知が出なくなる。
	@# source plist → bundle へのコピー → 実行時の Bundle.main 解決までを一度に検査する。
	@plist_version="$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
		"$(BUNDLE_DIR)/Contents/Info.plist")"; \
	reported_version="$$("$(BUNDLE_DIR)/Contents/MacOS/$(EXEC_NAME)" --print-version)" || { \
		echo "error: アプリがバージョンを申告できなかった" >&2; exit 1; }; \
	if [ "$$plist_version" != "$$reported_version" ]; then \
		echo "error: バージョン不一致 (Info.plist=$$plist_version / アプリ=$$reported_version)" >&2; \
		echo "       Info.plist を唯一の正本にする。Swift 側に定数を置かない。" >&2; \
		exit 1; \
	fi; \
	echo "Version: $$plist_version"

# `.app` を実際に起動してリソース解決の自己診断を行う。
# ビルドディレクトリの `.bundle` を退避して `Bundle.module` の fallback を無効化するため、
# 「開発マシンでは動くが `.build` を消すと落ちる」破損を検出できる。
smoke-resources: bundle ## Test bundled resource resolution
	@bash scripts/smoke_resources.sh "$(BUNDLE_DIR)" "$(EXEC_NAME)"

install: bundle ## Install the macOS app in /Applications
	@osascript -e 'quit app "$(APP_NAME)"' 2>/dev/null || true
	@sleep 1
	@rm -rf "$(INSTALL_DIR)/$(APP_NAME).app"
	@cp -R "$(BUNDLE_DIR)" "$(INSTALL_DIR)/"
	@touch "$(INSTALL_DIR)/$(APP_NAME).app"
	@echo "Installed to $(INSTALL_DIR)/$(APP_NAME).app"
	@open "$(INSTALL_DIR)/$(APP_NAME).app"

run: bundle ## Launch the bundled release build
	@open "$(BUNDLE_DIR)"

# 「権限を許可しているのに Option+Space が効かない」ときに、署名が ad-hoc へ
# fallback していないかを確認する。Authority=owayo local dev なら固定署名。
verify-sign: ## Verify the installed app signature
	@codesign --verify --strict --verbose=2 "$(INSTALL_DIR)/$(APP_NAME).app"
	@codesign -dv --verbose=2 "$(INSTALL_DIR)/$(APP_NAME).app" 2>&1 \
		| grep -e '^Identifier=' -e '^Authority=' -e '^Signature='

dev: build-debug ## Build and run the debug app
	@rm -rf "$(BUNDLE_DIR)"
	@mkdir -p "$(BUNDLE_DIR)/Contents/MacOS"
	@mkdir -p "$(BUNDLE_DIR)/Contents/Resources"
	@cp "$(DEBUG_BIN)" "$(BUNDLE_DIR)/Contents/MacOS/$(EXEC_NAME)"
	@cp "Resources/Info.plist" "$(BUNDLE_DIR)/Contents/Info.plist"
	@cp "Resources/AppIcon.icns" "$(BUNDLE_DIR)/Contents/Resources/AppIcon.icns"
	@cp "Resources/MenuBarIcon.png" "$(BUNDLE_DIR)/Contents/Resources/MenuBarIcon.png"
	@cp "Resources/MenuBarIcon@2x.png" "$(BUNDLE_DIR)/Contents/Resources/MenuBarIcon@2x.png"
	@cp "Resources/IgniteroLauncher.entitlements" "$(BUNDLE_DIR)/Contents/Resources/"
	@test -f "$(OCRUS_MODEL_DIR)/rec.ocnn" -a -f "$(OCRUS_MODEL_DIR)/dict.txt" || { echo 'Run make setup-ocr-models first.' >&2; exit 1; }
	@mkdir -p "$(BUNDLE_DIR)/Contents/Resources/OcrusModels"
	@cp "$(OCRUS_MODEL_DIR)/rec.ocnn" "$(OCRUS_MODEL_DIR)/dict.txt" "$(BUNDLE_DIR)/Contents/Resources/OcrusModels/"
	@cp "$(OCRUS_SOURCE_DIR)/LICENSE" "$(BUNDLE_DIR)/Contents/Resources/OcrusModels/LICENSE-OCRus.txt"
	@cp Resources/LICENSE-PaddleOCR.txt "$(BUNDLE_DIR)/Contents/Resources/OcrusModels/"
	@cp "$(AI_USAGE_SOURCE_DIR)/LICENSE" "$(BUNDLE_DIR)/Contents/Resources/LICENSE-ai-usage.txt"
	@$(RUN) python3 scripts/setup_provider_logos.py --cache-dir "$(PROVIDER_LOGO_CACHE_DIR)" --dest "$(BUNDLE_PROVIDER_LOGO_DIR)"
	@# 配置方針は bundle ターゲットと同じ (Contents/Resources のみ)。
	@for b in $(BUILD_DIR)/debug/*.bundle; do \
		[ -d "$$b" ] || continue; \
		cp -R "$$b" "$(BUNDLE_DIR)/Contents/Resources/"; \
	done
	@# ネストしたリソースバンドルを内側から先に署名する (ルートを先に署名すると seal violation)。
	@# Info.plist を持たない .bundle は codesign から見るとバンドルではないので除外する。
	@find "$(BUNDLE_DIR)/Contents" -depth -name "*.bundle" -type d \
		| while IFS= read -r nested; do \
			[ -f "$$nested/Info.plist" ] || continue; \
			codesign --force --sign "$(CODESIGN_IDENTITY)" "$$nested"; \
		done
	@codesign --force --sign "$(CODESIGN_IDENTITY)" --entitlements "$(ENTITLEMENTS)" "$(BUNDLE_DIR)"
	@$(MAKE) --no-print-directory verify-bundle
	@echo "Signed with: $(CODESIGN_IDENTITY)"
	@"$(BUNDLE_DIR)/Contents/MacOS/$(EXEC_NAME)"

# アプリの os.Logger は全箇所 subsystem "com.ignitero.launcher" で書いている (バンドル ID とは別)。
# バンドル ID で絞ると 1 件も表示されない。
log: ## Stream the app log
	@echo "Streaming logs for $(LOG_SUBSYSTEM)... (Ctrl+C to stop)"
	@log stream --predicate 'subsystem == "$(LOG_SUBSYSTEM)"' --level debug

clean: ## Remove build artifacts
	swift package clean
	@rm -rf "$(BUILD_DIR)/$(APP_NAME).app"
