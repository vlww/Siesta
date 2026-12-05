import SwiftUI

struct HistoryView: View {
    @Environment(Store.self) private var store
    @State private var open: PastShift?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("History").font(S.num(34, relativeTo: .largeTitle)).foregroundStyle(S.bone).padding(.top, 8)
                    if store.allShifts.isEmpty {
                        StateBanner(icon: "clock", title: "No sessions yet", text: "", tint: S.muted)
                    }
                    ForEach(Array(store.allShifts.enumerated()), id: \.element.id) { i, s in
                        Button { open = s } label: { ShiftCard(shift: s) }.buttonStyle(PressStyle()).enter(Double(i) * 0.05)
                    }
                    if !store.alertsLog.isEmpty { alerts }
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(S.bg)
            .navigationDestination(item: $open) { ShiftReplay(shift: $0) }
        }
        .onAppear(perform: openForShot)
        .onChange(of: store.allShifts.count) { openForShot() }
    }

    private func openForShot() {
        if store.shot == "pastshift", open == nil { open = store.allShifts.first(where: { $0.breaks > 0 }) ?? store.allShifts.first }
    }

    private var alerts: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Alerts").padding(.bottom, 8)
            ForEach(Array(store.alertsLog.prefix(12).enumerated()), id: \.offset) { _, a in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.reason).font(S.strong).foregroundStyle(S.bone)
                        if let m = a.minute { Caption("Minute \(Int(m))") }
                    }
                    Spacer()
                    Text(a.outcome ?? "Open").font(S.text(15, .medium))
                        .foregroundStyle(a.outcome == "Cleared" || a.outcome == "Break taken" ? S.shade : S.orange)
                }
                .padding(.vertical, 12)
                Rule()
            }
        }
    }
}

struct ShiftCard: View {
    let shift: PastShift
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(shift.startDate?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? shift.start)
                    .font(S.num(22, relativeTo: .title3)).foregroundStyle(S.bone)
                if let a = shift.startDate, let b = shift.endDate {
                    Caption("\(a.formatted(date: .omitted, time: .shortened)) – \(b.formatted(date: .omitted, time: .shortened))")
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(S.muted)
            }
            ShiftStripes(stripes: shift.stripes, minCols: 1).frame(height: 44)
            HStack(spacing: 16) {
                stat(Fmt.duration(shift.minutes), "")
                stat(String(format: "%.1f", shift.peak_strain), "peak strain", S.strain(shift.peak_strain))
                stat("\(shift.breaks)", shift.breaks == 1 ? "break" : "breaks", shift.breaks > 0 ? S.shade : S.bone)
            }
        }
        .padding(16)
        .background(S.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
    private func stat(_ v: String, _ l: String, _ c: Color = S.bone) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) { Text(v).font(S.num(24)).foregroundStyle(c).fixedSize(); if !l.isEmpty { Caption(l).fixedSize() } }
    }
}

/// A past shift, scrubbable minute by minute.
struct ShiftReplay: View {
    @Environment(Store.self) private var store
    let shift: PastShift
    @State private var at: Double = 0
    @State private var full = ShiftModel()

    var body: some View {
        let n = max(1, Int(at.rounded()) + 1)
        let m = full.prefix(n)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: -2) {
                    Text("Minute \(n - 1)").font(S.num(48)).foregroundStyle(S.bone).contentTransition(.numericText())
                    if let d = shift.startDate { Caption(d.formatted(.dateTime.weekday(.wide).month().day().hour().minute())) }
                }
                VStack(spacing: 6) {
                    ShiftStripes(stripes: full.stripes, minCols: 1).frame(height: 40)
                        .overlay(alignment: .leading) {
                            GeometryReader { g in
                                Rectangle().fill(S.bone).frame(width: 2, height: 52)
                                    .offset(x: g.size.width * CGFloat(at) / CGFloat(max(1, full.minutes.count - 1)) - 1, y: -6)
                            }
                        }
                    Slider(value: $at, in: 0...Double(max(1, full.minutes.count - 1)), step: 1)
                        .tint(S.bone)
                        .onChange(of: Int(at)) { UISelectionFeedbackGenerator().selectionChanged() }
                        .accessibilityLabel("Scrub the session")
                }
                if let h = m.hrNow, let c = m.coreNow, let st = m.strainNow {
                    HStack(spacing: 26) {
                        stat("\(Int(h))", "bpm")
                        stat(store.temp(c), "core temp, est.", S.core(c))
                        stat(String(format: "%.1f", st), "strain", S.strain(st))
                    }
                }
                if let a = shift.alerts.first(where: { Int($0.minute ?? -1) <= n - 1 && Int($0.minute ?? -1) > n - 4 }) {
                    StateBanner(icon: "exclamationmark.triangle.fill", title: "Break now · \(a.reason)", text: a.outcome ?? "No break taken", tint: S.ember)
                        .transition(.opacity)
                }
                StrainMap(minutes: m.minutes, core: m.core, hr: m.hr, limit: store.hrLimit, fmt: store.temp).frame(height: 230)
                Thermometer(core: m.coreNow, cone: [], fmt: store.temp).frame(height: 150)
            }
            .padding(20)
        }
        .background(S.bg)
        .toolbarBackground(S.bg, for: .navigationBar)
        .animation(S.spring, value: n)
        .onAppear {
            full.load(rows: shift.rows); full.age = store.age
            at = Double(shift.alerts.first?.minute ?? Double(full.minutes.count - 1))
        }
    }
    private func stat(_ v: String, _ l: String, _ c: Color = S.bone) -> some View {
        VStack(alignment: .leading, spacing: -4) { Text(v).font(S.num(30)).foregroundStyle(c); Caption(l) }
    }
}
