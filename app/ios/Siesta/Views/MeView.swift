import SwiftUI

struct MeView: View {
    @Environment(Store.self) private var store
    @State private var pairing = false
    private enum Restart { case keep, forget }
    @State private var restart: Restart?

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Text("Me").font(S.num(34, relativeTo: .largeTitle)).foregroundStyle(S.bone).padding(.top, 8)

                // recovery is the hero: the number Siesta learned about you (hidden until there is one)
                if let r = store.recovery {
                    VStack(alignment: .leading, spacing: -4) {
                        Caption("Your recovery")
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(String(format: "%.1f", r.tau)).font(S.num(72)).foregroundStyle(S.shade)
                            Text("min").font(S.num(26)).foregroundStyle(S.muted)
                        }
                        Caption("From \(r.breaks) real break\(r.breaks == 1 ? "" : "s")").padding(.top, 6)
                    }
                }

                section("Band") {
                    row("Status", store.pairStatus.connected ? "Connected" : store.pairStatus.paired ? "Paired" : "Not paired",
                        store.pairStatus.connected ? S.shade : S.muted)
                    if let b = store.pairStatus.battery { row("Battery", "\(b)%", b < 20 ? S.amber : S.bone) }
                    Button { pairing = true } label: {
                        Text(store.pairStatus.paired ? "Pair again" : "Pair band").font(S.strong).foregroundStyle(S.bone).padding(.vertical, 12)
                    }
                }

                section("You") {
                    Stepper(value: $store.age, in: 16...80) {
                        HStack { Text("Age").font(S.body).foregroundStyle(S.bone); Spacer(); Text("\(store.age)").font(S.num(22)).foregroundStyle(S.bone) }
                    }
                    .padding(.vertical, 6)
                    Rule()
                    row("Heart-rate limit", "\(store.hrLimit) bpm")
                    Rule()
                    DatePicker("First day in the heat", selection: $store.firstHeatDay, in: ...Date.now, displayedComponents: .date)
                        .font(S.body).foregroundStyle(S.bone).padding(.vertical, 6)
                    Rule()
                    Toggle(isOn: $store.fahrenheit) { Text("Fahrenheit").font(S.body).foregroundStyle(S.bone) }
                        .tint(S.shade).padding(.vertical, 6)
                }

                section("If something happens") {
                    field("Emergency contact", $store.contact)
                    Rule()
                    field("Their phone", $store.contactPhone, keyboard: .phonePad)
                    Rule()
                    field("Coach or lead", $store.crewLead)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("\(store.crewLead) sees readiness, strain, alerts.").font(S.strong).foregroundStyle(S.bone)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) { Rectangle().fill(S.shade).frame(width: 3) }
                .background(S.surface)

                section("Start over") {
                    Button { restart = .keep } label: {
                        Text("Show setup again").font(S.strong).foregroundStyle(S.bone).padding(.vertical, 12)
                    }
                    Rule()
                    Button { restart = .forget } label: {
                        Text("Unpair band and show setup").font(S.strong).foregroundStyle(S.bone).padding(.vertical, 12)
                    }
                }
                .confirmationDialog("Back to the welcome screen?", isPresented: Binding(get: { restart != nil }, set: { if !$0 { restart = nil } }),
                                    titleVisibility: .visible) {
                    Button("Start over") { if let r = restart { store.restartSetup(forgetBand: r == .forget) }; restart = nil }
                    Button("Cancel", role: .cancel) { restart = nil }
                }

                section("Connection") {
                    field("Siesta server", $store.server, keyboard: .URL)
                    row("Status", store.online ? "Online" : "Offline", store.online ? S.shade : S.orange)
                    if store.online, let host = URL(string: store.base)?.host { row("Using", host) }
                }

                Button {
                    store.endShift()
                    withAnimation(S.spring) { store.onboarded = false }
                } label: {
                    Text("Sign out").font(S.strong).foregroundStyle(S.ember).frame(maxWidth: .infinity).padding(.vertical, 14)
                }
                .padding(.bottom, 30)
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .fullScreenCover(isPresented: $pairing) { PairView(done: { pairing = false }).environment(store) }
    }

    private func section<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Caption(t).padding(.bottom, 6)
            Rule()
            c()
        }
    }
    private func row(_ k: String, _ v: String, _ c: Color = S.bone) -> some View {
        HStack { Text(k).font(S.body).foregroundStyle(S.muted); Spacer(); Text(v).font(S.strong).foregroundStyle(c) }.padding(.vertical, 12)
    }
    private func field(_ k: String, _ b: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        HStack {
            Text(k).font(S.body).foregroundStyle(S.muted)
            Spacer()
            TextField(k, text: b).font(S.strong).foregroundStyle(S.bone).multilineTextAlignment(.trailing)
                .keyboardType(keyboard).textInputAutocapitalization(.never).autocorrectionDisabled()
        }
        .padding(.vertical, 12)
    }
}
