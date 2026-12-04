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

    var body: some View {
        DeliveryPage {
            DeliveryHeader(caption: DeliveryFormat.date(today, pattern: "M月d日（E）"), title: "今日の記録")
            Button(action: showHistory) { SunsetCard(summary: summary) }
                .buttonStyle(.plain)
                .accessibilityHint("履歴を開く")

            if record == nil || isEditing {
                if !store.data.plannedWorkday(today) {
                    Label("今日は休みの予定です", systemImage: "moon")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
                }
                RecordEditor(
                    record: record, saveTitle: "今日の記録を保存", focusRequest: focusRequest,
                    autoFocus: isEditing, cancel: record == nil ? nil : { isEditing = false }
                ) { entry in
                    if store.update(confirmSave: true, { $0.records[dayKey] = entry }) {
                        isEditing = false
                    }
                }
                PacePanel(summary: summary, title: "月末までの必要ペース", setGoal: showSettings)
            } else if let record {
                PacePanel(summary: summary, title: "次の稼働日からの目安", setGoal: showSettings)
                VStack(alignment: .leading, spacing: 10) {
                    Text("今日の実績").font(.headline).accessibilityAddTraits(.isHeader)
                    LedgerRow(title: "宅急便", count: record.parcels, revenue: record.parcelRevenue)
                    Divider()
                    LedgerRow(title: "ネコポス", count: record.mail,
                              revenue: record.mail.map { _ in record.mailRevenue })
                }
                .padding(16)
                .background(Palette.surface, in: .rect(cornerRadius: 16))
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
                        Label("宅急便の月目標を設定", systemImage: "target")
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
            if let average = summary.average {
                Divider().padding(.vertical, 2)
                LabeledContent("宅急便の稼働日平均", value: "\(DeliveryFormat.average(average))個")
                    .font(.subheadline).monospacedDigit().foregroundStyle(Palette.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: .rect(cornerRadius: 16))
    }
}

struct RecordEditor: View {
    enum Field: Hashable { case parcels, mail }

    @Environment(\.dynamicTypeSize) private var typeSize
    let saveTitle: String
    let focusRequest: Int
    let autoFocus: Bool
    let cancel: (() -> Void)?
    let save: (DeliveryRecord) -> Void
    @State private var parcels: String
    @State private var mail: String
    @FocusState private var focused: Field?

    init(record: DeliveryRecord?, saveTitle: String, focusRequest: Int = 0, autoFocus: Bool = false,
         cancel: (() -> Void)? = nil, save: @escaping (DeliveryRecord) -> Void) {
        self.saveTitle = saveTitle
        self.focusRequest = focusRequest
        self.autoFocus = autoFocus
        self.cancel = cancel
        self.save = save
        _parcels = State(initialValue: record.map { String($0.parcels) } ?? "")
        _mail = State(initialValue: record?.mail.map { String($0) } ?? "")
    }

    private var mailIsBlank: Bool { mail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var mailCount: Int? { DeliveryRecord.parseCount(mail) }
    private var parcelCount: Int? { DeliveryRecord.parseCount(parcels) }
    private var canSave: Bool { parcelCount != nil && (mailIsBlank || mailCount != nil) }

    var body: some View {
        VStack(spacing: 12) {
            countField("宅急便", value: $parcels, parsed: parcelCount, rate: DeliveryRecord.parcelRate, field: .parcels)
            countField("ネコポス", value: $mail, parsed: mailCount, rate: DeliveryRecord.mailRate, field: .mail)
            if (!parcels.isEmpty && parcelCount == nil) || (!mailIsBlank && mailCount == nil) {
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
                if focused == .parcels {
                    Button("ネコポスへ") { focused = .mail }
                }
                Spacer()
                Button("閉じる") { focused = nil }
                Button("保存", action: commit).bold().disabled(!canSave)
                    .accessibilityIdentifier("keyboardSave")
            }
        }
        .onChange(of: focusRequest, initial: true) { _, request in
            if request > 0 || autoFocus { focused = .parcels }
        }
    }

    private func countField(_ title: String, value: Binding<String>, parsed: Int?, rate: Int, field: Field) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            fieldCaption(title, rate: rate, optional: field == .mail)
                .frame(maxWidth: .infinity, alignment: .leading)
            numberField(value: value, field: field, revenue: parsed.map { $0 * rate })
                .frame(minWidth: 125, maxWidth: typeSize.isAccessibilitySize ? .infinity : 190)
        }
    }

    private func fieldCaption(_ title: String, rate: Int, optional: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.bold))
            Text(optional ? "1個 \(rate)円 ・ 任意" : "1個 \(rate)円")
                .font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
        }
    }

    private func numberField(value: Binding<String>, field: Field, revenue: Int?) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField("—", text: value)
                    .keyboardType(.numberPad).focused($focused, equals: field)
                    .font(.system(.title, design: .rounded).weight(.bold)).monospacedDigit()
                    .accessibilityLabel(field == .mail ? "ネコポスの配完個数、任意" : "宅急便の配完個数")
                    .accessibilityIdentifier(field == .mail ? "mailInput" : "parcelInput")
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
                .strokeBorder(focused == field ? Palette.accent : Palette.line, lineWidth: focused == field ? 2 : 1)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle()).onTapGesture { focused = field }
    }

    private func commit() {
        guard let parcelCount, canSave else { return }
        focused = nil
        save(DeliveryRecord(parcels: parcelCount, mail: mailCount))
    }
}
