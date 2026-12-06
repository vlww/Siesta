import SwiftUI

struct AlarmView: View {
    @Environment(Store.self) private var store
    let alarm: Alarm
    var body: some View {
        switch alarm {
        case .breakNow: BreakNowView()
        case .callCountdown(let s): CountdownView(title: "Texting \(store.contact) in \(s)…", seconds: s, total: 10,
                                                  text: "No answer, heart rate still climbing.",
                                                  primary: ("Cancel", store.cancelCall), secondary: nil)
        case .areYouOK(let s): CountdownView(title: "Are you OK?", seconds: s, total: 30,
                                             text: "Hard fall, then no movement.",
                                             primary: ("I'm OK", store.imOK), secondary: ("Text now", { Task { await store.callForHelp() } }))
        case .calling(let msg, let placed): CallingView(message: msg, placed: placed)
        }
    }
}

// MARK: - Break now
struct BreakNowView: View {
    @Environment(Store.self) private var store
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let m = store.model
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Caption(store.alertFrom == "lead" ? "From \(store.crewLead)" : "Band buzzing red", color: S.bone.opacity(0.8))
                Spacer()
                Text(Date.now.formatted(date: .omitted, time: .shortened)).font(S.label).foregroundStyle(S.bone.opacity(0.8))
            }
            Spacer(minLength: 20)
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Circle().stroke(S.bone.opacity(0.25), lineWidth: 2)
                        .scaleEffect(pulse ? 1.5 + Double(i) * 0.25 : 0.9)
                        .opacity(pulse ? 0 : 0.8)
                        .animation(reduce ? nil : .easeOut(duration: 1.6).repeatForever(autoreverses: false).delay(Double(i) * 0.4), value: pulse)
                }
                Circle().fill(S.bone).frame(width: 18, height: 18)
            }
            .frame(width: 160, height: 160)
            .frame(maxWidth: .infinity)
            Spacer(minLength: 20)
            Text("Break now").font(S.num(64, relativeTo: .largeTitle)).foregroundStyle(S.bone)
            Text(store.isCoolDown ? "Cool-down · 10 min" : "Reset · until cleared")
                .font(S.text(15, .semibold)).foregroundStyle(S.bone.opacity(0.75)).padding(.bottom, 4)
            Text(reason).font(S.text(19, .medium, relativeTo: .title3)).foregroundStyle(S.bone.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            if let c = m.coreNow, let h = m.hrNow, let st = m.strainNow {
                HStack(spacing: 28) {
                    stat(store.temp(c), "core temp, est.")
                    stat("\(Int(h))", "bpm")
                    stat(String(format: "%.1f", st), "strain")
                }
                .padding(.top, 22)
            }
            Spacer(minLength: 20)
            if store.leadNotified {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(S.bone)
                    Text("\(store.crewLead) notified").font(S.strong).foregroundStyle(S.bone)
                }
                .padding(.bottom, 14)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            PrimaryButton(title: "Taking a break", bg: S.bone, fg: S.deep) { store.takeBreak() }
            Text("Find shade. Drink water.")
                .font(S.label).foregroundStyle(S.bone.opacity(0.8)).frame(maxWidth: .infinity).padding(.top, 10)
        }
        .padding(24)
        .background(S.deep.ignoresSafeArea())
        .onAppear { pulse = true }
        .accessibilityAction(named: "Taking a break") { store.takeBreak() }
    }

    private var reason: String {
        if store.alertFrom == "lead" { return "Break from \(store.crewLead)" }
        let r = store.shift?.alerts_log?.last?.reason ?? "Core temp rising"
        switch r {
        case "Heart rate high": return "Heart rate over \(store.hrLimit)"
        case "Required break": return "Required break"
        case "Core temp near limit", "Core temp at limit": return "Core temp near \(store.temp(Strain.coreLimit))"
        default: return "Core temp heading for \(store.temp(Strain.coreLimit))"
        }
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: -4) {
            Text(v).font(S.num(34)).foregroundStyle(S.bone)
            Text(l).font(S.label).foregroundStyle(S.bone.opacity(0.75))
        }
    }
}

