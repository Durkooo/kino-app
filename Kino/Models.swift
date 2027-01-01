import Foundation

// MARK: - Addon manifest (Stremio addon protocol)

struct AddonManifest: Codable, Hashable {
    var id: String
    var name: String
    var version: String?
    var description: String?
    var logo: String?
    var resources: [ResourceDecl]
    var types: [String]?
    var catalogs: [CatalogDecl]?
    var idPrefixes: [String]?

    /// Či addon poskytuje daný resource (meta/stream/...) pre daný typ a id.
    func supports(resource: String, type: String, id: String) -> Bool {
        guard let r = resources.first(where: { $0.name == resource }) else { return false }
        if let t = r.types ?? types, !t.contains(type) { return false }
        if let p = r.idPrefixes ?? idPrefixes, !p.isEmpty, !p.contains(where: { id.hasPrefix($0) }) { return false }
        return true
    }

    /// Je to vlastné ID tohto addonu (Sosáč: „sosac2_…“)?
    func owns(_ id: String) -> Bool {
        ((idPrefixes ?? []) + resources.flatMap { $0.idPrefixes ?? [] }).contains { $0 != "tt" && id.hasPrefix($0) }
    }
}

/// Resource môže byť v manifeste string ("stream") alebo objekt {name, types, idPrefixes}.
struct ResourceDecl: Codable, Hashable {
    var name: String
    var types: [String]?
    var idPrefixes: [String]?

    private struct Full: Codable {
        var name: String
        var types: [String]?
        var idPrefixes: [String]?
    }

    init(name: String) { self.name = name }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            name = s; types = nil; idPrefixes = nil
        } else {
            let f = try c.decode(Full.self)
            name = f.name; types = f.types; idPrefixes = f.idPrefixes
        }
    }

    func encode(to encoder: Encoder) throws {
        try Full(name: name, types: types, idPrefixes: idPrefixes).encode(to: encoder)
    }
}

struct CatalogDecl: Codable, Hashable {
    var type: String
    var id: String
    var name: String?
    var extra: [ExtraDecl]?
    var extraRequired: [String]?
    var extraSupported: [String]?

    struct ExtraDecl: Codable, Hashable {
        var name: String
        var isRequired: Bool?
        var options: [String]?
    }

    private var requiredNames: [String] {
        (extra ?? []).filter { $0.isRequired == true }.map(\.name) + (extraRequired ?? [])
    }

    var supportsSearch: Bool {
        (extra ?? []).contains { $0.name == "search" } || (extraSupported ?? []).contains("search")
    }

    /// Katalóg vhodný na domovskú obrazovku (bez povinných extra parametrov).
    var isHomeCatalog: Bool { requiredNames.isEmpty }

    /// Katalóg vhodný na vyhľadávanie (jediný povinný parameter je search).
    var isSearchCatalog: Bool { supportsSearch && requiredNames.allSatisfy { $0 == "search" } }
}

struct InstalledAddon: Codable, Hashable, Identifiable {
    var manifestURL: URL
    var manifest: AddonManifest
    var id: String { manifest.id }
}

// MARK: - Meta

struct Video: Codable, Hashable, Identifiable {
    var id: String
    var title: String?
    var name: String?
    var season: Int?
    var episode: Int?
    var number: Int?
    var released: String?
    var thumbnail: String?
    var overview: String?

    var displayTitle: String { title ?? name ?? "Epizóda \(episodeNumber)" }
    var episodeNumber: Int { episode ?? number ?? 0 }
}

struct MetaItem: Codable, Hashable, Identifiable {
    var id: String
    var type: String
    var name: String
    var poster: String?
    var background: String?
    var logo: String?
    var description: String?
    var releaseInfo: String?
    var runtime: String?
    var genres: [String]?
    var imdbRating: String?
    var videos: [Video]?
    /// Ďalšie názvy, podľa ktorých sa titul dá nájsť. Má ich len vstavaný Sosáč.
    var aliases: [String] = []

    enum CodingKeys: String, CodingKey {
        case id, type, name, poster, background, logo, description, releaseInfo, runtime, genres, imdbRating, videos
    }

    init(id: String, type: String, name: String, poster: String? = nil) {
        self.id = id; self.type = type; self.name = name; self.poster = poster
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = (try? c.decode(String.self, forKey: .type)) ?? "movie"
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        poster = try? c.decode(String.self, forKey: .poster)
        background = try? c.decode(String.self, forKey: .background)
        logo = try? c.decode(String.self, forKey: .logo)
        description = try? c.decode(String.self, forKey: .description)
        releaseInfo = try? c.decode(String.self, forKey: .releaseInfo)
        runtime = try? c.decode(String.self, forKey: .runtime)
        genres = try? c.decode([String].self, forKey: .genres)
        if let s = try? c.decode(String.self, forKey: .imdbRating) {
            imdbRating = s
        } else if let d = try? c.decode(Double.self, forKey: .imdbRating) {
            imdbRating = String(d)
        } else {
            imdbRating = nil
        }
        videos = (try? c.decode([Lossy<Video>].self, forKey: .videos))?.compactMap(\.value)
    }
}

