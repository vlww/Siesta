import SwiftUI

/// Scrolling heartbeat line: a pulse shape drawn at every real beat time.
struct PulseRibbon: View {
    let beats: [Double]
    let ibi: Double
    let hr: Double?
    let live: Bool
    var windowS: Double = 7
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label14("Heart rate")
                Spacer()
                Text(live && hr != nil ? "\(Int(hr!.rounded()))" : "–").font(S.display(48)).foregroundStyle(S.bone)
                    .contentTransition(.numericText())
                Text("bpm").font(S.small).foregroundStyle(S.muted)
            }
            .frame(height: 44)
            TimelineView(.animation(paused: !live || reduceMotion)) { ctx in
                let media = ctx.date.timeIntervalSinceNow + CACurrentMediaTime()
                Canvas { g, size in
                    let t0 = media - 0.25
                    var p = Path()
                    let base = size.height * 0.8, amp = size.height * 0.66
                    var x: CGFloat = 0
                    while x <= size.width {
                        let t = t0 - windowS * (1 - Double(x / size.width))
                        var y = 0.0
                        if live { for b in beats where t >= b && t - b < 0.9 { y += Self.pulse(t - b, ibi) } }
                        let pt = CGPoint(x: x, y: base - CGFloat(min(1.15, y)) * amp)
                        if x == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                        x += 2
                    }
                    g.addFilter(.shadow(color: S.bone.opacity(live ? 0.35 : 0), radius: 5))
                    g.stroke(p, with: .color(live ? S.bone : S.rule), style: StrokeStyle(lineWidth: 2.2, lineJoin: .round))
                }
            }
        }
    }
}

/// Thin depleting ring.
struct Ring: View {
    let frac: Double
    var color: Color = S.bone
    var width: CGFloat = 6
    var body: some View {
        ZStack {
            Circle().stroke(S.rule, lineWidth: width)
            Circle().trim(from: 0, to: max(0, min(1, frac))).stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .butt))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.3), value: frac)
        }
    }
}

/// One stripe per minute of the shift, colored by heat strain; break minutes in shade.
struct ShiftStripes: View {
    let stripes: [Stripe]
    var minCols = 40
    var body: some View {
        Canvas { g, size in
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(S.surface))
            let cols = max(minCols, stripes.count)
            let w = size.width / CGFloat(cols)
            for (i, s) in stripes.enumerated() {
                g.fill(Path(CGRect(x: CGFloat(i) * w, y: 0, width: ceil(w) + 0.5, height: size.height)),
                       with: .color(s.rest ? S.shade : S.strain(s.s)))
            }
        }
    }
}

/// Small vertical bar: core temp (est.) 36.5-40 with the 38.0 limit mark.
struct MiniThermometer: View {
    let core: Double?
    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let y = { (c: Double) in h * (1 - (min(40, max(36.5, c)) - 36.5) / 3.5) }
            ZStack(alignment: .bottom) {
                Rectangle().fill(S.surface).overlay(Rectangle().stroke(S.rule, lineWidth: 1))
                Rectangle().fill(core.map(S.core) ?? S.rule).frame(height: core.map { h - y($0) } ?? 0)
                    .animation(.easeOut(duration: 0.3), value: core)
                Rectangle().fill(S.bone).frame(height: 2).offset(y: -(h - y(38.0)))
            }
        }
        .frame(width: 14)
    }
}

/// Horizontal heat-readiness scale with a position marker.
struct ReadinessScale: View {
    let score: Int?
    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    HStack(spacing: 2) {
                        ForEach(0..<30, id: \.self) { i in
                            Rectangle().fill(S.readiness(Double(i) / 29 * 60 + 35))
                        }
                    }
                    .frame(height: 8)
                    if let s = score {
                        Rectangle().fill(S.bone).frame(width: 4, height: 26)
                            .offset(x: w * CGFloat(min(95, max(35, Double(s))) - 35) / 60 - 2)
                    }
                }
                .frame(height: 26)
            }
            .frame(height: 26)
            HStack {
                Text("Low").font(S.small).foregroundStyle(S.muted)
                Spacer()
                Text("Good").font(S.small).foregroundStyle(S.muted)
            }
        }
    }
}

/// The day's plan: work and rest blocks on a time line.
struct PlanTimeline: View {
    let work: Int
    let rest: Int
    let start: Date
    var hours: Double = 4
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Canvas { g, size in
                let total = hours * 60
                var t = 0.0
                while t < total {
                    let w = min(Double(work), total - t)
                    let x0 = size.width * t / total, x1 = size.width * (t + w) / total
                    g.fill(Path(CGRect(x: x0, y: 0, width: x1 - x0 - 2, height: size.height)), with: .color(S.orange))
                    t += w
                    if t >= total { break }
                    let r = min(Double(rest), total - t)
                    let r0 = size.width * t / total, r1 = size.width * (t + r) / total
                    g.fill(Path(CGRect(x: r0, y: 0, width: r1 - r0 - 2, height: size.height)), with: .color(S.shade))
                    t += r
                }
            }
            .frame(height: 22)
            HStack {
                Text(start.formatted(date: .omitted, time: .shortened)).font(S.small).foregroundStyle(S.muted)
                Spacer()
                Text(start.addingTimeInterval(hours * 3600).formatted(date: .omitted, time: .shortened)).font(S.small).foregroundStyle(S.muted)
            }
        }
    }
}

/// Recovery: heart rate per break minute falling toward the 110 line.
struct RecoveryChart: View {
    let hrs: [Double]
    var body: some View {
        Canvas { g, size in
            let lo = 80.0, hi = 180.0
            let y = { (v: Double) in size.height * (1 - (v - lo) / (hi - lo)) }
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y(110)))
            line.addLine(to: CGPoint(x: size.width, y: y(110)))
            g.stroke(line, with: .color(S.shade), style: StrokeStyle(lineWidth: 1.5, dash: [6, 6]))
            g.draw(Text("110").font(S.small).foregroundStyle(S.shade), at: CGPoint(x: size.width, y: y(110) - 12), anchor: .trailing)
            guard !hrs.isEmpty else { return }
            let n = max(5, hrs.count)
            var p = Path()
            for (i, v) in hrs.enumerated() {
                let pt = CGPoint(x: size.width * CGFloat(i) / CGFloat(n - 1), y: y(v))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            g.stroke(p, with: .color(S.bone), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            if let last = hrs.last {
                let pt = CGPoint(x: size.width * CGFloat(hrs.count - 1) / CGFloat(n - 1), y: y(last))
                g.fill(Path(ellipseIn: CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12)), with: .color(S.bone))
            }
        }
    }
}
