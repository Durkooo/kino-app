import SwiftUI

/// Záložka „Návrhy“: posledných desať filmov z histórie a pod každým podobné, ktoré ešte nepoznáš.
struct SuggestionsView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var tmdb: TMDBStore
    @EnvironmentObject private var addons: AddonStore
    @Environment(WatchlistManager.self) private var watchlist
    @Environment(\.scenePhase) private var phase
    @StateObject private var model = RecommendationsModel()
    @State private var hints = DubbingHints()
    /// Tituly uložené odtiaľto; inak by plagát pod prstom zmizol.
    @State private var savedHere = Set<String>()
    @State private var wantsSeries = false
    @State private var attempt = 0
    @State private var opened: MetaItem?
    @State private var asked: RecommendationSeed?
    @State private var resolving = false
    @State private var notFound = false

    private struct RefreshKey: Equatable {
        let titles: [String], credential: String, active: Bool, attempt: Int
    }

    private struct HintsKey: Equatable {
        let addons: [String], active: Bool
    }

    private func recent(movies: Bool) -> [RecommendationSeed] {
        Recommendations.recent(Array(library.progress.values), movies: movies, hidden: library.hiddenSeeds)
    }

    var body: some View {
        let films = recent(movies: true), series = recent(movies: false)
        let showsSeries = films.isEmpty || wantsSeries && !series.isEmpty
        let seeds = showsSeries ? series : films
        let key = RefreshKey(titles: seeds.map(\.id).sorted(), credential: tmdb.credential, active: phase == .active, attempt: attempt)

        NavigationStack {
            page(seeds, showsSeries: showsSeries, both: !films.isEmpty && !series.isEmpty)
                // Patrí na stránku, nie na celú záložku: počas pozerania filmu sa nič zisťovať nemá.
                .task(id: HintsKey(addons: addons.addons.map(\.id), active: phase == .active)) {
                    if phase == .active { await hints.run(addons: addons.addons) }
                }
                #if os(tvOS)
                .navigationTitle("")
                #else
                .navigationTitle("Pretože ste pozerali")
                #endif
                .navigationDestination(item: $opened) { DetailView(item: $0) }
                .overlay {
                    if resolving { ProgressView().scaleEffect(1.5) }
                }
                .alert("Titul sa nepodarilo prepojiť (chýba IMDb ID).", isPresented: $notFound) {
                    Button("OK", role: .cancel) {}
                }
        }
        .alert(asked?.name ?? "",
               isPresented: Binding(get: { asked != nil }, set: { if !$0 { asked = nil } }),
               presenting: asked) { s in
            #if os(tvOS)
            Button("Otvoriť detail") { opened = s.meta }
            #endif
            Button(s.unfinished ? "Odstrániť" : "Odstrániť z návrhov", role: .destructive) { remove(s) }
            Button("Zrušiť", role: .cancel) {}
        } message: { s in
            Text(s.unfinished
                 ? "Odstránením zmizne z návrhov aj z „Pokračovať v pozeraní“. Miesto, kde sa pozeranie skončilo, si appka pamätá."
                 : "Po odstránení sa podľa tohto titulu už nič nenavrhne. V histórii ostane.")
        }
        .task(id: key) {
            guard phase == .active else { return }
            await model.refresh(seeds, credential: tmdb.credential)
        }
    }

    private func page(_ seeds: [RecommendationSeed], showsSeries: Bool, both: Bool) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Metrics.spacing) {
                #if os(tvOS)
                Text("Pretože ste pozerali").font(.title2.bold()).padding(.horizontal, Metrics.edge)
                #endif
                if both {
                    ChipRow {
                        Chip("Filmy", selected: !showsSeries) { wantsSeries = false }
                        Chip("Seriály", selected: showsSeries) { wantsSeries = true }
                    }
                }
                if !tmdb.hasCredential {
                    message("Na návrhy treba TMDB kľúč.", "Zadaj ho v Nastaveniach, v sekcii TMDB.")
                } else if seeds.isEmpty {
                    message("Zatiaľ tu nič nie je.", "Pusti si film a nájdeš tu podobné.")
                } else {
                    ForEach(sections(seeds)) { section($0) }
                }
                if !library.hiddenSeeds.isEmpty {
                    Button("Vrátiť odstránené (\(library.hiddenSeeds.count))") { withAnimation { library.restoreSeeds() } }
                        .padding(Metrics.edge)
                }
            }
        }
    }

    private func sections(_ seeds: [RecommendationSeed]) -> [Suggestions] {
        let known = KnownTitles(ids: library.knownTitles, progress: Array(library.progress.values), watchlist: library.watchlist)
        return Recommendations.sections(seeds, known: known, keeps: {
            savedHere.contains($0.id) && !watchlist.marks(for: PosterTitle($0)).isWatched
        }) { model.titles($0) }
    }

    // MARK: Jeden film a návrhy pod ním

    private func section(_ s: Suggestions) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(s.seed)
            if let titles = s.titles, !titles.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                        ForEach(titles) { t in
                            SuggestionCard(title: t, hints: hints, onSave: { savedHere.insert(t.id) }) { open(t) }
                        }
                    }
                    .padding(.horizontal, Metrics.edge)
                    .padding(.vertical, Metrics.spacing)
                }
            } else if s.titles != nil {
                Text("K tomuto titulu zatiaľ nie je čo navrhnúť.")
                    .font(.callout).foregroundStyle(.secondary)
                    .padding(.horizontal, Metrics.edge)
                    .padding(.vertical, Metrics.spacing)
            } else if model.failed.contains(s.id) {
                Button("Návrhy sa nepodarilo načítať. Skúsiť znova") { attempt += 1 }
                    .padding(.horizontal, Metrics.edge)
                    .padding(.vertical, Metrics.spacing)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .frame(height: Metrics.posterH)
            }
        }
    }

    /// Na iPhone klik otvorí detail a krížik film odstráni. Na Apple TV klik ponúkne oboje.
    private func header(_ s: RecommendationSeed) -> some View {
        HStack(spacing: 4) {
            Button {
                #if os(tvOS)
                asked = s
                #else
                opened = s.meta
                #endif
            } label: {
                TitleRow(title: s.name, caption: s.caption, poster: s.poster)
            }
            .buttonStyle(FocusRingButtonStyle())
            #if !os(tvOS)
            RemoveButton(label: "Odstrániť \(s.name) z návrhov") { asked = s }
            #endif
        }
        #if os(tvOS)
        .frame(width: 700)
        #endif
        .padding(.horizontal, Metrics.edge)
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 12) {
            Text(title).font(.headline)
            Text(detail).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: Akcie

    private func remove(_ s: RecommendationSeed) {
        withAnimation {
            if s.unfinished { library.dismissFromContinue(metaId: s.id) } else { library.hideSeed(s.meta) }
        }
    }

    private func open(_ t: RecommendedTitle) {
        if let id = t.imdbID {
            var item = MetaItem(id: id, type: t.isMovie ? "movie" : "series", name: t.title, poster: t.poster)
            item.releaseInfo = t.year.map(String.init)
            opened = item
            return
        }
        guard !resolving else { return }
        resolving = true
        Task {
            let meta = await TMDBClient.resolve(id: t.tmdbID, isMovie: t.isMovie, name: t.title, poster: t.poster, year: t.year,
                                                credential: tmdb.credential)
            resolving = false
            if let meta { opened = meta } else { notFound = true }
        }
    }
}

/// Jeden návrh. Dabing si číta sám, aby sa pri každom zistenom neprekresľovala celá stránka.
private struct SuggestionCard: View {
    let title: RecommendedTitle
    let hints: DubbingHints
    let onSave: () -> Void
    let onOpen: () -> Void

    var body: some View {
        TitleCard(title: PosterTitle(title), caption: title.caption(dubbing: hints.caption(title.imdbID)), onSave: onSave, onOpen: onOpen)
            .onAppear { hints.show(title) }
            .onDisappear { hints.hide(title) }
    }
}
