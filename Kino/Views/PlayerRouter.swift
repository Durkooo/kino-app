import SwiftUI

/// Jediný prehrávač pre všetky formáty (VLC) = jednotné ovládanie na iPhone aj Apple TV.
/// Drží aktuálne video, náhradu nefunkčného zdroja, prechod na ďalšiu časť a okno po dopozeraní filmu.
struct PlayerRouter: View {
    let session: PlayerSession
    let library: LibraryStore
    /// Výber filmu v okne po dopozerní (rodič zavrie prehrávač a otvorí detail).
    var onOpenNext: (MetaItem) -> Void = { _ in }
    var onEpisodeChange: (PlaybackTarget) -> Void = { _ in }
    /// `true` = nenašla sa ani náhrada; `false` = používateľ to skúša znova.
    var onFailureChange: (Bool) -> Void = { _ in }

    @EnvironmentObject private var addons: AddonStore
    @Environment(\.dismiss) private var dismiss

    /// Nahradí `session` po prechode na ďalšiu časť.
    @State private var changed: PlayerSession?
    @State private var next: NextEpisode?
    @State private var loadingNext: PlaybackTarget?
    @State private var nextError: String?

    // Náhrada zdroja, ktorý nejde alebo vypadol.
    @State private var failover = SourceFailover()
    @State private var refreshedSources = false
    @State private var switching = false
    @State private var gaveUp = false
    @State private var switchTask: Task<Void, Never>?
    /// Pozícia, od ktorej pokračuje náhradný zdroj (inak platí uložená pozícia).
    @State private var resumeAt: Double?
    @State private var notice: String?

    @State private var showPostWatch = false
    @State private var postWatchShown = false
    @State private var movieEnded = false

    private var active: PlayerSession { changed ?? session }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let n = loadingNext {
                nextScreen(n).exitCommand { dismiss() }
            } else if switching {
                waiting("Zdroj nejde, hľadám náhradný…", active.target.fullTitle).exitCommand { dismiss() }
            } else if gaveUp {
                failedScreen.exitCommand { dismiss() }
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
        .onDisappear { switchTask?.cancel() }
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
                          startAt: resumeAt ?? library.resumePosition(for: s.target.videoId),
                          notice: notice,
                          next: next,
                          onProgress: { pos, dur in
                              library.record(target: s.target, position: pos, duration: dur, source: s.source, next: next)
                          },
                          onClosed: { library.flushCloud() },
                          onNext: { playNext() },
                          onShowSimilar: { openPostWatch() },
                          onEnded: { autoNext in ended(autoNext: autoNext) },
                          onFailure: { pos, played in sourceFailed(at: pos, played: played) })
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

    // MARK: Náhrada zdroja

    private func sourceFailed(at position: Double, played: Double) {
        guard !switching, !gaveUp else { return }
        let s = active
        resumeAt = position > 5 ? position : 0
        if played >= 60 {
            // Vypadlo to počas pozerania, takže zdroj je dobrý: skús ho najprv znova.
            failover.played()
            notice = "Spojenie vypadlo, pokračujem"
            changed = PlayerSession(restarting: s)
            return
        }
        failover.failed(id: s.sourceId, addon: s.source.addon)
        switching = true
        switchTask = Task { @MainActor in
            var pool = s.pool
            var found = await firstPlayable(failover.exhausted ? nil : failover.next(in: pool, after: s.lang),
                                            in: pool, lang: s.lang)
            // Zoznam mohol byť neúplný alebo starý: raz ho načítaj odznova.
            if found == nil, !failover.exhausted, !refreshedSources, !Task.isCancelled {
                refreshedSources = true
                pool = RankedStreams.build(from: await addons.streams(for: s.target).groups).pool
                found = await firstPlayable(failover.next(in: pool, after: s.lang), in: pool, lang: s.lang)
            }
            finishSwitch(to: found, pool: pool, target: s.target)
        }
    }

    /// „Skúsiť znova“: čerstvý zoznam zdrojov, začína sa tým istým.
    private func retry() {
        let s = active
        failover = SourceFailover()
        refreshedSources = true
        gaveUp = false
        switching = true
        onFailureChange(false)
        switchTask = Task { @MainActor in
            let ranked = RankedStreams.build(from: await addons.streams(for: s.target).groups)
            let found = await firstPlayable(ranked.pick(like: s.source), in: ranked.pool, lang: s.lang)
            finishSwitch(to: found, pool: ranked.pool, target: s.target)
        }
    }

