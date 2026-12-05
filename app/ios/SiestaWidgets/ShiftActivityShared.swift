import ActivityKit
import Foundation

/// Live Activity for a shift. The same definition is compiled into the app and the widget extension
/// (SiestaWidgets/ShiftActivityShared.swift is a copy; keep them identical).
struct ShiftActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var phase: Phase
        var nextBreakMin: Int?
        var bpm: Int?
        var clearedInMin: Int?
        var stripes: [Double]      // heat strain per minute, last 30; negative = break minute
        var updated: Date
    }
    enum Phase: String, Codable, Hashable { case working, breakNow, onBreak, cleared }
    var worker: String
}
