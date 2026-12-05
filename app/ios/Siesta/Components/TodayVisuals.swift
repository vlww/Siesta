import SwiftUI
import Charts

/// Signal key in Night.signals for each readiness driver.
enum Signal: String, CaseIterable, Identifiable {
    case sleep = "Sleep", rhr = "Resting heart rate", hrv = "HRV", rr = "Breathing rate"
    var id: String { rawValue }
    var short: String { self == .rhr ? "Resting HR" : self == .rr ? "Breathing" : rawValue }
    func value(_ s: Signals?) -> Double? {
        switch self { case .sleep: s?.asleep; case .rhr: s?.rhr; case .hrv: s?.hrv; case .rr: s?.rr }
    }
    /// Higher is better for sleep and HRV, worse for resting HR and breathing rate.
    var higherIsBetter: Bool { self == .sleep || self == .hrv }
    func format(_ v: Double) -> String {
        switch self {
        case .sleep: "\(Int(v) / 60)h \(String(format: "%02d", Int(v) % 60))m"
        case .rhr: "\(Int(v.rounded())) bpm"
        case .hrv: "\(Int(v.rounded())) ms"
        case .rr: String(format: "%.1f /min", v)
        }
    }
}

// MARK: - Why chips: last night vs. your normal
struct WhyChip: View {
    let signal: Signal
    let value: Double?
    let normal: Double?
    let worse: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Caption(signal.short)
            Text(value.map(signal.format) ?? "No data").font(S.num(22, relativeTo: .title3)).foregroundStyle(worse ? S.orange : S.bone)
                .lineLimit(1).minimumScaleFactor(0.7)
            // track centred on normal: the dot sits left (worse) or right (better)
            GeometryReader { g in
                let d = deviation, w = g.size.width
                ZStack(alignment: .leading) {
                    Rectangle().fill(S.rule).frame(height: 2).frame(maxHeight: .infinity)
                    Rectangle().fill(S.muted).frame(width: 1.5, height: 10).position(x: w / 2, y: 5)
                    Circle().fill(worse ? S.orange : S.shade).frame(width: 9, height: 9)
                        .position(x: w / 2 + CGFloat(d) * w / 2, y: 5)
                }
            }
            .frame(height: 10)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(S.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(signal.rawValue) \(value.map(signal.format) ?? "unavailable"), \(worse ? "worse" : "no worse") than your normal")
        .accessibilityHint("Shows 14 nights")
    }
    /// -1 … 1, negative = worse than normal.
    private var deviation: Double {
        guard let v = value, let n = normal, n > 0 else { return 0 }
        let r = (v - n) / n / 0.3
        return max(-0.9, min(0.9, signal.higherIsBetter ? r : -r))
    }
}

/// Tap a chip: 14 nights of that signal, your normal shaded (mean ± 1 SD of your nights).
struct WhySheet: View {
    let signal: Signal
    let history: [Night]
    let normal: Double?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let pts = history.compactMap { n in signal.value(n.signals).flatMap { v in n.day.map { ($0, v) } } }
        let vals = pts.map(\.1)
        let mean = normal ?? (vals.isEmpty ? 0 : vals.reduce(0, +) / Double(vals.count))
        let sd = vals.count > 2 ? (vals.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(vals.count - 1)).squareRoot() : mean * 0.08
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(signal.rawValue).font(S.num(30, relativeTo: .title)).foregroundStyle(S.bone)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(S.muted).padding(10) }
                    .accessibilityLabel("Close")
            }
            if let last = pts.last {
                Text(explain(last.1, mean)).font(S.body).foregroundStyle(S.muted).fixedSize(horizontal: false, vertical: true)
            }
            Chart {
                RectangleMark(xStart: .value("from", pts.first?.0 ?? .now), xEnd: .value("to", pts.last?.0 ?? .now),
                              yStart: .value("lo", mean - sd), yEnd: .value("hi", mean + sd))
                    .foregroundStyle(S.shade.opacity(0.14))
                RuleMark(y: .value("normal", mean)).foregroundStyle(S.shade.opacity(0.7)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .annotation(position: .top, alignment: .leading) { Caption("Your normal", color: S.shade) }
                ForEach(Array(pts.enumerated()), id: \.offset) { i, p in
                    LineMark(x: .value("night", p.0), y: .value(signal.rawValue, p.1)).foregroundStyle(S.bone.opacity(0.5))
                    PointMark(x: .value("night", p.0), y: .value(signal.rawValue, p.1))
                        .foregroundStyle(i == pts.count - 1 ? S.orange : S.bone).symbolSize(i == pts.count - 1 ? 110 : 34)
                }
            }
            .chartYScale(domain: (min(vals.min() ?? mean, mean - sd) * 0.92)...(max(vals.max() ?? mean, mean + sd) * 1.06))
            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                AxisValueLabel { if let d = v.as(Double.self) { Text(signal.format(d)).font(S.label).foregroundStyle(S.muted) } } } }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day()).font(S.label).foregroundStyle(S.muted) } }
            .frame(height: 230)
            Spacer(minLength: 0)
        }
        .padding(22)
        .background(S.bg)
        .presentationDetents([.medium])
        .presentationBackground(S.bg)
    }

    private func explain(_ v: Double, _ n: Double) -> String {
        let pct = n > 0 ? abs(v - n) / n * 100 : 0
        if pct < 4 { return "Last night \(signal.format(v)), at normal" }
        let dir = v > n ? "above" : "below"
        let bad = signal.higherIsBetter ? v < n : v > n
        return "Last night: \(signal.format(v)), \(Int(pct.rounded()))% \(dir) your normal. " + (bad ? "That lowers today's readiness." : "That helps today's readiness.")
    }
}

