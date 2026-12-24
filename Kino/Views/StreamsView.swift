import SwiftUI

struct StreamsView: View {
    /// Čo sa práve hľadá/prehráva. Mení sa, keď prehrávač prejde na ďalšiu časť.
    @State private var target: PlaybackTarget

    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var tmdb: TMDBStore
    @Environment(WatchlistManager.self) private var watchlist
    @Environment(\.dismiss) private var dismiss

    @State private var ranked = RankedStreams()
    @State private var notes: [String] = []
    @State private var loading = true
    @State private var loadedFor: String?
    @State private var session: PlayerSession?
    @State private var nextDetail: MetaItem?

    @State private var autoplayPending: Bool
    /// Po zavretí prehrávača nezostávaj v zozname zdrojov.
    @State private var leaveOnClose = false
    @State private var playbackFailed = false
    @State private var openingDetail = false

    /// - Parameter autoplay: „Pokračovať v pozeraní“ – zdroj sa vyberie sám a po zavretí prehrávača
    ///   sa vrátime tam, odkiaľ sme prišli.
    init(target: PlaybackTarget, autoplay: Bool = false) {
        _target = State(initialValue: target)
        _autoplayPending = State(initialValue: autoplay)
    }

    var body: some View {
        Group {
            if autoplayPending {
                VStack(spacing: 16) {
                    ProgressView()
                    Text("Spúšťam \(target.fullTitle)…").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list
            }
        }
        .navigationTitle(target.fullTitle)
        .task(id: target.videoId) {
            // Počas prehrávania (prechod na ďalšiu časť) zoznam netreba, načíta sa až pri návrate.
            if session == nil { await load() }
        }
        .fullScreenCover(item: $session, onDismiss: playerClosed) { s in
            player(s)
        }
        .navigationDestination(item: $nextDetail) { DetailView(item: $0) }
    }

    // MARK: Zoznam zdrojov

    private var list: some View {
        List {
            if loading {
                ProgressView("Hľadám zdroje…")
            } else if ranked.items.isEmpty {
                Text("Žiadne zdroje v slovenčine, češtine ani angličtine. Nainštaluj addon so streammi v Nastaveniach.")
                    .foregroundStyle(.secondary)
            } else if playbackFailed {
                Text("Posledný zdroj sa nepodarilo prehrať. Vyber iný, bude pokračovať od rovnakej minúty.")
                    .foregroundStyle(.secondary)
            }

            ForEach(ranked.items) { item in
                Button {
                    leaveOnClose = false
                    start(item)
                } label: {
                    HStack(alignment: .top, spacing: 14) {
                        badge(item.lang)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.stream.name ?? "Stream").font(.headline)
                            if let t = item.stream.title ?? item.stream.description {
                                Text(t).font(.caption).foregroundStyle(.secondary).lineLimit(4)
                            }
                            Text(item.addonName).font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                }
            }

            if !loading {
                ForEach(notes, id: \.self) { n in
                    Text(n).font(.caption2).foregroundStyle(.secondary)
                }
            }
            if ranked.hiddenOtherLanguage > 0 || ranked.hiddenUnsupported > 0 {
                Text(hiddenNote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func load() async {
        guard loadedFor != target.videoId else { return }
        let wanted = target
        loading = true
        ranked = RankedStreams()
        notes = []
        let r = await addons.streams(for: wanted)
        if Task.isCancelled { return }
        ranked = RankedStreams.build(from: r.groups)
        notes = r.notes
        loading = false
        loadedFor = wanted.videoId

        if autoplayPending {
            autoplayPending = false
            if let best = ranked.pick(like: library.sourceHint(for: wanted)) {
                leaveOnClose = true
                start(best)
            }
        }
    }

    // MARK: Prehrávač

    private func start(_ item: RankedStream) {
        playbackFailed = false
        session = PlayerSession(item, target: target)
    }

    private func player(_ s: PlayerSession) -> some View {
        PlayerRouter(session: s, library: library,
                     onOpenNext: { meta in
                         // Zavri prehrávač a otvor detail vybraného filmu.
                         openingDetail = true
                         session = nil
                         DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                             nextDetail = meta
                             openingDetail = false
                         }
                     },
                     onEpisodeChange: { t in
                         target = t
                         leaveOnClose = true
                     },
                     onFailure: { playbackFailed = true })
            .environmentObject(addons)
            .environmentObject(tmdb)
            .environmentObject(library)
            .environment(watchlist)
            #if os(tvOS)
            .ignoresSafeArea()
            #endif
    }

    private func playerClosed() {
        // Pri chybe ostaneme v zozname, aby sa dal vybrať iný zdroj.
        if leaveOnClose && !playbackFailed && !openingDetail {
            dismiss()
        } else {
            Task { await load() }
        }
    }

    // MARK: Pomocné

    private func badge(_ lang: StreamLang) -> some View {
        Text(lang.badge)
            .font(.caption.weight(.bold))
            .frame(minWidth: 34)
            .padding(.vertical, 4)
            .background(lang == .unknown ? Color.gray.opacity(0.35) : Color.blue.opacity(0.35),
                        in: RoundedRectangle(cornerRadius: 6))
    }

    private var hiddenNote: String {
        var parts: [String] = []
        if ranked.hiddenOtherLanguage > 0 { parts.append("\(ranked.hiddenOtherLanguage) v iných jazykoch") }
        if ranked.hiddenUnsupported > 0 { parts.append("\(ranked.hiddenUnsupported) bez priameho odkazu (torrenty)") }
        return "Skryté: " + parts.joined(separator: ", ") + "."
    }
}