// MARK: - Streams

struct StreamItem: Codable, Hashable {
    var name: String?
    var title: String?
    var description: String?
    var url: String?
    var ytId: String?
    var infoHash: String?
    var externalUrl: String?
    var behaviorHints: Hints?
    /// Titulky presne k tomuto videu.
    var subtitles: StreamSubtitles?
    // Údaje zo samotného videa, majú ich len vstavané zdroje. Addony ich neposielajú, tam platí to, čo je v texte.
    /// `VideoQuality`
    var quality: Int?
    /// V sekundách.
    var duration: Double?
    /// Jazyk zvuku.
    var lang: StreamLang?

    private enum CodingKeys: String, CodingKey {
        case name, title, description, url, ytId, infoHash, externalUrl, behaviorHints, subtitles
    }

    struct Hints: Codable, Hashable {
        var notWebReady: Bool?
        var filename: String?
        /// Veľkosť súboru v bajtoch, ak ju addon uvádza.
        var videoSize: FlexibleNumber?
        var proxyHeaders: ProxyHeaders?

        struct ProxyHeaders: Codable, Hashable {
            var request: [String: String]?
        }
    }

    /// Prehrať vieme len priame URL (HTTP/HLS).
    var isPlayable: Bool { url != nil }

    /// Názov súboru, ak ho addon uvádza. Bez neho (Sosáč) titul určil sám addon.
    var fileName: String? {
        if let f = behaviorHints?.filename, !f.isEmpty { return f }
        return [title, description, name].compactMap { $0 }.flatMap { $0.components(separatedBy: .newlines) }
            .first { $0.range(of: #"\.(mkv|avi|mp4|m4v|ts|m2ts|mov|wmv|mpe?g|webm)\s*$"#, options: [.regularExpression, .caseInsensitive]) != nil }
    }
}

// MARK: - Odpovede addonov

/// Číslo, ktoré addony posielajú raz ako číslo, raz ako text. Nečakaná hodnota nesmie zahodiť celý zdroj.
struct FlexibleNumber: Codable, Hashable {
    let value: Double?

    init(_ value: Double) { self.value = value }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        value = (try? c.decode(Double.self)) ?? (try? c.decode(String.self)).flatMap(Double.init)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(value)
    }
}

struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

struct CatalogResponse: Decodable {
    let metas: [Lossy<MetaItem>]
}

struct MetaResponse: Decodable {
    let meta: MetaItem
}

struct StreamResponse: Decodable {
    let streams: [Lossy<StreamItem>]
}

/// Titulky z internetu, ktoré sa dajú vybrať v prehrávači.
struct OnlineSubtitle: Identifiable, Hashable {
    let url: URL
    let lang: StreamLang
    /// Poradie v rámci jazyka (addony k titulkom neposielajú názvy).
    let number: Int
    var id: String { url.absoluteString }
    var label: String { "\(lang == .sk ? "Slovenské" : "České") \(number)" }
}

struct SubtitleItem: Codable, Hashable {
    let url: String
    let lang: String?
}

/// Nečakaný tvar nesmie zahodiť celý zdroj.
struct StreamSubtitles: Codable, Hashable {
    let items: [SubtitleItem]

    init(items: [SubtitleItem]) { self.items = items }

    init(from decoder: Decoder) throws {
        items = ((try? decoder.singleValueContainer().decode([Lossy<SubtitleItem>].self)) ?? []).compactMap(\.value)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(items)
    }
}

struct SubtitleResponse: Decodable {
    let subtitles: [Lossy<SubtitleItem>]
}

// MARK: - UI modely

struct StreamGroup: Identifiable {
    let addon: InstalledAddon
    let streams: [StreamItem]
    var id: String { addon.id }
}

/// Čo sa práve prehráva / hľadá (film alebo konkrétna epizóda).
struct PlaybackTarget: Identifiable, Hashable {
    let metaId: String
    let type: String
    let name: String
    let poster: String?
    let videoId: String
    let season: Int?
    let episode: Int?
    /// Rok vydania (na párovanie s addonmi, ktoré nepoužívajú IMDb ID).
    var year: Int? = nil
    /// Slovenský alebo český názov na obrazovku. `name` ostáva z addonu, podľa neho sa hľadajú zdroje.
    var localName: String? = nil
    var id: String { videoId }

    var title: String { localName ?? name }

