#if os(tvOS)
import SwiftUI
import Observation

/// Rozmery Domova v bodoch; obrazovka telky má vždy 1920 × 1080.
private enum Place {
    static let height: CGFloat = 1080
    static let edge: CGFloat = 90
    static let platforms: CGFloat = 51
    static let genres: CGFloat = 129
    static let bar: CGFloat = 69
    /// Kde sa začínajú riadky, aký je jeden vysoký a kde sa končí text nad nimi. Pod zvoleným vidno kúsok ďalšieho.
    static let rows: CGFloat = 716
    static let row: CGFloat = 306
    static let view = height - rows
    static let text: CGFloat = 687
    static let card = CGSize(width: 300, height: 168)
    /// To isté pri zvolenom žánri alebo platforme.
    static let sorts: CGFloat = 618
    static let listText: CGFloat = 597
    static let poster = CGSize(width: 210, height: 315)
}

/// Titul na veľkom obrázku. Mení sa s kartou, na ktorej je výber.
@MainActor @Observable
final class TVStage {
    private(set) var item: StageItem?
    /// Riadok, z ktorého titul je.
    private(set) var row: String?
    /// Po spustení appky má byť výber na prvej karte, nie hore na platformách.
    @ObservationIgnored var isStarted = false
    @ObservationIgnored private var waiting: Task<Void, Never>?

    /// Pri rýchlom prechádzaní sa obrázok nemení pri každej karte, až keď sa výber zastaví.
    func focus(_ item: StageItem, in row: String) {
        waiting?.cancel()
        guard item != self.item || row != self.row else { return }
        waiting = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            if !Task.isCancelled { self?.show(item, in: row) }
        }
    }

    func show(_ item: StageItem?, in row: String?) {
        waiting?.cancel()
        self.item = item
        self.row = row
    }
}

private struct TVRow: Identifiable {
    enum Kind { case cards, discover, note, loading }

    static let discover = "discover"
    static let local = "local"
    static let topics = "topics"
    static let themes = "themes"

    let id: String
    var kind = Kind.cards
    var title = ""
    var note: String?
    var items: [StageItem] = []
    /// Katalóg, z ktorého sú karty.
    var catalog: CatalogRow?
    /// Krátky riadok, ktorého podrobnosti sa oplatí zistiť hneď.
    var asks = false
}

/// Domov na telke: film na celej obrazovke, hore platformy a žánre, dole riadky.
struct TVHome: View {
    let content: HomeContent
    let actions: HomeActions
    /// Slovenské a české filmy.
    @ObservedObject var local: DiscoverModel

    private struct CatalogsKey: Equatable {
        let lists: [String], shown: Bool
    }

    private struct StageKey: Equatable {
        let isList: Bool, own: [String], first: String?
    }

    private static let listRow = "list"

    @EnvironmentObject private var model: DiscoverModel
    @EnvironmentObject private var catalogs: CatalogRowsModel
    @EnvironmentObject private var addons: AddonStore
    @EnvironmentObject private var tmdb: TMDBStore
    @Environment(TVMenu.self) private var menu
    @Environment(TVStage.self) private var stage
    @Environment(WatchlistManager.self) private var watchlist
    /// Katalógy addonov sú až pod objavovaním, načítajú sa, keď sa k nemu výber dostane.
    @State private var wantsCatalogs = false
    /// Zmena presunie výber na prvú platformu alebo na prvý žáner.
    @State private var platformRequest = 0
    @State private var genreRequest = 0

    private var isList: Bool { tmdb.hasCredential && model.isList }

