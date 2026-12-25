import SwiftUI

/// Domov: platformy, rozpozerané tituly, objavovanie (TMDB) a katalógy z addonov na jednom mieste.
struct HomeView: View {
    private enum Mode { case discover, catalogs }

    private struct CatalogsKey: Equatable {
        let addons: [String], shown: Bool
    }

    @EnvironmentObject var tmdb: TMDBStore
    @EnvironmentObject var addons: AddonStore
    @State private var mode: Mode = .discover
    @StateObject private var catalogRows = CatalogRowsModel()
    @State private var openedCatalog: CatalogRow?
    /// Pre čo je obsah už načítaný: po návrate z detailu sa nesmie načítať odznova (stratila by sa pozícia).
    @State private var loadedCredential: String?
    @State private var resume: PlaybackTarget?
    @StateObject private var model = DiscoverModel()
    @State private var openedNew: NewEpisodeItem?
    @State private var opened: MetaItem?
    @State private var resolving = false
    @State private var notFound = false
    #if !os(tvOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var body: some View {
        NavigationStack {
            content
            #if os(tvOS)
            .navigationTitle("")
            #else
            .navigationTitle("Domov")
            #endif
            .navigationDestination(item: $opened) { DetailView(item: $0) }
            .navigationDestination(item: $openedNew) { DetailView(item: $0.meta, part: ($0.season, $0.episode)) }
            .navigationDestination(item: $resume) { StreamsView(target: $0, autoplay: true) }
            .navigationDestination(item: $openedCatalog) { CatalogListView(row: $0) }
            .task(id: tmdb.credential) {
                guard tmdb.hasCredential, loadedCredential != tmdb.credential || model.results.isEmpty else { return }
                loadedCredential = tmdb.credential
                model.credential = tmdb.credential
                model.region = tmdb.region
                await model.loadFilters()
                await model.reload()
            }
            .task(id: CatalogsKey(addons: addons.addons.map(\.id), shown: mode == .catalogs)) {
                if mode == .catalogs { await catalogRows.load(addons.homeCatalogs) }
            }
            .refreshesDubbing()
            .refreshesEpisodes()
        }
    }

    // MARK: Obsah

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if tmdb.hasCredential { platformTiles }

                // Po výbere platformy sú hneď pod ňou jej tituly.
                if platform == nil {
                    VStack(alignment: .leading, spacing: 0) {
                        ResumeRow(onPlay: { resume = $0.target }, onDetail: { opened = $0.meta })
                        NewEpisodesRow { openedNew = $0 }
                        DubbedRow { opened = $0 }
                    }
                }

                ChipRow {
                    Chip("Filmy", selected: mode == .discover && model.isMovie) {
                        mode = .discover
                        Task { await model.setType(true) }
                    }
                    Chip("Seriály", selected: mode == .discover && !model.isMovie) {
                        mode = .discover
                        Task { await model.setType(false) }
                    }
                    if platform == nil {
                        Chip("Katalógy addonov", selected: mode == .catalogs) { mode = .catalogs }
                    }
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
        let sources = addons.homeCatalogs
        let rows = catalogRows.rows(sources)
        ForEach(rows) { row in
            CatalogRowView(row: row, onOpen: { opened = $0 }, onAll: { openedCatalog = row })
        }
        if catalogRows.isLoading(sources) {
            ProgressView(rows.isEmpty ? "Načítavam…" : "Načítavam ďalšie…").frame(maxWidth: .infinity).padding(.vertical, 60)
        } else if rows.isEmpty {
            Text(sources.isEmpty ? "Žiadne katalógy. Pridaj addon v Nastaveniach." : "Katalógy sa nepodarilo načítať. Skontroluj internet.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity).padding(.top, 60)
        }
    }

    @ViewBuilder private var discover: some View {
        if !model.genres.isEmpty {
            ChipRow {
                Chip("Všetky žánre", selected: model.selectedGenres.isEmpty) {
                    Task { await model.clearGenres() }
                }
                ForEach(model.genres) { g in
                    Chip(g.name, selected: model.selectedGenres.contains(g.id)) {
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

        ChipRow {
            Chip("SK › CZ › EN", selected: model.languageOrder) {
                Task { await model.setLanguageOrder(!model.languageOrder) }
            }
            ForEach(DiscoverModel.Sort.allCases) { s in
                Chip(s.label, selected: model.sort == s) { Task { await model.setSort(s) } }
            }
        }

        PosterGrid {
            ForEach(model.results) { item in
                TitleCard(title: PosterTitle(item, isMovie: model.isMovie)) { open(item) }
                    .onAppear { model.loadMoreIfNeeded(current: item) }
            }
        }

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

    /// Bez TMDB kľúča dlaždice nie sú, preto vtedy výber nesmie nič skryť.
    private var platform: Int? { tmdb.hasCredential ? model.provider : nil }

    /// Na telke a iPade sú všetky vedľa seba, na iPhone v dvoch radoch.
    private var platformColumns: [GridItem] {
        let all = DiscoverModel.platforms.count + 1
        #if os(tvOS)
        return Array(repeating: GridItem(.flexible(), spacing: 20), count: all)
        #else
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: sizeClass == .regular ? all : 4)
        #endif
    }

    private var platformFont: Font {
        #if os(tvOS)
        .callout.weight(.semibold)
        #else
        .subheadline.weight(.semibold)
        #endif
    }

    private var platformTileHeight: CGFloat {
        #if os(tvOS)
        110
        #else
        52
        #endif
    }

    private func tint(for id: Int?) -> Color {
        switch id {
        case nil: return Color(red: 0.06, green: 0.40, blue: 0.36)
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
                platformTile("Všetky", id: nil)
                ForEach(DiscoverModel.platforms) { platformTile($0.name, id: $0.id) }
            }
            .padding(.horizontal, Metrics.edge)
        }
    }

    private func platformTile(_ name: String, id: Int?) -> some View {
        let selected = mode == .discover && model.provider == id
        return Button {
            mode = .discover
            // Druhé ťuknutie na vybranú platformu ju zruší.
            Task { await model.setProvider(selected ? nil : id) }
        } label: {
            Text(name)
                .font(platformFont)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: platformTileHeight)
                .background(
                    LinearGradient(colors: [tint(for: id), Color.black.opacity(0.85)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(selected ? Color.blue : Color.white.opacity(0.15),
                                      lineWidth: selected ? 3 : 1))
        }
        .buttonStyle(FocusRingButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var breadcrumb: String? {
        var parts: [String] = []
        if let id = model.provider,
           let p = DiscoverModel.platforms.first(where: { $0.id == id }) { parts.append(p.name) }
        let names = model.genres.filter { model.selectedGenres.contains($0.id) }.map(\.name)
        if !names.isEmpty { parts.append(names.joined(separator: ", ")) }
        return parts.isEmpty ? nil : parts.joined(separator: " › ")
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
