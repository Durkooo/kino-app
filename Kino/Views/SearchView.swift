import SwiftUI

struct SearchView: View {
    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var tmdb: TMDBStore
    @State private var query = ""
    @State private var hits: [SearchHit] = []
    @State private var people: [Person] = []
    /// Mená patria nad filmy, keď sa hľadá skôr človek.
    @State private var peopleFirst = false
    @StateObject private var history = SearchHistory()
    @State private var searching = false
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
    }

    // MARK: Časti

    @ViewBuilder private var results: some View {
        if peopleFirst { peopleRow(people) }
        posters {
            ForEach(hits) { hit in
                Button { open(hit) } label: {
                    PosterView(title: hit.title, url: hit.poster, caption: hit.caption)
                }
                .posterButtonStyle()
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

    private func posters<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.posterW), spacing: Metrics.spacing)],
                  alignment: .leading, spacing: Metrics.spacing) { content() }
            .padding(.horizontal, Metrics.edge)
            .padding(.vertical, Metrics.spacing)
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
            posters {
                ForEach(history.recent.items.filter { $0.kind != .person }) { r in
                    Button { open(MetaItem(id: r.ref, type: r.kind.rawValue, name: r.name, poster: r.image), caption: r.caption) } label: {
                        PosterView(title: r.name, url: r.image, caption: r.caption)
                    }
                    .posterButtonStyle()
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
        if !first.titles.isEmpty { hits = SearchMerger.merge(tmdb: first.titles, rows: []) }
        let rows = await fromAddons
        if Task.isCancelled { return }
        hits = SearchMerger.merge(tmdb: first.titles, rows: rows)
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
