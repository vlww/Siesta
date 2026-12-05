import SwiftUI

// MARK: - Pulse ribbon
/// Scrolling heartbeat: a pulse shape at every real beat. The trace rides at the current heart rate on a
/// 60-200 bpm scale, with a faint line at the personal limit (180 − age).
struct PulseRibbon: View {
    let beats: [Double]
    let ibi: Double
    let hr: Double?
    let limit: Int
    let live: Bool
    var windowS: Double = 4
    @Environment(\.accessibilityReduceMotion) private var reduce

    static func pulse(_ t: Double, _ ibi: Double) -> Double {
        let k = min(1, max(0.55, ibi / 0.8)), u = t / k
        if u < 0 { return 0 }
        if u < 0.07 { return sin(u / 0.07 * .pi / 2) }
        if u < 0.26 { return 1 - 0.62 * pow((u - 0.07) / 0.19, 0.8) }
        if u < 0.30 { return 0.38 - 0.1 * (u - 0.26) / 0.04 }
        if u < 0.36 { return 0.28 + 0.1 * sin((u - 0.3) / 0.06 * .pi) }
        if u < 0.70 { return 0.28 * pow(1 - (u - 0.36) / 0.34, 1.6) }
        return 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Caption("Heart rate")
                Spacer()
                Text(live && hr != nil ? "\(Int(hr!.rounded()))" : "–").font(S.num(40)).foregroundStyle(!live ? S.muted : over ? S.ember : S.bone)
                    .contentTransition(.numericText()).animation(S.spring, value: hr)
                Caption("bpm")
            }
            TimelineView(.animation(paused: !live || reduce)) { ctx in
                let media = ctx.date.timeIntervalSinceNow + CACurrentMediaTime()
                Canvas { g, size in
                    let amp = min(size.height * 0.4, 34)
                    let yOf = { (bpm: Double) in amp + 6 + (size.height - amp - 10) * (1 - CGFloat((min(200, max(60, bpm)) - 60) / 140)) }
                    // personal limit
                    var lim = Path(); let ly = yOf(Double(limit))
                    lim.move(to: CGPoint(x: 0, y: ly)); lim.addLine(to: CGPoint(x: size.width, y: ly))
                    g.stroke(lim, with: .color(S.ember.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    g.draw(Text("limit \(limit)").font(S.label).foregroundStyle(S.ember.opacity(0.9)), at: CGPoint(x: size.width, y: ly + 10), anchor: .trailing)
                    // trace
                    let base = yOf(hr ?? 100)
                    var p = Path()
                    var x: CGFloat = 0
                    let t0 = media - 0.25
                    while x <= size.width {
                        let t = t0 - windowS * (1 - Double(x / size.width))
                        var y = 0.0
                        if live { for b in beats where t >= b && t - b < 0.9 { y += Self.pulse(t - b, ibi) } }
                        let pt = CGPoint(x: x, y: base - CGFloat(min(1.15, y)) * amp)
                        if x == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                        x += 2
                    }
                    g.addFilter(.shadow(color: S.bone.opacity(live ? 0.4 : 0), radius: 5))
                    g.stroke(p, with: .color(live ? S.bone : S.rule), style: StrokeStyle(lineWidth: 2.2, lineJoin: .round))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hr.map { "Heart rate \(Int($0)) beats per minute, limit \(limit)" } ?? "Heart rate unavailable")
    }
    private var over: Bool { (hr ?? 0) > Double(limit) }
}

// MARK: - Ring
struct Ring: View {
    let frac: Double
    var color: Color = S.bone
    var width: CGFloat = 6
    var body: some View {
        ZStack {
            Circle().stroke(S.rule, lineWidth: width)
            Circle().trim(from: 0, to: max(0, min(1, frac)))
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(S.spring, value: frac)
        }
    }
}

// MARK: - Shift heat stripes
struct ShiftStripes: View {
    let stripes: [Stripe]
    var minCols = 40
    var body: some View {
        Canvas { g, size in
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(S.surface))
            let cols = max(minCols, stripes.count), w = size.width / CGFloat(cols)
            for (i, s) in stripes.enumerated() {
                g.fill(Path(CGRect(x: CGFloat(i) * w, y: 0, width: ceil(w) + 0.5, height: size.height)),
                       with: .color(s.rest ? S.shade : S.strain(s.s)))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .accessibilityLabel("Shift heat stripes, \(stripes.count) minutes, \(stripes.filter(\.rest).count) on break")
    }
}

// MARK: - Thermometer + prediction cone
/// Core temp (est.) column 36.5-40 °C with marks at 38.0 / 38.5, and to its right the next 10 minutes:
/// the projected core temp, its band widening with the filter's variance.
struct Thermometer: View {
    let core: Double?
    let cone: [CoreTemp.ConePoint]
    var dim = false
    let fmt: (Double) -> String

    private let lo = 36.8, hi = 39.0
    var body: some View {
        Canvas { g, size in
            let colW: CGFloat = 22, top: CGFloat = 6, bottom = size.height - 6
            let y = { (c: Double) in bottom - (bottom - top) * CGFloat((min(hi, max(lo, c)) - lo) / (hi - lo)) }
            // column
            let col = CGRect(x: 0, y: top, width: colW, height: bottom - top)
            g.fill(Path(roundedRect: col, cornerRadius: colW / 2), with: .color(S.surface))
            if let c = core {
                let fill = CGRect(x: 0, y: y(c), width: colW, height: bottom - y(c))
                g.fill(Path(roundedRect: fill, cornerRadius: colW / 2), with: .color(S.core(c).opacity(dim ? 0.4 : 1)))
            }
            // cone (next 10 minutes)
            let x0 = colW + 6, x1 = size.width - 58
            if cone.count > 1 {
                let n = CGFloat(cone.count - 1)
                let xOf = { (i: Int) in x0 + (x1 - x0) * CGFloat(i) / n }
                var band = Path()
                band.move(to: CGPoint(x: xOf(0), y: y(cone[0].hi)))
                for i in cone.indices { band.addLine(to: CGPoint(x: xOf(i), y: y(cone[i].hi))) }
                for i in cone.indices.reversed() { band.addLine(to: CGPoint(x: xOf(i), y: y(cone[i].lo))) }
                band.closeSubpath()
                let tip = cone.last!.core
                g.fill(band, with: .linearGradient(Gradient(colors: [S.core(cone[0].core).opacity(0.55), S.core(tip).opacity(0.18)]),
                                                   startPoint: CGPoint(x: x0, y: 0), endPoint: CGPoint(x: x1, y: 0)))
                var mean = Path()
                for i in cone.indices {
                    let p = CGPoint(x: xOf(i), y: y(cone[i].core))
                    if i == 0 { mean.move(to: p) } else { mean.addLine(to: p) }
                }
                g.stroke(mean, with: .color(S.bone.opacity(0.9)), style: StrokeStyle(lineWidth: 1.6, dash: [4, 3]))
                g.draw(Text("+10 min").font(S.label).foregroundStyle(S.muted), at: CGPoint(x: x1, y: bottom), anchor: .bottomTrailing)
            }
            // marks
            for (v, t) in [(38.0, "\(fmt(38.0)) limit"), (38.5, "\(fmt(38.5)) stop")] {
                var m = Path(); m.move(to: CGPoint(x: -3, y: y(v))); m.addLine(to: CGPoint(x: x1, y: y(v)))
                g.stroke(m, with: .color(v == 38 ? S.ember.opacity(0.8) : S.crimson.opacity(0.8)), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                g.draw(Text(t).font(S.label).foregroundStyle(v == 38 ? S.ember : S.crimson), at: CGPoint(x: size.width, y: y(v)), anchor: .trailing)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(core.map { "Core temperature estimate \(fmt($0)). In 10 minutes about \(cone.last.map { fmt($0.core) } ?? "the same")" } ?? "Core temperature unavailable")
    }
}

// MARK: - Strain map with comet trail
struct StrainMap: View {
    let minutes: [Double]
    let core: [Double]
    let hr: [Double]
    let limit: Int
    var trailMin = 10.0
    var fmt: (Double) -> String = { String(format: "%.1f°", $0) }
    private let x0 = 36.8, x1 = 39.5, y0 = 60.0, y1 = 190.0

    var body: some View {
        Canvas { g, size in
            let xs = { (c: Double) in size.width * CGFloat((c - x0) / (x1 - x0)) }
            let ys = { (h: Double) in size.height * (1 - CGFloat((h - y0) / (y1 - y0))) }
            let hAt = { (k: Double, c: Double) in 68 + 112 * (k / 5 - (c - 37.1) / 2.4) }
            for (lo, hi, col, a) in [(5.0, 7.0, S.orange, 0.16), (7.0, 9.0, S.ember, 0.24), (9.0, 20.0, S.crimson, 0.4)] {
                var p = Path()
                p.move(to: CGPoint(x: xs(x0), y: ys(hAt(lo, x0)))); p.addLine(to: CGPoint(x: xs(x1), y: ys(hAt(lo, x1))))
                p.addLine(to: CGPoint(x: xs(x1), y: ys(hAt(hi, x1)))); p.addLine(to: CGPoint(x: xs(x0), y: ys(hAt(hi, x0))))
                p.closeSubpath()
                g.fill(p, with: .color(col.opacity(a)))
            }
            g.clip(to: Path(CGRect(origin: .zero, size: size)))
            // limits, labelled directly
            var v = Path(); v.move(to: CGPoint(x: xs(38), y: 0)); v.addLine(to: CGPoint(x: xs(38), y: size.height))
            g.stroke(v, with: .color(S.ember.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            var h = Path(); h.move(to: CGPoint(x: 0, y: ys(Double(limit)))); h.addLine(to: CGPoint(x: size.width, y: ys(Double(limit))))
            g.stroke(h, with: .color(S.amber.opacity(0.5)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            g.draw(Text(fmt(Strain.coreLimit)).font(S.label).foregroundStyle(S.ember), at: CGPoint(x: xs(38) + 4, y: size.height - 4), anchor: .bottomLeading)
            g.draw(Text("\(limit) bpm").font(S.label).foregroundStyle(S.amber), at: CGPoint(x: 4, y: ys(Double(limit)) - 3), anchor: .bottomLeading)
            g.draw(Text("Low").font(S.label).foregroundStyle(S.muted), at: CGPoint(x: xs(37.0), y: ys(72)), anchor: .leading)
            g.draw(Text("Moderate").font(S.label).foregroundStyle(S.orange), at: CGPoint(x: xs(38.55), y: ys(100)), anchor: .center)
            g.draw(Text("High").font(S.label).foregroundStyle(S.ember), at: CGPoint(x: xs(38.95), y: ys(132)), anchor: .center)
            g.draw(Text("Very high").font(S.label).foregroundStyle(S.bone), at: CGPoint(x: size.width - 4, y: 10), anchor: .trailing)
            // comet trail
            guard let mNow = minutes.last, let cNow = core.last, let hNow = hr.last else { return }
            let idx = minutes.indices.filter { minutes[$0] > mNow - trailMin }
            for (a, b) in zip(idx, idx.dropFirst()) {
                let age = mNow - minutes[b]
                var seg = Path()
                seg.move(to: CGPoint(x: xs(core[a]), y: ys(hr[a]))); seg.addLine(to: CGPoint(x: xs(core[b]), y: ys(hr[b])))
                g.stroke(seg, with: .color(S.bone.opacity(max(0.06, 0.9 * (1 - age / trailMin)))),
                         style: StrokeStyle(lineWidth: 3.5 * (1 - age / (trailMin * 1.6)), lineCap: .round))
            }
            let p = CGPoint(x: xs(cNow), y: ys(hNow))
            for (r, o) in [(18.0, 0.10), (11.0, 0.22)] {
                g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(S.bone.opacity(o)))
            }
            g.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)), with: .color(S.bone))
        }
        .accessibilityElement()
        .accessibilityLabel("Strain map: heart rate against core temperature, last 10 minutes")
    }
}

// MARK: - Readiness dial
struct ReadinessDial: View {
    let score: Int
    var size: CGFloat = 200
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        ZStack {
            Circle().stroke(S.rule, lineWidth: 14)
            Circle().trim(from: 0, to: shown / 100)
                .stroke(AngularGradient(colors: [S.crimson, S.readiness(max(41, shown))], center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(max(1, 360 * shown / 100))),
                        style: StrokeStyle(lineWidth: 14, lineCap: .butt))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -8) {
                Text("\(Int(shown.rounded()))").font(S.num(size * 0.42)).foregroundStyle(S.bone)
                    .contentTransition(.numericText()).monospacedDigit()
                Caption("Heat readiness")
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            if reduce { shown = Double(score) } else { withAnimation(.spring(response: 1.2, dampingFraction: 0.85).delay(0.15)) { shown = Double(score) } }
        }
        .onChange(of: score) { _, v in withAnimation(S.spring) { shown = Double(v) } }
        .accessibilityElement()
        .accessibilityLabel("Heat readiness \(score) out of 100, \(S.word(score))")
    }
}

// MARK: - Risk map: heat index x readiness
struct RiskMap: View {
    let hi: Double
    let score: Int
    let yesterday: Int?
    @Binding var picked: String?
    private let x0 = 75.0, x1 = 125.0, y0 = 20.0, y1 = 100.0

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let xs = { (h: Double) in size.width * CGFloat((h - x0) / (x1 - x0)) }
            let ys = { (s: Double) in size.height * (1 - CGFloat((s - y0) / (y1 - y0))) }
            // a zone edge: effective heat index = threshold  =>  heat index = threshold - max(0, 75 - s) * 0.3
            let edge = { (t: Double, s: Double) in t - max(0, 75 - s) * 0.3 }
            ZStack {
                Canvas { g, _ in
                    let bands: [(Double, Double, Color, Double)] = [(0, 90, S.amber, 0.10), (90, 103, S.orange, 0.16), (103, 125, S.ember, 0.24), (125, 200, S.crimson, 0.42)]
                    for (lo, up, c, a) in bands {
                        var p = Path()
                        let ss = stride(from: y0, through: y1, by: 2).map { $0 }
                        p.move(to: CGPoint(x: xs(max(x0 - 5, edge(lo, ss[0]))), y: ys(ss[0])))
                        for s in ss { p.addLine(to: CGPoint(x: xs(min(x1 + 30, max(x0 - 5, edge(lo, s)))), y: ys(s))) }
                        for s in ss.reversed() { p.addLine(to: CGPoint(x: xs(min(x1 + 30, edge(up, s))), y: ys(s))) }
                        p.closeSubpath()
                        g.fill(p, with: .color(c.opacity(a)))
                    }
                    for (t, c) in [(90.0, S.orange), (103.0, S.ember), (125.0, S.crimson)] {
                        var e = Path()
                        for (i, s) in stride(from: y0, through: y1, by: 2).enumerated() {
                            let pt = CGPoint(x: xs(edge(t, s)), y: ys(s))
                            if i == 0 { e.move(to: pt) } else { e.addLine(to: pt) }
                        }
                        g.stroke(e, with: .color(c.opacity(0.9)), lineWidth: 1.2)
                    }
                    for (t, name, c) in [(90.0, "Extreme caution", S.orange), (103.0, "Danger", S.ember)] {
                        g.draw(Text(name).font(S.label).foregroundStyle(c), at: CGPoint(x: xs(edge(t, 92)) + 4, y: ys(96)), anchor: .leading)
                    }
                    g.draw(Text("Caution").font(S.label).foregroundStyle(S.amber), at: CGPoint(x: 4, y: ys(96)), anchor: .leading)
                    g.draw(Text("Heat index →").font(S.label).foregroundStyle(S.muted), at: CGPoint(x: size.width, y: size.height - 2), anchor: .bottomTrailing)
                    g.draw(Text("Readiness ↑").font(S.label).foregroundStyle(S.muted), at: CGPoint(x: 4, y: size.height - 2), anchor: .bottomLeading)
                    if let y = yesterday {
                        let p = CGPoint(x: xs(min(x1, max(x0, hi))), y: ys(Double(y)))
                        g.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)), with: .color(S.bone.opacity(0.3)))
                    }
                    let p = CGPoint(x: xs(min(x1, max(x0, hi))), y: ys(Double(score)))
                    for (r, o) in [(18.0, 0.12), (11.0, 0.25)] {
                        g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(S.bone.opacity(o)))
                    }
                    g.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)), with: .color(S.bone))
                }
                Color.clear.contentShape(Rectangle()).onTapGesture { loc in
                    let h = x0 + (x1 - x0) * Double(loc.x / size.width)
                    let s = y0 + (y1 - y0) * Double(1 - loc.y / size.height)
                    let b = HeatPlan.band(HeatPlan.effective(h, readiness: Int(s)))
                    UISelectionFeedbackGenerator().selectionChanged()
                    withAnimation(S.spring) {
                        picked = b.work.map { "\(b.name): work \($0) min, rest \(b.rest!) min" } ?? "\(b.name): light duty in the shade only"
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Risk map. Today: readiness \(score), heat index \(Int(hi)) degrees")
    }
}
