import Foundation
import Observation
import SwiftUI
import UIKit
import UserNotifications
import AudioToolbox
import WidgetKit
import Security

enum Tab: Hashable { case today, shift, history, me }

/// Full-screen takeovers, in escalation order.
enum Alarm: Equatable {
    case breakNow(since: Date)
    case callCountdown(secondsLeft: Int)        // "Calling Maria in 10…"
    case areYouOK(secondsLeft: Int)             // after a phone-drop impact
    case calling(message: String, placed: Bool)
}

@Observable
final class Store {
    // MARK: settings
    var server: String { didSet { save() } }
    var age: Int { didSet { save() } }
    var firstHeatDay: Date { didSet { save() } }
    var contact: String { didSet { save() } }
    var contactPhone: String { didSet { save() } }
    var crewLead: String { didSet { save() } }
    var fahrenheit: Bool { didSet { save() } }
    var onboarded: Bool { didSet { save() } }
    var recoveryTau: Double? { didSet { save() } }     // learned recovery time constant, minutes
    var recoveryBreaks: Int { didSet { save() } }
    var manualHeat: Double? { didSet { save() } }       // no location: heat index typed in by hand

    // MARK: data
    var tab: Tab = .today
    var today: Today?
    var history: [PastShift] = []
    var shift: ShiftState?
    var model = ShiftModel()
    var recvAt = Date()
    var online = false
    var loaded = false
    /// When today/history were last fetched; shown with the cached copy while offline.
    var todayAt: Date?
    /// A session the phone runs itself because the server couldn't be reached at Start.
    var local: LocalSession?
    /// Start pressed, first minute of heart rate not in yet.
    var starting = false
    var alarm: Alarm?
    var leadNotified = false
    var band = BandStatus()
    /// The real band's status for pairing and the Me tab, whatever source drives the session.
    var pairStatus = BandStatus()
    var beats: [Double] = []
    var lastIbi = 0.6
    var pairingDemo = false
    var localAlerts: [AlertEntry] = []
    /// Per-second points of the current shift (shift minutes), recorded once a second while on shift.
    var secs: [SecPoint] = []
    /// The band's own per-second HR for this shift (SDK `recordingHRSeries`, back-filled after gaps).
    var bandSeries: [HRPoint] = []
    var breathing: Double?
    var spo2: Double?
    var summary: ShiftSummary?
    var localShifts: [PastShift] = []
    var alertFrom: String?          // "lead" when the crew lead sent the break
    /// Presenter switch: the backup stream instead of the band (only /presenter can flip it).
    var useBackup: Bool

    let sdk: BandSource?
    let backup = BackupBandSource()
    var source: BandSource { useBackup ? backup : (sdk ?? backup) }
    var bandLive: Bool { sdk != nil && !useBackup }
    /// Pairing always talks to the real band (the SDK). The backup source only scripts it for screenshot runs.
    var pairSource: BandSource { sdk ?? backup }
    /// The band's per-second series in shift minutes.
    var bandMinutes: [(t: Double, hr: Double)] {
        guard bandLive, let t0 = shiftStartEpoch else { return [] }
        return bandSeries.filter { $0.t >= t0 - 1 }.map { ((($0.t - t0) / 60), $0.hr) }
    }
    let activity = ShiftActivityController()
    @ObservationIgnored private var ws: URLSessionWebSocketTask?
    @ObservationIgnored private var timers: [Task<Void, Never>] = []
    @ObservationIgnored private var reconnect: Task<Void, Never>?
    @ObservationIgnored private var outbox: [[String: Any]] = []
    @ObservationIgnored private var floor: (block: Double, v: Double)?
    @ObservationIgnored private var lastMinute: Double?
    @ObservationIgnored private var shiftStartEpoch: Double?
    @ObservationIgnored private var secTimer: Timer?
    @ObservationIgnored private var lastBandHR: (t: Double, hr: Double)?
    @ObservationIgnored private var lightStartedAt: Date?
    @ObservationIgnored private var lightSentAt = Date.distantPast
    /// The break cleared and "Back to it" not tapped yet: the band shows purple.
    var breakOver = false
    @ObservationIgnored private let d = UserDefaults.standard
    /// Screenshot mode: `-shot name` or `-shot name@anchor` (scrolls to a section).
    let shotArg = ProcessInfo.processInfo.arguments.drop { $0 != "-shot" }.dropFirst().first
    var shot: String? { shotArg.map { String($0.split(separator: "@").first ?? "") } }
    var shotAnchor: String? { shotArg.flatMap { $0.contains("@") ? String($0.split(separator: "@").last!) : nil } }

