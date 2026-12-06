import SwiftUI

struct ShiftView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                if let banner { banner.enter() }
                if store.onShift {
                    NextBreakHero().enter()
                    if store.state == "working" || store.state == "cleared" {
                        QuietButton(title: "Take a break", color: S.shade) { store.takeOwnBreak() }
                    }
                    PrimaryButton(title: "End session", bg: S.surface, fg: S.bone) { store.endShift() }
                        .id("actions")
                    CallHelpButton().frame(maxWidth: .infinity)
                    if let level = store.heatLevel { HeatCheck(level: level).enter(0.08).id("heat") }
                    vitals
                    live.opacity(dimmed ? 0.45 : 1).animation(S.spring, value: dimmed)
                        .padding(.bottom, 24)
                } else {
                    idle.enter()
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .onChange(of: store.model.minutes.count > 3) { _, ok in
            guard ok, let a = store.shotAnchor else { return }
            Task { try? await Task.sleep(for: .seconds(0.6)); withAnimation { proxy.scrollTo(a, anchor: .top) } }
        }
        }
        .sheet(item: $store.summary) { ShiftSummaryView(summary: $0).environment(store) }
    }

    private var dimmed: Bool { store.isStale || store.offWrist }

    private var header: some View {
        HStack {
            Text("Live").font(S.num(34, relativeTo: .largeTitle)).foregroundStyle(S.bone)
            Spacer()
            bandChip
        }
        .padding(.top, 8)
    }

    @ViewBuilder private var bandChip: some View {
        if store.offWrist { Chip(text: "Off wrist", color: S.orange) }
        else if store.isStale { Chip(text: "Reconnecting", color: S.orange) }
        else if !store.online { Chip(text: "Offline", color: S.muted) }
        else if store.onShift { LightChip(light: store.band.light) }
        else if store.band.paired || store.band.connected { Chip(text: "Band ready", color: S.shade) }
        else { Chip(text: "Band not paired", color: S.muted) }
    }

    private var banner: AnyView? {
        if store.offWrist {
            return AnyView(StateBanner(icon: "hand.raised", title: "Band off your wrist", text: "Alerts pause until it's back.", tint: S.orange))
        }
        if store.isStale {
            let age = Int((store.shift?.last_reading_age_s ?? 180) / 60)
            return AnyView(StateBanner(icon: "antenna.radiowaves.left.and.right", title: "No reading for \(max(2, age)) min",
                                       text: "Reconnecting to your band.", tint: S.orange))
        }
        if store.local != nil && store.onShift {
            return AnyView(StateBanner(icon: "wifi.slash", title: "Offline session", text: "Alerts run on this phone.", tint: S.muted))
        }
        if !store.online && store.onShift {
            return AnyView(StateBanner(icon: "wifi.slash", title: "No network", text: "Reconnecting to the server.", tint: S.muted))
        }
        if let b = store.lowBattery {
            return AnyView(StateBanner(icon: "battery.25", title: "Band battery \(b)%", text: "Charge it on your break.", tint: S.amber))
        }
        return nil
    }

    /// Small live chips: breathing and SpO2, shown only when the band sends them.
    @ViewBuilder private var vitals: some View {
        let items: [(String, String, String)] = [
            store.breathing.map { ("Breathing", "\(Int($0.rounded()))", "/min") },
            store.spo2.map { ("SpO₂", "\(Int($0.rounded()))", "%") },
        ].compactMap { $0 }
        if !items.isEmpty {
            HStack(spacing: 10) {
                ForEach(items, id: \.0) { k, v, u in
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Caption(k)
                        Text(v).font(S.num(22)).foregroundStyle(S.bone).contentTransition(.numericText())
                        Caption(u)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(S.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Spacer()
            }
            .transition(.opacity)
        }
    }

    private var live: some View {
        let m = store.model
        let data = ChartData.build(model: m, secs: store.secs, band: store.bandMinutes, alerts: store.shift?.alerts_log ?? [], limit: store.hrLimit)
        return VStack(alignment: .leading, spacing: 26) {
            let tint = store.provisional ? S.cream : S.bone
            if store.provisional { Caption("Estimates until the first full minute", color: S.cream) }
            ShiftCharts(data: data, fmt: store.temp, tint: tint).id("charts")
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle("Strain map")
                    Spacer()
                    if let s = store.strainLive { Caption(Strain.zone(s).rawValue, color: S.strain(s)) }
                }
                if store.provisional {
                    StrainMap(minutes: store.secs.map(\.t), core: store.secs.map(\.core), hr: store.secs.map(\.hr),
                              limit: store.hrLimit, fmt: store.temp, tint: tint).frame(height: 230)
                } else {
                    StrainMap(minutes: m.minutes, core: m.core, hr: m.hr, limit: store.hrLimit, fmt: store.temp).frame(height: 230)
                }
            }
            .id("strain")
        }
    }

    private var idle: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let first = store.today?.blocks.first(where: { $0.kind == "work" }) {
                ZStack {
                    Ring(frac: 0, color: S.bone, width: 10)
                    VStack(spacing: -6) {
                        Text("\(first.end - first.start)").font(S.num(80)).foregroundStyle(S.bone)
                        Caption("min to first break")
                    }
                }
                .frame(width: 220, height: 220)
                .frame(maxWidth: .infinity)
            }
            PrimaryButton(title: "Start session") { store.startShift() }
            CallHelpButton().frame(maxWidth: .infinity)
            if let last = store.allShifts.first {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        SectionTitle("Last session")
                        Spacer()
                        Caption("\(Fmt.duration(last.minutes)) · peak \(String(format: "%.1f", last.peak_strain))")
                    }
                    ShiftStripes(stripes: last.stripes, minCols: 1).frame(height: 30)
                }
            }
        }
    }
}

