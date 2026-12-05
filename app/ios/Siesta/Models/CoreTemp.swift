import Foundation

/// Core temperature from heart rate: a Kalman filter on 1-minute heart rate
/// (Buller et al. 2013, Physiol Meas 34:781). Line-for-line port of models/ectemp.py.
enum CoreTemp {
    static let ct0 = 37.1
    static let gamma = 0.022 * 0.022     // process variance per minute
    static let sigma = 18.88             // heart-rate observation noise (bpm)
    static let b2 = -4.5714, b1 = 384.4286, b0 = -7887.1

    struct Estimate: Equatable { var core: Double; var sd: Double; var v: Double }

    /// One estimate per minute. `nan` heart rate = no observation that minute.
    static func run(_ hrByMinute: [Double], ct0: Double = ct0, v0: Double = 0) -> [Estimate] {
        var ct = ct0, v = v0
        var out: [Estimate] = []
        out.reserveCapacity(hrByMinute.count)
        for hr in hrByMinute {
            (ct, v) = step(ct: ct, v: v, hr: hr)
            out.append(Estimate(core: ct, sd: v.squareRoot(), v: v))
        }
        return out
    }

    /// One filter step: time update, then the heart-rate observation (if any).
    static func step(ct: Double, v: Double, hr: Double) -> (Double, Double) {
        var ct = ct, v = v + gamma
        if !hr.isNaN {
            let c = b2 * ct * ct + b1 * ct + b0
            let dc = 2 * b2 * ct + b1
            let k = v * dc / (dc * dc * v + sigma * sigma)
            ct += k * (hr - c)
            v = (1 - k * dc) * v
        }
        return (ct, v)
    }

    struct ConePoint: Equatable { var minute: Double; var core: Double; var lo: Double; var hi: Double }

    /// Prediction cone: carry the filter forward `minutes`, assuming heart rate keeps its 3-minute slope.
    /// The mean follows the filter; the band is ±1.96·√v, where v grows by the process variance each
    /// minute and the projected heart rates (not real observations) don't shrink it.
    static func cone(hr: [Double], estimates: [Estimate], minutes: Int = 10) -> [ConePoint] {
        guard let last = estimates.last, let hNow = hr.last(where: { !$0.isNaN }) else { return [] }
        let valid = hr.filter { !$0.isNaN }
        let slope = valid.count >= 4 ? (valid[valid.count - 1] - valid[valid.count - 4]) / 3 : 0
        var ct = last.core, vMean = last.v, vCone = last.v
        let t0 = Double(estimates.count - 1)
        var out = [ConePoint(minute: t0, core: ct, lo: ct - 1.96 * vCone.squareRoot(), hi: ct + 1.96 * vCone.squareRoot())]
        for k in 1...minutes {
            let h = min(200, max(50, hNow + slope * Double(k)))
            (ct, vMean) = step(ct: ct, v: vMean, hr: h)
            vCone += gamma * 4      // widen: unobserved minutes (process variance, x4 for the heart-rate guess)
            let w = 1.96 * vCone.squareRoot()
            out.append(ConePoint(minute: t0 + Double(k), core: ct, lo: ct - w, hi: ct + w))
        }
        return out
    }
}
