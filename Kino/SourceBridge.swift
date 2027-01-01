import Foundation

/// Niektoré addony (napr. Sosáč) majú vlastné ID a k IMDb ID (tt…) nevrátia nič.
/// Film/epizódu tak dohľadáme v ich vyhľadávaní podľa názvu a roka a streamy vypýtame cez ich ID.
enum SourceBridge {
    struct Result {
        var streams: [StreamItem] = []
        /// Krátke vysvetlenie, keď nič nenašlo (zobrazí sa pod zoznamom zdrojov).
        var note: String?
        /// Niektorá otázka zlyhala, takže prázdny výsledok neznamená, že addon titul nemá.
        var failed = false
    }

    static func streams(addon: InstalledAddon, target: PlaybackTarget) async -> [StreamItem] {
        await resolve(addon: addon, target: target).streams
    }

    /// Zdroje z addonu, najprv pod ID, ktoré titul má, potom podľa názvu.
    static func all(from addon: InstalledAddon, for target: PlaybackTarget) async -> Result {
        let type = target.type, id = target.videoId
        var failed = false
        if addon.manifest.supports(resource: "stream", type: type, id: id) {
            let s = try? await AddonClient.streams(addon, type: type, id: id)
            if let s, !s.isEmpty { return Result(streams: s) }
            failed = s == nil
        }
        guard id.hasPrefix("tt") else { return Result(failed: failed) }
        var r = await resolve(addon: addon, target: target)
        if failed { r.failed = true }
        return r
    }

    static func resolve(addon: InstalledAddon, target: PlaybackTarget) async -> Result {
        // Titul otvorený z katalógu tohto addonu: jeho ID už poznáme, netreba ho hľadať.
        for own in await TitleLinks.shared.own(of: target) where addon.manifest.owns(own.id) {
            let r = await sources(of: own, isEpisode: await TitleLinks.shared.isEpisode(own.id), addon: addon, target: target)
            if !r.streams.isEmpty { return r }
        }
        guard let cat = (addon.manifest.catalogs ?? []).first(where: { $0.type == target.type && $0.isSearchCatalog }) else {
            return Result(note: "addon nemá vyhľadávanie")
        }
        var names = [target.name]
        var year = target.year
        var results: [MetaItem] = []
        var asked = Set<String>()
        var failed = false

        func ask(_ query: String) async -> MetaItem? {
            guard asked.count < 6, asked.insert(normalize(query)).inserted else { return nil }
            do {
                let found = try await AddonClient.catalog(addon, cat, search: query)
                results += found
                return exactMatch(in: found, names: names, year: year)
            } catch {
                failed = true
                return nil
            }
        }

        // Kým addon hľadá podľa názvu, ktorý máme, zistia sa aj ostatné: Kolya je v ňom len ako Kolja.
        let info = Task { await LocalTitles.shared.title(imdbID: target.metaId, credential: TMDBStore.savedCredential) }
        // Bez roka by sa mohol nájsť starší film s rovnakým názvom.
        if year == nil { year = await info.value?.year }
        var hit = await ask(target.name)
        if hit == nil {
            names += await info.value?.names ?? []
            hit = exactMatch(in: results, names: names, year: year)
            let queries = names + names.flatMap(shortened)
            for q in queries where hit == nil && !Task.isCancelled { hit = await ask(q) }
        }
        guard let hit = hit ?? looseMatch(in: results, names: names, year: year) else {
            let y = year.map { " (\($0))" } ?? ""
            return Result(note: failed ? "neodpovedal pri hľadaní „\(target.title)“"
                                       : "„\(target.title)“\(y) sa nenašlo", failed: failed)
        }

        return await sources(of: hit, isEpisode: false, addon: addon, target: target)
    }

    /// - Parameter hit: titul pod ID, ktoré addon pozná; `isEpisode` = je to rovno hľadaná časť.
    private static func sources(of hit: MetaItem, isEpisode: Bool, addon: InstalledAddon, target: PlaybackTarget) async -> Result {
        if target.type == "series" && !isEpisode {
            guard let s = target.season, let e = target.episode,
                  let meta = try? await AddonClient.meta(addon, type: "series", id: hit.id),
                  let video = meta.videos?.first(where: { ($0.season ?? 1) == s && $0.episodeNumber == e })
            else { return Result(note: "seriál nájdený, ale epizóda S\(target.season ?? 0)E\(target.episode ?? 0) nie") }
            let st = try? await AddonClient.streams(addon, type: "series", id: video.id)
            return Result(streams: st ?? [], note: st?.isEmpty == false ? nil : "epizóda nájdená, ale bez zdrojov", failed: st == nil)
        }
        let st = try? await AddonClient.streams(addon, type: target.type, id: hit.id)
        return Result(streams: st ?? [], note: st?.isEmpty == false ? nil : "titul nájdený („\(hit.name)“), ale bez zdrojov", failed: st == nil)
    }

    /// Kratšie podoby názvu: pred dvojbodkou / pomlčkou a bez úvodného „The“.
    static func shortened(_ name: String) -> [String] {
        var out = [":", " - ", " – "].compactMap { sep in name.range(of: sep).map { String(name[..<$0.lowerBound]) } }
        if name.lowercased().hasPrefix("the ") { out.append(String(name.dropFirst(4))) }
        return out.map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count >= 2 }
    }

    // MARK: Párovanie názvov

    static func normalize(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// "Zapomenutý ostrov - (Forgotten Island) - EN, CZ - (2026)" → názvy [CZ, originál] a rok.
    static func parse(_ name: String) -> (titles: [String], year: Int?) {
        var text = name
        if let r = text.range(of: part, options: .regularExpression) { text.removeSubrange(r) }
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

    private static let part = #"\s*-\s*\d{1,3}x\d{1,4}\s*$"#

    /// "Chirurgové - (Grey's Anatomy) - CZ - (2005) - 23x5" → séria 23, časť 5
    static func episode(in name: String) -> (season: Int, episode: Int)? {
        guard let r = name.range(of: part, options: .regularExpression) else { return nil }
        let n = name[r].components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        return n.count == 2 ? (n[0], n[1]) : nil
    }

    /// Rovnaký názov (ktorýkoľvek zo známych) a rok najviac o jeden vedľa.
    static func exactMatch(in items: [MetaItem], names: [String], year: Int?) -> MetaItem? {
        let want = Set(names.map(normalize)).subtracting([""])
        let candidates = items.filter { item in
            let p = parse(item.name)
            guard (p.titles + item.aliases).contains(where: { want.contains(normalize($0)) }) else { return false }
            if let year, let y = p.year { return abs(year - y) <= 1 }
            return true
        }
        // Presná zhoda roka má prednosť.
        return candidates.first { year != nil && parse($0.name).year == year } ?? candidates.first
    }

    /// Názov sa začína hľadaným alebo naopak, ale len pri presnom roku a dosť dlhom názve.
    static func looseMatch(in items: [MetaItem], names: [String], year: Int?) -> MetaItem? {
        guard let year else { return nil }
        let want = names.map(normalize).filter { $0.count >= 5 }
        return items.first { item in
            let p = parse(item.name)
            return p.year == year && (p.titles + item.aliases).map(normalize).contains { n in
                want.contains { n.hasPrefix($0) || $0.hasPrefix(n) && n.count >= 5 }
            }
        }
    }
}
