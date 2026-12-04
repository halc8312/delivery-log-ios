import SwiftUI
import Observation
import WidgetKit

@main
struct DeliveryLogApp: App {
    var body: some Scene {
        WindowGroup { DeliveryHome() }
    }
}

enum DeliveryTab: Hashable {
    case today, history, settings
}

struct DeliveryHome: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = DeliveryStore()
    @State private var tab: DeliveryTab = .today
    @State private var today = DeliveryCalendar.calendar.startOfDay(for: .now)
    @State private var focusRequest = 0

    var body: some View {
        Group {
            if let loadError = store.loadError {
                ContentUnavailableView {
                    Label("記録を開けません", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text(loadError)
                } actions: {
                    Button("もう一度読み込む") { store.reload() }.buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.paper)
            } else {
                TabView(selection: $tab) {
                    NavigationStack {
                        TodayScreen(store: store, today: today, focusRequest: focusRequest,
                                    showHistory: { tab = .history }, showSettings: { tab = .settings })
                            .toolbar(.hidden, for: .navigationBar)
                    }
                        .id(DeliveryCalendar.dayKey(today))
                        .tabItem { Label("今日", systemImage: "calendar") }.tag(DeliveryTab.today)
                    HistoryScreen(store: store, today: today)
                        .tabItem { Label("履歴", systemImage: "list.bullet.rectangle") }.tag(DeliveryTab.history)
                    NavigationStack {
                        SettingsScreen(store: store, today: today).toolbar(.hidden, for: .navigationBar)
                    }
                        .tabItem { Label("設定", systemImage: "gearshape") }.tag(DeliveryTab.settings)
                }
            }
        }
        .overlay(alignment: .top) { SaveConfirmation(event: store.saveConfirmation) }
        .tint(Palette.accent)
        .environment(\.calendar, DeliveryCalendar.calendar)
        .environment(\.timeZone, DeliveryCalendar.calendar.timeZone)
        .environment(\.locale, DeliveryFormat.japanese)
        .onOpenURL { url in
            guard url.scheme == "deliverylog" else { return }
            if url.host == "settings" {
                tab = .settings
                return
            }
            guard url.host == "today" else { return }
            refreshDate()
            tab = .today
            focusRequest += 1
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { refreshDate() } }
        .task {
            while !Task.isCancelled {
                let now = Date.now
                guard let midnight = DeliveryCalendar.calendar.dateInterval(of: .day, for: now)?.end else { break }
                do { try await Task.sleep(for: .seconds(max(1, midnight.timeIntervalSince(now)))) }
                catch { break }
                refreshDate()
            }
        }
        .alert("保存できませんでした", isPresented: Binding(
            get: { store.saveError != nil }, set: { if !$0 { store.saveError = nil } }
        )) {
            Button("閉じる", role: .cancel) { store.saveError = nil }
        } message: {
            Text(store.saveError ?? "")
        }
    }

    private func refreshDate() {
        let day = DeliveryCalendar.calendar.startOfDay(for: .now)
        if today != day {
            focusRequest = 0
            today = day
        }
    }
}

@MainActor @Observable
final class DeliveryStore {
    private(set) var data = DeliveryData()
    private(set) var loadError: String?
    private(set) var saveConfirmation: UUID?
    var saveError: String?

    init() { reload() }

    func reload() {
        do {
            data = try DeliveryStorage.load()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    @discardableResult
    func update(confirmSave: Bool = false, _ change: (inout DeliveryData) -> Void) -> Bool {
        var updated = data
        change(&updated)
        do {
            try DeliveryStorage.save(updated)
            data = updated
            if confirmSave { saveConfirmation = UUID() }
            WidgetCenter.shared.reloadTimelines(ofKind: "DeliveryProgressWidget")
            return true
        } catch {
            saveConfirmation = nil
            saveError = error.localizedDescription
            return false
        }
    }
}
