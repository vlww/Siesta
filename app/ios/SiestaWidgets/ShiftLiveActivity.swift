import ActivityKit
import SwiftUI
import WidgetKit

struct ShiftLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ShiftActivityAttributes.self) { ctx in
            LockScreenView(state: ctx.state)
                .activityBackgroundTint(ctx.state.phase == .breakNow ? W.deep : W.bg)
                .activitySystemActionForegroundColor(W.bone)
        } dynamicIsland: { ctx in
            let s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(s.phase.title).font(W.text(13)).foregroundStyle(W.muted)
                        Text(s.heroText).font(W.num(30)).foregroundStyle(s.phase.color)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        if let b = s.bpm {
                            Text("bpm").font(W.text(13)).foregroundStyle(W.muted)
                            Text("\(b)").font(W.num(30)).foregroundStyle(W.bone)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if !s.stripes.isEmpty { MiniStripes(values: s.stripes).frame(height: 12).clipShape(RoundedRectangle(cornerRadius: 2)) }
                }
            } compactLeading: {
                Image(systemName: "flame.fill").foregroundStyle(s.phase == .breakNow ? W.ember : W.orange)
            } compactTrailing: {
                Text(s.compactText).font(W.num(15)).foregroundStyle(s.phase.color)
            } minimal: {
                Text(s.compactText).font(W.num(13)).foregroundStyle(s.phase.color)
            }
            .keylineTint(s.phase.color)
        }
    }
}

extension ShiftActivityAttributes.Phase {
    var title: String {
        switch self {
        case .working: "Next break"
        case .breakNow: "Siesta"
        case .onBreak: "On break"
        case .cleared: "On break"
        }
    }
    var color: Color {
        switch self {
        case .working: W.bone
        case .breakNow: W.ember
        case .onBreak, .cleared: W.shade
        }
    }
}

extension ShiftActivityAttributes.ContentState {
    var heroText: String {
        switch phase {
        case .working: nextBreakMin.map { "\($0) min" } ?? "Steady"
        case .breakNow: "Break now"
        case .onBreak: clearedInMin.map { "Cleared in \($0) min" } ?? "Resting"
        case .cleared: "Cleared"
        }
    }
    var compactText: String {
        switch phase {
        case .working: nextBreakMin.map { "\($0)m" } ?? "OK"
        case .breakNow: "Break"
        case .onBreak: clearedInMin.map { "\($0)m" } ?? "Rest"
        case .cleared: "OK"
        }
    }
}

struct LockScreenView: View {
    let state: ShiftActivityAttributes.ContentState
    var body: some View {
        if state.phase == .breakNow {
            HStack(spacing: 14) {
                Image(systemName: "flame.fill").font(.system(size: 30)).foregroundStyle(W.bone)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Break now").font(W.num(34)).foregroundStyle(W.bone)
                    Text("Find shade. Drink water.").font(W.text(14)).foregroundStyle(W.bone.opacity(0.85))
                }
                Spacer()
                Text(state.bpm.map { "\($0)" } ?? "").font(W.num(28)).foregroundStyle(W.bone)
            }
            .padding(18)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: "flame.fill").foregroundStyle(state.phase.color)
                    Text(state.phase.title).font(W.text(14)).foregroundStyle(W.muted)
                    Spacer()
                    if let b = state.bpm {
                        Text("\(b)").font(W.num(22)).foregroundStyle(W.bone)
                        Text("bpm").font(W.text(13)).foregroundStyle(W.muted)
                    }
                }
                Text(state.heroText).font(W.num(38)).foregroundStyle(state.phase.color)
                    .contentTransition(.numericText(countsDown: true))
                if !state.stripes.isEmpty {
                    MiniStripes(values: state.stripes).frame(height: 14).clipShape(RoundedRectangle(cornerRadius: 2))
                }
            }
            .padding(16)
        }
    }
}