    init() {
        // a server passed at launch (-server http://…) is saved, so opening from the home screen uses it too
        let args = ProcessInfo.processInfo.arguments
        // and so is a list of other addresses to try (-servers a,b,c): the Mac's name.local works on any Wi-Fi or hotspot
        for key in ["server", "servers"] {
            if let i = args.firstIndex(of: "-" + key), i + 1 < args.count {
                let id = Bundle.main.bundleIdentifier ?? "vl.Siesta"
                var dom = UserDefaults.standard.persistentDomain(forName: id) ?? [:]
                dom[key] = key == "servers" ? args[i + 1].split(separator: ",").map(String.init) as Any : args[i + 1]
                UserDefaults.standard.setPersistentDomain(dom, forName: id)
            }
        }
        server = d.string(forKey: "server") ?? "http://localhost:8000"
        age = d.object(forKey: "age") as? Int ?? 20
        firstHeatDay = d.object(forKey: "firstHeatDay") as? Date ?? Calendar.current.date(byAdding: .day, value: -2, to: .now)!
        contact = d.string(forKey: "contact").flatMap { $0 == "Maria" ? nil : $0 } ?? "Mom"
        contactPhone = d.string(forKey: "contactPhone") ?? ""
        crewLead = d.string(forKey: "crewLead").flatMap { $0 == "Sam" ? nil : $0 } ?? "Ani"
        fahrenheit = d.object(forKey: "fahrenheit") as? Bool ?? true
        onboarded = d.bool(forKey: "onboarded")
        // v3.2: start once from the welcome screen so pairing can be tested from the top
        if !d.bool(forKey: "freshStartV32") { onboarded = false; d.set(true, forKey: "freshStartV32") }
        // v3.1: only breaks on the real band teach recovery; drop values learned from the backup stream before
        if !d.bool(forKey: "recoveryV31") { d.removeObject(forKey: "recoveryTau"); d.set(0, forKey: "recoveryBreaks"); d.set(true, forKey: "recoveryV31") }
        recoveryTau = d.object(forKey: "recoveryTau") as? Double
        recoveryBreaks = d.integer(forKey: "recoveryBreaks")
        manualHeat = d.object(forKey: "manualHeat") as? Double
        sdk = SensorBioBandSource.isAvailable ? SensorBioBandSource() : nil
        useBackup = sdk == nil || ProcessInfo.processInfo.arguments.contains("-shot")
        if let raw = d.data(forKey: "localShifts"), let l = try? JSONDecoder().decode([PastShift].self, from: raw) { localShifts = l }
        if ProcessInfo.processInfo.arguments.contains("-shot") == false {
            if let raw = d.data(forKey: "cacheToday"), let t = try? JSONDecoder().decode(Today.self, from: raw) { today = t }
            if let raw = d.data(forKey: "cacheHistory"), let h = try? JSONDecoder().decode([PastShift].self, from: raw) { history = h }
            todayAt = d.object(forKey: "cacheAt") as? Date
        }
        if ProcessInfo.processInfo.arguments.contains("-onboarding") { onboarded = false }
        if let s = shot, s != "welcome", s != "pair" { onboarded = true }
        for src in [sdk, backup].compactMap({ $0 }) {
            src.onStatus = { [weak self, weak src] st in
                guard let self, let src else { return }
                if src === self.pairSource {
                    let wasPaired = self.pairStatus.paired
                    self.pairStatus = st
                    if !wasPaired && st.paired {
                        self.claimBand()
                        if self.autoStart { self.startTracking() }
                    }
                }
                guard src === self.source else { return }
                let old = self.band
                self.band = st
                if old.light != st.light { self.send(["type": "led", "color": st.light.color, "blink": st.light.blinks]) }
                if old.connected != st.connected || old.worn != st.worn || old.battery != st.battery {
                    self.send(["type": "band", "connected": st.connected, "worn": st.worn as Any, "battery": st.battery as Any])
                }
            }
            src.onReading = { [weak self, weak src] r in if let src, src === self?.source { self?.relay(r) } }
            src.onSeries = { [weak self] pts in self?.bandSeries = pts; self?.relaySeries(pts) }
        }
        band = source.status
        pairStatus = pairSource.status
        BandLog.sink = { [weak self] m in self?.send(["type": "log", "msg": m]) }
        sdk?.restore()
        activity.end()   // a Live Activity left from an earlier run; a running session starts a new one
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fakehr") { startFakeHR() }
        #endif
        UserDefaults(suiteName: "group.vl.Siesta")?.set(server, forKey: "server")
    }

    private func save() {
        d.set(server, forKey: "server"); d.set(age, forKey: "age"); d.set(firstHeatDay, forKey: "firstHeatDay")
        d.set(contact, forKey: "contact"); d.set(contactPhone, forKey: "contactPhone"); d.set(crewLead, forKey: "crewLead")
        d.set(fahrenheit, forKey: "fahrenheit"); d.set(onboarded, forKey: "onboarded")
        UserDefaults(suiteName: "group.vl.Siesta")?.set(server, forKey: "server")
        d.set(recoveryTau, forKey: "recoveryTau"); d.set(recoveryBreaks, forKey: "recoveryBreaks"); d.set(manualHeat, forKey: "manualHeat")
    }

    // MARK: derived
    var hrLimit: Int { 180 - age }
    var acclimatizationDay: Int { max(1, (Calendar.current.dateComponents([.day], from: firstHeatDay, to: .now).day ?? 0) + 1) }
    var state: String { shift?.shift_state ?? "off" }
    var onShift: Bool { state != "off" || starting }
    /// Start tapped, first full minute not in yet: numbers come from the band's per-second heart rate (estimates).
    var provisional: Bool { onShift && model.minutes.isEmpty }
    var isBreak: Bool { state == "break" }
    /// The break screen: on a break (until "Back to it" is tapped), or just cleared.
    var showBreak: Bool { (isBreak && !wentBack) || justCleared }
    var justCleared: Bool { state == "cleared" && (model.rest.last ?? false) && !wentBack }
    /// Set by "Back to it": the server stays "cleared" until the next minute, but you've already gone back.
    var wentBack = false
    var isStale: Bool {
        if shot == "stale" { return true }
        guard let s = shift, let a = s.last_reading_age_s, s.shift_state != "alert", s.shift_state != "off" else { return false }
        return a + Date().timeIntervalSince(recvAt) > 120
    }
    var offWrist: Bool { shot == "offwrist" || (bandLive ? band.worn == false : shift?.band.worn == false) }
    var lowBattery: Int? {
        let b = bandLive ? band.battery : shift?.band.battery
        return b.flatMap { $0 < 20 ? $0 : nil }
    }
    var breakKind: String { shift?.break_kind ?? "reset" }
    var isCoolDown: Bool { breakKind == "cooldown" }
    /// History: the recorded sessions plus shifts recorded on this phone, newest first, never overlapping.
    var allShifts: [PastShift] {
        var out: [PastShift] = []
        for s in (localShifts + history).sorted(by: { $0.start > $1.start }) {
            if out.contains(where: { $0.overlaps(s) }) { continue }
            out.append(s)
        }
        return out
    }
    /// Recovery time constant: learned on this phone's breaks, else fitted on the recorded shifts' real breaks.
    var recovery: (tau: Double, breaks: Int)? {
        if let t = recoveryTau, recoveryBreaks > 0 { return (t, recoveryBreaks) }
        let fits = history.flatMap(\.breakRuns).compactMap { run -> Double? in
            run.count >= 2 ? RecoveryFit.fit(run)?.tau : nil
        }
        guard !fits.isEmpty else { return nil }
        return (fits.reduce(0, +) / Double(fits.count), fits.count)
    }
    var alertsLog: [AlertEntry] { (shift?.alerts_log ?? []).reversed() + history.flatMap(\.alerts) }

