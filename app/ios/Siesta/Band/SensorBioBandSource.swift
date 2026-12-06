import Foundation
// SensorBioSDK 4.3.1's binary module was built with Swift 6.3.3; Xcode 16.4 (Swift 6.1) can't read its interface.
// The package stays linked; the integration compiles in automatically with a Swift 6.3+ toolchain (Xcode 26).
#if canImport(SensorBioSDK) && compiler(>=6.3)
import Combine
import SensorBioSDK

/// The real band, through SensorBioSDK 4.3.1 (see SDK_INTERFACE.md in the package).
final class SensorBioBandSource: BandSource {
    static let isAvailable = true
    var status = BandStatus(available: true)
    var onStatus: ((BandStatus) -> Void)?
    var onReading: ((BandReading) -> Void)?
    var onSeries: (([HRPoint]) -> Void)?
    var relaysReadings: Bool { true }
    private var bag = Set<AnyCancellable>()
    private var streams = Set<AnyCancellable>()
    private var recording: Task<Void, Never>?
    private var hrCount = 0
    private static var lastStateKind = ""

    /// Device commands: the SDK doesn't document intensity or duration ranges, so start small (see STATUS.md).
    static let buzzIntensity = 40
    static let buzzSeconds = 1

    init() {
        let main = DispatchQueue.main
        sensorBio.$pairingState.receive(on: main).sink { [weak self] st in
            guard let self else { return }
            switch st {
            case .scanning(let devices)?:
                status.step = devices.isEmpty ? .searching : .found
                status.found = devices.map { FoundBand(id: $0.id, name: $0.name, signal: 3) }
                status.light = .pairing
            case .connecting?: status.step = .connecting
            case .awaitingConfirmation?: status.step = .pressButton
            case .paired?:
                status.step = .paired; status.found = []; status.paired = true
                Task { await self.light(.paired) }
            case .failed(let f)?:
                status.step = .failed(Self.failure(f)); status.light = .off
            case nil:
                if status.step != .paired, !(status.step.isFailure) { status.step = .idle }
            }
            emit()
        }.store(in: &bag)
        sensorBio.deviceLinkFailed.receive(on: main).sink { [weak self] f in
            switch f {
            case .deviceSerialNumberRequired: self?.status.step = .failed(.serialRequired)
            case .deviceSerialNumberMismatch: self?.status.step = .failed(.serialMismatch)
            }
            self?.emit()
        }.store(in: &bag)
        sensorBio.$connected.receive(on: main).sink { [weak self] v in self?.status.connected = v; self?.emit() }.store(in: &bag)
        sensorBio.$worn.receive(on: main).sink { [weak self] v in self?.status.worn = v; self?.emit() }.store(in: &bag)
        sensorBio.$batteryLevel.receive(on: main).sink { [weak self] v in self?.status.battery = v; self?.emit() }.store(in: &bag)
        sensorBio.$lastSyncd.receive(on: main).sink { [weak self] v in self?.status.lastSync = v; self?.emit() }.store(in: &bag)
        sensorBio.$haveDevice.receive(on: main).sink { [weak self] v in self?.status.paired = v; self?.emit() }.store(in: &bag)
        sensorBio.$recordingHRSeries.receive(on: main).sink { [weak self] pts in
            // each emission is the whole series (a sync back-fills points inside it), never just the tail
            self?.onSeries?(pts.map { HRPoint(t: Self.seconds($0.timestamp), hr: Double($0.value)) })
        }.store(in: &bag)
        // live streams: hr for the newest second, plus hrv, breathing and SpO2 for the chips
        sensorBio.$recordingState.receive(on: main).sink { st in
            // log changes of state only (recording → finalizing → idle), not the elapsed tick every second
            let kind = String(describing: st).split(separator: "(").first.map(String.init) ?? ""
            if kind != Self.lastStateKind { Self.lastStateKind = kind; BandLog.say("recordingState \(st)") }
        }.store(in: &bag)
        sensorBio.hr.receive(on: main).sink { [weak self] ts, bpm in
            if let self { self.hrCount += 1; if self.hrCount <= 3 || self.hrCount % 30 == 0 { BandLog.say("hr #\(self.hrCount): \(bpm) bpm (ts \(ts))") } }
            guard bpm > 0 else { return }
            self?.onReading?(BandReading(epochSec: Self.seconds(Int64(ts)), hr: Double(bpm)))
        }.store(in: &streams)
        sensorBio.hrv.receive(on: main).sink { [weak self] ts, ms in
            guard ms > 0 else { return }
            self?.onReading?(BandReading(epochSec: Self.seconds(Int64(ts)), hrv: Double(ms)))
        }.store(in: &streams)
        sensorBio.rr.receive(on: main).sink { [weak self] ts, v in
            guard v > 0 else { return }
            self?.onReading?(BandReading(epochSec: Self.seconds(Int64(ts)), rr: Double(v)))
        }.store(in: &streams)
        sensorBio.spo2.receive(on: main).sink { [weak self] ts, v in
            guard v > 0 else { return }
            self?.onReading?(BandReading(epochSec: Self.seconds(Int64(ts)), spo2: Double(v)))
        }.store(in: &streams)
        sensorBio.bbi.receive(on: main).sink { [weak self] ts, ms in
            guard ms > 0 else { return }
            self?.onReading?(BandReading(epochSec: Self.seconds(ts), bbiMs: Double(ms)))
        }.store(in: &streams)
    }

