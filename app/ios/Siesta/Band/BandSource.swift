import Foundation

/// Band diagnostics: to the device log and, over the live socket, to the server log (no band in reach of Xcode needed).
enum BandLog {
    static var sink: ((String) -> Void)?
    static func say(_ s: String) { NSLog("siesta band: \(s)"); sink?(s) }
}

/// One reading from the wrist. `bbiMs` = one beat-to-beat interval (draws the pulse ribbon).
struct BandReading {
    var epochSec: Double
    var hr: Double?
    var hrv: Double?
    var rr: Double?          // breaths per minute
    var spo2: Double?
    var bbiMs: Double?
}

struct FoundBand: Equatable, Identifiable { var id: String; var name: String; var signal: Int }   // signal 0-3 bars

/// Where pairing stands, rendered one screen per step. Mirrors `SB_PairingState`.
enum PairStep: Equatable {
    case idle, searching, found, connecting, pressButton, paired
    case failed(PairFailure)
}

/// One designed screen per `SB_PairingFailure`, plus the server-side device-link failure.
enum PairFailure: String, Equatable {
    case bluetoothOff, scanTimeout, connectTimeout, connectionLost, notConfirmed, deviceUnavailable
    case serialRequired, serialMismatch, signIn, noBandSupport

    var title: String {
        switch self {
        case .bluetoothOff: "Bluetooth is off"
        case .scanTimeout: "No band found"
        case .connectTimeout, .connectionLost: "Lost the band"
        case .notConfirmed: "Button not pressed"
        case .deviceUnavailable: "Band is busy"
        case .serialRequired, .serialMismatch: "Band not on your plan"
        case .signIn: "Can't sign in"
        case .noBandSupport: "Band not in this build"
        }
    }
    var fix: String {
        switch self {
        case .bluetoothOff: "Turn on Bluetooth in Control Center."
        case .scanTimeout: "Charge the band, hold it close."
        case .connectTimeout, .connectionLost: "Keep the band close and retry."
        case .notConfirmed: "Press the button when it blinks."
        case .deviceUnavailable: "Close the Sensor Bio app, retry."
        case .serialRequired, .serialMismatch: "Ask your coach or lead."
        case .signIn: "Check your Wi-Fi, then retry."
        case .noBandSupport: "Rebuild in Xcode 26 or later."
        }
    }
    var icon: String {
        switch self {
        case .bluetoothOff: "antenna.radiowaves.left.and.right.slash"
        case .scanTimeout, .deviceUnavailable: "magnifyingglass"
        case .connectTimeout, .connectionLost: "wifi.exclamationmark"
        case .notConfirmed: "hand.tap"
        case .serialRequired, .serialMismatch: "lock"
        case .signIn: "person.crop.circle.badge.exclamationmark"
        case .noBandSupport: "hammer"
        }
    }
}

/// The band's light, one meaning each everywhere in the app.
enum BandLight: String, Equatable {
    case off
    case pairing        // blue, blinking: searching / connecting (the SDK drives this during a pair)
    case paired         // solid blue 3 s + one short buzz
    case starting       // blue for the first 3 s of a session
    case working        // green: working, strain fine
    case elevated       // yellow: strain moderate or more, or a break is close
    case breakNow       // red, blinking + buzz
    case flash          // red, three flashes + buzz: a break sent by the lead
    case onBreak        // blue: resting
    case cleared        // purple: break over, cleared to go back

    var color: String {
        switch self {
        case .off: "off"; case .pairing, .paired, .starting, .onBreak: "blue"; case .working: "green"
        case .elevated: "yellow"; case .breakNow, .flash: "red"; case .cleared: "purple"
        }
    }
    var blinks: Bool { self == .pairing || self == .breakNow || self == .flash }
}

struct BandStatus: Equatable {
    var available = false          // the real SDK is linked into this build
    var signedIn = false
    var connected = false
    var worn: Bool? = nil
    var battery: Int? = nil
    var lastSync: Date? = nil
    var step: PairStep = .idle
    var found: [FoundBand] = []
    var paired = false
    var light: BandLight = .off
    var recording = false
}

/// One per-second heart-rate point of the current shift (epoch seconds).
struct HRPoint: Equatable { var t: Double; var hr: Double }

/// Every band call goes through this protocol: `SensorBioBandSource` (the SDK) or `BackupBandSource`.
protocol BandSource: AnyObject {
    var status: BandStatus { get }
    var onStatus: ((BandStatus) -> Void)? { get set }
    var onReading: ((BandReading) -> Void)? { get set }
    /// The shift's per-second HR series, back-filled after Bluetooth gaps (whole array each time).
    var onSeries: (([HRPoint]) -> Void)? { get set }
    var relaysReadings: Bool { get }
    func restore()
    func signIn(userId: String, mint: @escaping () async throws -> SDKToken) async throws
    func beginPairing()
    func select(deviceId: String)
    func endPairing()
    func startRecording()
    func stopRecording()
    func light(_ l: BandLight) async
    /// Unpairs the band, so the next pairing starts from scratch.
    func forget()
}

/// The backup source: no band; the shift's readings come from the server's stream. It never fakes a pairing:
/// without the real band in the build, pairing says so. The scripted search → found → paired sequence runs
/// only for automated screenshot runs (`-shot`). The light it would show is still reported (console + presenter).
class BackupBandSource: BandSource {
    let scripted = ProcessInfo.processInfo.arguments.contains("-shot")
    var status = BandStatus()
    var onStatus: ((BandStatus) -> Void)?
    var onReading: ((BandReading) -> Void)?
    var onSeries: (([HRPoint]) -> Void)?
    var relaysReadings: Bool { false }
    private var task: Task<Void, Never>?

    func restore() {}
    func signIn(userId: String, mint: @escaping () async throws -> SDKToken) async throws { status.signedIn = true; emit() }

    func beginPairing() {
        task?.cancel()
        guard scripted else { status.step = .failed(.noBandSupport); status.light = .off; emit(); return }
        status.paired = false; status.found = []; status.step = .searching; status.light = .pairing; emit()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard let self, !Task.isCancelled else { return }
            self.status.found = [FoundBand(id: "SB-2F41", name: "Sensor Bio band", signal: 3)]
            self.status.step = .found; self.emit()
        }
    }

    func select(deviceId: String) {
        task?.cancel()
        status.step = .connecting; emit()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(0.9))
            guard let self, !Task.isCancelled else { return }
            self.status.step = .pressButton; self.emit()
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            self.status.step = .paired; self.status.paired = true; self.status.connected = true; self.status.worn = true
            self.emit()
        }
    }

    func endPairing() { task?.cancel(); if status.step != .paired { status.step = .idle }; emit() }
    func startRecording() { status.recording = true; emit() }
    func stopRecording() { status.recording = false; emit() }
    func light(_ l: BandLight) async { status.light = l; emit() }
    func forget() { status.paired = false; status.connected = false; status.step = .idle; emit() }
    func emit() { onStatus?(status) }
}
