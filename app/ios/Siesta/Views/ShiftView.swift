import SwiftUI

struct ShiftView: View {
    @Environment(Store.self) private var store

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            content(now: ctx.date)
        }
    }

    @ViewBuilder private func content(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack { Text("Shift").font(S.display(24)).foregroundStyle(S.bone); Spacer(); BandPill() }
            if let s = store.shift, s.shift_state != "off" {
                if s.isBreak || s.justCleared {
                    BreakPanel(shift: s)
                } else {
                    working(s, now: now)
                }
            } else {
                notStarted
            }
        }
        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 16)
    }

    private func working(_ s: ShiftState, now: Date) -> some View {
        let nb = store.nextBreak(at: now)
        let total = Double(s.work_min ?? 25)
        let last5 = (nb ?? 99) <= 5
        let dim = store.isStale
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 20) {
                ZStack {
                    Ring(frac: (nb ?? 0) / total, color: last5 ? S.ember : S.bone, width: 7)
                    VStack(spacing: -6) {
                        Text(nb.map { "\(Int($0.rounded(.up)))" } ?? "–").font(S.display(96))
                            .foregroundStyle(dim ? S.muted : (last5 ? S.ember : S.bone)).monospacedDigit()
                            .contentTransition(.numericText(countsDown: true))
                        Text("min").font(S.display(24)).foregroundStyle(S.muted)
                    }
                    .padding(.top, 4)
                }
                .frame(width: 200, height: 200)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Next break").font(S.display(24)).foregroundStyle(S.bone)
                    if dim { Text("No recent reading").font(S.body).foregroundStyle(S.amber) }
                }
            }
            PulseRibbon(beats: store.beats, ibi: store.lastIbi, hr: s.heart_rate, live: !dim && s.band.worn != false, windowS: 6)
                .frame(height: 108)
            HStack(alignment: .bottom, spacing: 0) {
                stat("Heat strain", s.strain.map { String(format: "%.1f", $0) } ?? "–", (s.strain_zone ?? "").capitalized)
                Spacer()
                HStack(alignment: .bottom, spacing: 12) {
                    stat("Core temp (est.)", s.core_temp.map(store.temp) ?? "–", store.tempUnit)
                    MiniThermometer(core: s.core_temp).frame(height: 72)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 6) {
                ShiftStripes(stripes: s.stripes).frame(height: 36)
                HStack {
                    Text(Date().addingTimeInterval(-(s.minute ?? 0) * 60).formatted(date: .omitted, time: .shortened))
                    Spacer()
                    Text("Now")
                }
                .font(S.small).foregroundStyle(S.muted)
            }
            QuietButton(title: "Take a break") { store.takeBreak() }
        }
    }

    private func stat(_ label: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label14(label)
            Text(value).font(S.display(48)).foregroundStyle(store.isStale ? S.muted : S.bone).monospacedDigit()
            Text(unit).font(S.small).foregroundStyle(S.muted)
        }
    }

    private var notStarted: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            Text("Not on shift").font(S.display(48)).foregroundStyle(S.bone)
            Text("Put your band on, then start.").font(S.body).foregroundStyle(S.muted)
            Spacer()
            PrimaryButton(title: "Start shift") { store.startShift() }
        }
    }
}

/// Recovery view: heart rate falling toward the cleared line.
struct BreakPanel: View {
    @Environment(Store.self) private var store
    let shift: ShiftState

    var body: some View {
        let cleared = shift.justCleared || shift.cleared_in_min == 0
        VStack(alignment: .leading, spacing: 20) {
            Label14("On break", color: S.shade)
            if cleared {
                Text("Cleared").font(S.display(96)).foregroundStyle(S.shade)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("Cleared in").font(S.display(24)).foregroundStyle(S.bone)
                    Text(shift.cleared_in_min.map { "~\(Int($0.rounded(.up)))" } ?? "–").font(S.display(96)).foregroundStyle(S.shade)
                    Text("min").font(S.display(24)).foregroundStyle(S.muted)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(shift.heart_rate.map { "\(Int($0.rounded()))" } ?? "–").font(S.display(48)).foregroundStyle(S.bone)
                Text("bpm").font(S.body).foregroundStyle(S.muted)
            }
            RecoveryChart(hrs: shift.break_hr).frame(height: 200)
            Spacer(minLength: 0)
            if cleared {
                PrimaryButton(title: "Back to work", bg: S.shade, fg: S.bg) { store.backToWork() }
            } else {
                Text("Stay in the shade.").font(S.body).foregroundStyle(S.muted).frame(maxWidth: .infinity)
            }
        }
    }
}
