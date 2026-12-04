import Foundation
import XCTest
@testable import DeliveryLog

final class DeliveryDataTests: XCTestCase {
    private let parcelID = DeliveryCategory.parcelID
    private let mailID = DeliveryCategory.mailID

    func testSeparateTotalsAndAverageAcrossRecordedDays() throws {
        let today = try date("2026-12-16")
        let data = DeliveryData(records: [
            "2026-11-30": record(parcels: 400, mail: 30),
            "2026-12-01": record(parcels: 101, mail: 8),
            "2026-12-02": record(parcels: 0),
            "2026-12-17": record(parcels: 500, mail: 1)
        ])

        let summary = data.summary(for: today, asOf: today)

        XCTAssertEqual(summary.focusCount, 101)
        XCTAssertEqual(summary.totals[parcelID], DeliveryLineTotal(count: 101, revenue: 18_382))
        XCTAssertEqual(summary.totals[mailID], DeliveryLineTotal(count: 8, revenue: 400))
        XCTAssertEqual(summary.recordedDays, 2)
        XCTAssertEqual(summary.average, 50.5)
        XCTAssertNil(summary.goal)
        XCTAssertNil(summary.requiredPerDay)
    }

    func testWorkdayPaceChangesWhenTodayIsRecordedOrScheduleChanges() throws {
        let today = try date("2026-12-28")
        let month = "2026-12"
        var data = DeliveryData(
            records: ["2026-12-25": record(parcels: 100, mail: 900)],
            categoryGoals: [parcelID: [month: 441]],
            restWeekdays: [4]
        )

        var summary = data.summary(for: today, asOf: today)
        XCTAssertEqual(summary.remaining, 341)
        XCTAssertEqual(summary.remainingWorkdays, 3)
        XCTAssertEqual(summary.requiredPerDay, 114)

        data.records["2026-12-28"] = record(parcels: 120)
        summary = data.summary(for: today, asOf: today)
        XCTAssertEqual(summary.remaining, 221)
        XCTAssertEqual(summary.remainingWorkdays, 2)
        XCTAssertEqual(summary.requiredPerDay, 111)
        XCTAssertEqual(summary.projectedCount, 440)

        data.dayOverrides["2026-12-29"] = false
        data.dayOverrides["2026-12-30"] = true
        XCTAssertEqual(data.summary(for: today, asOf: today).remainingWorkdays, 2)

        data.dayOverrides["2026-12-31"] = false
        data.categoryGoals[parcelID]?[month] = 350
        summary = data.summary(for: today, asOf: today)
        XCTAssertEqual(summary.remaining, 130)
        XCTAssertEqual(summary.remainingWorkdays, 1)
        XCTAssertEqual(summary.requiredPerDay, 130)
    }

    func testSummaryHandlesClosedMonthAndReachedGoal() throws {
        let month = try date("2026-11-01")
        let today = try date("2026-12-01")
        var data = DeliveryData(
            records: ["2026-11-30": record(parcels: 100, mail: 50)],
            categoryGoals: [parcelID: ["2026-11": 110]]
        )
        var summary = data.summary(for: month, asOf: today)
        XCTAssertEqual(summary.remaining, 10)
        XCTAssertEqual(summary.remainingWorkdays, 0)
        XCTAssertNil(summary.requiredPerDay)

        data.categoryGoals[parcelID]?["2026-11"] = 80
        summary = data.summary(for: month, asOf: today)
        XCTAssertEqual(summary.remaining, 0)
        XCTAssertEqual(summary.requiredPerDay, 0)
        XCTAssertEqual(summary.progress, 1)
    }