// MARK: - 14-night strip
struct NightStrip: View {
    let nights: [Night]
    var body: some View {
        let shown = Array(nights.suffix(14))
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(shown.enumerated()), id: \.offset) { i, n in
                let last = i == shown.count - 1
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(n.sick ? S.crimson : S.readiness(Double(n.score)).opacity(last ? 1 : 0.7))
                        .frame(height: max(6, CGFloat(n.score) * 0.5))
                    Text(n.day.map { Self.letter($0) } ?? "").font(S.label).foregroundStyle(last ? S.bone : S.muted)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 72, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last \(shown.count) nights of readiness: " + shown.map { "\($0.score)" }.joined(separator: ", "))
    }
    static func letter(_ d: Date) -> String { String(d.formatted(.dateTime.weekday(.narrow))) }
}

// MARK: - Heat curve: NWS heat index by hour, and "your heat" (readiness-adjusted, dashed)
struct HeatCurve: View {
    let hours: [HourHeat]
    let dangerFrom: Int?
    var compact = false
    var body: some View {
        let lo = (hours.map(\.hi).min() ?? 70) - 4, hi = max(115, (hours.map(\.eff).max() ?? 100) + 3)
        Chart {
            ForEach([(90.0, 103.0, S.orange, 0.10), (103.0, 125.0, S.ember, 0.16)], id: \.0) { b in
                RectangleMark(xStart: .value("a", hours.first?.hour ?? 6), xEnd: .value("b", hours.last?.hour ?? 20),
                              yStart: .value("lo", max(lo, b.0)), yEnd: .value("hi", min(hi, b.1)))
                    .foregroundStyle(b.2.opacity(b.3))
            }
            ForEach(hours, id: \.hour) { h in
                LineMark(x: .value("Hour", h.hour), y: .value("Heat index", h.hi), series: .value("s", "NWS"))
                    .foregroundStyle(S.bone.opacity(0.75)).lineStyle(StrokeStyle(lineWidth: 2)).interpolationMethod(.monotone)
                LineMark(x: .value("Hour", h.hour), y: .value("Your heat", h.eff), series: .value("s", "You"))
                    .foregroundStyle(S.orange).lineStyle(StrokeStyle(lineWidth: 2.5, dash: [5, 4])).interpolationMethod(.monotone)
            }
            if let d = dangerFrom {
                RuleMark(x: .value("Danger", d)).foregroundStyle(S.ember).lineStyle(StrokeStyle(lineWidth: 1.5))
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text("Danger from \(Fmt.hour(d))").font(S.text(13, .semibold)).foregroundStyle(S.ember)
                    }
            }
            if !compact, let peak = hours.max(by: { $0.eff < $1.eff }) {
                PointMark(x: .value("Hour", peak.hour), y: .value("Your heat", peak.eff)).symbolSize(0)
                    .annotation(position: .top, spacing: 2) { Caption("For you", color: S.orange) }
                PointMark(x: .value("Hour", peak.hour), y: .value("Heat index", peak.hi)).symbolSize(0)
                    .annotation(position: .bottom, spacing: 2) { Caption("Weather") }
            }
        }
        .chartYScale(domain: lo...hi)
        .chartXScale(domain: (hours.first?.hour ?? 6)...(hours.last?.hour ?? 20))
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartXAxis {
            AxisMarks(values: [8, 12, 16, 20].filter { h in hours.contains { $0.hour == h } }) { v in
                AxisValueLabel { if let h = v.as(Int.self) { Text(Fmt.hour(h)).font(S.label).foregroundStyle(S.muted) } }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(dangerFrom.map { "Heat by hour, danger from \(Fmt.hour($0))" } ?? "Heat by hour, no danger today")
    }
}

// MARK: - Plan timeline (work blocks by zone, shade breaks)
struct PlanTimeline: View {
    let blocks: [Block]
    var nowMinute: Int? = nil
    var body: some View {
        let start = blocks.first?.start ?? 480, end = blocks.last?.end ?? 960
        VStack(spacing: 6) {
            GeometryReader { g in
                let x = { (m: Int) in g.size.width * CGFloat(m - start) / CGFloat(max(1, end - start)) }
                ZStack(alignment: .topLeading) {
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in
                        let rest = b.kind == "reset" || b.kind == "cooldown" || b.kind == "rest"
                        Rectangle()
                            .fill(b.kind == "cooldown" ? S.shade : rest ? S.shade.opacity(0.6) : Self.zoneColor(b.zone))
                            .frame(width: max(rest ? 2 : 1, x(b.end) - x(b.start) - (rest ? 0 : 1.5)), height: b.kind == "cooldown" ? 26 : rest ? 16 : 26)
                            .offset(x: x(b.start), y: rest && b.kind != "cooldown" ? 5 : 0)
                    }
                    if let n = nowMinute, n >= start, n <= end {
                        Rectangle().fill(S.bone).frame(width: 2, height: 36).offset(x: x(n) - 1, y: -5)
                    }
                }
            }
            .frame(height: 26)
            HStack {
                Caption(Fmt.clock(minuteOfDay: start))
                Spacer()
                Caption(Fmt.clock(minuteOfDay: (start + end) / 2))
                Spacer()
                Caption(Fmt.clock(minuteOfDay: end))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Plan: \(blocks.filter { $0.kind != "work" }.count) breaks between \(Fmt.clock(minuteOfDay: start)) and \(Fmt.clock(minuteOfDay: end))")
    }
    static func zoneColor(_ z: String) -> Color {
        switch z { case "Extreme danger": S.crimson; case "Danger": S.ember; case "Extreme caution": S.orange; default: S.amber }
    }
}

// MARK: - Acclimatization arc: day N of 14
struct AcclimArc: View {
    let day: Int
    var body: some View {
        ZStack {
            ForEach(0..<14, id: \.self) { i in
                let a0 = 180.0 + Double(i) * 180 / 14 + 1.2, a1 = 180.0 + Double(i + 1) * 180 / 14 - 1.2
                ArcSeg(a0: a0, a1: a1).stroke(i < day ? (i < 7 ? S.orange : S.shade) : S.rule, style: StrokeStyle(lineWidth: 9, lineCap: .butt))
            }
            VStack(spacing: -4) {
                Text(day > 30 ? "30+" : "\(day)").font(S.num(30, relativeTo: .title2)).foregroundStyle(S.bone)
                Caption(day == 1 ? "day in the heat" : "days in the heat")
            }
            .offset(y: 18)
        }
        .frame(width: 150, height: 92)
        .accessibilityElement()
        .accessibilityLabel(day > 30 ? "Over 30 days in heat" : "Day \(day) in the heat")
    }
    struct ArcSeg: Shape {
        let a0: Double, a1: Double
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.addArc(center: CGPoint(x: r.midX, y: r.maxY - 8), radius: r.width / 2 - 6, startAngle: .degrees(a0), endAngle: .degrees(a1), clockwise: false)
            return p
        }
    }
}

// MARK: - Recovery chart: heart rate since the break began, the exponential fit drawn ahead
struct RecoveryChart: View {
    let hrs: [Double]
    let fit: RecoveryFit?
    var body: some View {
        let ahead = max(Double(hrs.count) + 3, min(14, (fit?.clearedAt() ?? 4) + 2))
        Chart {
            RuleMark(y: .value("Cleared", Strain.clearedHR)).foregroundStyle(S.shade.opacity(0.8)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                .annotation(position: .top, alignment: .trailing) { Caption("Cleared under 110", color: S.shade) }
            if let f = fit {
                ForEach(Array(stride(from: Double(max(1, hrs.count)), through: ahead, by: 0.25)), id: \.self) { t in
                    LineMark(x: .value("min", t), y: .value("Fit", f.hr(at: t)), series: .value("s", "fit"))
                        .foregroundStyle(S.shade).lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                }
            }
            ForEach(Array(hrs.enumerated()), id: \.offset) { i, h in
                LineMark(x: .value("min", Double(i + 1)), y: .value("Heart rate", h), series: .value("s", "hr"))
                    .foregroundStyle(S.bone).lineStyle(StrokeStyle(lineWidth: 2.5))
                PointMark(x: .value("min", Double(i + 1)), y: .value("Heart rate", h))
                    .foregroundStyle(h < Strain.clearedHR ? S.shade : S.bone).symbolSize(i == hrs.count - 1 ? 120 : 40)
            }
        }
        .chartXScale(domain: 0...ahead)
        .chartYScale(domain: 70...max(170, (hrs.max() ?? 150) + 8))
        .chartLegend(.hidden)
        .chartYAxis { AxisMarks(position: .leading, values: [80, 110, 140, 170]) { v in
            AxisValueLabel { if let h = v.as(Int.self) { Text("\(h)").font(S.label).foregroundStyle(S.muted) } } } }
        .chartXAxis { AxisMarks(values: .stride(by: 2)) { v in
            AxisValueLabel { if let m = v.as(Double.self) { Text("\(Int(m))m").font(S.label).foregroundStyle(S.muted) } } } }
        .accessibilityElement()
        .accessibilityLabel("Recovery: heart rate \(hrs.last.map { "\(Int($0))" } ?? "unknown"), \(hrs.count) minutes into the break")
    }
}
