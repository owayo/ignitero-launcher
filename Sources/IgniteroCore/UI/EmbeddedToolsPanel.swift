import AppKit
import SwiftUI

@MainActor
public final class EmbeddedToolsPanel: NSPanel, NSWindowDelegate {
  public var onDismiss: (() -> Void)?
  /// - Parameter logoStore: ブランドアイコンの読み込み元。nil なら `.app` に同梱したものを読む。
  public init(model: EmbeddedToolsModel, logoStore: ProviderLogoStore? = nil) {
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 760, height: 440),
      styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
    minSize = NSSize(width: 680, height: 340)
    title = "AI利用枠"
    isReleasedWhenClosed = false
    isFloatingPanel = true
    level = .floating
    delegate = self
    contentView = SafeHostingView.makeContainer(
      rootView: EmbeddedToolsView(model: model, onClose: { [weak self] in self?.close() })
        .environment(\.providerLogoStore, logoStore))
  }
  public override var canBecomeKey: Bool { true }
  public override func cancelOperation(_ sender: Any?) { close() }
  public func windowWillClose(_ notification: Notification) { onDismiss?() }
  public func present() {
    let screen =
      NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    if let visible = screen?.visibleFrame {
      let width = min(frame.width, max(1, visible.width - 32))
      let height = min(frame.height, max(1, visible.height - 32))
      setFrame(
        NSRect(
          x: visible.midX - width / 2, y: visible.midY - height / 2, width: width, height: height),
        display: false)
    } else {
      center()
    }
    // 窓を前に出してからアクティブにする。逆の順や NSApp.activate() では、ランチャーを閉じた後で
    // 見えている窓が無いため要求が通らず、非アクティブの間は NSPanel が隠れて画面に出なかった
    makeKeyAndOrderFront(nil)
    SystemApplicationActivator.bringToFront()
  }
}