    var body: some View {
        let isList = isList
        let rows = isList ? [] : makeRows()
        ZStack(alignment: .topLeading) {
            TVStageView(stage: stage, chosen: isList ? model.genre : nil, isList: isList, showsWelcome: !tmdb.hasCredential, plan: addons.planNotices.first)
            if isList {
                list
            } else {
                TVRows(rows: rows, stage: stage, actions: actions, local: local) { id in
                    if id == TVRow.discover || !tmdb.hasCredential { wantsCatalogs = true }
                }
            }
            if tmdb.hasCredential { bars }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
        .onExitCommand { back() }
        .task(id: CatalogsKey(lists: addons.homeCatalogs.map(\.id), shown: showsCatalogs)) {
            if showsCatalogs { await catalogs.load(addons.homeCatalogs) }
        }
        .onChange(of: StageKey(isList: isList, own: ownIDs, first: model.results.first.map { "\(model.isMovie) \($0.id)" }), initial: true) { _, _ in
            keepStage(rows)
        }
    }

    // MARK: Platformy a žánre

    private var bars: some View {
        ZStack(alignment: .topLeading) {
            TVBar(items: [TVBar.Item(id: TVBar.all, name: "Všetky")] + DiscoverModel.platforms.map { TVBar.Item(id: $0.id, name: $0.name) },
                  selected: model.provider ?? TVBar.all, request: platformRequest) { id in
                // Druhé stlačenie zvolenej platformy ju zruší.
                let new = id == TVBar.all || id == model.provider ? nil : id
                Task { await model.setProvider(new) }
            }
            .frame(width: 1420, alignment: .leading)
            .padding(.top, Place.platforms)

            TVBar(fades: true, items: [TVBar.Item(id: TVBar.all, name: "Všetky žánre")] + Genres.all(isMovie: model.isMovie).map { TVBar.Item(id: $0.id, name: $0.name) },
                  selected: model.genre ?? TVBar.all, request: genreRequest) { id in
                let new = id == TVBar.all || id == model.genre ? nil : id
                Task { await model.setGenre(new) }
            }
            .padding(.top, Place.genres)
        }
    }

    // MARK: Riadky

    private var showsCatalogs: Bool { wantsCatalogs || !tmdb.hasCredential }

    private func makeRows() -> [TVRow] {
        var rows: [TVRow] = []
        if !content.resume.isEmpty {
            rows.append(TVRow(id: "resume", title: "Pokračovať v pozeraní", items: content.resume.map(StageItem.resume), asks: true))
        }
        if !content.episodes.isEmpty {
            rows.append(TVRow(id: "episodes", title: "Nové časti", items: content.episodes.map(StageItem.episode), asks: true))
        }
        if !content.dubbed.isEmpty {
            rows.append(TVRow(id: "dubbed", title: "Pribudol dabing", items: content.dubbed.map(StageItem.dubbed), asks: true))
        }
        if tmdb.hasCredential {
            let isMovie = model.isMovie
            rows.append(TVRow(id: TVRow.discover, kind: .discover, items: model.results.map { StageItem.film($0, isMovie: isMovie) }))
            rows.append(TVRow(id: TVRow.local, kind: .discover, title: FilmTopic.local.title, items: local.results.map { StageItem.film($0, isMovie: true) }))
            rows.append(TVRow(id: TVRow.topics, title: "Filmy podľa témy", items: FilmTopic.all.map(StageItem.topic)))
        } else {
            rows.append(TVRow(id: "key", kind: .note, title: "Na objavovanie treba TMDB kľúč.", note: "Zadaj ho v Nastaveniach, v sekcii TMDB."))
        }
        rows.append(TVRow(id: TVRow.themes, title: "Výbery", items: content.themes.map(StageItem.theme)))
        guard showsCatalogs else { return rows }
        let sources = addons.homeCatalogs
        let found = catalogs.rows(sources)
        rows += found.map { c in
            TVRow(id: c.id, title: c.title, items: watchlist.unwatched(c.items, if: !addons.layout.showsWatched).prefix(30).map(StageItem.addon), catalog: c)
        }
        if catalogs.isLoading(sources) {
            rows.append(TVRow(id: "loading", kind: .loading, title: found.isEmpty ? "Načítavam katalógy…" : "Načítavam ďalšie…"))
        } else if found.isEmpty && !sources.isEmpty {
            rows.append(TVRow(id: "none", kind: .note, title: "Katalógy sa nepodarilo načítať. Skontroluj internet."))
        }
        return rows
    }

    // MARK: Filmy v žánri

    private var list: some View {
        VStack(alignment: .leading, spacing: 7) {
            TVSorts()
            let unfinished = model.until.map { TimeLimit.unfinished(content.resume, until: $0) } ?? []
            if model.results.isEmpty && unfinished.isEmpty {
                TVListState()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, Place.edge)
                    .frame(height: 300)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 27) {
                        ForEach(unfinished) { r in
                            let item = StageItem.resume(r)
                            TVPoster(title: item.title.title, progress: r.fraction, onFocus: { stage.focus(item, in: Self.listRow) }) { actions.play(item) }
                        }
                        ForEach(model.results) { t in poster(t) }
                        if model.error != nil { TVEndCard(again: model, size: Place.poster, scale: 1.127) }
                    }
                    .frame(height: 356)
                }
                .contentMargins(.horizontal, Place.edge, for: .scrollContent)
                .scrollClipDisabled()
                .focusSection()
                // Iný výber sa ukazuje od začiatku.
                .id("\(model.isMovie) \(model.provider ?? 0) \(model.genre ?? 0) \(model.sort.rawValue) \(model.languageOrder) \(model.until?.timeIntervalSince1970 ?? 0)")
            }
        }
        .padding(.top, Place.sorts)
    }

    private func poster(_ t: TMDBItem) -> some View {
        let item = StageItem.film(t, isMovie: model.isMovie)
        return TVPoster(title: PosterTitle(t, isMovie: model.isMovie), onFocus: { stage.focus(item, in: Self.listRow) }) { actions.open(item) }
            .onAppear { model.loadMoreIfNeeded(current: t) }
    }

    // MARK: Veľký obrázok a tlačidlo Späť

    private var ownIDs: [String] {
        content.resume.map(\.id) + content.episodes.map(\.id) + content.dubbed.map(\.id)
    }

    /// Titul, ktorý už na obrazovke nie je, nahradí prvý, ktorý na nej je.
    private func keepStage(_ rows: [TVRow]) {
        if isList {
            if let t = model.results.first { stage.show(.film(t, isMovie: model.isMovie), in: Self.listRow) }
            return
        }
        if let item = stage.item, let row = rows.first(where: { $0.id == stage.row }), row.items.contains(where: { $0.id == item.id }) { return }
        guard let row = rows.first(where: { !$0.items.isEmpty }), let first = row.items.first else {
            if stage.row == Self.listRow { stage.show(nil, in: nil) }
            return
        }
        // Po odstránení titulu sa výber presunie sám a obrázok má ísť s ním.
        if stage.item == nil || stage.row == Self.listRow { stage.show(first, in: row.id) } else { stage.focus(first, in: row.id) }
    }

    /// O krok späť: najprv zruší žáner alebo platformu, potom prejde do ponuky.
    private func back() {
        guard isList else { return menu.takeFocus() }
        if model.genre != nil { genreRequest += 1 } else { platformRequest += 1 }
        Task { await model.close() }
    }
}

