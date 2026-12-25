import Foundation

/// Žáner podľa TMDB so slovenským názvom.
struct Genre: Identifiable, Hashable {
    let id: Int
    /// Na tlačidle: „Komédie“.
    let name: String
    /// Pri jednom titule: „Komédia“.
    let single: String

    init(_ id: Int, _ name: String, _ single: String) {
        self.id = id
        self.name = name
        self.single = single
    }
}

/// Žánre má TMDB nemenné, preto sa nesťahujú: na obrazovke sú hneď a nezmiznú ani pri výpadku internetu.
enum Genres {
    static let movies = [
        Genre(28, "Akčné", "Akčný"), Genre(16, "Animované", "Animovaný"), Genre(12, "Dobrodružné", "Dobrodružný"),
        Genre(99, "Dokumentárne", "Dokumentárny"), Genre(18, "Drámy", "Dráma"), Genre(14, "Fantasy", "Fantasy"),
        Genre(36, "Historické", "Historický"), Genre(27, "Horory", "Horor"), Genre(10402, "Hudobné", "Hudobný"),
        Genre(35, "Komédie", "Komédia"), Genre(80, "Krimi", "Krimi"), Genre(9648, "Mysteriózne", "Mysteriózny"),
        Genre(10751, "Rodinné", "Rodinný"), Genre(10749, "Romantické", "Romantický"), Genre(878, "Sci-fi", "Sci-fi"),
        Genre(10770, "Televízne", "Televízny"), Genre(53, "Thrillery", "Thriller"), Genre(10752, "Vojnové", "Vojnový"),
        Genre(37, "Westerny", "Western"),
    ]

    static let series = [
        Genre(10759, "Akčné a dobrodružné", "Akčný a dobrodružný"), Genre(16, "Animované", "Animovaný"), Genre(10762, "Detské", "Detský"),
        Genre(99, "Dokumentárne", "Dokumentárny"), Genre(18, "Drámy", "Dráma"), Genre(35, "Komédie", "Komédia"),
        Genre(80, "Krimi", "Krimi"), Genre(9648, "Mysteriózne", "Mysteriózny"), Genre(10764, "Reality show", "Reality show"),
        Genre(10751, "Rodinné", "Rodinný"), Genre(10765, "Sci-fi a fantasy", "Sci-fi a fantasy"),
        Genre(10763, "Spravodajské", "Spravodajský"), Genre(10767, "Talkshow", "Talkshow"), Genre(10766, "Telenovely", "Telenovela"),
        Genre(10768, "Vojnové a politické", "Vojnový a politický"), Genre(37, "Westerny", "Western"),
    ]

    static func all(isMovie: Bool) -> [Genre] { isMovie ? movies : series }

    static func find(_ id: Int?, isMovie: Bool) -> Genre? { all(isMovie: isMovie).first { $0.id == id } }

    /// Ten istý žáner po prepnutí medzi filmami a seriálmi. Niektoré druhá strana nemá, napríklad horory.
    static func counterpart(of id: Int, isMovie: Bool) -> Int? {
        find(id, isMovie: isMovie)?.id ?? (isMovie ? movieFor[id] : seriesFor[id])
    }

    private static let seriesFor = [28: 10759, 12: 10759, 878: 10765, 14: 10765, 10752: 10768]
    private static let movieFor = [10759: 28, 10765: 878, 10768: 10752, 10762: 10751]

    /// „Sci-fi, Dobrodružný“. Zvolený žáner je medzi nimi vždy, inak by titul v zozname vyzeral ako omyl.
    static func line(_ ids: [Int], isMovie: Bool, chosen: Int? = nil, limit: Int = 2) -> String? {
        let known = ids.compactMap { find($0, isMovie: isMovie) }
        var shown = Array(known.prefix(limit))
        if let chosen, let g = known.first(where: { $0.id == chosen }), !shown.contains(g), !shown.isEmpty { shown[shown.count - 1] = g }
        return shown.isEmpty ? nil : shown.map(\.single).joined(separator: ", ")
    }
}
