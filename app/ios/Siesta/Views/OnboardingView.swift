import SwiftUI
import UserNotifications

struct OnboardingView: View {
    @Environment(Store.self) private var store
    enum Step: Int, CaseIterable { case welcome, pair, you, people, alerts }
    @State private var step: Step = .welcome
    @State private var days = 2

    var body: some View {
        ZStack {
            S.bg.ignoresSafeArea()
            switch step {
            case .welcome: WelcomeView { go(.pair) }.transition(.opacity)
            case .pair: PairView(done: { go(.you) }).transition(slide)
            case .you: you.transition(slide)
            case .people: people.transition(slide)
            case .alerts: alerts.transition(slide)
            }
        }
        .onAppear {
            if store.shot == "pair" { step = .pair }
            days = max(0, store.acclimatizationDay - 1)
        }
    }

    private var slide: AnyTransition { .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)) }
    private func go(_ s: Step) { withAnimation(S.spring) { step = s } }

    private func page<C: View>(_ n: Int, _ title: String, _ sub: String, next: String = "Continue", @ViewBuilder _ c: () -> C, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 6) {
                ForEach(1...4, id: \.self) { i in Capsule().fill(i <= n ? S.bone : S.rule).frame(height: 3) }
            }
            .padding(.top, 10)
            Text(title).font(S.num(40, relativeTo: .largeTitle)).foregroundStyle(S.bone).padding(.top, 18)
            Text(sub).font(S.body).foregroundStyle(S.muted).fixedSize(horizontal: false, vertical: true)
            c().padding(.top, 10)
            Spacer()
            PrimaryButton(title: next, action: action)
        }
        .padding(24)
    }

    private var you: some View {
        @Bindable var store = store
        return page(2, "About you", "Your heart-rate limit and how used to the heat your body is.") {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    VStack(alignment: .leading, spacing: -4) {
                        Caption("Age")
                        Text("\(store.age)").font(S.num(64)).foregroundStyle(S.bone).contentTransition(.numericText())
                    }
                    Spacer()
                    Stepper("Age", value: $store.age, in: 16...80).labelsHidden()
                }
                Caption("Heart-rate limit: \(store.hrLimit) bpm (180 − age)")
                Rule()
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 6) {
                        Caption("Days working in the heat")
                        Text(days == 0 ? "First day" : "\(days) day\(days == 1 ? "" : "s")").font(S.num(34)).foregroundStyle(days < 7 ? S.orange : S.shade)
                            .contentTransition(.numericText())
                        Stepper("Days", value: $days, in: 0...30).labelsHidden()
                    }
                    Spacer()
                    AcclimArc(day: days + 1)
                }
                Text("Almost half of heat deaths at work happen on the first day. Siesta is strictest for your first two weeks.")
                    .font(S.label).foregroundStyle(S.muted).fixedSize(horizontal: false, vertical: true)
            }
            .animation(S.spring, value: days)
        } action: {
            store.firstHeatDay = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now
            go(.people)
        }
    }

    private var people: some View {
        @Bindable var store = store
        return page(3, "Who to call", "If you don't answer a break alert, your crew lead is told. If you still don't, Siesta calls your contact.") {
            VStack(spacing: 0) {
                entry("Emergency contact", $store.contact)
                Rule()
                entry("Their phone", $store.contactPhone, .phonePad)
                Rule()
                entry("Crew lead", $store.crewLead)
                Rule()
            }
        } action: { go(.alerts) }
    }

    private func entry(_ k: String, _ b: Binding<String>, _ kb: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Caption(k)
            TextField(k, text: b).font(S.num(26)).foregroundStyle(S.bone).keyboardType(kb).autocorrectionDisabled()
        }
        .padding(.vertical, 12)
    }

    @State private var notifs: Bool?
    private var alerts: some View {
        page(4, "Break alerts", "Siesta buzzes your band and your phone, even with the screen locked.", next: "Start using Siesta") {
            VStack(alignment: .leading, spacing: 0) {
                perm("bell.badge.fill", "Time-sensitive alerts", "Break now, cleared, and the call countdown.", notifs) {
                    Task {
                        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .timeSensitive])) ?? false
                        await MainActor.run { withAnimation(S.spring) { notifs = ok } }
                    }
                }
                Rule()
                perm("rectangle.inset.topright.filled", "Lock Screen", "Next break and heart rate on your Lock Screen during a shift.", true) {}
                Rule()
                perm("iphone.radiowaves.left.and.right", "Fall check", "A hard impact then no movement asks \"Are you OK?\"", true) {}
            }
        } action: {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(S.spring) { store.onboarded = true }
        }
    }

    private func perm(_ icon: String, _ t: String, _ d: String, _ on: Bool?, _ act: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(S.amber).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(S.strong).foregroundStyle(S.bone)
                Text(d).font(S.label).foregroundStyle(S.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if on == true { Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(S.shade) }
            else { Button("Allow", action: act).font(S.strong).foregroundStyle(S.bone) }
        }
        .padding(.vertical, 16)
    }
}

