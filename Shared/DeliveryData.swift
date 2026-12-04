import Foundation

enum DeliveryCalendar {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    static func dayKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func monthKey(_ date: Date) -> String {
        String(dayKey(date).prefix(7))
    }

    static func date(for dayKey: String) -> Date? {
        let parts = dayKey.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]),
              (1...9999).contains(year),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              self.dayKey(date) == dayKey else {
            return nil
        }
        return date
    }

    static func weekday(_ date: Date) -> Int {
        calendar.component(.weekday, from: date)
    }
}

struct DeliveryCategory: Codable, Equatable, Identifiable {
    static let parcelID = "parcel"
    static let mailID = "mail"
    static let maximumNameLength = 24
    static let maximumRate = 999_999
    fileprivate static let originalParcelRate = 182
    fileprivate static let originalMailRate = 50

    static let defaults = [
        DeliveryCategory(id: parcelID, name: "宅急便", unitRate: originalParcelRate),
        DeliveryCategory(id: mailID, name: "ネコポス", unitRate: originalMailRate)
    ]

    var id: String = UUID().uuidString
    var name: String
    var unitRate: Int
    var isArchived = false

    static func normalizedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "ja_JP"))
            .precomposedStringWithCanonicalMapping
    }

    fileprivate var isValid: Bool {
        (id == Self.parcelID || id == Self.mailID || UUID(uuidString: id) != nil) &&
            !Self.normalizedName(name).isEmpty &&
            name.count <= Self.maximumNameLength &&
            name.unicodeScalars.allSatisfy { !CharacterSet.newlines.contains($0) } &&
            (0...Self.maximumRate).contains(unitRate)
    }
}

struct DeliveryLine: Codable, Equatable {
    var count: Int
    var unitRate: Int

    var revenue: Int { count * unitRate }

    fileprivate var isValid: Bool {
        (0...DeliveryRecord.maximumCount).contains(count) &&
            (0...DeliveryCategory.maximumRate).contains(unitRate)
    }
}

struct DeliveryRecord: Codable, Equatable {
    static let maximumCount = 999_999

    var lines: [String: DeliveryLine]

    init(lines: [String: DeliveryLine]) {
        self.lines = lines
    }

    private enum CodingKeys: String, CodingKey {
        case lines, parcels, mail
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if values.contains(.lines) {
            lines = try values.decode([String: DeliveryLine].self, forKey: .lines)
        } else {
            let parcels = try values.decode(Int.self, forKey: .parcels)
            lines = [
                DeliveryCategory.parcelID: DeliveryLine(count: parcels, unitRate: DeliveryCategory.originalParcelRate)
            ]
            if let mail = try values.decodeIfPresent(Int.self, forKey: .mail) {
                lines[DeliveryCategory.mailID] = DeliveryLine(count: mail, unitRate: DeliveryCategory.originalMailRate)
            }
        }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(lines, forKey: .lines)
    }

    static func parseCount(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var value = 0
        for scalar in trimmed.unicodeScalars {
            let digit: Int
            switch scalar.value {
            case 48...57:
                digit = Int(scalar.value - 48)
            case 65_296...65_305:
                digit = Int(scalar.value - 65_296)
            default:
                return nil
            }
            value = value * 10 + digit
            guard value <= maximumCount else { return nil }
        }
        return value
    }

    fileprivate var isValid: Bool {
        !lines.isEmpty && lines.values.allSatisfy(\.isValid)
    }
}

struct DeliveryData: Codable, Equatable {
    static let maximumGoal = 999_999

    var records: [String: DeliveryRecord]
    var categoryGoals: [String: [String: Int]]
    var restWeekdays: Set<Int>
    var dayOverrides: [String: Bool]
    var categories: [DeliveryCategory]
    var focusCategoryID: String?

    var activeCategories: [DeliveryCategory] { categories.filter { !$0.isArchived } }
    var focusCategory: DeliveryCategory? {
        categories.first { !$0.isArchived && $0.id == focusCategoryID }
    }

