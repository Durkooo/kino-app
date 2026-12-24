import SwiftUI

struct RecommendationsRow: View {
    let onOpen: (RecommendedTitle) -> Void
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var tmdb: TMDBStore
    @Environment(\.scenePhase) private var phase
    @StateObject private var model = RecommendationsModel()

    private struct RefreshKey: Equatable {
        let seeds: [RecommendationSeed], credential: String, active: Bool
    }

    var body: some View {
        let progress = Array(library.progress.values)
        let seeds = Recommendations.seeds(from: progress)
        let titles = tmdb.hasCredential && !seeds.isEmpty
            ? Recommendations.visible(model.titles, seen: library.knownTitles, progress: progress, watchlist: library.watchlist) : []
        // VStack ostáva aj prázdny, inak by sa `.task` nespustilo.
        VStack(alignment: .leading, spacing: 0) {
            if !titles.isEmpty {
                Text(model.heading)
                    .font(.title3.bold())
                    .lineLimit(1)
                    .padding(.horizontal, Metrics.edge)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                        ForEach(titles) { t in
                            Button { onOpen(t) } label: {
                                PosterView(title: t.title, url: t.poster, caption: t.caption)
                            }
                            .posterButtonStyle()
                        }
                    }
                    .padding(.horizontal, Metrics.edge)
                    .padding(.vertical, Metrics.spacing)
                }
            }
        }
        .task(id: RefreshKey(seeds: seeds, credential: tmdb.credential, active: phase == .active)) {
            guard phase == .active else { return }
            await model.refresh(seeds: seeds, credential: tmdb.credential)
        }
    }
}