// MARK: - Veľký obrázok

private struct TVStageView: View {
    let stage: TVStage
    let chosen: Int?
    let isList: Bool
    let showsWelcome: Bool
    let plan: PlanNotice?
    @State private var tint = StageTint.neutral

    var body: some View {
        let item = stage.item
        let title = item?.title
        ZStack(alignment: .bottomLeading) {
            tint.color
            StagePicture(title: title, use: .screen, tint: $tint)
            StageShade(tint: tint, edge: .leading, stops: [(0, 0.86), (0.26, 0.74), (0.44, 0.46), (0.58, 0.12), (0.68, 0)])
            StageShade(tint: tint, edge: .bottom, stops: [(0, 0.94), (0.3, 0.76), (0.6, 0)])
            StageShade(tint: tint, edge: .top, stops: [(0, 0.86), (0.11, 0.78), (0.18, 0.68), (0.27, 0.34), (0.35, 0.09), (0.41, 0)])
            Group {
                if case .theme(let t)? = item {
                    TVListText(title: t.theme.title, line: [t.theme.note, t.caption].compactMap { $0 }.joined(separator: "  ·  "), text: t.names)
                        .id(t.id)
                        .transition(.opacity)
                } else if case .topic(let t)? = item {
                    TVListText(title: t.title, line: "Obľúbené, najlepšie hodnotené aj najnovšie filmy", text: t.text)
                        .id(item?.id)
                        .transition(.opacity)
                } else if let title {
                    TVStageText(title: title, chosen: chosen, lines: isList ? 2 : 3)
                        .id(title.id)
                        .transition(.opacity)
                } else if showsWelcome {
                    welcome
                }
            }
            .padding(.leading, Place.edge)
            .padding(.bottom, Place.height - (isList ? Place.listText : Place.text))
            if !isList {
                VStack(alignment: .trailing, spacing: 18) {
                    if let plan { pill(plan.title + ", \(plan.advice)", "calendar.badge.exclamationmark").foregroundStyle(Color.gold) }
                    if let item { pill(hint(item), "info.circle") }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, Place.edge)
                .padding(.bottom, Place.height - Place.text)
            }
        }
        .foregroundStyle(.white)
        .animation(.easeInOut(duration: 0.3), value: item?.id)
        .animation(.easeInOut(duration: 0.3), value: isList)
    }

