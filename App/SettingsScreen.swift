import SwiftUI

struct SettingsScreen: View {
    let store: DeliveryStore
    let today: Date
    @State private var nextMonth = false
    @State private var targets: [String: String] = [:]
    @State private var restDraft: Set<Int>?
    @State private var showSaved = false
    @FocusState private var targetFocused: Bool

    private let weekdays = ["日", "月", "火", "水", "木", "金", "土"]

    private var month: Date {
        let calendar = DeliveryCalendar.calendar
        let start = calendar.dateInterval(of: .month, for: today)?.start ?? today
        return calendar.date(byAdding: .month, value: nextMonth ? 1 : 0, to: start) ?? start
    }
    private var monthKey: String { DeliveryCalendar.monthKey(month) }
    private var target: Binding<String> {
        Binding(
            get: { targets[monthKey] ?? store.data.goals[monthKey].map { String($0) } ?? "" },
            set: { newValue in
                targets[monthKey] = newValue
                showSaved = false
            }
        )
    }
    private var restDays: Set<Int> { restDraft ?? store.data.restWeekdays }
    private func targetValue(_ text: String) -> Int? {
        guard let value = DeliveryRecord.parseCount(text), (1...DeliveryData.maximumGoal).contains(value) else {
            return nil
        }
        return value
    }
    private func validTarget(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || targetValue(text) != nil
    }
    private var valid: Bool { targets.values.allSatisfy(validTarget) }
    private var changed: Bool {
        targets.contains { store.data.goals[$0.key] != targetValue($0.value) } ||
            store.data.restWeekdays != restDays
    }

    var body: some View {
        DeliveryPage {
            DeliveryHeader(caption: "配完日誌", title: "設定")
            VStack(alignment: .leading, spacing: 11) {
                Text("宅急便の月目標").font(.headline).accessibilityAddTraits(.isHeader)
                Picker("目標を設定する月", selection: $nextMonth) {
                    Text("今月").tag(false)
                    Text("翌月").tag(true)
                }
                .pickerStyle(.segmented)
                HStack {
                    Text(DeliveryFormat.date(month, pattern: "M月末")).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 12)
                    TextField("未設定", text: target)
                        .keyboardType(.numberPad).focused($targetFocused)
                        .multilineTextAlignment(.trailing).monospacedDigit()
                        .font(.title3.weight(.bold))
                        .accessibilityLabel("宅急便の月目標")
                    Text("個").font(.subheadline)
                }
                .padding(12)
                .background(Palette.paper, in: .rect(cornerRadius: 10))
                if !validTarget(target.wrappedValue) {
                    Text("1〜\(DeliveryFormat.count(DeliveryData.maximumGoal))の整数を入力してください。")
                        .font(.footnote).foregroundStyle(Palette.accent)
                } else if !valid {
                    Text("別の月の目標に入力エラーがあります。")
                        .font(.footnote).foregroundStyle(Palette.accent)
                } else {
                    Text("空欄で保存すると、この月の目標を解除できます。")
                        .font(.footnote).foregroundStyle(Palette.muted)
                }
            }
            .padding(16)
            .background(Palette.surface, in: .rect(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 11) {
                Text("固定で休む曜日").font(.headline).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 38), spacing: 5)], spacing: 5) {
                    ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { weekday in
                        let selected = restDays.contains(weekday)
                        Button {
                            var days = restDays
                            if selected { days.remove(weekday) }
                            else { days.insert(weekday) }
                            restDraft = days
                            showSaved = false
                        } label: {
                            Text(weekdays[weekday - 1]).font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(selected ? Palette.cream : Palette.ink)
                                .background(selected ? Palette.button : Palette.paper, in: .rect(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(weekdays[weekday - 1])曜日")
                        .accessibilityValue(selected ? "固定休" : "稼働日")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                Text("臨時の休みや出勤は、履歴から日付ごとに変更できます。")
                    .font(.footnote).foregroundStyle(Palette.muted)
            }
            .padding(16)
            .background(Palette.surface, in: .rect(cornerRadius: 16))

            SaveButton(title: "設定を保存", enabled: valid && changed, action: save)
            if showSaved {
                Label("設定を保存しました", systemImage: "checkmark.circle")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.muted)
            }
            VStack(alignment: .leading, spacing: 9) {
                Text("配完単価").font(.headline)
                LabeledContent("宅急便", value: "\(DeliveryRecord.parcelRate)円／個")
                LabeledContent("ネコポス", value: "\(DeliveryRecord.mailRate)円／個")
            }
            .font(.subheadline)
            .padding(16)
            .background(Palette.surface, in: .rect(cornerRadius: 16))
        }
        .onChange(of: monthKey) { _, _ in
            showSaved = false
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("閉じる") { targetFocused = false }
                Button("保存", action: save).bold().disabled(!valid || !changed)
            }
        }
    }

    private func save() {
        guard valid && changed else { return }
        if store.update({ data in
            for (key, text) in targets { data.goals[key] = targetValue(text) }
            data.restWeekdays = restDays
        }) {
            targets = [:]
            restDraft = nil
            showSaved = true
            targetFocused = false
        }
    }
}
