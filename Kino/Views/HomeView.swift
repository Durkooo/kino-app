import SwiftUI

/// Domov: rozpozerané tituly, objavovanie (TMDB) a katalógy z addonov na jednom mieste.
struct HomeView: View {
    private enum Mode { case discover, catalogs }

    @EnvironmentObject var tmdb: TMDBStore
    @EnvironmentObject var addons: AddonStore
    @State private var mode: Mode = .discover
    @State private var rows: [CatalogRow] = []
    @State private var loadingRows = false
    /// Pre čo je obsah už načítaný: po návrate z detailu sa nesmie načítať odznova (stratila by sa pozícia).
    @State private var loadedCredential: String?
    @State private var loadedAddons: [String]?
    @State private var resume: PlaybackTarget?
    @StateObject private var model = DiscoverModel()
    @State private var openedNew: NewEpisodeItem?
    @State private var opened: MetaItem?
    @State private var resolving = false
    @State private var notFound = false

    var body: some View {
        NavigationStack {
            content
            #if os(tvOS)
            .navigationTitle("")
            #else
            .navigationTitle("Domov")
            #endif
            .navigationDestination(item: $opened) { DetailView(item: $0) }
            .navigationDestination(item: $openedNew) { DetailView(item: $0.meta, initialSeason: $0.season) }
            .navigationDestination(item: $resume) { StreamsView(target: $0, autoplay: true) }
            .navigationDestination(for: MetaItem.self) { DetailView(item: $0) }
            .task(id: tmdb.credential) {
                guard tmdb.hasCredential, loadedCredential != tmdb.credential || model.results.isEmpty else { return }
                loadedCredential = tmdb.credential
                model.credential = tmdb.credential
                model.region = tmdb.region
                await model.loadFilters()
                await model.reload()
            }
            .task(id: addons.addons.map(\.id)) {
                let ids = addons.addons.map(\.id)
                guard loadedAddons != ids || rows.isEmpty else { return }
                loadedAddons = ids
                loadingRows = true
                rows = await addons.homeRows()
                loadingRows = false
            }
            .refreshesDubbing()
        }
    }

    // MARK: Obsah

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    ResumeRow(onPlay: { resume = $0.target }, onDetail: { opened = $0.meta })
                    NewEpisodesRow { openedNew = $0 }
                    DubbedRow { opened = $0 }
                    RecommendationsRow { open($0) }
                }

                chipRow {
                    chip("Filmy", selected: mode == .discover && model.isMovie) {
                        mode = .discover
                        Task { await model.setType(true) }
                    }
                    chip("Seriály", selected: mode == .discover && !model.isMovie) {
                        mode = .discover
                        Task { await model.setType(false) }
                    }
                    chip("Katalógy addonov", selected: mode == .catalogs) { mode = .catalogs }
                }

                if mode == .catalogs {
                    catalogs
                } else if tmdb.hasCredential {
                    discover
                } else {
                    VStack(spacing: 12) {
                        Text("Na objavovanie treba TMDB kľúč.").font(.headline)
                        Text("Zadaj ho v Nastaveniach, v sekcii TMDB.")
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
                }
            }
        }
        .overlay {
            if resolving { ProgressView().scaleEffect(1.5) }
        }
        .alert("Titul sa nepodarilo prepojiť (chýba IMDb ID).", isPresented: $notFound) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder private var catalogs: some View {
        ForEach(rows) { row in
            PosterRow(title: row.title, items: row.items)
        }
        if rows.isEmpty {
            if loadingRows {
                ProgressView("Načítavam…").frame(maxWidth: .infinity).padding(.top, 60)
            } else {
                Text("Žiadne katalógy. Pridaj addon v Nastaveniach.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
    }

    @ViewBuilder private var discover: some View {
        platformTiles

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

        if let crumb = breadcrumb {
            Text(crumb)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Metrics.edge)
        }

        chipRow {
            chip("SK › CZ › EN", selected: model.languageOrder) {
                Task { await model.setLanguageOrder(!model.languageOrder) }
            }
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

    // MARK: Platformy

    private var platformColumns: [GridItem] {
        #if os(tvOS)
        Array(repeating: GridItem(.flexible(), spacing: 20), count: 6)
        #else
        Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
        #endif
    }

    private var platformFont: Font {
        #if os(tvOS)
        .callout.weight(.semibold)
        #else
        .headline
        #endif
    }

    private var platformTileHeight: CGFloat {
        #if os(tvOS)
        110
        #else
        60
        #endif
    }

    private func tint(for id: Int) -> Color {
        switch id {
        case 8: return Color(red: 0.55, green: 0.08, blue: 0.10)
        case 337: return Color(red: 0.10, green: 0.22, blue: 0.55)
        case 1899: return Color(red: 0.32, green: 0.14, blue: 0.58)
        case 119: return Color(red: 0.04, green: 0.36, blue: 0.52)
        case 350: return Color(red: 0.30, green: 0.30, blue: 0.34)
        default: return Color(red: 0.20, green: 0.20, blue: 0.62)
        }
    }

    private var platformTiles: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PLATFORMY")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Metrics.edge)
            LazyVGrid(columns: platformColumns, spacing: 10) {
                ForEach(DiscoverModel.platforms) { p in
                    let selected = model.provider == p.id
                    Button {
                        Task { await model.setProvider(selected ? nil : p.id) }
                    } label: {
                        Text(p.name)
                            .font(platformFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: platformTileHeight)
                            .background(
                                LinearGradient(colors: [tint(for: p.id), Color.black.opacity(0.85)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .strokeBorder(selected ? Color.blue : Color.white.opacity(0.15),
                                                  lineWidth: selected ? 3 : 1))
                    }
                    .buttonStyle(FocusRingButtonStyle())
                }
            }
            .padding(.horizontal, Metrics.edge)
        }
    }

    private var breadcrumb: String? {
        var parts: [String] = []
        if let id = model.provider,
           let p = DiscoverModel.platforms.first(where: { $0.id == id }) { parts.append(p.name) }
        let names = model.genres.filter { model.selectedGenres.contains($0.id) }.map(\.name)
        if !names.isEmpty { parts.append(names.joined(separator: ", ")) }
        return parts.isEmpty ? nil : parts.joined(separator: " › ")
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
            Text(selected ? "✓ \(title)" : title)
                .lineLimit(1)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(selected ? Color.blue : Color.gray.opacity(0.35), in: Capsule())
        }
        .buttonStyle(FocusRingButtonStyle(cornerRadius: 40))
    }

    private func open(_ item: TMDBItem) {
        open { await model.resolve(item) }
    }

    private func open(_ t: RecommendedTitle) {
        if let id = t.imdbID {
            opened = MetaItem(id: id, type: t.isMovie ? "movie" : "series", name: t.title, poster: t.poster)
            return
        }
        open {
            await TMDBClient.resolve(id: t.tmdbID, isMovie: t.isMovie, name: t.title, poster: t.poster,
                                     credential: tmdb.credential)
        }
    }

    private func open(_ resolve: @escaping @MainActor () async -> MetaItem?) {
        guard !resolving else { return }
        resolving = true
        Task {
            let meta = await resolve()
            resolving = false
            if let meta { opened = meta } else { notFound = true }
        }
    }
}
