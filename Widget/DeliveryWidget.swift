import SwiftUI
import WidgetKit

private struct DeliveryWidgetEntry: TimelineEntry {
    let date: Date
    let categoryName: String?
    let focusCount: Int?
    let goal: Int?
    let progress: Double
    let paceLabel: String
    let paceCount: Int?
    let status: String?
    var destination = "today"

    static func example(at date: Date) -> Self {
        Self(
            date: date, categoryName: "配達", focusCount: 1_180, goal: 2_000, progress: 0.59,
            paceLabel: "今日の目安", paceCount: 103, status: nil
        )
    }

    static func read(_ data: DeliveryData?, at date: Date) -> Self {
        guard let data else {
            return Self(
                date: date, categoryName: nil, focusCount: nil, goal: nil, progress: 0,
                paceLabel: "読み込めません", paceCount: nil, status: "アプリを開く"
            )
        }

        let summary = data.summary(for: date, asOf: date)
        guard let categoryName = summary.focusCategoryName else {
            return Self(
                date: date, categoryName: nil, focusCount: nil, goal: nil, progress: 0,
                paceLabel: "記録項目を追加", paceCount: nil, status: "設定を開く", destination: "settings"
            )
        }

        let saved = data.records[DeliveryCalendar.dayKey(date)] != nil
        let isRestDay = !data.plannedWorkday(date)
        let status = saved ? "今日の記録済み" : isRestDay ? "今日は休み" : nil
        let paceLabel: String
        let paceCount: Int?

        if summary.goal == nil {
            paceLabel = "月の目標は未設定"
            paceCount = nil
        } else if summary.remaining == 0 {
            paceLabel = "月の目標を達成"
            paceCount = nil
        } else if summary.remainingWorkdays == 0 {
            paceLabel = "残り稼働日なし"
            paceCount = nil
        } else {
            paceLabel = saved || isRestDay ? "次の稼働日の目安" : "今日の目安"
            paceCount = summary.requiredPerDay
        }

        return Self(
            date: date, categoryName: categoryName, focusCount: summary.focusCount, goal: summary.goal,
            progress: summary.progress, paceLabel: paceLabel, paceCount: paceCount, status: status
        )
    }
}

private struct DeliveryWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> DeliveryWidgetEntry {
        .example(at: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (DeliveryWidgetEntry) -> Void) {
        completion(context.isPreview ? .example(at: .now) : .read(try? DeliveryStorage.load(), at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DeliveryWidgetEntry>) -> Void) {
        let now = Date.now
        let data = try? DeliveryStorage.load()
        let calendar = DeliveryCalendar.calendar
        let today = calendar.startOfDay(for: now)
        let current = DeliveryWidgetEntry.read(data, at: now)

        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let dayAfter = calendar.date(byAdding: .day, value: 1, to: tomorrow) else {
            completion(Timeline(entries: [current], policy: .after(now.addingTimeInterval(3_600))))
            return
        }

        // Supplying tomorrow's entry lets WidgetKit switch at midnight without a content reload.
        completion(Timeline(entries: [current, .read(data, at: tomorrow)], policy: .after(dayAfter)))
    }
}

private struct DeliveryWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DeliveryWidgetEntry

    private let ivory = Color(red: 0.99, green: 0.96, blue: 0.88)
    private let peach = Color(red: 1, green: 0.74, blue: 0.44)
    private let teal = Color(red: 0.025, green: 0.17, blue: 0.17)

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if entry.categoryName == nil {
                emptyState
            } else if family == .systemMedium {
                HStack(alignment: .top, spacing: 22) {
                    totals
                    Spacer(minLength: 0)
                    pace
                }
            } else {
                totals
                if entry.goal == nil { Spacer(minLength: 2) }
                pace
            }
            if entry.goal != nil {
                Spacer(minLength: 1)
                route
            } else if family == .systemMedium {
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(ivory)
        .containerBackground(for: .widget) {
            teal.overlay {
                GeometryReader { geometry in
                    Image("SunsetRoute")
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
                .opacity(family == .systemMedium ? 0.58 : 0.27)
            }
            .overlay {
                LinearGradient(
                    colors: [teal.opacity(0.94), teal.opacity(0.32)],
                    startPoint: .leading, endPoint: .trailing
                )
            }
        }
        .widgetURL(URL(string: "deliverylog://\(entry.destination)"))
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("配完日誌")
                .font(.caption.weight(.semibold))
            Text(entry.paceLabel)
                .font(.callout.weight(.bold))
            if let status = entry.status {
                Label(status, systemImage: "arrow.up.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(peach)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var totals: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let name = entry.categoryName {
                Text("今月の\(name)")
                    .font(.caption.weight(.semibold))
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(entry.focusCount?.formatted() ?? "—")
                    .font(.system(size: family == .systemMedium ? 34 : 25, weight: .bold))
                    .monospacedDigit()
                    .layoutPriority(1)
                    .widgetAccentable()
                if family == .systemSmall, let goal = entry.goal {
                    Text("/ \(goal.formatted())個")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(ivory.opacity(0.85))
                        .accessibilityLabel("目標 \(goal.formatted())個")
                } else if entry.focusCount != nil {
                    Text("個")
                        .font(.caption2.weight(.semibold))
                }
            }
            if family == .systemMedium, let goal = entry.goal {
                Text("目標 \(goal.formatted())個")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(ivory.opacity(0.85))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .accessibilityElement(children: .combine)
    }

    private var pace: some View {
        VStack(alignment: .leading, spacing: 2) {
            if family == .systemMedium, let status = entry.status {
                Text(status)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(ivory.opacity(0.85))
            }
            Text(entry.paceLabel)
                .font(.caption.weight(entry.paceCount == nil ? .bold : .semibold))
                .foregroundStyle(peach)
            if let count = entry.paceCount {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(count.formatted())
                        .font(.system(size: family == .systemMedium ? 30 : 21, weight: .bold))
                        .monospacedDigit()
                        .widgetAccentable()
                    Text("個")
                        .font(.caption2.weight(.semibold))
                    if family == .systemSmall, let status = entry.status {
                        Text(status)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(ivory.opacity(0.85))
                            .padding(.leading, 2)
                    }
                }
            }
            if family == .systemSmall, entry.paceCount == nil, let status = entry.status {
                Text(status)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(ivory.opacity(0.85))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .accessibilityElement(children: .combine)
    }

    private var route: some View {
        GeometryReader { geometry in
            let vanWidth: CGFloat = family == .systemMedium ? 27 : 21
            let progress = CGFloat(min(max(entry.progress, 0), 1))
            let length = geometry.size.width
            ZStack(alignment: .bottomLeading) {
                Capsule()
                    .fill(ivory.opacity(0.28))
                    .frame(height: 3)
                Capsule()
                    .fill(peach)
                    .frame(width: length * progress, height: 3)
                    .widgetAccentable()
                Image("KeiVan")
                    .resizable()
                    .scaledToFit()
                    .frame(width: vanWidth, height: 17, alignment: .bottom)
                    .padding(.bottom, 3)
                    .offset(x: max(length - vanWidth, 0) * progress)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}

@main
struct DeliveryProgressWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DeliveryProgressWidget", provider: DeliveryWidgetProvider()) { entry in
            DeliveryWidgetView(entry: entry)
        }
        .configurationDisplayName("配完日誌")
        .description("集計項目の月間配完数と、次の目安を確認できます。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
