import Foundation
import Observation
import SwiftUI
import UIKit
import AudioToolbox

enum Tab: Hashable { case today, shift, me }
enum Alarm: Equatable { case breakNow, areYouOK(secondsLeft: Int), calling(message: String, placed: Bool) }

@Observable
final class Store {
    // settings (Me)
    var server: String { didSet { save() } }
    var age: Int { didSet { save() } }
    var contact: String { didSet { save() } }
    var contactPhone: String { didSet { save() } }
    var buddy: String { didSet { save() } }
    var fahrenheit: Bool { didSet { save() } }

    // data
    var tab: Tab = .today
    var me: Me?
    var heat: Heat?
    var shift: ShiftState?
    var recvAt = Date()
    var online = false
    var loaded = false
    var alarm: Alarm?
    var band: BandStatus = BandStatus()
    var beats: [Double] = []          // CACurrentMediaTime of each beat
    var lastIbi: Double = 0.6

    let source: BandSource
    private var ws: URLSessionWebSocketTask?
    private var countdown: Task<Void, Never>?
    private var reconnect: Task<Void, Never>?
    private let d = UserDefaults.standard

    init() {
        server = d.string(forKey: "server") ?? "http://localhost:8000"
        age = d.object(forKey: "age") as? Int ?? 20
        contact = d.string(forKey: "contact") ?? "Mom"
        contactPhone = d.string(forKey: "contactPhone") ?? ""
        buddy = d.string(forKey: "buddy") ?? "Wearer 9"
        fahrenheit = d.bool(forKey: "fahrenheit")
        source = SensorBioBandSource.isAvailable ? SensorBioBandSource() : ServerFeedBandSource()
        band = source.status
        source.onStatus = { [weak self] st in
            self?.band = st
            self?.send(["type": "band", "connected": st.connected, "worn": st.worn as Any, "battery": st.battery as Any])
        }
        source.onReading = { [weak self] r in self?.relay(r) }
    }

    private func save() {
        d.set(server, forKey: "server"); d.set(age, forKey: "age"); d.set(contact, forKey: "contact")
        d.set(contactPhone, forKey: "contactPhone"); d.set(buddy, forKey: "buddy"); d.set(fahrenheit, forKey: "fahrenheit")
    }

    // MARK: HTTP
    private func get<T: Decodable>(_ path: String) async throws -> T {
        guard let url = URL(string: server + path) else { throw URLError(.badURL) }
        let (data, resp) = try await URLSession.shared.data(from: url)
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

    func refresh() async {
        async let h: Heat? = try? get("/api/heat")
        let heatNow = await h
        heat = heatNow ?? heat
        let hi = Int((heatNow?.heat_index_f ?? 104).rounded())
        me = (try? await get("/api/me?hi=\(hi)")) ?? me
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
                    self.online = true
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

    func send(_ obj: [String: Any]) {
        guard let ws, let data = try? JSONSerialization.data(withJSONObject: obj),
              let s = String(data: data, encoding: .utf8) else { return }
        ws.send(.string(s)) { _ in }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if obj["type"] as? String == "state" {
            guard let st = try? JSONDecoder().decode(ShiftState.self, from: data) else { return }
            let was = shift?.shift_state
            shift = st
            recvAt = Date()
            if st.shift_state != "off" && was == nil || (was == "off" && st.shift_state != "off") { tab = .shift }
            if st.shift_state == "alert", alarm == nil { raiseBreakNow() }
            if st.shift_state != "alert", alarm == .breakNow { alarm = nil }
        } else if obj["type"] as? String == "beat" {
            if !source.relaysReadings { addBeat(ibi: obj["ibi"] as? Double ?? 0.6) }
        } else if obj["cmd"] as? String == "alert" {
            raiseBreakNow()
        } else if obj["cmd"] as? String == "cleared" {
            Task { await source.signalCleared() }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else if obj["cmd"] as? String == "checkin" {
            startCheckin()
        }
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
        tab = .shift
    }

    func endShift() {
        source.stop()
        send(["type": "stop"])
    }

    func takeBreak() {
        alarm = nil
        send(["type": "break"])
    }

    func notNow() {
        alarm = nil
        send(["type": "ignore"])
    }

    func backToWork() { send(["type": "resume"]) }

    private func raiseBreakNow() {
        guard alarm == nil || alarm == .breakNow else { return }
        if alarm == nil {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            Task { await source.signalBreakNow() }
        }
        alarm = .breakNow
    }

    // MARK: are you OK -> call
    func startCheckin() {
        if case .areYouOK = alarm { return }
        if case .calling = alarm { return }
        send(["type": "collapse"])
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        countdown?.cancel()
        countdown = Task { @MainActor [weak self] in
            for s in stride(from: 30, through: 1, by: -1) {
                self?.alarm = .areYouOK(secondsLeft: s)
                if s % 5 == 0 { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            await self?.callForHelp()
        }
    }

    func imOK() {
        countdown?.cancel()
        alarm = nil
        send(["type": "ok"])
    }

    func callNow() {
        countdown?.cancel()
        Task { await callForHelp() }
    }

    @MainActor
    func callForHelp() async {
        alarm = .calling(message: "", placed: false)
        var body: [String: Any] = ["reason": "Possible collapse", "contact_name": contact, "buddy": buddy,
                                   "location": "Austin, TX"]
        if let c = shift?.core_temp { body["core_est"] = c }
        if let h = shift?.heart_rate { body["hr"] = h }
        if let r: Emergency = try? await post("/api/emergency", body) {
            alarm = .calling(message: r.message, placed: !r.simulated)
        } else {
            alarm = .calling(message: "", placed: false)
        }
        send(["type": "emergency", "status": "calling"])
    }

    func endCall() { alarm = nil }

    // MARK: band
    func signInBand() {
        Task {
            struct Token: Decodable { let sdk_token: String?; let organization_id: String?; let user_id: String? }
            guard let t: Token = try? await post("/api/sdk-token", [:]), let tok = t.sdk_token, let org = t.organization_id else {
                band.pairing = "Sign-in unavailable"; return
            }
            do { try await source.signIn(organizationId: org, sdkToken: tok, userId: t.user_id ?? "") }
            catch { band.pairing = "Sign-in failed" }
        }
    }

    // MARK: derived
    /// Next break in minutes, counting down between minute updates; never moves up within a block.
    @ObservationIgnored private var floor: (block: Double, v: Double)?
    func nextBreak(at now: Date) -> Double? {
        guard let s = shift, let nb = s.next_break_min else { return nil }
        let elapsed = min(1, now.timeIntervalSince(recvAt) * max(1, s.rate) / 60)
        var v = max(0, nb - elapsed)
        if let f = floor, f.block == s.block_start { v = min(v, f.v) }
        floor = (s.block_start, v)
        return v
    }

    var isStale: Bool {
        guard let s = shift, let age = s.last_reading_age_s, s.shift_state != "alert", s.shift_state != "off" else { return false }
        return age + Date().timeIntervalSince(recvAt) > 120
    }

    func temp(_ c: Double) -> String {
        fahrenheit ? String(format: "%.1f°", c * 9 / 5 + 32) : String(format: "%.1f°", c)
    }
    var tempUnit: String { fahrenheit ? "F" : "C" }
}
