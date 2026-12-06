import SwiftUI

/// Heat theme. Color only carries meaning: the heat ramp for strain, shade for rest / cleared / good.
enum S {
    static let ground = Color(hex: 0x2a0806)
    static let bg = Color(hex: 0x110807)
    static let surface = Color(hex: 0x1b0e0b)
    static let rule = Color(hex: 0x33201b)
    static let bone = Color(hex: 0xf3e9df)
    static let muted = Color(hex: 0xa8968c)
    static let brand = Color(hex: 0x6d1530)
    static let amber = Color(hex: 0xf2b45a)
    static let cream = Color(hex: 0xf2dc9b)     // estimated values in the first minute of a session
    static let orange = Color(hex: 0xef7a2a)
    static let ember = Color(hex: 0xe0401c)
    static let crimson = Color(hex: 0xb0120c)
    static let deep = Color(hex: 0x8a0e09)
    static let shade = Color(hex: 0x8db7b9)

    // Numbers + titles: Baloo 2 ExtraBold. Labels: Instrument Sans. Both scale with Dynamic Type.
    static func num(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        .custom("Baloo2-ExtraBold", size: size, relativeTo: style)
    }
    static func text(_ size: CGFloat = 15, _ weight: Weight = .medium, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("InstrumentSans-\(weight.rawValue)", size: size, relativeTo: style)
    }
    enum Weight: String { case regular = "Regular", medium = "Medium", semibold = "SemiBold" }
    static let label = text(13, .medium, relativeTo: .footnote)
    static let body = text(16, .regular)
    static let strong = text(16, .semibold)

    static let spring = Animation.spring(response: 0.45, dampingFraction: 0.82)

    static func strain(_ v: Double) -> Color {
        ramp(v, [(0, 0x4a2c1c), (3, 0xf2b45a), (5, 0xef7a2a), (7, 0xe0401c), (9, 0xb0120c)])
    }
    static func core(_ c: Double) -> Color {
        ramp(c, [(37.0, 0xf2b45a), (37.6, 0xf2b45a), (38.0, 0xef7a2a), (38.5, 0xe0401c), (39.2, 0xb0120c)])
    }
    static func readiness(_ s: Double) -> Color {
        ramp(s, [(40, 0xb0120c), (55, 0xe0401c), (65, 0xef7a2a), (75, 0xf2b45a), (88, 0x8db7b9)])
    }
    /// Readiness color for text and numbers: never darker than ember, so it reads on the dark ground.
    static func readinessText(_ s: Double) -> Color { s < 55 ? ember : readiness(s) }
    static func heat(_ hi: Double) -> Color {
        hi >= 125 ? crimson : hi >= 103 ? ember : hi >= 90 ? orange : amber
    }
    static func word(_ score: Int) -> String { score >= 75 ? "Ready" : score >= 55 ? "Take it easy" : "Low readiness" }

    static func ramp(_ v: Double, _ stops: [(Double, UInt32)]) -> Color {
        guard let f = stops.first, let l = stops.last else { return bone }
        if v <= f.0 { return Color(hex: f.1) }
        if v >= l.0 { return Color(hex: l.1) }
        for i in 1..<stops.count where v <= stops[i].0 {
            let (a, ca) = stops[i - 1], (b, cb) = stops[i]
            let t = (v - a) / (b - a)
            func ch(_ c: UInt32, _ s: UInt32) -> Double { Double((c >> s) & 0xff) / 255 }
            return Color(red: ch(ca, 16) + (ch(cb, 16) - ch(ca, 16)) * t,
                         green: ch(ca, 8) + (ch(cb, 8) - ch(ca, 8)) * t,
                         blue: ch(ca, 0) + (ch(cb, 0) - ch(ca, 0)) * t)
        }
        return Color(hex: l.1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
}

/// The one Logo component: the brand wordmark file, as-is.
struct Logo: View {
    var height: CGFloat = 26
    var body: some View {
        Image("Wordmark").resizable().scaledToFit().frame(height: height).accessibilityLabel("Siesta")
    }
}

struct Caption: View {
    let text: String
    var color: Color = S.muted
    init(_ text: String, color: Color = S.muted) { self.text = text; self.color = color }
    var body: some View { Text(text).font(S.label).foregroundStyle(color) }
}

struct SectionTitle: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View { Text(text).font(S.num(22, relativeTo: .title3)).foregroundStyle(S.bone) }
}

struct PrimaryButton: View {
    let title: String
    var bg: Color = S.bone
    var fg: Color = S.bg
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(S.num(22, relativeTo: .title3)).frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).foregroundStyle(fg)
        }
        .buttonStyle(PressStyle())
    }
}

struct QuietButton: View {
    let title: String
    var color: Color = S.bone
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(S.strong).frame(maxWidth: .infinity).padding(.vertical, 13)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(color.opacity(0.45), lineWidth: 1))
                .foregroundStyle(color)
        }
        .buttonStyle(PressStyle())
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.97 : 1).animation(S.spring, value: configuration.isPressed)
    }
}

/// Thin rule between rows.
struct Rule: View { var body: some View { Rectangle().fill(S.rule).frame(height: 1) } }

/// Small status chip (band, network). One per screen header.
struct Chip: View {
    let text: String
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(S.label).foregroundStyle(S.bone)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(S.surface, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Every screen enters with a spring.
    func enter(_ delay: Double = 0) -> some View { modifier(Enter(delay: delay)) }
}

struct Enter: ViewModifier {
    let delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).offset(y: shown || reduce ? 0 : 14)
            .onAppear { withAnimation(S.spring.delay(delay)) { shown = true } }
    }
}

enum Fmt {
    static func hour(_ h: Int) -> String { h == 0 ? "12 AM" : h == 12 ? "12 PM" : h > 12 ? "\(h - 12) PM" : "\(h) AM" }
    static func clock(minuteOfDay m: Int) -> String {
        let h = m / 60, mm = m % 60
        let hh = h % 12 == 0 ? 12 : h % 12
        return mm == 0 ? "\(hh) \(h < 12 ? "AM" : "PM")" : String(format: "%d:%02d", hh, mm)
    }
    static func duration(_ minutes: Int) -> String { minutes < 60 ? "\(minutes) min" : "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m" }
    static func hm(_ minutes: Double) -> String { "\(Int(minutes) / 60)h \(String(format: "%02d", Int(minutes) % 60))m" }
}
