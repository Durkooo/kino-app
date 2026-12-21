import Foundation

/// Niektoré addony (napr. Sosáč) majú vlastné ID a k IMDb ID (tt…) nevrátia nič.
/// Film/epizódu tak dohľadáme v ich vyhľadávaní podľa názvu a roka a streamy vypýtame cez ich ID.
enum SourceBridge {
    static func streams(addon: InstalledAddon, target: PlaybackTarget) async -> [StreamItem] {
        guard let cat = (addon.manifest.catalogs ?? []).first(where: { $0.type == target.type && $0.isSearchCatalog }),
              let hits = try? await AddonClient.catalog(addon, cat, search: target.name),
              let hit = bestMatch(in: hits, target: target) else { return [] }

        if target.type == "series" {
            guard let s = target.season, let e = target.episode,
                  let meta = try? await AddonClient.meta(addon, type: "series", id: hit.id),
                  let video = meta.videos?.first(where: { ($0.season ?? 1) == s && $0.episodeNumber == e })
            else { return [] }
            return (try? await AddonClient.streams(addon, type: "series", id: video.id)) ?? []
        }
        return (try? await AddonClient.streams(addon, type: target.type, id: hit.id)) ?? []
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
        return candidates.first
    }
}
