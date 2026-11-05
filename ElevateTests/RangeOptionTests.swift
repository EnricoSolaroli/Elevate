import Foundation
import Testing
@testable import Elevate

/// Frecce del selettore del periodo (issue #2). `RangeOption` usa `Calendar.current` e oggi.
@Suite("Periodo: frecce avanti e indietro")
struct RangeOptionTests {
    private let cal = Calendar.current
    private var today: Date { cal.startOfDay(for: .now) }

    @Test(arguments: [7, 30, 90, 365])
    func backKeepsTheLengthAndEndsBeforeTheStart(days: Int) {
        let now = RangeOption.last(days)
        let back = now.shifted(by: -1)
        #expect(back.kind == .custom)
        #expect(back.length == days)
        #expect(cal.date(byAdding: .day, value: 1, to: back.end) == now.start)
        #expect(back.canMoveForward)
        #expect(!now.canMoveForward)
    }

    @Test(arguments: [7, 30, 90])
    func forwardFromThePastComesBackToTheLastDays(days: Int) {
        let back = RangeOption.last(days).shifted(by: -3)
        #expect(back.shifted(by: 1).length == days)
        #expect(back.shifted(by: 3).kind == .last(days))
        #expect(back.shifted(by: 10).kind == .last(days))
    }

    @Test func allAndZeroStepsDoNotMove() {
        #expect(RangeOption.all.shifted(by: -1).kind == .all)
        #expect(!RangeOption.all.canMoveForward)
        #expect(RangeOption.last(30).shifted(by: 0).kind == .last(30))
    }

    @Test func customRangesShiftByTheirLength() {
        let a = cal.date(byAdding: .day, value: -40, to: today)!
        let b = cal.date(byAdding: .day, value: -31, to: today)!
        let r = RangeOption.custom(from: a, to: b)
        let back = r.shifted(by: -1)
        #expect(back.length == 10)
        #expect(back.end == cal.date(byAdding: .day, value: -1, to: a))
    }

    @Test func presetsAreTheFiveOfTheIssue() {
        #expect(RangeOption.presets.map(\.title) == ["7G", "30G", "90G", "1A", "Tutto"])
    }
}
