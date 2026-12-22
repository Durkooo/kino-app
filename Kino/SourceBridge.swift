import Foundation

/// Niektoré addony (napr. Sosáč) majú vlastné ID a k IMDb ID (tt…) nevrátia nič.
/// Film/epizódu tak dohľadáme v ich vyhľadávaní podľa názvu a roka a streamy vypýtame cez ich ID.
enum SourceBridge {
    struct Result {
        var streams: [StreamItem] = []
        /// Krátke vysvetlenie, keď nič nenašlo (zobrazí sa pod zoznamom zdrojov).
        var note: String?
    }

    static func streams(addon: InstalledAddon, target: PlaybackTarget) async -> [StreamItem] {
        await resolve(addon: addon, target: target).streams
    }

    static func resolve(addon: InstalledAddon, target: PlaybackTarget) async -> Result {
        guard let cat = (addon.manifest.catalogs ?? []).first(where: { $0.type == target.type && $0.isSearchCatalog }) else {
            return Result(note: "addon nemá vyhľadávanie")
        }
        var hit: MetaItem?
        var failed = false
        for q in queries(for: target.name) {
            do {
                let hits = try await AddonClient.catalog(addon, cat, search: q)
                if let m = bestMatch(in: hits, target: target) { hit = m; break }
            } catch {
                failed = true
            }
        }
        guard let hit else {
            let y = target.year.map { " (\($0))" } ?? ""
            return Result(note: failed ? "addon neodpovedal pri hľadaní „\(target.name)“"
                                       : "„\(target.name)“\(y) sa v addone nenašlo")
        }

        if target.type == "series" {
            guard let s = target.season, let e = target.episode,
                  let meta = try? await AddonClient.meta(addon, type: "series", id: hit.id),
                  let video = meta.videos?.first(where: { ($0.season ?? 1) == s && $0.episodeNumber == e })
            else { return Result(note: "seriál nájdený, ale epizóda S\(target.season ?? 0)E\(target.episode ?? 0) nie") }
            let st = (try? await AddonClient.streams(addon, type: "series", id: video.id)) ?? []
            return Result(streams: st, note: st.isEmpty ? "epizóda nájdená, ale bez zdrojov" : nil)
        }
        let st = (try? await AddonClient.streams(addon, type: target.type, id: hit.id)) ?? []
        return Result(streams: st, note: st.isEmpty ? "film nájdený („\(hit.name)“), ale bez zdrojov" : nil)
    }

    /// Hľadané frázy: celý názov, potom skrátené (pred dvojbodkou / pomlčkou, bez úvodného "The").
    static func queries(for name: String) -> [String] {
        var out: [String] = []
        func add(_ s: String) {
            let t = s.trimmingCharacters(in: .whitespaces)
            if t.count >= 2 && !out.contains(where: { normalize($0) == normalize(t) }) { out.append(t) }
        }
        add(name)
        for sep in [":", " - ", " – "] {
            if let r = name.range(of: sep) { add(String(name[..<r.lowerBound])) }
        }
        if name.lowercased().hasPrefix("the ") { add(String(name.dropFirst(4))) }
        return out
    }

    // MARK: Párovanie názvov

    static func normalize(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// "Zapomenutý ostrov - (Forgotten Island) - EN, CZ - (2026)" → názvy [CZ, originál] a rok.
    static func parse(_ name: String) -> (titles: [String], year: Int?) {
        var text = name
        var year: Int?
        if let r = text.range(of: #"\(\d{4}\)\s*$"#, options: .regularExpression) {
            year = Int(text[r].filter(\.isNumber))
            text.removeSubrange(r)
        }
        let parts = text.components(separatedBy: " - ").map { $0.trimmingCharacters(in: .whitespaces) }
        var titles: [String] = []
        if let first = parts.first, !first.isEmpty { titles.append(first) }
        for p in parts.dropFirst() where p.hasPrefix("(") && p.hasSuffix(")") {
            titles.append(String(p.dropFirst().dropLast()))
        }
        return (titles, year)
    }

    static func bestMatch(in items: [MetaItem], target: PlaybackTarget) -> MetaItem? {
        let want = normalize(target.name)
        guard !want.isEmpty else { return nil }
        let candidates = items.filter { item in
            let p = parse(item.name)
            guard p.titles.contains(where: { normalize($0) == want }) else { return false }
            if let ty = target.year, let y = p.year { return abs(ty - y) <= 1 }
            return true
        }
        // Presná zhoda roka má prednosť.
        if let ty = target.year, let exact = candidates.first(where: { parse($0.name).year == ty }) { return exact }
        if let c = candidates.first { return c }

        // Voľnejšia zhoda: názov začína/obsahuje hľadaný, ale len pri presnom roku (a dosť dlhom názve).
        guard let ty = target.year, want.count >= 5 else { return nil }
        return items.first { item in
            let p = parse(item.name)
            return p.year == ty && p.titles.contains { t in
                let n = normalize(t)
                return n.hasPrefix(want) || want.hasPrefix(n) && n.count >= 5
            }
        }
    }
}
