import SwiftUI
import UIKit

enum Palette {
    static let paper = adaptive(0xF7F2E9, 0x102421)
    static let surface = adaptive(0xFFFCF6, 0x19322E)
    static let ink = adaptive(0x103532, 0xF4EEE4)
    static let muted = adaptive(0x50655C, 0xB8C8BF)
    static let line = adaptive(0xD4DACF, 0x3C544B)
    static let accent = adaptive(0x9C431B, 0xFFAD75)
    static let button = Color(red: 0.045, green: 0.32, blue: 0.29)
    static let cream = Color(red: 1, green: 0.96, blue: 0.88)

    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}

enum DeliveryFormat {
    static let japanese = Locale(identifier: "ja_JP")

    static func date(_ date: Date, pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = japanese
        formatter.calendar = DeliveryCalendar.calendar
        formatter.timeZone = DeliveryCalendar.calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    static func count(_ count: Int) -> String { count.formatted(.number.locale(japanese)) }
    static func yen(_ amount: Int) -> String { "\(count(amount))円" }
    static func average(_ amount: Double) -> String {
        amount.formatted(.number.precision(.fractionLength(0...1)).locale(japanese))
    }
}

struct DeliveryPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .frame(maxWidth: 520)
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.paper.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
    }
}

struct DeliveryHeader: View {
    let caption: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(caption).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.muted)
            Text(title).font(.largeTitle.weight(.heavy)).accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SunsetCard: View {
    let summary: DeliverySummary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 49.0

    var body: some View {
        let title = "今月の\(summary.focusCategoryName ?? "配完")"
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline.weight(.semibold))
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(DeliveryFormat.count(summary.focusCount))
                    .font(.system(size: numberSize, weight: .heavy)).monospacedDigit()
                    .contentTransition(.numericText())
                Text(summary.goal.map { "/ \(DeliveryFormat.count($0)) 個" } ?? "個")
                    .font(.headline).monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.45)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary.goal.map {
                "\(title) \(summary.focusCount)個、目標 \($0)個"
            } ?? "\(title) \(summary.focusCount)個")
            route
                .padding(.top, 15)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(19)
        .foregroundStyle(Palette.cream)
        .background {
            GeometryReader { geometry in
                Image("SunsetRoute").resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                LinearGradient(colors: [.black.opacity(0.35), .clear],
                               startPoint: .leading, endPoint: .trailing)
            }
        }
        .clipShape(.rect(cornerRadius: 24))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.42), value: summary.progress)
    }

    private var route: some View {
        GeometryReader { geometry in
            let progress = CGFloat(summary.progress)
            let vanWidth: CGFloat = 49
            ZStack(alignment: .bottomLeading) {
                Capsule().fill(.white.opacity(0.25)).frame(height: 4)
                Capsule().fill(Palette.cream).frame(width: geometry.size.width * progress, height: 4)
                Image("KeiVan").resizable().scaledToFit()
                    .frame(width: vanWidth, height: 29)
                    .padding(.bottom, 4)
                    .offset(x: max(0, geometry.size.width - vanWidth) * progress)
            }
        }
        .frame(height: 34)
    }
}

struct SaveButton: View {
    let title: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "tray.and.arrow.down")
                .font(.headline.weight(.bold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(enabled ? Palette.cream : Palette.muted)
                .background(enabled ? Palette.button : Palette.line, in: .rect(cornerRadius: 15))
        }
        .buttonStyle(SavePressStyle())
        .disabled(!enabled)
    }
}

private struct SavePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.10 : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(configuration.isPressed || reduceMotion ? nil : .easeOut(duration: 0.14),
                       value: configuration.isPressed)
    }
}

struct SaveConfirmation: View {
    let event: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dismissedEvent: UUID?

    private var displayDuration: Duration {
        #if DEBUG && targetEnvironment(simulator)
        // A hosted simulator can take several seconds to query the accessibility tree and capture a frame.
        if ProcessInfo.processInfo.environment["DELIVERYLOG_UI_TEST_SAVE_DURATION"] == "8" { return .seconds(8) }
        #endif
        return .seconds(2)
    }

    var body: some View {
        ZStack {
            if let event, event != dismissedEvent {
                Label("保存済み", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .foregroundStyle(Palette.cream)
                    .background(Palette.button, in: Capsule())
                    .shadow(color: .black.opacity(0.14), radius: 4, y: 2)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("保存済み")
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityIdentifier("saveConfirmation")
                    .id(event)
                    .transition(.opacity)
            }
        }
        .padding(.top, 6)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: event)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: dismissedEvent)
        .sensoryFeedback(.impact(weight: .light), trigger: event) { _, newEvent in newEvent != nil }
        .task(id: event) {
            guard let event, event != dismissedEvent else { return }
            if UIAccessibility.isVoiceOverRunning {
                AccessibilityNotification.Announcement("保存しました").post()
            }
            do { try await Task.sleep(for: displayDuration) } catch { return }
            dismissedEvent = event
        }
    }
}

struct LedgerRow: View {
    let title: String
    let count: Int?
    let revenue: Int?
    var archived = false

    var body: some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 3) {
                Text(count.map { "\(DeliveryFormat.count($0))個" } ?? "未入力")
                    .font(.subheadline.weight(.semibold))
                if let revenue {
                    Text(DeliveryFormat.yen(revenue)).font(.footnote).foregroundStyle(Palette.muted)
                }
            }.monospacedDigit()
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                if archived { Text("削除済み").font(.caption2).foregroundStyle(Palette.muted) }
            }
        }
        .foregroundStyle(Palette.ink)
        .accessibilityElement(children: .combine)
    }
}
