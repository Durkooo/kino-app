import SwiftUI

/// Jediný prehrávač pre všetky formáty (VLC) = jednotné ovládanie na iPhone aj Apple TV.
/// Drží aktuálne video, náhradu nefunkčného zdroja, prechod na ďalšiu časť a okno po dopozeraní filmu.
struct PlayerRouter: View {
    let session: PlayerSession
    let library: LibraryStore
    /// Prvé video sa pustí od začiatku, aj keď je rozpozerané.
    var fromStart = false
    /// Výber filmu v okne po dopozeraní (rodič zavrie prehrávač a otvorí detail).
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
    /// Zdroj ďalšej časti, hľadaný už pred koncom tej súčasnej.
    @State private var prepared: Prepared?

    private struct NextSource {
        let stream: RankedStream
        let pool: [RankedStream]
        let failover: SourceFailover
    }

    private struct Prepared {
        let target: PlaybackTarget
        let started: Date
        let task: Task<NextSource?, Never>
    }

    // Náhrada zdroja, ktorý nejde alebo vypadol.
    @State private var failover = SourceFailover()
    @State private var refreshedSources = false
    @State private var switching = false
    @State private var gaveUp = false
    @State private var switchTask: Task<Void, Never>?
    /// Pozícia, od ktorej pokračuje náhradný zdroj (inak platí uložená pozícia).
    @State private var resumeAt: Double?
    @State private var notice: String?
    @StateObject private var sleep = SleepTimer()

    // Vstavané zdroje: pred každým spustením treba prihlásenie, na Webshare a Sosáči aj nový odkaz na video.
    @State private var ticket: (session: UUID, play: PlayTicket)?
    @State private var signInIsSlow = false
    /// Súbor zlyhal, relácia už možno neplatí.
    @State private var needsFreshLogin = false
    /// Prečo sa zo vstavaného zdroja neprehralo nič: „FastShare: chýba prihlásenie“. Ukáže sa pri náhradnom zdroji, alebo keď sa žiadny nenájde.
    @State private var problem: String?