// MARK: - countdown (call / are you OK)
struct CountdownView: View {
    let title: String
    let seconds: Int
    let total: Int
    let text: String
    let primary: (String, () -> Void)
    let secondary: (String, () -> Void)?

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                Ring(frac: Double(seconds) / Double(total), color: S.bone, width: 10)
                Text("\(seconds)").font(S.num(120)).foregroundStyle(S.bone)
                    .contentTransition(.numericText(countsDown: true))
            }
            .frame(width: 240, height: 240)
            Text(title).font(S.num(40, relativeTo: .largeTitle)).foregroundStyle(S.bone).multilineTextAlignment(.center)
            Text(text).font(S.body).foregroundStyle(S.bone.opacity(0.85)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            PrimaryButton(title: primary.0, bg: S.bone, fg: S.deep, action: primary.1)
            if let s = secondary { QuietButton(title: s.0, color: S.bone, action: s.1) }
        }
        .padding(24)
        .background(S.crimson.ignoresSafeArea())
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Calling
struct CallingView: View {
    @Environment(Store.self) private var store
    let message: String
    let placed: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            let failed = message.hasPrefix("Text failed") || message.hasPrefix("No network")
            Caption(placed ? "Text sent" : failed ? "Text not sent" : message.isEmpty ? "Sending" : "Not a real text",
                    color: failed ? S.orange : S.muted)
            Text("Texting \(store.contact)").font(S.num(46, relativeTo: .largeTitle)).foregroundStyle(S.bone)
            if failed {
                Text(message).font(S.body).foregroundStyle(S.orange).fixedSize(horizontal: false, vertical: true)
            } else if !message.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Caption("What \(store.contact) reads")
                    Text("“\(message)”").font(S.body).foregroundStyle(S.bone).fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 14)
                        .overlay(alignment: .leading) { Rectangle().fill(S.ember).frame(width: 3) }
                }
            } else {
                ProgressView().tint(S.bone)
            }
            Spacer()
            CallerRings(initial: String(store.contact.prefix(1))).frame(maxWidth: .infinity)
            Spacer()
        }
        .padding(24)
        .contentShape(Rectangle())
        .onTapGesture { if !message.isEmpty { store.endCall() } }
        // a quick confirmation: once the text is sent (or not), back to the session after a few seconds
        .task(id: message) {
            guard !message.isEmpty else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { store.endCall() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(S.bg.ignoresSafeArea())
    }
}

// MARK: - Break: recovery, then Cleared
struct BreakView: View {
    @Environment(Store.self) private var store
    @State private var ring = 0.0