    init(
        records: [String: DeliveryRecord] = [:],
        categoryGoals: [String: [String: Int]] = [:],
        restWeekdays: Set<Int> = [],
        dayOverrides: [String: Bool] = [:],
        categories: [DeliveryCategory] = DeliveryCategory.defaults,
        focusCategoryID: String? = DeliveryCategory.parcelID
    ) {
        self.records = records
        self.categoryGoals = categoryGoals
        self.restWeekdays = restWeekdays
        self.dayOverrides = dayOverrides
        self.categories = categories
        self.focusCategoryID = focusCategoryID
    }

    private enum CodingKeys: String, CodingKey {
        case records, categoryGoals, restWeekdays, dayOverrides, categories, focusCategoryID, goals
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        records = try values.decode([String: DeliveryRecord].self, forKey: .records)
        restWeekdays = try values.decode(Set<Int>.self, forKey: .restWeekdays)
        dayOverrides = try values.decode([String: Bool].self, forKey: .dayOverrides)

        if values.contains(.categories) {
            categories = try values.decode([DeliveryCategory].self, forKey: .categories)
            focusCategoryID = try values.decodeIfPresent(String.self, forKey: .focusCategoryID)
            categoryGoals = try values.decode([String: [String: Int]].self, forKey: .categoryGoals)
        } else {
            categories = DeliveryCategory.defaults
            focusCategoryID = DeliveryCategory.parcelID
            let goals = try values.decode([String: Int].self, forKey: .goals)
            categoryGoals = goals.isEmpty ? [:] : [DeliveryCategory.parcelID: goals]
        }

        try validate()
    }

    func encode(to encoder: Encoder) throws {
        try validate()
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(records, forKey: .records)
        try values.encode(categoryGoals, forKey: .categoryGoals)
        try values.encode(restWeekdays, forKey: .restWeekdays)
        try values.encode(dayOverrides, forKey: .dayOverrides)
        try values.encode(categories, forKey: .categories)
        try values.encodeIfPresent(focusCategoryID, forKey: .focusCategoryID)
    }

    mutating func removeCategory(_ id: String) {
        guard let index = categories.firstIndex(where: { $0.id == id && !$0.isArchived }) else { return }

        if categoryGoals[id]?.isEmpty == false || records.values.contains(where: { $0.lines[id] != nil }) {
            categories[index].isArchived = true
        } else {
            categories.remove(at: index)
            categoryGoals.removeValue(forKey: id)
        }
        if focusCategoryID == id {
            focusCategoryID = activeCategories.first?.id
        }
    }

    private func validate() throws {
        let ids = Set(categories.map(\.id))
        let normalizedIDs = Set(ids.map { $0.lowercased() })
        let activeNames = activeCategories.map { DeliveryCategory.normalizedName($0.name) }
        guard categories.allSatisfy(\.isValid),
              normalizedIDs.count == categories.count,
              Set(activeNames).count == activeNames.count,
              focusCategoryID == nil || focusCategory != nil,
              records.allSatisfy({
                  DeliveryCalendar.date(for: $0.key) != nil &&
                      $0.value.isValid && Set($0.value.lines.keys).isSubset(of: ids)
              }),
              categoryGoals.allSatisfy({ id, goals in
                  ids.contains(id) && goals.allSatisfy {
                      DeliveryCalendar.date(for: $0.key + "-01") != nil &&
                          (1...Self.maximumGoal).contains($0.value)
                  }
              }),
              restWeekdays.allSatisfy({ (1...7).contains($0) }),
              dayOverrides.keys.allSatisfy({ DeliveryCalendar.date(for: $0) != nil }) else {
            throw DeliveryStorageError.invalidData
        }
    }

    func isWorkday(_ date: Date) -> Bool {
        records[DeliveryCalendar.dayKey(date)] != nil || plannedWorkday(date)
    }

