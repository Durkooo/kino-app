import Foundation

/// Údaje pri veľkom obrázku. Čo nie je známe, na obrazovke chýba.
struct StageInfo: Codable, Hashable {
    var name: String?
    var year: Int?
    /// 0 až 10, z TMDB alebo z addonu
    var rating: Double?
    /// 0 až 10, z IMDb
    var imdbRating: Double?
    /// Od koľkých rokov; 0 = pre všetkých.
    var age: Int?
    /// V minútach.
    var runtime: Int?
    var seasons: Int?
    /// TMDB ID žánrov, najvýstižnejší prvý.
    var genres: [Int] = []
    /// Žánre z addonu, keď titul na TMDB nie je.
    var addonGenres: [String] = []
    var overview: String?
    /// Obrázok na šírku a na výšku bez nápisov: cesta na TMDB („/abc.jpg“) alebo celá adresa.
    var wide: String?
    var tall: String?
    var poster: String?
    /// Pôvodný jazyk, napr. „en“.
    var language: String?
    var imdb: String?

    /// Chýbajúce údaje doplní z `o`.
    func filled(from o: StageInfo) -> StageInfo {
        StageInfo(name: name ?? o.name, year: year ?? o.year, rating: rating ?? o.rating, imdbRating: imdbRating ?? o.imdbRating, age: age ?? o.age, runtime: runtime ?? o.runtime,
                  seasons: seasons ?? o.seasons, genres: genres.isEmpty ? o.genres : genres,
                  addonGenres: addonGenres.isEmpty ? o.addonGenres : addonGenres, overview: overview ?? o.overview,
                  wide: wide ?? o.wide, tall: tall ?? o.tall, poster: poster ?? o.poster, language: language ?? o.language,
                  imdb: imdb ?? o.imdb)
    }

    /// „2025  ·  2 h 18 min  ·  Sci-fi, Dobrodružný“
    /// - Parameter years: pri seriáli celé obdobie, ak je známe
    func line(isMovie: Bool, years: String? = nil, chosen: Int? = nil, limit: Int = 2) -> String {
        let genre = Genres.line(genres, isMovie: isMovie, chosen: chosen, limit: limit)
            ?? (addonGenres.isEmpty ? nil : addonGenres.prefix(limit).joined(separator: ", "))
        let length = isMovie ? runtime.map(Self.time) : seasons.map { plural($0, "séria", "série", "sérií") }
        return [years ?? year.map(String.init), length, genre].compactMap { $0 }.joined(separator: "  ·  ")
    }

    var ratingText: String? { rating.map(Rating.text) }
    var imdbText: String? { imdbRating.map(Rating.text) }

    /// „2 h 18 min“, „48 min“
    static func time(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    /// Addony píšu dĺžku ako „138 min“ alebo „2h18min“.
    static func minutes(_ text: String?) -> Int? {
        guard let text = text?.lowercased() else { return nil }
        let n = text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        guard let first = n.first else { return nil }
        let total = text.contains("h") && first < 10 ? first * 60 + (n.count > 1 ? n[1] : 0) : first
        return total > 0 && total < 1000 ? total : nil
    }
}

extension StageInfo {
    init(_ t: LocalTitle) {
        self.init(name: t.name, year: t.year, rating: t.rating, age: t.age, runtime: t.runtime, seasons: t.seasons, genres: t.genres,
                  overview: t.overview, wide: t.backdrop, tall: t.portrait, language: t.language, imdb: t.imdb)
    }

    init(_ m: MetaItem) {
        let known = Recommendations.names(id: m.id, name: m.name), isIMDb = m.id.hasPrefix("tt")
        // Titul s IMDb ID má hodnotenie odtiaľ, Sosáč má vlastné.
        let rating = Rating.value(m.imdbRating, isOwn: !isIMDb)
        self.init(name: known.names.first ?? m.name, year: known.year ?? m.releaseInfo.flatMap { Int($0.prefix(4)) },
                  rating: isIMDb ? nil : rating, imdbRating: isIMDb ? rating : nil, runtime: Self.minutes(m.runtime),
                  addonGenres: m.genres ?? [], overview: m.description.flatMap { $0.isEmpty ? nil : $0 }, wide: m.background,
                  poster: m.poster, imdb: isIMDb ? m.id : nil)
    }

