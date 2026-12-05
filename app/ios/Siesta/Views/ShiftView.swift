import SwiftUI

struct ShiftView: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                if let banner { banner.enter() }
                if store.onShift {
                    NextBreakHero().enter()
                    live.opacity(dimmed ? 0.45 : 1).animation(S.spring, value: dimmed)
                    PrimaryButton(title: "End shift", bg: S.surface, fg: S.bone) { store.endShift() }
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
    }

    private var dimmed: Bool { store.isStale || store.offWrist }

    private var header: some View {
        HStack {
            Text("Shift").font(S.num(34, relativeTo: .largeTitle)).foregroundStyle(S.bone)
            Spacer()
            bandChip
        }
        .padding(.top, 8)
    }

    @ViewBuilder private var bandChip: some View {
        let replay = store.shift == nil || !store.band.available
        if store.offWrist { Chip(text: "Off wrist", color: S.orange) }
        else if store.isStale { Chip(text: "Reconnecting", color: S.orange) }
        else if !store.online { Chip(text: "Offline", color: S.muted) }
        else if store.onShift { Chip(text: replay ? "Sample shift" : "Band on", color: S.shade) }
        else if store.band.paired || store.band.connected { Chip(text: "Band ready", color: S.shade) }
        else { Chip(text: "Band not paired", color: S.muted) }
    }

    private var banner: AnyView? {
        if store.offWrist {
            return AnyView(StateBanner(icon: "hand.raised", title: "Band is off your wrist",
                                       text: "Put it back on, snug above the wrist bone. Siesta pauses alerts until it reads your pulse.", tint: S.orange))
        }
        if store.isStale {
            let age = Int((store.shift?.last_reading_age_s ?? 180) / 60)
            return AnyView(StateBanner(icon: "antenna.radiowaves.left.and.right", title: "No reading for \(max(2, age)) min",
                                       text: "Reconnecting to your band. Last numbers shown faded.", tint: S.orange))
        }
        if !store.online && store.onShift {
            return AnyView(StateBanner(icon: "wifi.slash", title: "No network",
                                       text: "Alerts still run on your phone. Updates for your crew lead are queued.", tint: S.muted))
        }
        if let b = store.band.battery, b < 20 {
            return AnyView(StateBanner(icon: "battery.25", title: "Band battery \(b)%", text: "Charge it on your next break.", tint: S.amber))
        }
        return nil
    }

    private var live: some View {
        let m = store.model
        return VStack(alignment: .leading, spacing: 24) {
            PulseRibbon(beats: store.beats, ibi: store.lastIbi, hr: m.hrNow, limit: store.hrLimit, live: !dimmed)
                .frame(height: 130).id("pulse")
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle("Core temp")
                    Caption("est.")
                    Spacer()
                    Text(m.coreNow.map(store.temp) ?? "–").font(S.num(34)).foregroundStyle(m.coreNow.map(S.core) ?? S.muted)
                        .contentTransition(.numericText()).animation(S.spring, value: m.coreNow)
                }
                Thermometer(core: m.coreNow, cone: m.cone, dim: dimmed, fmt: store.temp).frame(height: 190)
                if let p = m.projected10 {
                    Text(coneLine(p)).font(S.body).foregroundStyle(p.hi >= Strain.coreLimit ? S.orange : S.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle("Strain")
                    Spacer()
                    Text(m.strainNow.map { String(format: "%.1f", $0) } ?? "–").font(S.num(34)).foregroundStyle(m.strainNow.map(S.strain) ?? S.muted)
                    Caption(m.strainNow.map { Strain.zone($0).rawValue } ?? "")
                }
                StrainMap(minutes: m.minutes, core: m.core, hr: m.hr, limit: store.hrLimit, fmt: store.temp).frame(height: 230)
            }
            .id("strain")
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Caption("This shift, one stripe a minute")
                    Spacer()
                    Caption(m.minutes.last.map { Fmt.hm($0 + 1) } ?? "")
                }
                ShiftStripes(stripes: m.stripes).frame(height: 34)
            }
            if store.shift?.rate ?? 1 > 1 || !store.band.available {
                Caption("Sample shift from an earlier indoor cycling session\(store.shift.map { $0.rate > 1 ? ", \(Int($0.rate))x speed" : "" } ?? ""). Core temp and strain are estimates from heart rate.")
            }
        }
    }

    private func coneLine(_ p: CoreTemp.ConePoint) -> String {
        if p.hi >= Strain.coreLimit {
            return "In 10 min: \(store.temp(p.core)), could reach \(store.temp(p.hi)). The \(store.temp(Strain.coreLimit)) limit is inside the range."
        }
        return "In 10 min: about \(store.temp(p.core)) (\(store.temp(p.lo)) to \(store.temp(p.hi)))."
    }

    private var idle: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(spacing: 12) {
                ZStack {
                    Ring(frac: 0, color: S.bone, width: 10)
                    VStack(spacing: -6) {
                        Text(planText).font(S.num(64)).foregroundStyle(S.bone)
                        Caption("work / rest, min")
                    }
                }
                .frame(width: 220, height: 220)
                Text("Start your shift and Siesta counts down to every break.").font(S.body).foregroundStyle(S.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            PrimaryButton(title: "Start shift") { store.startShift() }
            if let last = store.history.first {
                VStack(alignment: .leading, spacing: 8) {
                    Caption("Last shift · \(last.minutes) min · peak strain \(String(format: "%.1f", last.peak_strain))")
                    ShiftStripes(stripes: last.stripes).frame(height: 30)
                }
            }
            PulseRibbon(beats: [], ibi: 0.8, hr: nil, limit: store.hrLimit, live: false).frame(height: 110)
        }
    }

    private var planText: String {
        guard let p = store.today?.plan, let w = p.work_min, let r = p.rest_min else { return "–" }
        return "\(w)/\(r)"
    }
}

