import AppKit
import Foundation
import Testing

@testable import IgniteroCore

/// AI利用枠の色分けの規則。期待値は ai-usage (`Native/ai-usage/src/render/palette.rs`・
/// `reset.rs`・`manual_resets.rs`) のテストと同じ境界値で固定する。
@Suite("AI usage color rules")
struct AIUsageStyleTests {
  private static let now = Date(timeIntervalSince1970: 1_781_481_600)  // 2026-06-15T00:00:00Z

  private func reset(
    _ kind: String?, _ remaining: UInt64?, _ expiresAt: String?, paused: Bool? = false
  ) -> AIUsageReset {
    AIUsageReset(kind: kind, remaining: remaining, expires_at: expiresAt, paused: paused)
  }

  // MARK: 使用率

  @Test func usageLevelsEscalateAt60_80_90Percent() {
    let cases: [(Double, AIUsageLevel, Bool)] = [
      (0, .normal, false), (59.9, .normal, false),
      (60, .caution, false), (79.9, .caution, false),
      (80, .warning, true), (89.9, .warning, true),
      (90, .critical, true), (150, .critical, true),
      (.nan, .normal, false),
    ]
    for (percent, level, emphasized) in cases {
      #expect(AIUsageLevel.usage(percent) == level, "\(percent)")
      #expect(AIUsageLevel.usage(percent).isEmphasized == emphasized, "\(percent)")
    }
  }

  @Test func unknownUsageIsWrittenOutInsteadOfAnEmptyBar() {
    // ai-usage の `usage unknown` と同じく、消灯したバーや 0% に見える表示をせず文字で書く。
    // 一覧は measured が nil の枠にバーを描かない。
    for percent in [nil, .nan, .infinity, -.infinity] as [Double?] {
      #expect(AIUsagePercent.measured(percent) == nil, "\(String(describing: percent))")
      #expect(AIUsagePercent.text(percent) == "使用率不明", "\(String(describing: percent))")
    }
    // 明示の 0% は実測値として残す。
    #expect(AIUsagePercent.measured(0) == 0)
    #expect(AIUsagePercent.text(0) == "0%")
    #expect(AIUsagePercent.text(82) == "82%")
  }

  // MARK: リセットまでの残り時間

