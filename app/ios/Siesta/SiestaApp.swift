import SwiftUI
import CoreMotion
import UserNotifications

@main
struct SiestaApp: App {
    @State private var store = Store()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(S.bone)
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var collapse = CollapseDetector()

    var body: some View {
        @Bindable var store = store
        ZStack {
            S.bg.ignoresSafeArea()
            if let k = store.shot, ["lock", "lockbreak", "widget"].contains(k) {
                SystemPreview(kind: k).zIndex(10)
            } else if !store.onboarded {
                OnboardingView().transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    Group {
                        switch store.tab {
                        case .today: TodayView()
                        case .shift: ShiftView()
                        case .history: HistoryView()
                        case .me: MeView()
                        }
                    }
                    .frame(maxHeight: .infinity)
                    TabBar()
                }
                .transition(.opacity)
            }
            if store.onboarded {
                GeometryReader { g in S.bg.frame(height: g.safeAreaInsets.top).ignoresSafeArea(edges: .top) }
                    .allowsHitTesting(false)
            }
            if store.onboarded && (store.isBreak || store.justCleared) && store.alarm == nil {
                BreakView().transition(.move(edge: .bottom)).zIndex(1)
            }
            if let a = store.alarm {
                AlarmView(alarm: a).transition(.opacity.combined(with: .scale(scale: 1.04))).zIndex(2)
            }
        }
        .animation(S.spring, value: store.alarm)
        .animation(S.spring, value: store.isBreak || store.justCleared)
        .animation(S.spring, value: store.onboarded)
        .fullScreenCover(isPresented: $store.pairingDemo) { PairView(done: { store.pairingDemo = false }).environment(store) }
        .task {
            store.connect()
            await store.refresh()
            let underTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            if store.onboarded && store.shot == nil && !underTest { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .timeSensitive]) }
        }
        .onAppear {
            collapse.onCollapse = { [weak store] in if store?.onShift == true { store?.startAreYouOK() } }
            collapse.start()
            if store.shot == "me" { store.tab = .me }
            if store.shot == "history" || store.shot == "pastshift" { store.tab = .history }
            if ["shift", "stale", "offwrist", "summary"].contains(store.shot ?? "") { store.tab = .shift }
        }
    }
}

struct TabBar: View {
    @Environment(Store.self) private var store
    private let items: [(Tab, String, String)] = [(.today, "Today", "sun.max.fill"), (.shift, "Live", "waveform.path.ecg"),
                                                   (.history, "History", "clock.arrow.circlepath"), (.me, "Me", "person.fill")]
    var body: some View {
        VStack(spacing: 0) {
            Rule()
            HStack {
                ForEach(items, id: \.0) { t, name, icon in
                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(S.spring) { store.tab = t }
                    } label: {
                        VStack(spacing: 3) {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: icon).font(.system(size: 20, weight: .semibold))
                                if t == .shift && store.onShift {
                                    Circle().fill(S.ember).frame(width: 7, height: 7).offset(x: 5, y: -2)
                                }
                            }
                            Text(name).font(S.text(13, .medium, relativeTo: .caption))
                        }
                        .foregroundStyle(store.tab == t ? S.bone : S.muted.opacity(0.7))
                        .frame(maxWidth: .infinity).padding(.top, 9).padding(.bottom, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(store.tab == t ? .isSelected : [])
                }
            }
        }
        .background(S.bg)
    }
}

/// Phone dropped or fell with the worker: an impact over ~4 g, then about 5 s with almost no movement.
/// (3 g fired on ordinary knocks; the stillness check is stricter too.)
@Observable
final class CollapseDetector {
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var impactAt: Date?
    @ObservationIgnored private var still: [Double] = []
    @ObservationIgnored var onCollapse: (() -> Void)?

    func start() {
        guard motion.isAccelerometerAvailable, !motion.isAccelerometerActive else { return }
        motion.accelerometerUpdateInterval = 1.0 / 50
        motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let self, let a = data?.acceleration else { return }
            let g = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
            if g > 4.0 { self.impactAt = .now; self.still = []; return }
            guard let t = self.impactAt else { return }
            self.still.append(abs(g - 1))
            if self.still.suffix(25).contains(where: { $0 > 0.08 }) && Date().timeIntervalSince(t) > 1 { self.impactAt = nil; return }
            if Date().timeIntervalSince(t) > 5 {
                self.impactAt = nil
                self.onCollapse?()
            }
        }
    }
}
