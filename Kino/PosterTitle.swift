import Foundation

/// Titul na plagáte, nech je z TMDB, z addonu alebo z návrhov.
struct PosterTitle: Hashable {
    /// IMDb ID alebo vlastné ID addonu. Tituly z TMDB ho nemajú, kým sa nezistí.
    var id: String?
    var tmdbID: Int?
    var type: String
    /// Názov presne tak, ako ho poslal addon.
    var raw: String
    /// Prvý je na obrazovku, podľa všetkých sa titul hľadá v histórii.
    var names: [String]
    var year: Int?
    var poster: String?
    /// 0 až 10
    var rating: Double?

    var isMovie: Bool { type == "movie" }
    var name: String { names.first ?? raw }
    var ratingText: String? { rating.map(Rating.text) }
}

/// Značky na plagáte.
struct PosterMarks: Equatable {
    var isWatched = false
    var isSaved = false
}

enum Rating {
    /// Cinemeta a TMDB hodnotia do desať, Sosáč v percentách.
    /// - Parameter isOwn: titul z addonu s vlastným ID. Celé číslo do desať môže byť aj veľmi zlých 8 %, preto radšej nič.
    static func value(_ text: String?, isOwn: Bool = false) -> Double? {
        guard let text = text?.replacingOccurrences(of: ",", with: "."), let v = Double(text), v > 0, v <= 100 else { return nil }
        if v > 10 { return v / 10 }
        return isOwn && !text.contains(".") ? nil : v
    }

    static func text(_ v: Double) -> String { String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") }
}

extension TMDBItem {
    /// Pár hlasov ešte nič nehovorí.
    var rating: Double? { (voteCount ?? 0) >= 10 ? voteAverage.flatMap { $0 > 0 ? $0 : nil } : nil }
}

extension PosterTitle {
    init(_ m: MetaItem) {
        let known = Recommendations.names(id: m.id, name: m.name)
        self.init(id: m.id, type: m.type, raw: m.name, names: known.names, year: known.year ?? m.releaseInfo.flatMap { Int($0.prefix(4)) },
                  poster: m.poster, rating: Rating.value(m.imdbRating, isOwn: !m.id.hasPrefix("tt")))
    }

    init(_ t: TMDBItem, isMovie: Bool) {
        self.init(tmdbID: t.id, type: isMovie ? "movie" : "series", raw: t.displayName,
                  names: [t.displayName, t.originalTitle ?? t.originalName].compactMap { $0 }, year: t.year, poster: t.posterURL,
                  rating: t.rating)
    }

    init(_ t: RecommendedTitle) {
        self.init(id: t.imdbID, tmdbID: t.tmdbID, type: t.isMovie ? "movie" : "series", raw: t.title,
                  names: [t.title, t.originalTitle].compactMap { $0 }, year: t.year, poster: t.poster, rating: t.rating)
    }

    init(_ h: SearchHit) {
        switch h.origin {
        case .tmdb(let t): self.init(t, isMovie: h.isMovie)
        case .addon(let m): self.init(m)
        }
    }
}

/// Čo je pozreté a čo v Mojom zozname.
struct TitleIndex: Equatable {
    private var watched = KnownTitles()
    private var saved = KnownTitles()

    init() {}

    init(progress: [String: WatchProgress], archive: Set<String>, watchlist: [MetaItem]) {
        let done = progress.values.filter { $0.type == "movie" && $0.isWatched }
        watched = KnownTitles(ids: archive.subtracting(progress.keys).union(done.map(\.metaId)), progress: done)
        saved = KnownTitles(ids: Set(watchlist.map(\.id)), watchlist: watchlist)
    }

    /// - Parameter imdb: ID titulu, ak je známe.
    func marks(for t: PosterTitle, imdb: String?) -> PosterMarks {
        func isIn(_ k: KnownTitles) -> Bool { k.contains(id: imdb ?? t.id, names: t.names, year: t.year, isMovie: t.isMovie, strict: true) }
        return PosterMarks(isWatched: t.isMovie && isIn(watched), isSaved: isIn(saved))
    }
}

/// TMDB má v zoznamoch len vlastné ID, knižnica a addony poznajú IMDb ID. Čo sa raz zistilo, sa pamätá.
final class TitleIDs: @unchecked Sendable {
    static let shared = TitleIDs()

    private let lock = NSLock()
    /// „movie-603“ → „tt0133093“
    private var ids: [String: String] = [:]
    private var isSaving = false
    private let file: URL?

    static var cacheFile: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("title-ids.json")
    }

    init(file: URL? = TitleIDs.cacheFile) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file) {
            ids = (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
        }
        // Staršia verzia si pamätala len filmy, a to medzi nastaveniami.
        let old = "watchlist.tmdbToImdb.v1"
        if let films = UserDefaults.standard.dictionary(forKey: old) as? [String: String] {
            remember(Dictionary(uniqueKeysWithValues: films.map { ("movie-" + $0.key, $0.value) }))
            UserDefaults.standard.removeObject(forKey: old)
        }
    }

    func imdb(_ tmdb: Int, isMovie: Bool) -> String? { locked { ids[Self.key(tmdb, isMovie)] } }

    /// IMDb ID, ku ktorým už TMDB ID poznáme.
    var known: Set<String> { locked { Set(ids.values) } }

    func remember(_ tmdb: Int, isMovie: Bool, imdb: String) { remember([Self.key(tmdb, isMovie): imdb]) }

    private static func key(_ tmdb: Int, _ isMovie: Bool) -> String { "\(isMovie ? "movie" : "tv")-\(tmdb)" }

    private func remember(_ new: [String: String]) {
        let mustSave = locked { () -> Bool in
            guard new.contains(where: { ids[$0.key] != $0.value }) else { return false }
            if ids.count + new.count > 4000 { ids = [:] }
            ids.merge(new) { $1 }
            defer { isSaving = true }
            return !isSaving
        }
        // Naraz ich môže pribudnúť aj sto, zapíšu sa spolu.
        if mustSave { DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) { self.save() } }
    }

    private func save() {
        let all = locked { () -> [String: String] in
            isSaving = false
            return ids
        }
        if let file, let data = try? JSONEncoder().encode(all) { try? data.write(to: file, options: .atomic) }
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
