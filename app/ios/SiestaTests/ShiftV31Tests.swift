import XCTest
@testable import Siesta

/// v3.1: open-ended time axis, History without overlaps, recovery seeded from real breaks, per-second points.
final class ShiftV31Tests: XCTestCase {
    func testAxisTicksStep1To5To15To30To60() {
        XCTAssertEqual(Axis.step(for: Axis.span(for: 3)), 1)
        XCTAssertEqual(Axis.step(for: Axis.span(for: 20)), 5)
        XCTAssertEqual(Axis.step(for: Axis.span(for: 60)), 15)
        XCTAssertEqual(Axis.step(for: Axis.span(for: 150)), 30)
        XCTAssertEqual(Axis.step(for: Axis.span(for: 400)), 60)
        // the whole shift always fits, and the data fills most of the width
        for now in [0.5, 4, 22, 95, 480] {
            let span = Axis.span(for: now)
            XCTAssertGreaterThanOrEqual(span, now)
            if now >= 10 { XCTAssertGreaterThan(now / span, 0.8) }
        }
        XCTAssertEqual(Axis.label(60), "1h")
        XCTAssertEqual(Axis.label(90), "1h30")
    }

    private func shift(_ id: String, _ start: String, _ end: String, rest: [Int] = []) -> PastShift {
        let rows: [[Double]] = (0..<10).map { i in [Double(i), rest.contains(i) ? 120 : 150, 37.3, 3, rest.contains(i) ? 1 : 0] }
        return PastShift(id: id, start: start, end: end, minutes: 30, peak_strain: 4, breaks: 0, alerts: [], rows: rows)
    }

    func testHistoryNeverOverlaps() {
        let a = shift("a", "2026-12-02T09:56", "2026-12-02T10:33")
        let b = shift("b", "2026-12-02T14:47", "2026-12-02T15:17")
        let clash = shift("c", "2026-12-02T10:00", "2026-12-02T10:20")
        XCTAssertFalse(a.overlaps(b))
        XCTAssertTrue(a.overlaps(clash))
        let store = Store()
        store.history = [a, b]
        store.localShifts = [clash]
        let all = store.allShifts
        for i in all.indices { for j in all.indices where i < j { XCTAssertFalse(all[i].overlaps(all[j])) } }
        XCTAssertEqual(all.count, 2)
    }

    func testRecoverySeededFromRealBreaks() {
        // S3's two real breaks: 155 → 132 → 110 and 146 → 129.5 → 111.5 (rows flagged rest)
        var rows: [[Double]] = []
        let hr: [Double] = [150, 155, 132, 110, 99, 140, 146, 129.5, 111.5, 111]
        let rest: [Bool] = [false, true, true, true, false, false, true, true, true, false]
        for i in hr.indices { rows.append([Double(i), hr[i], 37.4, 3, rest[i] ? 1 : 0]) }
        let s3 = PastShift(id: "s3", start: "2026-12-02T09:56", end: "2026-12-02T10:33", minutes: 37, peak_strain: 5.4,
                           breaks: 2, alerts: [], rows: rows)
        XCTAssertEqual(s3.breakRuns, [[155, 132, 110], [146, 129.5, 111.5]])
        let store = Store()
        store.recoveryTau = nil; store.recoveryBreaks = 0
        XCTAssertNil(store.recovery)          // nothing learned: the Me row hides
        store.history = [s3]
        let r = try! XCTUnwrap(store.recovery)
        XCTAssertEqual(r.breaks, 2)
        XCTAssertEqual(r.tau, 3.1, accuracy: 0.3)
    }

    func testChartDataUsesSecondsAfterMinutes() {
        var m = ShiftModel()
        m.load(path: (0..<5).map { [Double($0), 37.1, 120 + Double($0) * 5] }, stripes: (0..<5).map { _ in Stripe(s: 2, rest: false) })
        let secs = (1...30).map { SecPoint(t: 4 + Double($0) / 60, hr: 141, core: 37.2, rest: false) }
        let d = ChartData.build(model: m, secs: secs, band: [], alerts: [AlertEntry(minute: 3, reason: "x")], limit: 160)
        XCTAssertEqual(d.hr.count, 5 + 30)
        XCTAssertEqual(d.now, 4.5, accuracy: 0.01)
        XCTAssertEqual(d.pins, [3])
    }

    func testPerSecondCoreMovesTowardNextMinute() {
        // between minute updates the drawn core takes one provisional filter step, scaled by the fraction of the minute
        let est = CoreTemp.run([120, 130, 140, 150, 160])
        let last = est.last!
        let (next, _) = CoreTemp.step(ct: last.core, v: last.v, hr: 165)
        let half = last.core + (next - last.core) * 0.5
        XCTAssertGreaterThan(next, last.core)
        XCTAssertTrue(half > last.core && half < next)
    }
}
