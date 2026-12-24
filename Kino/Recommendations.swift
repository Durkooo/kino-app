import Foundation

struct RecommendedTitle: Codable, Hashable, Identifiable {
    var tmdbID: Int
    var isMovie: Bool
    var title: String
    var originalTitle: String?
    var poster: String?
    var year: Int?
    var imdbID: String? = nil

    var id: String { "\(isMovie ? "movie" : "tv")-\(tmdbID)" }
    var caption: String { [isMovie ? "Film" : "Seriál", year.map(String.init)].compactMap { $0 }.joined(separator: " · ") }
}

/// Titul, podľa ktorého sa odporúča.
struct RecommendationSeed: Codable, Hashable {
    var imdbID: String
    var name: String
    var isMovie: Bool
}

enum Recommendations {
    /// Naposledy dopozerané tituly (film aspoň zo 60 %, pri seriáli aspoň jedna celá časť).
    static func seeds(from progress: [WatchProgress], limit: Int = 3) -> [RecommendationSeed] {
        var seen = Set<String>()
        var out: [RecommendationSeed] = []
        for p in progress.sorted(by: { $0.updated > $1.updated }) where p.metaId.hasPrefix("tt") {
            let isMovie = p.type == "movie"
            guard isMovie || p.type == "series" else { continue }
            guard isMovie ? p.fraction >= 0.6 : p.isWatched, p.dismissed != true || p.isWatched else { continue }
            guard seen.insert(p.metaId).inserted else { continue }
            out.append(RecommendationSeed(imdbID: p.metaId, name: p.title, isMovie: isMovie))
            if out.count == limit { break }
        }
        return out
    }

    /// Striedavo z každého zoznamu, aby neprevážil jediný titul.
    static func merge(_ lists: [[RecommendedTitle]], limit: Int = 40) -> [RecommendedTitle] {
        var seen = Set<String>()
        var out: [RecommendedTitle] = []
        for i in 0..<(lists.map(\.count).max() ?? 0) {
            for list in lists where i < list.count && seen.insert(list[i].id).inserted { out.append(list[i]) }
        }
        return Array(out.prefix(limit))
    }

    /// Bez toho, čo si už pozeral alebo máš v zozname. Rozhoduje IMDb ID (`seen`); keď ho TMDB nevrátil,
    /// porovná sa názov a rok.
    static func visible(_ list: [RecommendedTitle], seen: Set<String>, progress: [WatchProgress], watchlist: [MetaItem],
                        limit: Int = 20) -> [RecommendedTitle] {
        var known: [String: [Int?]] = [:]
        func key(_ name: String, _ isMovie: Bool) -> String { (isMovie ? "m:" : "s:") + SourceBridge.normalize(name) }
        for p in progress { known[key(p.name, p.type == "movie"), default: []].append(p.type == "movie" ? p.year : nil) }
        for w in watchlist { known[key(w.name, w.type == "movie"), default: []].append(nil) }

        let fresh = list.filter { t in
            if let id = t.imdbID { return !seen.contains(id) }
            return !Set([t.title, t.originalTitle].compactMap { $0 }).contains { name in
                (known[key(name, t.isMovie)] ?? []).contains { year in
                    guard let a = year, let b = t.year else { return true }
                    return abs(a - b) <= 1
                }
            }
        }
        return Array(fresh.prefix(limit))
    }

    static func heading(_ seeds: [RecommendationSeed]) -> String {
        let names = seeds.map(\.name)
        guard let last = names.last, names.count > 1 else { return "Pretože si pozeral " + (names.first ?? "") }
        return "Pretože si pozeral " + names.dropLast().joined(separator: ", ") + " a " + last
    }
}

