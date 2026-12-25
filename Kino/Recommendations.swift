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
}

/// Film alebo seriál z histórie, ku ktorému sa hľadajú návrhy.
struct RecommendationSeed: Hashable, Identifiable {
    /// IMDb ID, alebo vlastné ID addonu (katalógy Sosáča).
    let id: String
    /// Prvý je na obrazovku. Podľa všetkých sa na TMDB hľadá titul bez IMDb ID.
    let names: [String]
    let year: Int?
    let isMovie: Bool
    let poster: String?
    let caption: String
    /// Rozpozeraný film; ten je aj v „Pokračovať v pozeraní“.
    let unfinished: Bool
    /// Názvy na porovnanie (bez diakritiky a medzier).
    let keys: Set<String>

    var name: String { names.first ?? "" }
    var meta: MetaItem { MetaItem(id: id, type: isMovie ? "movie" : "series", name: name, poster: poster) }

    init(_ p: WatchProgress, now: Date = Date()) {
        id = p.metaId
        isMovie = p.type == "movie"
        poster = p.poster
        let known = Recommendations.names(id: p.metaId, name: p.name)
        names = ([p.localName].compactMap { $0 } + known.names).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        keys = Set(names.map(SourceBridge.normalize)).subtracting([""])
        year = p.year ?? known.year
        unfinished = isMovie && !p.isWatched
        let when = NewEpisodes.ago(NewEpisodes.localDay(p.updated), today: NewEpisodes.localDay(now))
        if unfinished {
            caption = "Rozpozerané · " + ResumeItem.left(p.duration - p.position)
        } else {
            caption = p.target.subtitle.map { "\($0) · \(when)" } ?? "Dopozerané \(when)"
        }
    }

    /// Ten istý titul pod iným ID: raz z TMDB, raz z katalógu Sosáča.
    func isTwin(of o: RecommendationSeed) -> Bool {
        guard !(id.hasPrefix("tt") && o.id.hasPrefix("tt")), let a = year, let b = o.year else { return false }
        return abs(a - b) <= 1 && !keys.isDisjoint(with: o.keys)
    }
}

/// Návrhy k jednému titulu; nil = ešte sa nenačítali.
struct Suggestions: Identifiable {
    let seed: RecommendationSeed
    let titles: [RecommendedTitle]?
    var id: String { seed.id }
}

/// Čo sa už nemá navrhovať: pozreté tituly a Môj zoznam.
struct KnownTitles {
    private let ids: Set<String>
    /// Názvy a roky titulov s IMDb ID. Rozhodujú, len keď návrh svoje IMDb ID nemá.
    private var linked: [String: [Int?]] = [:]
    /// Tituly z addonov s vlastným ID (Sosáč) sa inak ako podľa názvu a roka spoznať nedajú.
    private var unlinked: [String: [Int?]] = [:]

    init(ids: Set<String>, progress: [WatchProgress], watchlist: [MetaItem]) {
        self.ids = ids
        for p in progress { add(p.metaId, p.type, [p.name, p.localName].compactMap { $0 }, p.type == "movie" ? p.year : nil) }
        for w in watchlist { add(w.id, w.type, [w.name], w.type == "movie" ? w.releaseInfo.flatMap { Int($0.prefix(4)) } : nil) }
    }

    func contains(_ t: RecommendedTitle) -> Bool {
        if let id = t.imdbID, ids.contains(id) { return true }
        return Self.match(t, unlinked) || t.imdbID == nil && Self.match(t, linked)
    }

    private mutating func add(_ id: String, _ type: String, _ names: [String], _ year: Int?) {
        for n in names {
            let known = Recommendations.names(id: id, name: n)
            for k in Set(known.names.map { Self.key($0, type == "movie") }) {
                if id.hasPrefix("tt") { linked[k, default: []].append(year) } else { unlinked[k, default: []].append(year ?? known.year) }
            }
        }
    }

    private static func key(_ name: String, _ isMovie: Bool) -> String { (isMovie ? "m:" : "s:") + SourceBridge.normalize(name) }