    func testLocalCalendarAndInputValidation() throws {
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-31T15:00:00Z"))
        XCTAssertEqual(DeliveryCalendar.dayKey(instant), "2027-01-01")
        XCTAssertEqual(DeliveryCalendar.monthKey(instant), "2027-01")
        XCTAssertNil(DeliveryCalendar.date(for: "2026-02-29"))
        XCTAssertNil(DeliveryCalendar.date(for: "2026-12-1"))
        XCTAssertNotNil(DeliveryCalendar.date(for: "2028-02-29"))

        XCTAssertEqual(DeliveryRecord.parseCount(" ０１２ "), 12)
        XCTAssertEqual(DeliveryRecord.parseCount("0"), 0)
        XCTAssertEqual(DeliveryRecord.parseCount("999999"), DeliveryRecord.maximumCount)
        XCTAssertNil(DeliveryRecord.parseCount(""))
        XCTAssertNil(DeliveryRecord.parseCount("1000000"))
        XCTAssertNil(DeliveryRecord.parseCount("-2"))
        XCTAssertNil(DeliveryRecord.parseCount("1.5"))
    }

    func testRecordedDayTakesPrecedenceOverScheduledRest() throws {
        let today = try date("2026-12-16")
        let data = DeliveryData(
            records: ["2026-12-16": record(parcels: 0)],
            restWeekdays: [DeliveryCalendar.weekday(today)]
        )

        XCTAssertTrue(data.isWorkday(today))
        XCTAssertFalse(data.plannedWorkday(today))
        XCTAssertEqual(data.summary(for: today, asOf: today).average, 0)
    }

    func testOriginalFileMigratesWithoutChangingMeaningOrRevenue() throws {
        let legacyJSON = """
        {
          "records": {
            "2026-12-01": {"parcels": 10},
            "2026-12-02": {"parcels": 0, "mail": 0},
            "2026-12-03": {"parcels": 15, "mail": 2}
          },
          "goals": {"2026-12": 100},
          "restWeekdays": [1],
          "dayOverrides": {"2026-12-25": false}
        }
        """
        let migrated = try JSONDecoder().decode(DeliveryData.self, from: Data(legacyJSON.utf8))
        let today = try date("2026-12-03")

        XCTAssertEqual(migrated.activeCategories, DeliveryCategory.defaults)
        XCTAssertEqual(migrated.focusCategoryID, parcelID)
        XCTAssertEqual(migrated.categoryGoals, [parcelID: ["2026-12": 100]])
        XCTAssertEqual(migrated.restWeekdays, [1])
        XCTAssertEqual(migrated.dayOverrides, ["2026-12-25": false])
        XCTAssertNil(migrated.records["2026-12-01"]?.lines[mailID])
        XCTAssertEqual(migrated.records["2026-12-02"]?.lines[mailID], DeliveryLine(count: 0, unitRate: 50))

        let summary = migrated.summary(for: today, asOf: today)
        XCTAssertEqual(summary.totals[parcelID], DeliveryLineTotal(count: 25, revenue: 4_550))
        XCTAssertEqual(summary.totals[mailID], DeliveryLineTotal(count: 2, revenue: 100))
        XCTAssertEqual(summary.goal, 100)
        let data = try JSONEncoder().encode(migrated)
        XCTAssertEqual(try JSONDecoder().decode(DeliveryData.self, from: data), migrated)
    }