private struct EmbeddedToolsView: View {
  let model: EmbeddedToolsModel
  let onClose: () -> Void
  @State private var showsHelp = false
  @State private var showsWarnings = false
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      usageView
      if !model.errorMessage.isEmpty {
        Text(model.errorMessage).font(.callout).foregroundStyle(.red).textSelection(.enabled)
          .lineLimit(5).accessibilityLabel("取得エラー")
      }
      HStack {
        Button("閉じる", action: onClose).keyboardShortcut(.cancelAction)
        if model.isLoading {
          ProgressView().controlSize(.small)
          Text("利用枠を取得中…").foregroundStyle(.secondary)
          Button("中止") { model.cancelRequest() }
        }
        Spacer()
        Button("ヘルプ") { showsHelp.toggle() }
          .popover(isPresented: $showsHelp) {
            VStack(alignment: .leading, spacing: 12) {
              Text("AI利用枠の取得").font(.headline)
              Text("ai-usageの設定と認証情報を使います。Chromeのアカウントが表示されない場合は、macOSのアクセス許可を確認し、アプリを再起動してください。")
              Button("アクセス設定…") {
                if let url = URL(
                  string:
                    "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
                {
                  NSWorkspace.shared.open(url)
                }
              }
            }.padding(16).frame(width: 320)
          }
        Button("更新") { model.refreshUsage() }.keyboardShortcut("r", modifiers: .command).disabled(
          model.isLoading)
      }
    }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
  }
  private var usageView: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("AI利用枠").font(.title2.bold())
        Spacer()
        if let snapshot = model.usage, let date = AIUsageDate.parse(snapshot.report.generated_at) {
          Text("表示更新: \(date.formatted(date: .omitted, time: .shortened))").font(.caption)
            .foregroundStyle(.secondary)
        }
        if let warnings = model.usage?.warnings, !warnings.isEmpty {
          Button {
            showsWarnings.toggle()
          } label: {
            Label("警告 \(warnings.count)件", systemImage: "exclamationmark.triangle")
          }.controlSize(.small)
            .popover(isPresented: $showsWarnings) {
              ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                  ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in
                    Text(warning).textSelection(.enabled)
                  }
                }.padding(16)
              }.frame(width: 380, height: 240)
            }
        }
      }
      // 手動リセットの列は週間枠を回復するものだけを数える (ai-usage の table の "Weekly resets")。
      // 列の幅に収めるため 2 行にし、ほかの見出しは最後の行にそろえる。
      HStack(alignment: .lastTextBaseline, spacing: 12) {
        Text("アカウント").frame(width: 154, alignment: .leading)
        Text("短期枠").frame(maxWidth: .infinity, alignment: .leading)
        Text("長期枠").frame(maxWidth: .infinity, alignment: .leading)
        Text("週間枠の\n手動リセット").frame(width: 90, alignment: .leading)
        Color.clear.frame(width: 24, height: 1)
      }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
      ScrollView {
        // 全行の残り時間と色を同じ時刻から計算する。行ごとに時計を持つと、しきい値の境界で
        // 行によって判定が食い違う (ai-usage の TUI も 1 回の描画で時刻を 1 度だけ取る)。
        TimelineView(.periodic(from: .now, by: 1)) { context in
          LazyVStack(alignment: .leading, spacing: 0) {
            if let snapshot = model.usage {
              if snapshot.report.accounts.isEmpty { Text("対象のアカウントがありません。ai-usageの設定を確認してください。") }
              ForEach(Array(snapshot.report.accounts.enumerated()), id: \.offset) { _, account in
                UsageAccountView(account: account, now: context.date)
                Divider()
              }
            } else if !model.isLoading {
              Text("利用枠を取得するには「更新」を押してください。").foregroundStyle(.secondary)
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
}

// MARK: - AI利用枠の一覧
//
// 色の規則は ai-usage と同じ (しきい値は AIUsageStyle.swift、色の値は AIUsageColors.swift)。
// 各行は親の TimelineView が渡す同じ `now` で、残り時間の表記と色を計算する。

private struct UsageAccountView: View {
  let account: AIUsageAccount
  let now: Date
  @State private var showsDetails = false
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  var body: some View {
    HStack(spacing: 12) {
      UsageAccountHeading(account: account)
        .frame(width: 154, alignment: .leading)
      if account.ok {
        // Grok の 24 時間枠の拒否の記録は、ai-usage の table と同じく短期枠の列に出す。
        UsageWindowView(
          window: account.five_hour, isShortSlot: true, provider: account.provider, now: now,
          refusal: account.limit_observation)
        UsageWindowView(
          window: account.weekly, isShortSlot: false, provider: account.provider, now: now)
      } else {
        // ai-usage と同じく、取得の失敗は ALERT (赤) で示す。
        Label("取得失敗", systemImage: "exclamationmark.triangle")
          .font(.caption)
          .foregroundStyle(AIUsageColors.level(.critical, scheme: scheme, contrast: contrast))
          .frame(maxWidth: .infinity, alignment: .leading)
        Text("詳細で確認").font(.caption).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      UsageResetSummary(resets: account.ok ? account.manual_resets ?? [] : [], now: now)
        .frame(width: 90, alignment: .leading)
      Button {
        showsDetails.toggle()
      } label: {
        Image(systemName: "info.circle").frame(width: 24, height: 28)
      }.buttonStyle(.plain).foregroundStyle(.secondary)
        .accessibilityLabel(
          "\(AIUsageProvider.label(for: account.provider)) \(account.displayName)の詳細"
        )
        .popover(isPresented: $showsDetails) {
          UsageAccountDetails(account: account, now: now)
        }
    }.padding(.horizontal, 8).padding(.vertical, 7)
      .frame(minHeight: 54)
  }
}

/// アカウント列。ブランドアイコンと provider 名、その下に表示名。
private struct UsageAccountHeading: View {
  let account: AIUsageAccount
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 5) {
        ProviderLogoView(provider: account.provider, size: 15)
        Text(AIUsageProvider.label(for: account.provider))
          .font(.system(size: 13, weight: .semibold)).lineLimit(1)
      }
      Text(account.displayName).font(.caption).foregroundStyle(.secondary)
        .lineLimit(1).truncationMode(.middle).help(account.displayName)
    }
    .accessibilityElement(children: .combine)
  }
}

/// プロバイダのブランドアイコン。ai-usage と同じ色 (Codex と Grok は前景色) で塗る。
/// 読めなければ何も描かない (provider 名の文字だけで識別できる)。
private struct ProviderLogoView: View {
  let provider: String
  let size: CGFloat
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.providerLogoStore) private var store
  var body: some View {
    if let provider = AIUsageProvider(rawValue: provider),
      let image = (store ?? ProviderLogoStore.shared).image(for: provider)
    {
      Image(nsImage: image).renderingMode(.template).resizable().interpolation(.high)
        .aspectRatio(contentMode: .fit)
        .frame(width: size, height: size)
        .foregroundStyle(AIUsageColors.marker(provider, scheme: scheme, contrast: contrast))
        .accessibilityHidden(true)
    }
  }
}

