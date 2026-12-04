import SwiftUI

struct TodayScreen: View {
    let store: DeliveryStore
    let today: Date
    let focusRequest: Int
    let showHistory: () -> Void
    let showSettings: () -> Void
    @State private var isEditing = false

    private var dayKey: String { DeliveryCalendar.dayKey(today) }
    private var record: DeliveryRecord? { store.data.records[dayKey] }
    private var summary: DeliverySummary { store.data.summary(for: today, asOf: today) }
    private var categories: [DeliveryCategory] { store.data.activeCategories }

    var body: some View {
        DeliveryPage {
            DeliveryHeader(caption: DeliveryFormat.date(today, pattern: "M月d日（E）"), title: "今日の記録")
            if summary.focusCategoryName != nil {
                Button(action: showHistory) { SunsetCard(summary: summary) }
                    .buttonStyle(.plain)
                    .accessibilityHint("履歴を開く")
            }

            if categories.isEmpty {
                Button(action: showSettings) {
                    Label("設定で記録項目を追加", systemImage: "plus.circle")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Palette.surface, in: .rect(cornerRadius: 15))
                }
                if let record { actuals(record) }
            } else if record == nil || isEditing {
                if !store.data.plannedWorkday(today) {
                    Label("今日は休みの予定です", systemImage: "moon")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
                }
                RecordEditor(
                    record: record, categories: categories, preferredCategoryID: store.data.focusCategoryID,
                    saveTitle: "今日の記録を保存", focusRequest: focusRequest,
                    autoFocus: isEditing && categories.count == 1,
                    cancel: record == nil ? nil : { isEditing = false }
                ) { entry in
                    if store.update(confirmSave: true, { $0.records[dayKey] = entry }) {
                        isEditing = false
                    }
                }
                PacePanel(summary: summary, title: "月末までの必要ペース", setGoal: showSettings)
            } else if let record {
                PacePanel(summary: summary, title: "次の稼働日からの目安", setGoal: showSettings)
                actuals(record)
                Button { isEditing = true } label: {
                    Label("記録を編集", systemImage: "pencil")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(Palette.line) }
                }
                .buttonStyle(.plain)
            }
        }
        .onChange(of: focusRequest, initial: true) { _, request in
            if request > 0 { isEditing = true }
        }
    }

    private func actuals(_ record: DeliveryRecord) -> some View {
        let shown = store.data.categories.filter { !$0.isArchived || record.lines[$0.id] != nil }
        return VStack(alignment: .leading, spacing: 10) {
            Text("今日の実績").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(shown) { category in
                if category.id != shown.first?.id { Divider() }
                let line = record.lines[category.id]
                LedgerRow(title: category.name, count: line?.count, revenue: line?.revenue,
                          archived: category.isArchived)
                    .accessibilityIdentifier("ledger-\(category.id)")
            }
        }
        .padding(16)
        .background(Palette.surface, in: .rect(cornerRadius: 16))
    }
}

struct PacePanel: View {
    let summary: DeliverySummary
    let title: String
    var setGoal: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            if summary.goal == nil {
                if let setGoal {
                    Button(action: setGoal) {
                        Label("\(summary.focusCategoryName ?? "配完")の月目標を設定", systemImage: "target")
                            .font(.subheadline.weight(.semibold))
                            .padding(.vertical, 7)
                    }
                } else {
                    Text("月目標は未設定").font(.subheadline).foregroundStyle(Palette.muted)
                }
            } else if summary.remaining == 0 {
                Label("月目標を達成", systemImage: "flag.checkered")
                    .font(.title3.weight(.bold)).foregroundStyle(Palette.accent)
            } else {
                if let perDay = summary.requiredPerDay {
                    Text("\(DeliveryFormat.count(perDay)) 個／日")
                        .font(.system(.title, design: .rounded).weight(.heavy))
                        .monospacedDigit()
                }
                Text("残り\(summary.remainingWorkdays)稼働日 ・ あと\(DeliveryFormat.count(summary.remaining ?? 0))個")
                    .font(.subheadline).foregroundStyle(Palette.muted)
            }
            if let average = summary.average, let categoryName = summary.focusCategoryName {
                Divider().padding(.vertical, 2)
                LabeledContent("\(categoryName)の稼働日平均", value: "\(DeliveryFormat.average(average))個")
                    .font(.subheadline).monospacedDigit().foregroundStyle(Palette.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: .rect(cornerRadius: 16))
    }
}

