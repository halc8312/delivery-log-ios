import SwiftUI

struct HistoryScreen: View {
    let store: DeliveryStore
    let today: Date
    @State private var selection: Date?
    @State private var selectedDay: SelectedDay?

    private var calendar: Calendar { DeliveryCalendar.calendar }
    private var thisMonth: Date { calendar.dateInterval(of: .month, for: today)?.start ?? today }
    private var month: Date { selection ?? thisMonth }
    private var summary: DeliverySummary { store.data.summary(for: month, asOf: today) }

    var body: some View {
        DeliveryPage {
            DeliveryHeader(caption: "月末締め", title: "配完履歴")
            monthSelector
            monthlyLedger
            if month == thisMonth {
                PacePanel(summary: summary, title: "月末までの必要ペース")
            }
            calendarPanel
        }
        .sheet(item: $selectedDay) { item in
            DaySheet(store: store, date: item.date, today: today)
        }
    }

    private var monthSelector: some View {
        HStack {
            monthButton(icon: "chevron.left", label: "前の月", offset: -1)
            Spacer(minLength: 8)
            Text(DeliveryFormat.date(month, pattern: "yyyy年M月"))
                .font(.title3.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            monthButton(icon: "chevron.right", label: "次の月", offset: 1)
                .disabled(month >= thisMonth)
        }
    }

    private func monthButton(icon: String, label: String, offset: Int) -> some View {
        Button {
            guard let next = calendar.date(byAdding: .month, value: offset, to: month) else { return }
            selection = next == thisMonth ? nil : next
        } label: {
            Image(systemName: icon).font(.subheadline.bold())
                .frame(width: 44, height: 44)
                .background(Palette.surface, in: Circle())
        }
        .accessibilityLabel(label)
    }

    private var monthlyLedger: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("月の実績").font(.headline)
            LedgerRow(title: "宅急便", count: summary.parcelCount, revenue: summary.parcelRevenue)
            Divider()
            LedgerRow(title: "ネコポス", count: summary.mailCount, revenue: summary.mailRevenue)

            if month < thisMonth, let goal = summary.goal {
                Divider()
                LabeledContent("宅急便の月目標", value: "\(DeliveryFormat.count(goal))個")
                    .font(.subheadline)
            }
            if month < thisMonth, let average = summary.average {
                LabeledContent("宅急便の稼働日平均", value: "\(DeliveryFormat.average(average))個")
                    .font(.subheadline)
            }
            if month == thisMonth, let projected = summary.projectedParcels {
                Divider()
                LabeledContent("宅急便の月末見込み", value: "\(DeliveryFormat.count(projected))個")
                    .font(.subheadline)
            }
        }
        .padding(16)
        .background(Palette.surface, in: .rect(cornerRadius: 16))
    }

    private var calendarPanel: some View {
        let weekdays = ["月", "火", "水", "木", "金", "土", "日"]
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 2), count: 7)
        let leading = (calendar.component(.weekday, from: month) + 5) % 7
        let days = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
        return VStack(alignment: .leading, spacing: 9) {
            Text("稼働カレンダー").font(.headline)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(weekdays, id: \.self) { day in
                    Text(day).font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
                        .accessibilityHidden(true)
                }
                ForEach(0..<leading, id: \.self) { _ in Color.clear.frame(height: 1) }
                ForEach(0..<days, id: \.self) { offset in
                    if let date = calendar.date(byAdding: .day, value: offset, to: month) {
                        dayCell(date, number: offset + 1)
                    }
                }
            }
            Text("日付をタップして記録や稼働予定を変更")
                .font(.caption).foregroundStyle(Palette.muted)
        }
        .padding(12)
        .background(Palette.surface, in: .rect(cornerRadius: 16))
    }

    private func dayCell(_ date: Date, number: Int) -> some View {
        let record = store.data.records[DeliveryCalendar.dayKey(date)]
        let isWorking = store.data.isWorkday(date)
        let isToday = calendar.isDate(date, inSameDayAs: today)
        let caption = record.map { DeliveryFormat.count($0.parcels) } ?? (isWorking ? "・" : "休")
        return Button { selectedDay = SelectedDay(date: date) } label: {
            VStack(spacing: 3) {
                Text("\(number)").font(.subheadline.weight(isToday ? .heavy : .medium))
                Text(caption).font(.caption2.weight(.semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.55)
                    .foregroundStyle(record == nil ? Palette.muted : Palette.accent)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(record == nil ? Color.clear : Palette.paper, in: .rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(isToday ? Palette.accent : .clear) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(DeliveryFormat.date(date, pattern: "M月d日（E）"))
        .accessibilityValue(record.map { "宅急便\($0.parcels)個" } ?? (isWorking ? "記録なし" : "休み"))
        .accessibilityIdentifier("day-\(DeliveryCalendar.dayKey(date))")
    }
}

private struct SelectedDay: Identifiable {
    let date: Date
    var id: String { DeliveryCalendar.dayKey(date) }
}

private struct DaySheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: DeliveryStore
    let date: Date
    let today: Date
    @State private var confirmDelete = false
    @State private var failure: String?

    private var key: String { DeliveryCalendar.dayKey(date) }
    private var entry: DeliveryRecord? { store.data.records[key] }
    private var schedule: Int {
        guard let override = store.data.dayOverrides[key] else { return 0 }
        return override ? 1 : 2
    }

    var body: some View {
        NavigationStack {
            DeliveryPage {
                DeliveryHeader(caption: DeliveryFormat.date(date, pattern: "yyyy年"), title: DeliveryFormat.date(date, pattern: "M月d日（E）"))
                if date <= today {
                    RecordEditor(record: entry, saveTitle: "この日の記録を保存") { record in
                        if store.update(confirmSave: true, { $0.records[key] = record }) { dismiss() }
                        else { takeSaveError() }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("この日の稼働予定").font(.headline)
                    Picker("この日の稼働予定", selection: Binding(
                        get: { schedule }, set: { value in
                            if !store.update({ $0.dayOverrides[key] = value == 0 ? nil : value == 1 }) {
                                takeSaveError()
                            }
                        }
                    )) {
                        Text("固定休に従う").tag(0)
                        Text("出勤").tag(1)
                        Text("休み").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                if entry != nil {
                    Button("この日の記録を削除", role: .destructive) { confirmDelete = true }
                        .font(.subheadline)
                        .frame(minHeight: 44)
                }
            }
            .navigationTitle("日別の記録")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } }
            }
            .confirmationDialog("この日の配完記録を削除しますか？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("記録を削除", role: .destructive) {
                    if store.update({ $0.records[key] = nil }) { dismiss() }
                    else { takeSaveError() }
                }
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

    private func takeSaveError() {
        failure = store.saveError
        store.saveError = nil
    }
}
