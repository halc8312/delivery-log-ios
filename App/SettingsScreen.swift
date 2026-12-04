import SwiftUI

struct SettingsScreen: View {
    let store: DeliveryStore
    let today: Date
    @State private var nextMonth = false
    @State private var targets: [GoalKey: String] = [:]
    @State private var restDraft: Set<Int>?
    @State private var categorySheet: CategorySheetItem?
    @FocusState private var targetFocused: Bool

    private let weekdays = ["日", "月", "火", "水", "木", "金", "土"]

    private var month: Date {
        let calendar = DeliveryCalendar.calendar
        let start = calendar.dateInterval(of: .month, for: today)?.start ?? today
        return calendar.date(byAdding: .month, value: nextMonth ? 1 : 0, to: start) ?? start
    }
    private var monthKey: String { DeliveryCalendar.monthKey(month) }
    private var categories: [DeliveryCategory] { store.data.activeCategories }

    private func target(for categoryID: String) -> Binding<String> {
        let key = GoalKey(categoryID: categoryID, month: monthKey)
        return Binding(
            get: { targets[key] ?? store.data.categoryGoals[categoryID]?[key.month].map { String($0) } ?? "" },
            set: { targets[key] = $0 }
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
        targets.contains { store.data.categoryGoals[$0.key.categoryID]?[$0.key.month] != targetValue($0.value) } ||
            store.data.restWeekdays != restDays
    }

    var body: some View {
        DeliveryPage {
            DeliveryHeader(caption: "配完日誌", title: "設定")
            if let focus = store.data.focusCategory {
                goalPanel(for: focus)
            } else {
                categoryPanel
            }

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
                .accessibilityIdentifier("settingsSave")
            if !categories.isEmpty {
                categoryPanel
            }
        }
        .sheet(item: $categorySheet) { item in
            CategoryEditor(store: store, item: item) { removedID in
                targets = targets.filter { $0.key.categoryID != removedID }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("閉じる") { targetFocused = false }
                Button("保存", action: save).bold().disabled(!valid || !changed)
                    .accessibilityIdentifier("keyboardSave")
            }
        }
    }

    private func goalPanel(for focus: DeliveryCategory) -> some View {
        let value = target(for: focus.id)
        return VStack(alignment: .leading, spacing: 11) {
            Text("\(focus.name)の月目標").font(.headline).accessibilityAddTraits(.isHeader)
            HStack {
                Text("進捗に表示する項目").font(.subheadline).foregroundStyle(Palette.muted)
                Spacer(minLength: 4)
                Picker("進捗に表示する項目", selection: Binding(
                    get: { focus.id },
                    set: { id in
                        guard id != store.data.focusCategoryID else { return }
                        targetFocused = false
                        store.update(confirmSave: true) { $0.focusCategoryID = id }
                    }
                )) {
                    ForEach(categories) { Text($0.name).tag($0.id) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .disabled(categories.count < 2)
                .accessibilityIdentifier("focusCategory")
            }

            Picker("目標を設定する月", selection: $nextMonth) {
                Text("今月").tag(false)
                Text("翌月").tag(true)
            }
            .pickerStyle(.segmented)
            HStack {
                Text(DeliveryFormat.date(month, pattern: "M月末")).font(.subheadline.weight(.semibold))
                Spacer(minLength: 12)
                TextField("未設定", text: value)
                    .keyboardType(.numberPad).focused($targetFocused)
                    .multilineTextAlignment(.trailing).monospacedDigit()
                    .font(.title3.weight(.bold))
                    .accessibilityLabel("\(focus.name)の月目標")
                    .accessibilityIdentifier("goalInput")
                Text("個").font(.subheadline)
            }
            .padding(12)
            .background(Palette.paper, in: .rect(cornerRadius: 10))
            if !validTarget(value.wrappedValue) {
                Text("1〜\(DeliveryFormat.count(DeliveryData.maximumGoal))の整数を入力してください。")
                    .font(.footnote).foregroundStyle(Palette.accent)
            } else if !valid {
                Text("別の項目または月の目標に入力エラーがあります。")
                    .font(.footnote).foregroundStyle(Palette.accent)
            } else {
                Text("空欄で保存すると、この月の目標を解除できます。")
                    .font(.footnote).foregroundStyle(Palette.muted)
            }
        }
        .padding(16)
        .background(Palette.surface, in: .rect(cornerRadius: 16))
    }

    private var categoryPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("記録項目").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(categories) { category in
                Button {
                    targetFocused = false
                    categorySheet = CategorySheetItem(category: category, isNew: false)
                } label: {
                    HStack(spacing: 12) {
                        Text(category.name).font(.subheadline.weight(.semibold))
                        Spacer(minLength: 4)
                        Text("\(DeliveryFormat.yen(category.unitRate))／個")
                            .foregroundStyle(Palette.muted)
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Palette.muted)
                    }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("editCategory-\(category.id)")
                Divider()
            }
            Button {
                targetFocused = false
                categorySheet = CategorySheetItem(category: DeliveryCategory(name: "", unitRate: 0), isNew: true)
            } label: {
                Label("項目を追加", systemImage: "plus.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("addCategory")
        }
        .padding(16)
        .background(Palette.surface, in: .rect(cornerRadius: 16))
    }

    private func save() {
        guard valid && changed else { return }
        if store.update(confirmSave: true, { data in
            for (key, text) in targets {
                var goals = data.categoryGoals[key.categoryID] ?? [:]
                goals[key.month] = targetValue(text)
                data.categoryGoals[key.categoryID] = goals.isEmpty ? nil : goals
            }
            data.restWeekdays = restDays
        }) {
            targets = [:]
            restDraft = nil
            targetFocused = false
        }
    }

    private struct GoalKey: Hashable {
        let categoryID: String
        let month: String
    }
}

private struct CategorySheetItem: Identifiable {
    let category: DeliveryCategory
    let isNew: Bool
    var id: String { category.id }
}

private struct CategoryEditor: View {
    @Environment(\.dismiss) private var dismiss
    let store: DeliveryStore
    let item: CategorySheetItem
    let didRemove: (String) -> Void
    @State private var name: String
    @State private var rateText: String
    @State private var confirmDelete = false
    @State private var failure: String?
    @FocusState private var focused: Field?

    private enum Field: Hashable { case name, rate }

    init(store: DeliveryStore, item: CategorySheetItem, didRemove: @escaping (String) -> Void) {
        self.store = store
        self.item = item
        self.didRemove = didRemove
        _name = State(initialValue: item.category.name)
        _rateText = State(initialValue: item.isNew ? "" : String(item.category.unitRate))
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var rate: Int? { DeliveryRecord.parseCount(rateText) }
    private var duplicateName: Bool {
        let normalized = DeliveryCategory.normalizedName(trimmedName)
        return store.data.activeCategories.contains { category in
            category.id != item.id && DeliveryCategory.normalizedName(category.name) == normalized
        }
    }
    private var validationMessage: String? {
        if trimmedName.count > DeliveryCategory.maximumNameLength {
            return "項目名は\(DeliveryCategory.maximumNameLength)文字まで入力できます。"
        }
        if trimmedName.unicodeScalars.contains(where: CharacterSet.newlines.contains) {
            return "項目名は1行で入力してください。"
        }
        if duplicateName { return "同じ名前の項目がすでにあります。" }
        if !rateText.isEmpty && (rate ?? Int.max) > DeliveryCategory.maximumRate {
            return "単価は0〜\(DeliveryFormat.count(DeliveryCategory.maximumRate))円で入力してください。"
        }
        return nil
    }
    private var canSave: Bool {
        guard let rate, !trimmedName.isEmpty, validationMessage == nil else { return false }
        return item.isNew || trimmedName != item.category.name || rate != item.category.unitRate
    }

    var body: some View {
        NavigationStack {
            DeliveryPage {
                VStack(alignment: .leading, spacing: 10) {
                    Text("項目名").font(.headline)
                    TextField("例：クール便", text: $name)
                        .font(.title3.weight(.semibold))
                        .submitLabel(.next).onSubmit { focused = .rate }
                        .focused($focused, equals: .name)
                        .accessibilityLabel("項目名")
                        .accessibilityIdentifier("categoryName")
                        .padding(12)
                        .background(Palette.paper, in: .rect(cornerRadius: 10))
                    Text("1個あたりの単価").font(.headline).padding(.top, 6)
                    HStack {
                        TextField("0", text: $rateText)
                            .font(.title3.weight(.semibold)).monospacedDigit()
                            .keyboardType(.numberPad).focused($focused, equals: .rate)
                            .accessibilityLabel("1個あたりの単価")
                            .accessibilityIdentifier("categoryRate")
                        Text("円").foregroundStyle(Palette.muted)
                    }
                    .padding(12)
                    .background(Palette.paper, in: .rect(cornerRadius: 10))
                    if let validationMessage {
                        Text(validationMessage).font(.footnote).foregroundStyle(Palette.accent)
                    } else if !item.isNew {
                        Text("記録済みの金額は、保存時の単価で計算されます。")
                            .font(.footnote).foregroundStyle(Palette.muted)
                    }
                }
                .padding(16)
                .background(Palette.surface, in: .rect(cornerRadius: 16))

                SaveButton(title: item.isNew ? "項目を追加" : "変更を保存", enabled: canSave, action: save)
                    .accessibilityIdentifier("categorySave")
                if !item.isNew {
                    Button("この項目を削除", role: .destructive) { confirmDelete = true }
                        .font(.subheadline).frame(minHeight: 44)
                        .accessibilityIdentifier("deleteCategory")
                }
            }
            .navigationTitle(item.isNew ? "項目を追加" : "項目を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("キーボードを閉じる") { focused = nil }
                    Button("保存", action: save).bold().disabled(!canSave)
                        .accessibilityIdentifier("categoryKeyboardSave")
                }
            }
            .alert("「\(item.category.name)」を削除しますか？", isPresented: $confirmDelete) {
                Button("キャンセル", role: .cancel) {}
                Button("削除", role: .destructive, action: remove)
            } message: {
                Text("入力欄から外れます。記録済みの個数と金額は履歴に残ります。")
            }
            .alert("保存できませんでした", isPresented: Binding(
                get: { failure != nil }, set: { if !$0 { failure = nil } }
            )) {
                Button("閉じる", role: .cancel) { failure = nil }
            } message: {
                Text(failure ?? "")
            }
        }
    }

    private func save() {
        guard let rate, canSave else { return }
        var category = item.category
        category.name = trimmedName
        category.unitRate = rate
        persist { data in
            if let index = data.categories.firstIndex(where: { $0.id == category.id }) {
                data.categories[index] = category
            } else {
                data.categories.append(category)
                if data.focusCategoryID == nil { data.focusCategoryID = category.id }
            }
        }
    }

    private func remove() {
        if persist({ $0.removeCategory(item.id) }) { didRemove(item.id) }
    }

    @discardableResult
    private func persist(_ change: (inout DeliveryData) -> Void) -> Bool {
        guard store.update(confirmSave: true, change) else {
            failure = store.saveError
            store.saveError = nil
            return false
        }
        dismiss()
        return true
    }
}
