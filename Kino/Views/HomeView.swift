import SwiftUI

/// Titul, ktorého detail sa má otvoriť, a pri seriáli aj časť.
struct DetailRequest: Hashable {
    let item: MetaItem
    var season: Int? = nil
    var episode: Int? = nil
    /// Hneď sa aj prehrá.
    var plays = false

    var part: (season: Int, episode: Int)? {
        guard let season, let episode else { return nil }
        return (season, episode)
    }
}

/// Domov: rozpozerané tituly, novinky, objavovanie podľa platforiem a žánrov a katalógy z addonov.
/// Rozloženie má telka aj iPhone vlastné, čo sa kde otvorí a načíta, je spoločné.
struct HomeView: View {
    @EnvironmentObject private var model: DiscoverModel
    @EnvironmentObject private var tmdb: TMDBStore
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var episodes: NewEpisodesModel
    @EnvironmentObject private var dubbing: DubbingWatch
    @State private var opened: DetailRequest?
    @State private var resume: PlaybackTarget?
    @State private var openedCatalog: CatalogRow?
    @State private var resolving = false
    @State private var notFound = false

    var body: some View {
        NavigationStack {
            screen
                .overlay {
                    if resolving { ProgressView().scaleEffect(1.5) }
                }
                .alert("Titul sa nepodarilo prepojiť (chýba IMDb ID).", isPresented: $notFound) {
                    Button("OK", role: .cancel) {}
                }
                .navigationDestination(item: $opened) { DetailView(item: $0.item, part: $0.part, playsAtOnce: $0.plays) }
                .navigationDestination(item: $resume) { StreamsView(target: $0, autoplay: true) }
                .navigationDestination(item: $openedCatalog) { CatalogListView(row: $0) }
                .task(id: tmdb.credential) { load() }
                .refreshesDubbing()
                .refreshesEpisodes()
        }
    }

    @ViewBuilder private var screen: some View {
        let actions = HomeActions(play: { open($0, plays: true) }, open: { open($0, plays: false) }, remove: remove, openCatalog: { openedCatalog = $0 })
        #if os(tvOS)
        TVHome(content: content, actions: actions)
            .reportsCover(opened != nil || resume != nil || openedCatalog != nil)
        #else
        PhoneHome(content: content, actions: actions)
            // Nadpis nevidno, je len pri tlačidle späť na ďalšej obrazovke.
            .navigationTitle("Domov")
            .toolbar(.hidden, for: .navigationBar)
        #endif
    }

    private var content: HomeContent {
        let resume = library.continueWatching
        return HomeContent(
            resume: resume,
            episodes: NewEpisodes.items(from: episodes.news, watched: library.watchedIDs.union(episodes.hidden),
                                        offered: Set(resume.map(\.target.videoId))),
            dubbed: Dubbing.news(library.watchlist, records: dubbing.records, watched: library.watchedIDs))
    }

    /// Po návrate z detailu sa nesmie načítať odznova, stratilo by sa miesto v zozname.
    private func load() {
        guard tmdb.hasCredential else { return }
        let isNew = model.credential != tmdb.credential
        model.credential = tmdb.credential
        model.region = tmdb.region
        // Samostatne, aby načítanie odchodom z obrazovky neskončilo.
        #if os(tvOS)
        if isNew || (model.results.isEmpty && !model.loading) { Task { await model.reload() } }
        #else
        model.fillsHome = false
        if isNew || model.popular.isEmpty { Task { await model.loadPopular() } }
        #endif
    }

    // MARK: Akcie

    private func open(_ item: StageItem, plays: Bool) {
        switch item {
        case .resume(let r):
            if plays { resume = r.target } else { opened = DetailRequest(item: r.meta) }
        case .episode(let e):
            opened = DetailRequest(item: e.meta, season: e.season, episode: e.episode, plays: plays)
        case .dubbed(let f):
            opened = DetailRequest(item: f.meta, plays: plays)
        case .addon(let m):
            opened = DetailRequest(item: m, plays: plays)
        case .film(let t, let isMovie):
            guard !resolving else { return }
            resolving = true
            Task {
                let meta = await TMDBClient.resolve(t, isMovie: isMovie, credential: tmdb.credential)
                resolving = false
                if let meta { opened = DetailRequest(item: meta, plays: plays) } else { notFound = true }
            }
        }
    }

    private func remove(_ item: StageItem) {
        withAnimation {
            switch item {
            case .resume(let r): library.dismissFromContinue(metaId: r.target.metaId)
            case .episode(let e): episodes.hide(e)
            case .dubbed(let f): dubbing.hide(f.id)
            case .film, .addon: break
            }
        }
    }
}
