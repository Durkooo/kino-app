import SwiftUI

/// Detail filmu alebo seriálu: veľký obrázok, čo sa dá pustiť, časti, podobné filmy a herci.
struct DetailView: View {
    let item: MetaItem
    /// Časť, na ktorej sa má seriál otvoriť (z riadka „Nové časti“ alebo z kalendára).
    let part: (season: Int, episode: Int)?
    /// Titul na veľkom obrázku; ten istý od otvorenia až po zavretie, aby sa obrázok nemenil.
    private let stage: StageTitle

    private struct PlayRequest: Hashable {
        let target: PlaybackTarget
        /// Hneď najlepší zdroj; inak zoznam na výber.
        var autoplay = true
        var fromStart = false
    }

    /// Stlačené skôr, než bolo jasné, čo prehrať.
    private struct Waiting {
        var autoplay = true
        var fromStart = false
    }

    private enum Sources { case unknown, searching, found(RankedStream), others, none }

    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var tmdb: TMDBStore
    @State private var meta: MetaItem?
    /// Slovenský (alebo český) názov a popis z TMDB.
    @State private var local: LocalTitle?
    @State private var localChecked = false
    @State private var season: Int?
    @State private var request: PlayRequest?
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
    /// Addon už odpovedal, takže je jasné, aké má seriál časti.
    @State private var isLoaded = false
    @State private var waiting: Waiting?
    /// Čo pustí hlavné tlačidlo a pre ktorý film alebo časť sa to zistilo.
    @State private var sources = Sources.unknown
    @State private var searched: PlaybackTarget?
    @State private var tint = StageTint.neutral
    @State private var showsWholeText = false
    #if os(tvOS)
    private enum Spot: Hashable { case play, start, sources, list }
    @FocusState private var focused: Spot?
    @State private var scrolled = ScrollSpot()
    #endif

    /// - Parameter playsAtOnce: po otvorení sa titul (alebo časť `part`) hneď aj prehrá
    init(item: MetaItem, part: (season: Int, episode: Int)? = nil, playsAtOnce: Bool = false) {
        self.item = item
        self.part = part
        stage = StageTitle(item)
        _linking = State(initialValue: !item.id.hasPrefix("tt"))
        _waiting = State(initialValue: playsAtOnce ? Waiting() : nil)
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
    private var info: StageInfo {
        var i = StageStore.shared.entry(stage).info(stage).filled(from: StageInfo(shown))
        i.year = i.year ?? releaseYear
        i.overview = local?.overview ?? i.overview
        return i
    }
    /// Pri seriáli celé obdobie, napríklad „2019–2023“.
    private var years: String? { stage.isMovie ? nil : shown.releaseInfo }
    private var isSeries: Bool { shown.type == "series" && !videos.isEmpty }
    private var isSaved: Bool { library.contains(shown) }

    private var seasons: [Int] { Set(videos.compactMap(\.season)).sorted() }
    private var activeSeason: Int {
        if let wanted = season ?? part?.season ?? link?.season ?? resumeEpisode?.season { return wanted }
        return seasons.first { $0 > 0 } ?? seasons.first ?? 1
    }
    private var episodes: [Video] {
        videos.filter { ($0.season ?? 1) == activeSeason }.sorted { $0.episodeNumber < $1.episodeNumber }
    }

    var body: some View {
        screen
            // Pozadie je vždy tmavé, preto text zostáva svetlý aj pri svetlom režime telefónu.
            .environment(\.colorScheme, .dark)
            .hidesTabBar()
            .navigationDestination(item: $request) { StreamsView(target: $0.target, autoplay: $0.autoplay, fromStart: $0.fromStart) }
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
                if !Task.isCancelled { localChecked = true }
            }
            .task(id: searchTarget) { await findSources() }
    }

    // MARK: Načítanie

