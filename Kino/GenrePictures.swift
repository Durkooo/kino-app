import Foundation
import Observation

/// Obrázky na dlaždiciach žánrov: najpopulárnejší film žánru, každý najviac raz. Po týždni sa zistia znova.
@MainActor @Observable
final class GenrePictures {
    static let shared = GenrePictures()

    private struct Saved: Codable {
        var made: Date
        /// ID žánru a cesta k obrázku na TMDB.
        var paths: [Int: String]
    }

    private var saved: [String: Saved] = [:]
    @ObservationIgnored private var running: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private let file: URL?

    nonisolated static var cacheFile: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("genre-pictures.json")
    }

    init(file: URL? = GenrePictures.cacheFile) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file) {
            saved = (try? JSONDecoder().decode([String: Saved].self, from: data)) ?? [:]
        }
    }

    func url(_ genre: Int, isMovie: Bool) -> URL? {
        saved[Self.key(isMovie)]?.paths[genre].flatMap { URL(string: "https://image.tmdb.org/t/p/w780\($0)") }
    }

    /// Dokončí sa, aj keď sa výber žánru medzitým zavrie alebo prepne na druhý typ.
    func load(isMovie: Bool, credential: String, now: Date = Date()) async {
        let key = Self.key(isMovie)
        if let s = saved[key], now.timeIntervalSince(s.made) < 7 * 86_400 { return }
        guard !credential.isEmpty else { return }
        if let task = running[key] { return await task.value }
        let task = Task { await fetch(key, genres: Genres.all(isMovie: isMovie), credential: credential, now: now) }
        running[key] = task
        await task.value
        running[key] = nil
    }

    private func fetch(_ key: String, genres: [Genre], credential: String, now: Date) async {
        var found: [Int: [TMDBItem]] = [:]
        await withTaskGroup(of: (Int, [TMDBItem]?).self) { group in
            func ask(_ g: Genre) {
                group.addTask {
                    let query = ["language": "sk-SK", "include_adult": "false", "sort_by": "popularity.desc", "vote_count.gte": "50", "with_genres": String(g.id)]
                    let page = try? await TMDBClient.get(TMDBPage.self, path: "discover/\(key)", query: query, credential: credential)
                    return (g.id, page?.results.compactMap(\.value))
                }
            }
            var waiting = genres[...]
            for g in waiting.prefix(5) { ask(g) }
            waiting = waiting.dropFirst(5)
            for await (id, titles) in group {
                found[id] = titles
                if let g = waiting.popFirst() { ask(g) }
            }
        }
        guard !found.isEmpty else { return }
        // Čo sa nepodarilo, ostane z minula a nabudúce sa skúsi znova.
        let paths = (saved[key]?.paths ?? [:]).merging(Self.choose(found, genres: genres)) { $1 }
        saved[key] = Saved(made: found.count == genres.count ? now : .distantPast, paths: paths)
        if let file, let data = try? JSONEncoder().encode(saved) { try? data.write(to: file, options: .atomic) }
    }

    /// Prednosť má titul, ktorého je to hlavný žáner; ten istý obrázok sa nezopakuje.
    nonisolated static func choose(_ found: [Int: [TMDBItem]], genres: [Genre]) -> [Int: String] {
        var used = Set<Int>(), paths: [Int: String] = [:]
        for g in genres {
            let titles = (found[g.id] ?? []).filter { $0.backdropPath != nil && !used.contains($0.id) }
            guard let t = titles.first(where: { $0.genreIds?.first == g.id }) ?? titles.first, let path = t.backdropPath else { continue }
            used.insert(t.id)
            paths[g.id] = path
        }
        return paths
    }

    private static func key(_ isMovie: Bool) -> String { isMovie ? "movie" : "tv" }
}
