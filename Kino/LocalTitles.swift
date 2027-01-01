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

    // K veľkému obrázku na Domove a v detaile.
    /// 0 až 10
    var rating: Double?
    /// V minútach, len pri filmoch.
    var runtime: Int?
    var seasons: Int?
    /// TMDB ID, najvýstižnejší prvý.
    var genres: [Int] = []
    /// Obrázok na šírku a na výšku bez nápisov, cesta na TMDB.
    var backdrop: String?
    var portrait: String?
    /// Pôvodný jazyk, napr. „en“.
    var language: String?
    var imdb: String?
    /// Od koľkých rokov; 0 = pre všetkých.
    var age: Int?
}

/// `movie|tv/{id}?append_to_response=translations,alternative_titles,images,external_ids` a vekové hranice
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
    struct Images: Decodable {
        struct Entry: Decodable {
            let path: String?
            let width: Int?
            /// Obrázok bez nápisov jazyk nemá.
            let language: String?
            enum CodingKeys: String, CodingKey {
                case width
                case path = "file_path"
                case language = "iso_639_1"
            }
        }
        let posters: [Lossy<Entry>]?
        let backdrops: [Lossy<Entry>]?

        /// TMDB ich radí podľa obľúbenosti. Malý by bol cez celú obrazovku rozmazaný.
        static func best(_ list: [Lossy<Entry>]?, minWidth: Int) -> String? {
            let clean = (list ?? []).compactMap(\.value).filter { $0.language == nil && $0.path != nil }
            return (clean.first { ($0.width ?? 0) >= minWidth } ?? clean.first)?.path
        }
    }
    let voteCount: Int?
    let voteAverage: Double?
    let runtime: Int?
    let numberOfSeasons: Int?
    let genres: [TMDBGenre]?
    let backdropPath: String?
    let belongsToCollection: TMDBCollectionRef?
    let translations: TMDBTranslations?
    let alternativeTitles: Alternatives?
    let images: Images?
    let externalIds: TMDBExternalIDs?
    /// Film má `release_dates`, seriál `content_ratings`.
    let releaseDates: Lossy<TMDBReleaseDates>?
    let contentRatings: Lossy<TMDBContentRatings>?

    enum CodingKeys: String, CodingKey {
        case translations, runtime, genres, images
        case releaseDates = "release_dates"
        case contentRatings = "content_ratings"
        case voteCount = "vote_count"
        case voteAverage = "vote_average"
        case numberOfSeasons = "number_of_seasons"
        case backdropPath = "backdrop_path"
        case belongsToCollection = "belongs_to_collection"
        case alternativeTitles = "alternative_titles"
        case externalIds = "external_ids"
    }
}

/// Celá odpoveď: základ titulu má rovnaké polia ako v zoznamoch.
struct TMDBTitlePage: Decodable {
    let item: TMDBItem
    let detail: TMDBTitleDetail

    init(from decoder: Decoder) throws {
        item = try TMDBItem(from: decoder)
        detail = try TMDBTitleDetail(from: decoder)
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

        rating = votes >= 10 ? (detail?.voteAverage ?? item.voteAverage).flatMap { $0 > 0 ? $0 : nil } : nil
        runtime = detail?.runtime.flatMap { $0 > 0 ? $0 : nil }
        seasons = detail?.numberOfSeasons
        genres = detail?.genres?.map(\.id) ?? item.genreIds ?? []
        backdrop = detail?.backdropPath ?? item.backdropPath ?? TMDBTitleDetail.Images.best(detail?.images?.backdrops, minWidth: 1280)
        portrait = TMDBTitleDetail.Images.best(detail?.images?.posters, minWidth: 780)
        language = item.originalLanguage
        imdb = detail?.externalIds?.imdbId.flatMap { $0.hasPrefix("tt") ? $0 : nil }
        age = (detail?.releaseDates?.value?.certifications ?? detail?.contentRatings?.value?.certifications).flatMap(AgeLimit.best)
    }
}

extension TMDBClient {
    /// `complete` = odpovedali obe otázky, výsledok sa oplatí zapamätať.
    static func localTitle(imdbID: String, credential: String) async -> (title: LocalTitle, complete: Bool)? {
        guard let found = try? await find(imdbID, credential: credential), let item = found.movie ?? found.series else { return nil }
        let isMovie = found.movie != nil
        let page = await titlePage(item.id, isMovie: isMovie, credential: credential)
        var t = local(item, page?.detail, isMovie: isMovie)
        t.imdb = imdbID
        return (t, page != nil)
    }

    static func localTitle(tmdbID: Int, isMovie: Bool, credential: String) async -> (title: LocalTitle, complete: Bool)? {
        guard let page = await titlePage(tmdbID, isMovie: isMovie, credential: credential) else { return nil }
        let t = local(page.item, page.detail, isMovie: isMovie)
        if let imdb = t.imdb { TitleIDs.shared.remember(tmdbID, isMovie: isMovie, imdb: imdb) }
        return (t, true)
    }

    private static func titlePage(_ id: Int, isMovie: Bool, credential: String) async -> TMDBTitlePage? {
        try? await get(TMDBTitlePage.self, path: "\(isMovie ? "movie" : "tv")/\(id)",
                       query: ["append_to_response": "translations,alternative_titles,images,external_ids," + (isMovie ? "release_dates" : "content_ratings"),
                               // Len obrázky bez nápisov.
                               "include_image_language": "null"], credential: credential)
    }

    private static func local(_ item: TMDBItem, _ detail: TMDBTitleDetail?, isMovie: Bool) -> LocalTitle {
        var t = LocalTitle(item: item, translations: (detail?.translations?.translations ?? []).compactMap(\.value), detail: detail)
        t.isMovie = isMovie
        if t.overview == nil, let o = item.overview, !o.isEmpty { t.overview = o }
        return t
    }
}

/// Názvy si pamätá, kým appka beží, aby sa na ne detail a hľadanie zdrojov nepýtali dvakrát.
actor LocalTitles {
    static let shared = LocalTitles()

    /// Podľa IMDb ID aj podľa TMDB ID („movie-603“).
    private var known: [String: LocalTitle] = [:]
    private var running: [String: Task<(title: LocalTitle, complete: Bool)?, Never>] = [:]

    func title(imdbID: String, credential: String) async -> LocalTitle? {
        guard imdbID.hasPrefix("tt"), !credential.isEmpty else { return nil }
        return await title(imdbID) { await TMDBClient.localTitle(imdbID: imdbID, credential: credential) }
    }

    func title(tmdbID: Int, isMovie: Bool, credential: String) async -> LocalTitle? {
        guard !credential.isEmpty else { return nil }
        return await title(Self.key(tmdbID, isMovie)) {
            await TMDBClient.localTitle(tmdbID: tmdbID, isMovie: isMovie, credential: credential)
        }
    }

    private static func key(_ tmdbID: Int, _ isMovie: Bool) -> String { "\(isMovie ? "movie" : "tv")-\(tmdbID)" }

    private func title(_ key: String, _ ask: @escaping @Sendable () async -> (title: LocalTitle, complete: Bool)?) async -> LocalTitle? {
        if let t = known[key] { return t }
        let job = running[key] ?? Task { await ask() }
        running[key] = job
        let r = await job.value
        running[key] = nil
        if let r, r.complete {
            known[Self.key(r.title.tmdbID, r.title.isMovie)] = r.title
            if let imdb = r.title.imdb { known[imdb] = r.title }
        }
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
