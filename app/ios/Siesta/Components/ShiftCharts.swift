import SwiftUI

/// Everything the Shift charts draw, in shift minutes.
struct ChartData: Equatable {
    struct P: Equatable { var t: Double; var v: Double }
    var now: Double = 0
    var hr: [P] = []
    var core: [P] = []
    var strain: [P] = []
    var cone: [CoreTemp.ConePoint] = []
    var rests: [ClosedRange<Double>] = []
    var pins: [Double] = []
    var stripes: [(t: Double, s: Double, rest: Bool)] = []
    var hrLimit = 160.0

    static func == (a: ChartData, b: ChartData) -> Bool {
        a.now == b.now && a.hr == b.hr && a.core == b.core && a.rests == b.rests && a.pins == b.pins && a.cone == b.cone
    }

    /// Minute data up to the first per-second point, per-second after it.
    static func build(model m: ShiftModel, secs: [SecPoint], band: [(t: Double, hr: Double)], alerts: [AlertEntry], limit: Int) -> ChartData {
        var d = ChartData()
        d.hrLimit = Double(limit)
        let firstSec = secs.first?.t ?? .infinity
        for i in m.minutes.indices where m.minutes[i] < firstSec {
            d.hr.append(P(t: m.minutes[i], v: m.hr[i])); d.core.append(P(t: m.minutes[i], v: m.core[i]))
            d.strain.append(P(t: m.minutes[i], v: m.strain[i]))
        }
        for s in secs {
            d.hr.append(P(t: s.t, v: s.hr)); d.core.append(P(t: s.t, v: s.core))
            d.strain.append(P(t: s.t, v: Strain.index(core: s.core, hr: s.hr)))
        }
        if band.count > 1 {   // the band's own per-second series (back-filled) replaces the HR line
            d.hr = band.map { P(t: $0.t, v: $0.hr) }
        }
        if !secs.isEmpty || band.count > 1 { d.hr = smoothHR(d.hr) }
        d.now = max(m.minutes.last.map { $0 + 0 } ?? 0, d.hr.last?.t ?? 0, d.core.last?.t ?? 0)
        if let m0 = m.minutes.last {
            let offset = m0 - Double(m.estimates.count - 1)
            d.cone = m.cone.map { .init(minute: $0.minute + offset + (d.now - m0), core: $0.core, lo: $0.lo, hi: $0.hi) }
        }
        var start: Double?
        for i in m.rest.indices {
            if m.rest[i], start == nil { start = m.minutes[i] - 0.5 }
            if !m.rest[i], let s = start { d.rests.append(s...(m.minutes[i] - 0.5)); start = nil }
        }
        if let s = start { d.rests.append(s...max(s + 0.5, d.now)) }
        d.pins = alerts.compactMap(\.minute)
        d.stripes = zip(m.minutes, m.stripes).map { (t: $0, s: $1.s, rest: $1.rest) }
        return d
    }
}

/// Per-second heart rate for drawing: a 5-point median drops single-reading glitches, then the line may climb or
/// fall at most 4 bpm a second, so a late batch of readings ramps up to its level instead of a vertical spike.
/// Display only: alerts use the minute averages.
func smoothHR(_ pts: [ChartData.P]) -> [ChartData.P] {
    var out: [ChartData.P] = []
    out.reserveCapacity(pts.count)
    for i in pts.indices {
        let w = pts[max(0, i - 2)...min(pts.count - 1, i + 2)].map(\.v).sorted()
        var v = w[w.count / 2]
        if let prev = out.last {
            let dt = (pts[i].t - prev.t) * 60
            if dt < 20 {
                let lim = 4 * max(1, dt)
                v = min(prev.v + lim, max(prev.v - lim, v))
            }
        }
        out.append(ChartData.P(t: pts[i].t, v: v))
    }
    return out
}

enum Axis {
    /// The visible span for a shift `now` minutes long: the whole shift, mostly data, a little room ahead.
    static func span(for now: Double) -> Double { max(1.5, now * 1.12 + 0.4) }

    /// Tick step: 1 → 5 → 15 → 30 min → 1 h.
    static func step(for span: Double) -> Double {
        span <= 7 ? 1 : span <= 35 ? 5 : span <= 100 ? 15 : span <= 200 ? 30 : 60
    }

    static func label(_ m: Double) -> String {
        let v = Int(m.rounded())
        if v == 0 { return "0" }
        if v % 60 == 0 { return "\(v / 60)h" }
        return v >= 60 ? "\(v / 60)h\(v % 60)" : "\(v)m"
    }
}

/// The shared window and gestures for every chart in the stack.
struct ShiftCharts: View {
    let data: ChartData
    var fmt: (Double) -> String = { String(format: "%.1f°", $0) }
    var tint: Color = S.bone            // cream while the first minute is estimated
    @State private var zoom = 1.0
    @State private var pinchBase = 1.0
    @State private var scrub: Double?
    @State private var width: CGFloat = 300

