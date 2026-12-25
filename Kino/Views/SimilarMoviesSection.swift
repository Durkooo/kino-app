import SwiftUI

/// Podobné filmy vedľa seba. Na telke sú to karty na šírku, na iPhone plagáty s tlačidlom záložky.
struct SimilarMoviesSection: View {
    let imdbID: String
    var title = "Podobné filmy"
    var edge = Metrics.edge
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
                Text(msg).font(.caption).foregroundStyle(.secondary).padding(.horizontal, edge)
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Hľadám podobné filmy…").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, edge)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: imdbID + tmdb.credential) {
            await model.load(imdbID: imdbID, credential: tmdb.credential)
        }
    }

    private func row(_ heading: String, _ items: [TMDBItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            #if os(tvOS)
            Text(heading).font(.system(size: 31.5, weight: .bold)).padding(.horizontal, edge)
            #else
            Text(heading).font(.system(size: 18, weight: .bold)).padding(.horizontal, edge)
            #endif
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 11) {
                    ForEach(items) { card($0) }
                }
                #if os(tvOS)
                .padding(.vertical, 24)
                #else
                .padding(.vertical, 12)
                #endif
            }
            .contentMargins(.horizontal, edge, for: .scrollContent)
            .scrollClipDisabled()
        }
    }

    #if os(tvOS)
    private func card(_ item: TMDBItem) -> some View {
        let title = StageTitle(item, isMovie: true)
        return TitleButton(title: title.title, action: { open(item) }) { WideCard(title: title, size: CGSize(width: 321, height: 180)) }
            .buttonStyle(TVCardStyle(scale: 1.1))
            // Zväčšená karta nesmie zakryť susednú.
            .padding(.trailing, 19)
    }
    #else
    private func card(_ item: TMDBItem) -> some View {
        let title = PosterTitle(item, isMovie: true)
        let marks = watchlist.marks(for: title)
        return ZStack(alignment: .topTrailing) {
            TitleButton(title: title, action: { open(item) }) {
                PosterFace(title: title, marks: PosterMarks(isWatched: marks.isWatched), showsRating: true)
                    .frame(width: 114, height: 171)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)

            Button {
                Task { await watchlist.set(title, saved: !marks.isSaved, credential: tmdb.credential, addons: addons) }
            } label: {
                Image(systemName: marks.isSaved ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(marks.isSaved ? Color.yellow : .white)
                    .frame(width: 34, height: 34)
                    .background(.black.opacity(0.6), in: Circle())
                    .padding(6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(marks.isSaved ? "Odstrániť zo zoznamu" : "Uložiť na neskôr")
        }
    }
    #endif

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
                .padding(.horizontal, Metrics.edge)
                SimilarMoviesSection(imdbID: target.metaId, title: "Podobné filmy", onSelect: onSelect)
                Button("Zavrieť", action: onClose).padding(.horizontal, Metrics.edge)
            }
            .padding(.vertical, Metrics.edge)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
