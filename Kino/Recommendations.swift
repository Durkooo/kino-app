import Foundation

struct RecommendedTitle: Codable, Hashable, Identifiable {
    var tmdbID: Int
    var isMovie: Bool
    var title: String
    var originalTitle: String?
    var poster: String?
    var year: Int?
    var imdbID: String? = nil
    var rating: Double? = nil
    /// Neskorší diel tej istej série.
    var isSequel: Bool? = nil

    var id: String { "\(isMovie ? "movie" : "tv")-\(tmdbID)" }

    /// Pod plagát: „2010 · po česky“, pri pokračovaní „ďalší diel · 2010“ alebo „ďalší diel · po česky“.
    func caption(dubbing: String?) -> String? {
        let year = year.map(String.init)
        let parts = isSequel == true ? ["ďalší diel", dubbing ?? year] : [year, dubbing]
        return parts.contains { $0 != nil } ? parts.compactMap { $0 }.joined(separator: " · ") : nil
    }
}

extension RecommendedTitle {
    init(_ t: TMDBItem, isMovie: Bool, isSequel: Bool? = nil) {
        self.init(tmdbID: t.id, isMovie: isMovie, title: t.displayName, originalTitle: t.originalTitle ?? t.originalName,
                  poster: t.posterURL, year: t.year, rating: t.rating, isSequel: isSequel)
    }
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

/// Tituly, ktoré už poznáš: pozreté alebo uložené v Mojom zozname.
struct KnownTitles: Equatable {
    private struct Known: Equatable {
        var year: Int?
        /// Pri seriáli s IMDb ID sa rok podľa zdroja môže líšiť.
        var isLoose = false
    }

    private var ids: Set<String> = []
    /// Názvy a roky titulov s IMDb ID. Rozhodujú, len keď hľadaný titul svoje IMDb ID nemá.
    private var linked: [String: [Known]] = [:]
    /// Tituly z addonov s vlastným ID (Sosáč) sa inak ako podľa názvu a roka spoznať nedajú.
    private var unlinked: [String: [Known]] = [:]

    init(ids: Set<String> = [], progress: [WatchProgress] = [], watchlist: [MetaItem] = []) {
        self.ids = ids
        for p in progress { add(p.metaId, p.type, [p.name, p.localName].compactMap { $0 }, p.year) }
        for w in watchlist { add(w.id, w.type, [w.name], w.releaseInfo.flatMap { Int($0.prefix(4)) }) }
    }

    func contains(_ t: RecommendedTitle) -> Bool {
        contains(id: t.imdbID, names: [t.title, t.originalTitle].compactMap { $0 }, year: t.year, isMovie: t.isMovie)
    }

    /// - Parameter strict: podľa názvu len vtedy, keď sedí aj rok. Značka na cudzom plagáte je horšia než žiadna.
    func contains(id: String?, names: [String], year: Int?, isMovie: Bool, strict: Bool = false) -> Bool {
        if let id, ids.contains(id) { return true }
        func match(_ known: [String: [Known]]) -> Bool {
            !known.isEmpty && names.contains { name in
                (known[Self.key(name, isMovie)] ?? []).contains { k in
                    guard let a = k.year, let b = year else { return !strict }
                    return abs(a - b) <= 1 || k.isLoose && !strict
                }
            }
        }
        return match(unlinked) || id?.hasPrefix("tt") != true && match(linked)
    }

    private mutating func add(_ id: String, _ type: String, _ names: [String], _ year: Int?) {
        for n in names {
            let known = Recommendations.names(id: id, name: n)
            for k in Set(known.names.map { Self.key($0, type == "movie") }) {
                if id.hasPrefix("tt") {
                    linked[k, default: []].append(Known(year: year, isLoose: type != "movie"))
                } else {
                    unlinked[k, default: []].append(Known(year: year ?? known.year))
                }
            }
        }
    }

    private static func key(_ name: String, _ isMovie: Bool) -> String { (isMovie ? "m:" : "s:") + SourceBridge.normalize(name) }
}

enum Recommendations {
    /// Naposledy pozerané filmy (alebo seriály), najnovšie prvé, dopozerané aj rozpozerané.
    /// Čo je odstránené z „Pokračovať v pozeraní“, nie je ani tu.
    static func recent(_ progress: [WatchProgress], movies: Bool, hidden: Set<String> = [], limit: Int = 10,
                       now: Date = Date()) -> [RecommendationSeed] {
        // Aj s odstránenými, aby sa film nevrátil pod svojím druhým ID.
        var seen: [RecommendationSeed] = []
        var out: [RecommendationSeed] = []
        for p in progress.sorted(by: { $0.updated > $1.updated }) where p.type == (movies ? "movie" : "series") && p.moved != true {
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
    /// - Parameter keeps: čo ostáva, aj keď to už poznáš (práve uložené do zoznamu).
    static func sections(_ seeds: [RecommendationSeed], known: KnownTitles, keeps: (RecommendedTitle) -> Bool = { _ in false },
                         titles: (String) -> [RecommendedTitle]?) -> [Suggestions] {
        var shown = Set<String>()
        return seeds.map { s in
            guard let all = titles(s.id)?.filter({ keeps($0) || !known.contains($0) }) else { return Suggestions(seed: s, titles: nil) }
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
            let next = try await sequels(of: detail, credential: credential)
            let pools = [detail.recommendations, detail.similar].map { list in
                (list?.results ?? []).compactMap(\.value).filter { t in !next.contains { $0.id == t.id } }
            }
            return next.map { RecommendedTitle($0, isMovie: true, isSequel: true) }
                + SimilarMovieEngine.rank(source: detail, pools: pools, directorMovieIDs: []).map { RecommendedTitle($0.item, isMovie: seed.isMovie) }
        } catch TMDBError.http(404) {
            return []
        } catch {
            return nil
        }
    }

    /// Neskoršie diely tej istej série, ktoré už vyšli, najbližší prvý. Seriály TMDB do sérií nespája.
    private static func sequels(of film: TMDBMovieDetail, credential: String) async throws -> [TMDBItem] {
        guard let series = film.belongsToCollection, let mine = film.releaseDate, !mine.isEmpty else { return [] }
        let today = Episodes.today
        let later = try await collection(series.id, credential: credential).filter { p in
            p.posterPath != nil && (p.releaseDate.map { $0 > mine && $0 <= today } ?? false)
        }
        return Array(later.sorted { ($0.releaseDate ?? "") < ($1.releaseDate ?? "") }.prefix(3))
    }

    /// nil = TMDB titul nepozná.
    private static func tmdbID(of seed: RecommendationSeed, credential: String) async throws -> Int? {
        if seed.id.hasPrefix("tt") {
            let found = try await find(seed.id, credential: credential)
            return (seed.isMovie ? found.movie : found.series)?.id
        }
        return try await match(names: seed.names, year: seed.year, isMovie: seed.isMovie, credential: credential)?.item.id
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
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("recommendations-2.json")
    }

    init(file: URL? = RecommendationsModel.cacheFile) {
        for old in ["recommendations.v1", "recommendations.v2"] { UserDefaults.standard.removeObject(forKey: old) }
        // V staršom súbore nie sú ďalšie diely ani hodnotenia.
        if let old = file?.deletingLastPathComponent().appendingPathComponent("recommendations.json"), old != file {
            try? FileManager.default.removeItem(at: old)
        }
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
