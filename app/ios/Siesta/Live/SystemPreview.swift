import SwiftUI
import WidgetKit

/// Screenshot-only: renders the real Live Activity and widget views (compiled from SiestaWidgets/) on a
/// stand-in Lock Screen / Home Screen, because the simulator can't be locked or given a widget from the
/// command line. Reached only with `-shot lock`, `-shot lockbreak` or `-shot widget`, with live data.
struct SystemPreview: View {
    @Environment(Store.self) private var store
    let kind: String

    var body: some View {
        ZStack(alignment: .top) {
            S.ground.ignoresSafeArea()
            if kind == "widget" { home } else { lock }
        }
    }

    private var state: ShiftActivityAttributes.ContentState {
        let breakNow = kind == "lockbreak"
        return .init(phase: breakNow ? .breakNow : .working,
                     nextBreakMin: store.breakEstimate(at: .now).map { Int($0.rounded(.up)) },
                     bpm: store.model.hrNow.map { Int($0) }, clearedInMin: nil,
                     stripes: store.model.stripes.suffix(30).map { $0.rest ? -1 : $0.s }, updated: .now)
    }

    private var lock: some View {
        VStack(spacing: 0) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).month().day())).font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85)).padding(.top, 60)
            Text(Date.now.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                .font(.system(size: 92, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.92))
            Spacer()
            LockScreenView(state: state)
                .background(kind == "lockbreak" ? W.deep : W.bg, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.horizontal, 12)
                .padding(.bottom, 120)
        }
    }

    private var home: some View {
        let t = store.today
        let entry = ReadinessEntry(date: .now, score: t?.score, hours: (t?.hours ?? []).map { ($0.hour, $0.hi, $0.eff) })
        return VStack(spacing: 22) {
            HStack(spacing: 22) {
                widget { ReadinessWidgetView(entry: entry, forced: .systemSmall) }.frame(width: 158, height: 158)
                Spacer()
            }
            widget { ReadinessWidgetView(entry: entry, forced: .systemMedium) }.frame(height: 158)
            Spacer()
        }
        .padding(.horizontal, 24).padding(.top, 70)
    }

    private func widget<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        c().padding(14).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(W.bg, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