    var body: some View {
        let full = Axis.span(for: data.now)
        let visible = full / zoom
        let hi = zoom > 1.01 ? min(full, (scrub ?? data.now) + visible * 0.5) : full
        let lo = max(0, hi - visible)
        VStack(alignment: .leading, spacing: 20) {
            chart("Heart rate", value: value(data.hr, at: scrub).map { "\(Int($0))" }, unit: "bpm", lo: lo, hi: hi, kind: .hr, height: 120)
            chart("Core temp", value: value(data.core, at: scrub).map(fmt), unit: "est.", lo: lo, hi: hi, kind: .core, height: 140)
            chart("Strain", value: value(data.strain, at: scrub).map { String(format: "%.1f", $0) }, unit: "", lo: lo, hi: hi, kind: .strain, height: 100)
            TimeChart(data: data, kind: .stripes, lo: lo, hi: hi, scrub: scrub, ticks: true).frame(height: 54)
        }
        .animation(.easeInOut(duration: 0.8), value: hi)
        .animation(.easeInOut(duration: 0.8), value: lo)
        .background(GeometryReader { g in Color.clear.onAppear { width = g.size.width }.onChange(of: g.size.width) { _, w in width = w } })
        .contentShape(Rectangle())
        // press and hold to scrub; a plain swipe scrolls the page (a bare drag here used to swallow scrolling)
        .gesture(
            LongPressGesture(minimumDuration: 0.3, maximumDistance: 8)
                .sequenced(before: DragGesture(minimumDistance: 0))
                .onChanged { v in
                    guard case .second(true, let drag?) = v else { return }
                    let x = drag.location.x
                    let t = lo + Double(x / max(1, width)) * (hi - lo)
                    if scrub == nil { UISelectionFeedbackGenerator().selectionChanged() }
                    scrub = min(data.now, max(0, t))
                }
                .onEnded { _ in snapBack() }
        )
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { g in zoom = min(12, max(1, pinchBase * g.magnification)) }
                .onEnded { _ in snapBack() }
        )
        .accessibilityElement(children: .contain)
    }

    private func snapBack() {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { zoom = 1; scrub = nil }
        pinchBase = 1
    }

    private func value(_ s: [ChartData.P], at t: Double?) -> Double? {
        guard let t else { return s.last?.v }
        return s.min(by: { abs($0.t - t) < abs($1.t - t) })?.v
    }

    private func chart(_ title: String, value: String?, unit: String, lo: Double, hi: Double, kind: TimeChart.Kind, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                SectionTitle(title)
                if !unit.isEmpty, kind == .core { Caption(unit) }
                Spacer()
                if let value {
                    Text(value).font(S.num(28)).foregroundStyle(scrub == nil ? tint : S.amber).monospacedDigit()
                        .animation(.easeInOut(duration: 0.6), value: tint)
                        .contentTransition(.numericText())
                    if kind == .hr { Caption(unit) }
                }
            }
            TimeChart(data: data, kind: kind, lo: lo, hi: hi, scrub: scrub, ticks: false).frame(height: height)
        }
    }
}

