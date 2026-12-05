import Foundation

/// Heat strain, alert rule and next break. Port of models/strain.py + backend/live.py (next break).
enum Strain {
    static let coreLimit = 38.0     // design limit for workers not used to heat
    static let coreStop = 38.5
    static let clearedHR = 110.0    // heart rate under this one minute into a break = cleared
    static let hrRest = 68.0
    static let safetyBuffer = 5.0

    /// Physiological strain index, 0-10 (Moran 1998).
    static func index(core: Double, hr: Double, hrRest: Double = hrRest, ct0: Double = CoreTemp.ct0) -> Double {
        let v = 5 * (core - ct0) / (39.5 - ct0) + 5 * (hr - hrRest) / (180 - hrRest)
        return max(0, min(10, v))
    }

    enum Zone: String { case low = "Low", moderate = "Moderate", high = "High", veryHigh = "Very high" }
    static func zone(_ v: Double) -> Zone { v >= 9 ? .veryHigh : v >= 7 ? .high : v >= 5 ? .moderate : .low }

    static func hrLimit(age: Int) -> Int { 180 - age }

    enum AlertReason: Equatable { case coreRising(etaMin: Int), heartRate(limit: Int), planned }

    /// Break alert: core on track to reach 38.0 within 5 min (5-min slope), or HR above 180-age 2 minutes running.
    static func checkAlert(minutes: [Double], core: [Double], hr: [Double], age: Int) -> AlertReason? {
        let i = core.count - 1
        let L = Double(hrLimit(age: age))
        if i >= 1 && hr[i] > L && hr[i - 1] > L { return .heartRate(limit: Int(L)) }
        if i >= 5 && core[i] < coreLimit {
            let slope = (core[i] - core[i - 5]) / (minutes[i] - minutes[i - 5])
            if slope > 0 && (coreLimit - core[i]) / slope <= 5 {
                return .coreRising(etaMin: max(1, Int(((coreLimit - core[i]) / slope).rounded())))
            }
        }
        return nil
    }

    /// Minutes until core (est.) reaches 38.0 on the 5-minute trend; nil if not rising.
    static func etaToLimit(minutes: [Double], core: [Double]) -> Double? {
        let i = core.count - 1
        guard i >= 5, core[i] < coreLimit else { return i >= 5 ? 0 : nil }
        let slope = (core[i] - core[i - 5]) / max(1e-9, minutes[i] - minutes[i - 5])
        return slope > 0 ? (coreLimit - core[i]) / slope : nil
    }

    /// Next break = min(planned minutes left in the work block, predicted minutes to the limit - 5), never below 0.
    static func nextBreak(minutes: [Double], core: [Double], hr: [Double], age: Int,
                          workMin: Int?, blockStart: Double) -> (next: Double?, planned: Double?, predicted: Double?) {
        guard let m = minutes.last else { return (nil, nil, nil) }
        let planned = workMin.map { Double($0) - (m - blockStart) }
        var predicted: Double?
        let i = hr.count - 1
        let L = Double(hrLimit(age: age))
        if i >= 1 && hr[i] > L && hr[i - 1] > L { predicted = 0 }
        else if let eta = etaToLimit(minutes: minutes, core: core) { predicted = eta - safetyBuffer }
        let vals = [planned, predicted].compactMap { $0 }
        return (vals.min().map { max(0, $0) }, planned, predicted)
    }
}

/// Readiness x heat index: NWS bands and the work/rest plan. Port of models/readiness.py (prototype rule).
enum HeatPlan {
    struct Band { let lo: Double; let hi: Double; let name: String; let work: Int?; let rest: Int? }
    static let bands = [
        Band(lo: 0, hi: 90, name: "Caution", work: 50, rest: 10),
        Band(lo: 90, hi: 103, name: "Extreme caution", work: 40, rest: 15),
        Band(lo: 103, hi: 125, name: "Danger", work: 25, rest: 15),
        Band(lo: 125, hi: 999, name: "Extreme danger", work: nil, rest: nil),
    ]
    /// Low readiness acts like a hotter day: +0.3 °F per point below 75.
    static func effective(_ hi: Double, readiness: Int) -> Double { hi + Double(max(0, 75 - readiness)) * 0.3 }
    static func band(_ eff: Double) -> Band { bands.first { eff >= $0.lo && eff < $0.hi } ?? bands[3] }
    static func plan(hi: Double, readiness: Int, sick: Bool) -> (zone: String, work: Int?, rest: Int?) {
        let b = band(effective(hi, readiness: readiness))
        return sick || b.work == nil ? (b.name, nil, nil) : (b.name, b.work, b.rest)
    }
}