    var subtitle: String? {
        guard let s = season, let e = episode else { return nil }
        return "S\(s)E\(e)"
    }
}

/// Podľa čoho pri pokračovaní nájdeme ten istý (alebo čo najpodobnejší) zdroj.
/// Zámerne bez URL: tá býva časovo obmedzená a obsahuje prihlasovacie údaje.
struct SourceHint: Codable, Hashable {
    var addon: String
    var lang: Int
    var quality: Int
    var label: String
}

struct PlayerSession: Identifiable {
    let id = UUID()
    let stream: StreamItem
    let target: PlaybackTarget
    let lang: StreamLang
    let source: SourceHint
    /// `RankedStream.id` zdroja (addon + poradie v jeho zozname).
    let sourceId: String
    /// Istota, že zdroj patrí k titulu; náhradný nesmie byť neistejší.
    let match: TitleMatch
    /// V bajtoch; nil = nikto ju neuviedol.
    let size: Double?
    /// `RankedStream.identity`
    let identity: String
    /// Do správy o chybe: „Webshare · CZ · Full HD · 8,4 GB · film.mkv“
    let summary: String
    /// Ostatné zdroje známe pri spustení; z nich sa berie náhrada, keď tento nejde.
    let pool: [RankedStream]

    /// - Parameter size: zistená zo súboru, keď ju addon neuviedol
    init(_ ranked: RankedStream, target: PlaybackTarget, pool: [RankedStream], size: Double? = nil) {
        stream = ranked.stream
        self.target = target
        lang = ranked.lang
        source = ranked.hint
        sourceId = ranked.id
        match = ranked.match
        self.size = ranked.size ?? size
        identity = ranked.identity
        summary = [ranked.addonName, ranked.lang.badge, ranked.summary, ranked.hint.label].filter { !$0.isEmpty }.joined(separator: " · ")
        self.pool = pool
    }

    /// Ten istý zdroj odznova (nové `id` = nový prehrávač).
    init(restarting s: PlayerSession) {
        stream = s.stream
        target = s.target
        lang = s.lang
        source = s.source
        sourceId = s.sourceId
        match = s.match
        size = s.size
        identity = s.identity
        summary = s.summary
        pool = s.pool
    }
}

// MARK: - Seriály

/// Nasledujúca časť uložená pri histórii, aby „Pokračovať v pozeraní“ nemuselo nič sťahovať.
struct NextEpisode: Codable, Hashable {
    var videoId: String
    var season: Int
    var episode: Int
}

enum Episodes {
    /// Ďalšia už odvysielaná časť po S/E. Špeciály (séria 0) sa do bežného poradia nemiešajú.
    static func next(afterSeason season: Int, episode: Int, in videos: [Video], today: String = Episodes.today) -> NextEpisode? {
        var best: NextEpisode?
        for v in videos {
            let s = v.season ?? 1, e = v.episodeNumber
            guard (season == 0) == (s == 0), isAfter(s, e, season, episode) else { continue }
            if let released = v.released, String(released.prefix(10)) > today { continue }
            if let b = best, !isAfter(b.season, b.episode, s, e) { continue }
            best = NextEpisode(videoId: v.id, season: s, episode: e)
        }
        return best
    }

    /// Zoznam časti sa začína tou, pri ktorej sa má pokračovať; staršie sú na ťuknutie. Pre jednu sa skrývať neoplatí.
    static func split(_ episodes: [Video], from start: Int?) -> (earlier: [Video], rest: [Video]) {
        guard let start, let i = episodes.firstIndex(where: { $0.episodeNumber >= start }), i >= 2 else { return ([], episodes) }
        return (Array(episodes[..<i]), Array(episodes[i...]))
    }

    /// Ešte neodvysielané časti jednej série: videoId → „v piatok 1. 1.“ alebo nil, keď dátum nie je známy.
    /// Časť bez dátumu sa ráta, len ak nasleduje po inej neodvysielanej; inak o nej nič nevieme.
    static func upcoming(in videos: [Video], now: Date = Date()) -> [String: String?] {
        let today = NewEpisodes.localDay(now)
        var out: [String: String?] = [:]
        for v in videos.sorted(by: { $0.episodeNumber < $1.episodeNumber }) {
            if let r = v.released, r.count >= 10 {
                let day = String(r.prefix(10))
                if day > today { out.updateValue(NewEpisodes.airs(day, today: today), forKey: v.id) }
            } else if !out.isEmpty, v.season != 0 {
                out.updateValue(nil, forKey: v.id)
            }
        }
        return out
    }

    /// Je S1E1 v poradí za S2E2?
    private static func isAfter(_ s1: Int, _ e1: Int, _ s2: Int, _ e2: Int) -> Bool {
        s1 != s2 ? s1 > s2 : e1 > e2
    }

    static var today: String { NewEpisodes.localDay(Date()) }
}

extension PlaybackTarget {
    func moved(to n: NextEpisode) -> PlaybackTarget {
        PlaybackTarget(metaId: metaId, type: type, name: name, poster: poster,
                       videoId: n.videoId, season: n.season, episode: n.episode, year: year, localName: localName)
    }

    /// „Názov S1E2“ alebo len názov filmu.
    var fullTitle: String { [title, subtitle].compactMap { $0 }.joined(separator: " ") }
}

func typeLabel(_ type: String) -> String {
    switch type {
    case "movie": return "Filmy"
    case "series": return "Seriály"
    case "channel": return "Kanály"
    case "tv": return "TV"
    default: return type.capitalized
    }
}