    private func pill(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 27, weight: .semibold))
            .padding(.leading, 27).padding(.trailing, 33)
            .frame(height: 69)
            .background(Color(red: 0.08, green: 0.055, blue: 0.05).opacity(0.52), in: Capsule())
    }

    /// Appka po inštalácii, kým nemá čo ukázať.
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Kino").font(.system(size: 105, weight: .heavy))
            Text("Addony a TMDB kľúč sa najľahšie zadávajú na iPhone. Na telku prídu samy cez iCloud.")
                .font(.system(size: 30))
                .frame(width: 810, alignment: .leading)
        }
    }

    private func hint(_ item: StageItem) -> String {
        switch item {
        case .resume(let r):
            return "Podržaním otvoríte detail alebo \(r.target.type == "series" ? "seriál" : "film") odstránite"
        case .episode: return "Podržaním časti skryjete"
        case .dubbed: return "Podržaním film skryjete"
        case .film: return "Podržaním uložíte do zoznamu"
        case .addon: return "Podržaním otvoríte celý zoznam"
        case .theme(let t): return t.theme.isOrdered ? "Filmy sú v správnom poradí" : "Stlačením otvoríte celý výber"
        case .topic: return "Stlačením otvoríte všetky filmy"
        }
    }
}

private struct TVStageText: View {
    let title: StageTitle
    let chosen: Int?
    let lines: Int

    var body: some View {
        let info = StageStore.shared.entry(title).info(title)
        VStack(alignment: .leading, spacing: 18) {
            StageName(name: info.name ?? title.title.name, size: 105)
            StageMeta(info: info, isMovie: title.isMovie, chosen: chosen, size: 28)
            StageEnd(info: info, size: 28)
            if let overview = info.overview {
                Text(overview)
                    .font(.system(size: 30))
                    .lineSpacing(5)
                    .lineLimit(lines)
                    .foregroundStyle(.white.opacity(0.95))
                    .frame(width: 810, alignment: .leading)
            }
        }
        .frame(width: 1050, alignment: .leading)
    }
}

/// Tematický výber alebo téma na veľkom obrázku.
private struct TVListText: View {
    let title: String
    let line: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StageName(name: title, size: 105)
            Text(line).font(.system(size: 28, weight: .semibold))
            Text(text)
                .font(.system(size: 30))
                .lineSpacing(5)
                .lineLimit(3)
                .foregroundStyle(.white.opacity(0.95))
                .frame(width: 810, alignment: .leading)
        }
        .frame(width: 1050, alignment: .leading)
    }
}

// MARK: - Riadky

/// Riadky posúva systém podľa toho, kde je výber; tu sa len určí, že sa zastaví na začiatku riadka.
private struct RowSnap: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        // Nech systém kartu ukáže akokoľvek, jej riadok je v strede. Keby rozhodoval smer, preskočil by aj pri pohybe do strán.
        let middle = target.rect.minY + Place.view / 2
        target.rect.origin.y = max((middle / Place.row).rounded(.down), 0) * Place.row
    }
}

/// Karta, na ktorej bol v riadku výber naposledy. Trieda, aby sa pri každom pohybe nič neprekresľovalo.
@MainActor
private final class TVRowMemory {
    var last: [String: String] = [:]
}

private struct TVRows: View {
    let rows: [TVRow]
    let stage: TVStage
    let actions: HomeActions
    let local: DiscoverModel
    let onRow: (String) -> Void
    @EnvironmentObject private var model: DiscoverModel
    @State private var current: String?
    @State private var memory = TVRowMemory()
    @State private var scrolled = ScrollSpot()

    private struct Spot: Equatable {
        let id: String?, index: Int
    }

    private static let space = "rows"