    private static func match(_ t: RecommendedTitle, _ known: [String: [Int?]]) -> Bool {
        guard !known.isEmpty else { return false }
        return [t.title, t.originalTitle].compactMap { $0 }.contains { name in
            (known[key(name, t.isMovie)] ?? []).contains { year in
                guard let a = year, let b = t.year else { return true }
                return abs(a - b) <= 1
            }
        }
    }
}

enum Recommendations {
    /// Naposledy pozerané filmy (alebo seriály), najnovšie prvé, dopozerané aj rozpozerané.
    /// Čo je odstránené z „Pokračovať v pozeraní“, nie je ani tu.
    static func recent(_ progress: [WatchProgress], movies: Bool, hidden: Set<String> = [], limit: Int = 10,
                       now: Date = Date()) -> [RecommendationSeed] {
        // Aj s odstránenými, aby sa film nevrátil pod svojím druhým ID.
        var seen: [RecommendationSeed] = []
        var out: [RecommendationSeed] = []
        for p in progress.sorted(by: { $0.updated > $1.updated }) where p.type == (movies ? "movie" : "series") {
            guard p.position > 30 || p.isWatched || p.dismissed == true, !seen.contains(where: { $0.id == p.metaId }) else { continue }
            let title = RecommendationSeed(p, now: now)
            let twin = seen.contains { $0.isTwin(of: title) }
            seen.append(title)
            guard !twin, p.dismissed != true, !hidden.contains(p.metaId) else { continue }
            out.append(title)
            if out.count == limit { break }
        }
        return out
    }

    /// Návrhy pod jednotlivými titulmi. Čo je už v riadku vyššie, ide na koniec, nech sa neopakuje stále to isté.
    static func sections(_ seeds: [RecommendationSeed], known: KnownTitles,
                         titles: (String) -> [RecommendedTitle]?) -> [Suggestions] {
        var shown = Set<String>()
        return seeds.map { s in
            guard let all = titles(s.id)?.filter({ !known.contains($0) }) else { return Suggestions(seed: s, titles: nil) }
            let sorted = all.filter { !shown.contains($0.id) } + all.filter { shown.contains($0.id) }
            shown.formUnion(all.map(\.id))
            return Suggestions(seed: s, titles: sorted)
        }
    }

    /// Addony s vlastným ID majú v názve všetko naraz: „Kolja - (Kolya) - CZ - (1996)“.
    static func names(id: String, name: String) -> (names: [String], year: Int?) {
        guard !id.hasPrefix("tt") else { return ([name], nil) }
        let p = SourceBridge.parse(name)
        return (p.titles.isEmpty ? [name] : p.titles, p.year)
    }
}

extension TMDBClient {
    /// nil = TMDB neodpovedal, [] = nemá čo navrhnúť.
    static func recommendations(for seed: RecommendationSeed, credential: String) async -> [RecommendedTitle]? {
        do {
            guard let id = try await tmdbID(of: seed, credential: credential) else { return [] }
            // Seriál má v odpovedi rovnaké polia, ktoré potrebuje výpočet podobnosti (žánre, odporúčania, podobné).
            let detail = try await get(TMDBMovieDetail.self, path: "\(seed.isMovie ? "movie" : "tv")/\(id)",
                                       query: ["language": "sk-SK", "append_to_response": "recommendations,similar"],
                                       credential: credential)
            let pools = [detail.recommendations, detail.similar].map { ($0?.results ?? []).compactMap(\.value) }
            return SimilarMovieEngine.rank(source: detail, pools: pools, directorMovieIDs: []).map { s in
                RecommendedTitle(tmdbID: s.item.id, isMovie: seed.isMovie, title: s.item.displayName,
                                 originalTitle: s.item.originalTitle ?? s.item.originalName, poster: s.item.posterURL, year: s.item.year)
            }
        } catch TMDBError.http(404) {
            return []
        } catch {
            return nil
        }
    }

