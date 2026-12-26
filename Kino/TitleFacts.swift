import Foundation

/// Čo o titule treba vedieť z TMDB, aby sa dal rozoznať od podobných: poradie v sérii a filmy s podobným názvom.
struct TitleRelatives {
    var parts: [KnownTitle.Part] = []
    var others: [KnownTitle] = []

    /// - Parameters:
    ///   - collection: diely série v jednotlivých jazykoch (vrátane hľadaného titulu).
    ///   - found: výsledky hľadania podobných názvov.
    init(of id: Int, collection: [[TMDBItem]], found: [TMDBItem]) {
        var names: [Int: [String]] = [:]
        var items: [Int: TMDBItem] = [:]
        for i in collection.joined() + found {
            names[i.id, default: []] += [i.title ?? i.name, i.originalTitle ?? i.originalName].compactMap { $0 }
            if items[i.id] == nil { items[i.id] = i }
        }

        // Bez dátumu sú diely, ktoré sa ešte len chystajú.
        let released = { (i: TMDBItem) in i.releaseDate.flatMap { $0.isEmpty ? nil : $0 } ?? "9999" }
        var parts: [Int: Set<KnownTitle.Part>] = [:]
        for list in collection {
            let sorted = list.sorted { released($0) < released($1) }
            for title in [sorted.map { $0.title }, sorted.map { $0.originalTitle }] {
                let known = title.map { $0.flatMap(TitleName.init) }
                for (i, item) in sorted.enumerated() { parts[item.id, default: []].formUnion(TitleSeries.parts(of: i, in: known)) }
            }
        }
        self.parts = Array(parts[id] ?? [])

        let inSeries = Set(collection.joined().map(\.id))
        var seen: Set<Int> = [id]
        for i in (collection.first ?? []) + found where seen.insert(i.id).inserted {
            // Filmy, ktoré takmer nikto nehodnotil, by len miatli: na TMDB sú aj amatérske „Avatar 2“.
            guard inSeries.contains(i.id) || (i.voteCount ?? 0) >= 10 else { continue }
            others.append(KnownTitle(names: names[i.id] ?? [], years: Set([items[i.id]?.year].compactMap { $0 }),
                                     votes: i.voteCount ?? 0, parts: Array(parts[i.id] ?? [])))
        }
    }
}

extension TitleMatcher {
    /// - Parameter info: čo o titule vie TMDB; bez neho sa porovnáva len s názvom z addonu.
    init(_ t: PlaybackTarget, info: LocalTitle? = nil, relatives: TitleRelatives? = nil) {
        let own = Recommendations.names(id: t.metaId, name: t.name)
        self.init(wanted: KnownTitle(names: own.names + [t.localName].compactMap { $0 } + (info?.names ?? []), aliases: info?.aliases ?? [],
                                     years: Set([t.year, own.year, info?.year].compactMap { $0 }), votes: info?.votes ?? 0,
                                     parts: relatives?.parts ?? [], season: t.season),
                  others: relatives?.others ?? [], isSeries: t.type != "movie", season: t.season, episode: t.episode, runtime: info?.runtime)
    }
}

extension TMDBClient {
    /// nil = TMDB neodpovedal.
    static func relatives(of t: LocalTitle, credential: String) async -> TitleRelatives? {
        guard let name = t.names.last else { return nil }
        let kind = t.isMovie ? "movie" : "tv"
        @Sendable func search(_ lang: String) async -> [TMDBItem]? {
            let query = ["query": series(name), "language": lang, "include_adult": "false"]
            return (try? await get(TMDBResultsList.self, path: "search/\(kind)", query: query, credential: credential))?.results.compactMap(\.value)
        }
        @Sendable func parts(_ lang: String) async -> [TMDBItem]? {
            guard let c = t.collection else { return [] }
            return try? await collection(c, language: lang, credential: credential)
        }
        async let a = search("cs-CZ")
        async let b = search("sk-SK")
        async let c = parts("cs-CZ")
        async let d = parts("sk-SK")
        guard let cs = await a, let sk = await b, let csParts = await c, let skParts = await d else { return nil }
        return TitleRelatives(of: t.tmdbID, collection: [csParts, skParts].filter { !$0.isEmpty }, found: cs + sk)
    }

    /// Diely série. Zrušená séria je prázdna: film na ňu môže odkazovať, aj keď ju už TMDB nemá.
    static func collection(_ id: Int, language: String = "sk-SK", credential: String) async throws -> [TMDBItem] {
        do {
            return try await get(TMDBCollection.self, path: "collection/\(id)", query: ["language": language], credential: credential)
                .parts.compactMap(\.value)
        } catch TMDBError.http(404) {
            return []
        }
    }

    /// Názov bez čísla dielu a podnázvu: „Toy Story 5“ → „Toy Story“.
    static func series(_ name: String) -> String {
        let end = name.range(of: #"\s*:|\s+(?:[-–—]\s|\d{1,2}\b|[IVX]{1,4}\b|(?:[Pp]art|[Cc]hapter|[Ee]pisode|[Kk]apitola|[Čč]ás[tť])\b)"#,
                             options: .regularExpression)?.lowerBound
        let base = end.map { String(name[..<$0]) } ?? name
        return base.count >= 2 ? base : name
    }
}
