import Foundation
import Observation
import SwiftUI
import UIKit
import UserNotifications
import AudioToolbox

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
    var alarm: Alarm?
    var leadNotified = false
    var band = BandStatus()
    var beats: [Double] = []
    var lastIbi = 0.6
    var pairingDemo = false
    var localAlerts: [AlertEntry] = []

    let source: BandSource
    let activity = ShiftActivityController()
    @ObservationIgnored private var ws: URLSessionWebSocketTask?
    @ObservationIgnored private var timers: [Task<Void, Never>] = []
    @ObservationIgnored private var reconnect: Task<Void, Never>?
    @ObservationIgnored private var outbox: [[String: Any]] = []
    @ObservationIgnored private var floor: (block: Double, v: Double)?
    @ObservationIgnored private var lastMinute: Double?
    @ObservationIgnored private let d = UserDefaults.standard
    /// Screenshot mode: `-shot name` or `-shot name@anchor` (scrolls to a section).
    let shotArg = ProcessInfo.processInfo.arguments.drop { $0 != "-shot" }.dropFirst().first
    var shot: String? { shotArg.map { String($0.split(separator: "@").first ?? "") } }
    var shotAnchor: String? { shotArg.flatMap { $0.contains("@") ? String($0.split(separator: "@").last!) : nil } }

    init() {
        server = d.string(forKey: "server") ?? "http://localhost:8000"
        age = d.object(forKey: "age") as? Int ?? 20
        firstHeatDay = d.object(forKey: "firstHeatDay") as? Date ?? Calendar.current.date(byAdding: .day, value: -2, to: .now)!
        contact = d.string(forKey: "contact") ?? "Maria"
        contactPhone = d.string(forKey: "contactPhone") ?? ""
        crewLead = d.string(forKey: "crewLead") ?? "Sam"
        fahrenheit = d.object(forKey: "fahrenheit") as? Bool ?? true
        onboarded = d.bool(forKey: "onboarded")
        recoveryTau = d.object(forKey: "recoveryTau") as? Double
        recoveryBreaks = d.integer(forKey: "recoveryBreaks")
        manualHeat = d.object(forKey: "manualHeat") as? Double
        source = SensorBioBandSource.isAvailable ? SensorBioBandSource() : ReplayBandSource()
        band = source.status
        if ProcessInfo.processInfo.arguments.contains("-onboarding") { onboarded = false }
        if let s = shot, s != "welcome", s != "pair" { onboarded = true }
        source.onStatus = { [weak self] st in
            self?.band = st
            self?.send(["type": "band", "connected": st.connected, "worn": st.worn as Any, "battery": st.battery as Any])
        }
        source.onReading = { [weak self] r in self?.relay(r) }
        UserDefaults(suiteName: "group.vl.Siesta")?.set(server, forKey: "server")
    }

    private func save() {
        d.set(server, forKey: "server"); d.set(age, forKey: "age"); d.set(firstHeatDay, forKey: "firstHeatDay")
        d.set(contact, forKey: "contact"); d.set(contactPhone, forKey: "contactPhone"); d.set(crewLead, forKey: "crewLead")
        d.set(fahrenheit, forKey: "fahrenheit"); d.set(onboarded, forKey: "onboarded")
        d.set(recoveryTau, forKey: "recoveryTau"); d.set(recoveryBreaks, forKey: "recoveryBreaks"); d.set(manualHeat, forKey: "manualHeat")
    }

    // MARK: derived
    var hrLimit: Int { 180 - age }
    var acclimatizationDay: Int { max(1, (Calendar.current.dateComponents([.day], from: firstHeatDay, to: .now).day ?? 0) + 1) }
    var state: String { shift?.shift_state ?? "off" }
    var onShift: Bool { state != "off" }
    var isBreak: Bool { state == "break" }
    var justCleared: Bool { state == "cleared" && (model.rest.last ?? false) }
    var isStale: Bool {
        if shot == "stale" { return true }
        guard let s = shift, let a = s.last_reading_age_s, s.shift_state != "alert", s.shift_state != "off" else { return false }
        return a + Date().timeIntervalSince(recvAt) > 120
    }
    var offWrist: Bool { shot == "offwrist" || shift?.band.worn == false }
    var alertsLog: [AlertEntry] { (shift?.alerts_log ?? []).reversed() + history.flatMap(\.alerts) }

    /// Next break in minutes, counting down between minute updates; only moves down within a work block.
    func nextBreak(at now: Date) -> Double? {
        guard let nb = model.nextBreak.next, let s = shift else { return nil }
        let elapsed = min(1, now.timeIntervalSince(recvAt) * max(1, s.rate) / 60)
        var v = max(0, nb - elapsed)
        if let f = floor, f.block == model.blockStart { v = min(v, f.v) }
        floor = (model.blockStart, v)
        return v
    }

    /// Recovery fit for the current break, using the learned time constant as the prior.
    var recoveryFit: RecoveryFit? { RecoveryFit.fit(model.breakHR, priorTau: recoveryTau ?? 3) }
    var clearedIn: Double? {
        guard isBreak, let fit = recoveryFit else { return nil }
        if (model.breakHR.last ?? 999) < Strain.clearedHR { return 0 }
        return max(0.5, fit.clearedAt() - Double(model.breakHR.count))
    }

    func temp(_ c: Double) -> String { fahrenheit ? String(format: "%.1f°", c * 9 / 5 + 32) : String(format: "%.1f°", c) }
    var tempUnit: String { fahrenheit ? "°F" : "°C" }

    // MARK: HTTP
    private func get<T: Decodable>(_ path: String) async throws -> T {
        guard let url = URL(string: server + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url); req.timeoutInterval = 20
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func post<T: Decodable>(_ path: String, _ body: [String: Any]) async throws -> T {
        guard let url = URL(string: server + path) else { throw URLError(.badURL) }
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
        }
        if let h: [PastShift] = try? await get("/api/history") { history = h }
        loaded = true
    }

    // MARK: live socket
    func connect() {
        reconnect?.cancel()
        guard let base = URL(string: server), var c = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return }
        c.scheme = c.scheme == "https" ? "wss" : "ws"
        c.path = "/ws/live"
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
                    if !self.online { self.online = true; self.flush() }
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
        guard online, let ws, let data = try? JSONSerialization.data(withJSONObject: obj),
              let s = String(data: data, encoding: .utf8) else {
            if obj["type"] as? String != "band", obj["hr"] == nil, obj["bbi"] == nil { outbox.append(obj) }
            return
        }
        ws.send(.string(s)) { _ in }
    }

    private func flush() {
        let q = outbox; outbox = []
        q.forEach(send)
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let type = obj["type"] as? String, cmd = obj["cmd"] as? String
        if type == "state" {
            guard let st = try? JSONDecoder().decode(ShiftState.self, from: data) else { return }
            apply(st)
        } else if type == "beat" {
            if !source.relaysReadings { addBeat(ibi: obj["ibi"] as? Double ?? 0.6) }
        } else if cmd == "alert" {
            raiseBreakNow()
        } else if cmd == "cleared" {
            onCleared()
        } else if cmd == "checkin" {
            startAreYouOK()
        } else if cmd == "call" {
            startCallCountdown()
        } else if cmd == "pair" {
            withAnimation(S.spring) { pairingDemo = true }
        }
    }

    private func apply(_ st: ShiftState) {
        let was = shift?.shift_state
        shift = st
        recvAt = Date()
        var m = model
        m.load(path: st.path, stripes: st.stripes)
        m.age = age; m.workMin = st.work_min; m.blockStart = st.block_start
        if m != model { withAnimation(S.spring) { model = m } }
        if st.shift_state != "off", was == nil || was == "off" {
            withAnimation(S.spring) { tab = .shift }
            activity.start(worker: "You")
        }
        if st.shift_state == "off", let w = was, w != "off" {
            activity.end()
            alarm = nil
            Task { await refresh() }
        }
        if st.shift_state == "alert" { raiseBreakNow() }
        if st.shift_state != "alert", case .breakNow = alarm { withAnimation(S.spring) { alarm = nil } }
        if let mnow = st.minute, mnow != lastMinute {
            lastMinute = mnow
            if st.shift_state == "working" { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.4) }
            // heart rate still rising during an unanswered alert: escalate to the call
            if case .breakNow(let since) = alarm, model.hr.count >= 3,
               model.hr[model.hr.count - 1] > model.hr[model.hr.count - 2], model.hr[model.hr.count - 2] > model.hr[model.hr.count - 3],
               Date().timeIntervalSince(since) > 30 {
                startCallCountdown()
            }
        }
        pushActivity()
    }

    func pushActivity() {
        let phase: ShiftActivityAttributes.Phase
        switch state {
        case "alert": phase = .breakNow
        case "break": phase = .onBreak
        default: phase = justCleared ? .cleared : .working
        }
        let nb = nextBreak(at: .now)
        activity.update(.init(phase: phase, nextBreakMin: nb.map { Int($0.rounded(.up)) }, bpm: model.hrNow.map { Int($0) },
                              clearedInMin: clearedIn.map { Int($0.rounded(.up)) },
                              stripes: model.stripes.suffix(30).map { $0.rest ? -1 : $0.s }, updated: .now))
    }

    private func addBeat(ibi: Double) {
        beats.append(CACurrentMediaTime())
        lastIbi = ibi
        if beats.count > 30 { beats.removeFirst(beats.count - 30) }
    }

    private func relay(_ r: BandReading) {
        if let b = r.bbiMs { addBeat(ibi: b / 1000); send(["bbi": b, "t": r.epochSec]) }
        if let hr = r.hr {
            var o: [String: Any] = ["t": r.epochSec, "hr": hr]
            if let v = r.hrv { o["hrv"] = v }
            if let v = r.rr { o["rr"] = v }
            send(o)
        }
    }

    // MARK: shift
    func startShift() {
        if ws == nil { connect() }
        send(["type": "profile", "age": age])
        send(["type": "start"])
        source.start()
        withAnimation(S.spring) { tab = .shift }
    }

    func endShift() {
        source.stop()
        send(["type": "stop"])
        activity.end()
    }

    // MARK: alert -> escalation
    func raiseBreakNow() {
        if case .breakNow = alarm { return }
        if case .callCountdown = alarm { return }
        if case .calling = alarm { return }
        leadNotified = false
        withAnimation(S.spring) { alarm = .breakNow(since: .now) }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        Task { await source.signalBreakNow() }
        notify(title: "Break now", body: "Find shade. Drink water.")
        pushActivity()
        cancelTimers()
        timers.append(Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard let self, case .breakNow = self.alarm else { return }
            withAnimation(S.spring) { self.leadNotified = true }
            self.send(["type": "escalate", "step": "lead"])
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            try? await Task.sleep(for: .seconds(60))
            guard case .breakNow = self.alarm else { return }
            self.startCallCountdown()
        })
    }

    func takeBreak() {
        cancelTimers()
        withAnimation(S.spring) { alarm = nil; leadNotified = false }
        send(["type": "break"])
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func backToWork() { send(["type": "resume"]) }

    private func onCleared() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Task { await source.signalCleared() }
        // learn this person's recovery time constant from the break just finished
        if let fit = RecoveryFit.fit(model.breakHR, priorTau: recoveryTau ?? 3), model.breakHR.count >= 2 {
            let n = Double(recoveryBreaks)
            recoveryTau = ((recoveryTau ?? fit.tau) * n + fit.tau) / (n + 1)
            recoveryBreaks += 1
        }
        notify(title: "Cleared", body: "Heart rate under 110. Back to work when ready.")
        pushActivity()
    }

    func startCallCountdown() {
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
    func callForHelp() async {
        withAnimation(S.spring) { alarm = .calling(message: "", placed: false) }
        var body: [String: Any] = ["reason": "No response to a heat alert", "contact_name": contact, "buddy": crewLead,
                                   "location": "Austin, TX"]
        if let c = model.coreNow { body["core_est"] = c }
        if let h = model.hrNow { body["hr"] = h }
        if let r: EmergencyResult = try? await post("/api/emergency", body) {
            alarm = .calling(message: r.message, placed: !r.simulated)
        }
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
    func signInBand() {
        Task {
            guard let t: SDKToken = try? await post("/api/sdk-token", [:]), let tok = t.sdk_token, let org = t.organization_id else {
                band.pairing = "Sign-in unavailable"; return
            }
            do { try await source.signIn(organizationId: org, sdkToken: tok, userId: t.user_id ?? "") }
            catch { band.pairing = "Sign-in failed" }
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