/// The band's light, as a chip: what the wrist shows right now.
struct LightChip: View {
    let light: BandLight
    var body: some View {
        let (text, color): (String, Color) = switch light {
        case .breakNow, .flash: ("Band red", S.ember)
        case .elevated: ("Band yellow", S.amber)
        case .working: ("Band green", Color(hex: 0x7cc47f))
        case .cleared: ("Band purple", Color(hex: 0xb48ad8))
        case .pairing, .paired, .starting, .onBreak: ("Band blue", Color(hex: 0x6f9fd8))
        case .off: ("Band on", S.shade)
        }
        Chip(text: text, color: color)
    }
}

/// The hero: minutes to the next break inside a ring that empties as it runs down.
struct NextBreakHero: View {
    @Environment(Store.self) private var store
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let nb = store.breakEstimate(at: ctx.date)
            let shown = nb.map { min(99, Int($0.rounded(.up))) }
            let color: Color = (nb ?? 99) <= 2 ? S.ember : (nb ?? 99) <= 5 ? S.orange : S.bone
            ZStack {
                Ring(frac: nb.map { $0 / 30 } ?? 1, color: nb == nil ? S.shade : color, width: 12)
                VStack(spacing: -10) {
                    if let shown {
                        Text("\(shown)").font(S.num(110)).foregroundStyle(color)
                            .contentTransition(.numericText(countsDown: true)).monospacedDigit()
                            .animation(S.spring, value: shown)
                        Text("min to next break").font(S.text(15, .medium)).foregroundStyle(S.muted)
                    } else {
                        Text("Steady").font(S.num(64)).foregroundStyle(S.shade)
                        Text("no break due").font(S.text(15, .medium)).foregroundStyle(S.muted)
                    }
                }
            }
            .frame(width: 250, height: 250)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) {
                if let nb {
                    Text("Around \(ctx.date.addingTimeInterval(nb * 60 / max(1, store.shift?.rate ?? 1)).formatted(date: .omitted, time: .shortened))")
                        .font(S.text(15, .semibold)).foregroundStyle(S.bone.opacity(0.85))
                        .contentTransition(.numericText()).offset(y: 30)
                }
            }
            .padding(.bottom, nb == nil ? 0 : 30)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(shown.map { "Next break in about \($0) minutes" } ?? "No break due")
        }
    }
}

