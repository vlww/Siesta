import ActivityKit
import Foundation

/// Starts, updates and ends the shift's Live Activity (Lock Screen + Dynamic Island).
final class ShiftActivityController {
    private var current: Activity<ShiftActivityAttributes>?
    private var last: ShiftActivityAttributes.ContentState?
    private var ended = true

    func start(worker: String) {
        guard current == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        ended = false
        current = Activity<ShiftActivityAttributes>.activities.first { $0.activityState == .active }
        if current != nil { return }
        let s = ShiftActivityAttributes.ContentState(phase: .working, nextBreakMin: nil, bpm: nil, clearedInMin: nil, stripes: [], updated: .now)
        current = try? Activity.request(attributes: ShiftActivityAttributes(worker: worker),
                                        content: .init(state: s, staleDate: nil), pushType: nil)
    }

    func update(_ s: ShiftActivityAttributes.ContentState) {
        guard !ended, let a = current ?? Activity<ShiftActivityAttributes>.activities.first(where: { $0.activityState == .active }) else { return }
        current = a
        var cmp = s; cmp.updated = last?.updated ?? s.updated
        if cmp == last { return }
        let prev = last
        last = s
        let alert = s.phase == .breakNow && prev?.phase != .breakNow
            ? AlertConfiguration(title: "Break now", body: "Find shade. Drink water.", sound: .default) : nil
        Task { await a.update(.init(state: s, staleDate: .now.addingTimeInterval(180)), alertConfiguration: alert) }
    }

    func end() {
        let all = Activity<ShiftActivityAttributes>.activities
        current = nil; last = nil; ended = true
        Task { for a in all { await a.end(a.content, dismissalPolicy: .immediate) } }
    }
}