private struct UsageWindowView: View {
  let window: AIUsageWindow?
  let isShortSlot: Bool
  let provider: String
  let now: Date
  /// Grok の 24 時間枠で拒否された記録。24 時間を過ぎた記録は出さない。
  var refusal: AIUsageLimitObservation? = nil
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast

  private var fallbackTitle: String { isShortSlot ? "短期枠" : "長期枠" }

  var body: some View {
    let refusal = refusal.flatMap { AIUsageRefusal($0, now: now) }
    VStack(alignment: .leading, spacing: 3) {
      if let window {
        let percent = AIUsagePercent.measured(window.used_percent)
        let level = percent.map(AIUsageLevel.usage)
        HStack(spacing: 4) {
          Text(window.title(fallback: fallbackTitle)).foregroundStyle(.secondary)
          Spacer(minLength: 0)
          // 80% 以上は ai-usage と同じく太字にし、色以外でも目立たせる。
          Text(AIUsagePercent.text(percent))
            .fontWeight(level?.isEmphasized == true ? .bold : .medium).monospacedDigit()
            .foregroundStyle(style(level))
        }.font(.caption)
        if let percent, let level {
          UsageBar(
            fraction: min(1, max(0, percent / 100)),
            fill: AIUsageColors.level(level, scheme: scheme, contrast: contrast))
        } else {
          // 使用率が不明な枠は、0% に見える空のバーを描かない。行の高さだけを保つ。
          Color.clear.frame(height: 4)
        }
        countdown(window)
        if let refusal {
          UsageRefusalView(refusal: refusal, now: now, isAppended: true)
        }
      } else if let refusal {
        UsageRefusalView(refusal: refusal, now: now, isAppended: false)
      } else {
        Text("—").font(.caption).foregroundStyle(.secondary)
          .accessibilityLabel("\(fallbackTitle)の情報なし")
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private func countdown(_ window: AIUsageWindow) -> some View {
    if let reset = AIUsageWindowReset(
      window: window, isShortSlot: isShortSlot, provider: provider, now: now)
    {
      Text(reset.countdownText)
        .font(.system(size: 11)).monospacedDigit()
        .foregroundStyle(style(reset.level))
        .help("リセット: \(reset.dateText(now: now))")
    } else {
      Text("リセット時刻不明").font(.system(size: 11)).foregroundStyle(.secondary)
    }
  }

  private func style(_ level: AIUsageLevel?) -> AnyShapeStyle {
    level.map { AnyShapeStyle(AIUsageColors.level($0, scheme: scheme, contrast: contrast)) }
      ?? AnyShapeStyle(.secondary)
  }
}

/// 使用率のバー。点灯部は段階色、未点灯部は控えめな塗り。100% を超えた分はバーでは満杯で止める。
/// 使用率が不明な枠には描かない (消灯したバーは実測の 0% と見分けられない)。
private struct UsageBar: View {
  let fraction: Double
  let fill: Color
  var body: some View {
    GeometryReader { proxy in
      ZStack(alignment: .leading) {
        Rectangle().fill(.quaternary)
        if fraction > 0 {
          Rectangle().fill(fill).frame(width: proxy.size.width * fraction)
        }
      }
      .clipShape(Capsule())
    }
    .frame(height: 4)
    .accessibilityHidden(true)
  }
}

/// Grok のモデル別 24 時間枠で拒否された記録。拒否は過去の出来事なので、使用率は不明と書き、
/// 拒否からの経過を Caution の黄で示す (ai-usage の TUI と table と同じ)。バーは描かない。
private struct UsageRefusalView: View {
  let refusal: AIUsageRefusal
  let now: Date
  /// 短期枠のセルの下に足すときは 1 行にまとめる。
  let isAppended: Bool
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast

  var body: some View {
    let title = Text("24時間 · \(refusal.model)").foregroundStyle(.secondary)
    let refused = Text(refusal.ageText)
      .foregroundStyle(
        AIUsageColors.level(AIUsageRefusal.level, scheme: scheme, contrast: contrast))
    Group {
      if isAppended {
        HStack(spacing: 4) {
          title.lineLimit(1).truncationMode(.middle)
          refused.lineLimit(1).layoutPriority(1)
        }.font(.system(size: 11))
      } else {
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 4) {
            title.lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            Text(AIUsagePercent.unknownText).fontWeight(.medium).foregroundStyle(.secondary)
              .layoutPriority(1)
          }.font(.caption)
          Color.clear.frame(height: 4)
          refused.font(.system(size: 11)).lineLimit(1)
        }
      }
    }
    .help("\(AIUsageDate.dateTimeText(refusal.observedAt, now: now)) に拒否 · \(refusal.tokensText)")
  }
}

/// 手動リセットの列。週間枠を回復する手動リセットの残回数 (利用できる分、一時停止中の分) と、
/// 最も近い有効期限 (残り 7 日未満は赤)。ai-usage の statusline と同じ規則。
private struct UsageResetSummary: View {
  let resets: [AIUsageReset]
  let now: Date
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  var body: some View {
    let groups = AIUsageManualResets.summarize(resets, now: now)
    VStack(alignment: .leading, spacing: 2) {
      if groups.isEmpty { Text("—").foregroundStyle(.secondary) }
      ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
        Text(group.countText)
          .foregroundStyle(group.paused ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
      }
      if let nearest = AIUsageManualResets.nearestDeadline(in: groups) {
        if let expiry = nearest.expiry {
          // ai-usage と同じく、色を変えるのは期限の日付だけ。
          // 和暦などの利用者の暦でも西暦で書くため、ai-usage と同じグレゴリオ暦を渡す
          let date = Text(
            AIUsageManualResets.shortDateText(expiry, now: now, calendar: AIUsageDate.calendar)
          )
          .foregroundStyle(
            deadlineStyle(urgent: AIUsageManualResets.isDeadlineUrgent(expiry, now: now)))
          Text("期限 \(date)").foregroundStyle(.secondary)
            .help("手動リセットの期限: \(AIUsageDate.dateTimeText(expiry, now: now))")
        } else {
          Text("期限 不明").foregroundStyle(.secondary)
        }
      }
    }.font(.system(size: 11)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.85)
  }

