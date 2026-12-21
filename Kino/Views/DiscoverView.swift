import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject var tmdb: TMDBStore
    @StateObject private var model = DiscoverModel()
    @State private var opened: MetaItem?
    @State private var resolving = false
    @State private var notFound = false

    var body: some View {
        NavigationStack {
            Group {
                if tmdb.hasCredential {
                    content
                } else {
                    VStack(spacing: 12) {
                        Text("Na objavovanie treba TMDB kľúč.").font(.headline)
                        Text("Zadaj ho v záložke Addony, v sekcii TMDB.")
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                }
            }
            .navigationDestination(item: $opened) { DetailView(item: $0) }
            .task(id: tmdb.credential) {
                guard tmdb.hasCredential else { return }
                model.credential = tmdb.credential
                model.region = tmdb.region
                await model.loadFilters()
                await model.reload()
            }
        }
    }

    // MARK: Obsah

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                chipRow {
                    chip("Filmy", selected: model.isMovie) { Task { await model.setType(true) } }
                    chip("Seriály", selected: !model.isMovie) { Task { await model.setType(false) } }
                }

                if !model.providers.isEmpty {
                    chipRow {
                        chip("Všetky platformy", selected: model.provider == nil) {
                            Task { await model.setProvider(nil) }
                        }
                        ForEach(model.providers) { p in
                            chip(p.providerName, selected: model.provider == p.providerId) {
                                Task { await model.setProvider(p.providerId) }
                            }
                        }
                    }
                }

                if !model.genres.isEmpty {
                    chipRow {
                        chip("Všetky žánre", selected: model.selectedGenres.isEmpty) {
                            Task { await model.clearGenres() }
                        }
                        ForEach(model.genres) { g in
                            chip(g.name, selected: model.selectedGenres.contains(g.id)) {
                                Task { await model.toggleGenre(g.id) }
                            }
                        }
                    }
                }

                chipRow {
                    ForEach(DiscoverModel.Sort.allCases) { s in
                        chip(s.label, selected: model.sort == s) { Task { await model.setSort(s) } }
                    }
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.posterW), spacing: Metrics.spacing)],
                          alignment: .leading, spacing: Metrics.spacing) {
                    ForEach(model.results) { item in
                        Button { open(item) } label: {
                            PosterView(title: item.displayName, url: item.posterURL)
                        }
                        .posterButtonStyle()
                        .onAppear { model.loadMoreIfNeeded(current: item) }
                    }
                }
                .padding(.horizontal, Metrics.edge)
                .padding(.vertical, Metrics.spacing)

                if model.loading {
                    ProgressView().frame(maxWidth: .infinity)
                }
                if let e = model.error {
                    Text(e).font(.caption).foregroundStyle(.red).padding(.horizontal, Metrics.edge)
                } else if !model.loading && model.results.isEmpty {
                    Text("Nič sa nenašlo. Skús zmeniť filtre.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }

                Text("Údaje poskytuje TMDB. Táto appka používa TMDB API, ale nie je ním podporovaná ani certifikovaná.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Metrics.edge)
                    .padding(.top, 20)
            }
        }
        .overlay {
            if resolving { ProgressView().scaleEffect(1.5) }
        }
        .alert("Titul sa nepodarilo prepojiť (chýba IMDb ID).", isPresented: $notFound) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: Pomocné

    private func chipRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) { content() }
                .padding(.horizontal, Metrics.edge)
                .padding(.vertical, 6)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(selected ? "✓ \(title)" : title).lineLimit(1)
        }
        .buttonStyle(.bordered)
        .tint(selected ? .blue : .gray)
    }

    private func open(_ item: TMDBItem) {
        guard !resolving else { return }
        resolving = true
        Task {
            let meta = await model.resolve(item)
            resolving = false
            if let meta { opened = meta } else { notFound = true }
        }
    }
}
