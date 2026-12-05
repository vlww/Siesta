import SwiftUI

struct MeView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var s = store
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("Me").font(S.display(48)).foregroundStyle(S.bone)
                section("You") {
                    Stepper(value: $s.age, in: 16...80) { kv("Age", "\(store.age)") }
                    Toggle(isOn: $s.fahrenheit) { Text("Fahrenheit").font(S.body).foregroundStyle(S.bone) }.tint(S.shade)
                }
                section("Emergency contact") {
                    field("Name", $s.contact)
                    field("Phone", $s.contactPhone)
                }
                section("Buddy") { field("Buddy", $s.buddy) }
                section("Band") {
                    kv("Status", store.band.connected ? "Connected" : (store.band.available ? "Not connected" : "Unavailable"))
                    kv("Battery", store.band.battery.map { "\($0)%" } ?? "–")
                    kv("Last sync", store.band.lastSync?.formatted(date: .omitted, time: .shortened) ?? "–")
                    if store.band.available {
                        if let p = store.band.pairing { Text(p).font(S.body).foregroundStyle(S.amber) }
                        ForEach(store.band.devices, id: \.id) { d in
                            Button(d.name) { store.source.select(deviceId: d.id) }.font(S.body).foregroundStyle(S.bone)
                        }
                        HStack {
                            QuietButton(title: "Sign in") { store.signInBand() }
                            QuietButton(title: "Pair") { store.source.beginPairing() }
                        }
                    }
                }
                section("Server") {
                    field("Address", $s.server)
                    QuietButton(title: "Reconnect") { store.connect(); Task { await store.refresh() } }
                }
                QuietButton(title: "End shift", color: S.ember) { store.endShift() }
            }
            .padding(24)
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label14(title)
            c()
        }
    }

    private func kv(_ k: String, _ v: String) -> some View {
        HStack { Text(k).font(S.body).foregroundStyle(S.bone); Spacer(); Text(v).font(S.body).foregroundStyle(S.muted) }
    }

    private func field(_ k: String, _ b: Binding<String>) -> some View {
        HStack {
            Text(k).font(S.body).foregroundStyle(S.bone)
            TextField(k, text: b).font(S.body).foregroundStyle(S.bone).multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(S.rule).frame(height: 1) }
    }
}
