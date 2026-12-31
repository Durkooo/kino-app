import SwiftUI

/// Krátky odpočet medzi časťami seriálu. Ďalšia sa dá pustiť hneď alebo celkom zastaviť.
struct NextCountdown: View {
    static let seconds = 5
    #if os(tvOS)
    private static let ringSize: CGFloat = 150
    #else
    private static let ringSize: CGFloat = 84
    #endif

    /// „Názov S1E5“
    let title: String
    /// `true` = niekto stlačil tlačidlo, `false` = odpočet dobehol sám.
    let onStart: (Bool) -> Void
    let onStop: () -> Void

    private enum Field: Hashable { case start, stop }

    @State private var left = Self.seconds
    @FocusState private var focus: Field?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 18) {
            Text("Ďalšia časť").font(.headline).foregroundStyle(.white.opacity(0.7))
            Text(title).font(.title2.bold())
            ring
            HStack(spacing: 20) {
                button("Pustiť hneď", icon: "play.fill", id: .start) { onStart(true) }
                button("Zastaviť", icon: "stop.fill", id: .stop, action: onStop)
            }
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(Metrics.edge)
        #if os(tvOS)
        .defaultFocus($focus, .start)
        .onPlayPauseCommand { onStart(true) }
        #endif
        // V odloženej appke odpočet počká, inak by sa ďalšia časť spustila na pozadí.
        .task(id: phase) {
            guard phase == .active else { return }
            while left > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                left -= 1
            }
            onStart(false)
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.2), lineWidth: 6)
            Circle()
                .trim(from: 0, to: Double(left) / Double(Self.seconds))
                .stroke(.white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: left)
            Text("\(left)").font(.title.bold().monospacedDigit())
        }
        .frame(width: Self.ringSize, height: Self.ringSize)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Spustí sa o \(left) s")
    }

    private func button(_ text: String, icon: String, id: Field, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                Text(text)
            }
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 22).padding(.vertical, 12)
            .background(Color.white.opacity(id == .start ? 0.25 : 0.12), in: Capsule())
        }
        .buttonStyle(FocusRingButtonStyle(cornerRadius: 40))
        .focused($focus, equals: id)
    }
}