// MARK: - Welcome: the sun on a hot horizon, shimmering
struct WelcomeView: View {
    let next: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    private let start = Date()

    var body: some View {
        VStack(spacing: 0) {
            TimelineView(.animation(paused: reduce)) { ctx in
                let t = Float(ctx.date.timeIntervalSince(start))
                horizon
                    .padding(.horizontal, -16).padding(.bottom, -8)     // draw past the edges so the wobble never shows a seam
                    .visualEffect { c, proxy in
                        c.distortionEffect(ShaderLibrary.heatShimmer(.float(t), .float2(proxy.size), .float(reduce ? 0 : 7)),
                                           maxSampleOffset: CGSize(width: 12, height: 4))
                    }
            }
            .frame(maxHeight: .infinity)
            .clipped()
            VStack(alignment: .leading, spacing: 14) {
                Logo(height: 44)
                Text("The weather app says how hot it is. Siesta says how much heat you can take today.")
                    .font(S.text(20, .medium, relativeTo: .title3)).foregroundStyle(S.bone).fixedSize(horizontal: false, vertical: true)
                Caption("Built on the Sensor Bio band.")
                PrimaryButton(title: "Get started", action: next).padding(.top, 14)
            }
            .padding(24)
        }
        .background(S.bg.ignoresSafeArea())
    }

    private var horizon: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, groundY = h * 0.68
            ZStack(alignment: .topLeading) {
                S.ground
                Circle().fill(S.ember).frame(width: w * 0.62).position(x: w * 0.5, y: groundY)
                Circle().fill(S.orange).frame(width: w * 0.42).position(x: w * 0.5, y: groundY)
                Circle().fill(S.amber).frame(width: w * 0.22).position(x: w * 0.5, y: groundY)
                // ground: heat stripes
                VStack(spacing: 0) {
                    ForEach(Array([S.crimson, S.deep, S.brand, S.ground, S.bg].enumerated()), id: \.offset) { i, c in
                        c.frame(height: (h - groundY) / 5)
                    }
                }
                .frame(width: w).offset(y: groundY)
            }
            .clipped()
        }
        .ignoresSafeArea(edges: .top)
        .accessibilityHidden(true)
    }
}