/// One chart on the shared time axis. Animatable so the axis rescales smoothly.
struct TimeChart: View, Animatable {
    enum Kind { case hr, core, strain, stripes }
    let data: ChartData
    let kind: Kind
    var lo: Double
    var hi: Double
    let scrub: Double?
    let ticks: Bool

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(lo, hi) }
        set { lo = newValue.first; hi = newValue.second }
    }

    var body: some View {
        Canvas { g, size in
            let axisH: CGFloat = ticks ? 18 : 0
            let h = size.height - axisH
            let xs = { (t: Double) -> CGFloat in CGFloat((t - lo) / max(0.01, hi - lo)) * size.width }
            // breaks: shaded bands
            for r in data.rests where r.upperBound > lo && r.lowerBound < hi {
                let x0 = max(0, xs(r.lowerBound)), x1 = min(size.width, xs(r.upperBound))
                g.fill(Path(CGRect(x: x0, y: 0, width: max(1, x1 - x0), height: h)), with: .color(S.shade.opacity(0.16)))
            }
            switch kind {
            case .hr: line(g, data.hr, range: 50...200, h: h, xs: xs, color: S.bone, limit: data.hrLimit, limitColor: S.ember)
            case .core:
                let r = 36.8...38.6
                cone(g, r: r, h: h, xs: xs)
                line(g, data.core, range: r, h: h, xs: xs, color: S.orange, limit: Strain.coreLimit, limitColor: S.ember)
            case .strain: line(g, data.strain, range: 0...10, h: h, xs: xs, color: S.ember, limit: 7, limitColor: S.crimson)
            case .stripes:
                let w = max(1.5, xs(1) - xs(0))
                for s in data.stripes where s.t + 1 > lo && s.t < hi {
                    g.fill(Path(CGRect(x: xs(s.t) - 0.5, y: 0, width: w + 0.5, height: h)), with: .color(s.rest ? S.shade : S.strain(s.s)))
                }
                // the minute in progress: from the last full stripe up to now, at the live strain (no gap at the edge)
                let from = data.stripes.last.map { $0.t + 1 } ?? 0
                if data.now > from, let live = data.strain.last?.v {
                    g.fill(Path(CGRect(x: xs(from) - 0.5, y: 0, width: max(1, xs(data.now) - xs(from)) + 0.5, height: h)),
                           with: .color(S.strain(live).opacity(0.75)))
                }
            }
            // alerts: pins
            for p in data.pins where p >= lo && p <= hi {
                let x = xs(p)
                var path = Path(); path.move(to: CGPoint(x: x, y: 6)); path.addLine(to: CGPoint(x: x, y: h))
                g.stroke(path, with: .color(S.ember.opacity(0.8)), lineWidth: 1)
                g.fill(Path(ellipseIn: CGRect(x: x - 3.5, y: 0, width: 7, height: 7)), with: .color(S.ember))
            }
            // live edge / scrub cursor
            let cursor = scrub ?? data.now
            if cursor >= lo, cursor <= hi {
                var p = Path(); p.move(to: CGPoint(x: xs(cursor), y: 0)); p.addLine(to: CGPoint(x: xs(cursor), y: h))
                g.stroke(p, with: .color(scrub == nil ? S.bone.opacity(0.25) : S.amber), lineWidth: scrub == nil ? 1 : 1.5)
            }
            if ticks {
                let step = Axis.step(for: hi - lo)
                var t = (lo / step).rounded(.up) * step
                while t <= hi + 0.001 {
                    let x = xs(t)
                    g.fill(Path(CGRect(x: x - 0.5, y: h, width: 1, height: 4)), with: .color(S.muted))
                    g.draw(Text(Axis.label(t)).font(S.label).foregroundStyle(S.muted),
                           at: CGPoint(x: min(size.width - 12, max(10, x)), y: size.height), anchor: .bottom)
                    t += step
                }
            }
        }
        .accessibilityLabel(Text(label))
    }

    private var label: String {
        switch kind {
        case .hr: "Heart rate over the session"
        case .core: "Core temp over the session"
        case .strain: "Strain over the session"
        case .stripes: "Strain, one stripe a minute"
        }
    }

    private func line(_ g: GraphicsContext, _ pts: [ChartData.P], range: ClosedRange<Double>, h: CGFloat,
                      xs: (Double) -> CGFloat, color: Color, limit: Double, limitColor: Color) {
        let ys = { (v: Double) -> CGFloat in h - CGFloat((min(range.upperBound, max(range.lowerBound, v)) - range.lowerBound) / (range.upperBound - range.lowerBound)) * h }
        var lim = Path(); lim.move(to: CGPoint(x: 0, y: ys(limit))); lim.addLine(to: CGPoint(x: xs(hi), y: ys(limit)))
        g.stroke(lim, with: .color(limitColor.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        let vis = pts.filter { $0.t >= lo - 1 && $0.t <= hi + 1 }
        guard vis.count > 1 else { return }
        var p = Path()
        for (i, q) in vis.enumerated() {
            let pt = CGPoint(x: xs(q.t), y: ys(q.v))
            // no data for over 20 s (phone asleep, band out of range): leave a gap instead of a slanted bridge
            if i == 0 || q.t - vis[i - 1].t > 1.0 / 3 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        g.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        if let last = vis.last {
            g.fill(Path(ellipseIn: CGRect(x: xs(last.t) - 3.5, y: ys(last.v) - 3.5, width: 7, height: 7)), with: .color(color))
        }
    }

    private func cone(_ g: GraphicsContext, r: ClosedRange<Double>, h: CGFloat, xs: (Double) -> CGFloat) {
        guard data.cone.count > 1 else { return }
        let ys = { (v: Double) -> CGFloat in h - CGFloat((min(r.upperBound, max(r.lowerBound, v)) - r.lowerBound) / (r.upperBound - r.lowerBound)) * h }
        var band = Path()
        band.move(to: CGPoint(x: xs(data.cone[0].minute), y: ys(data.cone[0].hi)))
        for c in data.cone.dropFirst() { band.addLine(to: CGPoint(x: xs(c.minute), y: ys(c.hi))) }
        for c in data.cone.reversed() { band.addLine(to: CGPoint(x: xs(c.minute), y: ys(c.lo))) }
        band.closeSubpath()
        g.fill(band, with: .color(S.orange.opacity(0.16)))
        var mid = Path()
        for (i, c) in data.cone.enumerated() {
            let pt = CGPoint(x: xs(c.minute), y: ys(c.core))
            if i == 0 { mid.move(to: pt) } else { mid.addLine(to: pt) }
        }
        g.stroke(mid, with: .color(S.orange.opacity(0.7)), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
    }
}
