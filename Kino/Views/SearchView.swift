import SwiftUI

struct SearchView: View {
    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var tmdb: TMDBStore
    @State private var query = ""
    @State private var hits: [SearchHit] = []
    @State private var searching = false
    @State private var opened: MetaItem?
    @State private var resolving = false
    @State private var notFound = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.posterW), spacing: Metrics.spacing)],
                          alignment: .leading, spacing: Metrics.spacing) {
                    ForEach(hits) { hit in
                        Button { open(hit) } label: {
                            PosterView(title: hit.title, url: hit.poster, caption: hit.caption)
                        }
                        .posterButtonStyle()
                    }
                }
                .padding(.horizontal, Metrics.edge)
                .padding(.vertical, Metrics.spacing)

                if searching && hits.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else if !searching && hits.isEmpty && !trimmed.isEmpty {
                    Text("Nič sa nenašlo").foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .searchable(text: $query, prompt: "Filmy a seriály, aj po slovensky")
            .overlay {
                if resolving { ProgressView().scaleEffect(1.5) }
            }
            .alert("Titul sa nepodarilo prepojiť (chýba IMDb ID).", isPresented: $notFound) {
                Button("OK", role: .cancel) {}
            }
            .navigationDestination(item: $opened) { DetailView(item: $0) }
            .task(id: query) { await search() }
        }
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    private func search() async {
        let q = trimmed
        guard q.count >= 2 else {
            hits = []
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
        if !first.isEmpty { hits = SearchMerger.merge(tmdb: first, rows: []) }
        let rows = await fromAddons
        if Task.isCancelled { return }
        hits = SearchMerger.merge(tmdb: first, rows: rows)
        searching = false
    }

    private func open(_ hit: SearchHit) {
        switch hit.origin {
        case .addon(let item):
            opened = item
        case .tmdb(let item):
            guard !resolving else { return }
            resolving = true
            Task {
                let meta = await TMDBClient.resolve(item, isMovie: hit.isMovie, credential: tmdb.credential)
                resolving = false
                if let meta { opened = meta } else { notFound = true }
            }
        }
    }
}
