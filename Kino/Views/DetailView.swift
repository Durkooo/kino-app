import SwiftUI

struct DetailView: View {
    let item: MetaItem
    /// Séria, na ktorej sa má seriál otvoriť (z riadka „Nové časti“).
    var initialSeason: Int? = nil
    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var tmdb: TMDBStore
    @State private var meta: MetaItem?
    /// Slovenský (alebo český) popis z TMDB.
    @State private var overview: String?
    @State private var season: Int?
    @State private var target: PlaybackTarget?
    @State private var similarOpened: MetaItem?
    @State private var person: Person?
    #if !os(tvOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    private var shown: MetaItem { meta ?? item }
    private var videos: [Video] { shown.videos ?? [] }
    private var releaseYear: Int? {
        shown.releaseInfo.flatMap { Int($0.prefix(4)) }
    }
    private var isSeries: Bool { shown.type == "series" && !videos.isEmpty }

    private var seasons: [Int] { Set(videos.compactMap(\.season)).sorted() }
    private var activeSeason: Int { season ?? initialSeason ?? resumeEpisode?.season ?? seasons.first(where: { $0 > 0 }) ?? seasons.first ?? 1 }
    private var episodes: [Video] {
        videos.filter { ($0.season ?? 1) == activeSeason }.sorted { $0.episodeNumber < $1.episodeNumber }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                header
                if isSeries { episodeSection }
                PeopleSection(imdbID: item.id) { person = $0 }
                if shown.type == "movie" {
                    SimilarMoviesSection(imdbID: item.id) { similarOpened = $0 }
                }
            }
            .padding(Metrics.edge)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Pozadie je vždy tmavé, preto text zostáva svetlý aj pri svetlom režime telefónu.
            .environment(\.colorScheme, .dark)
        }
        .background { backdrop }
        .navigationDestination(item: $target) { StreamsView(target: $0) }
        .navigationDestination(item: $similarOpened) { DetailView(item: $0) }
        .navigationDestination(item: $person) { PersonView(person: $0) }
        .task(id: item.id) {
            meta = await addons.meta(type: item.type, id: item.id)
        }
        .task(id: item.id + tmdb.credential) {
            overview = await TMDBClient.localizedOverview(imdbID: item.id, credential: tmdb.credential)
        }
    }

    // MARK: Časti

    /// Pozadie nesmie ovplyvniť rozloženie (obrázok vo `fill` móde je väčší než obrazovka),
    /// preto je veľkosť pevne daná GeometryReaderom a prebytok sa orezá.
    private var backdrop: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let bg = shown.background ?? shown.poster, let url = URL(string: bg) {
                    AsyncImage(url: url) { phase in
                        if case .success(let img) = phase {
                            img.resizable().aspectRatio(contentMode: .fill)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                }
                Rectangle().fill(.black.opacity(0.7))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        #if os(tvOS)
        let poster: CGFloat = 300
        #else
        let poster: CGFloat = 160
        #endif
        return Group {
            #if os(tvOS)
            HStack(alignment: .top, spacing: 60) { posterImage(width: poster); details }
            #else
            if sizeClass == .regular {
                HStack(alignment: .top, spacing: 40) { posterImage(width: 240); details }
            } else {
                VStack(alignment: .leading, spacing: 20) { posterImage(width: poster); details }
            }
            #endif
        }
    }

    private func posterImage(width: CGFloat) -> some View {
        AsyncImage(url: shown.poster.flatMap(URL.init(string:))) { phase in
            if case .success(let img) = phase {
                img.resizable().aspectRatio(contentMode: .fill)
            } else {
                Color.gray.opacity(0.3)
            }
        }
        .frame(width: width, height: width * 1.5)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(shown.name).font(.largeTitle.bold())
            Text(infoLine).font(.headline).foregroundStyle(.secondary)
            if let d = overview ?? shown.description {
                Text(d).font(.body).lineLimit(6)
            }
            HStack(spacing: Metrics.spacing) {
                Button { play() } label: {
                    Label(playLabel, systemImage: "play.fill")
                }
                Button { library.toggle(shown) } label: {
                    Label(library.contains(shown) ? "V zozname" : "Do zoznamu",
                          systemImage: library.contains(shown) ? "checkmark" : "plus")
                }
            }
            .padding(.top, 10)
        }
    }

    private var infoLine: String {
        var parts: [String] = []
        if let r = shown.releaseInfo { parts.append(r) }
        if let r = shown.runtime { parts.append(r) }
        if let r = shown.imdbRating { parts.append("★ \(r)") }
        if let g = shown.genres, !g.isEmpty { parts.append(g.prefix(3).joined(separator: ", ")) }
        return parts.joined(separator: "  ·  ")
    }

    private var episodeSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            if seasons.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 20) {
                        ForEach(seasons, id: \.self) { s in
                            Button(s == 0 ? "Špeciály" : "Séria \(s)") { season = s }
                                .opacity(s == activeSeason ? 1 : 0.6)
                        }
                    }
                    .padding(.vertical, 20)
                }
            }
            ForEach(episodes) { ep in
                Button { start(episode: ep) } label: {
                    HStack(spacing: Metrics.spacing) {
                        AsyncImage(url: ep.thumbnail.flatMap(URL.init(string:))) { phase in
                            if case .success(let img) = phase {
                                img.resizable().aspectRatio(contentMode: .fill)
                            } else {
                                Color.gray.opacity(0.3)
                            }
                        }
                        .frame(width: Metrics.thumbW, height: Metrics.thumbH)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(ep.episodeNumber). \(ep.displayTitle)").font(.headline)
                            if let o = ep.overview { Text(o).font(.caption).lineLimit(2).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        if let p = library.progress[ep.id] {
                            if p.isWatched {
                                Image(systemName: "checkmark.circle.fill")
                            } else if p.position > 30 {
                                ProgressView(value: p.fraction).frame(width: Metrics.thumbW / 2)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: Akcie

    private var playLabel: String {
        if isSeries {
            if let v = resumeEpisode { return "Pokračovať S\(v.season ?? 1)E\(v.episodeNumber)" }
            return "Prehrať"
        }
        return library.resumePosition(for: item.id) > 0 ? "Pokračovať" : "Prehrať"
    }

    /// Naposledy pozeraná časť; ak je dopozeraná, tak nasledujúca.
    private var resumeEpisode: Video? {
        guard let p = library.lastProgress(forMeta: item.id),
              let last = videos.first(where: { $0.id == p.videoId }) else { return nil }
        guard p.isWatched else { return last }
        guard let n = Episodes.next(afterSeason: last.season ?? 1, episode: last.episodeNumber, in: videos) else { return last }
        return videos.first { $0.id == n.videoId } ?? last
    }

    private func play() {
        if isSeries {
            if let v = resumeEpisode {
                start(episode: v)
            } else if let first = videos.filter({ ($0.season ?? 1) > 0 })
                .sorted(by: { ($0.season ?? 1, $0.episodeNumber) < ($1.season ?? 1, $1.episodeNumber) }).first {
                start(episode: first)
            }
        } else {
            target = PlaybackTarget(metaId: item.id, type: shown.type, name: shown.name, poster: shown.poster,
                                    videoId: item.id, season: nil, episode: nil, year: releaseYear)
        }
    }

    private func start(episode ep: Video) {
        target = PlaybackTarget(metaId: item.id, type: shown.type, name: shown.name, poster: shown.poster,
                                videoId: ep.id, season: ep.season ?? 1, episode: ep.episodeNumber, year: releaseYear)
    }
}