    func testRenamingAndChangingPriceKeepSavedRatesAndCategoryGoals() throws {
        let today = try date("2026-12-16")
        var express = DeliveryCategory(name: "速達", unitRate: 250)
        var data = DeliveryData(
            records: ["2026-12-15": DeliveryRecord(lines: [
                express.id: DeliveryLine(count: 3, unitRate: express.unitRate)
            ])],
            categoryGoals: [parcelID: ["2026-12": 100], express.id: ["2026-12": 20]],
            categories: DeliveryCategory.defaults + [express]
        )
        express.name = "特急便"
        express.unitRate = 300
        data.categories[2] = express
        data.records["2026-12-16"] = DeliveryRecord(lines: [
            express.id: DeliveryLine(count: 4, unitRate: express.unitRate)
        ])

        var summary = data.summary(for: today, asOf: today)
        XCTAssertEqual(summary.focusCount, 0)
        XCTAssertEqual(summary.recordedDays, 0)
        XCTAssertEqual(summary.goal, 100)
        XCTAssertEqual(summary.remainingWorkdays, 15)
        XCTAssertEqual(summary.totals[express.id], DeliveryLineTotal(count: 7, revenue: 1_950))

        data.focusCategoryID = express.id
        summary = data.summary(for: today, asOf: today)
        XCTAssertEqual(summary.focusCategoryName, "特急便")
        XCTAssertEqual(summary.focusCount, 7)
        XCTAssertEqual(summary.recordedDays, 2)
        XCTAssertEqual(summary.average, 3.5)
        XCTAssertEqual(summary.goal, 20)
        XCTAssertEqual(summary.remaining, 13)
    }

    func testCategoryRemovalPreservesHistoryAndFallsBackToActiveCategory() throws {
        let today = try date("2026-12-16")
        let unused = DeliveryCategory(name: "予備", unitRate: 25)
        var data = DeliveryData(
            records: ["2026-12-16": record(parcels: 10)],
            categoryGoals: [mailID: ["2026-12": 12]],
            categories: DeliveryCategory.defaults + [unused]
        )

        data.removeCategory(unused.id)
        XCTAssertFalse(data.categories.contains(unused))
        XCTAssertEqual(data.focusCategoryID, parcelID)

        data.removeCategory(parcelID)
        XCTAssertTrue(try XCTUnwrap(data.categories.first { $0.id == parcelID }).isArchived)
        XCTAssertEqual(data.focusCategoryID, mailID)
        XCTAssertEqual(data.summary(for: today, asOf: today).totals[parcelID]?.revenue, 1_820)

        data.removeCategory(mailID)
        XCTAssertTrue(try XCTUnwrap(data.categories.first { $0.id == mailID }).isArchived)
        XCTAssertEqual(data.categoryGoals[mailID]?["2026-12"], 12)
        XCTAssertTrue(data.activeCategories.isEmpty)
        XCTAssertNil(data.focusCategoryID)
        XCTAssertNoThrow(try JSONEncoder().encode(data))
    }

    func testRejectsInvalidCategoryReferencesAndDuplicateActiveNames() {
        let unknown = DeliveryCategory(name: "仮", unitRate: 3)
        let duplicate = DeliveryCategory(name: " ﾈｺﾎﾟｽ ", unitRate: 25)
        let unresolved = DeliveryData(records: [
            "2026-12-16": DeliveryRecord(lines: [unknown.id: DeliveryLine(count: 8, unitRate: 3)])
        ])
        XCTAssertThrowsError(try JSONEncoder().encode(unresolved))
        XCTAssertThrowsError(try JSONEncoder().encode(
            DeliveryData(categories: DeliveryCategory.defaults + [duplicate])
        ))
    }

    #if os(iOS)
    @MainActor
    func testRejectedSaveKeepsDataAndShowsNoSuccessCue() async {
        let store = DeliveryStore()
        let original = store.data
        let invalid = record(parcels: 10)

        let saved = store.update(confirmSave: true) { data in
            data.records["invalid-date"] = invalid
        }

        XCTAssertFalse(saved)
        XCTAssertEqual(store.data, original)
        XCTAssertNil(store.saveConfirmation)
        XCTAssertNotNil(store.saveError)
    }
    #endif

    private func record(parcels: Int, mail: Int? = nil) -> DeliveryRecord {
        var lines = [parcelID: DeliveryLine(count: parcels, unitRate: 182)]
        if let mail {
            lines[mailID] = DeliveryLine(count: mail, unitRate: 50)
        }
        return DeliveryRecord(lines: lines)
    }

    private func date(_ day: String) throws -> Date {
        try XCTUnwrap(DeliveryCalendar.date(for: day))
    }
}