    private func load() async {
        let opened = Date()
        // Po návrate z prehrávača je titul už prepojený, stačí obnoviť údaje.
        if id.hasPrefix("tt") {
            if let m = await addons.meta(type: item.type, id: id) { meta = m }
            chooseFirstPart()
            await finishLoading(since: opened)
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
        await finishLoading(since: opened)
    }

    private func finishLoading(since opened: Date) async {
        guard !Task.isCancelled else { return }
        isLoaded = true
        guard waiting != nil else { return }
        // Detail sa ešte len vysúva; ďalšia obrazovka cez neho by sa neotvorila.
        let left = 0.7 - Date().timeIntervalSince(opened)
        if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
        if !Task.isCancelled, let w = waiting { play(autoplay: w.autoplay, fromStart: w.fromStart) }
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

    // MARK: Zdroje

    /// Čo sa hľadá vopred: to, čo pustí hlavné tlačidlo. Až keď sú známe všetky názvy, podľa ktorých sa hľadá.
    private var searchTarget: PlaybackTarget? {
        guard isLoaded, localChecked || !id.hasPrefix("tt") else { return nil }
        guard isSeries else { return shown.type == "series" ? nil : filmTarget }
        guard let v = mainEpisode, !Episodes.upcoming(in: videos).keys.contains(v.id) else { return nil }
        return target(for: v)
    }

    private func findSources() async {
        let wanted = searchTarget
        // Po návrate z prehrávača ostáva, čo sa už našlo, kým sa to neoverí znova.
        if searched != wanted {
            searched = wanted
            sources = .unknown
        }
        guard let wanted else { return }
        // Kto detail len preletí, nemusí addony zaťažovať.
        try? await Task.sleep(nanoseconds: 400_000_000)
        guard !Task.isCancelled else { return }
        if !isSourceKnown { sources = .searching }
        let hint = library.sourceHint(for: wanted)
        let search = SourceSearches.shared.search(for: wanted, addons: addons)
        for await _ in search.changes() {
            let best = search.streams.pick(like: hint)
            // Po prvej odpovedi sa ešte môže nájsť lepší. Lepší než slovenský nie.
            if let best, search.isDone || search.isLate || best.lang == .sk { sources = .found(best) }
        }
        guard !Task.isCancelled, search.isDone, search.streams.pick(like: hint) == nil else { return }
        let s = search.streams
        sources = s.items.isEmpty && s.unsure.isEmpty && s.others.isEmpty && s.reported.isEmpty ? .none : .others
    }

    private var isSourceKnown: Bool {
        if case .unknown = sources { return false }
        return true
    }

    private var sourceText: String {
        switch sources {
        case .unknown: return "Zdroje"
        case .searching: return "Hľadám zdroje…"
        case .found(let s): return s.headline(original: info.language)
        case .others: return "Vybrať zdroj"
        case .none: return "Zatiaľ bez zdrojov"
        }
    }

    // MARK: Rozloženie na telke

    #if os(tvOS)
    private static let edge: CGFloat = 90

    private var screen: some View {
        ZStack(alignment: .topLeading) {
            tint.color
            StagePicture(title: stage, use: .screen, tint: $tint)
            StageShade(tint: tint, edge: .leading, stops: [(0, 0.9), (0.38, 0.7), (0.74, 0)])
            StageShade(tint: tint, edge: .bottom, stops: [(0, 0.95), (0.26, 0.7), (0.5, 0)])
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        hero { showHero(proxy) }
                            .id("hero")
                        sections(Self.edge)
                            .padding(.top, 60)
                            .padding(.bottom, 70)
                            .frame(maxWidth: .infinity, minHeight: 369, alignment: .topLeading)
                            // Obrázok sa neposúva, časti a podobné filmy cez neho musia byť čitateľné.
                            .background {
                                VStack(spacing: 0) {
                                    LinearGradient(colors: [tint.color.opacity(0), tint.color.opacity(0.94)], startPoint: .top, endPoint: .bottom)
                                        .frame(height: 170)
                                    tint.color.opacity(0.94)
                                }
                            }
                    }
                    .tracksScroll(scrolled, in: Self.space)
                }
                .coordinateSpace(.named(Self.space))
                .scrollTargetBehavior(HeroSnap())
            }
        }
        .foregroundStyle(.white)
        .ignoresSafeArea()
    }

    private static let space = "detail"

    /// K tlačidlám patrí celý obrázok, aj keď by na ne systém stačil posunúť menej.
    private func showHero(_ proxy: ScrollViewProxy) {
        Task {
            await scrolled.settle(at: 0) {
                guard focused != nil else { return }
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("hero", anchor: .top) }
            }
        }
    }

    private func hero(onFocus: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 27) {
            VStack(alignment: .leading, spacing: 4) {
                StageName(name: title, size: 126)
                if let secondName {
                    Text(secondName).font(.system(size: 30, weight: .medium)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
            }
            .frame(width: 1050, alignment: .leading)
            StageMeta(info: info, isMovie: stage.isMovie, years: years, genres: 3, size: 30)
            if let text = info.overview {
                Text(text)
                    .font(.system(size: 31))
                    .lineSpacing(7)
                    .lineLimit(secondName == nil ? 4 : 3)
                    .frame(width: 900, alignment: .leading)
            }
            HStack(spacing: 36) {
                endTime.font(.system(size: 28.5, weight: .semibold))
                Label(sourceText, systemImage: "speaker.wave.2.fill")
                    .font(.system(size: 28.5, weight: .semibold))
                    .foregroundStyle(Color.gold)
                    .lineLimit(1)
                    .opacity(isSourceKnown ? 1 : 0)
            }
            Spacer(minLength: 0)
            HStack(spacing: 24) {
                Button { play() } label: {
                    if waiting != nil { ProgressView() } else { Label(playLabel, systemImage: "play.fill") }
                }
                .buttonStyle(StageButtonStyle(isMain: true, onFocus: onFocus))
                .focused($focused, equals: .play)
                if canRestart {
                    Button { play(fromStart: true) } label: { Label("Od začiatku", systemImage: "arrow.counterclockwise") }
                        .buttonStyle(StageButtonStyle(onFocus: onFocus))
                        .focused($focused, equals: .start)
                }
                Button { play(autoplay: false) } label: { Label("Zdroje", systemImage: "list.bullet") }
                    .buttonStyle(StageButtonStyle(onFocus: onFocus))
                    .focused($focused, equals: .sources)
                Button { library.toggle(listItem) } label: {
                    Label(isSaved ? "V zozname" : "Do zoznamu", systemImage: isSaved ? "checkmark" : "plus")
                }
                .buttonStyle(StageButtonStyle(onFocus: onFocus))
                .focused($focused, equals: .list)
            }
            // Cez celú šírku, aby sa k tlačidlám dalo vrátiť aj z posledného podobného filmu.
            .frame(maxWidth: .infinity, alignment: .leading)
            .defaultFocus($focused, .play)
            .focusSection()
        }
        .padding(.leading, Self.edge)
        .padding(.top, 99)
        .frame(maxWidth: .infinity, minHeight: 711, alignment: .topLeading)
    }
    #else

    // MARK: Rozloženie na iPhone a iPade

    private static let edge: CGFloat = 24

    private var screen: some View {
        GeometryReader { geo in
            let place = PhonePlace(geo)
            let height = place.isLow ? place.height : place.height * 0.664
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 30) {
                    ZStack(alignment: .topLeading) {
                        ZStack {
                            StagePicture(title: stage, use: place.use(height: height), tint: $tint)
                            StageShade(tint: tint, edge: .bottom, stops: [(0, 1), (0.3, 0.7), (0.62, 0)])
                            StageShade(tint: tint, edge: .top, stops: [(0, 0.5), (0.22, 0)])
                        }
                        .frame(height: height)
                        hero
                            .frame(maxWidth: 620, alignment: .leading)
                            .padding(.horizontal, Self.edge + place.side)
                            .padding(.top, height - 204)
                    }
                    sections(Self.edge + place.side)
                }
                .padding(.bottom, place.bottom + 30)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
        }
        .foregroundStyle(.white)
        .background { tint.color.ignoresSafeArea() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { library.toggle(listItem) } label: { Image(systemName: isSaved ? "checkmark" : "plus") }
                    .accessibilityLabel(isSaved ? "Odstrániť zo zoznamu" : "Uložiť do zoznamu")
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 3) {
                StageName(name: title, size: 48, lines: 3)
                if let secondName {
                    Text(secondName).font(.system(size: 16, weight: .medium)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
            }
            StageMeta(info: info, isMovie: stage.isMovie, years: years, size: 15, weight: .medium)
            endTime.font(.system(size: 15, weight: .medium)).foregroundStyle(.white.opacity(0.85))
            Button { play() } label: {
                if waiting != nil { ProgressView().tint(Color.ink) } else { Label(playLabel, systemImage: "play.fill") }
            }
            .buttonStyle(StageButtonStyle(isMain: true, isWide: true, height: 56))
            .padding(.top, 3)
            HStack(spacing: 10) {
                Button { play(autoplay: false) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "speaker.wave.2.fill").font(.system(size: 14)).foregroundStyle(Color.gold)
                        Text(sourceText).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                    }
                    .font(.system(size: 14, weight: .semibold))
                }
                .buttonStyle(StageButtonStyle(isWide: true, height: 52))
                .accessibilityHint("Otvorí zoznam zdrojov")
                if canRestart {
                    Button { play(fromStart: true) } label: { Image(systemName: "arrow.counterclockwise") }
                        .buttonStyle(RoundButtonStyle(size: 52, background: Color.white.opacity(0.14)))
                        .accessibilityLabel("Prehrať od začiatku")
                }
            }
            if let text = info.overview {
                Text(text)
                    .font(.system(size: 16))
                    .lineSpacing(4)
                    .lineLimit(showsWholeText ? nil : 6)
                    .foregroundStyle(.white.opacity(0.93))
                    .onTapGesture { withAnimation { showsWholeText.toggle() } }
            }
        }
    }
    #endif

    /// „Skončí o 22:40“, keby sa pustilo teraz. Čas sa každú minútu posúva.
    @ViewBuilder private var endTime: some View {
        if let left = timeLeft {
            TimelineView(.everyMinute) { _ in
                if let text = EndTime.text(remaining: left) { Label(text, systemImage: "clock").lineLimit(1) }
            }
        }
    }

    /// Koľko sekúnd chýba do konca filmu alebo časti, ktorú pustí hlavné tlačidlo.
    private var timeLeft: Double? {
        guard let video = isSeries ? mainEpisode?.id : shown.type == "movie" ? id : nil else { return nil }
        if let p = library.progress[video], p.duration > 0, library.resumePosition(for: video) > 0 { return p.duration - p.position }
        // Addon pri seriáli uvádza dĺžku jednej časti.
        return (isSeries ? StageInfo.minutes(shown.runtime) : info.runtime).map { Double($0) * 60 }
    }

    // MARK: Časti, podobné filmy, herci

    private func sections(_ edge: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Metrics.spacing) {
            if linking {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                if isSeries { episodeSection(edge) }
                if shown.type == "movie" {
                    SimilarMoviesSection(imdbID: id, edge: edge) { similarOpened = $0 }
                }
                PeopleSection(imdbID: id, edge: edge) { person = $0 }
            }
        }
    }

    private func episodeSection(_ edge: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            if seasons.count > 1 {
                ChipRow(edge: edge) {
                    ForEach(seasons, id: \.self) { s in
                        Chip(s == 0 ? "Špeciály" : "Séria \(s)", selected: s == activeSeason) {
                            season = s
                            showsEarlier = false
                        }
                    }
                }
            }
            let upcoming = Episodes.upcoming(in: episodes)
            let parts = Episodes.split(episodes, from: firstPart?.season == activeSeason ? firstPart?.episode : nil)
            VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
                if !parts.earlier.isEmpty && !showsEarlier {
                    Chip("Predchádzajúce časti (\(parts.earlier.count))", selected: false) { showsEarlier = true }
                }
                ForEach(showsEarlier ? episodes : parts.rest) { ep in
                    row(ep, waits: upcoming.keys.contains(ep.id), airs: upcoming[ep.id] ?? nil)
                }
            }
            .padding(.horizontal, edge)
        }
    }

    /// Klik časť hneď pustí, podržanie ponúkne výber zdroja.
    private func row(_ ep: Video, waits: Bool, airs: String?) -> some View {
        var menu = [HoldItem(name: "Prehrať", icon: "play.fill") { start(episode: ep) }]
        if library.resumePosition(for: ep.id) > 0 {
            menu.append(HoldItem(name: "Od začiatku", icon: "arrow.counterclockwise") { start(episode: ep, fromStart: true) })
        }
        menu.append(HoldItem(name: "Vybrať zdroj", icon: "list.bullet") { start(episode: ep, autoplay: false) })
        return HoldButton(name: "\(ep.episodeNumber). \(ep.displayTitle)", menu: menu,
                          action: { if waits { tooEarly = (ep, airs) } else { start(episode: ep) } }) {
            HStack(spacing: Metrics.spacing) {
                AsyncImage(url: ep.thumbnail.flatMap(URL.init(string:))) { phase in
                    if case .success(let img) = phase {
                        img.resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Color.white.opacity(0.12)
                    }
                }
                .frame(width: Metrics.thumbW, height: Metrics.thumbH)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .opacity(waits ? 0.35 : 1)

                VStack(alignment: .leading, spacing: 6) {
                    Text("\(ep.episodeNumber). \(ep.displayTitle)").font(.headline).opacity(waits ? 0.55 : 1)
                    if waits {
                        Label(airLabel(airs), systemImage: "calendar").font(.caption).foregroundStyle(.secondary)
                    } else if let o = ep.overview {
                        Text(o).font(.caption).lineLimit(2).foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if library.isWatched(ep.id) {
                    Image(systemName: "checkmark.circle.fill").accessibilityLabel("Pozreté")
                } else if let p = library.progress[ep.id], p.position > 30 {
                    ProgressView(value: p.fraction).frame(width: Metrics.thumbW / 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(EpisodeRowStyle())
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
        let position = library.resumePosition(for: id)
        return position > 0 ? ResumeText.button(position) : "Prehrať"
    }

    /// Film alebo časť na hlavnom tlačidle je rozpozeraná.
    private var canRestart: Bool {
        library.resumePosition(for: isSeries ? mainEpisode?.id ?? "" : id) > 0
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

    /// Časť, ktorú pustí hlavné tlačidlo.
    private var mainEpisode: Video? {
        resumeEpisode ?? linkedEpisode ?? videos.filter { ($0.season ?? 1) > 0 }
            .min { ($0.season ?? 1, $0.episodeNumber) < ($1.season ?? 1, $1.episodeNumber) }
    }

    private func play(autoplay: Bool = true, fromStart: Bool = false) {
        // Pod vlastným ID by film našiel len Sosáč a seriál bez zoznamu častí nič. Trvá to asi sekundu, prehrávanie počká.
        guard !linking && (isLoaded || item.type != "series") else {
            waiting = Waiting(autoplay: autoplay, fromStart: fromStart)
            return
        }
        // Z riadka „Nové časti“ sa pustí tá, na ktorú sa kliklo.
        let asked = waiting == nil ? nil : part.flatMap { p in videos.first { ($0.season ?? 1) == p.season && $0.episodeNumber == p.episode } }
        waiting = nil
        if isSeries {
            if let v = asked ?? mainEpisode { start(episode: v, autoplay: autoplay, fromStart: fromStart) }
        } else {
            request = PlayRequest(target: filmTarget, autoplay: autoplay, fromStart: fromStart)
        }
    }

    private func start(episode ep: Video, autoplay: Bool = true, fromStart: Bool = false) {
        request = PlayRequest(target: target(for: ep), autoplay: autoplay, fromStart: fromStart)
    }

    private var filmTarget: PlaybackTarget {
        // Položka z katalógu epizód, ktorú sa nepodarilo prepojiť so seriálom, je sama jednou časťou.
        let part = SourceBridge.episode(in: shown.name)
        return PlaybackTarget(metaId: id, type: shown.type, name: shown.name, poster: shown.poster ?? item.poster,
                              videoId: id, season: part?.season, episode: part?.episode,
                              year: releaseYear ?? local?.year, localName: localName)
    }

    private func target(for ep: Video) -> PlaybackTarget {
        PlaybackTarget(metaId: id, type: shown.type, name: shown.name, poster: shown.poster ?? item.poster,
                       videoId: ep.id, season: ep.season ?? 1, episode: ep.episodeNumber,
                       year: releaseYear ?? local?.year, localName: localName)
    }
}

#if os(tvOS)
/// Tlačidlá pod názvom by systém posunul do stredu obrazovky a názov by sa odrezal.
private struct HeroSnap: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        if target.rect.minY < 190 { target.rect.origin.y = 0 }
    }
}
#endif

/// Riadok s časťou seriálu; na telke je zvolený biely s tmavým textom.
private struct EpisodeRowStyle: ButtonStyle {
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(Metrics.rowInset)
            .foregroundStyle(focused ? Color.ink : Color.white)
            .background(focused ? Color.white : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(focused ? 1.02 : 1)
            .shadow(color: .black.opacity(focused ? 0.45 : 0), radius: 20, y: 12)
            .animation(.easeOut(duration: 0.15), value: focused)
    }
}