  @Test(arguments: AIUsagePeriod.allCases)
  func countdownThresholdsAreExclusive(period: AIUsagePeriod) {
    // しきい値ちょうどは余裕のある側。境界がずれると赤が 1 段早く/遅く出る。
    let th = period.countdownThresholds
    let cases: [(Int?, AIUsageLevel?)] = [
      (1, .critical), (th.critical - 1, .critical),
      (th.critical, .warning), (th.warning - 1, .warning),
      (th.warning, .caution), (th.caution - 1, .caution),
      (th.caution, .normal),
      (0, .normal), (-1, .normal),  // 期限到来は緑
      (nil, nil),  // 時刻不明は控えめな色
    ]
    for (seconds, level) in cases {
      #expect(
        AIUsageCountdown.level(remainingSeconds: seconds, period: period) == level,
        "\(period) \(String(describing: seconds))")
    }
  }

  @Test func countdownThresholdsMatchAIUsage() {
    let hour = 3_600
    let day = 86_400
    #expect(AIUsagePeriod.fiveHour.countdownThresholds == (hour, 2 * hour, 3 * hour))
    #expect(AIUsagePeriod.daily.countdownThresholds == (4 * hour, 8 * hour, 12 * hour))
    #expect(AIUsagePeriod.weekly.countdownThresholds == (day, 2 * day, 4 * day))
    #expect(AIUsagePeriod.monthly.countdownThresholds == (3 * day, 7 * day, 14 * day))
    // 同じ 2 日後でも、月次は危険域、週次は注意域。
    #expect(AIUsageCountdown.level(remainingSeconds: 2 * day, period: .monthly) == .critical)
    #expect(AIUsageCountdown.level(remainingSeconds: 2 * day, period: .weekly) == .caution)
  }

  @Test func periodComesFromKindAndFallsBackLikeLegacyCaches() {
    #expect(AIUsagePeriod.resolve(kind: "daily", isShortSlot: true, provider: "claude") == .daily)
    #expect(
      AIUsagePeriod.resolve(kind: "monthly", isShortSlot: false, provider: "claude") == .monthly)
    // kind を持たない旧キャッシュ: 短期枠は 5 時間、長期枠は PixelLab / Grok が月次。
    for provider in ["claude", "codex", "antigravity", "pixellab", "grok", "future"] {
      #expect(AIUsagePeriod.resolve(kind: nil, isShortSlot: true, provider: provider) == .fiveHour)
    }
    for provider in ["pixellab", "grok"] {
      #expect(AIUsagePeriod.resolve(kind: nil, isShortSlot: false, provider: provider) == .monthly)
    }
    for provider in ["claude", "codex", "antigravity", "future"] {
      #expect(AIUsagePeriod.resolve(kind: nil, isShortSlot: false, provider: provider) == .weekly)
    }
    // 未知の周期は推測しない。残り時間は出すが色は控えめにし、期限到来だけは緑にする。
    let unknown = AIUsagePeriod.resolve(kind: "quarterly", isShortSlot: false, provider: "claude")
    #expect(unknown == nil)
    #expect(AIUsageCountdown.level(remainingSeconds: 60, period: unknown) == nil)
    #expect(AIUsageCountdown.level(remainingSeconds: 0, period: unknown) == .normal)
  }

  @Test func remainingSecondsTruncateTowardZeroLikeChrono() {
    let now = Self.now
    #expect(AIUsageCountdown.remainingSeconds(until: now.addingTimeInterval(0.9), now: now) == 0)
    #expect(AIUsageCountdown.remainingSeconds(until: now.addingTimeInterval(-0.9), now: now) == 0)
    #expect(AIUsageCountdown.remainingSeconds(until: now.addingTimeInterval(1.5), now: now) == 1)
    // 極端な日時でも整数変換でトラップしない。
    #expect(AIUsageCountdown.remainingSeconds(until: .distantFuture, now: now) > 0)
    #expect(AIUsageCountdown.remainingSeconds(until: .distantPast, now: now) < 0)
  }

  @Test func countdownTextFloorsAndUsesDaysFromOneDay() {
    let cases: [(Int, String)] = [
      (-5, "リセット待ち"), (0, "リセット待ち"),
      (1, "あと1分未満"), (59, "あと1分未満"),
      (60, "あと1分"), (3_599, "あと59分"),
      (3_600, "あと1時間0分"), (86_399, "あと23時間59分"),
      (86_400, "あと1日0時間"), (4 * 86_400 - 1, "あと3日23時間"),
      (4 * 86_400, "あと4日0時間"),
    ]
    for (seconds, text) in cases {
      #expect(AIUsageCountdown.text(remainingSeconds: seconds) == text, "\(seconds)")
    }
    // 表記と色が食い違わない: 週次の「あと3日23時間」は黄、ちょうど 4 日から緑。
    #expect(AIUsageCountdown.level(remainingSeconds: 4 * 86_400 - 1, period: .weekly) == .caution)
    #expect(AIUsageCountdown.level(remainingSeconds: 4 * 86_400, period: .weekly) == .normal)
  }

  @Test func resetDateTakesTheColorOfTheCountdown() throws {
    // ai-usage の TUI と statusline の `--reset-at` と同じく、リセット日時は灰色ではなく残り時間と
    // 同じ段階で塗る。一覧の残り時間と詳細の日時は、どちらも AIUsageWindowReset.level を使う。
    let now = Self.now
    let day: TimeInterval = 86_400
    func reset(_ kind: String?, after seconds: TimeInterval, provider: String = "claude")
      -> AIUsageWindowReset?
    {
      let window = AIUsageWindow(
        kind: kind, used_percent: 10, resets_at: now.addingTimeInterval(seconds).formatted(.iso8601)
      )
      return AIUsageWindowReset(window: window, isShortSlot: false, provider: provider, now: now)
    }
    let cases: [(String?, TimeInterval, AIUsageLevel?)] = [
      ("weekly", 1, .critical), ("weekly", day - 1, .critical),
      ("weekly", day, .warning), ("weekly", 4 * day - 1, .caution), ("weekly", 4 * day, .normal),
      ("weekly", 0, .normal), ("weekly", -60, .normal),  // リセット時刻を過ぎた枠は緑
      ("monthly", 2 * day, .critical),
      ("quarterly", day, nil),  // 未知の周期は控えめな色
    ]
    for (kind, seconds, level) in cases {
      let window = try #require(reset(kind, after: seconds), "\(String(describing: kind))")
      #expect(window.level == level, "\(String(describing: kind)) \(seconds)")
      #expect(window.remainingSeconds == Int(seconds))
    }
    // kind の無い旧キャッシュは周期を補ってから決める (Grok の長期枠は月次)。
    #expect(reset(nil, after: 2 * day, provider: "grok")?.level == .critical)
    #expect(reset(nil, after: 2 * day)?.level == .caution)
    // 時刻を読めない枠は nil (「リセット時刻不明」と書く)。
    let unknown = AIUsageWindow(kind: "weekly", used_percent: 10, resets_at: "invalid")
    #expect(
      AIUsageWindowReset(window: unknown, isShortSlot: false, provider: "claude", now: now) == nil)
    // 残り時間と日時の表記。
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
    let window = try #require(reset("weekly", after: 4 * day - 1))
    #expect(window.countdownText == "あと3日23時間")
    #expect(window.dateText(now: now, calendar: calendar) == "06/19 金 08:59")
  }

  // MARK: 日時

  @Test func datesParseEveryRFC3339FormChronoWrites() throws {
    let base = 1_793_458_800.0  // 2026-10-31T15:00:00Z
    let cases: [(String, Double)] = [
      ("2026-10-31T15:00:00+00:00", base),
      ("2026-10-31T15:00:00Z", base),
      ("2026-10-31T15:00:00.5Z", base + 0.5),
      ("2026-10-31T15:00:00.123+00:00", base + 0.123),
      ("2026-10-31T15:00:00.123456789+00:00", base + 0.123457),
      ("2026-11-01T00:00:00+09:00", base),
    ]
    for (text, expected) in cases {
      let date = try #require(AIUsageDate.parse(text), "\(text)")
      #expect(abs(date.timeIntervalSince1970 - expected) < 0.001, "\(text)")
    }
    #expect(AIUsageDate.parse(nil) == nil)
    #expect(AIUsageDate.parse("invalid") == nil)
  }

  @Test func dateTimesCarryTheJapaneseWeekdayAndTheYearOnlyOutsideTheCurrentYear() throws {
    // ai-usage の `format_reset_at` と同じ。曜日はローカルの日付から求め、日付境界に近い時刻で
    // 月〜日を確かめる。年は TUI と同じく別の年だけ出す。
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
    let now = try #require(AIUsageDate.parse("2026-11-01T00:00:00+09:00"))
    let cases: [(String, String)] = [
      ("2026-11-02T00:10:00+09:00", "11/02 月 00:10"),
      ("2026-11-03T00:10:00+09:00", "11/03 火 00:10"),
      ("2026-11-04T00:10:00+09:00", "11/04 水 00:10"),
      ("2026-11-05T00:10:00+09:00", "11/05 木 00:10"),
      ("2026-11-06T00:10:00+09:00", "11/06 金 00:10"),
      ("2026-11-07T00:10:00+09:00", "11/07 土 00:10"),
      ("2026-11-08T00:10:00+09:00", "11/08 日 00:10"),
      // UTC では前日でも、表示はローカルの日付と曜日。時刻は 24 時制の 2 桁。
      ("2026-11-02T15:10:00Z", "11/03 火 00:10"),
      ("2026-11-03T21:05:00+09:00", "11/03 火 21:05"),
      ("2026-12-01T04:49:00+09:00", "12/01 火 04:49"),
      ("2027-12-01T04:49:00+09:00", "2027/12/01 水 04:49"),
    ]
    for (text, expected) in cases {
      let date = try #require(AIUsageDate.parse(text), "\(text)")
      #expect(AIUsageDate.dateTimeText(date, now: now, calendar: calendar) == expected, "\(text)")
    }
    // 利用者の暦が和暦などでも、年は西暦で数える (ai-usage の chrono と同じ)。
    #expect(AIUsageDate.calendar.identifier == .gregorian)
  }

  // MARK: 手動リセット

  @Test func deadlineIsUrgentOnlyBelowSevenDays() {
    let now = Self.now
    let week: TimeInterval = 7 * 86_400
    let cases: [(TimeInterval?, Bool)] = [
      (0.001, true), (week - 0.001, true),
      (week, false), (week + 0.001, false),
      (0, false), (-0.001, false), (nil, false),
    ]
    for (remaining, urgent) in cases {
      #expect(
        AIUsageManualResets.isDeadlineUrgent(remaining.map { now.addingTimeInterval($0) }, now: now)
          == urgent, "\(String(describing: remaining))")
    }
  }

  private func summarize(_ resets: [AIUsageReset], now: Date = Self.now) -> [AIUsageResetGroup] {
    AIUsageManualResets.summarize(resets, now: now)
  }

  private func nearest(_ resets: [AIUsageReset], now: Date = Self.now)
    -> AIUsageManualResets.NearestDeadline?
  {
    AIUsageManualResets.nearestDeadline(in: summarize(resets, now: now))
  }

  @Test func resetKindsMatchAIUsageAndOnlyFullAndWeeklyRestoreTheWeeklyWindow() {
    // ai-usage の `ResetKind::restores_weekly_window` と同じ。fable は Fable の使用量を週間上限の
    // 計算から外すだけで、週間枠そのものは回復しない。後の版が足した種類は other として読む。
    let cases: [(String?, AIUsageResetKind, Bool)] = [
      ("full", .full, true), ("fable", .fable, false), ("five_hour", .fiveHour, false),
      ("weekly", .weekly, true), ("other", .other, false),
      ("future_kind", .other, false), (nil, .other, false),
    ]
    for (raw, kind, restores) in cases {
      #expect(AIUsageResetKind(kind: raw) == kind, "\(String(describing: raw))")
      #expect(kind.restoresWeeklyWindow == restores, "\(kind)")
    }
    #expect(AIUsageResetKind.allCases.count == 5)
  }

  @Test func nothingIsShownWhenNoResetRemains() {
    // 0 回・描画の時点で失効した付与 (期限ちょうどを含む)・一時停止中の 0 回だけなら何も出さない。
    let cases: [[AIUsageReset]] = [
      [],
      [reset("full", 0, nil)],
      [
        reset("full", 0, nil), reset("weekly", 0, nil), reset("weekly", 2, "2026-06-15T00:00:00Z"),
        reset("full", 0, nil, paused: true),
      ],
    ]
    for resets in cases {
      #expect(summarize(resets).isEmpty)
      #expect(nearest(resets) == nil)
    }
    // 取得側が補う確定 0 回の full は、ほかの付与の回数を減らさない (statusline の `1 (?)`)。
    let mixed = [reset("full", 0, nil), reset("weekly", 1, nil)]
    #expect(summarize(mixed).map(\.countText) == ["1回"])
    #expect(nearest(mixed) == .init(expiry: nil))
    // 回数が不明なら、0 回と区別して出す (statusline の `?`)。
    let unknown = [reset("full", 0, nil), reset("weekly", nil, nil)]
    #expect(summarize(unknown).map(\.countText) == ["不明"])
    #expect(nearest(unknown) == nil)
  }

  @Test func onlyResetsThatRestoreTheWeeklyWindowAreShown() throws {
    // Fable・5 時間枠だけ・その他・未知の種類のリセットは、回数が残っていても不明でも出さない。
    let end = "2026-06-20T00:00:00Z"
    for kind in ["fable", "five_hour", "other", "future_kind"] {
      for remaining in [3, nil] as [UInt64?] {
        let resets = [reset(kind, remaining, end), reset(kind, remaining, end, paused: true)]
        #expect(summarize(resets).isEmpty, "\(kind) \(String(describing: remaining))")
      }
    }
    // 出さない付与の期限は、一覧の最も近い期限にも使わない。
    let resets = [
      reset("fable", 1, "2026-06-16T00:00:00Z"),
      reset("five_hour", 1, "2026-06-17T00:00:00Z"),
      reset("full", 1, "2026-06-25T00:00:00Z"),
    ]
    let later = try #require(AIUsageDate.parse("2026-06-25T00:00:00Z"))
    #expect(summarize(resets).map(\.countText) == ["1回"])
    #expect(nearest(resets) == .init(expiry: later))
  }

  @Test func fullAndWeeklyResetsReadTheSameWithoutKindNames() throws {
    // ai-usage のテストと同じ 2026-11-11 の実応答。同じ「One full limit reset」の付与が、5 時間枠を
    // 使っているアカウントでは full、使っていないアカウントでは weekly になり、Fable の付与も並ぶ。
    let now = try #require(AIUsageDate.parse("2026-11-11T02:00:00Z"))
    let end = "2026-12-10T22:00:00+00:00"
    let fableEnd = "2027-03-09T07:59:00+00:00"
    let expiry = try #require(AIUsageDate.parse(end))
    let idleFiveHour = [
      reset("weekly", 1, end), reset("fable", 1, fableEnd), reset("full", 0, nil),
    ]
    let activeFiveHour = [
      reset("full", 1, end), reset("fable", 1, fableEnd), reset("fable", 1, fableEnd),
      reset("fable", 1, fableEnd),
    ]
    for resets in [idleFiveHour, activeFiveHour] {
      let groups = summarize(resets, now: now)
      #expect(
        groups == [
          AIUsageResetGroup(paused: false, total: 1, deadlines: [.init(expiry: expiry, count: 1)])
        ])
      #expect(groups.map(\.countText) == ["1回"])
      #expect(nearest(resets, now: now) == .init(expiry: expiry))
    }
    // 期限が同じ完全リセットと週間枠だけのリセットは、1 つの期限にまとめて数える。
    let merged = summarize([reset("full", 1, end), reset("weekly", 2, end)], now: now)
    #expect(merged.map(\.countText) == ["3回"])
    #expect(merged.map(\.deadlines) == [[.init(expiry: expiry, count: 3)]])
    // 一時停止中の付与は合算せず、利用できる付与の後に置く。
    let mixed = summarize(
      [
        reset("weekly", 2, nil, paused: true), reset("other", 1, nil), reset("fable", 2, nil),
        reset("full", 1, nil), reset("five_hour", 1, nil),
      ], now: now)
    #expect(mixed.map(\.countText) == ["1回", "停止中 2回"])
    #expect(
      mixed.map(\.deadlines) == [[.init(expiry: nil, count: 1)], [.init(expiry: nil, count: 2)]])
  }

  @Test func expiredGrantsAreDroppedAndEachDeadlineIsKept() throws {
    let resets = [
      reset("full", 9, "2026-06-15T00:00:00Z"),  // ちょうど now に失効
      reset("full", 1, "2026-06-16T04:00:00Z"),
      reset("full", 2, "2026-06-20T05:00:00Z"),
      reset("weekly", 0, nil),
    ]
    // 失効した 9 回と、残りが 0 回の付与は数えない。
    let groups = summarize(resets)
    #expect(groups.map(\.countText) == ["3回"])
    let soon = try #require(AIUsageDate.parse("2026-06-16T04:00:00Z"))
    let later = try #require(AIUsageDate.parse("2026-06-20T05:00:00Z"))
    #expect(
      groups.map(\.deadlines) == [[.init(expiry: soon, count: 1), .init(expiry: later, count: 2)]])
    #expect(groups.map(\.showsDeadlines) == [true])
    // すべて失効したら、手動リセットの表示ごと省く。
    let after = try #require(AIUsageDate.parse("2026-06-21T00:00:00Z"))
    #expect(summarize(resets, now: after).isEmpty)
  }

  @Test func unknownCountsAndExpiriesDoNotMeanZero() throws {
    // 回数が不明な付与が 1 つでもあれば、既知の 2 回だけを合計にせず不明にする。詳細 (ai-usage の
    // table・TUI) は付与分ごとの期限を出さず、一覧 (statusline) は既知の期限を出す。
    let expiry = try #require(AIUsageDate.parse("2026-06-20T00:00:00Z"))
    let partly = [reset("full", 2, "2026-06-20T00:00:00Z"), reset("weekly", nil, nil)]
    #expect(summarize(partly).map(\.countText) == ["不明"])
    #expect(summarize(partly).map(\.showsDeadlines) == [false])
    #expect(nearest(partly) == .init(expiry: expiry))
    // 読めない期限は失効扱いにせず、回数を残して期限を不明にする。
    let invalid = [reset("weekly", 2, "invalid")]
    #expect(summarize(invalid).map(\.countText) == ["2回"])
    #expect(summarize(invalid).map(\.deadlines) == [[.init(expiry: nil, count: 2)]])
    #expect(nearest(invalid) == .init(expiry: nil))
  }

  @Test func countsSaturateInsteadOfOverflowing() {
    // 合計があふれたら、誤った回数を出さずに不明にする (statusline の `? (?)`)。
    let groups = summarize([reset("full", .max, nil), reset("weekly", 1, nil)])
    #expect(groups.map(\.countText) == ["不明"])
    #expect(groups.first?.total == nil)
    #expect(groups.first?.deadlines == [.init(expiry: nil, count: .max)])
    #expect(AIUsageManualResets.nearestDeadline(in: groups) == .init(expiry: nil))
  }

  @Test func pausedGrantsAreCountedSeparately() {
    let held = reset("full", 1, "2026-06-20T04:00:00Z", paused: true)
    // 利用できる付与が無くても、一時停止中の付与は別に数えて出す。
    #expect(summarize([held]).map(\.countText) == ["停止中 1回"])
    // 利用できる付与と並べるときは、合算せずに後ろへ置く。
    #expect(
      summarize([held, reset("weekly", 1, "2026-06-18T04:00:00Z")]).map(\.countText)
        == ["1回", "停止中 1回"])
    // 残回数 0 の停止中の付与分は出さず、回数が不明なら 0 回と区別して出す。
    #expect(summarize([reset("full", 0, nil, paused: true)]).isEmpty)
    #expect(summarize([reset("weekly", nil, nil, paused: true)]).map(\.countText) == ["停止中 不明"])
  }

  @Test func nearestDeadlineSumsFullAndWeeklyAndKeepsTheEarliestExpiry() throws {
    let resets = [
      reset("full", 2, "2026-06-20T04:00:00Z"),
      reset("weekly", 1, "2026-06-16T04:00:00Z"),
      reset("full", 1, "2026-06-18T04:00:00Z"),
      reset("full", 9, "2026-06-15T00:00:00Z"),
    ]
    let earliest = try #require(AIUsageDate.parse("2026-06-16T04:00:00Z"))
    #expect(summarize(resets).map(\.countText) == ["4回"])
    #expect(nearest(resets) == .init(expiry: earliest))
    // 最も近い期限の付与が失効したら、残った付与だけを数えて期限を選び直す。
    let after = try #require(AIUsageDate.parse("2026-06-17T00:00:00Z"))
    let next = try #require(AIUsageDate.parse("2026-06-18T04:00:00Z"))
    #expect(summarize(resets, now: after).map(\.countText) == ["3回"])
    #expect(nearest(resets, now: after) == .init(expiry: next))
  }

  @Test func nearestDeadlineUsesPausedGrantsOnlyWithoutAvailableOnes() throws {
    let held = reset("full", 1, "2026-06-16T04:00:00Z", paused: true)
    let available = reset("weekly", 2, "2026-06-20T04:00:00Z")
    let heldExpiry = try #require(AIUsageDate.parse("2026-06-16T04:00:00Z"))
    let availableExpiry = try #require(AIUsageDate.parse("2026-06-20T04:00:00Z"))
    // 一時停止中の付与の期限が近くても、利用できる付与の期限を出す。
    #expect(nearest([held, available]) == .init(expiry: availableExpiry))
    #expect(nearest([held]) == .init(expiry: heldExpiry))
    #expect(nearest([held, reset("full", 1, nil)]) == .init(expiry: nil))
    // 期限が分からない付与があっても、分かっている期限を出す。
    #expect(nearest([reset("full", 1, nil), available]) == .init(expiry: availableExpiry))
    // 回数だけが不明・残回数が 0 だけ・付与が無いときは期限を出さない。
    #expect(nearest([reset("full", nil, nil)]) == nil)
    #expect(nearest([reset("full", 0, nil)]) == nil)
    #expect(nearest([]) == nil)
  }

  @Test func shortDeadlineShowsTheYearOnlyOutsideTheCurrentYear() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
    let sameYear = try #require(AIUsageDate.parse("2026-08-01T12:00:00Z"))
    let nextYear = try #require(AIUsageDate.parse("2027-01-05T00:00:00Z"))
    #expect(
      AIUsageManualResets.shortDateText(sameYear, now: Self.now, calendar: calendar) == "08/01")
    #expect(
      AIUsageManualResets.shortDateText(nextYear, now: Self.now, calendar: calendar)
        == "2027/01/05")
  }

  // MARK: Grok の拒否の記録

  @Test func grokRefusalsAreShownOnlyWithinTwentyFourHours() {
    // ai-usage の `limit_observation_age` と同じく 0〜86400 秒の両端を含む。未来の記録・24 時間を
    // 過ぎた記録・読めない日時は出さない (出さなくなっても、使えるようになったとは書かない)。
    let now = Self.now
    func refusal(_ observedAt: String) -> AIUsageRefusal? {
      AIUsageRefusal(
        AIUsageLimitObservation(
          model: "grok-test", observed_at: observedAt, used_tokens: 120, limit_tokens: 100),
        now: now)
    }
    func ago(_ seconds: TimeInterval) -> String {
      now.addingTimeInterval(-seconds).formatted(.iso8601)
    }
    let cases: [(String, Int?)] = [
      (ago(0), 0), (ago(59), 59), (ago(3_600), 3_600), (ago(86_400), 86_400),
      (ago(86_401), nil), (ago(-1), nil), ("invalid", nil),
      // 1 秒未満のずれは chrono の `num_seconds` と同じく 0 方向へ切り捨てる。
      ("2026-06-15T00:00:00.5Z", 0), ("2026-06-14T00:00:00.5Z", 86_399),
    ]
    for (observedAt, age) in cases {
      #expect(refusal(observedAt)?.ageSeconds == age, "\(observedAt)")
    }
  }

  @Test func grokRefusalsReadAsPastEventsInCaution() throws {
    // `<1m` / `Nm` / `Nh` と同じく切り捨てで数える。
    let cases: [(Int, String)] = [
      (0, "たった今拒否"), (59, "たった今拒否"),
      (60, "1分前に拒否"), (3_599, "59分前に拒否"),
      (3_600, "1時間前に拒否"), (86_400, "24時間前に拒否"),
    ]
    for (seconds, text) in cases {
      #expect(AIUsageRefusal.ageText(seconds: seconds) == text, "\(seconds)")
    }
    // 拒否は過去の出来事なので、「いま制限中」と読める赤ではなく使用率の Caution と同じ黄
    // (ai-usage の REFUSAL)。太字にもしない。
    #expect(AIUsageRefusal.level == .caution)
    #expect(AIUsageRefusal.level != .critical)
    #expect(!AIUsageRefusal.level.isEmphasized)
    // トークン数は拒否のときにサーバーが返した値として添える。
    let observation = AIUsageLimitObservation(
      model: "grok-test", observed_at: Self.now.addingTimeInterval(-300).formatted(.iso8601),
      used_tokens: 615_636, limit_tokens: 600_000)
    let refusal = try #require(AIUsageRefusal(observation, now: Self.now))
    #expect(refusal.model == "grok-test")
    #expect(refusal.ageText == "5分前に拒否")
    #expect(refusal.tokensText == "サーバーの報告 615636/600000 トークン")
    #expect(refusal.observedAt == Self.now.addingTimeInterval(-300))
  }

  // MARK: プロバイダ

  @Test func providersUseAIUsageLabelsAndLogos() {
    let expected: [(String, String, String)] = [
      ("claude", "Claude", "claude"),
      ("codex", "Codex", "openai"),
      ("antigravity", "Antigravity", "antigravity"),
      ("pixellab", "PixelLab", "pixellab"),
      ("grok", "Grok", "grok"),
    ]
    #expect(AIUsageProvider.allCases.count == expected.count)
    for (raw, label, logo) in expected {
      let provider = AIUsageProvider(rawValue: raw)
      #expect(provider?.label == label)
      #expect(provider?.logoResourceName == logo)
    }
    #expect(AIUsageProvider.label(for: "future") == "Future")
  }

  // MARK: 色

  /// 文字は背景に対して 4.5:1 以上。実際のウィンドウ背景を外観ごとに解決して測る。
  /// コントラストを上げる設定の外観名は rawValue に "HighContrast" を含まないため、組で渡す。
  @Test(arguments: [
    (NSAppearance.Name.aqua, false), (.darkAqua, false),
    (.accessibilityHighContrastAqua, true), (.accessibilityHighContrastDarkAqua, true),
  ])
  @MainActor
  func levelColorsAreReadableOnTheWindowBackground(
    appearance: NSAppearance.Name, increased: Bool
  ) throws {
    let resolved = try #require(NSAppearance(named: appearance))
    let dark = resolved.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    var background = NSColor.white
    resolved.performAsCurrentDrawingAppearance {
      background = NSColor.windowBackgroundColor.usingColorSpace(.sRGB) ?? .white
    }
    for level in AIUsageLevel.allCases {
      let rgb = AIUsageColors.levelRGB(level, dark: dark, increasedContrast: increased)
      let ratio = Self.contrast(rgb, background)
      #expect(ratio >= 4.5, "\(appearance.rawValue) \(level) \(String(rgb, radix: 16)): \(ratio)")
    }
    // ブランドアイコン (図形) は 3:1 以上。前景色 (nil) は OS が保証する。
    for provider in AIUsageProvider.allCases {
      guard
        let rgb = AIUsageColors.markerRGB(provider, dark: dark, increasedContrast: increased)
      else { continue }
      let ratio = Self.contrast(rgb, background)
      #expect(ratio >= 3, "\(appearance.rawValue) \(provider) \(String(rgb, radix: 16)): \(ratio)")
    }
  }

  @Test func darkPaletteKeepsTheTerminalColorsOfAIUsage() {
    // xterm 256 色の 35・178・208。赤 (196 = #FF0000) だけは 4.5:1 に届かないため明るくする。
    #expect(AIUsageColors.levelRGB(.normal, dark: true, increasedContrast: false) == 0x00AF5F)
    #expect(AIUsageColors.levelRGB(.caution, dark: true, increasedContrast: false) == 0xD7AF00)
    #expect(AIUsageColors.levelRGB(.warning, dark: true, increasedContrast: false) == 0xFF8700)
    #expect(AIUsageColors.levelRGB(.critical, dark: true, increasedContrast: false) == 0xFF4D4D)
  }

  @Test func markersFollowAIUsageBrandColors() {
    #expect(AIUsageColors.markerRGB(.claude, dark: true, increasedContrast: false) == 0xD97757)
    #expect(AIUsageColors.markerRGB(.antigravity, dark: true, increasedContrast: false) == 0x4285F4)
    #expect(AIUsageColors.markerRGB(.pixellab, dark: true, increasedContrast: false) == 0x84CC16)
    // Codex と Grok は端末の白に当たる前景色。コントラストを上げる設定では全て前景色。
    for dark in [false, true] {
      #expect(AIUsageColors.markerRGB(.codex, dark: dark, increasedContrast: false) == nil)
      #expect(AIUsageColors.markerRGB(.grok, dark: dark, increasedContrast: false) == nil)
      for provider in AIUsageProvider.allCases {
        #expect(AIUsageColors.markerRGB(provider, dark: dark, increasedContrast: true) == nil)
      }
    }
  }

  private static func contrast(_ rgb: UInt32, _ background: NSColor) -> Double {
    func channel(_ value: Double) -> Double {
      value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
      0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }
    let foreground = luminance(
      Double((rgb >> 16) & 0xFF) / 255, Double((rgb >> 8) & 0xFF) / 255, Double(rgb & 0xFF) / 255)
    let back = luminance(
      background.redComponent, background.greenComponent, background.blueComponent)
    return (max(foreground, back) + 0.05) / (min(foreground, back) + 0.05)
  }
}
