import SwiftUI
import WidgetKit

/// Home Screen widget: small = readiness dial; medium = readiness + today's heat curve with the danger window.
struct ReadinessEntry: TimelineEntry {
    let date: Date
    let score: Int?
    var sick = false                 // same word as the app: "Take it easy" on a flagged night
    let hours: [(hour: Int, hi: Double, eff: Double)]
    static let placeholder = ReadinessEntry(date: .now, score: 58,
        hours: (8...19).map { h in let v = 84 + 22 * sin(Double(h - 8) / 11 * .pi); return (h, v, v + 5) })
}

struct ReadinessProvider: TimelineProvider {
    func placeholder(in context: Context) -> ReadinessEntry { .placeholder }
    func getSnapshot(in context: Context, completion: @escaping (ReadinessEntry) -> Void) {
        Task { completion(await load() ?? .placeholder) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ReadinessEntry>) -> Void) {
        Task {
            let e = await load() ?? ReadinessEntry(date: .now, score: nil, hours: [])   // offline: no made-up numbers
            completion(Timeline(entries: [e], policy: .after(.now.addingTimeInterval(1800))))
        }
    }

    /// Today's readiness + heat: fresh from the Siesta server when it answers, else the copy the app last saved.
    func load() async -> ReadinessEntry? {
        let g = UserDefaults(suiteName: "group.vl.Siesta")
        var data: Data?
        if let base = g?.string(forKey: "server"), let url = URL(string: base + "/api/today") {
            var req = URLRequest(url: url); req.timeoutInterval = 8
            if let (d, r) = try? await URLSession.shared.data(for: req), (r as? HTTPURLResponse)?.statusCode == 200 { data = d }
        }
        if data == nil { data = g?.data(forKey: "today") }
        guard let data, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let score = obj["score"] as? Int
        let hours = (obj["hours"] as? [[String: Any]] ?? []).compactMap { h -> (Int, Double, Double)? in
            guard let hr = h["hour"] as? Int, let hi = (h["hi"] as? NSNumber)?.doubleValue,
                  let eff = (h["eff"] as? NSNumber)?.doubleValue else { return nil }
            return (hr, hi, eff)
        }
        return ReadinessEntry(date: .now, score: score, sick: obj["sick"] as? Bool ?? false, hours: hours)
    }
}

struct ReadinessWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: ReadinessEntry
    var forced: WidgetFamily? = nil      // lets the app render a given size
    var body: some View {
        if (forced ?? family) == .systemSmall { dial } else {
            HStack(spacing: 14) { dial.frame(width: 120); curve }
        }
    }

    private var dial: some View {
        let s = entry.score ?? 0
        return VStack(spacing: 2) {
            ZStack {
                Circle().stroke(W.rule, lineWidth: 8)
                Circle().trim(from: 0, to: CGFloat(s) / 100)
                    .stroke(AngularGradient(colors: [W.crimson, W.readiness(s)], center: .center,
                                            startAngle: .degrees(0), endAngle: .degrees(max(1, 360 * Double(s) / 100))),
                            style: StrokeStyle(lineWidth: 8, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
                Text(entry.score.map(String.init) ?? "").font(W.num(40)).foregroundStyle(W.bone)
            }
            .padding(4)
            Text(entry.sick ? "Take it easy" : entry.score.map(W.word) ?? "Heat readiness").font(W.text(13, "SemiBold")).foregroundStyle(s < 55 ? W.ember : W.readiness(s))
                .lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private var curve: some View {
        let danger = entry.hours.first { $0.eff >= 103 }
        return VStack(alignment: .leading, spacing: 4) {
            Text(entry.hours.isEmpty ? "Open Siesta to update" : danger.map { "Danger from \(hourText($0.hour))" } ?? "No danger today")
                .font(W.text(13, "SemiBold")).foregroundStyle(danger == nil ? W.shade : W.ember)
            Canvas { g, size in
                guard entry.hours.count > 1 else { return }
                let lo = 75.0, hi = 125.0
                let x = { (i: Int) in size.width * CGFloat(i) / CGFloat(entry.hours.count - 1) }
                let y = { (v: Double) in size.height * (1 - CGFloat((min(hi, max(lo, v)) - lo) / (hi - lo))) }
                g.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: y(103))), with: .color(W.ember.opacity(0.18)))
                var a = Path(), b = Path()
                for (i, h) in entry.hours.enumerated() {
                    let p1 = CGPoint(x: x(i), y: y(h.hi)), p2 = CGPoint(x: x(i), y: y(h.eff))
                    if i == 0 { a.move(to: p1); b.move(to: p2) } else { a.addLine(to: p1); b.addLine(to: p2) }
                }
                g.stroke(a, with: .color(W.bone.opacity(0.75)), lineWidth: 2)
                g.stroke(b, with: .color(W.orange), style: StrokeStyle(lineWidth: 2.5, dash: [4, 3]))
            }
            HStack {
                Text(entry.hours.first.map { hourText($0.hour) } ?? "").font(W.text(13)).foregroundStyle(W.muted)
                Spacer()
                Text(entry.hours.last.map { hourText($0.hour) } ?? "").font(W.text(13)).foregroundStyle(W.muted)
            }
        }
    }

    private func hourText(_ h: Int) -> String { h == 12 ? "12 PM" : h > 12 ? "\(h - 12) PM" : "\(h) AM" }
}

struct ReadinessWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SiestaReadiness", provider: ReadinessProvider()) { e in
            ReadinessWidgetView(entry: e).containerBackground(W.bg, for: .widget)
        }
        .configurationDisplayName("Heat readiness")
        .description("Today's readiness and heat.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
