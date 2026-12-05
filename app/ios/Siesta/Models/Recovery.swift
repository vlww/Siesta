import Foundation

/// Heart-rate recovery during a break: HR(t) = rest + A·e^(−t/τ), least squares on log(HR − rest).
struct RecoveryFit: Equatable {
    var rest: Double
    var a: Double
    var tau: Double      // minutes

    func hr(at t: Double) -> Double { rest + a * exp(-t / tau) }

    /// Minute (since the break began) when HR falls under `line`.
    func clearedAt(line: Double = Strain.clearedHR) -> Double {
        guard line > rest, a > line - rest else { return 0 }
        return tau * log(a / (line - rest))
    }

    /// Fit to heart rates at t = 1, 2, 3, ... minutes into the break.
    /// With one point, use the prior τ (the person's stored recovery constant).
    static func fit(_ hrs: [Double], rest: Double = Strain.hrRest, priorTau: Double = 3.0) -> RecoveryFit? {
        let pts = hrs.enumerated().compactMap { i, h -> (Double, Double)? in
            h - rest > 1 ? (Double(i + 1), log(h - rest)) : nil
        }
        guard let first = pts.first else { return nil }
        if pts.count == 1 {
            return RecoveryFit(rest: rest, a: exp(first.1 + first.0 / priorTau), tau: priorTau)
        }
        let n = Double(pts.count)
        let mx = pts.map(\.0).reduce(0, +) / n, my = pts.map(\.1).reduce(0, +) / n
        let sxy = pts.map { ($0.0 - mx) * ($0.1 - my) }.reduce(0, +)
        let sxx = pts.map { ($0.0 - mx) * ($0.0 - mx) }.reduce(0, +)
        guard sxx > 0 else { return nil }
        let slope = sxy / sxx
        guard slope < 0 else { return RecoveryFit(rest: rest, a: exp(my + mx / priorTau), tau: priorTau) }
        let tau = min(15, max(0.5, -1 / slope))
        return RecoveryFit(rest: rest, a: exp(my - slope * mx), tau: tau)
    }
}