    init(_ t: TMDBItem) {
        self.init(name: t.displayName, year: t.year, rating: t.rating, genres: t.genreIds ?? [],
                  overview: t.overview.flatMap { $0.isEmpty ? nil : $0 }, wide: t.backdropPath, poster: t.posterURL, language: t.originalLanguage)
    }
}

/// Titul, ktorý môže byť na veľkom obrázku.
struct StageTitle: Identifiable, Hashable {
    let title: PosterTitle
    /// Čo je známe hneď, bez otázky na internet.
    let base: StageInfo
    /// Titul z addonu alebo z histórie; tie z TMDB ho nemajú.
    var item: MetaItem?

    var id: String { title.id ?? "\(title.isMovie ? "movie" : "tv")-\(title.tmdbID ?? 0)" }
    var isMovie: Bool { title.isMovie }

    init(_ m: MetaItem) {
        title = PosterTitle(m)
        base = StageInfo(m)
        item = m
    }

    init(_ t: TMDBItem, isMovie: Bool) {
        title = PosterTitle(t, isMovie: isMovie)
        base = StageInfo(t)
    }

    enum Use {
        /// Celá obrazovka telky, karta na šírku, celá strana telefónu na výšku.
        case screen, card, page
    }

    /// Adresy obrázka od najlepšej; použije sa prvá, ktorá sa načíta.
    func pictures(_ info: StageInfo, for use: Use) -> [URL] {
        let imdb = info.imdb ?? title.id.flatMap { $0.hasPrefix("tt") ? $0 : nil }
        // Odtiaľ má pozadia aj Cinemeta; pomôže, keď ho TMDB nemá alebo chýba kľúč.
        let spare = imdb.flatMap { URL(string: "https://images.metahub.space/background/medium/\($0)/img") }
        let list: [URL?]
        switch use {
        case .screen: list = [Self.url(info.wide, "w1920_and_h1080_multi_faces"), Self.url(info.wide, "w1280"), spare]
        case .card: list = [Self.url(info.wide, "w780"), spare]
        // Zo širokého obrázka ostane na výšku len úzky pás, preto treba plné rozlíšenie.
        case .page: list = [Self.url(info.tall, "w1280"), Self.url(info.tall, "w780"), Self.url(info.wide, "original"), spare]
        }
        return list.compactMap { $0 }
    }

    /// Plagát vo väčšom rozlíšení, keď iný obrázok nie je.
    func poster(_ info: StageInfo) -> URL? {
        (title.poster ?? info.poster).flatMap { URL(string: $0.replacingOccurrences(of: "/t/p/w342/", with: "/t/p/w780/")) }
    }

    private static func url(_ ref: String?, _ size: String) -> URL? {
        guard let ref, !ref.isEmpty else { return nil }
        return URL(string: ref.hasPrefix("/") ? "https://image.tmdb.org/t/p/\(size)\(ref)" : ref)
    }
}

/// Karta na Domove a strana na iPhone.
enum StageItem: Identifiable, Hashable {
    case resume(ResumeItem)
    case episode(NewEpisodeItem)
    case dubbed(DubbedFilm)
    case film(TMDBItem, isMovie: Bool)
    case addon(MetaItem)
    case theme(ThemeItem)
    case topic(FilmTopic)

    var title: StageTitle {
        switch self {
        case .resume(let r): return StageTitle(r.meta)
        case .episode(let e): return StageTitle(e.meta)
        case .dubbed(let f): return StageTitle(f.meta)
        case .film(let t, let isMovie): return StageTitle(t, isMovie: isMovie)
        case .addon(let m): return StageTitle(m)
        case .theme(let t): return StageTitle(t.cover)
        case .topic(let t): return StageTitle(t.card)
        }
    }

    var id: String {
        switch self {
        case .resume(let r): return r.id
        case .episode(let e): return e.id
        case .dubbed(let f): return f.id
        case .film(let t, let isMovie): return "\(isMovie ? "movie" : "tv")-\(t.id)"
        case .addon(let m): return m.id
        case .theme(let t): return t.id
        case .topic(let t): return "topic/" + t.id
        }
    }

    var progress: Double? {
        if case .resume(let r) = self { return r.fraction }
        return nil
    }

    /// Vedľa nadpisu riadka na telke: „ostáva 48 min“, „S2E5 · včera“, „po slovensky · dnes“.
    var note: String? {
        switch self {
        case .resume(let r): return r.status
        case .episode(let e): return e.caption
        case .dubbed(let f): return f.caption
        case .theme(let t): return t.caption
        case .film, .addon, .topic: return nil
        }
    }