    var body: some View {
        let at = rows.firstIndex { $0.id == current } ?? 0
        let first = rows.first { $0.kind == .cards || $0.kind == .discover }?.id
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                // Nie LazyVStack: riadok, ktorý ešte nevznikol, by výber preskočil. Vzdialené sú preto len prázdne miesto.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                        Group {
                            if abs(i - at) <= 2 {
                                row(r, isFirst: r.id == first, isDimmed: current != nil && i != at)
                                    .environmentObject(r.id == TVRow.local ? local : model)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(height: Place.row, alignment: .topLeading)
                    }
                }
                // Aj posledný riadok sa musí dať posunúť na začiatok.
                .padding(.bottom, Place.view - Place.row)
                .tracksScroll(scrolled, in: Self.space)
            }
            .coordinateSpace(.named(Self.space))
            .scrollTargetBehavior(RowSnap())
            .onChange(of: Spot(id: current, index: at)) { old, new in
                guard let id = new.id else { return }
                // Nad riadkom pribudol alebo zmizol iný; ten, na ktorom je výber, má ostať na mieste.
                if old.id == id { proxy.scrollTo(id, anchor: .top) } else { onRow(id) }
            }
            .task(id: Spot(id: current, index: at)) {
                guard let current else { return }
                await scrolled.settle(at: CGFloat(at) * Place.row) {
                    withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(current, anchor: .top) }
                }
            }
        }
        .frame(height: Place.view)
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 18)
                Color.black
            }
        }
        .padding(.top, Place.rows)
        .task {
            // Na prvú kartu sa výber dáva len krátko po otvorení appky, potom ostáva tam, kam ho dal človek.
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if !Task.isCancelled { stage.isStarted = true }
        }
    }

    @ViewBuilder private func row(_ r: TVRow, isFirst: Bool, isDimmed: Bool) -> some View {
        let onFocus = { if current != r.id { current = r.id } }
        VStack(alignment: .leading, spacing: 0) {
            if r.id == TVRow.local {
                TVLocalSorts(title: r.title, onAll: { actions.openTopic(.local) }, onFocus: onFocus).padding(.top, 10).frame(height: 78, alignment: .top)
            } else if r.kind == .discover {
                TVSorts(onFocus: onFocus).padding(.top, 10).frame(height: 78, alignment: .top)
            } else {
                heading(r, isDimmed: isDimmed)
            }
            switch r.kind {
            case .cards, .discover:
                TVCards(row: r, isFirst: isFirst, stage: stage, memory: memory, actions: actions, onFocus: onFocus)
            case .loading:
                ProgressView().padding(.leading, Place.edge).padding(.top, 40)
            case .note:
                if let note = r.note {
                    Text(note).font(.system(size: 28)).foregroundStyle(.white.opacity(0.8)).padding(.leading, Place.edge)
                }
            }
        }
    }

    private func heading(_ r: TVRow, isDimmed: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 21) {
            Text(r.title).font(.system(size: 32, weight: .bold)).lineLimit(1)
            TVRowNote(row: r.id, stage: stage)
        }
        .foregroundStyle(.white)
        .opacity(isDimmed ? 0.75 : 1)
        .padding(.leading, Place.edge)
        .padding(.top, 19)
        .frame(height: 78, alignment: .topLeading)
    }
}

/// Vedľa nadpisu: „ostáva 48 min“ pri titule, ktorý je na veľkom obrázku.
private struct TVRowNote: View {
    let row: String
    let stage: TVStage

    var body: some View {
        if stage.row == row, let note = stage.item?.note {
            Text(note).font(.system(size: 27)).foregroundStyle(.white.opacity(0.84)).lineLimit(1)
        }
    }
}

/// Karty jedného riadka.
private struct TVCards: View {
    let row: TVRow
    /// Na prvej karte prvého riadka je výber po spustení appky.
    let isFirst: Bool
    let stage: TVStage
    let memory: TVRowMemory
    let actions: HomeActions
    let onFocus: () -> Void

    @EnvironmentObject private var model: DiscoverModel
    @FocusState private var focused: String?
    @State private var isPlaced = false

