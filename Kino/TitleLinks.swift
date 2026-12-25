import Foundation

/// IMDb ID titulu, ktorý addon vedie pod vlastným ID (Sosáč). Až s ním fungujú herci, podobné filmy
/// a zdroje z ostatných addonov.
struct TitleLink: Codable, Hashable {
    var imdb: String
    /// V katalógoch epizód je položkou jedna konkrétna časť.
    var season: Int?
    var episode: Int?
}

/// Prepojenia si pamätá aj po reštarte, aby sa detail z katalógu nabudúce otvoril rovno celý.
actor TitleLinks {
    static let shared = TitleLinks()

    enum Outcome {
        case found(TitleLink)
        /// TMDB titul nepozná alebo k nemu nemá IMDb ID.
        case unknown
        /// Niektorá otázka zlyhala, nabudúce sa skúsi znova.
        case failed
    }

    private var links: [String: TitleLink] = [:]
    private var unknown = Set<String>()
    private var running: [String: Task<Outcome, Never>] = [:]
    private let file: URL?

    static var cacheFile: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("links.json")
    }

    init(file: URL? = TitleLinks.cacheFile) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file) {
            links = (try? JSONDecoder().decode([String: TitleLink].self, from: data)) ?? [:]
        }
    }

    /// - Parameter meta: údaje z addonov podľa ID titulu.
    func link(_ item: MetaItem, credential: String, meta: @escaping @Sendable (_ id: String) async -> MetaItem?) async -> TitleLink? {
        if let l = links[item.id] { return l }
        guard !item.id.hasPrefix("tt"), item.type == "movie" || item.type == "series", !credential.isEmpty,
              !unknown.contains(item.id) else { return nil }
        let job = running[item.id] ?? Task { await TMDBClient.link(item, credential: credential, meta: meta) }
        running[item.id] = job
        let r = await job.value
        running[item.id] = nil
        switch r {
        case .found(let l):
            links[item.id] = l
            save()
            return l
        case .unknown:
            unknown.insert(item.id)
            return nil
        case .failed:
            return nil
        }
    }

    /// Vlastné ID, pod ktorými má titul (alebo rovno túto časť) niektorý addon.
    func own(of t: PlaybackTarget) -> [MetaItem] {
        links.filter { $0.value.imdb == t.metaId && ($0.value.episode == nil || $0.value.season == t.season && $0.value.episode == t.episode) }
            .sorted { ($0.value.episode == nil ? 1 : 0, $0.key) < ($1.value.episode == nil ? 1 : 0, $1.key) }
            .map { MetaItem(id: $0.key, type: t.type, name: t.name) }
    }

    /// Je to ID jednej časti, nie celého seriálu?
    func isEpisode(_ id: String) -> Bool { links[id]?.episode != nil }

    private func save() {
        if links.count > 3000 { links = [:] }
        if let file, let data = try? JSONEncoder().encode(links) { try? data.write(to: file, options: .atomic) }
    }
}

/// `movie/{id}` má IMDb ID priamo v sebe.
struct TMDBMovieFacts: Decodable {
    let imdbId: String?
    let runtime: Int?

    enum CodingKeys: String, CodingKey {
        case runtime
        case imdbId = "imdb_id"
    }
}

