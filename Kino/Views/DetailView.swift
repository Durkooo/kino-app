import SwiftUI

struct DetailView: View {
    let item: MetaItem
    /// Časť, na ktorej sa má seriál otvoriť (z riadka „Nové časti“ alebo z kalendára).
    let part: (season: Int, episode: Int)?
    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var tmdb: TMDBStore
    @State private var meta: MetaItem?
    /// Slovenský (alebo český) názov a popis z TMDB.
    @State private var local: LocalTitle?
    @State private var localChecked = false
    @State private var season: Int?
    @State private var target: PlaybackTarget?
    /// Neodvysielaná časť, na ktorú si klikol.
    @State private var tooEarly: (episode: Video, airs: String?)?
    @State private var similarOpened: MetaItem?
    @State private var person: Person?
    /// Časť, ktorou sa zoznam začína: tá, na ktorú si klikol, inak tá, pri ktorej sa pokračuje. Určí sa len raz,
    /// aby sa zoznam po návrate z prehrávača neposunul.
    @State private var firstPart: (season: Int, episode: Int)?
    @State private var showsEarlier = false
    /// IMDb ID titulu z katalógu Sosáča.
    @State private var link: TitleLink?
    /// Ešte sa zisťuje, či titul zo Sosáča má IMDb ID.
    @State private var linking: Bool
    /// „Prehrať“ stlačené skôr, než sa to zistilo.
    @State private var playsWhenLinked = false
    #if !os(tvOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    init(item: MetaItem, part: (season: Int, episode: Int)? = nil) {
        self.item = item
        self.part = part
        _linking = State(initialValue: !item.id.hasPrefix("tt"))
    }

    private var id: String { link?.imdb ?? item.id }
    private var shown: MetaItem { meta ?? item }
    private var videos: [Video] { shown.videos ?? [] }
    private var releaseYear: Int? {
        shown.releaseInfo.flatMap { Int($0.prefix(4)) } ?? ownNames.year
    }
    /// Sosáč má v názve naraz český názov, originál, jazyky aj rok.
    private var ownNames: (names: [String], year: Int?) { Recommendations.names(id: item.id, name: shown.id == item.id ? shown.name : item.name) }
    /// Slovenský alebo český názov na obrazovku.
    private var localName: String? { local?.name ?? (item.id.hasPrefix("tt") ? nil : ownNames.names.first) }
    /// Kým sa slovenský názov zisťuje, ostáva ten, na ktorý si klikol.
    private var title: String {
        localName ?? (localChecked || item.name.isEmpty ? shown.name : item.name)
    }
    /// Názov z addonu pod slovenským, ak je iný.
    private var secondName: String? {
        let original = id.hasPrefix("tt") ? shown.name : ownNames.names.last
        guard localName != nil, let original, SourceBridge.normalize(original) != SourceBridge.normalize(title) else { return nil }
        return original
    }
    private var listItem: MetaItem {
        var m = shown.forList
        // Bez IMDb ID treba celý názov z addonu: podľa neho sa titul neskôr prepojí.
        if id.hasPrefix("tt") { m.name = title } else if meta == nil { m = item.forList }
        m.releaseInfo = m.releaseInfo ?? releaseYear.map(String.init)
        return m
    }
    private var isSeries: Bool { shown.type == "series" && !videos.isEmpty }

    private var seasons: [Int] { Set(videos.compactMap(\.season)).sorted() }
    private var activeSeason: Int {
        if let wanted = season ?? part?.season ?? link?.season ?? resumeEpisode?.season { return wanted }
        return seasons.first { $0 > 0 } ?? seasons.first ?? 1
    }
    private var episodes: [Video] {
        videos.filter { ($0.season ?? 1) == activeSeason }.sorted { $0.episodeNumber < $1.episodeNumber }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                header
                if linking {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    if isSeries { episodeSection }
                    PeopleSection(imdbID: id) { person = $0 }
                    if shown.type == "movie" {
                        SimilarMoviesSection(imdbID: id) { similarOpened = $0 }
                    }
                }
            }
            .padding(Metrics.edge)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Pozadie je vždy tmavé, preto text zostáva svetlý aj pri svetlom režime telefónu.
            .environment(\.colorScheme, .dark)
        }
        .background { backdrop }
        .navigationDestination(item: $target) { StreamsView(target: $0) }
        .alert("Táto časť ešte nevyšla",
               isPresented: Binding(get: { tooEarly != nil }, set: { if !$0 { tooEarly = nil } }),
               presenting: tooEarly) { e in
            Button("Zavrieť", role: .cancel) {}
            Button("Hľadať aj tak") { start(episode: e.episode) }
        } message: { e in
            Text(airLabel(e.airs))
        }
        .navigationDestination(item: $similarOpened) { DetailView(item: $0) }
        .navigationDestination(item: $person) { PersonView(person: $0) }
        .task(id: item.id) { await load() }
        .task(id: id + tmdb.credential) {
            guard id.hasPrefix("tt") else { return }
            local = await LocalTitles.shared.title(imdbID: id, credential: tmdb.credential)
            localChecked = true
        }
    }

    private func load() async {
        // Po návrate z prehrávača je titul už prepojený, stačí obnoviť údaje.
        if id.hasPrefix("tt") {
            if let m = await addons.meta(type: item.type, id: id) { meta = m }
            chooseFirstPart()
            return
        }
        // Titul zo Sosáča: s IMDb ID má detail všetko ako ostatné filmy, bez neho aspoň to, čo vie Sosáč.
        let item = item, addons = addons, credential = tmdb.credential
        let own = Task { await addons.meta(type: item.type, id: item.id) }
        let found = await withDeadline(seconds: 8) { await addons.link(item, credential: credential) } ?? nil
        var full: MetaItem?
        if let found { full = await addons.meta(type: item.type, id: found.imdb) }
        let mine = full == nil ? await own.value : nil
        if Task.isCancelled { return }
        if let found, item.type == "movie" || full != nil {
            library.adopt(item.id, link: found)
            meta = full ?? (mine ?? item).linked(to: found.imdb)
            link = found
        } else if let mine {
            meta = mine
        }
        chooseFirstPart()
        linking = false
        if playsWhenLinked { play() }
    }

    private func chooseFirstPart() {
        guard firstPart == nil, isSeries else { return }
        if let part {
            firstPart = part
        } else if let v = linkedEpisode ?? resumeEpisode {
            firstPart = (v.season ?? 1, v.episodeNumber)
        } else {
            firstPart = (activeSeason, 0)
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
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.largeTitle.bold())
                if let secondName { Text(secondName).font(.title3).foregroundStyle(.secondary) }
            }
            Text(infoLine).font(.headline).foregroundStyle(.secondary)
            if let d = local?.overview ?? shown.description {
                Text(d).font(.body).lineLimit(6)
            }
            HStack(spacing: Metrics.spacing) {
                Button { play() } label: {
                    if playsWhenLinked { ProgressView() } else { Label(playLabel, systemImage: "play.fill") }
                }
                Button { library.toggle(listItem) } label: {
                    Label(library.contains(shown) ? "V zozname" : "Do zoznamu",
                          systemImage: library.contains(shown) ? "checkmark" : "plus")
                }
            }
            .padding(.top, 10)
        }
    }

    private var infoLine: String {
        var parts: [String] = []
        if let r = shown.releaseInfo ?? releaseYear.map(String.init) { parts.append(r) }
        if let r = shown.runtime { parts.append(r) }
        if let r = Rating.value(shown.imdbRating, isOwn: !shown.id.hasPrefix("tt")) { parts.append("★ " + Rating.text(r)) }
        if let g = shown.genres, !g.isEmpty { parts.append(g.prefix(3).joined(separator: ", ")) }
        return parts.joined(separator: "  ·  ")
    }

    private var episodeSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            if seasons.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 20) {
                        ForEach(seasons, id: \.self) { s in
                            Button(s == 0 ? "Špeciály" : "Séria \(s)") {
                                season = s
                                showsEarlier = false
                            }
                                .opacity(s == activeSeason ? 1 : 0.6)
                        }
                    }
                    .padding(.vertical, 20)
                }
            }
            let upcoming = Episodes.upcoming(in: episodes)
            let parts = Episodes.split(episodes, from: firstPart?.season == activeSeason ? firstPart?.episode : nil)
            if !parts.earlier.isEmpty && !showsEarlier {
                Button { showsEarlier = true } label: {
                    Label("Predchádzajúce časti (\(parts.earlier.count))", systemImage: "chevron.up")
                }
            }
            ForEach(showsEarlier ? episodes : parts.rest) { ep in
                let waits = upcoming.keys.contains(ep.id)
                let airs = upcoming[ep.id] ?? nil
                Button { if waits { tooEarly = (ep, airs) } else { start(episode: ep) } } label: {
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
                        .opacity(waits ? 0.35 : 1)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(ep.episodeNumber). \(ep.displayTitle)").font(.headline).opacity(waits ? 0.55 : 1)
                            if waits {
                                Label(airLabel(airs), systemImage: "calendar").font(.caption).foregroundStyle(.secondary)
                            } else if let o = ep.overview {
                                Text(o).font(.caption).lineLimit(2).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if library.isWatched(ep.id) {
                            Image(systemName: "checkmark.circle.fill")
                        } else if let p = library.progress[ep.id], p.position > 30 {
                            ProgressView(value: p.fraction).frame(width: Metrics.thumbW / 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func airLabel(_ day: String?) -> String {
        day.map { "Vysiela sa \($0)" } ?? "Dátum vysielania zatiaľ nie je známy"
    }

    // MARK: Akcie

    private var playLabel: String {
        if isSeries {
            if let v = resumeEpisode { return "Pokračovať S\(v.season ?? 1)E\(v.episodeNumber)" }
            return linkedEpisode.map { "Prehrať S\($0.season ?? 1)E\($0.episodeNumber)" } ?? "Prehrať"
        }
        return library.resumePosition(for: id) > 0 ? "Pokračovať" : "Prehrať"
    }

    /// Naposledy pozeraná časť; ak je dopozeraná, tak nasledujúca.
    private var resumeEpisode: Video? {
        guard let p = library.lastProgress(forMeta: id),
              let last = videos.first(where: { $0.id == p.videoId }) else { return nil }
        guard p.isWatched else { return last }
        guard let n = Episodes.next(afterSeason: last.season ?? 1, episode: last.episodeNumber, in: videos) else { return last }
        return videos.first { $0.id == n.videoId } ?? last
    }

    /// Časť, ktorou bol titul v katalógu epizód.
    private var linkedEpisode: Video? {
        guard let s = link?.season, let e = link?.episode else { return nil }
        return videos.first { ($0.season ?? 1) == s && $0.episodeNumber == e }
    }

    private func play() {
        // Pod vlastným ID by film našiel len Sosáč. Prepojenie trvá asi sekundu, prehrávanie počká.
        playsWhenLinked = linking
        guard !linking else { return }
        if isSeries {
            let first = videos.filter { ($0.season ?? 1) > 0 }
                .min { ($0.season ?? 1, $0.episodeNumber) < ($1.season ?? 1, $1.episodeNumber) }
            if let v = resumeEpisode ?? linkedEpisode ?? first { start(episode: v) }
        } else {
            // Položka z katalógu epizód, ktorú sa nepodarilo prepojiť so seriálom, je sama jednou časťou.
            let part = SourceBridge.episode(in: shown.name)
            target = PlaybackTarget(metaId: id, type: shown.type, name: shown.name, poster: shown.poster ?? item.poster,
                                    videoId: id, season: part?.season, episode: part?.episode,
                                    year: releaseYear ?? local?.year, localName: localName)
        }
    }

    private func start(episode ep: Video) {
        target = PlaybackTarget(metaId: id, type: shown.type, name: shown.name, poster: shown.poster ?? item.poster,
                                videoId: ep.id, season: ep.season ?? 1, episode: ep.episodeNumber,
                                year: releaseYear ?? local?.year, localName: localName)
    }
}
