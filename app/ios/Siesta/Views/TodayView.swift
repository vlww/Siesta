import SwiftUI

struct TodayView: View {
    @Environment(Store.self) private var store
    @State private var showWhy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                HStack { Logo(height: 26); Spacer(); BandPill() }
                if !store.loaded {
                    Loading()
                } else if let me = store.me, let score = me.score {
                    readiness(me, score)
                    heatNow
                    plan(me)
                    PrimaryButton(title: store.shift.map { $0.shift_state != "off" } == true ? "Back to shift" : "Start shift") {
                        store.startShift()
                    }
                } else if store.me != nil {
                    firstDay
                } else {
                    Offline()
                }
            }
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 32)
        }
        .refreshable { await store.refresh() }
    }

    private func readiness(_ me: Me, _ score: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label14("Heat readiness")
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text("\(score)").font(S.display(120)).foregroundStyle(S.readiness(Double(score))).monospacedDigit()
                Text(me.sick ? "Low" : (me.band ?? "")).font(S.display(48)).foregroundStyle(S.bone)
            }
            .frame(height: 112)
            ReadinessScale(score: score)
            Button { withAnimation(.easeOut(duration: 0.2)) { showWhy.toggle() } } label: {
                HStack(spacing: 6) {
                    Text("Why").font(.system(size: 18, weight: .semibold))
                    Image(systemName: showWhy ? "chevron.up" : "chevron.down").font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(S.muted)
            }
            .buttonStyle(.plain)
            if showWhy {
                VStack(spacing: 0) {
                    ForEach(Array(why(me).enumerated()), id: \.offset) { _, d in
                        HStack {
                            Text(d.name).font(S.body).foregroundStyle(S.bone)
                            Spacer()
                            Text(fmt(d.value, d.unit)).font(S.body).foregroundStyle(d.worse ? S.orange : S.bone)
                            Text("normal \(fmt(d.normal, d.unit))").font(S.small).foregroundStyle(S.muted).frame(width: 128, alignment: .trailing)
                        }
                        .padding(.vertical, 10)
                        .overlay(alignment: .top) { Rectangle().fill(S.rule).frame(height: 1) }
                    }
                }
            }
        }
    }

    private func why(_ me: Me) -> [Driver] {
        Array((me.drivers.filter(\.worse) + me.drivers.filter { !$0.worse }).prefix(3))
    }

    private func fmt(_ v: Double?, _ unit: String) -> String {
        guard let v else { return "–" }
        if unit == "min" { return "\(Int(v) / 60)h \(Int(v) % 60)m" }
        return unit == "/min" ? String(format: "%.1f", v) : "\(Int(v.rounded())) \(unit)"
    }

    private var heatNow: some View {
        HStack(alignment: .bottom, spacing: 40) {
            VStack(alignment: .leading, spacing: 2) {
                Label14("Heat index now")
                Text(store.heat.map { "\(Int($0.heat_index_f.rounded()))°" } ?? "–").font(S.display(48)).foregroundStyle(S.amber)
            }
            VStack(alignment: .leading, spacing: 2) {
                Label14("Peak today")
                Text(store.heat?.peak_f.map { "\(Int($0.rounded()))°" } ?? "–").font(S.display(48)).foregroundStyle(S.bone)
            }
            Spacer()
        }
    }

    @ViewBuilder private func plan(_ me: Me) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label14("Today's plan")
            if let p = me.plan, let w = p.work_min, let r = p.rest_min {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(w) min").font(S.display(24)).foregroundStyle(S.orange)
                    Text("work").font(S.body).foregroundStyle(S.muted)
                    Text("\(r) min").font(S.display(24)).foregroundStyle(S.shade).padding(.leading, 12)
                    Text("rest").font(S.body).foregroundStyle(S.muted)
                }
                PlanTimeline(work: w, rest: r, start: Date())
            } else if me.plan?.light_duty_only == true {
                Text("Light duty only").font(S.display(24)).foregroundStyle(S.ember)
            } else {
                Text("No limits today").font(S.display(24)).foregroundStyle(S.shade)
            }
        }
    }

    private var firstDay: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label14("Heat readiness")
            Text("First day").font(S.display(48)).foregroundStyle(S.bone)
            Text("Wear your band tonight.").font(S.body).foregroundStyle(S.muted)
        }
    }
}

struct Loading: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label14("Heat readiness")
            Rectangle().fill(S.surface).frame(width: 160, height: 112)
            Rectangle().fill(S.surface).frame(height: 8)
        }
    }
}

struct Offline: View {
    @Environment(Store.self) private var store
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("No connection").font(S.display(48)).foregroundStyle(S.bone)
            Text("Check Wi-Fi, then pull to refresh.").font(S.body).foregroundStyle(S.muted)
        }
    }
}

/// Band status: connected / off wrist / battery. One short word, color carries meaning.
struct BandPill: View {
    @Environment(Store.self) private var store
    var body: some View {
        let (text, color) = state
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.system(size: 15, weight: .medium)).foregroundStyle(S.bone)
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .overlay(Capsule().stroke(S.rule, lineWidth: 1))
    }
    private var state: (String, Color) {
        if !store.online { return ("Offline", S.ember) }
        let b = store.shift?.band
        if store.isStale { return ("No signal", S.amber) }
        if b?.worn == false { return ("Off wrist", S.amber) }
        if let bat = b?.battery, bat < 20 { return ("Battery \(bat)%", S.amber) }
        if b?.connected == true { return ("Band on", S.shade) }
        return ("No band", S.muted)
    }
}