struct RecordEditor: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let record: DeliveryRecord?
    let categories: [DeliveryCategory]
    let preferredCategoryID: String?
    let saveTitle: String
    let focusRequest: Int
    let autoFocus: Bool
    let cancel: (() -> Void)?
    let save: (DeliveryRecord) -> Void
    @State private var drafts: [String: String] = [:]
    @FocusState private var focused: String?

    init(record: DeliveryRecord?, categories: [DeliveryCategory], preferredCategoryID: String?,
         saveTitle: String, focusRequest: Int = 0, autoFocus: Bool = false,
         cancel: (() -> Void)? = nil, save: @escaping (DeliveryRecord) -> Void) {
        self.record = record
        self.categories = categories
        self.preferredCategoryID = preferredCategoryID
        self.saveTitle = saveTitle
        self.focusRequest = focusRequest
        self.autoFocus = autoFocus
        self.cancel = cancel
        self.save = save
    }

    private func text(for id: String) -> String {
        drafts[id] ?? record?.lines[id].map { String($0.count) } ?? ""
    }

    private var hasInvalidCount: Bool {
        categories.contains { category in
            let value = text(for: category.id).trimmingCharacters(in: .whitespacesAndNewlines)
            return !value.isEmpty && DeliveryRecord.parseCount(value) == nil
        }
    }

    private var lines: [String: DeliveryLine] {
        var lines = record?.lines ?? [:]
        for category in categories {
            lines[category.id] = DeliveryRecord.parseCount(text(for: category.id)).map { count in
                DeliveryLine(count: count, unitRate: rate(for: category))
            }
        }
        return lines
    }

    private var canSave: Bool { !hasInvalidCount && !lines.isEmpty }

    private var nextCategoryID: String? {
        guard let focused, let index = categories.firstIndex(where: { $0.id == focused }) else { return nil }
        return categories.dropFirst(index + 1).first?.id
    }

    var body: some View {
        VStack(spacing: 12) {
            ForEach(categories) { category in
                countField(category)
            }
            if hasInvalidCount {
                Text("0〜\(DeliveryFormat.count(DeliveryRecord.maximumCount))の整数を入力してください。")
                    .font(.footnote).foregroundStyle(Palette.accent)
            }
            SaveButton(title: saveTitle, enabled: canSave, action: commit)
                .accessibilityIdentifier("recordSave")
            if let cancel {
                Button("キャンセル", action: cancel)
                    .font(.subheadline).frame(minHeight: 44)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if let nextCategoryID {
                    Button("次の項目へ") { focused = nextCategoryID }
                }
                Spacer()
                Button("閉じる") { focused = nil }
                Button("保存", action: commit).bold().disabled(!canSave)
                    .accessibilityIdentifier("keyboardSave")
            }
        }
        .onChange(of: focusRequest, initial: true) { _, request in
            if request > 0 || autoFocus { focused = preferredCategoryID ?? categories.first?.id }
        }
    }

    private func rate(for category: DeliveryCategory) -> Int {
        record?.lines[category.id]?.unitRate ?? category.unitRate
    }

    private func countField(_ category: DeliveryCategory) -> some View {
        let id = category.id
        let value = Binding(get: { text(for: id) }, set: { drafts[id] = $0 })
        let unitRate = rate(for: category)
        let revenue = DeliveryRecord.parseCount(value.wrappedValue).map { $0 * unitRate }
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(category.name).font(.title3.weight(.bold))
                Text("1個 \(DeliveryFormat.yen(unitRate))")
                    .font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            numberField(value: value, category: category, revenue: revenue)
                .frame(minWidth: 125, maxWidth: typeSize.isAccessibilitySize ? .infinity : 190)
        }
    }

    private func inputIdentifier(for id: String) -> String {
        switch id {
        case DeliveryCategory.parcelID: "parcelInput"
        case DeliveryCategory.mailID: "mailInput"
        default: "categoryInput-\(id)"
        }
    }

    private func numberField(value: Binding<String>, category: DeliveryCategory, revenue: Int?) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField("—", text: value)
                    .keyboardType(.numberPad).focused($focused, equals: category.id)
                    .font(.system(.title, design: .rounded).weight(.bold)).monospacedDigit()
                    .accessibilityLabel("\(category.name)の配完個数")
                    .accessibilityIdentifier(inputIdentifier(for: category.id))
                Text("個").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
            }
            Text(revenue.map { DeliveryFormat.yen($0) } ?? "0円")
                .font(.caption2.weight(.semibold)).monospacedDigit()
                .foregroundStyle(Palette.muted)
                .opacity(revenue == nil ? 0 : 1)
                .accessibilityHidden(revenue == nil)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(minHeight: 69)
        .background(Palette.surface, in: .rect(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13)
                .strokeBorder(focused == category.id ? Palette.accent : Palette.line,
                              lineWidth: focused == category.id ? 2 : 1)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle()).onTapGesture { focused = category.id }
    }

    private func commit() {
        guard canSave else { return }
        focused = nil
        save(DeliveryRecord(lines: lines))
    }
}
