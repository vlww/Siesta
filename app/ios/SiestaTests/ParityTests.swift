import XCTest
@testable import Siesta

/// The on-device models must match the validated Python models (models/ectemp.py, models/strain.py).
final class ParityTests: XCTestCase {
    struct Fixture: Decodable {
        let minutes: [Double]; let hr: [Double]; let core_py: [Double]; let sd_py: [Double]; let alert_minute_py: Double
    }

    func fixture() throws -> Fixture {
        let url = try XCTUnwrap(Bundle(for: ParityTests.self).url(forResource: "s2_parity", withExtension: "json"))
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    func testCoreTempMatchesPythonEveryMinute() throws {
        let f = try fixture()
        let est = CoreTemp.run(f.hr)
        XCTAssertEqual(est.count, f.core_py.count)
        var worst = 0.0
        for (i, e) in est.enumerated() {
            let d = abs(e.core - f.core_py[i])
            worst = max(worst, d)
            XCTAssertLessThanOrEqual(d, 0.02, "minute \(i): swift \(e.core) python \(f.core_py[i])")
            XCTAssertEqual(e.sd, f.sd_py[i], accuracy: 1e-6)
        }
        print("PARITY max |swift - python| core = \(worst) C over \(est.count) minutes")
    }

    func testAlertFiresAtMinute22() throws {
        let f = try fixture()
        let core = CoreTemp.run(f.hr).map(\.core)
        var fired: Double?
        for i in 0..<f.hr.count {
            if Strain.checkAlert(minutes: Array(f.minutes[...i]), core: Array(core[...i]), hr: Array(f.hr[...i]), age: 20) != nil {
                fired = f.minutes[i]; break
            }
        }
        XCTAssertEqual(fired, 22)
        XCTAssertEqual(fired, f.alert_minute_py)
        print("PARITY alert fires at minute \(fired ?? -1) (python \(f.alert_minute_py))")
    }

    func testNextBreakCountsDownToZeroAtAlert() throws {
        let f = try fixture()
        let core = CoreTemp.run(f.hr).map(\.core)
        var prev = Double.infinity
        for i in 0...22 {
            let nb = Strain.nextBreak(minutes: Array(f.minutes[...i]), core: Array(core[...i]), hr: Array(f.hr[...i]),
                                      age: 20, workMin: 25, blockStart: 0).next!
            XCTAssertLessThanOrEqual(min(prev, nb), prev)
            prev = min(prev, nb)
        }
        XCTAssertEqual(prev, 0, accuracy: 1e-9)
    }

    func testWorkPlanRegression() {
        let p = HeatPlan.plan(hi: 104, readiness: 58, sick: false)
        XCTAssertEqual(p.zone, "Danger"); XCTAssertEqual(p.work, 25); XCTAssertEqual(p.rest, 15)
    }

    func testRecoveryFitOnRealBreak() throws {
        let fit = try XCTUnwrap(RecoveryFit.fit([155, 132, 110, 99]))
        XCTAssertEqual(fit.tau, 2.9, accuracy: 0.4)
        XCTAssertEqual(fit.clearedAt(), 3.0, accuracy: 0.6)    // real data: under 110 at minute 4 (110 is not under)
        let early = try XCTUnwrap(RecoveryFit.fit([155, 132], priorTau: fit.tau))
        XCTAssertEqual(early.clearedAt(), fit.clearedAt(), accuracy: 1.0)
    }

    func testConeWidensAndStartsAtEstimate() throws {
        let f = try fixture()
        let hr = Array(f.hr[...20])
        let est = CoreTemp.run(hr)
        let cone = CoreTemp.cone(hr: hr, estimates: est)
        XCTAssertEqual(cone.count, 11)
        XCTAssertEqual(cone[0].core, est.last!.core, accuracy: 1e-12)
        XCTAssertGreaterThan(cone[10].hi - cone[10].lo, cone[1].hi - cone[1].lo)
        XCTAssertGreaterThan(cone[10].core, cone[0].core)   // heart rate still rising: core keeps climbing
    }
}
