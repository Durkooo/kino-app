import Foundation

enum AddonClient {
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 15
        return URLSession(configuration: c)
    }()

    /// Prijme aj `stremio://` odkazy.
    static func normalize(_ text: String) -> URL? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("stremio://") { s = "https://" + s.dropFirst("stremio://".count) }
        return URL(string: s)
    }

    /// Základná adresa addonu bez `/manifest.json` a bez query (napr. `?userId=…`).
    static func baseString(_ manifestURL: URL) -> String {
        guard var c = URLComponents(url: manifestURL, resolvingAgainstBaseURL: false) else {
            return manifestURL.absoluteString
        }
        c.query = nil
        c.fragment = nil
        var s = c.string ?? manifestURL.absoluteString
        if s.hasSuffix("/manifest.json") { s.removeLast("/manifest.json".count) }
        return s
    }

    /// Query z adresy manifestu (nastavenia addonu), ktorá sa pridáva ku každej požiadavke.
    static func queryString(_ manifestURL: URL) -> String? {
        guard let q = URLComponents(url: manifestURL, resolvingAgainstBaseURL: false)?.percentEncodedQuery,
              !q.isEmpty else { return nil }
        return q
    }

    private static let valueAllowed: CharacterSet = {
        var s = CharacterSet.urlPathAllowed
        s.remove(charactersIn: "/?&=#+")
        return s
    }()

    private static func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: valueAllowed) ?? s
    }

    static func resourceURL(_ addon: InstalledAddon, resource: String, type: String, id: String,
                            extras: [(String, String)] = []) -> URL? {
        guard let url = resourceURL(base: baseString(addon.manifestURL), resource: resource, type: type, id: id,
                                    extras: extras) else { return nil }
        guard let q = queryString(addon.manifestURL) else { return url }
        return URL(string: url.absoluteString + "?" + q)
    }

    /// Extra parametre sa podľa protokolu spájajú do jedného segmentu: `a=1&b=2`.
    static func resourceURL(base: String, resource: String, type: String, id: String,
                            extras: [(String, String)] = []) -> URL? {
        var s = "\(base)/\(resource)/\(enc(type))/\(enc(id))"
        if !extras.isEmpty {
            s += "/" + extras.map { "\(enc($0.0))=\(enc($0.1))" }.joined(separator: "&")
        }
        s += ".json"
        return URL(string: s)
    }

    private static func get<T: Decodable>(_ type: T.Type, _ url: URL) async throws -> T {
        let (data, resp) = try await session.data(from: url)
        if let h = resp as? HTTPURLResponse, !(200..<300).contains(h.statusCode) {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func fetchManifest(_ url: URL) async throws -> AddonManifest {
        try await get(AddonManifest.self, url)
    }

    static func catalog(_ addon: InstalledAddon, _ cat: CatalogDecl, search: String? = nil) async throws -> [MetaItem] {
        try await page(addon, cat, search: search).items
    }

    static func page(_ addon: InstalledAddon, _ cat: CatalogDecl, search: String? = nil, skip: Int = 0) async throws -> CatalogPage {
        if addon.id == Sosac.addon.id { return try await Sosac.page(cat, search: search, skip: skip) }
        var extras: [(String, String)] = []
        if let q = search { extras.append(("search", q)) }
        if skip > 0 { extras.append(("skip", String(skip))) }
        guard let url = resourceURL(addon, resource: "catalog", type: cat.type, id: cat.id, extras: extras) else {
            throw URLError(.badURL)
        }
        let r = try await get(CatalogResponse.self, url)
        var seen = Set<String>()
        return CatalogPage(items: r.metas.compactMap(\.value).filter { seen.insert($0.id).inserted }, count: r.metas.count)
    }

    static func meta(_ addon: InstalledAddon, type: String, id: String) async throws -> MetaItem {
        if addon.id == Sosac.addon.id { return try await Sosac.meta(id) }
        guard let url = resourceURL(addon, resource: "meta", type: type, id: id) else { throw URLError(.badURL) }
        return try await get(MetaResponse.self, url).meta
    }

    static func streams(_ addon: InstalledAddon, type: String, id: String) async throws -> [StreamItem] {
        if addon.id == Sosac.addon.id { return try await Sosac.streams(id) }
        guard let url = resourceURL(addon, resource: "stream", type: type, id: id) else { throw URLError(.badURL) }
        return try await get(StreamResponse.self, url).streams.compactMap(\.value)
    }

    static func subtitles(base: String, type: String, id: String, extras: [(String, String)]) async throws -> [SubtitleItem] {
        guard let url = resourceURL(base: base, resource: "subtitles", type: type, id: id, extras: extras) else {
            throw URLError(.badURL)
        }
        return try await get(SubtitleResponse.self, url).subtitles.compactMap(\.value)
    }
}

/// Výsledok operácie, alebo nil, ak sa do daného času neskončila (operácia sa zruší).
/// Nezdrží ani operácia, ktorá zrušenie nepočúva, lebo čaká na prácu spustenú inde.
func withDeadline<T>(seconds: Double, _ operation: @escaping @Sendable () async -> T) async -> T? {
    let (results, output) = AsyncStream<T?>.makeStream()
    let work = Task { output.yield(await operation()) }
    let clock = Task {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        output.yield(nil)
    }
    defer {
        work.cancel()
        clock.cancel()
    }
    for await r in results { return r }
    return nil
}