    /// Next break in minutes, counting down between minute updates; only moves down within a work block.
    func nextBreak(at now: Date) -> Double? {
        guard let raw = model.nextBreak.next, let s = shift else { return nil }
        let nb = min(Self.maxWork, raw)
        let elapsed = min(1, now.timeIntervalSince(recvAt) * max(1, s.rate) / 60)
        var v = max(0, nb - elapsed)
        if let f = floor, f.block == model.blockStart { v = min(v, f.v) }
        floor = (model.blockStart, v)
        return v
    }

    /// Expected reset spacing by heat zone (prototype rule, same as models/breaks.py RESET_EVERY).
    static let resetEvery = ["Caution": 50.0, "Extreme caution": 40.0, "Danger": 25.0, "Extreme danger": 20.0]
    /// Longest stretch without a break: one an hour (prototype rule; the server's default floor is the same).
    static let maxWork = 60.0

    /// Next break, estimated: the live prediction when there is one, else today's plan spacing for the heat right now.
    func breakEstimate(at now: Date) -> Double? {
        if let nb = nextBreak(at: now) { return nb }
        if provisional, let t0 = shiftStartEpoch {   // first minute: the hourly break, counting from Start
            return max(0, Self.maxWork - (now.timeIntervalSince1970 - t0) / 60)
        }
        let m = model.minutes.last ?? (starting ? 0 : -1)
        guard m >= 0 else { return nil }
        guard let t = today else { return Self.maxWork - (m - model.blockStart) }
        let mod = Calendar.current.component(.hour, from: now) * 60 + Calendar.current.component(.minute, from: now)
        let zone = t.blocks.first { $0.start <= mod && mod < $0.end }?.zone ?? t.plan?.zone ?? "Caution"
        guard let every = Self.resetEvery[zone] else { return nil }
        return max(0, min(Self.maxWork, every) - (m - model.blockStart))
    }

    /// How hot you're running right now, in plain words: the worse of heart rate (vs. 180 − age) and core temp (est.).
    enum HeatLevel: Int, Comparable {
        case fine, warm, hot, stop
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
        var word: String { ["Feeling fine", "Getting warm", "Running hot", "Too hot"][rawValue] }
        var advice: String { ["Keep going.", "Ease off a little.", "Slow down. Break soon.", "Stop and cool down."][rawValue] }
        var color: Color { [S.shade, S.amber, S.orange, S.ember][rawValue] }
        /// Prototype thresholds: HR 80/90/100 % of the limit; core 37.3 / 37.5 / 37.7 °C (the cool-down line).
        static func of(hr: Double?, limit: Int, core: Double?) -> HeatLevel {
            var l = HeatLevel.fine
            if let h = hr {
                let f = h / Double(limit)
                l = max(l, f > 1 ? .stop : f >= 0.9 ? .hot : f >= 0.8 ? .warm : .fine)
            }
            if let c = core { l = max(l, c >= 37.7 ? .stop : c >= 37.5 ? .hot : c >= 37.3 ? .warm : .fine) }
            return l
        }
    }
    var heatLevel: HeatLevel? {
        guard model.hrNow != nil || model.coreNow != nil else { return nil }
        return .of(hr: model.hrNow, limit: hrLimit, core: model.coreNow)
    }

    /// Recovery fit for the current break, using the learned time constant as the prior.
    var recoveryFit: RecoveryFit? { RecoveryFit.fit(model.breakHR, priorTau: recovery?.tau ?? 3) }
    /// Minutes until cleared: the recovery fit, and for a cool-down never before 10 minutes.
    var clearedIn: Double? {
        guard isBreak else { return nil }
        let n = Double(model.breakHR.count)
        let least = (isCoolDown ? 10 : 2) - n
        var byHR = 0.0
        if let fit = recoveryFit, (model.breakHR.last ?? 999) >= Strain.clearedHR {
            byHR = max(0.5, fit.clearedAt() - n)
        }
        let v = max(least, byHR)
        if v <= 0, let server = shift?.cleared_in_min { return server }
        return max(0, v)
    }

    func temp(_ c: Double) -> String { fahrenheit ? String(format: "%.1f°", c * 9 / 5 + 32) : String(format: "%.1f°", c) }
    var tempUnit: String { fahrenheit ? "°F" : "°C" }

    // MARK: HTTP
    /// Other server addresses to try when the main one doesn't answer (saved from `-servers`).
    var fallbacks: [String] { d.stringArray(forKey: "servers") ?? [] }
    /// The address that answered last: every request and the live socket use it.
    @ObservationIgnored private var active: String?
    var base: String { active ?? server }

