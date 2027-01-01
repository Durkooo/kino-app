import Foundation

/// Porovnávanie hľadaného textu s názvami, aj keď v ňom je preklep.
enum Spelling {
    /// Od tejto podobnosti ide o ten istý názov s preklepom.
    static let similar = 0.7

    static func words(_ text: String) -> [[Character]] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.map(Array.init)
    }

    /// Každé hľadané slovo je v niektorom z názvov, posledné môže byť ešte nedopísané.
    static func fits(_ query: String, _ names: [String]) -> Bool {
        let wanted = words(query)
        return !wanted.isEmpty && names.contains { n in
            let w = words(n)
            return wanted.allSatisfy { q in w.contains { $0.starts(with: q) } }
        }
    }

    /// 1 = rovnaké, 0 = nič spoločné. Medzery nerozhodujú („samdoma“) a názov môže pokračovať ďalej.
    static func likeness(_ query: String, _ names: [String]) -> Double {
        let q = Array(words(query).joined())
        guard q.count >= 3 else { return 0 }
        var best = 0.0
        for n in names {
            let w = words(n)
            // Hľadať sa dá aj podľa slova uprostred názvu.
            for start in w.indices {
                let text = Array(w[start...].joined().prefix(q.count + 4))
                // Krátky názov v dlhom hľadaní nie je zhoda: „Duna“ nie je „Dunajská kráľovná“.
                guard text.count * 2 >= q.count else { continue }
                best = max(best, 1 - Double(distance(q, text)) / Double(q.count))
            }
        }
        return best
    }

    /// Koľko preklepov delí hľadaný text od začiatku názvu. Prehodené susedné písmená sú jeden.
    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var before: [Int] = [], last = Array(0...b.count)
        for i in a.indices {
            var row = [i + 1]
            for j in b.indices {
                var d = min(last[j + 1] + 1, row[j] + 1, last[j] + (a[i] == b[j] ? 0 : 1))
                if i > 0, j > 0, a[i] == b[j - 1], a[i - 1] == b[j] { d = min(d, before[j - 1] + 1) }
                row.append(d)
            }
            before = last
            last = row
        }
        return last.min() ?? a.count
    }

    /// Začiatky slov; preklep býva skôr na konci a TMDB podľa nich názov nájde.
    static func shortened(_ query: String) -> String {
        words(query).map { String($0.prefix(max(3, $0.count * 3 / 5))) }.joined(separator: " ")
    }
}

/// Náprava hľadania: keď TMDB na text nič poriadne nenájde, skúsi sa to inak a vyberú sa názvy, ktoré sa naň podobajú.
enum SearchRepair {
    static func names(_ t: TMDBItem) -> [String] { [t.title, t.name, t.originalTitle, t.originalName].compactMap { $0 } }

    /// Našlo sa, čo je napísané, a nie je to len neznámy film s názvom podobným preklepu.
    static func isNeeded(_ query: String, found: [TMDBItem]) -> Bool {
        Spelling.words(query).joined().count >= 4 && !found.contains { ($0.voteCount ?? 0) >= 50 && Spelling.fits(query, names($0)) }
    }

    /// Podobné prvé, za nimi zvyšok toho, čo sa našlo.
    /// - Parameter hints: názvy, pod ktorými titul našiel niekto iný (Cinemeta pozná aj cudzie)
    static func rank(_ query: String, found: [TMDBItem], extra: [(item: TMDBItem, hint: String)]) -> [TMDBItem]? {
        func key(_ t: TMDBItem) -> String { "\(t.mediaType ?? "") \(t.id)" }
        var seen = Set<String>()
        let all = (found.map { ($0, "") } + extra.map { ($0.item, $0.hint) }).filter { seen.insert(key($0.0)).inserted }
        let scored = all.enumerated().compactMap { i, c -> (item: TMDBItem, score: Double, place: Int)? in
            let like = Spelling.likeness(query, names(c.0) + (c.1.isEmpty ? [] : [c.1]))
            guard like >= Spelling.similar else { return nil }
            // Z podobných skôr ten, ktorý pozná viac ľudí.
            return (c.0, like + 0.2 * min(1, log10(Double((c.0.voteCount ?? 0) + 1)) / 4), i)
        }
        guard !scored.isEmpty else { return nil }
        let best = scored.sorted { ($1.score, $0.place) < ($0.score, $1.place) }.map(\.item)
        let shown = Set(best.map(key))
        return best + found.filter { !shown.contains(key($0)) }
    }

    /// - Parameter rows: výsledky z addonov; Cinemeta preklepy v názvoch zvláda
    /// - Returns: nil, keď sa nič podobné nenašlo
    static func titles(_ query: String, found: [TMDBItem], rows: [CatalogRow], credential: String) async -> [TMDBItem]? {
        guard !credential.isEmpty else { return nil }
        let lists = ["movie", "series"].map { type in
            var seen = Set<String>()
            return rows.flatMap(\.items).filter { $0.type == type && $0.id.hasPrefix("tt") && seen.insert($0.id).inserted }.prefix(6)
        }
        let extra = await withTaskGroup(of: (Int, TMDBItem?, String).self) { group in
            for (i, m) in lists.joined().enumerated() {
                group.addTask {
                    let r = try? await TMDBClient.find(m.id, credential: credential)
                    return (i, (r?.movie ?? r?.series)?.typed(r?.movie != nil ? "movie" : "tv"), m.name)
                }
            }
            var all: [(Int, TMDBItem, String)] = []
            for await (i, t, name) in group { if let t, t.posterPath != nil { all.append((i, t, name)) } }
            return all.sorted { $0.0 < $1.0 }.map { (item: $0.1, hint: $0.2) }
        }
        if let r = rank(query, found: found, extra: extra) { return r }
        let short = Spelling.shortened(query)
        guard short != query.lowercased() else { return nil }
        let wider = await TMDBClient.search(short, credential: credential).titles
        return rank(query, found: found, extra: extra + wider.map { (item: $0, hint: "") })
    }
}
