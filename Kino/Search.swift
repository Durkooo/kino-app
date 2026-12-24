import Foundation

/// Jeden výsledok hľadania bez ohľadu na to, odkiaľ prišiel (TMDB alebo addon).
struct SearchHit: Identifiable, Hashable {
    enum Origin: Hashable {
        case tmdb(TMDBItem)
        case addon(MetaItem)
    }

    let origin: Origin
    let title: String
    let poster: String?
    let isMovie: Bool
    let year: Int?

    var id: String {
        switch origin {
        case .tmdb(let t): return "tmdb-\(isMovie ? "movie" : "tv")-\(t.id)"
        case .addon(let m): return "addon-\(m.id)"
        }
    }

    var caption: String {
        [isMovie ? "Film" : "Seriál", year.map(String.init)].compactMap { $0 }.joined(separator: " · ")
    }
}

enum SearchMerger {
    /// TMDB výsledky (hľadajú aj podľa slovenského názvu) a za nimi tituly, ktoré majú len addony.
    static func merge(tmdb: [TMDBItem], rows: [CatalogRow]) -> [SearchHit] {
        var out: [SearchHit] = []
        // Kľúč = typ + názov; hodnota = roky, pod ktorými sme ho už pridali.
        var known: [String: [Int?]] = [:]

        func key(_ title: String, _ isMovie: Bool) -> String {
            (isMovie ? "m:" : "s:") + SourceBridge.normalize(title)
        }
        func isKnown(_ titles: [String], _ isMovie: Bool, _ year: Int?) -> Bool {
            titles.contains { t in
                (known[key(t, isMovie)] ?? []).contains { y in
                    guard let y, let year else { return true }
                    return abs(y - year) <= 1
                }
            }
        }
        func remember(_ titles: [String], _ isMovie: Bool, _ year: Int?) {
            for t in Set(titles) { known[key(t, isMovie), default: []].append(year) }
        }

        for t in tmdb {
            let isMovie = t.mediaType != "tv"
            out.append(SearchHit(origin: .tmdb(t), title: t.displayName, poster: t.posterURL, isMovie: isMovie, year: t.year))
            remember([t.title, t.name, t.originalTitle, t.originalName].compactMap { $0 }, isMovie, t.year)
        }

        for item in rows.flatMap(\.items) where item.type == "movie" || item.type == "series" {
            // Tituly s IMDb ID má TMDB tiež; z addonov pridávame len to, čo TMDB nenašlo.
            if !tmdb.isEmpty && item.id.hasPrefix("tt") { continue }
            let isMovie = item.type == "movie"
            let parsed = SourceBridge.parse(item.name)
            let year = parsed.year ?? item.releaseInfo.flatMap { Int($0.prefix(4)) }
            let titles = parsed.titles.isEmpty ? [item.name] : parsed.titles
            if isKnown(titles, isMovie, year) { continue }
            remember(titles, isMovie, year)
            out.append(SearchHit(origin: .addon(item), title: titles[0], poster: item.poster, isMovie: isMovie, year: year))
        }
        return out
    }
}
