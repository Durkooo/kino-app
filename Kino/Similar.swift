import Foundation
import Observation

// MARK: - TMDB modely pre detail filmu

struct TMDBCrewMember: Decodable {
    let id: Int
    let job: String?
    let name: String?
    let profilePath: String?

    enum CodingKeys: String, CodingKey {
        case id, job, name
        case profilePath = "profile_path"
    }
}

struct TMDBCredits: Decodable {
    let cast: [Lossy<TMDBCastMember>]?
    let crew: [Lossy<TMDBCrewMember>]?
}

struct TMDBKeyword: Decodable, Hashable {
    let id: Int
    let name: String
}

struct TMDBKeywords: Decodable {
    let keywords: [TMDBKeyword]?
}

/// `recommendations` / `similar` pri `append_to_response` (stránkovaný zoznam, nás zaujímajú len výsledky).
struct TMDBResultsList: Decodable {
    let results: [Lossy<TMDBItem>]
}

struct TMDBCollectionRef: Decodable {
    let id: Int
    let name: String?
}

struct TMDBCollection: Decodable {
    let name: String?
    let parts: [Lossy<TMDBItem>]
}

struct TMDBMovieDetail: Decodable {
    let id: Int
    let title: String?
    let releaseDate: String?
    let voteAverage: Double?
    let voteCount: Int?
    let genres: [TMDBGenre]?
    let credits: TMDBCredits?
    let keywords: TMDBKeywords?
    let recommendations: TMDBResultsList?
    let similar: TMDBResultsList?
    let belongsToCollection: TMDBCollectionRef?

    enum CodingKeys: String, CodingKey {
        case id, title, genres, credits, keywords, recommendations, similar
        case belongsToCollection = "belongs_to_collection"
        case releaseDate = "release_date"
        case voteAverage = "vote_average"
        case voteCount = "vote_count"
    }

    var year: Int? { releaseDate.flatMap { $0.count >= 4 ? Int($0.prefix(4)) : nil } }
    var genreIDs: Set<Int> { Set((genres ?? []).map(\.id)) }
    var directorIDs: [Int] {
        (credits?.crew ?? []).compactMap(\.value).filter { $0.job == "Director" }.map(\.id)
    }
}

struct TMDBFindResult: Decodable {
    let movieResults: [Lossy<TMDBItem>]
    let tvResults: [Lossy<TMDBItem>]?
    enum CodingKeys: String, CodingKey {
        case movieResults = "movie_results"
        case tvResults = "tv_results"
    }
}

// MARK: - Algoritmus podobnosti

struct ScoredMovie: Identifiable, Hashable {
    let item: TMDBItem
    let score: Double
    var id: Int { item.id }
}

enum SimilarMovieEngine {
    static let minVotes = 50

    /// - Parameters:
    ///   - pools: zoznamy kandidátov (recommendations, similar, filmy rovnakého režiséra).
    ///   - directorMovieIDs: ID filmov nájdených cez `/discover/movie?with_crew={režisér}`.
    static func rank(source: TMDBMovieDetail, pools: [[TMDBItem]], directorMovieIDs: Set<Int>,
                     limit: Int = 20) -> [ScoredMovie] {
        var seen = Set<Int>([source.id])
        var unique: [TMDBItem] = []
        for item in pools.joined() where seen.insert(item.id).inserted { unique.append(item) }

        let sourceGenres = source.genreIDs
        let scored: [ScoredMovie] = unique.compactMap { c in
            guard (c.voteCount ?? 0) >= minVotes, c.posterPath != nil else { return nil }

            var score = 0.0
            score += Double(Set(c.genreIds ?? []).intersection(sourceGenres).count) * 3   // zhoda žánrov
            score += (c.voteAverage ?? 0) * 0.8                                           // kvalita
            if let a = source.year, let b = c.year, abs(a - b) <= 10 { score += 2 }       // podobná éra
            if directorMovieIDs.contains(c.id) { score += 5 }                             // rovnaký režisér
            return ScoredMovie(item: c, score: score)
        }
        return scored
            .sorted { $0.score != $1.score ? $0.score > $1.score : ($0.item.voteCount ?? 0) > ($1.item.voteCount ?? 0) }
            .prefix(limit).map { $0 }
    }
}

// MARK: - Načítanie

extension TMDBClient {
    /// Titul podľa IMDb ID. Dvojicu ID si appka zapamätá, aby ho spoznala aj na plagátoch z TMDB.
    static func find(_ imdbID: String, credential: String) async throws -> (movie: TMDBItem?, series: TMDBItem?) {
        let r = try await get(TMDBFindResult.self, path: "find/\(imdbID)",
                              query: ["external_source": "imdb_id", "language": "sk-SK"], credential: credential)
        let movie = r.movieResults.compactMap(\.value).first, series = (r.tvResults ?? []).compactMap(\.value).first
        if let movie { TitleIDs.shared.remember(movie.id, isMovie: true, imdb: imdbID) }
        if let series { TitleIDs.shared.remember(series.id, isMovie: false, imdb: imdbID) }
        return (movie, series)
    }

    /// TMDB film → `MetaItem` s IMDb ID (na to sa viažu detail, streamy a Knižnica).
    static func resolveMovie(_ item: TMDBItem, credential: String) async -> MetaItem? {
        await resolve(item, isMovie: true, credential: credential)
    }