    /// Nad názvom na iPhone: „Ostáva 48 min“, „Nová časť · S2E5“, „Pribudol slovenský dabing“.
    var headline: String {
        switch self {
        case .resume(let r): return r.status.prefix(1).uppercased() + r.status.dropFirst()
        case .episode(let e): return "Nová časť · S\(e.season)E\(e.episode)"
        case .dubbed(let f): return f.isSlovak ? "Pribudol slovenský dabing" : "Pribudol český dabing"
        case .film(_, let isMovie): return isMovie ? "Populárny film" : "Populárny seriál"
        case .addon: return "Z addonu"
        case .theme: return "Výber"
        case .topic: return "Téma"
        }
    }

    /// Dá sa z Domova odstrániť.
    var isRemovable: Bool {
        switch self {
        case .resume, .episode, .dubbed: return true
        case .film, .addon, .theme, .topic: return false
        }
    }
}

enum StagePages {
    /// Poradie strán na iPhone: naposledy pozerané, novinky, zvyšok rozpozeraných a nakoniec populárne. Každý titul raz.
    static func build(resume: [ResumeItem], episodes: [NewEpisodeItem], dubbed: [DubbedFilm], popular: [TMDBItem]) -> [StageItem] {
        let news = 3
        let list = resume.prefix(1).map(StageItem.resume)
            + episodes.prefix(news).map(StageItem.episode) + dubbed.prefix(news).map(StageItem.dubbed)
            + resume.dropFirst().map(StageItem.resume)
            + episodes.dropFirst(news).map(StageItem.episode) + dubbed.dropFirst(news).map(StageItem.dubbed)
            + popular.map { StageItem.film($0, isMovie: true) }
        var seen = Set<String>()
        return list.filter { item in
            if case .film(let t, _) = item, let imdb = TitleIDs.shared.imdb(t.id, isMovie: true), seen.contains(imdb) { return false }
            return seen.insert(item.id).inserted
        }
    }
}

/// Tmavý odtieň obrázka. Zalieva sa ním miesto pod textom a zvyšok obrazovky.
struct StageTint: Hashable {
    /// 0 až 1
    var red: Double, green: Double, blue: Double

    static let neutral = StageTint(red: 0.07, green: 0.07, blue: 0.09)

    /// Prevládajúca farba, stmavená tak, aby bol na nej biely text vždy čitateľný.
    /// - Parameter pixels: červená, zelená, modrá a priehľadnosť po bajte, bod za bodom.
    init(pixels: [UInt8]) {
        var sum = (r: 0.0, g: 0.0, b: 0.0, w: 0.0)
        for i in stride(from: 0, to: pixels.count - 3, by: 4) {
            let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
            let top = max(r, g, b)
            guard top > 0 else { continue }
            // Sýte miesta rozhodujú viac než sivé; čierna ani biela o farbe filmu nič nehovoria.
            let saturation = (top - min(r, g, b)) / top
            let w = saturation * saturation * top + 0.002
            sum = (sum.r + r * w, sum.g + g * w, sum.b + b * w, sum.w + w)
        }
        guard sum.w > 0 else {
            self = .neutral
            return
        }
        let top = max(sum.r, sum.g, sum.b), low = min(sum.r, sum.g, sum.b)
        guard top > 0 else {
            self = .neutral
            return
        }
        // Najviac 80 % sýtosti, jas 13 %.
        let limited = max(low / top, 0.2)
        func channel(_ v: Double) -> Double {
            guard top > low else { return 0.09 }
            return 0.13 * (limited + (1 - limited) * (v - low) / (top - low))
        }
        self.init(red: channel(sum.r), green: channel(sum.g), blue: channel(sum.b))
    }

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

extension RankedStream {
    /// „Slovenský dabing · Full HD · 4,2 GB“
    /// - Parameter original: pôvodný jazyk titulu; slovenský film dabing nemá.
    func headline(original: String?) -> String {
        let sound: String
        switch lang {
        case .sk: sound = original == nil || original == "sk" ? "Slovenský zvuk" : "Slovenský dabing"
        case .cz: sound = original == nil || original == "cs" ? "Český zvuk" : "Český dabing"
        case .en: sound = "Anglický zvuk"
        default: sound = "Neuvedený jazyk"
        }
        return [sound, fromCinema ? "nahrávka z kina" : details].compactMap { $0 }.joined(separator: " · ")
    }
}

enum ResumeText {
    /// Na tlačidle: „Pokračovať od 1:29“, do prvej hodiny „Pokračovať od 48. minúty“.
    static func button(_ position: Double) -> String {
        let m = max(1, Int(position / 60))
        return m >= 60 ? "Pokračovať od \(m / 60):" + String(format: "%02d", m % 60) : "Pokračovať od \(m). minúty"
    }
}
