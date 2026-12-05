import Foundation

struct Stripe: Decodable, Hashable { let s: Double; let rest: Bool }
struct BandInfo: Decodable { let connected: Bool?; let worn: Bool?; let battery: Int? }

/// The current shift, as the server sends it (product-facing fields only).
struct ShiftState: Decodable {
    let shift_state: String
    let minute: Double?
    let heart_rate: Double?
    let core_temp: Double?
    let strain: Double?
    let strain_zone: String?
    let next_break_min: Double?
    let work_min: Int?
    let rest_min: Int?
    let block_start: Double
    let cleared_in_min: Double?
    let hr_cap: Int
    let stripes: [Stripe]
    let break_hr: [Double]
    let rate: Double
    let last_reading_age_s: Double?
    let band: BandInfo
    let checkin: Bool

    var isBreak: Bool { shift_state == "break" }
    var justCleared: Bool { shift_state == "cleared" && (stripes.last?.rest ?? false) }
}

struct Driver: Decodable, Hashable { let name: String; let value: Double?; let normal: Double?; let unit: String; let worse: Bool }
struct Plan: Decodable { let zone: String; let work_min: Int?; let rest_min: Int?; let light_duty_only: Bool }
struct Me: Decodable {
    let score: Int?
    let band: String?
    let sick: Bool
    let nights: Int
    let drivers: [Driver]
    let plan: Plan?
    let age: Int?
    let device: Device
    struct Device: Decodable { let battery: Int?; let last_sync: String? }
}
struct HourHeat: Decodable { let hour: String; let heat_index_f: Double }
struct Heat: Decodable { let heat_index_f: Double; let band: String; let label: String; let peak_f: Double?; let hourly: [HourHeat]? }
struct Emergency: Decodable { let status: String; let simulated: Bool; let message: String }