    var body: some View {
        if row.items.isEmpty {
            TVListState().padding(.leading, Place.edge).frame(height: 200)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 40) {
                        ForEach(row.items) { item in
                            // V dlhých riadkoch by sledovanie výberu na každej karte telku spomaľovalo.
                            if row.asks || item.id == row.items.first?.id {
                                card(item).focused($focused, equals: item.id)
                            } else {
                                card(item)
                            }
                        }
                        if let c = row.catalog {
                            TVEndCard(name: "Celý zoznam", icon: "square.grid.2x2", size: Place.card, onFocus: onFocus) { actions.openCatalog(c) }
                        } else if row.kind == .discover, model.error != nil {
                            TVEndCard(again: model, size: Place.card, onFocus: onFocus)
                        }
                    }
                    .frame(height: 214)
                }
                .contentMargins(.horizontal, Place.edge, for: .scrollContent)
                .scrollClipDisabled()
                .defaultFocus($focused, isFirst && !stage.isStarted ? row.items.first?.id : nil)
                .focusSection()
                .onAppear {
                    // Vzdialený riadok medzitým zanikol; nech pokračuje tam, kde sa v ňom skončilo.
                    if !isPlaced, let last = memory.last[row.id], last != row.items.first?.id { proxy.scrollTo(last, anchor: .center) }
                    isPlaced = true
                }
                .task { await start() }
            }
        }
    }

    /// Systém po otvorení appky ešte sám hľadá, kde má výber byť, a jediná žiadosť by sa mu mohla stratiť.
    private func start() async {
        for wait in [150, 250, 400, 600] {
            guard isFirst, !stage.isStarted, let id = row.items.first?.id else { return }
            try? await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000)
            if Task.isCancelled { return }
            if focused != nil { break }
            focused = id
        }
        stage.isStarted = true
    }

    private func card(_ item: StageItem) -> some View {
        button(item, item.title)
            .buttonStyle(TVCardStyle(scale: 1.17) {
                onFocus()
                memory.last[row.id] = item.id
                stage.focus(item, in: row.id)
            })
            .onAppear {
                if row.kind == .discover, case .film(let t, _) = item { model.loadMoreIfNeeded(current: t) }
            }
    }

    @ViewBuilder private func button(_ item: StageItem, _ title: StageTitle) -> some View {
        let detail = HoldItem(name: "Detail", icon: "info.circle") { actions.open(item) }
        switch item {
        case .resume:
            HoldButton(name: title.title.name, menu: [
                HoldItem(name: "Prehrať", icon: "play.fill") { actions.play(item) },
                detail,
                HoldItem(name: "Odstrániť z pokračovania", icon: "xmark.circle", isDestructive: true) { remove(item) },
            ], action: { actions.play(item) }) { face(item, title) }
        case .episode:
            HoldButton(name: title.title.name, menu: [
                detail, HoldItem(name: "Skryť tieto časti", icon: "eye.slash", isDestructive: true) { remove(item) },
            ], action: { actions.open(item) }) { face(item, title) }
        case .dubbed:
            HoldButton(name: title.title.name, menu: [
                detail, HoldItem(name: "Skryť", icon: "eye.slash", isDestructive: true) { remove(item) },
            ], action: { actions.open(item) }) { face(item, title) }
        case .theme, .topic:
            Button { actions.open(item) } label: { face(item, title) }
        case .film, .addon:
            TitleButton(title: title.title, onAll: row.catalog.map { c in { actions.openCatalog(c) } },
                        action: { actions.open(item) }) { face(item, title) }
        }
    }

    private func face(_ item: StageItem, _ title: StageTitle) -> some View {
        WideCard(title: title, size: Place.card, progress: item.progress, asks: row.asks, hidesName: true, showsMarks: !row.asks && row.id != TVRow.themes && row.id != TVRow.topics)
    }

    /// Výber prejde na susednú kartu; systém by ho mohol dať aj do iného riadka.
    private func remove(_ item: StageItem) {
        let i = row.items.firstIndex { $0.id == item.id } ?? 0
        let rest = row.items.filter { $0.id != item.id }
        actions.remove(item)
        guard !rest.isEmpty else { return }
        let next = rest[min(i, rest.count - 1)].id
        Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            focused = next
        }
    }
}

/// Posledná karta riadka: celý zoznam alebo nové načítanie.
private struct TVEndCard: View {
    let name: String
    let icon: String
    let size: CGSize
    var scale: CGFloat = 1.17
    var onFocus: () -> Void = {}
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 40))
                Text(name).font(.system(size: 25, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(width: size.width, height: size.height)
            .background(Color.white.opacity(0.12))
        }
        .buttonStyle(TVCardStyle(scale: scale, onFocus: onFocus))
    }
}

extension TVEndCard {
    /// Ďalšie filmy sa nepodarilo načítať.
    init(again model: DiscoverModel, size: CGSize, scale: CGFloat = 1.17, onFocus: @escaping () -> Void = {}) {
        self.init(name: "Skúsiť znova", icon: "arrow.clockwise", size: size, scale: scale, onFocus: onFocus) { Task { await model.retry() } }
    }
}

