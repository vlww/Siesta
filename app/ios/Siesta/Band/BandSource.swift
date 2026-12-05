import Foundation

/// One reading from the wrist. `bbiMs` = a single beat-to-beat interval (for the pulse ribbon).
struct BandReading {
    var epochSec: Double
    var hr: Double?
    var hrv: Double?
    var rr: Double?
    var bbiMs: Double?
}

struct BandStatus: Equatable {
    var available = false      // SDK linked into this build
    var signedIn = false
    var connected = false
    var worn: Bool? = nil
    var battery: Int? = nil
    var lastSync: Date? = nil
    var pairing: String? = nil // short pairing step text, nil when not pairing
    var devices: [(id: String, name: String)] = []
    static func == (a: BandStatus, b: BandStatus) -> Bool {
        a.available == b.available && a.signedIn == b.signedIn && a.connected == b.connected && a.worn == b.worn
            && a.battery == b.battery && a.lastSync == b.lastSync && a.pairing == b.pairing && a.devices.map(\.id) == b.devices.map(\.id)
    }
}

/// Every band call goes through this protocol. `SensorBioBandSource` talks to the real band;
/// `ServerFeedBandSource` is used when the band isn't available: the server streams the shift.
protocol BandSource: AnyObject {
    var status: BandStatus { get }
    var onStatus: ((BandStatus) -> Void)? { get set }
    var onReading: ((BandReading) -> Void)? { get set }
    /// true when readings come from the band and must be relayed to the server
    var relaysReadings: Bool { get }
    func signIn(organizationId: String, sdkToken: String, userId: String) async throws
    func beginPairing()
    func select(deviceId: String)
    func start()
    func stop()
    func signalBreakNow() async
    func signalCleared() async
}

/// No band in this build (or not signed in): the server's shift stream drives the app.
class ServerFeedBandSource: BandSource {
    var status = BandStatus()
    var onStatus: ((BandStatus) -> Void)?
    var onReading: ((BandReading) -> Void)?
    var relaysReadings: Bool { false }
    func signIn(organizationId: String, sdkToken: String, userId: String) async throws {}
    func beginPairing() {}
    func select(deviceId: String) {}
    func start() {}
    func stop() {}
    func signalBreakNow() async {}
    func signalCleared() async {}
}