extension TMDBClient {
    /// nil = TMDB neodpovedal, [] = nemá čo odporučiť.
    static func recommendations(for seed: RecommendationSeed, credential: String) async -> [RecommendedTitle]? {
        guard let found = try? await get(TMDBFindResult.self, path: "find/\(seed.imdbID)",
                                         query: ["external_source": "imdb_id"], credential: credential) else { return nil }
        let hits = seed.isMovie ? found.movieResults : (found.tvResults ?? [])
        guard let id = hits.compactMap(\.value).first?.id else { return [] }
        // Seriál má v odpovedi rovnaké polia, ktoré potrebuje výpočet podobnosti (žánre, odporúčania, podobné).
        guard let detail = try? await get(TMDBMovieDetail.self, path: "\(seed.isMovie ? "movie" : "tv")/\(id)",
                                          query: ["language": "sk-SK", "append_to_response": "recommendations,similar"],
                                          credential: credential) else { return nil }
        let pools = [detail.recommendations, detail.similar].map { ($0?.results ?? []).compactMap(\.value) }
        return SimilarMovieEngine.rank(source: detail, pools: pools, directorMovieIDs: []).map { s in
            RecommendedTitle(tmdbID: s.item.id, isMovie: seed.isMovie, title: s.item.displayName,
                             originalTitle: s.item.originalTitle ?? s.item.originalName, poster: s.item.posterURL, year: s.item.year)
        }
    }

    /// Doplní IMDb ID, po desiatich, nech sa TMDB nezahltí.
    static func withIMDbIDs(_ titles: [RecommendedTitle], credential: String) async -> [RecommendedTitle] {
        var out = titles
        for start in stride(from: 0, to: titles.count, by: 10) {
            await withTaskGroup(of: (Int, String?).self) { group in
                for i in start..<min(start + 10, titles.count) {
                    let path = "\(titles[i].isMovie ? "movie" : "tv")/\(titles[i].tmdbID)/external_ids"
                    group.addTask { (i, (try? await get(TMDBExternalIDs.self, path: path, credential: credential))?.imdbId) }
                }
                for await (i, id) in group where id?.isEmpty == false { out[i].imdbID = id }
            }
        }
        return out
    }
}

/// Riadok „Pretože si pozeral…“. Pamätá si výsledok, TMDB sa pýta po dopozeraní niečoho nového alebo raz denne.
@MainActor
final class RecommendationsModel: ObservableObject {
    private struct Cache: Codable {
        var made: Date
        /// Podľa čoho sa naposledy hľadalo.
        var asked: [RecommendationSeed]
        /// Z čoho naozaj niečo prišlo (do nadpisu).
        var used: [RecommendationSeed]
        var titles: [RecommendedTitle]
    }

    @Published private var cache: Cache?
    private var running = false
    private let key = "recommendations.v2"

    var titles: [RecommendedTitle] { cache?.titles ?? [] }
    var heading: String { Recommendations.heading(cache?.used ?? []) }

    init() {
        UserDefaults.standard.removeObject(forKey: "recommendations.v1")
        cache = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Cache.self, from: $0) }
    }

    func refresh(seeds: [RecommendationSeed], credential: String) async {
        guard !running, !seeds.isEmpty, !credential.isEmpty else { return }
        if let c = cache, c.asked == seeds, Date().timeIntervalSince(c.made) < 24 * 3600 { return }
        running = true
        defer { running = false }

        let lists = await withTaskGroup(of: (Int, [RecommendedTitle]?).self) { group in
            for (i, s) in seeds.enumerated() {
                group.addTask { (i, await TMDBClient.recommendations(for: s, credential: credential)) }
            }
            var out = [[RecommendedTitle]?](repeating: nil, count: seeds.count)
            for await (i, l) in group { out[i] = l }
            return out
        }
        // Pri výpadku ostane posledný známy riadok a skúsi sa to nabudúce.
        guard !Task.isCancelled, lists.allSatisfy({ $0 != nil }) else { return }
        let used = zip(seeds, lists).filter { !($1 ?? []).isEmpty }
        let titles = await TMDBClient.withIMDbIDs(Recommendations.merge(used.map { $0.1 ?? [] }), credential: credential)
        guard !Task.isCancelled else { return }
        let c = Cache(made: Date(), asked: seeds, used: used.map(\.0), titles: titles)
        cache = c
        if let data = try? JSONEncoder().encode(c) { UserDefaults.standard.set(data, forKey: key) }
    }
}
