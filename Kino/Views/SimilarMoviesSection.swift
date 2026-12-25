import SwiftUI

/// Horizontálny zoznam podobných filmov s tlačidlom záložky na každej kartičke.
struct SimilarMoviesSection: View {
    let imdbID: String
    var title = "Podobné filmy"
    let onSelect: (MetaItem) -> Void

    @EnvironmentObject private var tmdb: TMDBStore
    @EnvironmentObject private var addons: AddonStore
    @Environment(WatchlistManager.self) private var watchlist
    @State private var model = SimilarMoviesModel()
    @State private var resolving = false

    var body: some View {
        // Vždy skutočný kontajner: `.task` na prázdnom pohľade (EmptyView) by sa nikdy nespustilo.
        VStack(alignment: .leading, spacing: 8) {
            if !model.seriesParts.isEmpty || !model.movies.isEmpty {
                if !model.seriesParts.isEmpty {
                    row(model.seriesTitle.map { "Ďalšie diely · \($0)" } ?? "Ďalšie diely", model.seriesParts)
                }
                if !model.movies.isEmpty {
                    row(title, model.movies.map(\.item))
                }
            } else if let msg = model.message, !model.loading {
                Text(msg).font(.caption).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Hľadám podobné filmy…").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: imdbID + tmdb.credential) {
            await model.load(imdbID: imdbID, credential: tmdb.credential)
        }
    }

    private func row(_ heading: String, _ items: [TMDBItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(heading).font(.title3.bold())
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                    ForEach(items) { card($0) }
                }
                .padding(.vertical, Metrics.spacing)
            }
        }
    }

    private func card(_ item: TMDBItem) -> some View {
        let title = PosterTitle(item, isMovie: true)
        let saved = watchlist.marks(for: title).isSaved
        return ZStack(alignment: .topTrailing) {
            // `Button` (nie onTapGesture), aby fungoval focus engine na tvOS.
            TitleCard(title: title, showsSaved: false) { open(item) }

            Button {
                Task { await watchlist.set(title, saved: !saved, credential: tmdb.credential, addons: addons) }
            } label: {
                Image(systemName: saved ? "bookmark.fill" : "bookmark")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(saved ? Color.yellow : .white)
                    .padding(10)
                    .background(.black.opacity(0.65), in: Circle())
            }
            .buttonStyle(FocusRingButtonStyle(cornerRadius: 30))
            .padding(8)
            .accessibilityLabel(saved ? "Odstrániť zo zoznamu" : "Uložiť na neskôr")
        }
    }

    private func open(_ item: TMDBItem) {
        guard !resolving else { return }
        resolving = true
        Task {
            if let meta = await TMDBClient.resolveMovie(item, credential: tmdb.credential) { onSelect(meta) }
            resolving = false
        }
    }
}

/// Obrazovka po dopozeraní filmu.
struct PostWatchSheet: View {
    let target: PlaybackTarget
    let onSelect: (MetaItem) -> Void
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("🎉 Dopozerané!").font(.largeTitle.bold())
                    Text("Gratulujeme, „\(target.title)“ máš za sebou. Čo takto ďalej?")
                        .font(.headline).foregroundStyle(.secondary)
                }
                SimilarMoviesSection(imdbID: target.metaId, title: "Podobné filmy", onSelect: onSelect)
                Button("Zavrieť", action: onClose)
            }
            .padding(Metrics.edge)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
