import SwiftUI

/// Jediný prehrávač pre všetky formáty (VLC) = jednotné ovládanie na iPhone aj Apple TV.
/// Drží aktuálne video, prechod na ďalšiu časť seriálu a okno po dopozerní filmu.
struct PlayerRouter: View {
    let session: PlayerSession
    let library: LibraryStore
    /// Výber filmu v okne po dopozerní (rodič zavrie prehrávač a otvorí detail).
    var onOpenNext: (MetaItem) -> Void = { _ in }
    var onEpisodeChange: (PlaybackTarget) -> Void = { _ in }
    var onFailure: () -> Void = {}

    @EnvironmentObject private var addons: AddonStore
    @Environment(\.dismiss) private var dismiss

    /// Nahradí `session` po prechode na ďalšiu časť.
    @State private var changed: PlayerSession?
    @State private var next: NextEpisode?
    @State private var loadingNext: PlaybackTarget?
    @State private var nextError: String?

    @State private var showPostWatch = false
    @State private var postWatchShown = false
    @State private var movieEnded = false

    private var active: PlayerSession { changed ?? session }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let n = loadingNext {
                nextScreen(n)
                    #if os(tvOS)
                    .onExitCommand { dismiss() }
                    #endif
            } else {
                player
            }
        }
        .task(id: active.target.videoId) {
            next = nil
            let n = await addons.nextEpisode(after: active.target)
            if !Task.isCancelled { next = n }
        }
        .sheet(isPresented: $showPostWatch, onDismiss: { if movieEnded { dismiss() } }) {
            PostWatchSheet(target: active.target,
                           onSelect: { meta in
                               movieEnded = false   // zatvára rodič
                               showPostWatch = false
                               onOpenNext(meta)
                           },
                           onClose: { showPostWatch = false })
            #if os(iOS)
            .presentationDetents([.medium, .large])
            #endif
        }
        #if os(iOS)
        .onAppear { PlayerOrientation.enterPlayer() }
        .onDisappear { PlayerOrientation.leavePlayer() }
        #endif
    }

    // MARK: Prehrávač

    @ViewBuilder private var player: some View {
        let s = active
        if let str = s.stream.url, let url = URL(string: str) {
            VLCPlayerView(url: url, target: s.target, lang: s.lang, subtitleAddons: addons.addons,
                          filename: s.stream.behaviorHints?.filename,
                          headers: s.stream.behaviorHints?.proxyHeaders?.request ?? [:],
                          startAt: library.resumePosition(for: s.target.videoId),
                          next: next,
                          onProgress: { pos, dur in
                              library.record(target: s.target, position: pos, duration: dur, source: s.source, next: next)
                          },
                          onClosed: { library.flushCloud() },
                          onNext: { playNext() },
                          onShowSimilar: { openPostWatch() },
                          onEnded: { autoNext in ended(autoNext: autoNext) },
                          onFailure: onFailure)
                .id(s.id)
        } else {
            message("Neplatná adresa streamu.")
        }
    }

    private func ended(autoNext: Bool) {
        if showPostWatch {
            movieEnded = true   // okno je už otvorené; prehrávač sa zavrie až s ním
        } else if autoNext && next != nil {
            playNext()
        } else if active.target.type == "movie" && !postWatchShown {
            movieEnded = true
            openPostWatch()
        } else {
            dismiss()
        }
    }

    private func openPostWatch() {
        postWatchShown = true
        showPostWatch = true
    }

    // MARK: Ďalšia časť

    private func playNext() {
        guard let n = next, loadingNext == nil else { return }
        let t = active.target.moved(to: n)
        let hint = active.source
        nextError = nil
        loadingNext = t
        Task { @MainActor in
            let r = await addons.streams(for: t)
            guard loadingNext == t else { return }
            // Rovnaký jazyk, addon a kvalita ako pri predchádzajúcej časti.
            guard let best = RankedStreams.build(from: r.groups).pick(like: hint) else {
                nextError = "Pre \(t.subtitle ?? "ďalšiu časť") sa nenašiel žiadny zdroj."
                return
            }
            changed = PlayerSession(best, target: t)
            onEpisodeChange(t)
            loadingNext = nil
        }
    }

    @ViewBuilder private func nextScreen(_ t: PlaybackTarget) -> some View {
        if let nextError {
            message(nextError)
        } else {
            VStack(spacing: 18) {
                ProgressView().tint(.white)
                Text("Ďalšia časť").font(.headline).foregroundStyle(.white.opacity(0.7))
                Text(t.fullTitle).font(.title2.bold())
                Button("Zavrieť") { dismiss() }
            }
            .foregroundStyle(.white)
        }
    }

    private func message(_ text: String) -> some View {
        VStack(spacing: 18) {
            Text(text).font(.headline).foregroundStyle(.white).multilineTextAlignment(.center)
            Button("Zavrieť") { dismiss() }
        }
        .padding(Metrics.edge)
    }
}
