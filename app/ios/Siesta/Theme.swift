import SwiftUI

enum S {
    static let bg = Color(hex: 0x110807)
    static let surface = Color(hex: 0x1b0e0b)
    static let rule = Color(hex: 0x33201b)
    static let bone = Color(hex: 0xf3e9df)
    static let muted = Color(hex: 0xa8968c)
    static let brand = Color(hex: 0x6d1530)
    static let amber = Color(hex: 0xf2b45a)
    static let orange = Color(hex: 0xef7a2a)
    static let ember = Color(hex: 0xe0401c)
    static let crimson = Color(hex: 0xb0120c)
    static let shade = Color(hex: 0x8db7b9)

    /// Baloo 2 ExtraBold, for titles and big numbers. Type scale: 120 / 48 / 24 / 18 / 14.
    static func display(_ size: CGFloat) -> Font { .custom("Baloo2-ExtraBold", size: size) }
    static let body = Font.system(size: 18)
    static let label = Font.system(size: 15, weight: .medium)
    static let small = Font.system(size: 14)

    /// Heat strain 0-10 on the heat ramp.
    static func strain(_ v: Double) -> Color {
        let stops: [(Double, UInt32)] = [(0, 0x4a2c1c), (3, 0xf2b45a), (5, 0xef7a2a), (7, 0xe0401c), (9, 0xb0120c)]
        return ramp(v, stops)
    }
    static func core(_ c: Double) -> Color {
        ramp(c, [(37.0, 0xf2b45a), (37.6, 0xf2b45a), (38.0, 0xef7a2a), (38.5, 0xe0401c), (39.2, 0xb0120c)])
    }
    static func readiness(_ s: Double) -> Color {
        ramp(s, [(40, 0xb0120c), (55, 0xe0401c), (68, 0xef7a2a), (80, 0xc9a46a), (90, 0x8db7b9)])
    }

    static func ramp(_ v: Double, _ stops: [(Double, UInt32)]) -> Color {
        guard let first = stops.first, let last = stops.last else { return bone }
        if v <= first.0 { return Color(hex: first.1) }
        if v >= last.0 { return Color(hex: last.1) }
        for i in 1..<stops.count where v <= stops[i].0 {
            let (a, ca) = stops[i - 1], (b, cb) = stops[i]
            let t = (v - a) / (b - a)
            func ch(_ c: UInt32, _ s: UInt32) -> Double { Double((c >> s) & 0xff) / 255 }
            return Color(red: ch(ca, 16) + (ch(cb, 16) - ch(ca, 16)) * t,
                         green: ch(ca, 8) + (ch(cb, 8) - ch(ca, 8)) * t,
                         blue: ch(ca, 0) + (ch(cb, 0) - ch(ca, 0)) * t)
        }
        return Color(hex: last.1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
}

/// The one Logo component: the brand wordmark file, as-is.
struct Logo: View {
    var height: CGFloat = 28
    var body: some View {
        Image("Wordmark").resizable().scaledToFit().frame(height: height).accessibilityLabel("Siesta")
    }
}

struct Label14: View {
    let text: String
    var color: Color = S.muted
    init(_ text: String, color: Color = S.muted) { self.text = text; self.color = color }
    var body: some View { Text(text).font(S.label).foregroundStyle(color) }
}

struct PrimaryButton: View {
    let title: String
    var bg: Color = S.bone
    var fg: Color = S.bg
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(S.display(24)).frame(maxWidth: .infinity).padding(.vertical, 16)
                .background(bg).foregroundStyle(fg)
        }
        .buttonStyle(.plain)
    }
}

struct QuietButton: View {
    let title: String
    var color: Color = S.bone
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 18, weight: .semibold)).frame(maxWidth: .infinity).padding(.vertical, 14)
                .overlay(Rectangle().stroke(color.opacity(0.5), lineWidth: 1)).foregroundStyle(color)
        }
        .buttonStyle(.plain)
    }
}