// MARK: - Pairing
struct PairView: View {
    @Environment(Store.self) private var store
    let done: () -> Void
    @State private var sweep = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let b = store.band
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 6) {
                ForEach(1...4, id: \.self) { i in Capsule().fill(i <= 1 ? S.bone : S.rule).frame(height: 3) }
            }
            .padding(.top, 10)
            Text(title(b.step)).font(S.num(40, relativeTo: .largeTitle)).foregroundStyle(color(b.step))
                .padding(.top, 18).contentTransition(.opacity)
            Text(line(b.step)).font(S.body).foregroundStyle(S.muted).contentTransition(.opacity)
            Spacer()
            ZStack { art(b) }.frame(maxWidth: .infinity).frame(height: 260)
            Spacer()
            switch b.step {
            case .paired: PrimaryButton(title: "Continue", action: finish)
            case .failed:
                PrimaryButton(title: "Try again") { store.source.endPairing(); store.pairBand() }
                QuietButton(title: "Skip for now", color: S.muted, action: finish)
            default: QuietButton(title: "Skip for now", color: S.muted, action: finish)
            }
        }
        .padding(24)
        .background(S.bg.ignoresSafeArea())
        .animation(S.spring, value: b)
        .onAppear { sweep = true; if b.step != .paired { store.pairBand() } }
        .onChange(of: b.step) { _, st in
            if st == .paired { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            if case .failed = st { UINotificationFeedbackGenerator().notificationOccurred(.error) }
        }
    }

    private func title(_ s: PairStep) -> String {
        switch s {
        case .paired: "Paired"
        case .pressButton: "Press the button"
        case .failed(let f): f.title
        default: "Pair your band"
        }
    }
    private func line(_ s: PairStep) -> String {
        switch s {
        case .idle, .searching: "Looking for your band"
        case .found: "Tap your band"
        case .connecting: "Connecting"
        case .pressButton: "Press the button on your band"
        case .paired: "Your band is on and reading."
        case .failed(let f): f.fix
        }
    }
    private func color(_ s: PairStep) -> Color {
        switch s { case .paired: S.shade; case .failed: S.orange; default: S.bone }
    }

    @ViewBuilder private func art(_ b: BandStatus) -> some View {
        switch b.step {
        case .paired:
            ZStack {
                Circle().fill(Color(hex: 0x6f9fd8).opacity(0.18))
                Image(systemName: "checkmark").font(.system(size: 70, weight: .bold)).foregroundStyle(S.shade)
            }
            .frame(width: 180, height: 180)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
        case .failed(let f):
            ZStack {
                Circle().stroke(S.orange.opacity(0.5), lineWidth: 2)
                Image(systemName: f.icon).font(.system(size: 54, weight: .semibold)).foregroundStyle(S.orange)
            }
            .frame(width: 160, height: 160)
            .transition(.scale(scale: 0.8).combined(with: .opacity))
        case .pressButton:
            ZStack {
                ForEach(0..<2, id: \.self) { i in
                    Circle().stroke(Color(hex: 0x6f9fd8).opacity(0.5), lineWidth: 2)
                        .scaleEffect(sweep ? 1.4 : 0.8).opacity(sweep ? 0 : 1)
                        .animation(reduce ? nil : .easeOut(duration: 1.2).repeatForever(autoreverses: false).delay(Double(i) * 0.6), value: sweep)
                }
                RoundedRectangle(cornerRadius: 16).fill(S.ground).frame(width: 90, height: 120)
                    .overlay(Circle().fill(Color(hex: 0x6f9fd8)).frame(width: 14, height: 14))
            }
            .frame(width: 200, height: 200)
        case .found, .connecting:
            VStack(spacing: 10) {
                ForEach(b.found) { f in
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        store.source.select(deviceId: f.id)
                    } label: { bandCard(f, busy: b.step == .connecting) }
                    .buttonStyle(PressStyle())
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        case .idle, .searching:
            ForEach(0..<3, id: \.self) { i in
                Circle().stroke(S.bone.opacity(0.35), lineWidth: 1.5)
                    .scaleEffect(sweep ? 1.0 : 0.2).opacity(sweep ? 0 : 1)
                    .animation(reduce ? nil : .easeOut(duration: 2.2).repeatForever(autoreverses: false).delay(Double(i) * 0.7), value: sweep)
            }
            Image(systemName: "applewatch.radiowaves.left.and.right").font(.system(size: 40)).foregroundStyle(S.bone)
        }
    }

    private func finish() { store.source.endPairing(); store.pairingDemo = false; done() }

    private func bandCard(_ f: FoundBand, busy: Bool) -> some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 8).fill(S.ground).frame(width: 44, height: 56)
                .overlay(Circle().fill(Color(hex: 0x6f9fd8)).frame(width: 8, height: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(f.name).font(S.strong).foregroundStyle(S.bone)
                Caption(f.id)
            }
            Spacer()
            if busy { ProgressView().tint(S.bone) }
            else {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 1).fill(i < f.signal ? S.bone : S.rule).frame(width: 4, height: CGFloat(6 + i * 5))
                    }
                }
                .accessibilityLabel("Signal \(f.signal) of 3")
            }
        }
        .padding(16)
        .background(S.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
