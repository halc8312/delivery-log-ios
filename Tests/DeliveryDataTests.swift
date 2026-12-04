import Foundation
import XCTest
@testable import DeliveryLog

final class DeliveryDataTests: XCTestCase {
    func testSeparateTotalsAndAverageAcrossRecordedDays() throws {
        let today = try date("2026-12-16")
        let data = DeliveryData(records: [
            "2026-11-30": DeliveryRecord(parcels: 400, mail: 30),
            "2026-12-01": DeliveryRecord(parcels: 101, mail: 8),
            "2026-12-02": DeliveryRecord(parcels: 0, mail: nil),
            "2026-12-17": DeliveryRecord(parcels: 500, mail: 1)
        ])

        let summary = data.summary(for: today, asOf: today)

        XCTAssertEqual(summary.parcelCount, 101)
        XCTAssertEqual(summary.mailCount, 8)
        XCTAssertEqual(summary.parcelRevenue, 18_382)
        XCTAssertEqual(summary.mailRevenue, 400)
        XCTAssertEqual(summary.recordedDays, 2)
        XCTAssertEqual(summary.average, 50.5)
        XCTAssertNil(summary.goal)
        XCTAssertNil(summary.requiredPerDay)
    }

    func testWorkdayPaceChangesWhenTodayIsRecordedOrScheduleChanges() throws {
        let today = try date("2026-12-28")
        let month = "2026-12"
        var data = DeliveryData(
            records: ["2026-12-25": DeliveryRecord(parcels: 100, mail: 900)],
            goals: [month: 441],
            restWeekdays: [4]
        )

        var summary = data.summary(for: today, asOf: today)
        XCTAssertEqual(summary.remaining, 341)
        XCTAssertEqual(summary.remainingWorkdays, 3)
        XCTAssertEqual(summary.requiredPerDay, 114)

        data.records["2026-12-28"] = DeliveryRecord(parcels: 120, mail: nil)
        summary = data.summary(for: today, asOf: today)
        XCTAssertEqual(summary.remaining, 221)
        XCTAssertEqual(summary.remainingWorkdays, 2)
        XCTAssertEqual(summary.requiredPerDay, 111)
        XCTAssertEqual(summary.projectedParcels, 440)

        data.dayOverrides["2026-12-29"] = false
        data.dayOverrides["2026-12-30"] = true
        XCTAssertEqual(data.summary(for: today, asOf: today).remainingWorkdays, 2)

        data.dayOverrides["2026-12-31"] = false
        data.goals[month] = 350
        summary = data.summary(for: today, asOf: today)
        XCTAssertEqual(summary.remaining, 130)
        XCTAssertEqual(summary.remainingWorkdays, 1)
        XCTAssertEqual(summary.requiredPerDay, 130)
    }

    func testSummaryHandlesClosedMonthAndReachedGoal() throws {
        let month = try date("2026-11-01")
        let today = try date("2026-12-01")
        var data = DeliveryData(
            records: ["2026-11-30": DeliveryRecord(parcels: 100, mail: 50)],
            goals: ["2026-11": 110]
        )
        var summary = data.summary(for: month, asOf: today)
        XCTAssertEqual(summary.remaining, 10)
        XCTAssertEqual(summary.remainingWorkdays, 0)
        XCTAssertNil(summary.requiredPerDay)

        data.goals["2026-11"] = 80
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
            records: ["2026-12-16": DeliveryRecord(parcels: 0, mail: nil)],
            restWeekdays: [DeliveryCalendar.weekday(today)]
        )

        XCTAssertTrue(data.isWorkday(today))
        XCTAssertFalse(data.plannedWorkday(today))
        XCTAssertEqual(data.summary(for: today, asOf: today).average, 0)
    }

    @MainActor
    func testRejectedSaveKeepsDataAndShowsNoSuccessCue() async {
        let store = DeliveryStore()
        let original = store.data

        let saved = store.update(confirmSave: true) { data in
            data.records["invalid-date"] = DeliveryRecord(parcels: 10, mail: nil)
        }

        XCTAssertFalse(saved)
        XCTAssertEqual(store.data, original)
        XCTAssertNil(store.saveConfirmation)
        XCTAssertNotNil(store.saveError)
    }

    private func date(_ day: String) throws -> Date {
        try XCTUnwrap(DeliveryCalendar.date(for: day))
    }
}
