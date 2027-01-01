#if os(iOS)
import SwiftUI

/// Kde na obrazovke telefónu alebo tabletu čo je.
struct PhonePlace: Equatable {
    /// Celá obrazovka aj s okrajmi, ktoré inak patria systému.
    let width: CGFloat, height: CGFloat
    /// Pod hodinami a nad spodnou lištou.
    let top: CGFloat, bottom: CGFloat
    /// Výrez displeja, keď je telefón na šírku.
    let side: CGFloat

    init(_ geo: GeometryProxy) {
        let edges = geo.safeAreaInsets
        width = geo.size.width + edges.leading + edges.trailing
        height = geo.size.height + edges.top + edges.bottom
        top = edges.top + 7
        bottom = edges.bottom
        side = max(edges.leading, edges.trailing)
    }

    /// Telefón na šírku: na výšku je málo miesta.
    var isLow: Bool { height < 500 }
    /// Pod stranou vidno začiatok ďalšej, aby bolo jasné, že sa dá listovať.
    var page: CGFloat { isLow ? height - bottom : height - bottom - 55 }
    /// Široký obrázok sa hodí na šírku, inak je lepší na výšku.
    func use(height: CGFloat) -> StageTitle.Use { width > height ? .screen : .page }
}

/// Domov na iPhone a iPade: každý titul má vlastnú stranu, medzi nimi sa listuje prstom. Hore sú platformy a žánre.
struct PhoneHome: View {
    let content: HomeContent
    let actions: HomeActions

    private static let last = "last"

    @EnvironmentObject private var model: DiscoverModel
    @EnvironmentObject private var tmdb: TMDBStore
    @EnvironmentObject private var addons: AddonStore
    @State private var current: String?
    @State private var picksGenre = false
    @State private var showsCatalogs = false
    @State private var showsThemes = false
    @State private var showsTopics = false
    @State private var picksTime = false
    @State private var plan: PlanNotice?

    var body: some View {
        let isList = tmdb.hasCredential && model.isList
        let pages = StagePages.build(resume: content.resume, episodes: content.episodes, dubbed: content.dubbed,
                                     popular: tmdb.hasCredential ? model.popular : [])
        GeometryReader { geo in
            let place = PhonePlace(geo)
            ZStack(alignment: .top) {
                Color.black
                if isList {
                    PhoneList(place: place, actions: actions, resume: content.resume) { picksGenre = true }
                        .transition(.opacity)
                } else {
                    pager(pages, place)
                    header(place)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
        }
        .animation(.easeInOut(duration: 0.25), value: isList)
        .fullScreenCover(isPresented: $picksGenre) {
            GenrePicker(background: isList ? model.results.first.map { StageTitle($0, isMovie: model.isMovie) } : pages.first { $0.id == current }?.title ?? pages.first?.title,
                        movies: model.isMovie)
                .environmentObject(model)
                .environmentObject(tmdb)
                .environmentObject(addons)
        }
        .navigationDestination(isPresented: $showsCatalogs) { PhoneCatalogs() }
        .navigationDestination(isPresented: $showsThemes) { ThemesView(themes: content.themes) }
        .navigationDestination(isPresented: $showsTopics) { TopicsView() }
        .untilDialog(isPresented: $picksTime, keepsList: true)
        .alert(plan?.title ?? "", isPresented: Binding(get: { plan != nil }, set: { if !$0 { plan = nil } }), presenting: plan) { p in
            Button("Rozumiem") { withAnimation { addons.markRead(p) } }
            Button("Pripomenúť neskôr", role: .cancel) {}
        } message: { p in
            Text(p.text)
        }
    }

    // MARK: Strany

    private func pager(_ pages: [StageItem], _ place: PhonePlace) -> some View {
        let at = pages.firstIndex { $0.id == current } ?? 0
        let near = Set(pages[max(0, at - 2)..<min(pages.count, at + 3)].map(\.id))
        return ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 8) {
                ForEach(pages) { item in
                    PhonePage(item: item, isNear: near.contains(item.id), place: place, actions: actions)
                        .id(item.id)
                }
                if let end = ending(isEmpty: pages.isEmpty) {
                    PhoneNote(note: end) { Task { await model.loadPopular() } }
                        .frame(height: place.page)
                        .id(Self.last)
                }
            }
            .scrollTargetLayout()
            // Aj posledná strana sa musí dať posunúť až hore.
            .padding(.bottom, place.height - place.page)
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollPosition(id: $current)
        .onChange(of: current) { _, id in
            if let id, pages.suffix(5).contains(where: { $0.id == id }) { Task { await model.loadPopular() } }
        }
    }

    /// Posledná strana, keď filmy chýbajú.
    private func ending(isEmpty: Bool) -> PhoneNote.Note? {
        if !tmdb.hasCredential { return .key }
        if model.popularFailed { return .failed }
        return model.popular.isEmpty && !model.popularEnded ? .loading : nil
    }

    private func header(_ place: PhonePlace) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if tmdb.hasCredential { PlatformBar(side: place.side) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    if tmdb.hasCredential {
                        Button("Filmy") { Task { await model.pick(genre: nil, movies: true) } }
                        Button("Seriály") { Task { await model.pick(genre: nil, movies: false) } }
                        Button { picksGenre = true } label: {
                            HStack(spacing: 6) {
                                Text("Žánre")
                                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                            }
                        }
                        Button("Témy") { showsTopics = true }
                        Button("Slovenské a české") { actions.openTopic(.local) }
                    }
                    Button("Výbery") { showsThemes = true }
                    if tmdb.hasCredential { Button(UntilDialog.label(nil)) { picksTime = true } }
                    Button("Katalógy") { showsCatalogs = true }
                }
                .buttonStyle(PillButtonStyle(background: Color(red: 0.08, green: 0.055, blue: 0.055).opacity(0.46)))
                .padding(.horizontal, 16 + place.side)
            }
            .frame(height: 44)
            ForEach(addons.planNotices) { p in
                Button { plan = p } label: { Label(p.title, systemImage: "calendar.badge.exclamationmark").foregroundStyle(Color.gold) }
                    .buttonStyle(PillButtonStyle(background: Color(red: 0.08, green: 0.055, blue: 0.055).opacity(0.62)))
                    .padding(.horizontal, 16 + place.side)
            }
        }
        .padding(.top, place.top)
    }
}

