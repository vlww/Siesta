import Foundation
#if canImport(SensorBioSDK)
import Combine
import SensorBioSDK

/// The real band, through the Sensor Bio SDK (Swift package `SensorBioSDK`).
final class SensorBioBandSource: BandSource {
    static let isAvailable = true
    var status = BandStatus(available: true)
    var onStatus: ((BandStatus) -> Void)?
    var onReading: ((BandReading) -> Void)?
    var relaysReadings: Bool { true }
    private var bag = Set<AnyCancellable>()
    private var streams = Set<AnyCancellable>()

    init() {
        sensorBio.$pairingState.receive(on: DispatchQueue.main).sink { [weak self] st in
            guard let self else { return }
            switch st {
            case .scanning(let devices)?:
                status.pairing = devices.isEmpty ? "Looking for your band" : "Tap your band"
                status.found = devices.map { FoundBand(id: $0.id, name: $0.name, signal: 3) }
            case .connecting?: status.pairing = "Connecting"
            case .awaitingConfirmation?: status.pairing = "Press the button on your band"
            case .paired?: status.pairing = nil; status.found = []; status.paired = true; sensorBio.endPairing()
            case .failed?: status.pairing = "Couldn't reach the band"
            case nil: status.pairing = nil
            }
            emit()
        }.store(in: &bag)
        Timer.publish(every: 5, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            guard let self else { return }
            status.connected = sensorBio.isDeviceConnected
            status.worn = sensorBio.worn
            status.battery = sensorBio.batteryLevel
            status.lastSync = sensorBio.lastSyncd
            status.signedIn = sensorBio.isAuthenticated
            emit()
        }.store(in: &bag)
    }

    private func emit() { onStatus?(status) }

    func signIn(organizationId: String, sdkToken: String, userId: String) async throws {
        SB_SDK.sdkCredentials = SB_SDKCredentials(organizationId: organizationId, sdkToken: sdkToken)
        switch try await sensorBio.registerUser(userId: userId) {
        case .success: status.signedIn = true; emit()
        case .failure(let code): throw NSError(domain: "band", code: 1, userInfo: [NSLocalizedDescriptionKey: code])
        }
    }

    func beginPairing() { sensorBio.beginPairing() }
    func select(deviceId: String) { sensorBio.selectDevice(deviceId) }

    func start() {
        streams.removeAll()
        sensorBio.hr.receive(on: DispatchQueue.main).sink { [weak self] ts, bpm in
            self?.onReading?(BandReading(epochSec: Double(ts), hr: Double(bpm)))
        }.store(in: &streams)
        sensorBio.hrv.receive(on: DispatchQueue.main).sink { [weak self] ts, ms in
            self?.onReading?(BandReading(epochSec: Double(ts), hrv: Double(ms)))
        }.store(in: &streams)
        sensorBio.rr.receive(on: DispatchQueue.main).sink { [weak self] ts, v in
            self?.onReading?(BandReading(epochSec: Double(ts), rr: Double(v)))
        }.store(in: &streams)
        sensorBio.bbi.receive(on: DispatchQueue.main).sink { [weak self] ts, ms in
            self?.onReading?(BandReading(epochSec: Double(ts) / 1000, bbiMs: Double(ms)))
        }.store(in: &streams)
    }

    func stop() { streams.removeAll() }

    func signalBreakNow() async {
        try? await sensorBio.hapticMotor(pulse: true, intensity: 100, for: 3)
        try? await sensorBio.userLED(red: true, blink: true, for: 30)
    }

    func signalCleared() async {
        try? await sensorBio.userLED(green: true, for: 10)
    }
}
#else
/// Built without the SensorBioSDK package: the band isn't available, the server stream drives the app.
final class SensorBioBandSource: ReplayBandSource {
    static let isAvailable = false
}
#endif
