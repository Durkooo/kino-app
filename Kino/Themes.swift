import Foundation

/// Tematický výber: Vianoce, Oscary alebo filmová séria v správnom poradí.
struct FilmTheme: Identifiable, Hashable {
    enum Group: String, CaseIterable, Identifiable {
        case christmas = "Vianoce", oscars = "Oscary", series = "Filmové série"
        var id: String { rawValue }
    }

    let id: String
    let group: Group
    let title: String
    /// „podľa deja“, keď sa dá pozerať vo viacerých poradiach.
    let note: String?
    let films: [MetaItem]

    /// Na poradí záleží, filmy sa číslujú.
    var isOrdered: Bool { group == .series }
    var fullTitle: String { note.map { "\(title) (\($0))" } ?? title }
    var row: CatalogRow { CatalogRow(id: "theme/" + id, title: fullTitle, items: films, isOrdered: isOrdered) }

    /// „8 filmov · pozreté 3“
    func caption(watched: Int) -> String {
        [plural(films.count, "film", "filmy", "filmov"), watched == films.count ? "všetky pozreté" : watched > 0 ? "pozreté \(watched)" : nil].compactMap { $0 }.joined(separator: " · ")
    }

    /// Obrázok: pri sérii prvý diel, ktorý ešte nebol pozretý.
    func cover(isWatched: (MetaItem) -> Bool) -> MetaItem? { (isOrdered ? films.first { !isWatched($0) } : nil) ?? films.first }

    static let all = parse(ThemeList.text)

    static func parse(_ text: String) -> [FilmTheme] {
        var out: [FilmTheme] = []
        var head: (id: String, group: Group, title: String, note: String?)?
        var films: [MetaItem] = []
        func finish() {
            if let h = head, !films.isEmpty { out.append(FilmTheme(id: h.id, group: h.group, title: h.title, note: h.note, films: films)) }
            head = nil
            films = []
        }
        for line in text.split(separator: "\n") {
            let p = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            if line.hasPrefix("@") {
                finish()
                if p.count == 4, let g = Group(rawValue: p[1]) { head = (String(p[0].dropFirst()), g, p[2], p[3].isEmpty ? nil : p[3]) }
            } else if p.count == 3 {
                var m = MetaItem(id: p[0], type: "movie", name: p[1], poster: "https://images.metahub.space/poster/medium/\(p[0])/img")
                m.releaseInfo = p[2]
                films.append(m)
            }
        }
        finish()
        return out
    }

    /// Od polovice novembra do Troch kráľov sú Vianoce prvé, inak posledné.
    static func groups(_ now: Date = Date(), calendar: Calendar = .current) -> [Group] {
        let d = calendar.dateComponents([.month, .day], from: now)
        let day = (d.month ?? 1) * 100 + (d.day ?? 1)
        return day >= 1115 || day <= 106 ? [.christmas, .oscars, .series] : [.series, .oscars, .christmas]
    }

    static func sorted(_ now: Date = Date(), calendar: Calendar = .current) -> [FilmTheme] {
        groups(now, calendar: calendar).flatMap { g in all.filter { $0.group == g } }
    }
}

/// Výber na Domove aj s tým, koľko z neho je už pozreté.
struct ThemeItem: Identifiable, Hashable {
    let theme: FilmTheme
    let watched: Int
    /// Film, ktorého obrázok je na karte; názov je názov výberu.
    let cover: MetaItem

    var id: String { theme.row.id }
    var caption: String { theme.caption(watched: watched) }
    /// „Dr. No, Goldfinger, Thunderball a ďalšie“
    var names: String {
        let some = theme.films.prefix(6).map(\.name).joined(separator: ", ")
        return theme.films.count > 6 ? some + " a ďalšie" : some
    }

    init(_ theme: FilmTheme, watched ids: Set<String>) {
        self.theme = theme
        watched = theme.films.filter { ids.contains($0.id) }.count
        var m = theme.cover { ids.contains($0.id) } ?? MetaItem(id: theme.id, type: "movie", name: "", poster: nil)
        m.name = theme.title
        cover = m
    }

    static func all(watched: Set<String>, now: Date = Date()) -> [ThemeItem] { FilmTheme.sorted(now).map { ThemeItem($0, watched: watched) } }
}