/// Platformy v jednom riadku; „Všetky“ sú prvé.
private struct PlatformBar: View {
    let side: CGFloat
    @EnvironmentObject private var model: DiscoverModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                item("Všetky", nil)
                ForEach(DiscoverModel.platforms) { item($0.name, $0.id) }
            }
            .padding(.horizontal, 14 + side)
        }
        .frame(height: 44)
    }

    private func item(_ name: String, _ id: Int?) -> some View {
        let isSelected = model.provider == id
        return Button {
            // Druhé ťuknutie na zvolenú platformu ju zruší.
            let new = isSelected ? nil : id
            if new != model.provider { Task { await model.setProvider(new, keepsList: true) } }
        } label: {
            Text(name)
                .font(.system(size: 16, weight: .semibold))
                .fixedSize()
                .foregroundStyle(isSelected ? Color.ink : Color.white)
                .padding(.horizontal, isSelected ? 18 : 13)
                .frame(height: 44)
                .background(isSelected ? Color.white : Color.clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Malé tlačidlo na obrázku alebo pod ním.
struct PillButtonStyle: ButtonStyle {
    var background = Color.white.opacity(0.13)
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(isSelected ? Color.ink : Color.white)
            .padding(.horizontal, 15)
            .frame(height: 44)
            .background(isSelected ? Color.white : background, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

// MARK: - Strana s jedným titulom

private struct PhonePage: View {
    let item: StageItem
    /// Obrázok cez celú stranu zaberie okolo 10 MB, preto ho majú len strany naokolo.
    let isNear: Bool
    let place: PhonePlace
    let actions: HomeActions
    @State private var tint = StageTint.neutral
    @State private var asksRemoval = false

    var body: some View {
        let title = item.title
        let info = StageStore.shared.entry(title).info(title)
        ZStack(alignment: .bottomLeading) {
            tint.color
            StagePicture(title: isNear ? title : nil, use: place.use(height: place.page), tint: $tint)
            StageShade(tint: tint, edge: .bottom, stops: [(0, 0.95), (0.27, 0.8), (0.58, 0)])
            StageShade(tint: tint, edge: .top, stops: [(0, 0.62), (0.24, 0)])
            VStack(alignment: .leading, spacing: 12) {
                status
                StageName(name: info.name ?? title.title.name, size: place.isLow ? 32 : 46)
                StageMeta(info: info, isMovie: title.isMovie, genres: 1, size: 15, weight: .medium)
                if let progress = item.progress { ProgressLine(value: progress, height: 4) }
                PhoneButtons(title: title.title, play: playLabel, onPlay: { actions.play(item) }, onDetail: { actions.open(item) })
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 24 + place.side)
            .padding(.bottom, 26)
        }
        .frame(height: place.page)
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 40, bottomTrailingRadius: 40))
        .contentShape(Rectangle())
        .onTapGesture { actions.open(item) }
        .alert(title.title.name, isPresented: $asksRemoval) {
            Button(removeLabel, role: .destructive) { actions.remove(item) }
            Button("Zrušiť", role: .cancel) {}
        } message: {
            Text(removeText)
        }
    }

    private var status: some View {
        HStack(spacing: 8) {
            Text(item.headline)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.gold)
            Spacer(minLength: 0)
            if item.isRemovable {
                Button { asksRemoval = true } label: { Image(systemName: "xmark") }
                    .buttonStyle(RoundButtonStyle(size: 34, background: Color.black.opacity(0.3)))
                    .accessibilityLabel("\(removeLabel): \(item.title.title.name)")
            }
        }
    }

    private var playLabel: String {
        switch item {
        case .resume: return "Pokračovať"
        case .episode: return "Prehrať časť"
        default: return "Prehrať"
        }
    }

    private var removeLabel: String {
        if case .resume = item { return "Odstrániť" }
        return "Skryť"
    }

    private var removeText: String {
        switch item {
        case .resume: return "Zmizne z „Pokračovať v pozeraní“. Miesto, kde sa pozeranie skončilo, si appka pamätá."
        case .episode: return "Tieto nové časti sa už na Domove neukážu. Ďalšie, ktoré vyjdú, áno."
        default: return "Film z Domova zmizne. V zozname na neskôr ostane."
        }
    }
}

/// Prehrať, uložiť a detail.
private struct PhoneButtons: View {
    let title: PosterTitle
    let play: String
    var size: CGFloat = 54
    let onPlay: () -> Void
    let onDetail: () -> Void

    @Environment(WatchlistManager.self) private var watchlist
    @EnvironmentObject private var tmdb: TMDBStore
    @EnvironmentObject private var addons: AddonStore

    var body: some View {
        let isSaved = watchlist.marks(for: title).isSaved
        HStack(spacing: 10) {
            Button(action: onPlay) { Label(play, systemImage: "play.fill") }
                .buttonStyle(StageButtonStyle(isMain: true, isWide: true, height: size))
            Button { Task { await watchlist.set(title, saved: !isSaved, credential: tmdb.credential, addons: addons) } } label: {
                Image(systemName: isSaved ? "checkmark" : "plus")
            }
            .buttonStyle(RoundButtonStyle(size: size))
            .accessibilityLabel(isSaved ? "Odstrániť zo zoznamu" : "Uložiť do zoznamu")
            Button(action: onDetail) { Image(systemName: "info") }
                .buttonStyle(RoundButtonStyle(size: size))
                .accessibilityLabel("Detail")
        }
    }
}

/// Strana namiesto filmov.
private struct PhoneNote: View {
    enum Note { case key, loading, failed }

    let note: Note
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            switch note {
            case .key:
                Text("Na objavovanie treba TMDB kľúč.").font(.title3.bold())
                Text("Zadaj ho v Nastaveniach, v sekcii TMDB.").foregroundStyle(.white.opacity(0.7))
            case .loading:
                ProgressView()
            case .failed:
                Text("Filmy sa nepodarilo načítať. Skontroluj internet.").font(.headline)
                Button("Skúsiť znova", action: onRetry).buttonStyle(PillButtonStyle(isSelected: true))
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .padding(.horizontal, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StageTint.neutral.color)
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 40, bottomTrailingRadius: 40))
    }
}

