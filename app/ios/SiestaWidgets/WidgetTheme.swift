import SwiftUI

enum W {
    static let bg = Color(red: 0x11 / 255, green: 0x08 / 255, blue: 0x07 / 255)
    static let surface = Color(red: 0x1b / 255, green: 0x0e / 255, blue: 0x0b / 255)
    static let rule = Color(red: 0x33 / 255, green: 0x20 / 255, blue: 0x1b / 255)
    static let bone = Color(red: 0xf3 / 255, green: 0xe9 / 255, blue: 0xdf / 255)
    static let muted = Color(red: 0xa8 / 255, green: 0x96 / 255, blue: 0x8c / 255)
    static let amber = Color(red: 0xf2 / 255, green: 0xb4 / 255, blue: 0x5a / 255)
    static let orange = Color(red: 0xef / 255, green: 0x7a / 255, blue: 0x2a / 255)
    static let ember = Color(red: 0xe0 / 255, green: 0x40 / 255, blue: 0x1c / 255)
    static let crimson = Color(red: 0xb0 / 255, green: 0x12 / 255, blue: 0x0c / 255)
    static let deep = Color(red: 0x8a / 255, green: 0x0e / 255, blue: 0x09 / 255)
    static let shade = Color(red: 0x8d / 255, green: 0xb7 / 255, blue: 0xb9 / 255)
    static func num(_ s: CGFloat) -> Font { .custom("Baloo2-ExtraBold", size: s) }
    static func text(_ s: CGFloat, _ w: String = "Medium") -> Font { .custom("InstrumentSans-\(w)", size: s) }

    static func strain(_ v: Double) -> Color {
        v < 0 ? shade : v >= 9 ? crimson : v >= 7 ? ember : v >= 5 ? orange : v >= 3 ? amber : Color(red: 0.36, green: 0.22, blue: 0.14)
    }
    static func readiness(_ s: Int) -> Color { s >= 75 ? shade : s >= 55 ? amber : ember }
    static func word(_ s: Int) -> String { s >= 75 ? "Ready" : s >= 55 ? "Take it easy" : "Low readiness" }
}

struct MiniStripes: View {
    let values: [Double]
    var body: some View {
        Canvas { g, size in
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(W.surface))
            let n = max(30, values.count), w = size.width / CGFloat(n)
            for (i, v) in values.enumerated() {
                g.fill(Path(CGRect(x: CGFloat(i) * w, y: 0, width: ceil(w) + 0.5, height: size.height)), with: .color(W.strain(v)))
            }
        }
    }
}
