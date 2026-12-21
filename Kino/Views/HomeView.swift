import SwiftUI

struct HomeView: View {
    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var library: LibraryStore
    @State private var rows: [CatalogRow] = []
    @State private var loading = true

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    let resume = library.continueWatching
                    if !resume.isEmpty {
                        PosterRow(title: "Pokračovať v pozeraní",
                                  items: resume.map { MetaItem(id: $0.metaId, type: $0.type, name: $0.name, poster: $0.poster) })
                    }
                    ForEach(rows) { row in
                        PosterRow(title: row.title, items: row.items)
                    }
                    if loading && rows.isEmpty {
                        ProgressView("Načítavam…").frame(maxWidth: .infinity).padding(.top, 100)
                    } else if rows.isEmpty {
                        Text("Žiadne katalógy. Pridaj addon v záložke Addony.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity).padding(.top, 100)
                    }
                }
            }
            .navigationDestination(for: MetaItem.self) { DetailView(item: $0) }
            .task(id: addons.addons.map(\.id)) {
                loading = true
                rows = await addons.homeRows()
                loading = false
            }
        }
    }
}

struct SearchView: View {
    @EnvironmentObject var addons: AddonStore
    @State private var query = ""
    @State private var rows: [CatalogRow] = []
    @State private var searching = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach(rows) { row in
                        PosterRow(title: row.title, items: row.items)
                    }
                    if searching {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                    } else if rows.isEmpty && !query.isEmpty {
                        Text("Nič sa nenašlo").foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity).padding(.top, 60)
                    }
                }
            }
            .searchable(text: $query, prompt: "Filmy a seriály")
            .navigationDestination(for: MetaItem.self) { DetailView(item: $0) }
            .task(id: query) {
                let q = query.trimmingCharacters(in: .whitespaces)
                guard q.count >= 2 else { rows = []; return }
                try? await Task.sleep(nanoseconds: 400_000_000)
                if Task.isCancelled { return }
                searching = true
                let result = await addons.search(q)
                if Task.isCancelled { return }
                rows = result
                searching = false
            }
        }
    }
}

struct LibraryView: View {
    @EnvironmentObject var library: LibraryStore

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    let resume = library.continueWatching
                    if !resume.isEmpty {
                        PosterRow(title: "Pokračovať v pozeraní",
                                  items: resume.map { MetaItem(id: $0.metaId, type: $0.type, name: $0.name, poster: $0.poster) })
                    }
                    if library.watchlist.isEmpty {
                        Text("Zoznam je prázdny. Pridaj filmy a seriály z detailu.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity).padding(.top, 100)
                    } else {
                        PosterRow(title: "Môj zoznam", items: library.watchlist)
                    }
                }
            }
            .navigationDestination(for: MetaItem.self) { DetailView(item: $0) }
        }
    }
}