// MARK: - Filmy v žánri

private struct PhoneList: View {
    let place: PhonePlace
    let actions: HomeActions
    let resume: [ResumeItem]
    let onGenres: () -> Void

    @EnvironmentObject private var model: DiscoverModel
    @Environment(WatchlistManager.self) private var watchlist
    @State private var tint = StageTint.neutral
    @State private var picksTime = false
    /// Pod nadpisom a platformami sú už plagáty, nie veľký obrázok.
    @State private var isScrolled = false

    private var stageHeight: CGFloat { place.isLow ? place.page : min(498, place.height * 0.6) }

    var body: some View {
        ZStack(alignment: .top) {
            tint.color
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if let t = model.results.first { stage(.film(t, isMovie: model.isMovie)) } else { Color.clear.frame(height: place.top + 100) }
                    sorts
                    unfinished
                    if model.results.isEmpty { state } else { posters }
                }
                .padding(.bottom, place.bottom + 27)
            }
            // Iný výber sa ukazuje od začiatku.
            .id("\(model.isMovie) \(model.genre ?? 0) \(model.provider ?? 0) \(model.sort.rawValue) \(model.languageOrder) \(model.until?.timeIntervalSince1970 ?? 0)")
            StageShade(tint: tint, edge: .top, stops: isScrolled ? [(0, 1), (0.72, 0.96), (1, 0)] : [(0, 0.8), (0.45, 0.46), (1, 0)])
                .frame(height: place.top + 150)
            header
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button(action: onGenres) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(heading).font(.system(size: 32, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                        Image(systemName: "chevron.down").font(.system(size: 17, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Vybrať iný žáner")
                Spacer(minLength: 0)
                Button { Task { await model.close() } } label: { Image(systemName: "xmark") }
                    .buttonStyle(RoundButtonStyle(size: 46, background: Color.black.opacity(0.35)))
                    .accessibilityLabel("Späť na Domov")
            }
            .frame(height: 46)
            .padding(.leading, 20 + place.side)
            .padding(.trailing, 16 + place.side)
            PlatformBar(side: place.side)
        }
        .padding(.top, place.top - 2)
    }

    private var heading: String {
        Genres.find(model.genre, isMovie: model.isMovie)?.name
            ?? (model.until.map { "Stihnem do " + TimeLimit.text($0) } ?? (model.isMovie ? "Všetky filmy" : "Všetky seriály"))
    }

    private func stage(_ item: StageItem) -> some View {
        let title = item.title
        let info = StageStore.shared.entry(title).info(title)
        return ZStack(alignment: .bottomLeading) {
            StagePicture(title: title, use: place.use(height: stageHeight), tint: $tint)
            StageShade(tint: tint, edge: .bottom, stops: [(0, 1), (0.26, 0.84), (0.58, 0)])
            VStack(alignment: .leading, spacing: 11) {
                StageName(name: info.name ?? title.title.name, size: place.isLow ? 30 : 38)
                StageMeta(info: info, isMovie: title.isMovie, chosen: model.genre, size: 15, weight: .medium)
                StageEnd(info: info)
                PhoneButtons(title: title.title, play: "Prehrať", size: 50, onPlay: { actions.play(item) }, onDetail: { actions.open(item) })
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 20 + place.side)
            .padding(.bottom, 6)
        }
        .frame(height: stageHeight)
        .contentShape(Rectangle())
        .onTapGesture { actions.open(item) }
        .background {
            GeometryReader { geo in
                let limit = place.top + 220
                Color.clear.onChange(of: geo.frame(in: .global).maxY < limit, initial: true) { _, now in
                    withAnimation(.easeOut(duration: 0.2)) { isScrolled = now }
                }
            }
        }
    }

    private var sorts: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DiscoverModel.Sort.allCases) { s in
                    tab(s.shortLabel, isSelected: model.sort == s) { await model.setSort(s) }
                }
                Button(UntilDialog.label(model.until)) { picksTime = true }
                    .buttonStyle(PillButtonStyle(isSelected: model.until != nil))
                    .untilDialog(isPresented: $picksTime, keepsList: true)
                tab("SK › CZ › EN", isSelected: model.languageOrder) { await model.setLanguageOrder(!model.languageOrder) }
                TypeSwitch(movies: model.isMovie) { movies in Task { await model.setType(movies) } }
            }
            .padding(.horizontal, 16 + place.side)
        }
    }

    private func tab(_ name: String, isSelected: Bool, action: @escaping () async -> Void) -> some View {
        Button(name) { Task { await action() } }
            .buttonStyle(PillButtonStyle(isSelected: isSelected))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Rozpozerané filmy, ktoré sa do zvoleného času dajú dopozerať.
    @ViewBuilder private var unfinished: some View {
        let items = model.until.map { TimeLimit.unfinished(resume, until: $0) } ?? []
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Stihnete dopozerať").font(.headline).foregroundStyle(.white).padding(.horizontal, 20 + place.side)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(items) { r in
                            let item = StageItem.resume(r)
                            Button { actions.play(item) } label: {
                                WideCard(title: item.title, size: CGSize(width: 190, height: 107), progress: r.fraction, asks: true, showsMarks: false)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Pokračovať v pozeraní")
                        }
                    }
                    .padding(.horizontal, 16 + place.side)
                }
            }
        }
    }

    /// Prvý film je už na veľkom obrázku.
    private var posters: some View {
        VStack(spacing: 20) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                ForEach(model.results.dropFirst()) { t in poster(t) }
            }
            if model.loading { ProgressView() }
            if let error = model.error { failure(error) }
        }
        .padding(.horizontal, 16 + place.side)
    }

    private func poster(_ t: TMDBItem) -> some View {
        let title = PosterTitle(t, isMovie: model.isMovie)
        return TitleButton(title: title, action: { actions.open(.film(t, isMovie: model.isMovie)) }) {
            PosterFace(title: title, marks: watchlist.marks(for: title), showsRating: true)
                .aspectRatio(2 / 3, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .onAppear { model.loadMoreIfNeeded(current: t) }
    }

    @ViewBuilder private var state: some View {
        Group {
            if let error = model.error {
                failure(error)
            } else if model.loading {
                ProgressView()
            } else {
                Text("Nič sa nenašlo. Skús zmeniť filtre.").foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
        .padding(.horizontal, 20)
    }

    private func failure(_ error: String) -> some View {
        VStack(spacing: 14) {
            Text(error).font(.callout).multilineTextAlignment(.center).foregroundStyle(.white)
            Button("Skúsiť znova") { Task { await model.retry() } }.buttonStyle(PillButtonStyle(isSelected: true))
        }
    }
}

/// Prepínač „Filmy | Seriály“.
private struct TypeSwitch: View {
    let movies: Bool
    let onChange: (Bool) -> Void

    var body: some View {
        HStack(spacing: 0) {
            part("Filmy", true)
            part("Seriály", false)
        }
        .padding(3)
        .background(Color(red: 0.05, green: 0.04, blue: 0.05).opacity(0.44), in: Capsule())
    }

    private func part(_ name: String, _ value: Bool) -> some View {
        Button { if value != movies { onChange(value) } } label: {
            Text(name)
                .font(.system(size: 15, weight: .semibold))
                .fixedSize()
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(Color.white.opacity(value == movies ? 0.26 : 0), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(value == movies ? .isSelected : [])
    }
}

// MARK: - Výber žánru

/// Žánre ako dlaždice s obrázkom. Zvolí sa vždy len jeden.
private struct GenrePicker: View {
    /// Titul, ktorého rozmazaný obrázok je v pozadí.
    let background: StageTitle?

    @EnvironmentObject private var model: DiscoverModel
    @EnvironmentObject private var tmdb: TMDBStore
    @Environment(\.dismiss) private var dismiss
    @State private var movies: Bool
    @State private var tint = StageTint.neutral

    init(background: StageTitle?, movies: Bool) {
        self.background = background
        _movies = State(initialValue: movies)
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Text("Žánre").font(.system(size: 32, weight: .heavy))
                Spacer(minLength: 0)
                TypeSwitch(movies: movies) { value in withAnimation { movies = value } }
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(RoundButtonStyle(size: 46, background: Color.black.opacity(0.35)))
                    .accessibilityLabel("Zavrieť")
            }
            .padding(.leading, 20)
            .padding(.trailing, 16)
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                    GenreTile(name: "Všetky žánre", urls: collage, isSelected: isCurrent && model.genre == nil) { pick(nil) }
                    ForEach(Genres.all(isMovie: movies)) { g in
                        GenreTile(name: g.name, urls: [GenrePictures.shared.url(g.id, isMovie: movies)].compactMap { $0 },
                                  isSelected: isCurrent && model.genre == g.id) { pick(g.id) }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 20)
            }
        }
        .foregroundStyle(.white)
        .padding(.top, 5)
        .background {
            ZStack {
                tint.color
                StagePicture(title: background, use: .page, tint: $tint).blur(radius: 34)
                tint.color.opacity(0.72)
            }
            .ignoresSafeArea()
        }
        .task(id: movies) { await GenrePictures.shared.load(isMovie: movies, credential: tmdb.credential) }
    }

    /// Je zobrazený zoznam toho istého druhu, takže niektorý žáner je zvolený.
    private var isCurrent: Bool { model.isList && model.isMovie == movies }

    private var collage: [URL] {
        Array(Genres.all(isMovie: movies).compactMap { GenrePictures.shared.url($0.id, isMovie: movies) }.prefix(4))
    }

    private func pick(_ genre: Int?) {
        dismiss()
        Task { await model.pick(genre: genre, movies: movies) }
    }
}

private struct GenreTile: View {
    let name: String
    /// Jeden obrázok, pri všetkých žánroch koláž.
    let urls: [URL]
    let isSelected: Bool
    let action: () -> Void
    @State private var pictures: [Picture] = []

    private static let height: CGFloat = 94

    var body: some View {
        let tint = pictures.first?.tint ?? .neutral
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                Color.white.opacity(0.08)
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        ForEach(pictures, id: \.url) { p in
                            Image(uiImage: p.image)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: geo.size.width / CGFloat(pictures.count), height: geo.size.height)
                                .clipped()
                        }
                    }
                }
                StageShade(tint: tint, edge: .bottom, stops: [(0, 0.95), (0.34, 0.6), (0.78, 0)])
                Text(name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 13)
                    .padding(.bottom, 11)
            }
            .frame(height: Self.height)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay {
                if isSelected { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white, lineWidth: 3) }
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Color.ink)
                        .frame(width: 24, height: 24)
                        .background(Color.white, in: Circle())
                        .padding(10)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .task(id: urls) {
            var found: [Picture] = []
            for url in urls {
                if let p = await PictureStore.shared.first(of: [url], height: Self.height * 3) { found.append(p) }
            }
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { pictures = found } }
        }
    }
}