    /// The first address that answers /healthz, in order: the one set in Me, then the fallbacks. All are tried at
    /// once (3 s each), so moving between Wi-Fi and a hotspot reconnects in a few seconds instead of staying offline.
    func resolveServer() async -> String? {
        var seen = Set<String>()
        let list = ([server] + fallbacks).map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }.filter { seen.insert($0).inserted }
        let ok: [Int] = await withTaskGroup(of: Int?.self) { g in
            for (i, s) in list.enumerated() {
                g.addTask {
                    guard let u = URL(string: s + "/healthz") else { return nil }
                    var r = URLRequest(url: u); r.timeoutInterval = 3
                    guard let (_, resp) = try? await URLSession.shared.data(for: r),
                          (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
                    return i
                }
            }
            var out: [Int] = []
            for await i in g { if let i { out.append(i) } }
            return out
        }
        return ok.min().map { list[$0] }
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        guard let url = URL(string: base + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url); req.timeoutInterval = 20
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func post<T: Decodable>(_ path: String, _ body: [String: Any]) async throws -> T {
        guard let url = URL(string: base + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(T.self, from: data)
    }

    @MainActor
    func refresh() async {
        let q = manualHeat.map { "?hi=\(Int($0))" } ?? ""
        if let t: Today = try? await get("/api/today" + q) {
            today = shot == "baseline" ? t.asBaseline() : t
            todayAt = .now
            if shot == nil, let data = try? JSONEncoder().encode(t) {
                d.set(data, forKey: "cacheToday"); d.set(todayAt, forKey: "cacheAt")
                // the Home Screen widget reads today's readiness from the shared app group
                let g = UserDefaults(suiteName: "group.vl.Siesta")
                g?.set(data, forKey: "today"); g?.set(base, forKey: "server")
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        if let h: [PastShift] = try? await get("/api/history") {
            history = h.filter { !$0.id.hasPrefix("live") } + h.filter { $0.id.hasPrefix("live") }
            if shot == nil, let data = try? JSONEncoder().encode(history) { d.set(data, forKey: "cacheHistory") }
        }
        loaded = true
        if !onShift { activity.end() }
    }

    // MARK: live socket
    func connect() {
        reconnect?.cancel()
        reconnect = Task { @MainActor [weak self] in
            guard let self else { return }
            if let found = await self.resolveServer() {
                let moved = found != self.active
                self.active = found
                if moved { Task { await self.refresh() } }
            }
            guard !Task.isCancelled else { return }
            self.openSocket()
        }
    }

    private func openSocket() {
        guard let base = URL(string: base), var c = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return }
        c.scheme = c.scheme == "https" ? "wss" : "ws"
        c.path = (c.path.hasSuffix("/") ? String(c.path.dropLast()) : c.path) + "/ws/live"   // keeps an access-key prefix (/k/…)
        c.queryItems = [URLQueryItem(name: "role", value: "phone"), URLQueryItem(name: "source", value: "band")]
        guard let url = c.url else { return }
        let task = URLSession.shared.webSocketTask(with: url)
        ws = task
        task.resume()
        send(["type": "profile", "age": age])
        receive(task)
    }

    private func receive(_ task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            DispatchQueue.main.async {
                guard let self, task === self.ws else { return }
                switch result {
                case .success(.string(let text)):
                    if !self.online {
                        self.online = true; self.flush()
                        if self.pairStatus.paired { self.claimBand() }
                        Task { await self.refresh() }   // back online: today and history fresh right away
                    }
                    self.handle(text)
                    self.receive(task)
                case .success:
                    self.receive(task)
                case .failure:
                    self.online = false
                    self.reconnect = Task { [weak self] in
                        try? await Task.sleep(for: .seconds(2))
                        await MainActor.run { self?.connect() }
                    }
                }
            }
        }
    }

    /// Sends now, or queues until the connection is back (alerts and escalations are never dropped).
    func send(_ obj: [String: Any]) {
        if local != nil, runLocally(obj) { return }
        guard online, let ws, let data = try? JSONSerialization.data(withJSONObject: obj),
              let s = String(data: data, encoding: .utf8) else {
            if let t = obj["type"] as? String, t != "band", t != "led", t != "log" { outbox.append(obj) }
            return
        }
        ws.send(.string(s)) { _ in }
    }

    /// Session commands and heart rate go to the phone's own session while it runs one; true = handled here.
    private func runLocally(_ obj: [String: Any]) -> Bool {
        guard var l = local else { return false }
        switch obj["type"] as? String {
        case nil:
            guard let h = obj["hr"] as? Double, let t = obj["t"] as? Double else { return true }
            let r = l.reading(t: t, hr: h)
            local = l
            if r.minute { apply(l.state(band: band)) }
            if r.event == .cleared { onCleared() }           // an alert raises Break now through apply()
        case "break":
            l.startBreak(own: obj["from"] as? String == "self"); local = l; apply(l.state(band: band))
        case "resume":
            l.backToWork(); local = l; apply(l.state(band: band))
        case "stop":
            local = nil
            var st = l.state(band: band); st.shift_state = "off"
            apply(st)
        case "start", "profile", "escalate", "ok", "collapse", "ignore":
            break                                               // no server to tell
        default:
            return false                                        // band, led, log: to the server when it's back
        }
        return true
    }

    private func flush() {
        let q = outbox; outbox = []
        q.forEach(send)
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let type = obj["type"] as? String, cmd = obj["cmd"] as? String
        if local != nil, type == "state" || cmd != nil { return }   // the phone runs this session itself
        if type == "state" {
            guard let st = try? JSONDecoder().decode(ShiftState.self, from: data) else { return }
            apply(st)
        } else if type == "beat" {
            if !source.relaysReadings { addBeat(ibi: obj["ibi"] as? Double ?? 0.6) }
        } else if cmd == "alert" {
            alertFrom = obj["from"] as? String
            raiseBreakNow()
        } else if cmd == "cleared" {
            onCleared()
        } else if cmd == "flash" {
            // the lead sent a break while no session runs: three red flashes and a buzz
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            Task { await source.light(.flash) }
        } else if cmd == "checkin" {
            startAreYouOK()
        } else if cmd == "call" {
            startCallCountdown()
        } else if cmd == "pair" {
            withAnimation(S.spring) { pairingDemo = true }
        } else if cmd == "source" {
            setBackup(obj["use"] as? String == "backup")
        }
    }

    func setBackup(_ on: Bool) {
        let wanted = on || sdk == nil
        guard wanted != useBackup else { return }
        let recording = source.status.recording
        if recording { source.stopRecording() }
        useBackup = wanted
        band = source.status
        if recording { source.startRecording() }
    }

    private func apply(_ st: ShiftState) {
        let was = shift?.shift_state
        shift = st
        if st.shift_state != "off" { starting = false }
        // no session: no Live Activity on the Lock Screen, whatever left one there
        if st.shift_state == "off" && !starting && local == nil { activity.end() }
        if let b = st.band_source { setBackup(b == "backup") }
        if !bandLive { breathing = st.breathing; spo2 = st.spo2 }
        if st.shift_state == "alert" { alertFrom = st.break_from == "lead" ? "lead" : alertFrom } else if st.shift_state != "break" { alertFrom = nil }
        recvAt = Date()
        var m = model
        m.load(path: st.path, stripes: st.stripes)
        m.age = age; m.workMin = st.work_min; m.blockStart = st.block_start
        if m != model { withAnimation(S.spring) { model = m } }
        if st.shift_state != "off", was == nil || was == "off" {
            withAnimation(S.spring) { tab = .shift }
            activity.start(worker: "You")
            beginSeconds(at: st)
        }
        if st.shift_state == "off", let w = was, w != "off" {
            activity.end()
            alarm = nil
            secTimer?.invalidate(); secTimer = nil
            Task { await refresh() }
        }
        // only a new break or alert re-arms the overlay: a state message still saying "break" right after
        // "Back to it" (the server hasn't answered yet) must not bring it back, or it takes several taps
        if (st.shift_state == "break" || st.shift_state == "alert") && was != st.shift_state { wentBack = false }
        if st.shift_state == "alert" { raiseBreakNow() }
        if st.shift_state != "alert", case .breakNow = alarm { cancelTimers(); withAnimation(S.spring) { alarm = nil } }
        if let mnow = st.minute, mnow != lastMinute {
            lastMinute = mnow
            if secs.isEmpty || secTimer == nil { beginSeconds(at: st) }
            if st.shift_state == "working" { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.4) }
            // heart rate still rising during an unanswered alert: escalate to the call
            if case .breakNow(let since) = alarm, model.hr.count >= 3,
               model.hr[model.hr.count - 1] > model.hr[model.hr.count - 2], model.hr[model.hr.count - 2] > model.hr[model.hr.count - 3],
               Date().timeIntervalSince(since) > 30 {
                startCallCountdown()
            }
        }
        if shot == "summary", summary == nil, model.minutes.count >= 12 {   // screenshot: the End shift summary
            summary = ShiftSummary(model: model, start: Date().addingTimeInterval(-Double(model.minutes.count) * 60), end: .now,
                                   alerts: st.alerts_log ?? [])
        }
        syncLight()
        pushActivity()
    }

    func pushActivity() {
        guard onShift else { return }
        let phase: ShiftActivityAttributes.Phase
        switch state {
        case "alert": phase = .breakNow
        case "break": phase = .onBreak
        default: phase = justCleared ? .cleared : .working
        }
        let nb = breakEstimate(at: .now)
        activity.update(.init(phase: phase, nextBreakMin: nb.map { Int($0.rounded(.up)) }, bpm: model.hrNow.map { Int($0) },
                              clearedInMin: clearedIn.map { Int($0.rounded(.up)) },
                              stripes: model.stripes.suffix(30).map { $0.rest ? -1 : $0.s }, updated: .now))
    }

    private func addBeat(ibi: Double) {
        beats.append(CACurrentMediaTime())
        lastIbi = ibi
        if beats.count > 30 { beats.removeFirst(beats.count - 30) }
    }

    /// The band's own per-second series (live points plus what it back-fills after a Bluetooth gap) goes to the
    /// server too, each second once, so the crew view gets the band's real timing instead of arrival time.
    @ObservationIgnored private var sentSeries: [Int: Double] = [:]
    private func relaySeries(_ pts: [HRPoint]) {
        guard onShift, bandLive, online, local == nil, let t0 = shiftStartEpoch else { return }
        var out: [[Double]] = []
        for p in pts where p.t >= t0 - 1 && p.hr > 0 {
            let k = Int(p.t)
            if sentSeries[k] != p.hr { sentSeries[k] = p.hr; out.append([p.t, p.hr]) }
        }
        if !out.isEmpty { send(["hrs": out]) }
    }

    private func relay(_ r: BandReading) {
        if let b = r.bbiMs { addBeat(ibi: b / 1000); send(["bbi": b, "t": r.epochSec]) }
        if let v = r.rr { breathing = v; send(["t": r.epochSec, "rr": v]) }
        if let v = r.spo2 { spo2 = v; send(["t": r.epochSec, "spo2": v]) }
        if let v = r.hrv { send(["t": r.epochSec, "hrv": v]) }
        if let hr = r.hr {
            lastBandHR = (r.epochSec, hr)
            if onShift { send(["t": r.epochSec, "hr": hr]) }   // no session, nothing to the server
        }
    }

    // MARK: per-second recording
    /// Starts the 1 Hz recorder. Shift time = the last minute the server confirmed, plus the time since,
    /// at the shift's rate. Core between minute updates: one provisional filter step toward this
    /// minute's average heart rate so far (the minute update replaces it; alerts use minute data only).
    private func beginSeconds(at st: ShiftState) {
        if shiftStartEpoch == nil { shiftStartEpoch = Date().timeIntervalSince1970 - (st.minute ?? 0) * 60 / max(1, st.rate) }
        startSecondTimer()
    }

    private func startSecondTimer() {
        guard secTimer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickSecond() }
        }
        RunLoop.main.add(timer, forMode: .common)   // .common: keeps ticking while a scroll view is tracking
        secTimer = timer
    }

    /// Heart rate now: the average of the last 10 s of per-second points, else the newest minute.
    var hrLive: Double? {
        let recent = secs.suffix(10).map(\.hr)
        return recent.isEmpty ? model.hrNow : recent.reduce(0, +) / Double(recent.count)
    }
    /// The heart rate where work counts as elevated: a third of the way from rest to the limit (about 100 bpm at 20).
    var elevatedHR: Double { Strain.hrRest + 0.35 * (Double(hrLimit) - Strain.hrRest) }
    /// Working harder than resting pace: yellow on the band. 5 bpm of hysteresis so it doesn't flicker.
    @ObservationIgnored private var elevatedNow = false
    private var working: Bool {
        guard let h = hrLive else { return false }
        if (strainLive ?? 0) >= 4 { elevatedNow = true }
        else if h >= elevatedHR { elevatedNow = true }
        else if h < elevatedHR - 5 { elevatedNow = false }
        return elevatedNow
    }

    /// Strain right now: the newest per-second point, else the newest minute.
    var strainLive: Double? {
        if let p = secs.last { return Strain.index(core: p.core, hr: p.hr) }
        return model.strainNow
    }

    /// The band's light for the session: blue 3 s at start, green working, yellow when strain is moderate or more
    /// or a break is under 3 min away, red for Break now (set by the alert), blue on a break, purple once cleared.
    func syncLight() {
        guard onShift, onboarded || shot != nil else { return }
        if let s = lightStartedAt, Date().timeIntervalSince(s) < 3 { return }
        let want: BandLight
        switch state {
        case "alert": return
        case "break": want = .onBreak
        default:
            let soon = (model.nextBreak.next ?? 99) < 3
            want = breakOver ? .cleared : (working || soon) ? .elevated : .working
        }
        guard want != band.light || Date().timeIntervalSince(lightSentAt) > 25 else { return }
        lightSentAt = .now
        Task { await source.light(want) }
    }

    private func tickSecond() {
        guard onShift else { return }
        syncLight()
        let m0 = model.minutes.last
        let last = model.estimates.last ?? CoreTemp.Estimate(core: CoreTemp.ct0, sd: 0, v: 0)
        let t: Double, frac: Double, minuteStart: Double
        if (bandLive || local != nil), let t0 = shiftStartEpoch {
            // the band: real shift time; minute m (the average of m..m+1) arrives at m+1
            t = (Date().timeIntervalSince1970 - t0) / 60
            minuteStart = m0.map { $0 + 1 } ?? 0
            frac = min(0.999, max(0, t - minuteStart))
        } else {
            guard let m0, model.estimates.last != nil else { return }
            frac = min(0.999, Date().timeIntervalSince(recvAt) * max(1, shift?.rate ?? 1) / 60)
            t = m0 + frac
            minuteStart = m0
        }
        let hr: Double
        if bandLive, let b = lastBandHR, Date().timeIntervalSince1970 - b.t < 30 { hr = b.hr }
        else if bandLive, let b = bandSeries.last, Date().timeIntervalSince1970 - b.t < 30 { hr = b.hr }
        else if !beats.isEmpty, CACurrentMediaTime() - (beats.last ?? 0) < 5 { hr = 60 / max(0.3, lastIbi) }
        else { hr = model.hrNow ?? 0 }
        guard hr > 0 else { return }
        let inMinute = secs.filter { $0.t > minuteStart }.map(\.hr) + [hr]
        let avg = inMinute.reduce(0, +) / Double(inMinute.count)
        let (next, _) = CoreTemp.step(ct: last.core, v: last.v, hr: avg)
        let core = last.core + (next - last.core) * frac
        if let p = secs.last, p.t >= t { return }
        secs.append(SecPoint(t: t, hr: hr, core: core, rest: isBreak))
        if secs.count > 6 * 3600 { secs.removeFirst(secs.count - 6 * 3600) }
    }

    // MARK: shift
    func startShift(showLive: Bool = true) {
        if ws == nil { connect() }
        secs = []; bandSeries = []; shiftStartEpoch = nil; summary = nil; lastMinute = nil; sentSeries = [:]
        starting = shot == nil
        breakOver = false
        if starting {
            // the Live screen starts now: per-second heart rate and estimates until the first full minute
            shiftStartEpoch = Date().timeIntervalSince1970
            model = ShiftModel(); model.age = age
            secTimer?.invalidate(); secTimer = nil
            startSecondTimer()
            activity.start(worker: "You")
            lightStartedAt = .now
            Task { await source.light(.starting) }
        }
        if !online && shot == nil {
            // no server: run the session here from the band's heart rate
            if sdk != nil { setBackup(false) }
            local = LocalSession(age: age)
            BandLog.say("start session on the phone (offline)")
        }
        send(["type": "profile", "age": age])
        send(["type": "start"])
        let realBand = sdk != nil
        BandLog.say("start session: source=\(useBackup ? "backup" : "band") realBand=\(realBand) paired=\(pairStatus.paired)")
        source.startRecording()
        if showLive { withAnimation(S.spring) { tab = .shift } }
    }

    func endShift() {
        let rec = ShiftSummary(model: model, start: shiftStartEpoch.map { Date(timeIntervalSince1970: $0) } ?? .now,
                               end: .now, alerts: shift?.alerts_log ?? [])
        starting = false
        breakOver = false; lightStartedAt = nil
        Task { await source.light(.off) }
        source.stopRecording()
        send(["type": "stop"])
        activity.end()
        secTimer?.invalidate(); secTimer = nil
        guard model.minutes.count >= 1 else { return }
        withAnimation(S.spring) { summary = rec }
        // History keeps recorded shifts only: a shift from the band, not the backup stream
        if bandLive, rec.minutes >= 1 {
            localShifts.insert(rec.asPastShift, at: 0)
            if let data = try? JSONEncoder().encode(localShifts) { d.set(data, forKey: "localShifts") }
        }
    }


    // MARK: alert -> escalation
    func raiseBreakNow() {
        guard onboarded || shot != nil else { return }   // never interrupt onboarding / pairing
        if case .breakNow = alarm { return }
        if case .callCountdown = alarm { return }
        if case .calling = alarm { return }
        leadNotified = false
        breakOver = false
        withAnimation(S.spring) { alarm = .breakNow(since: .now) }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        let fromLead = alertFrom == "lead"
        Task {
            if fromLead {   // a break sent by the lead: three red flashes and a buzz first, then the usual red
                await source.light(.flash)
                try? await Task.sleep(for: .seconds(3.5))
                guard case .breakNow = alarm else { return }
            }
            await source.light(.breakNow)
        }
        notify(title: "Break now", body: "Find shade. Drink water.")
        pushActivity()
        cancelTimers()
        timers.append(Task { @MainActor [weak self] in
            // a cancelled sleep returns at once: stop, or a stale timer escalates the next alert
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, let self, case .breakNow = self.alarm else { return }
            withAnimation(S.spring) { self.leadNotified = true }
            self.send(["type": "escalate", "step": "lead"])
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, case .breakNow = self.alarm else { return }
            self.startCallCountdown()
        })
    }

    func takeBreak() {
        cancelTimers()
        withAnimation(S.spring) { alarm = nil; leadNotified = false }
        breakOver = false
        send(["type": "break"])
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func backToWork() {
        withAnimation(S.spring) { wentBack = true }
        breakOver = false
        send(["type": "resume"])
        syncLight()
    }

    /// A break you start yourself, any time; "Back to it" ends it whenever you like.
    func takeOwnBreak() {
        breakOver = false
        send(["type": "break", "from": "self"])
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    var ownBreak: Bool { shift?.break_from == "self" }

    private func onCleared() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        breakOver = true
        lightSentAt = .now
        Task { await source.light(.cleared) }
        // learn this person's recovery time constant from the break just finished (seeded by the recorded breaks)
        if bandLive, let fit = RecoveryFit.fit(model.breakHR, priorTau: recovery?.tau ?? 3), model.breakHR.count >= 2 {
            let prior = recovery
            let n = Double(prior?.breaks ?? 0)
            recoveryTau = ((prior?.tau ?? fit.tau) * n + fit.tau) / (n + 1)
            recoveryBreaks = (prior?.breaks ?? 0) + 1
        }
        notify(title: "Cleared", body: "Heart rate under 110.")
        pushActivity()
    }

    func startCallCountdown() {
        guard onboarded || shot != nil else { return }   // never interrupt onboarding / pairing
        cancelTimers()
        send(["type": "escalate", "step": "calling"])
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        timers.append(Task { @MainActor [weak self] in
            for s in stride(from: 10, through: 1, by: -1) {
                guard let self else { return }
                withAnimation(S.spring) { self.alarm = .callCountdown(secondsLeft: s) }
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            await self?.callForHelp()
        })
    }

    func cancelCall() {
        cancelTimers()
        send(["type": "escalate", "step": "none"])
        withAnimation(S.spring) { alarm = state == "alert" ? .breakNow(since: .now) : nil }
    }

    func startAreYouOK() {
        guard onboarded || shot != nil else { return }   // never interrupt onboarding / pairing
        if case .areYouOK = alarm { return }
        send(["type": "collapse"])
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        cancelTimers()
        timers.append(Task { @MainActor [weak self] in
            for s in stride(from: 30, through: 1, by: -1) {
                guard let self else { return }
                withAnimation(S.spring) { self.alarm = .areYouOK(secondsLeft: s) }
                if s % 5 == 0 { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            await self?.callForHelp()
        })
    }

    func imOK() {
        cancelTimers()
        withAnimation(S.spring) { alarm = nil }
        send(["type": "ok"])
    }

    @MainActor
    func callForHelp(reason: String = "No response to a heat alert") async {
        guard onboarded || shot != nil else { return }   // never interrupt onboarding / pairing
        cancelTimers()
        withAnimation(S.spring) { alarm = .calling(message: "", placed: false) }
        var body: [String: Any] = ["reason": reason, "contact_name": contact, "contact_phone": contactPhone, "buddy": crewLead,
                                   "location": "Austin, TX"]
        if let c = model.coreNow { body["core_est"] = c }
        if let h = model.hrNow { body["hr"] = h }
        if let r: EmergencyResult = try? await post("/api/emergency", body) {
            alarm = .calling(message: r.message, placed: r.status == "sent")
        } else {
            alarm = .calling(message: "No network. Call \(contact) yourself.", placed: false)
        }
    }

    /// Back to the welcome screen, for showing setup from the start. `forgetBand` unpairs, so pairing is real too.
    func restartSetup(forgetBand: Bool) {
        if onShift { endShift() }
        cancelTimers()
        withAnimation(S.spring) { alarm = nil; summary = nil }
        contact = "Mom"; crewLead = "Ani"
        if forgetBand { pairSource.forget() }
        tab = .today
        withAnimation(S.spring) { onboarded = false }
        // start tracking as soon as the band is paired, so Live has data by the end of setup
        autoStart = true
        if pairStatus.paired && !forgetBand { startTracking() }
    }

    /// Starts a session in the background during setup (no tab switch, no alerts until setup is done).
    @ObservationIgnored var autoStart = false
    func startTracking() {
        autoStart = false
        guard !onShift else { return }
        startShift(showLive: false)
    }

    func endCall() { cancelTimers(); withAnimation(S.spring) { alarm = nil } }

    private func cancelTimers() { timers.forEach { $0.cancel() }; timers = [] }

    private func notify(title: String, body: String) {
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .defaultCritical
        c.interruptionLevel = .timeSensitive
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    // MARK: band
    /// Sign in to the band SDK (register-or-login) with this phone's stable id; a fresh token every call.
    func signInBand() async -> Bool {
        guard let sdk else { return true }
        if sdk.status.signedIn { return true }
        do {
            try await sdk.signIn(userId: Keychain.userId) { [weak self] in
                guard let self else { throw URLError(.cancelled) }
                return try await self.post("/sdk/token", [:])
            }
            return true
        } catch {
            BandLog.say("sign-in failed: \(error)")
            pairStatus.step = .failed(.signIn)
            return false
        }
    }

    /// A real band is paired: tell the server the session comes from it (not the backup stream).
    #if DEBUG
    /// Simulator testing only (`-fakehr`): band-like heart rate once a second, rising while "working".
    @ObservationIgnored private var fakeTimer: Timer?
    private func startFakeHR() {
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.useBackup && self.online { self.claimBand() }
                let base = self.isBreak ? 95.0 : 80 + min(60, Double(self.secs.count) / 3)
                self.relay(BandReading(epochSec: Date().timeIntervalSince1970, hr: base + Double.random(in: -3...3)))
            }
        }
        RunLoop.main.add(t, forMode: .common)
        fakeTimer = t
        if ProcessInfo.processInfo.arguments.contains("-autostart") {
            Task { @MainActor [weak self] in try? await Task.sleep(for: .seconds(4)); self?.onboarded = true; self?.startShift() }
        }
    }
    #endif

    func claimBand() {
        guard sdk != nil, !ProcessInfo.processInfo.arguments.contains("-shot") else { return }
        send(["cmd": "band_source", "use": "band"])
        setBackup(false)
    }

    func pairBand() {
        Task { @MainActor in
            guard await signInBand() else { return }
            pairSource.beginPairing()
        }
    }
}

extension Today {
    /// First-day view: fewer than 3 nights, so no normal yet.
    func asBaseline() -> Today {
        var t = self
        t.score = nil; t.word = nil; t.nights = 1; t.nights_needed = 2; t.history = Array(history.suffix(1)); t.blocks = []; t.drivers = []
        return t
    }
}

/// A stable random id for the band SDK (`client_sdk_user_id`), kept in the Keychain.
enum Keychain {
    static var userId: String {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "vl.Siesta",
                                kSecAttrAccount as String: "sdkUserId", kSecReturnData as String: true]
        var out: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data, let s = String(data: d, encoding: .utf8) {
            return s
        }
        let id = "siesta-" + UUID().uuidString.lowercased()
        let add: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "vl.Siesta",
                                  kSecAttrAccount as String: "sdkUserId", kSecValueData as String: Data(id.utf8),
                                  kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        SecItemAdd(add as CFDictionary, nil)
        return id
    }
}

struct SecPoint: Equatable { var t: Double; var hr: Double; var core: Double; var rest: Bool }

/// What End shift shows, and what History keeps.
struct ShiftSummary: Equatable, Identifiable {
    var id: Date { start }
    var start: Date
    var end: Date
    var minutes: Int
    var peak: Double
    var breaks: Int
    var nearLimit: Int        // minutes with core (est.) within 0.3 C of 38.0, or heart rate over the limit
    var stripes: [Stripe]
    var rows: [[Double]]
    var alerts: [AlertEntry]

    init(model m: ShiftModel, start: Date, end: Date, alerts: [AlertEntry]) {
        self.start = start; self.end = end
        minutes = max(m.minutes.count, Int(end.timeIntervalSince(start) / 60))
        peak = m.strain.max() ?? 0
        breaks = m.rest.enumerated().filter { $0.element && ($0.offset == 0 || !m.rest[$0.offset - 1]) }.count
        nearLimit = zip(m.core, m.hr).filter { $0.0 >= Strain.coreLimit - 0.3 || $0.1 > Double(m.hrLimit) }.count
        stripes = m.stripes
        rows = m.minutes.indices.map { i in [m.minutes[i], m.hr[i], m.core[i], m.strain[i], m.rest[i] ? 1 : 0] }
        self.alerts = alerts
    }

    var asPastShift: PastShift {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return PastShift(id: "phone\(Int(start.timeIntervalSince1970))", start: f.string(from: start), end: f.string(from: end),
                         minutes: minutes, peak_strain: (peak * 10).rounded() / 10, breaks: breaks, alerts: alerts, rows: rows)
    }
}