    func plannedWorkday(_ date: Date) -> Bool {
        dayOverrides[DeliveryCalendar.dayKey(date)] ??
            !restWeekdays.contains(DeliveryCalendar.weekday(date))
    }

    func summary(for month: Date, asOf: Date) -> DeliverySummary {
        let calendar = DeliveryCalendar.calendar
        let today = calendar.startOfDay(for: asOf)
        let focus = focusCategory
        let monthKey = DeliveryCalendar.monthKey(month)
        var summary = DeliverySummary(
            focusCategoryID: focus?.id,
            focusCategoryName: focus?.name,
            goal: focus.flatMap { categoryGoals[$0.id]?[monthKey] }
        )
        guard let interval = calendar.dateInterval(of: .month, for: month) else {
            return summary
        }

        var day = interval.start
        while day < interval.end {
            if day <= today, let record = records[DeliveryCalendar.dayKey(day)], record.isValid {
                for (id, line) in record.lines {
                    summary.totals[id, default: DeliveryLineTotal()].count += line.count
                    summary.totals[id, default: DeliveryLineTotal()].revenue += line.revenue
                }
                if let id = focus?.id, record.lines[id] != nil {
                    summary.recordedDays += 1
                }
            } else if day >= today && plannedWorkday(day) {
                summary.remainingWorkdays += 1
            }

            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else {
                break
            }
            day = nextDay
        }
        return summary
    }
}

struct DeliveryLineTotal: Equatable {
    var count = 0
    var revenue = 0
}

struct DeliverySummary: Equatable {
    var totals: [String: DeliveryLineTotal] = [:]
    var recordedDays = 0
    var remainingWorkdays = 0
    var focusCategoryID: String?
    var focusCategoryName: String?
    let goal: Int?

    var focusCount: Int {
        guard let focusCategoryID else { return 0 }
        return totals[focusCategoryID]?.count ?? 0
    }

    var average: Double? {
        guard recordedDays > 0 else { return nil }
        return Double(focusCount) / Double(recordedDays)
    }

    var remaining: Int? {
        guard let goal, goal > 0 else { return nil }
        return max(0, goal - focusCount)
    }

    var requiredPerDay: Int? {
        guard let remaining else { return nil }
        if remaining == 0 { return 0 }
        guard remainingWorkdays > 0 else { return nil }
        return (remaining + remainingWorkdays - 1) / remainingWorkdays
    }

    var progress: Double {
        guard let goal, goal > 0 else { return 0 }
        return min(1, Double(focusCount) / Double(goal))
    }

    var projectedCount: Int? {
        guard let average else { return nil }
        return Int((average * Double(remainingWorkdays)).rounded()) + focusCount
    }
}

enum DeliveryStorageError: LocalizedError {
    case groupUnavailable
    case invalidData

    var errorDescription: String? {
        switch self {
        case .groupUnavailable:
            return "配完日誌の保存先を開けません。"
        case .invalidData:
            return "配完日誌の記録に読み取れない内容があります。"
        }
    }
}

enum DeliveryStorage {
    static let groupIdentifier = "group.dev.deliverylog.personal"

    static func load() throws -> DeliveryData {
        let url = try storageURL()
        let contents: Data
        do {
            contents = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return DeliveryData()
        }
        guard let data = try? JSONDecoder().decode(DeliveryData.self, from: contents) else {
            throw DeliveryStorageError.invalidData
        }
        return data
    }

    static func save(_ data: DeliveryData) throws {
        let contents = try JSONEncoder().encode(data)
        let url = try storageURL()
        try contents.write(to: url, options: .atomic)
    }

    private static func storageURL() throws -> URL {
        #if os(iOS)
        if let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: groupIdentifier
        ) {
            return container.appendingPathComponent("delivery-log.json")
        }
        #endif
        throw DeliveryStorageError.groupUnavailable
    }
}