    @State private var stillWatching = StillWatching()
    /// Otázka „Stále pozeráte?“ namiesto ďalšej časti.
    @State private var asking = false
    /// Časť dohrala a o pár sekúnd sa pustí ďalšia.
    @State private var countingDown = false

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
            } else if asking {
                askScreen.exitCommand { dismiss() }
            } else if countingDown, let next {
                NextCountdown(title: active.target.moved(to: next).fullTitle, onStart: startNext, onStop: { dismiss() })
                    .exitCommand { dismiss() }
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
        .onDisappear {
            switchTask?.cancel()
            prepared?.task.cancel()
            #if os(tvOS)
            DisplayMatcher.reset()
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
        let granted = ticket(for: s)
        if let source = BuiltInSource.owner(of: s.sourceId), granted == nil {
            signInScreen(s, source).exitCommand { dismiss() }
        } else if let url = granted?.url ?? s.stream.url.flatMap(URL.init(string:)) {
            VLCPlayerView(url: url, target: s.target, lang: s.lang, subtitleAddons: addons.addons,
                          ownSubtitles: s.stream.subtitles?.items ?? [],
                          filename: s.stream.behaviorHints?.filename,
                          headers: granted?.headers ?? s.stream.behaviorHints?.proxyHeaders?.request ?? [:],
                          startAt: startPosition(of: s),
                          notice: notice,
                          sleep: sleep,
                          next: next,
                          asksBeforeNext: stillWatching.asks,
                          onProgress: { pos, dur in
                              library.record(target: s.target, position: pos, duration: dur, source: s.source, next: next)
                              prepareNext(after: s.target, remaining: dur - pos)
                          },
                          onClosed: { library.flushCloud() },
                          onNext: {
                              stillWatching.touched()
                              playNext()
                          },
                          onTouched: { stillWatching.touched() },
                          onShowSimilar: { openPostWatch() },
                          onEnded: { autoNext in ended(autoNext: autoNext) },
                          onFailure: { pos, played in sourceFailed(at: pos, played: played) })
                .id(s.id)
        } else {
            message("Neplatná adresa streamu.")
        }
    }

    private func startPosition(of s: PlayerSession) -> Double {
        resumeAt ?? (fromStart && changed == nil ? 0 : library.resumePosition(for: s.target.videoId))
    }

    private func ended(autoNext: Bool) {
        if sleep.choice == .endOfEpisode {
            dismiss()
        } else if showPostWatch {
            movieEnded = true   // okno je už otvorené; prehrávač sa zavrie až s ním
        } else if autoNext && next != nil {
            if stillWatching.asks {
                asking = true
            } else {
                // Pri krátkej časti alebo po skoku na koniec sa zdroj ešte hľadať nemusel.
                prepareNext(after: active.target, remaining: 0)
                countingDown = true
            }
        } else if active.target.type == "movie" && !postWatchShown {
            movieEnded = true
            openPostWatch()
        } else {
            dismiss()
        }
    }

    /// Koniec odpočtu: dobehol sám, alebo niekto nechcel čakať.
    private func startNext(byHand: Bool) {
        guard countingDown else { return }
        countingDown = false
        if byHand { stillWatching.touched() } else { stillWatching.continued() }
        playNext()
    }

    private func openPostWatch() {
        postWatchShown = true
        showPostWatch = true
    }

    // MARK: Prihlásenie do vstavaného zdroja

    private func ticket(for s: PlayerSession) -> PlayTicket? { ticket?.session == s.id ? ticket?.play : nil }

    private func signInScreen(_ s: PlayerSession, _ source: BuiltInSource) -> some View {
        ZStack {
            if signInIsSlow {
                waiting("Prihlasujem sa do \(source.name)…", s.target.fullTitle)
            } else {
                // Býva to otázka okamihu, preto len to isté blikanie ako pri načítavaní videa.
                VStack {
                    HStack {
                        Spacer()
                        BlinkDot()
                    }
                    Spacer()
                }
                .padding(28)
            }
        }
        .task(id: s.id) { await signIn(s, source) }
    }

    private func signIn(_ s: PlayerSession, _ source: BuiltInSource) async {
        let slow = Task { @MainActor in
            try await Task.sleep(nanoseconds: 800_000_000)
            signInIsSlow = true
        }
        defer {
            slow.cancel()
            signInIsSlow = false
        }
        let size = s.stream.behaviorHints?.videoSize?.value
        do {
            let t = try await source.ticket(for: s.stream, fresh: needsFreshLogin)
            guard !Task.isCancelled else { return }
            needsFreshLogin = false
            ticket = (s.id, t)
        } catch {
            guard !Task.isCancelled, active.id == s.id else { return }
            let p = SourceProblem(error)
            if case .file = p {} else {
                problem = "\(source.name): \(p.note)"
                // Rovnako by dopadli aj ostatné súbory z tohto zdroja, pri nízkom kredite tie rovnako veľké a väčšie.
                for o in s.pool where BuiltInSource.owner(of: o.id) == source && (p != .noCredit || (o.size ?? 0) >= (size ?? 0)) { failover.skip(id: o.id) }
            }
            sourceFailed(at: startPosition(of: s), played: 0)
        }
    }

    // MARK: Náhrada zdroja

    private func sourceFailed(at position: Double, played: Double) {
        guard !switching, !gaveUp else { return }
        let s = active
        if ticket(for: s) != nil { needsFreshLogin = true }
        resumeAt = position > 5 ? position : 0
        if played >= 60 {
            // Vypadlo to počas pozerania, takže zdroj je dobrý: skús ho najprv znova.
            failover.played()
            notice = "Spojenie vypadlo, pokračujem"
            changed = PlayerSession(restarting: s)
            return
        }
        if ticket(for: s)?.isOld == true {
            // Súbor za to možno nemôže: ešte raz ten istý s novým prihlásením.
            changed = PlayerSession(restarting: s)
            return
        }
        failover.failed(id: s.sourceId, addon: s.source.addon)
        switching = true
        switchTask = Task { @MainActor in
            var pool = s.pool
            var found = await playable(failover.exhausted ? nil : failover.next(in: pool, after: s.lang),
                                       in: pool, lang: s.lang)
            // Zoznam mohol byť neúplný alebo starý: raz ho načítaj odznova.
            if found == nil, !failover.exhausted, !refreshedSources, !Task.isCancelled {
                refreshedSources = true
                pool = await addons.ranked(for: s.target).streams.pool(for: s.match)
                found = await playable(failover.next(in: pool, after: s.lang), in: pool, lang: s.lang)
            }
            finishSwitch(to: found, pool: pool, target: s.target)
        }
    }

    /// „Skúsiť znova“: čerstvý zoznam zdrojov, začína sa tým istým.
    private func retry() {
        let s = active
        failover = SourceFailover()
        problem = nil
        needsFreshLogin = true
        refreshedSources = true
        gaveUp = false
        switching = true
        onFailureChange(false)
        switchTask = Task { @MainActor in
            let ranked = await addons.ranked(for: s.target).streams
            let first = ranked.pick(like: s.source)
            let pool = ranked.pool(for: first?.match ?? .right)
            finishSwitch(to: await playable(first, in: pool, lang: s.lang), pool: pool, target: s.target)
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
        let replacement = "Náhradný zdroj: " + [found.lang.badge, found.details, found.addonName].compactMap { $0 }.joined(separator: " · ")
        notice = [problem, replacement].compactMap { $0 }.joined(separator: "\n")
        problem = nil
        changed = PlayerSession(found, target: target, pool: pool)
    }

    /// Bez potvrdenia sa nepustí súbor od 20 GB, ani keď jeho veľkosť addon zamlčal.
    private static func firstPlayable(_ first: RankedStream?, in pool: [RankedStream], lang: StreamLang,
                                      failover: SourceFailover) async -> (stream: RankedStream?, failover: SourceFailover) {
        var state = failover
        var candidate = first
        while let c = candidate, !Task.isCancelled {
            guard c.size == nil, let url = c.stream.url.flatMap(URL.init(string:)),
                  let size = await VideoQuality.probeSize(url: url, headers: c.stream.behaviorHints?.proxyHeaders?.request ?? [:]),
                  size >= VideoQuality.maxSize else { return (c, state) }
            state.skip(id: c.id)
            candidate = state.next(in: pool, after: lang)
        }
        return (nil, state)
    }

    private func playable(_ first: RankedStream?, in pool: [RankedStream], lang: StreamLang) async -> RankedStream? {
        let r = await Self.firstPlayable(first, in: pool, lang: lang, failover: failover)
        failover = r.failover
        return r.stream
    }

    private var failedScreen: some View {
        VStack(spacing: 18) {
            Text("Skúšané zdroje sa nedajú prehrať").font(.title3.bold())
            Text(problem.map { $0 + "." } ?? "Skontroluj internet a skús to znova, alebo vyber iný zdroj zo zoznamu.")
                .font(.callout).foregroundStyle(.white.opacity(0.7))
            Button("Skúsiť znova") { retry() }
            Button("Zoznam zdrojov") { dismiss() }
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(Metrics.edge)
    }

    // MARK: Ďalšia časť

    /// Posledné štyri minúty časti: nájdi zdroj ďalšej, aby na seba nadväzovali bez čakania.
    private func prepareNext(after current: PlaybackTarget, remaining: Double) {
        // Posledné hlásenie zo zatváraného prehrávača môže prísť až po prechode na ďalšiu časť.
        guard remaining <= 240, sleep.choice != .endOfEpisode, let n = next, loadingNext == nil, current == active.target else { return }
        let t = current.moved(to: n)
        guard prepared?.target != t else { return }
        prepared?.task.cancel()
        let hint = active.source
        prepared = Prepared(target: t, started: Date(), task: Task { @MainActor in await findSource(for: t, hint: hint) })
    }

    /// Rovnaký jazyk, addon a kvalita ako pri predchádzajúcej časti; na pomalé addony sa nečaká.
    private func findSource(for t: PlaybackTarget, hint: SourceHint) async -> NextSource? {
        let ranked = await addons.ranked(for: t) { ranked, late in
            ranked.hasCloseMatch(to: hint) || (late && ranked.pick(like: hint) != nil)
        }.streams
        guard let best = ranked.pick(like: hint) else { return nil }
        let pool = ranked.pool(for: best.match)
        let found = await Self.firstPlayable(best, in: pool, lang: best.lang, failover: SourceFailover())
        return found.stream.map { NextSource(stream: $0, pool: pool, failover: found.failover) }
    }

    private func playNext() {
        guard let n = next, loadingNext == nil else { return }
        let t = active.target.moved(to: n)
        let hint = active.source
        // Odkazy na videá časom prestávajú platiť, preto sa starší výsledok (dlhá pauza) nepoužije.
        let ready = prepared.flatMap { $0.target == t && Date().timeIntervalSince($0.started) < 15 * 60 ? $0.task : nil }
        nextError = nil
        loadingNext = t
        switchTask = Task { @MainActor in
            var found = await ready?.value
            if found == nil, !Task.isCancelled { found = await findSource(for: t, hint: hint) }
            guard !Task.isCancelled, loadingNext == t else { return }
            prepared = nil
            guard let found else {
                nextError = "Pre \(t.subtitle ?? "ďalšiu časť") sa nenašiel žiadny zdroj."
                return
            }
            failover = found.failover
            refreshedSources = false
            resumeAt = nil
            notice = nil
            changed = PlayerSession(found.stream, target: t, pool: found.pool)
            onEpisodeChange(t)
            loadingNext = nil
        }
    }

    private var askScreen: some View {
        VStack(spacing: 18) {
            Text("Stále pozeráte?").font(.title2.bold())
            Text([active.target.title, next.map { "ďalšia časť S\($0.season)E\($0.episode)" }].compactMap { $0 }.joined(separator: " · "))
                .font(.callout).foregroundStyle(.white.opacity(0.7))
            Button("Pokračovať") {
                stillWatching.touched()
                asking = false
                playNext()
            }
            Button("Zavrieť") { dismiss() }
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(Metrics.edge)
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
