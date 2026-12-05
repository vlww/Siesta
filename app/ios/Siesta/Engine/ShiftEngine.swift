import Foundation

/// Everything the Shift screen shows, computed on the phone from the minute-by-minute heart rate.
/// Runs the same models as the server (parity-tested), so a shift keeps working without a network.
struct ShiftModel: Equatable {
    var minutes: [Double] = []
    var hr: [Double] = []
    var rest: [Bool] = []
    var estimates: [CoreTemp.Estimate] = []
    var age = 20
    var workMin: Int?
    var blockStart = 0.0

    var core: [Double] { estimates.map(\.core) }
    var coreNow: Double? { estimates.last?.core }
    var hrNow: Double? { hr.last }
    var strain: [Double] { zip(core, hr).map { Strain.index(core: $0, hr: $1) } }
    var strainNow: Double? { strain.last }
    var stripes: [Stripe] { zip(strain, rest).map { Stripe(s: $0, rest: $1) } }
    var hrLimit: Int { Strain.hrLimit(age: age) }

    /// Work-only series (break minutes excluded) for the alert/next-break rules.
    private var working: (m: [Double], c: [Double], h: [Double]) {
        var m: [Double] = [], c: [Double] = [], h: [Double] = []
        for i in minutes.indices where !rest[i] { m.append(minutes[i]); c.append(core[i]); h.append(hr[i]) }
        return (m, c, h)
    }

    var nextBreak: (next: Double?, planned: Double?, predicted: Double?) {
        if working.m.isEmpty { return (nil, nil, nil) }
        return Strain.nextBreak(minutes: minutes, core: core, hr: hr, age: age, workMin: workMin, blockStart: blockStart)
    }

    var etaToLimit: Double? { Strain.etaToLimit(minutes: minutes, core: core) }

    var cone: [CoreTemp.ConePoint] { hr.count >= 4 ? CoreTemp.cone(hr: hr, estimates: estimates) : [] }

    /// Projected core temp in 10 minutes (top of the cone).
    var projected10: CoreTemp.ConePoint? { cone.last }

    var breakHR: [Double] {
        guard let lastWork = rest.lastIndex(of: false), lastWork < rest.count - 1 else { return [] }
        return Array(hr[(lastWork + 1)...])
    }

    mutating func load(path: [[Double]], stripes: [Stripe]) {
        minutes = path.map { $0[0] }
        hr = path.map { $0[2] }
        rest = stripes.count == path.count ? stripes.map(\.rest) : Array(repeating: false, count: path.count)
        estimates = CoreTemp.run(hr)
    }

    mutating func load(rows: [[Double]]) {
        minutes = rows.map { $0[0] }
        hr = rows.map { $0[1] }
        rest = rows.map { $0[4] > 0.5 }
        estimates = CoreTemp.run(hr)
    }

    /// The first `n` minutes (for scrubbing a past shift).
    func prefix(_ n: Int) -> ShiftModel {
        var m = self
        let k = max(0, min(n, minutes.count))
        m.minutes = Array(minutes.prefix(k)); m.hr = Array(hr.prefix(k)); m.rest = Array(rest.prefix(k))
        m.estimates = Array(estimates.prefix(k))
        return m
    }
}

