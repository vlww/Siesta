import SwiftUI
import CoreMotion

@main
struct SiestaApp: App {
    @State private var store = Store()
    var body: some Scene {
        WindowGroup {
            RootView().environment(store).preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var detector = CollapseDetector()

    var body: some View {
        @Bindable var s = store
        ZStack {
            S.bg.ignoresSafeArea()
            TabView(selection: $s.tab) {
                TodayView().screen().tag(Tab.today).tabItem { Label("Today", systemImage: "sun.max") }
                ShiftView().screen().tag(Tab.shift).tabItem { Label("Shift", systemImage: "waveform.path.ecg") }
                MeView().screen().tag(Tab.me).tabItem { Label("Me", systemImage: "person") }
            }
            .tint(S.bone)
            if let a = store.alarm {
                AlarmView(alarm: a).transition(.opacity.combined(with: .scale(scale: 1.02)))
            }
        }
        .animation(.easeOut(duration: 0.3), value: store.alarm)
        .task {
            store.connect()
            await store.refresh()
            detector.start { store.startCheckin() }
        }
    }
}

/// Phone-drop check: an impact over ~3 g, then ~5 s with almost no movement.
final class CollapseDetector {
    private let motion = CMMotionManager()
    private var impactAt: Date?
    private var stillSince: Date?

    func start(onCollapse: @escaping () -> Void) {
        guard motion.isAccelerometerAvailable else { return }
        motion.accelerometerUpdateInterval = 1.0 / 50
        motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let self, let a = data?.acceleration else { return }
            let g = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
            let now = Date()
            if g > 3 { impactAt = now; stillSince = nil; return }
            guard let hit = impactAt else { return }
            if abs(g - 1) < 0.08 {
                if stillSince == nil { stillSince = now }
                if now.timeIntervalSince(stillSince!) >= 5 { impactAt = nil; stillSince = nil; onCollapse() }
            } else if now.timeIntervalSince(hit) > 1.5 {
                stillSince = nil
                if now.timeIntervalSince(hit) > 15 { impactAt = nil }
            }
        }
    }
}

extension View {
    /// Brand background behind every tab, and a flat tab bar on the surface color.
    func screen() -> some View {
        self.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(S.bg.ignoresSafeArea())
            .toolbarBackground(S.surface, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
    }
}
