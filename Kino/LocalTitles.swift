import Foundation

/// Slovenský (inak český) názov a popis titulu a všetky názvy, pod ktorými ho môže mať addon.
struct LocalTitle: Hashable {
    /// nil = TMDB vlastný slovenský ani český názov nemá, platí ten z addonu.
    var name: String?
    var overview: String?
    /// Český, slovenský, pôvodný a anglický názov, na hľadanie v addonoch.
    var names: [String]
    var year: Int?
    /// Názvy z iných trhov, napr. „Avatar 2“. Addony sa podľa nich nehľadajú, len sa s nimi porovnávajú súbory.
    var aliases: [String] = []
    var votes = 0
    var tmdbID = 0
    var isMovie = true
    /// Séria, do ktorej film patrí (TMDB ID).
    var collection: Int?
}

/// `movie|tv/{id}?append_to_response=translations,alternative_titles`
struct TMDBTitleDetail: Decodable {
    struct Alternatives: Decodable {
        struct Entry: Decodable {
            let title: String?
            let country: String?
            enum CodingKeys: String, CodingKey {
                case title
                case country = "iso_3166_1"
            }
        }
        /// Film má `titles`, seriál `results`.
        let titles: [Lossy<Entry>]?
        let results: [Lossy<Entry>]?
    }
    let voteCount: Int?
    let belongsToCollection: TMDBCollectionRef?
    let translations: TMDBTranslations?
    let alternativeTitles: Alternatives?

    enum CodingKeys: String, CodingKey {
        case translations
        case voteCount = "vote_count"
        case belongsToCollection = "belongs_to_collection"
        case alternativeTitles = "alternative_titles"
    }
}

struct TMDBTranslations: Decodable {
    struct Entry: Decodable {
        /// Film má `title`, seriál `name`.
        struct Texts: Decodable { let title: String?; let name: String?; let overview: String? }
        let language: String?
        let data: Texts?

        enum CodingKeys: String, CodingKey {
            case data
            case language = "iso_639_1"
        }
    }
    let translations: [Lossy<Entry>]?
}

extension LocalTitle {
    init(item: TMDBItem, translations: [TMDBTranslations.Entry], detail: TMDBTitleDetail? = nil) {
        func text(_ lang: String, _ field: (TMDBTranslations.Entry.Texts) -> String?) -> String? {
            translations.lazy.filter { $0.language == lang }.compactMap(\.data).compactMap(field)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
        }
        // Prázdny preklad názvu znamená aj „rovnaký ako pôvodný“.
        let original = item.originalTitle ?? item.originalName
        func title(_ lang: String) -> String? {
            text(lang) { $0.title ?? $0.name } ?? (item.originalLanguage == lang ? original : nil)
        }
        let sk = title("sk"), cs = title("cs")
        name = sk ?? cs
        overview = text("sk", \.overview) ?? text("cs", \.overview)
        year = item.year

        var seen = Set<String>()
        // Názvy v inom písme (japončina, azbuka) addony nepoznajú.
        func isUsable(_ s: String) -> Bool {
            s.range(of: "[A-Za-z]", options: .regularExpression) != nil && seen.insert(SourceBridge.normalize(s)).inserted
        }
        names = [cs, sk, original, title("en")].compactMap { $0 }.filter(isUsable)

        tmdbID = item.id
        votes = detail?.voteCount ?? item.voteCount ?? 0
        collection = detail?.belongsToCollection?.id
        let other = (detail?.alternativeTitles).map { ($0.titles ?? []) + ($0.results ?? []) } ?? []
        aliases = Array(["CZ", "SK", "US", "GB"].flatMap { c in
            other.compactMap(\.value).filter { $0.country == c }.compactMap(\.title)
        }.filter(isUsable).prefix(10))
    }
}

extension TMDBClient {
    /// `complete` = odpovedali obe otázky, výsledok sa oplatí zapamätať.
    static func localTitle(imdbID: String, credential: String) async -> (title: LocalTitle, complete: Bool)? {
        guard let found = try? await get(TMDBFindResult.self, path: "find/\(imdbID)",
                                         query: ["external_source": "imdb_id", "language": "sk-SK"], credential: credential) else { return nil }
        let movie = found.movieResults.compactMap(\.value).first
        guard let item = movie ?? (found.tvResults ?? []).compactMap(\.value).first else { return nil }
        let all = try? await get(TMDBTitleDetail.self, path: "\(movie != nil ? "movie" : "tv")/\(item.id)",
                                 query: ["append_to_response": "translations,alternative_titles"], credential: credential)
        var t = LocalTitle(item: item, translations: (all?.translations?.translations ?? []).compactMap(\.value), detail: all)
        t.isMovie = movie != nil
        if t.overview == nil, let o = item.overview, !o.isEmpty { t.overview = o }
        return (t, all != nil)
    }
}

/// Názvy si pamätá, kým appka beží, aby sa na ne detail a hľadanie zdrojov nepýtali dvakrát.
actor LocalTitles {
    static let shared = LocalTitles()

    private var known: [String: LocalTitle] = [:]
    private var running: [String: Task<(title: LocalTitle, complete: Bool)?, Never>] = [:]

    func title(imdbID: String, credential: String) async -> LocalTitle? {
        guard imdbID.hasPrefix("tt"), !credential.isEmpty else { return nil }
        if let t = known[imdbID] { return t }
        let job = running[imdbID] ?? Task { await TMDBClient.localTitle(imdbID: imdbID, credential: credential) }
        running[imdbID] = job
        let r = await job.value
        running[imdbID] = nil
        if let r, r.complete { known[imdbID] = r.title }
        return r?.title
    }

    private var relatives: [Int: TitleRelatives] = [:]

    /// Porovná súbory s titulom podľa všetkého, čo vie TMDB. Bez kľúča alebo odpovede platí len názov z addonu.
    func matcher(for t: PlaybackTarget, credential: String) async -> TitleMatcher {
        guard let info = await title(imdbID: t.metaId, credential: credential) else { return TitleMatcher(t) }
        let key = info.isMovie ? info.tmdbID : -info.tmdbID
        if relatives[key] == nil { relatives[key] = await TMDBClient.relatives(of: info, credential: credential) }
        return TitleMatcher(t, info: info, relatives: relatives[key])
    }
}