    var body: some View {
        let hrs = store.model.breakHR
        let cleared = store.justCleared
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Caption(cleared ? "Band glowing green" : "\(store.ownBreak ? "Your break" : store.isCoolDown ? "Cool-down" : "Reset") · \(hrs.count) min", color: cleared ? S.shade : S.muted)
                Spacer()
            }
            if cleared {
                VStack(spacing: 14) {
                    ZStack {
                        Circle().trim(from: 0, to: ring).stroke(S.shade, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: "checkmark").font(.system(size: 50, weight: .bold)).foregroundStyle(S.shade)
                            .scaleEffect(ring > 0.9 ? 1 : 0.4).opacity(ring > 0.5 ? 1 : 0)
                    }
                    .frame(width: 124, height: 124)
                    Text("Cleared").font(S.num(52, relativeTo: .largeTitle)).foregroundStyle(S.shade)
                    Text("Heart rate under 110").font(S.body).foregroundStyle(S.muted)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .onAppear { withAnimation(.spring(response: 0.8, dampingFraction: 0.8)) { ring = 1 } }
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            } else {
                VStack(alignment: .leading, spacing: -10) {
                    if let c = store.clearedIn {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(c < 1 ? "<1" : "~\(Int(c.rounded(.up)))").font(S.num(96, relativeTo: .largeTitle)).foregroundStyle(S.bone)
                                .contentTransition(.numericText(countsDown: true))
                            Text("min until cleared").font(S.num(24, relativeTo: .title3)).foregroundStyle(S.muted)
                        }
                    } else {
                        Text("Stay in the shade").font(S.num(44, relativeTo: .largeTitle)).foregroundStyle(S.bone)
                    }
                    BreakChecks().padding(.top, 18)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let h = hrs.last {
                    Text("\(Int(h))").font(S.num(44)).foregroundStyle(cleared ? S.shade : S.bone)
                    Caption("bpm now")
                }
                Spacer()
            }
            RecoveryChart(hrs: hrs, fit: store.recoveryFit).frame(height: cleared ? 150 : 190)
            HStack(spacing: 12) {
                Image(systemName: "drop.fill").foregroundStyle(S.shade)
                Text(cleared ? "Drink a cup of water." : "Sip a cup of water.")
                    .font(S.body).foregroundStyle(S.bone).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(S.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Spacer(minLength: 0)
            if cleared {
                PrimaryButton(title: "Back to it", bg: S.shade, fg: S.bg) { store.backToWork() }
            } else {
                // always a way back: your own break ends whenever you like; a required one can be cut short
                QuietButton(title: store.ownBreak ? "Back to it" : "End break early", color: store.ownBreak ? S.bone : S.muted) { store.backToWork() }
            }
        }
        .padding(24)
        .background(S.bg.ignoresSafeArea())
        .animation(S.spring, value: cleared)
    }
}

/// The person being called, with slow outgoing rings.
struct CallerRings: View {
    let initial: String
    @State private var go = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Circle().stroke(S.ember.opacity(0.5), lineWidth: 1.5)
                    .scaleEffect(go ? 1.9 : 1).opacity(go ? 0 : 0.9)
                    .animation(reduce ? nil : .easeOut(duration: 2.4).repeatForever(autoreverses: false).delay(Double(i) * 0.8), value: go)
            }
            Circle().fill(S.ember)
            Text(initial).font(S.num(56)).foregroundStyle(S.bone)
        }
        .frame(width: 120, height: 120)
        .padding(50)
        .onAppear { go = true }
        .accessibilityHidden(true)
    }
}

/// What ends this break: a reset needs 2 min and HR under 110; a cool-down 10 min, HR under 110, core falling.
struct BreakChecks: View {
    @Environment(Store.self) private var store
    var body: some View {
        let n = store.model.breakHR.count
        let hrOK = (store.model.breakHR.last ?? 999) < Strain.clearedHR
        let core = store.model.core
        let falling = core.count >= 2 && core[core.count - 1] <= core[core.count - 2]
        let least = store.isCoolDown ? 10 : 2
        HStack(spacing: 16) {
            check("\(min(n, least))/\(least) min", n >= least)
            check("HR < 110", hrOK)
            if store.isCoolDown { check("Core falling", falling) }
        }
    }
    private func check(_ t: String, _ ok: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle").foregroundStyle(ok ? S.shade : S.muted)
            Text(t).font(S.text(14, .medium)).foregroundStyle(ok ? S.bone : S.muted)
        }
    }
}

// MARK: - Call for help, any time
/// Calls the emergency contact on request (asks first, so a stray tap never places a call).
struct CallHelpButton: View {
    @Environment(Store.self) private var store
    @State private var asking = false
    var body: some View {
        Button { asking = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "message.fill")
                Text("Text emergency contact").font(S.strong)
            }
            .foregroundStyle(S.ember).padding(.vertical, 12)
        }
        .confirmationDialog("Text \(store.contact) now?", isPresented: $asking, titleVisibility: .visible) {
            Button("Text \(store.contact)", role: .destructive) { Task { await store.callForHelp(reason: "Worker asked for help") } }
            Button("Cancel", role: .cancel) {}
        }
    }
}
