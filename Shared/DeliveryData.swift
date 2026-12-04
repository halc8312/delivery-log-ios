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

struct DeliveryRecord: Codable, Equatable {
    static let parcelRate = 182
    static let mailRate = 50
    static let maximumCount = 999_999

    var parcels: Int
    var mail: Int?

    var parcelRevenue: Int { parcels * Self.parcelRate }
    var mailRevenue: Int { (mail ?? 0) * Self.mailRate }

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
        (0...Self.maximumCount).contains(parcels) &&
            (0...Self.maximumCount).contains(mail ?? 0)
    }
}

struct DeliveryData: Codable, Equatable {
    static let maximumGoal = 999_999

    var records: [String: DeliveryRecord] = [:]
    var goals: [String: Int] = [:]
    var restWeekdays: Set<Int> = []
    var dayOverrides: [String: Bool] = [:]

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
        var summary = DeliverySummary(goal: goals[DeliveryCalendar.monthKey(month)])
        guard let interval = calendar.dateInterval(of: .month, for: month) else {
            return summary
        }

        var day = interval.start
        while day < interval.end {
            if day <= today, let record = records[DeliveryCalendar.dayKey(day)], record.isValid {
                summary.parcelCount += record.parcels
                summary.mailCount += record.mail ?? 0
                summary.recordedDays += 1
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

struct DeliverySummary: Equatable {
    var parcelCount = 0
    var mailCount = 0
    var recordedDays = 0
    var remainingWorkdays = 0
    let goal: Int?

    var parcelRevenue: Int { parcelCount * DeliveryRecord.parcelRate }
    var mailRevenue: Int { mailCount * DeliveryRecord.mailRate }

    var average: Double? {
        guard recordedDays > 0 else { return nil }
        return Double(parcelCount) / Double(recordedDays)
    }

    var remaining: Int? {
        guard let goal, goal > 0 else { return nil }
        return max(0, goal - parcelCount)
    }

    var requiredPerDay: Int? {
        guard let remaining else { return nil }
        if remaining == 0 { return 0 }
        guard remainingWorkdays > 0 else { return nil }
        return (remaining + remainingWorkdays - 1) / remainingWorkdays
    }

    var progress: Double {
        guard let goal, goal > 0 else { return 0 }
        return min(1, Double(parcelCount) / Double(goal))
    }

    var projectedParcels: Int? {
        guard let average else { return nil }
        return Int((average * Double(remainingWorkdays)).rounded()) + parcelCount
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
        try validate(data)
        return data
    }

    static func save(_ data: DeliveryData) throws {
        try validate(data)
        let url = try storageURL()
        let contents = try JSONEncoder().encode(data)
        try contents.write(to: url, options: .atomic)
    }

    private static func validate(_ data: DeliveryData) throws {
        guard data.records.allSatisfy({ DeliveryCalendar.date(for: $0.key) != nil && $0.value.isValid }),
              data.goals.allSatisfy({
                  DeliveryCalendar.date(for: $0.key + "-01") != nil &&
                      (1...DeliveryData.maximumGoal).contains($0.value)
              }),
              data.restWeekdays.allSatisfy({ (1...7).contains($0) }),
              data.dayOverrides.keys.allSatisfy({ DeliveryCalendar.date(for: $0) != nil }) else {
            throw DeliveryStorageError.invalidData
        }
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