extension TMDBClient {
    static func link(_ item: MetaItem, credential: String, meta: (_ id: String) async -> MetaItem?) async -> TitleLinks.Outcome {
        var known = item
        // Číslo časti je len v údajoch addonu, a rok tiež, keď titul prišiel z histórie. Bez neho by sa z jednej časti
        // natrvalo stal celý seriál.
        if item.type == "series" || SourceBridge.parse(item.name).year == nil {
            guard let m = await meta(item.id) else { return .failed }
            known = m
        }
        let p = SourceBridge.parse(known.name)
        let part = SourceBridge.episode(in: known.name)
        guard let year = p.year ?? known.releaseInfo.flatMap({ Int($0.prefix(4)) }), !p.titles.isEmpty else { return .unknown }
        do {
            let isMovie = item.type == "movie"
            guard let hit = try await match(names: p.titles, year: year, isMovie: isMovie, credential: credential) else { return .unknown }
            let imdb: String?
            if isMovie {
                let facts = try await get(TMDBMovieFacts.self, path: "movie/\(hit.item.id)", credential: credential)
                guard hit.isSure || isAlike(minutes(item.runtime ?? known.runtime), facts.runtime) else { return .unknown }
                imdb = facts.imdbId
            } else {
                imdb = try await get(TMDBExternalIDs.self, path: "tv/\(hit.item.id)/external_ids", credential: credential).imdbId
            }
            guard let imdb, imdb.hasPrefix("tt") else { return .unknown }
            if !isMovie {
                // Bez zoznamu častí by sa seriál pod IMDb ID nedal pustiť.
                guard let full = await meta(imdb) else { return .failed }
                if full.videos?.isEmpty != false { return .unknown }
            }
            TitleIDs.shared.remember(hit.item.id, isMovie: isMovie, imdb: imdb)
            return .found(TitleLink(imdb: imdb, season: part?.season, episode: part?.episode))
        } catch TMDBError.http(404) {
            return .unknown
        } catch {
            return .failed
        }
    }

    /// Titul s rovnakým názvom a rokom najviac o jeden vedľa. `isSure` = rovnako nazvaný film by sa sotva
    /// zhodoval aj v tomto; inak treba porovnať ešte dĺžku.
    static func match(names: [String], year: Int?, isMovie: Bool, credential: String) async throws -> (item: TMDBItem, isSure: Bool)? {
        let keys = Set(names.map(SourceBridge.normalize)).subtracting([""])
        for name in names.prefix(2) {
            // S rokom sa nájde aj film s bežným názvom; bez neho ten, pri ktorom má addon rok o jeden vedľa.
            for y in year == nil ? [nil] : [year, nil] {
                var query = ["query": name, "language": "cs-CZ", "include_adult": "false"]
                if let y { query[isMovie ? "year" : "first_air_date_year"] = String(y) }
                let list = try await get(TMDBResultsList.self, path: "search/\(isMovie ? "movie" : "tv")", query: query, credential: credential)
                let hits = list.results.compactMap(\.value).compactMap { item -> (item: TMDBItem, names: Int, exact: Bool)? in
                    let own = Set([item.title, item.name, item.originalTitle, item.originalName].compactMap { $0 }.map(SourceBridge.normalize))
                    let same = keys.intersection(own).count
                    guard same > 0 else { return nil }
                    guard let a = item.year, let b = year else { return (item, same, year == nil) }
                    return abs(a - b) <= 1 ? (item, same, a == b) : nil
                }
                let best = hits.max {
                    if $0.names != $1.names { return $0.names < $1.names }
                    if $0.exact != $1.exact { return !$0.exact }
                    return ($0.item.voteCount ?? 0) < ($1.item.voteCount ?? 0)
                }
                if let best { return (best.item, best.exact && (best.names > 1 || (best.item.voteCount ?? 0) >= 100)) }
            }
        }
        return nil
    }

    /// „97 min“
    static func minutes(_ runtime: String?) -> Int? { runtime.flatMap { Int($0.prefix { $0.isNumber }) } }

    /// Bez jednej z dĺžok sa nedá povedať, že je to iný film.
    static func isAlike(_ a: Int?, _ b: Int?) -> Bool {
        guard let a, let b, a > 0, b > 0 else { return true }
        return abs(a - b) <= max(6, min(a, b) / 8)
    }
}

extension MetaItem {
    /// Údaje z addonu pod IMDb ID, keď titul Cinemeta nepozná. V názve ostane pôvodný, podľa neho sa hľadajú zdroje.
    func linked(to imdb: String) -> MetaItem {
        guard !id.hasPrefix("tt") else { return self }
        let known = Recommendations.names(id: id, name: name)
        var m = self
        m.id = imdb
        m.name = known.names.last ?? name
        m.releaseInfo = releaseInfo ?? known.year.map(String.init)
        m.imdbRating = Rating.value(imdbRating, isOwn: true).map { String($0) }
        m.videos = nil
        return m
    }
}