/// Karta na telke: zvolená sa zväčší, dostane biely rám a tieň.
struct TVCardStyle: ButtonStyle {
    let scale: CGFloat
    var radius: CGFloat = 21
    var onFocus: () -> Void = {}
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius + 5)
                    .strokeBorder(Color.white, lineWidth: 5)
                    .padding(-5)
                    .opacity(focused ? 1 : 0)
            }
            .scaleEffect(focused ? (configuration.isPressed ? scale * 0.97 : scale) : 1)
            .shadow(color: .black.opacity(focused ? 0.6 : 0), radius: 28, y: 20)
            .animation(.easeOut(duration: 0.18), value: focused)
            .onChange(of: focused, initial: true) { _, now in if now { onFocus() } }
    }
}

/// Plagát v žánri. Čo je to za film, povie veľký obrázok.
private struct TVPoster: View {
    let title: PosterTitle
    /// Rozpozeraný film.
    var progress: Double? = nil
    let onFocus: () -> Void
    let onOpen: () -> Void
    @Environment(WatchlistManager.self) private var watchlist

    var body: some View {
        TitleButton(title: title, action: onOpen) {
            PosterFace(title: title, marks: watchlist.marks(for: title))
                .frame(width: Place.poster.width, height: Place.poster.height)
                .overlay(alignment: .bottom) {
                    if let progress { ProgressLine(value: progress, height: 9).padding(16) }
                }
        }
        .buttonStyle(TVCardStyle(scale: 1.127, onFocus: onFocus))
    }
}

/// Namiesto filmov, kým sa načítavajú alebo keď žiadne nie sú.
private struct TVListState: View {
    @EnvironmentObject private var model: DiscoverModel

    var body: some View {
        if let error = model.error {
            HStack(spacing: 30) {
                Text(error).font(.system(size: 28)).foregroundStyle(.white)
                Button("Skúsiť znova") { Task { await model.retry() } }
                    .buttonStyle(TVTextButtonStyle(isSelected: true))
            }
        } else if model.loading || !model.isLoaded {
            ProgressView()
        } else {
            Text("Nič sa nenašlo. Skús zmeniť filtre.").font(.system(size: 28)).foregroundStyle(.white.opacity(0.85))
        }
    }
}

// MARK: - Textové tlačidlá

/// Tlačidlo ako názov platformy: biele je to, na ktorom je výber, priesvitné to, ktoré je zvolené.
struct TVTextButtonStyle: ButtonStyle {
    let isSelected: Bool
    var size: CGFloat = 28.5
    var height: CGFloat = 69
    var inset: CGFloat = 22
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(focused ? Color.ink : Color.white.opacity(isSelected ? 1 : 0.94))
            .padding(.horizontal, inset)
            .frame(height: height)
            .background(focused ? Color.white : Color.white.opacity(isSelected ? 0.22 : 0), in: Capsule())
            .scaleEffect(focused ? 1.06 : 1)
            .shadow(color: .black.opacity(focused ? 0.45 : 0), radius: 20, y: 12)
            .animation(.easeOut(duration: 0.15), value: focused)
    }
}

/// Riadok tlačidiel cez celú šírku. Platformy a žánre vyzerajú aj fungujú rovnako.
private struct TVBar: View {
    struct Item: Identifiable, Hashable {
        let id: Int
        let name: String
    }

    /// Prvá položka: všetky platformy alebo všetky žánre.
    static let all = 0

