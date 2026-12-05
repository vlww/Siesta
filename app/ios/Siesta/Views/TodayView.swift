import SwiftUI

struct TodayView: View {
    @Environment(Store.self) private var store
    @State private var why: Signal?
    @State private var picked: String?

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                if let t = store.today {
                    hero(t).enter()
                    if t.score != nil { chips(t).enter(0.05).id("why") }
                    heat(t).enter(0.1).id("heat")
                    if !t.blocks.isEmpty { plan(t).enter(0.12).id("plan") }
                    acclim(t).enter(0.14).id("acclim")
                    if let s = t.score { risk(t, s).enter(0.16).id("risk") }
                    Caption("Readiness shift and work/rest splits are prototype rules, not an official standard.")
                        .padding(.bottom, 20)
                } else {
                    loading
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .refreshable { await store.refresh() }
        .onChange(of: store.today != nil) { _, ok in
            guard ok, let a = store.shotAnchor else { return }
            Task { try? await Task.sleep(for: .seconds(0.6)); proxy.scrollTo(a, anchor: .top) }
        }
        }
        .sheet(item: $why) { sig in
            WhySheet(signal: sig, history: store.today?.history ?? [], normal: sig.value(store.today?.normal))
        }
        .onAppear { if store.shot == "why", why == nil { why = .sleep } }
    }

    private var header: some View {
        HStack {
            Logo(height: 28)
            Spacer()
            if let t = store.today {
                Chip(text: "\(Int(t.heat.now.rounded()))° heat index", color: S.heat(t.heat.now))
            }
        }
        .padding(.top, 8)
    }

    // MARK: hero: the dial
    private func hero(_ t: Today) -> some View {
        VStack(spacing: 14) {
            if let s = t.score {
                ReadinessDial(score: s, size: 210)
                Text(t.sick ? "Sick day" : S.word(s)).font(S.num(34, relativeTo: .title)).foregroundStyle(S.readinessText(Double(s)))
                Text(headline(t, s)).font(S.body).foregroundStyle(S.muted).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                BaselineDial(nights: t.nights, needed: t.nights_needed)
                Text("Building your baseline").font(S.num(30, relativeTo: .title)).foregroundStyle(S.bone)
                Text("\(t.nights_needed) night\(t.nights_needed == 1 ? "" : "s") left. Wear the band to sleep; until then, follow the standard plan below.")
                    .font(S.body).foregroundStyle(S.muted).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func headline(_ t: Today, _ s: Int) -> String {
        if t.sick { return "Your signals look like you're getting sick. Light duty in the shade only." }
        guard let p = t.plan else { return "" }
        if p.light_duty_only { return "Light duty in the shade only today." }
        if let w = p.work_min, let r = p.rest_min { return "Work \(w) min, rest \(r) min in the shade." }
        return ""
    }

    // MARK: why
    private func chips(_ t: Today) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Why")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Signal.allCases) { sig in
                    let d = t.drivers.first { $0.name == sig.rawValue }
                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        why = sig
                    } label: {
                        WhyChip(signal: sig, value: d?.value ?? sig.value(t.history.last?.signals), normal: d?.normal ?? sig.value(t.normal),
                                worse: d?.worse ?? false)
                    }
                    .buttonStyle(PressStyle())
                }
            }
            Caption("Last night against your own normal. Tap for 14 nights.")
        }
    }

    // MARK: heat
    private func heat(_ t: Today) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle("Today's heat")
                Spacer()
                Text("\(Int((t.hours.map(\.hi).max() ?? t.heat.now).rounded()))°").font(S.num(28)).foregroundStyle(S.heat(t.hours.map(\.hi).max() ?? t.heat.now))
                Caption("peak")
            }
            HeatCurve(hours: t.hours, dangerFrom: t.danger_from.you).frame(height: 170)
            Text(heatLine(t)).font(S.body).foregroundStyle(S.bone).fixedSize(horizontal: false, vertical: true)
            if let l = t.heat.label { Caption(l) }
        }
    }

    private func heatLine(_ t: Today) -> String {
        if let you = t.danger_from.you {
            let gap = (t.danger_from.heat ?? you) - you
            return gap > 0 ? "For you, danger starts at \(Fmt.hour(you)), \(gap) hour\(gap == 1 ? "" : "s") before the forecast says." : "Danger from \(Fmt.hour(you))."
        }
        if let ex = t.extreme_from.you { return "Extreme caution from \(Fmt.hour(ex)) for you." }
        return "No danger window today."
    }

    // MARK: plan
    private func plan(_ t: Today) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle("Your plan")
                Spacer()
                if let p = t.plan, let w = p.work_min, let r = p.rest_min {
                    Text("\(w)/\(r)").font(S.num(28)).foregroundStyle(PlanTimeline.zoneColor(p.zone))
                    Caption("min")
                }
            }
            PlanTimeline(blocks: t.blocks, nowMinute: minuteNow)
            HStack(spacing: 14) {
                key(PlanTimeline.zoneColor(t.plan?.zone ?? "Caution"), "Work")
                key(S.shade, "Shade break")
            }
        }
    }
    private func key(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { Rectangle().fill(c).frame(width: 12, height: 8); Caption(t) }
    }
    private var minuteNow: Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: .now); return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    // MARK: acclimatization + nights
    private func acclim(_ t: Today) -> some View {
        let day = store.acclimatizationDay
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 18) {
                AcclimArc(day: day)
                VStack(alignment: .leading, spacing: 6) {
                    if day <= 7 {
                        Text("First week: highest risk").font(S.text(15, .semibold)).foregroundStyle(S.orange)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(S.orange.opacity(0.6), lineWidth: 1))
                        Text("Most heat deaths at work happen in the first week, before the body adapts.")
                            .font(S.label).foregroundStyle(S.muted).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(day >= 14 ? "Acclimatized" : "Adapting").font(S.text(15, .semibold)).foregroundStyle(S.shade)
                        Caption("Keep working in the heat to keep it.")
                    }
                }
            }
            if t.history.count > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    Caption("Readiness, last \(min(14, t.history.count)) nights")
                    NightStrip(nights: t.history)
                }
            }
        }
    }

    // MARK: risk map
    private func risk(_ t: Today, _ s: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Risk map")
            RiskMap(hi: t.heat.now, score: s, yesterday: t.history.dropLast().last?.score, picked: $picked)
                .frame(height: 220)
            Text(picked ?? "Tap a zone to see its rule. Faded dot: yesterday.")
                .font(S.body).foregroundStyle(picked == nil ? S.muted : S.bone)
                .contentTransition(.opacity)
        }
    }

    private var loading: some View {
        VStack(spacing: 14) {
            BaselineDial(nights: 0, needed: 3).redacted(reason: .placeholder)
            Caption(store.online ? "Loading today" : "Can't reach Siesta at \(store.server). Pull to retry.")
        }
        .frame(maxWidth: .infinity).padding(.top, 60)
    }
}

/// First days: the dial shows nights collected instead of a score.
struct BaselineDial: View {
    let nights: Int
    let needed: Int
    var body: some View {
        let total = max(1, nights + needed)
        ZStack {
            ForEach(0..<total, id: \.self) { i in
                Circle().trim(from: Double(i) / Double(total) + 0.01, to: Double(i + 1) / Double(total) - 0.01)
                    .stroke(i < nights ? S.shade : S.rule, style: StrokeStyle(lineWidth: 12, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: -6) {
                Text("\(nights)").font(S.num(80)).foregroundStyle(S.bone)
                Caption("of \(total) nights")
            }
        }
        .frame(width: 200, height: 200)
        .accessibilityElement()
        .accessibilityLabel("Baseline: \(nights) of \(total) nights collected")
    }
}
