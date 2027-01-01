import SwiftUI

struct SearchView: View {
    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var tmdb: TMDBStore
    /// Patrí celej appke, aby na telke prežil prepnutie obrazovky.
    @Binding var query: String
    @State private var hits: [SearchHit] = []
    @State private var people: [Person] = []
    /// Mená patria nad filmy, keď sa hľadá skôr človek.
    @State private var peopleFirst = false
    @StateObject private var history = SearchHistory()
    @State private var searching = false
    /// Presný názov sa nenašiel, ukazujú sa podobné.
    @State private var isGuess = false
    @State private var opened: MetaItem?
    @State private var person: Person?
    @State private var resolving = false
    @State private var notFound = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if trimmed.count >= 2 {
                    results
                } else if !history.recent.items.isEmpty {
                    recents
                }
            }
            .searchable(text: $query, prompt: "Filmy, seriály a herci")
            .overlay {
                if resolving { ProgressView().scaleEffect(1.5) }
            }
            .alert("Titul sa nepodarilo prepojiť (chýba IMDb ID).", isPresented: $notFound) {
                Button("OK", role: .cancel) {}
            }
            .navigationDestination(item: $opened) { DetailView(item: $0) }
            .navigationDestination(item: $person) { PersonView(person: $0) }
            .task(id: query) { await search() }
        }
        .tvSearchPage(isCovered: opened != nil || person != nil)
    }

    // MARK: Časti

    @ViewBuilder private var results: some View {
        if peopleFirst { peopleRow(people) }
        if isGuess && !hits.isEmpty {
            Text("Presne taký názov sa nenašiel. Toto sú najpodobnejšie.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Metrics.edge)
                .padding(.top, Metrics.spacing)
        }
        PosterGrid {
            ForEach(hits) { hit in
                TitleCard(title: PosterTitle(hit), caption: hit.caption) { open(hit) }
            }
        }
        if !peopleFirst { peopleRow(people) }

        if hits.isEmpty && people.isEmpty {
            if searching {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
            } else {
                Text("Nič sa nenašlo").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
    }

    @ViewBuilder private func peopleRow(_ list: [Person]) -> some View {
        if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                    ForEach(list) { p in
                        Button { open(p) } label: { PersonCard(person: p) }
                            .buttonStyle(FocusRingButtonStyle())
                    }
                }
                .padding(.horizontal, Metrics.edge)
                .padding(.vertical, Metrics.spacing)
            }
        }
    }

    private var recents: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Naposledy hľadané")
                .font(.title3.bold())
                .padding(.horizontal, Metrics.edge)
                .padding(.top, Metrics.spacing)
            PosterGrid {
                ForEach(history.recent.items.filter { $0.kind != .person }) { r in
                    let item = MetaItem(id: r.ref, type: r.kind.rawValue, name: r.name, poster: r.image)
                    TitleCard(title: PosterTitle(item), caption: r.caption) { open(item, caption: r.caption) }
                }
            }
            peopleRow(history.recent.items.filter { $0.kind == .person }.compactMap { r in
                Int(r.ref).map { Person(id: $0, name: r.name, role: r.caption, photo: r.image) }
            })
            // Až na konci, aby si naň na telke nenarazil cestou k plagátom.
            Button { history.clear() } label: { Label("Vymazať naposledy hľadané", systemImage: "trash") }
                .padding(.horizontal, Metrics.edge)
                .padding(.vertical, Metrics.spacing)
        }
    }

    // MARK: Hľadanie

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    private func search() async {
        let q = trimmed
        guard q.count >= 2 else {
            hits = []
            people = []
            isGuess = false
            searching = false
            return
        }
        searching = true
        try? await Task.sleep(nanoseconds: 400_000_000)
        if Task.isCancelled { return }

        async let fromTMDB = TMDBClient.search(q, credential: tmdb.credential)
        async let fromAddons = addons.search(q)

        // TMDB býva rýchlejšie, preto ho ukážeme hneď a addony doplníme na koniec.
        let first = await fromTMDB
        if Task.isCancelled { return }
        people = first.people
        peopleFirst = first.peopleFirst
        // Meno človeka nie je preklep v názve filmu.
        let mayBeWrong = !first.peopleFirst && SearchRepair.isNeeded(q, found: first.titles)
        if !first.titles.isEmpty && !mayBeWrong {
            isGuess = false
            hits = SearchMerger.merge(tmdb: first.titles, rows: [])
        }
        let rows = await fromAddons
        if Task.isCancelled { return }
        var titles = first.titles
        if mayBeWrong, let similar = await SearchRepair.titles(q, found: titles, rows: rows, credential: tmdb.credential) { titles = similar }
        if Task.isCancelled { return }
        isGuess = mayBeWrong && titles.first.map { !Spelling.fits(q, SearchRepair.names($0)) } ?? false
        hits = SearchMerger.merge(tmdb: titles, rows: rows)
        searching = false
    }

    private func open(_ item: MetaItem, caption: String?) {
        history.add(item, caption: caption)
        opened = item
    }

    private func open(_ p: Person) {
        history.add(p)
        person = p
    }

    private func open(_ hit: SearchHit) {
        switch hit.origin {
        case .addon(let item):
            open(item, caption: hit.caption)
        case .tmdb(let item):
            guard !resolving else { return }
            resolving = true
            Task {
                let meta = await TMDBClient.resolve(item, isMovie: hit.isMovie, credential: tmdb.credential)
                resolving = false
                if let meta { open(meta, caption: hit.caption) } else { notFound = true }
            }
        }
    }
}