    private func finishSwitch(to found: RankedStream?, pool: [RankedStream], target: PlaybackTarget) {
        guard !Task.isCancelled else { return }
        switching = false
        guard let found else {
            gaveUp = true
            onFailureChange(true)
            return
        }
        notice = "Náhradný zdroj: " + [found.lang.badge, found.details, found.addonName].compactMap { $0 }.joined(separator: " · ")
        changed = PlayerSession(found, target: target, pool: pool)
    }

    /// Bez potvrdenia sa nepustí súbor od 20 GB, ani keď jeho veľkosť addon zamlčal.
    private func firstPlayable(_ first: RankedStream?, in pool: [RankedStream], lang: StreamLang) async -> RankedStream? {
        var candidate = first
        while let c = candidate, !Task.isCancelled {
            guard c.size == nil, let url = c.stream.url.flatMap(URL.init(string:)),
                  let size = await VideoQuality.probeSize(url: url, headers: c.stream.behaviorHints?.proxyHeaders?.request ?? [:]),
                  size >= VideoQuality.maxSize else { return c }
            failover.skip(id: c.id)
            candidate = failover.next(in: pool, after: lang)
        }
        return nil
    }

    private var failedScreen: some View {
        VStack(spacing: 18) {
            Text("Skúšané zdroje sa nedajú prehrať").font(.title3.bold())
            Text("Skontroluj internet a skús to znova, alebo vyber iný zdroj zo zoznamu.")
                .font(.callout).foregroundStyle(.white.opacity(0.7))
            Button("Skúsiť znova") { retry() }
            Button("Zoznam zdrojov") { dismiss() }
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(Metrics.edge)
    }

    // MARK: Ďalšia časť

    private func playNext() {
        guard let n = next, loadingNext == nil else { return }
        let t = active.target.moved(to: n)
        let hint = active.source
        nextError = nil
        loadingNext = t
        failover = SourceFailover()
        refreshedSources = false
        resumeAt = nil
        notice = nil
        switchTask = Task { @MainActor in
            // Rovnaký jazyk, addon a kvalita ako pri predchádzajúcej časti; na pomalé addony sa nečaká.
            let r = await addons.streams(for: t) { groups, late in
                let ranked = RankedStreams.build(from: groups)
                return ranked.hasCloseMatch(to: hint) || (late && !ranked.items.isEmpty)
            }
            let ranked = RankedStreams.build(from: r.groups)
            let best = ranked.pick(like: hint)
            let found = await firstPlayable(best, in: ranked.pool, lang: best?.lang ?? .unknown)
            guard !Task.isCancelled, loadingNext == t else { return }
            guard let found else {
                nextError = "Pre \(t.subtitle ?? "ďalšiu časť") sa nenašiel žiadny zdroj."
                return
            }
            changed = PlayerSession(found, target: t, pool: ranked.pool)
            onEpisodeChange(t)
            loadingNext = nil
        }
    }

    @ViewBuilder private func nextScreen(_ t: PlaybackTarget) -> some View {
        if let nextError {
            message(nextError)
        } else {
            waiting("Ďalšia časť", t.fullTitle)
        }
    }

    private func waiting(_ label: String, _ title: String) -> some View {
        VStack(spacing: 18) {
            ProgressView().tint(.white)
            Text(label).font(.headline).foregroundStyle(.white.opacity(0.7))
            Text(title).font(.title2.bold())
            Button("Zavrieť") { dismiss() }
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(Metrics.edge)
    }

    private func message(_ text: String) -> some View {
        VStack(spacing: 18) {
            Text(text).font(.headline).foregroundStyle(.white).multilineTextAlignment(.center)
            Button("Zavrieť") { dismiss() }
        }
        .padding(Metrics.edge)
    }
}

private extension View {
    /// Tlačidlo Späť na ovládači Apple TV; na iPhone nerobí nič.
    @ViewBuilder func exitCommand(_ action: @escaping () -> Void) -> some View {
        #if os(tvOS)
        onExitCommand(perform: action)
        #else
        self
        #endif
    }
}