  private func deadlineStyle(urgent: Bool) -> AnyShapeStyle {
    urgent
      ? AnyShapeStyle(AIUsageColors.level(.critical, scheme: scheme, contrast: contrast))
      : AnyShapeStyle(.secondary)
  }
}

/// 各行の詳細ボタンで開く内容。画面の確認用のテスト (AIUsageSnapshotTests) からも描くため internal。
struct UsageAccountDetails: View {
  let account: AIUsageAccount
  let now: Date
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 6) {
          ProviderLogoView(provider: account.provider, size: 17)
          Text("\(AIUsageProvider.label(for: account.provider)) · \(account.displayName)")
            .font(.headline)
        }
        if let group = account.group_label { Text(group) }
        if let plan = account.plan { Text("プラン: \(plan)") }
        if let email = account.email ?? account.profile_email { Text(email) }
        if account.ok {
          ForEach(Array([account.five_hour, account.weekly].enumerated()), id: \.offset) {
            index, window in
            if let window,
              let reset = AIUsageWindowReset(
                window: window, isShortSlot: index == 0, provider: account.provider, now: now)
            {
              let title = window.title(fallback: index == 0 ? "短期枠" : "長期枠")
              // ai-usage の TUI と同じく、リセット日時は一覧の残り時間と同じ色にする。
              let date = Text(reset.dateText(now: now)).foregroundStyle(levelStyle(reset.level))
              Text("\(title) リセット: \(date)")
            }
          }
          if let refusal = account.limit_observation.flatMap({ AIUsageRefusal($0, now: now) }) {
            refusalRows(refusal)
          }
          let groups = AIUsageManualResets.summarize(account.manual_resets ?? [], now: now)
          ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
            VStack(alignment: .leading, spacing: 2) {
              Text("週間枠の手動リセット \(group.countText)")
              // 合計が不明なら、ai-usage の TUI と同じく付与分ごとの期限を出さない。
              if group.showsDeadlines {
                ForEach(Array(group.deadlines.enumerated()), id: \.offset) { _, deadline in
                  deadlineRow(deadline)
                }
              }
            }
          }
        } else {
          Text(account.error ?? "利用枠を取得できませんでした。")
            .foregroundStyle(AIUsageColors.level(.critical, scheme: scheme, contrast: contrast))
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(16).textSelection(.enabled)
    }.frame(width: 380, height: 250)
  }

  /// Grok の 24 時間枠で拒否された記録。ai-usage の TUI と同じく、使用率は不明と書き、
  /// 拒否の経過と日時を黄、サーバーが返したトークン数を控えめな色にする。
  private func refusalRows(_ refusal: AIUsageRefusal) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text("24時間 (ローリング) · \(refusal.model): \(AIUsagePercent.unknownText)")
      VStack(alignment: .leading, spacing: 2) {
        Text("\(refusal.ageText) (\(AIUsageDate.dateTimeText(refusal.observedAt, now: now)))")
          .foregroundStyle(levelStyle(AIUsageRefusal.level))
        Text(refusal.tokensText).foregroundStyle(.secondary)
      }.padding(.leading, 12).font(.callout).monospacedDigit()
    }
  }

  private func levelStyle(_ level: AIUsageLevel?) -> AnyShapeStyle {
    level.map { AnyShapeStyle(AIUsageColors.level($0, scheme: scheme, contrast: contrast)) }
      ?? AnyShapeStyle(.secondary)
  }

  /// 付与分ごとの期限。ai-usage の TUI と同じく曜日付きで書き、期限の日時だけを残り 7 日未満で赤にする。
  private func deadlineRow(_ deadline: AIUsageResetGroup.Deadline) -> some View {
    HStack(spacing: 4) {
      Text("\(deadline.count)回").foregroundStyle(.secondary)
      if let expiry = deadline.expiry {
        Text("\(AIUsageDate.dateTimeText(expiry, now: now))まで")
          .foregroundStyle(
            AIUsageManualResets.isDeadlineUrgent(expiry, now: now)
              ? AnyShapeStyle(AIUsageColors.level(.critical, scheme: scheme, contrast: contrast))
              : AnyShapeStyle(.secondary))
      } else {
        Text("期限不明").foregroundStyle(.secondary)
      }
    }.padding(.leading, 12).font(.callout).monospacedDigit()
  }
}