/// End shift: what the shift took, saved to History when it came from the band.
struct ShiftSummaryView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let summary: ShiftSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Capsule().fill(S.rule).frame(width: 40, height: 4).frame(maxWidth: .infinity).padding(.top, 8)
            VStack(alignment: .leading, spacing: -4) {
                Text("Session done").font(S.num(40, relativeTo: .largeTitle)).foregroundStyle(S.bone)
                Caption("\(summary.start.formatted(date: .omitted, time: .shortened)) – \(summary.end.formatted(date: .omitted, time: .shortened))")
            }
            Text(Fmt.duration(summary.minutes)).font(S.num(80)).foregroundStyle(S.bone)
            ShiftStripes(stripes: summary.stripes, minCols: 1).frame(height: 56)
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 16) {
                GridRow {
                    stat(String(format: "%.1f", summary.peak), "peak strain", S.strain(summary.peak))
                    stat("\(summary.breaks)", summary.breaks == 1 ? "break" : "breaks", S.shade)
                }
                GridRow {
                    stat("\(summary.nearLimit)", "min near limit", summary.nearLimit > 0 ? S.orange : S.bone)
                    stat("\(summary.alerts.count)", summary.alerts.count == 1 ? "alert" : "alerts", summary.alerts.isEmpty ? S.bone : S.ember)
                }
            }
            Spacer()
            PrimaryButton(title: "Done") { dismiss() }
        }
        .padding(24)
        .background(S.bg.ignoresSafeArea())
        .presentationBackground(S.bg)
        .presentationDetents([.large])
    }

    private func stat(_ v: String, _ l: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: -4) { Text(v).font(S.num(40)).foregroundStyle(c); Caption(l) }
    }
}

struct StateBanner: View {
    let icon: String
    let title: String
    let text: String
    let tint: Color
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(tint).frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(S.strong).foregroundStyle(S.bone)
                if !text.isEmpty { Text(text).font(S.label).foregroundStyle(S.muted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .overlay(alignment: .leading) { Rectangle().fill(tint).frame(width: 3) }
        .background(S.surface)
        .accessibilityElement(children: .combine)
    }
}

/// Heat check: one plain word for how hot you're running, and how close heart rate and core temp are to their limits.
struct HeatCheck: View {
    @Environment(Store.self) private var store
    let level: Store.HeatLevel
    var body: some View {
        let m = store.model
        let L = Double(store.hrLimit)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(level.word).font(S.num(34, relativeTo: .title)).foregroundStyle(level.color)
                    .contentTransition(.opacity).animation(S.spring, value: level)
                Text(level.advice).font(S.body).foregroundStyle(S.bone)
            }
            if let h = m.hrNow {
                LimitBar(title: "Heart rate", value: "\(Int(h))", unit: "/ \(store.hrLimit) bpm",
                         x: h, lo: 60, edges: [0.8 * L, 0.9 * L, L], hi: 1.12 * L, limit: L)
            }
            if let c = m.coreNow {
                LimitBar(title: "Core temp, est.", value: store.temp(c), unit: "/ \(store.temp(Strain.coreLimit))",
                         x: c, lo: 36.8, edges: [37.3, 37.5, 37.7], hi: 38.3, limit: Strain.coreLimit)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A thin bar in four heat colors (fine → too hot), your value as a dot, the limit as a tick.
struct LimitBar: View {
    let title: String
    let value: String
    let unit: String
    let x: Double
    let lo: Double
    let edges: [Double]      // fine | warm | hot | too hot
    let hi: Double
    let limit: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Caption(title)
                Spacer()
                Text(value).font(S.num(20)).foregroundStyle(S.bone).contentTransition(.numericText())
                Caption(unit)
            }
            GeometryReader { g in
                let w = g.size.width
                let pos = { (v: Double) in CGFloat((min(hi, max(lo, v)) - lo) / (hi - lo)) * w }
                let cuts = [lo] + edges + [hi]
                let colors = [S.shade, S.amber, S.orange, S.ember]
                ZStack(alignment: .leading) {
                    ForEach(0..<4, id: \.self) { i in
                        Rectangle().fill(colors[i].opacity(0.55))
                            .frame(width: max(0, pos(cuts[i + 1]) - pos(cuts[i]) - 2), height: 6)
                            .offset(x: pos(cuts[i]))
                    }
                    Rectangle().fill(S.bone).frame(width: 2, height: 16).offset(x: pos(limit) - 1)
                    Circle().fill(S.bone).frame(width: 14, height: 14)
                        .overlay(Circle().stroke(S.bg, lineWidth: 3))
                        .offset(x: pos(x) - 7)
                        .animation(S.spring, value: x)
                }
                .frame(height: 16)
            }
            .frame(height: 16)
        }
    }
}
