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
    @State private var loadingFor: String?
    @State private var session: PlayerSession?
    @State private var nextDetail: MetaItem?

    @State private var autoplayPending: Bool
    /// Po zavretí prehrávača nezostávaj v zozname zdrojov.
    @State private var leaveOnClose = false
    @State private var playbackFailed = false
    @State private var showsOthers = false
    @State private var showsReported = false
    @State private var openingDetail = false

    /// „Od začiatku“: platí len pre prvé prehratie, výber iného zdroja už pokračuje tam, kde sa skončilo.
    @State private var fromStart: Bool

    /// Zisťuje sa veľkosť súboru, ktorú addon neuviedol.
    @State private var checking = false
    @State private var tooBig: (item: RankedStream, size: Double)?

    /// - Parameters:
    ///   - autoplay: zdroj sa vyberie sám a po zavretí prehrávača sa vrátime tam, odkiaľ sme prišli
    ///   - fromStart: uložené miesto sa nepoužije
    init(target: PlaybackTarget, autoplay: Bool = false, fromStart: Bool = false) {
        _target = State(initialValue: target)
        _autoplayPending = State(initialValue: autoplay)
        _fromStart = State(initialValue: fromStart)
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
        .overlay {
            if checking { ProgressView().scaleEffect(1.5) }
        }
        .alert("Súbor má \(VideoQuality.format(tooBig?.size ?? 0))",
               isPresented: Binding(get: { tooBig != nil }, set: { if !$0 { tooBig = nil } }),
               presenting: tooBig?.item) { item in
            Button("Vybrať iný", role: .cancel) {}
            Button("Prehrať aj tak") { play(item) }
        }
        .navigationTitle(target.fullTitle)
        .hidesTabBar()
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
                // Zdroje pribúdajú postupne, ako addony odpovedajú.
                ProgressView(ranked.items.isEmpty ? "Hľadám zdroje…" : "Hľadám ďalšie zdroje…")
            } else if ranked.items.isEmpty {
                Text(emptyMessage).foregroundStyle(.secondary)
            } else if playbackFailed {
                Text("Posledný zdroj sa nepodarilo prehrať. Vyber iný, bude pokračovať od rovnakej minúty.")
                    .foregroundStyle(.secondary)
            }

            ForEach(ranked.items) { row($0) }

            // Kým sa hľadá, istota sa ešte môže zmeniť, preto sa iné filmy ponúknu až nakoniec.
            if !ranked.unsure.isEmpty {
                Section(isSeries ? "Možno iný seriál" : "Možno iný film") {
                    ForEach(ranked.unsure) { row($0) }
                }
            }
            if !loading, !ranked.others.isEmpty {
                Section {
                    Button(showsOthers ? "Skryť iné \(kind)" : "Zobraziť iné \(kind) (\(ranked.others.count))") { showsOthers.toggle() }
                    if showsOthers {
                        ForEach(ranked.others) { row($0) }
                    }
                }
            }
            if !loading, !ranked.reported.isEmpty {
                Section {
                    Button(showsReported ? "Skryť nahlásené súbory" : "Nahlásené súbory (\(ranked.reported.count))") { showsReported.toggle() }
                    if showsReported {
                        ForEach(ranked.reported) { row($0) }
                    }
                }
            }

            if !loading {
                ForEach(notes, id: \.self) { n in
                    Text(n).font(.caption2).foregroundStyle(.secondary)
                }
            }
            if let hiddenNote {
                Text(hiddenNote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if !loading, !ranked.items.isEmpty {
                Text("Súbor s iným filmom, zlým zvukom alebo titulkami nahlásite podržaním. Kino ho pri tomto titule už neponúkne na žiadnom vašom zariadení.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ item: RankedStream) -> some View {
        let reason = ranked.reason(item)
        let menu = reason == nil
            ? FileReason.allCases.map { r in HoldItem(name: "Nahlásiť: " + r.label(isSeries: isSeries).lowercased(), icon: "flag") { report(item, r) } }
            : [HoldItem(name: "Vrátiť medzi zdroje", icon: "arrow.uturn.backward") { report(item, nil) }]
        return HoldButton(name: item.summary, menu: menu, action: {
            leaveOnClose = false
            start(item)
        }) {
            HStack(alignment: .top, spacing: 14) {
                badge(item.lang)
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.summary).font(.headline)
                        .foregroundStyle(item.fromCinema ? Color.orange : Color.primary)
                    if let reason {
                        Label(reason.label(isSeries: isSeries), systemImage: "flag.fill").font(.caption.weight(.semibold)).foregroundStyle(Color.orange)
                    }
                    Text(item.addonName + (item.isHeavy ? " · na vaše pripojenie je priveľký, môže sa sekať" : ""))
                        .font(.caption).foregroundStyle(.secondary)
                    Text(item.originalText).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
    }

    /// - Parameter reason: nil = súbor sa medzi zdroje vráti
    private func report(_ item: RankedStream, _ reason: FileReason?) {
        addons.report(item.identity, for: target, reason)
        withAnimation { ranked = ranked.applying(addons.reported(for: target)) }
        if ranked.reported.isEmpty { showsReported = false }
    }

    private var isSeries: Bool { target.type == "series" }
    private var kind: String { isSeries ? "časti a seriály" : "filmy" }

    private var emptyMessage: String {
        if !ranked.reported.isEmpty && ranked.unsure.isEmpty { return "Ostali len súbory, ktoré ste nahlásili." }
        if ranked.hiddenTooBig > 0 { return "Našli sa len zdroje v 4K alebo súbory od 20 GB, tie sa nezobrazujú." }
        if !ranked.unsure.isEmpty || !ranked.others.isEmpty {
            return isSeries ? "Túto časť zatiaľ addony nemajú. Našli sa len iné s podobným názvom."
                            : "Tento film zatiaľ addony nemajú. Našli sa len iné s podobným názvom."
        }
        return "Žiadne zdroje v slovenčine, češtine ani angličtine. Nainštaluj addon so streammi v Nastaveniach."
    }

    private func load() async {
        let wanted = target
        guard loadedFor != wanted.videoId, loadingFor != wanted.videoId else { return }
        loadingFor = wanted.videoId
        defer { if loadingFor == wanted.videoId { loadingFor = nil } }
        let hint = library.sourceHint(for: wanted)
        loading = true
        ranked = RankedStreams()
        showsOthers = false
        notes = []
        let search = SourceSearches.shared.search(for: wanted, addons: addons)
        var stoppedEarly = false
        for await _ in search.changes() {
            guard target == wanted else { return }
            ranked = search.streams
            // Pri priamom prehrávaní netreba čakať na všetky addony, ak už máme to, čo hralo naposledy.
            stoppedEarly = autoplayPending && !search.isDone
                && (ranked.hasCloseMatch(to: hint) || (search.isLate && ranked.pick(like: hint) != nil))
            if stoppedEarly { break }
        }
        guard !Task.isCancelled, target == wanted else { return }
        notes = search.notes
        loading = false
        // Neúplný zoznam sa pri návrate z prehrávača načíta celý.
        if !stoppedEarly { loadedFor = wanted.videoId }

        if autoplayPending {
            autoplayPending = false
            if let best = ranked.pick(like: hint) {
                leaveOnClose = true
                start(best)
            }
        }
    }

    // MARK: Prehrávač

    private func start(_ item: RankedStream) {
        guard item.size == nil, let url = item.stream.url.flatMap(URL.init(string:)) else { return play(item) }
        guard !checking else { return }
        checking = true
        Task {
            let size = await VideoQuality.probeSize(url: url, headers: item.stream.behaviorHints?.proxyHeaders?.request ?? [:])
            checking = false
            if let size, size >= VideoQuality.maxSize { tooBig = (item, size) } else { play(item, size: size) }
        }
    }

    private func play(_ item: RankedStream, size: Double? = nil) {
        playbackFailed = false
        session = PlayerSession(item, target: target, pool: ranked.pool(for: item.match), size: size)
    }

    private func player(_ s: PlayerSession) -> some View {
        PlayerRouter(session: s, library: library, fromStart: fromStart,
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
                     onFailureChange: { playbackFailed = $0 })
            .environmentObject(addons)
            .environmentObject(tmdb)
            .environmentObject(library)
            .environment(watchlist)
            #if os(tvOS)
            .ignoresSafeArea()
            #endif
    }

    private func playerClosed() {
        fromStart = false
        // Pri chybe ostaneme v zozname, aby sa dal vybrať iný zdroj.
        if leaveOnClose && !playbackFailed && !openingDetail {
            dismiss()
        } else {
            // V prehrávači sa mohol nejaký súbor nahlásiť.
            ranked = ranked.applying(addons.reported(for: target))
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

    private var hiddenNote: String? {
        var parts: [String] = []
        if ranked.hiddenOtherLanguage > 0 { parts.append("\(ranked.hiddenOtherLanguage) v iných jazykoch") }
        if ranked.hiddenUnsupported > 0 { parts.append("\(ranked.hiddenUnsupported) bez priameho odkazu (torrenty)") }
        if ranked.hiddenTooBig > 0 { parts.append("\(ranked.hiddenTooBig) v 4K alebo od 20 GB") }
        if !ranked.hiddenSD.isEmpty { parts.append("\(ranked.hiddenSD.count) v SD") }
        return parts.isEmpty ? nil : "Skryté: " + parts.joined(separator: ", ") + "."
    }
}