    /// SDK timestamps: epoch seconds or milliseconds depending on the stream; normalize to seconds.
    static func seconds(_ ts: Int64) -> Double { ts > 100_000_000_000 ? Double(ts) / 1000 : Double(ts) }

    private static func failure(_ f: SB_PairingFailure) -> PairFailure {
        switch f {
        case .bluetoothOff: .bluetoothOff
        case .scanTimeout: .scanTimeout
        case .connectTimeout: .connectTimeout
        case .connectionLost: .connectionLost
        case .notConfirmed: .notConfirmed
        case .deviceUnavailable: .deviceUnavailable
        @unknown default: .deviceUnavailable
        }
    }

    private func emit() { onStatus?(status) }

    func restore() {
        sensorBio.hydrateSession()
        status.signedIn = sensorBio.isAuthenticated
        status.paired = sensorBio.haveDevice
        emit()
    }

    /// register-or-login with a freshly minted single-use token (never reused).
    func signIn(userId: String, mint: @escaping () async throws -> SDKToken) async throws {
        let t = try await mint()
        guard let tok = t.sdk_token, let org = t.organization_id else { throw URLError(.userAuthenticationRequired) }
        SB_SDK.sdkCredentials = SB_SDKCredentials(organizationId: org, sdkToken: tok)
        switch try await sensorBio.registerUser(userId: userId) {
        case .success: status.signedIn = true; emit()
        case .failure(let code): throw NSError(domain: "band", code: 1, userInfo: [NSLocalizedDescriptionKey: code])
        }
    }

    func beginPairing() { status.step = .searching; emit(); sensorBio.beginPairing() }
    func select(deviceId: String) { sensorBio.selectDevice(deviceId) }
    func endPairing() { sensorBio.endPairing(); if status.step != .paired { status.step = .idle }; emit() }

    func startRecording() {
        BandLog.say("startRecording: connected=\(sensorBio.connected) worn=\(String(describing: sensorBio.worn)) state=\(sensorBio.recordingState)")
        recording?.cancel()
        status.recording = true; emit()
        recording = Task { @MainActor [weak self] in
            // a recording still running from before (one the SDK restored after the app was reinstalled or
            // killed) would swallow this session: drop it, so each session is its own recording
            if !Self.isIdle(sensorBio.recordingState) {
                BandLog.say("cancelling an earlier recording")
                sensorBio.cancelCurrentRecording()
                for _ in 0..<20 where !Self.isIdle(sensorBio.recordingState) { try? await Task.sleep(for: .milliseconds(250)) }
            }
            do { try await sensorBio.recordActivity(activityName: "Siesta session", minDuration: 60); BandLog.say("recordActivity finished") }
            catch { BandLog.say("recordActivity ended: \(error)") }
            self?.status.recording = false; self?.emit()
        }
    }

    func stopRecording() {
        sensorBio.finishCurrentRecording()
        // if the SDK doesn't wind it down (a restored recording), cancel it so the band stops streaming
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(8))
            if case .recording = sensorBio.recordingState { BandLog.say("recording still running: cancelling"); sensorBio.cancelCurrentRecording() }
        }
    }

    private static func isIdle(_ st: SB_RecordingState) -> Bool { String(describing: st).hasPrefix("idle") }

    func forget() {
        if let id = sensorBio.pairedDevice?.macAddress { sensorBio.removeDeviceFromPairedDevices(id) }
        status.paired = false; status.connected = false; status.step = .idle; status.light = .off
        emit()
    }

    func light(_ l: BandLight) async {
        status.light = l; emit()
        do {
            switch l {
            case .off: try await sensorBio.userLED(for: 0)
            case .pairing: break                                    // the SDK runs its own pairing blink
            case .paired:
                try await sensorBio.userLED(blue: true, for: 3)
                try await sensorBio.hapticMotor(intensity: Self.buzzIntensity, for: Self.buzzSeconds)
            // solid states run 40 s; the app re-sends them every 25 s while they hold
            case .starting: try await sensorBio.userLED(blue: true, for: 3)
            case .working: try await sensorBio.userLED(green: true, for: 40)
            case .elevated: try await sensorBio.userLED(red: true, green: true, for: 40)      // yellow = red + green
            case .flash:
                try await sensorBio.userLED(red: true, blink: true, for: 3)                    // about three flashes
                try await sensorBio.hapticMotor(pulse: true, intensity: Self.buzzIntensity, for: 2)
            case .breakNow:
                try await sensorBio.userLED(red: true, blink: true, for: 60)
                try await sensorBio.hapticMotor(pulse: true, intensity: Self.buzzIntensity, for: 2)
            case .onBreak: try await sensorBio.userLED(blue: true, for: 40)
            case .cleared:
                try await sensorBio.userLED(red: true, blue: true, for: 40)                     // purple = red + blue
                try await sensorBio.hapticMotor(intensity: Self.buzzIntensity, for: Self.buzzSeconds)
            }
            BandLog.say("light \(l.rawValue) ok")
        } catch {
            BandLog.say("light \(l.rawValue) failed: \(error)")
        }
    }
}

private extension PairStep {
    var isFailure: Bool { if case .failed = self { return true }; return false }
}
#else
/// Built without a usable SensorBioSDK module: no band; the server stream drives the app.
final class SensorBioBandSource: BackupBandSource {
    static let isAvailable = false
}
#endif