// MARK: - Katalógy addonov

private struct PhoneCatalogs: View {
    @EnvironmentObject private var addons: AddonStore
    @EnvironmentObject private var catalogs: CatalogRowsModel
    @State private var opened: MetaItem?
    @State private var openedCatalog: CatalogRow?
    @State private var edits = false

    var body: some View {
        let sources = addons.homeCatalogs
        let rows = catalogs.rows(sources)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(rows) { row in
                    CatalogRowView(row: row, onOpen: { opened = $0 }, onAll: { openedCatalog = row })
                }
                if catalogs.isLoading(sources) {
                    ProgressView(rows.isEmpty ? "Načítavam…" : "Načítavam ďalšie…").frame(maxWidth: .infinity).padding(.vertical, 60)
                } else if rows.isEmpty {
                    Text(sources.isEmpty ? "Všetky zoznamy sú skryté. Vrátite ich cez Upraviť." : "Katalógy sa nepodarilo načítať. Skontroluj internet.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
        }
        .navigationTitle("Zoznamy")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Upraviť") { edits = true } }
        }
        .navigationDestination(isPresented: $edits) { HomeListsView() }
        .navigationDestination(item: $opened) { DetailView(item: $0) }
        .navigationDestination(item: $openedCatalog) { CatalogListView(row: $0) }
        .task(id: addons.homeCatalogs.map(\.id)) { await catalogs.load(addons.homeCatalogs) }
    }
}
#endif