    /// Na okrajoch zmizne do stratena, aby bolo vidieť, že pokračuje.
    var fades = false
    let items: [Item]
    let selected: Int
    /// Zmena presunie výber na prvú položku.
    let request: Int
    let onPick: (Int) -> Void
    @FocusState private var focused: Int?
    /// Výber sem presúva tlačidlo Späť, nie prechod ovládačom.
    @State private var isAsked = false
    @State private var left = Date.distantPast

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(items) { i in
                        Button(i.name) { onPick(i.id) }
                            .buttonStyle(TVTextButtonStyle(isSelected: i.id == selected))
                            .focused($focused, equals: i.id)
                            .accessibilityAddTraits(i.id == selected ? .isSelected : [])
                    }
                }
                .frame(height: Place.bar)
            }
            // Pri okraji ostane vidno, že riadok pokračuje.
            .contentMargins(.leading, Place.edge, for: .scrollContent)
            .contentMargins(.trailing, fades ? 170 : 0, for: .scrollContent)
            .scrollClipDisabled()
            .onChange(of: selected, initial: true) { _, id in
                if id != Self.all && focused == nil { proxy.scrollTo(id, anchor: .center) }
            }
        }
        .frame(height: Place.bar)
        .mask {
            // Zväčšené tlačidlo a jeho tieň sú vyššie než riadok.
            Group {
                if fades { Self.fade } else { Color.black.padding(.horizontal, -50) }
            }
            .padding(.vertical, -50)
        }
        .focusSection()
        .onChange(of: request) { _, _ in
            isAsked = true
            focused = Self.all
        }
        .onChange(of: focused) { old, now in
            guard now != nil else { return left = Date() }
            // Keď je niečo zvolené, výber prichádza naň; systém ho dá na najbližšie tlačidlo.
            if old == nil, !isAsked, selected != Self.all, now != selected, Date().timeIntervalSince(left) > 0.15 { focused = selected }
            isAsked = false
        }
    }

    private static let fade = LinearGradient(stops: [
        Gradient.Stop(color: .clear, location: 0.02), Gradient.Stop(color: .black, location: 0.041),
        Gradient.Stop(color: .black, location: 0.925), Gradient.Stop(color: .clear, location: 0.995),
    ], startPoint: .leading, endPoint: .trailing)
}

/// Nadpis slovenských a českých filmov, ich zoradenie a celý zoznam.
private struct TVLocalSorts: View {
    let title: String
    let onAll: () -> Void
    let onFocus: () -> Void

    private enum Spot: Hashable { case sort(DiscoverModel.Sort), all }

    @EnvironmentObject private var model: DiscoverModel
    @EnvironmentObject private var tmdb: TMDBStore
    @FocusState private var focused: Spot?

    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 32, weight: .bold)).foregroundStyle(.white).lineLimit(1).padding(.trailing, 24)
            ForEach(DiscoverModel.Sort.allCases) { s in
                button(s.label, .sort(s), isSelected: model.sort == s) { Task { await model.setSort(s) } }
            }
            button("Celý zoznam", .all, isSelected: false, action: onAll)
            Spacer()
        }
        .frame(height: 57)
        .focusSection()
        .padding(.horizontal, Place.edge)
        .onChange(of: focused) { _, spot in if spot != nil { onFocus() } }
        // Riadok vznikne, až keď je výber blízko, dovtedy sa na filmy netreba pýtať.
        .onAppear { model.start(tmdb) }
    }

    private func button(_ name: String, _ spot: Spot, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(name, action: action)
            .buttonStyle(TVTextButtonStyle(isSelected: isSelected, size: 27, height: 57, inset: 21))
            .focused($focused, equals: spot)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Triedenie, poradie jazykov a prepínač filmov a seriálov.
private struct TVSorts: View {
    var onFocus: () -> Void = {}

    private enum Spot: Hashable { case sort(DiscoverModel.Sort), language, until, movies, series }
    @State private var picksTime = false

    @EnvironmentObject private var model: DiscoverModel
    @FocusState private var focused: Spot?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(DiscoverModel.Sort.allCases) { s in
                button(s.label, .sort(s), isSelected: model.sort == s) { await model.setSort(s) }
            }
            button("SK › CZ › EN", .language, isSelected: model.languageOrder) { await model.setLanguageOrder(!model.languageOrder) }
            button(UntilDialog.label(model.until), .until, isSelected: model.until != nil) { picksTime = true }
                .untilDialog(isPresented: $picksTime, keepsList: false)
            Spacer()
            HStack(spacing: 0) {
                button("Filmy", .movies, isSelected: model.isMovie) { await model.setType(true) }
                button("Seriály", .series, isSelected: !model.isMovie) { await model.setType(false) }
            }
            .background(Color(red: 0.05, green: 0.04, blue: 0.05).opacity(0.5), in: Capsule())
        }
        .frame(height: 57)
        .focusSection()
        // Text prvého tlačidla je nad okrajom plagátov, bublina kúsok pred ním.
        .padding(.leading, Place.edge - 21)
        .padding(.trailing, Place.edge)
        .onChange(of: focused) { _, spot in if spot != nil { onFocus() } }
    }

    private func button(_ name: String, _ spot: Spot, isSelected: Bool, action: @escaping () async -> Void) -> some View {
        Button(name) { Task { await action() } }
            .buttonStyle(TVTextButtonStyle(isSelected: isSelected, size: 27, height: 57, inset: 21))
            .focused($focused, equals: spot)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
#endif