    /// nil = TMDB titul nepozná.
    private static func tmdbID(of seed: RecommendationSeed, credential: String) async throws -> Int? {
        if seed.id.hasPrefix("tt") {
            let found = try await get(TMDBFindResult.self, path: "find/\(seed.id)", query: ["external_source": "imdb_id"],
                                      credential: credential)
            return (seed.isMovie ? found.movieResults : found.tvResults ?? []).compactMap(\.value).first?.id
        }
        for name in seed.names.prefix(2) {
            // S rokom sa nájde aj film s bežným názvom; bez neho ten, pri ktorom má addon rok o jeden vedľa.
            for year in seed.year == nil ? [nil] : [seed.year, nil] {
                var query = ["query": name, "language": "cs-CZ", "include_adult": "false"]
                if let year { query[seed.isMovie ? "year" : "first_air_date_year"] = String(year) }
                let list = try await get(TMDBResultsList.self, path: "search/\(seed.isMovie ? "movie" : "tv")", query: query,
                                         credential: credential)
                let hit = list.results.compactMap(\.value).first { item in
                    guard [item.title, item.name, item.originalTitle, item.originalName].compactMap({ $0 })
                        .contains(where: { seed.keys.contains(SourceBridge.normalize($0)) }) else { return false }
                    guard let a = item.year, let b = seed.year else { return true }
                    return abs(a - b) <= 1
                }
                if let hit { return hit.id }
            }
        }
        return nil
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

/// Návrhy k jednotlivým titulom. Pamätá si ich tri dni, TMDB sa pýta len na tie, ktoré chýbajú.
@MainActor
final class RecommendationsModel: ObservableObject {
    private struct Entry: Codable {
        var made: Date
        var titles: [RecommendedTitle]
    }

    @Published private var entries: [String: Entry] = [:]
    /// Tituly, pri ktorých TMDB naposledy neodpovedal.
    @Published private(set) var failed: Set<String> = []
    private let file: URL?

    /// Nie medzi nastaveniami: tie môžu mať na Apple TV spolu najviac 1 MB.
    nonisolated static var cacheFile: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("recommendations.json")
    }

    init(file: URL? = RecommendationsModel.cacheFile) {
        for old in ["recommendations.v1", "recommendations.v2"] { UserDefaults.standard.removeObject(forKey: old) }
        self.file = file
        if let file, let data = try? Data(contentsOf: file) {
            entries = (try? JSONDecoder().decode([String: Entry].self, from: data)) ?? [:]
        }
    }

    func titles(_ id: String) -> [RecommendedTitle]? { entries[id]?.titles }

    /// Postupne odhora, takže prvé návrhy sú na obrazovke hneď.
    func refresh(_ seeds: [RecommendationSeed], credential: String) async {
        guard !credential.isEmpty else { return }
        let todo = seeds.filter { s in entries[s.id].map { Date().timeIntervalSince($0.made) > 3 * 86_400 } ?? true }
        failed.subtract(todo.map(\.id))
        var misses = 0
        for s in todo {
            let found = await TMDBClient.recommendations(for: s, credential: credential)
            if Task.isCancelled { return }
            guard let found else {
                failed.insert(s.id)
                misses += 1
                guard misses < 2 else {
                    // TMDB zjavne nejde, na ostatné sa netreba pýtať po jednom.
                    failed.formUnion(todo.map(\.id).filter { entries[$0] == nil })
                    return
                }
                continue
            }
            misses = 0
            let titles = await TMDBClient.withIMDbIDs(found, credential: credential)
            if Task.isCancelled { return }
            entries[s.id] = Entry(made: Date(), titles: titles)
            save()
            // TMDB dovolí asi 40 otázok za sekundu, jeden titul ich potrebuje do 22.
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
    }

    private func save() {
        for (id, _) in entries.sorted(by: { $0.value.made > $1.value.made }).dropFirst(30) { entries[id] = nil }
        if let file, let data = try? JSONEncoder().encode(entries) { try? data.write(to: file, options: .atomic) }
    }
}
