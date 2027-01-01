import SwiftUI

/// Všetky filmy na jednu tému alebo slovenské a české filmy, dajú sa zoradiť.
struct TopicView: View {
    @StateObject private var model: DiscoverModel
    private let topic: FilmTopic

    @EnvironmentObject private var tmdb: TMDBStore
    @EnvironmentObject private var addons: AddonStore
    @Environment(WatchlistManager.self) private var watchlist
    @State private var opened: MetaItem?
    @State private var resolving = false
    @State private var notFound = false

    /// - Parameter model: slovenské a české filmy majú spoločný zoznam s Domovom
    init(_ topic: FilmTopic, model: @autoclosure @escaping () -> DiscoverModel) {
        self.topic = topic
        _model = StateObject(wrappedValue: model())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                #if os(tvOS)
                Text(topic.title).font(.title2.bold()).padding(.horizontal, Metrics.edge)
                Text(topic.text).font(.headline).foregroundStyle(.secondary).padding(.horizontal, Metrics.edge).padding(.bottom, Metrics.rowSpacing)
                #endif
                sorts
                PosterGrid {
                    ForEach(model.results) { t in
                        TitleCard(title: PosterTitle(t, isMovie: true), caption: t.year.map(String.init)) { open(t) }
                            .onAppear { model.loadMoreIfNeeded(current: t) }
                    }
                }
                state.frame(maxWidth: .infinity).padding(Metrics.edge)
            }
        }
        #if !os(tvOS)
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .overlay {
            if resolving { ProgressView().scaleEffect(1.5) }
        }
        .alert("Titul sa nepodarilo prepojiť (chýba IMDb ID).", isPresented: $notFound) {
            Button("OK", role: .cancel) {}
        }
        .navigationDestination(item: $opened) { DetailView(item: $0) }
        .onAppear { model.start(tmdb) }
        .hidesWatched(in: model)
    }

    private var sorts: some View {
        ChipRow(edge: Metrics.edge) {
            ForEach(DiscoverModel.Sort.allCases) { s in
                Chip(s.label, selected: model.sort == s) { Task { await model.setSort(s) } }
            }
            if topic.languages.count > 1 {
                Chip("Najprv slovenské", selected: model.languageOrder) { Task { await model.setLanguageOrder(!model.languageOrder) } }
            }
        }
    }

    @ViewBuilder private var state: some View {
        if !tmdb.hasCredential {
            Text("Na tento zoznam treba TMDB kľúč. Zadáva sa v Nastaveniach.").foregroundStyle(.secondary)
        } else if let error = model.error {
            VStack(spacing: 14) {
                Text(error).multilineTextAlignment(.center)
                Chip("Skúsiť znova", selected: true) { Task { await model.retry() } }
            }
        } else if model.loading || !model.isLoaded {
            ProgressView()
        } else if model.results.isEmpty {
            Text("Nič sa nenašlo.").foregroundStyle(.secondary)
        }
    }

    private func open(_ t: TMDBItem) {
        guard !resolving else { return }
        resolving = true
        Task {
            let meta = await TMDBClient.resolve(t, isMovie: true, credential: tmdb.credential)
            resolving = false
            if let meta { opened = meta } else { notFound = true }
        }
    }
}

extension DiscoverModel {
    /// Prvé načítanie zoznamu na tému. Po návrate z detailu sa nesmie načítať odznova, stratilo by sa miesto v ňom.
    func start(_ tmdb: TMDBStore) {
        guard tmdb.hasCredential, credential != tmdb.credential || !isLoaded else { return }
        credential = tmdb.credential
        region = tmdb.region
        // Samostatne, aby načítanie odchodom z obrazovky neskončilo.
        Task { await reload() }
    }
}

/// Pozreté filmy v zoznamoch z TMDB, podľa nastavenia Domova.
private struct WatchedFilter: ViewModifier {
    let model: DiscoverModel
    @EnvironmentObject private var addons: AddonStore
    @Environment(WatchlistManager.self) private var watchlist

    private struct Key: Equatable {
        let shows: Bool, index: TitleIndex, known: Int
    }

    func body(content: Content) -> some View {
        content.onChange(of: Key(shows: addons.layout.showsWatched, index: watchlist.index, known: watchlist.revision), initial: true) { _, key in
            let marks = watchlist
            model.setHidden(key.shows ? nil : { marks.marks(for: PosterTitle($0, isMovie: true)).isWatched })
        }
    }
}

extension View {
    func hidesWatched(in model: DiscoverModel) -> some View { modifier(WatchedFilter(model: model)) }
}

#if os(iOS)
/// Témy ako dlaždice s obrázkom.
struct TopicsView: View {
    @State private var opened: FilmTopic?

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                ForEach(FilmTopic.all) { t in
                    Button { opened = t } label: { ThemeTile(cover: t.card, title: t.title, caption: nil) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Metrics.edge)
            .padding(.vertical, 10)
        }
        .navigationTitle("Filmy podľa témy")
        .navigationDestination(item: $opened) { t in TopicView(t, model: DiscoverModel(topic: t)) }
    }
}
#endif