    static func resolve(_ item: TMDBItem, isMovie: Bool, credential: String) async -> MetaItem? {
        await resolve(id: item.id, isMovie: isMovie, name: item.displayName, poster: item.posterURL, year: item.year, credential: credential)
    }

    static func resolve(id: Int, isMovie: Bool, name: String, poster: String?, year: Int?, credential: String) async -> MetaItem? {
        var known = TitleIDs.shared.imdb(id, isMovie: isMovie)
        if known == nil {
            known = (try? await get(TMDBExternalIDs.self, path: "\(isMovie ? "movie" : "tv")/\(id)/external_ids", credential: credential))?.imdbId
        }
        guard let imdb = known, !imdb.isEmpty else { return nil }
        TitleIDs.shared.remember(id, isMovie: isMovie, imdb: imdb)
        var m = MetaItem(id: imdb, type: isMovie ? "movie" : "series", name: name, poster: poster)
        m.releaseInfo = year.map(String.init)
        return m
    }

    /// Filmy a seriály podľa slovenského, českého aj pôvodného názvu a ľudia podľa mena.
    static func search(_ text: String, credential: String) async -> TMDBFound {
        guard !credential.isEmpty else { return TMDBFound() }
        let r = try? await get(TMDBSearchPage.self, path: "search/multi",
                               query: ["query": text, "language": "sk-SK", "include_adult": "false"],
                               credential: credential)
        return TMDBFound(hits: (r?.results ?? []).compactMap(\.value), query: text)
    }
}

@MainActor @Observable
final class SimilarMoviesModel {
    private(set) var movies: [ScoredMovie] = []
    /// Ďalšie diely série (pokračovania, predchádzajúce diely), ak film patrí do kolekcie.
    private(set) var seriesTitle: String?
    private(set) var seriesParts: [TMDBItem] = []
    private(set) var loading = false
    /// Dôvod, prečo sa nič nezobrazilo (zobrazí sa v sekcii namiesto prázdneho miesta).
    private(set) var message: String?
    private var loadedFor: String?

    func load(imdbID: String, credential: String) async {
        guard loadedFor != imdbID else { return }
        guard !credential.isEmpty else { message = "Podobné filmy: chýba TMDB kľúč (Nastavenia → TMDB)."; return }
        guard imdbID.hasPrefix("tt") else { message = "Podobné filmy: film nemá IMDb ID."; return }
        loading = true
        message = nil
        defer { loading = false }

        guard let tmdbID = (try? await TMDBClient.find(imdbID, credential: credential))?.movie?.id else {
            message = "Podobné filmy: film sa na TMDB nenašiel (\(imdbID))."
            return
        }
        let detail: TMDBMovieDetail
        do {
            detail = try await TMDBClient.get(
                TMDBMovieDetail.self, path: "movie/\(tmdbID)",
                query: ["language": "sk-SK", "append_to_response": "credits,keywords,recommendations,similar"],
                credential: credential)
        } catch let e as TMDBError {
            message = "Podobné filmy: " + (e.errorDescription ?? "chyba TMDB")
            return
        } catch is DecodingError {
            message = "Podobné filmy: odpoveď TMDB sa nepodarilo prečítať."
            return
        } catch {
            message = "Podobné filmy: \(error.localizedDescription)"
            return
        }

        // Ďalší kandidáti: filmy rovnakého režiséra.
        var directorItems: [TMDBItem] = []
        if let director = detail.directorIDs.first,
           let list = try? await TMDBClient.get(
            TMDBResultsList.self, path: "discover/movie",
            query: ["with_crew": String(director), "sort_by": "vote_count.desc",
                    "language": "sk-SK", "include_adult": "false"],
            credential: credential) {
            directorItems = list.results.compactMap(\.value)
        }

        // Séria: najprv diely po tomto filme (pokračovania), potom predchádzajúce.
        var parts: [TMDBItem] = []
        if let ref = detail.belongsToCollection,
           let col = try? await TMDBClient.get(TMDBCollection.self, path: "collection/\(ref.id)",
                                               query: ["language": "sk-SK"], credential: credential) {
            let all = col.parts.compactMap(\.value)
                .filter { $0.id != detail.id && $0.posterPath != nil }
                .sorted { ($0.releaseDate ?? "9999") < ($1.releaseDate ?? "9999") }
            let mine = detail.releaseDate ?? ""
            let later = all.filter { ($0.releaseDate ?? "9999") > mine }
            let earlier = all.filter { ($0.releaseDate ?? "9999") <= mine }
            parts = later + earlier
            seriesTitle = col.name ?? ref.name
        }
        seriesParts = parts
        let partIDs = Set(parts.map(\.id))

        movies = SimilarMovieEngine.rank(
            source: detail,
            pools: [detail.recommendations?.results.compactMap(\.value) ?? [],
                    detail.similar?.results.compactMap(\.value) ?? [],
                    directorItems].map { $0.filter { !partIDs.contains($0.id) } },
            directorMovieIDs: Set(directorItems.map(\.id)))
        if seriesParts.isEmpty && movies.isEmpty { message = "Podobné filmy: TMDB k tomuto filmu zatiaľ nič nemá." }
        loadedFor = imdbID
    }
}
