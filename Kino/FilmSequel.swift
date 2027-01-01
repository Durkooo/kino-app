import Foundation

/// Ďalší diel filmovej série, ktorý sa ponúkne po dopozeraní toho predošlého.
enum FilmSequel {
    /// Diel, ku ktorému je aj zdroj.
    struct Offer: Hashable {
        let target: PlaybackTarget
        /// „2024 · CZ · Full HD · 8,4 GB“
        let details: String
    }

    /// Prvý diel po tomto, ktorý už vyšiel a ešte nebol pozretý.
    static func next(after id: Int, in parts: [TMDBItem], today: String = Episodes.today, isWatched: (TMDBItem) -> Bool = { _ in false }) -> TMDBItem? {
        guard let date = parts.first(where: { $0.id == id })?.releaseDate, !date.isEmpty else { return nil }
        return parts.filter { p in
            guard let d = p.releaseDate, d > date, d <= today, p.id != id, p.posterPath != nil else { return false }
            return !isWatched(p)
        }
        .min { ($0.releaseDate ?? "", $0.id) < ($1.releaseDate ?? "", $1.id) }
    }

    /// Ďalší diel ako cieľ na prehranie; nil, keď film do série nepatrí alebo je posledný.
    /// - Parameter watched: IMDb ID pozretých titulov
    static func find(after imdbID: String, watched: Set<String>, credential: String) async -> PlaybackTarget? {
        guard let film = await LocalTitles.shared.title(imdbID: imdbID, credential: credential), film.isMovie, let series = film.collection,
              let all = try? await TMDBClient.get(TMDBCollection.self, path: "collection/\(series)", query: ["language": "sk-SK"], credential: credential),
              let part = next(after: film.tmdbID, in: all.parts.compactMap(\.value), isWatched: { p in
                  TitleIDs.shared.imdb(p.id, isMovie: true).map(watched.contains) ?? false
              }),
              let item = await TMDBClient.resolveMovie(part, credential: credential), !watched.contains(item.id) else { return nil }
        let original = part.originalTitle.flatMap { $0.isEmpty ? nil : $0 } ?? item.name
        return PlaybackTarget(metaId: item.id, type: "movie", name: original, poster: item.poster, videoId: item.id, season: nil, episode: nil,
                              year: part.year, localName: item.name)
    }
}
