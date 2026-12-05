import Foundation

/// One reading from the wrist. `bbiMs` = one beat-to-beat interval (draws the pulse ribbon).
struct BandReading {
    var epochSec: Double
    var hr: Double?
    var hrv: Double?
    var rr: Double?
    var bbiMs: Double?
}

struct FoundBand: Equatable, Identifiable { var id: String; var name: String; var signal: Int }   // signal 0-3 bars

struct BandStatus: Equatable {
    var available = false          // the real SDK is linked into this build
    var signedIn = false
    var connected = false
    var worn: Bool? = nil
    var battery: Int? = nil
    var lastSync: Date? = nil
    var pairing: String? = nil     // short pairing step, nil when not pairing
    var found: [FoundBand] = []
    var paired = false
}

/// Every band call goes through this protocol: `SensorBioBandSource` (the SDK) or `ReplayBandSource`.
protocol BandSource: AnyObject {
    var status: BandStatus { get }
    var onStatus: ((BandStatus) -> Void)? { get set }
    var onReading: ((BandReading) -> Void)? { get set }
    var relaysReadings: Bool { get }
    func signIn(organizationId: String, sdkToken: String, userId: String) async throws
    func beginPairing()
    func select(deviceId: String)
    func start()
    func stop()
    func signalBreakNow() async
    func signalCleared() async
}

/// Used when the SDK isn't in the build: pairing is a scripted search → found → paired sequence,
/// and the shift's readings come from the server's recorded-shift stream (LIVE_SOURCE=replay).
class ReplayBandSource: BandSource {
    var status = BandStatus()
    var onStatus: ((BandStatus) -> Void)?
    var onReading: ((BandReading) -> Void)?
    var relaysReadings: Bool { false }
    private var task: Task<Void, Never>?

    func signIn(organizationId: String, sdkToken: String, userId: String) async throws {
        status.signedIn = true; emit()
    }

    func beginPairing() {
        task?.cancel()
        status.paired = false; status.found = []; status.pairing = "Looking for your band"; emit()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard let self, !Task.isCancelled else { return }
            self.status.found = [FoundBand(id: "SB-2F41", name: "Sensor Bio band", signal: 3)]
            self.status.pairing = "Tap your band"; self.emit()
        }
    }

    func select(deviceId: String) {
        task?.cancel()
        status.pairing = "Press the button on your band"; emit()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.4))
            guard let self, !Task.isCancelled else { return }
            self.status.pairing = nil; self.status.paired = true; self.status.connected = true; self.status.worn = true
            self.emit()
        }
    }

    func start() {}
    func stop() {}
    func signalBreakNow() async {}
    func signalCleared() async {}
    func emit() { onStatus?(status) }
}