/// The hero: minutes to the next break inside a ring that empties as the block runs down.
struct NextBreakHero: View {
    @Environment(Store.self) private var store
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let nb = store.nextBreak(at: ctx.date)
            let m = store.model
            let work = Double(store.shift?.work_min ?? 50)
            let frac = nb.map { $0 / work } ?? 0
            let cut = (m.nextBreak.predicted ?? 999) < (m.nextBreak.planned ?? 999)
            let color: Color = (nb ?? 99) <= 2 ? S.ember : cut ? S.orange : S.bone
            VStack(spacing: 14) {
                ZStack {
                    Ring(frac: frac, color: color, width: 12)
                    VStack(spacing: -10) {
                        Text(nb.map { "\(Int($0.rounded(.up)))" } ?? "–").font(S.num(110)).foregroundStyle(color)
                            .contentTransition(.numericText(countsDown: true)).monospacedDigit()
                            .animation(S.spring, value: nb.map { Int($0.rounded(.up)) })
                        Text("min to next break").font(S.text(15, .medium)).foregroundStyle(S.muted)
                    }
                }
                .frame(width: 250, height: 250)
                Text(subline(cut: cut, planned: m.nextBreak.planned, at: ctx.date))
                    .font(S.text(16, .medium)).foregroundStyle(cut ? S.orange : S.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(nb.map { "Next break in \(Int($0.rounded(.up))) minutes" } ?? "Next break unknown")
        }
    }

    private func subline(cut: Bool, planned: Double?, at now: Date) -> String {
        guard let p = planned else { return "Strain decides your next break" }
        let at = now.addingTimeInterval(max(0, p) * 60 / max(1, store.shift?.rate ?? 1))
        let clock = at.formatted(date: .omitted, time: .shortened)
        return cut ? "Planned \(clock) · Strain is cutting it short" : "Planned \(clock) · Strain could cut it short"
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
                Text(text).font(S.label).foregroundStyle(S.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .overlay(alignment: .leading) { Rectangle().fill(tint).frame(width: 3) }
        .background(S.surface)
        .accessibilityElement(children: .combine)
    }
}
