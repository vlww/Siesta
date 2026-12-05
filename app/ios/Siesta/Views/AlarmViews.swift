import SwiftUI

struct AlarmView: View {
    @Environment(Store.self) private var store
    let alarm: Alarm

    var body: some View {
        switch alarm {
        case .breakNow: breakNow
        case .areYouOK(let s): areYouOK(s)
        case .calling(let msg, let placed): calling(msg, placed)
        }
    }

    private var breakNow: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            VStack(alignment: .leading, spacing: 0) {
                Text("Break").font(S.display(104)).frame(height: 92)
                Text("now").font(S.display(104)).frame(height: 92)
            }
            .foregroundStyle(S.bone)
            Text("Find shade. Drink water.").font(S.display(24)).foregroundStyle(S.bone)
            HStack(spacing: 32) {
                vital("Heart rate", store.shift?.heart_rate.map { "\(Int($0.rounded()))" } ?? "–")
                vital("Core temp (est.)", store.shift?.core_temp.map(store.temp) ?? "–")
            }
            .padding(.top, 16)
            Spacer()
            PrimaryButton(title: "Start break", bg: S.bone, fg: S.ember) { store.takeBreak() }
            QuietButton(title: "Not now") { store.notNow() }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(S.ember.ignoresSafeArea())
        .sensoryFeedback(.warning, trigger: alarm)
    }

    private func vital(_ label: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label14(label, color: S.bone.opacity(0.85))
            Text(v).font(S.display(48)).foregroundStyle(S.bone)
        }
    }

    private func areYouOK(_ s: Int) -> some View {
        VStack(spacing: 16) {
            Text("Are you OK?").font(S.display(48)).foregroundStyle(S.bone).frame(maxWidth: .infinity, alignment: .leading)
            Text("Calling \(store.contact) in").font(S.body).foregroundStyle(S.muted).frame(maxWidth: .infinity, alignment: .leading)
            Spacer()
            ZStack {
                Ring(frac: Double(s) / 30, color: S.ember, width: 8)
                Text("\(s)").font(S.display(120)).foregroundStyle(S.bone).monospacedDigit()
                    .contentTransition(.numericText(countsDown: true)).padding(.top, 16)
            }
            .frame(width: 240, height: 240)
            .animation(.linear(duration: 0.3), value: s)
            Spacer()
            PrimaryButton(title: "I'm OK") { store.imOK() }
            QuietButton(title: "Call now", color: S.ember) { store.callNow() }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(S.bg.ignoresSafeArea())
    }

    private func calling(_ msg: String, _ placed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Label14("Calling")
            Text(store.contact).font(S.display(48)).foregroundStyle(S.bone)
            if !store.contactPhone.isEmpty {
                Text(store.contactPhone).font(S.body).foregroundStyle(S.muted)
            }
            VStack(alignment: .leading, spacing: 0) {
                row("Heart rate", store.shift?.heart_rate.map { "\(Int($0.rounded())) bpm" } ?? "–")
                row("Core temp (est.)", store.shift?.core_temp.map { store.temp($0) + " " + store.tempUnit } ?? "–")
                row("Location", "Austin, TX")
                row("Buddy", store.buddy)
            }
            Spacer()
            if !placed && !msg.isEmpty {
                Text("Call line not set up").font(S.small).foregroundStyle(S.muted)
            }
            PrimaryButton(title: "End", bg: S.ember, fg: S.bone) { store.endCall() }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(S.bg.ignoresSafeArea())
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(S.body).foregroundStyle(S.muted)
            Spacer()
            Text(v).font(.system(size: 18, weight: .semibold)).foregroundStyle(S.bone)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Rectangle().fill(S.rule).frame(height: 1) }
    }
}
