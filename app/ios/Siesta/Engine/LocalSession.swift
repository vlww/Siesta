import Foundation

/// A session run on the phone when the server can't be reached.
/// Mirrors backend/live.py (minute buckets, alert, break, cleared) and models/breaks.py (reset vs cool-down),
/// on the same parity-tested core estimate and alert rule. The crew console doesn't see these sessions.
struct LocalSession {
    enum Event { case alert, cleared }

    static let cooldownAt = Strain.coreLimit - 0.3
    static let resetMin = 2
    static let cooldownMin = 10
    static let workEvery = 60                  // a break at least every hour (the server's default floor)

    var age: Int
    var status = "idle"                 // idle | working | alert | break | cleared
    var minutes: [Double] = []
    var hr: [Double] = []
    var onBreak: [Bool] = []
    var core: [Double] = []
    var breakHR: [Double] = []
    var breakKind: String?
    var breakFrom: String?
    var blockStart = 0.0
    var workedSince = 0.0
    var lastCleared: Double?
    var alertsLog: [AlertEntry] = []
    var lastReading: Double?

    private var t0: Double?
    private var bucketMin: Int?
    private var bucket: [Double] = []

    init(age: Int) { self.age = age }

    /// One per-second heart rate from the band. Returns an event when a finished minute raises or clears a break.
    mutating func reading(t: Double, hr bpm: Double) -> (minute: Bool, event: Event?) {
        guard bpm > 0 else { return (false, nil) }
        lastReading = Date().timeIntervalSince1970
        if t0 == nil { t0 = t }
        let m = Int((t - (t0 ?? t)) / 60)
        if bucketMin == nil { bucketMin = m }
        var out: (minute: Bool, event: Event?) = (false, nil)
        if m != bucketMin, !bucket.isEmpty {
            let avg = bucket.reduce(0, +) / Double(bucket.count)
            let done = Double(bucketMin ?? 0)
            bucket = []; bucketMin = m
            out = (true, addMinute(done, avg))
        }
        bucket.append(bpm)
        return out
    }

    private mutating func addMinute(_ minute: Double, _ h: Double) -> Event? {
        if status == "idle" { status = "working" }
        minutes.append(minute); hr.append(h)
        core = CoreTemp.run(hr).map(\.core)
        onBreak.append(status == "break")
        if status == "working" || status == "cleared" {
            workedSince += 1
            if let (kind, reason) = breakDue(), status == "working" || rearmed {
                status = "alert"; breakKind = kind; breakFrom = nil
                alertsLog.append(AlertEntry(minute: minute, reason: reason, outcome: nil, ts: Date().timeIntervalSince1970, kind: kind))
                return .alert
            }
        } else if status == "break" {
            breakHR.append(h)
            let prev = core.count >= 2 ? core[core.count - 2] : nil
            if breakOver(n: breakHR.count, hr: h, core: core.last!, prev: prev) { clear(at: minute); return .cleared }
        } else if status == "alert", breakKind != "cooldown", h < Strain.clearedHR {
            clear(at: minute); return .cleared       // stopped without tapping "break": a reset clears on heart rate alone
        }
        return nil
    }

    /// models/breaks.py break_due (no employer floor on the phone).
    private func breakDue() -> (String, String)? {
        guard let c = core.last else { return nil }
        let kind = c >= Self.cooldownAt ? "cooldown" : "reset"
        if c >= Strain.coreLimit && core.count >= 6 { return ("cooldown", "Core temp at limit") }
        switch Strain.checkAlert(minutes: minutes, core: core, hr: hr, age: age) {
        case .heartRate?: return (kind, "Heart rate high")
        case .coreRising?, .planned?: return (kind, "Core temp rising")
        case nil: return workedSince >= Double(Self.workEvery) ? (kind, "Required break") : nil
        }
    }

    private func breakOver(n: Int, hr: Double, core: Double, prev: Double?) -> Bool {
        let cleared = hr < Strain.clearedHR
        if breakKind == "cooldown" { return n >= Self.cooldownMin && cleared && prev != nil && core <= prev! }
        return n >= Self.resetMin && cleared
    }

    /// After a cleared break, a new alert only once 5 more working minutes have passed.
    private var rearmed: Bool { lastCleared.map { (minutes.last ?? 0) - $0 >= 5 } ?? true }

    private mutating func clear(at minute: Double) {
        status = "cleared"
        outcome("Cleared")
        workedSince = 0
        lastCleared = minute
        blockStart = minutes.last ?? 0
    }

    private mutating func outcome(_ text: String) {
        guard let i = alertsLog.indices.last, alertsLog[i].outcome == nil || alertsLog[i].outcome == "Break taken" else { return }
        alertsLog[i].outcome = text
    }

    mutating func startBreak(own: Bool) {
        guard ["alert", "working", "cleared"].contains(status) else { return }
        if status == "alert" { outcome("Break taken") } else { breakFrom = own ? "self" : nil }
        breakKind = own ? "reset" : (breakKind ?? "reset")
        status = "break"
        breakHR = []
    }

    mutating func backToWork() {
        guard ["break", "cleared", "alert"].contains(status) else { return }
        status = "cleared"
        blockStart = minutes.last ?? 0
    }

    func state(band: BandStatus) -> ShiftState {
        let strain = zip(core, hr).map { Strain.index(core: $0, hr: $1) }
        let st = status == "idle" ? "off" : status
        return ShiftState(
            shift_state: st, minute: minutes.last, heart_rate: hr.last, work_min: Self.workEvery, rest_min: nil,
            block_start: blockStart, hr_cap: Strain.hrLimit(age: age),
            stripes: zip(strain, onBreak).map { Stripe(s: $0, rest: $1) },
            path: zip(minutes, zip(core, hr)).map { [$0, $1.0, $1.1] },
            break_hr: breakHR, rate: 1,
            last_reading_age_s: lastReading.map { Date().timeIntervalSince1970 - $0 },
            band: BandInfo(connected: band.connected, worn: band.worn, battery: band.battery),
            checkin: false, escalation: nil, alerts_log: alertsLog,
            break_kind: breakKind, break_from: breakFrom, cleared_in_min: nil,
            breathing: nil, spo2: nil, band_source: "band")
    }
}
