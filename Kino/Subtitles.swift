import Foundation

enum SubtitleService {
    /// Vstavaný zdroj titulkov, aby fungoval aj bez ručnej inštalácie addonu.
    static let builtinBases = ["https://opensubtitles-v3.strem.io"]
    private static let slovakCodes: Set<String> = ["slk", "slo", "sk", "svk", "slovak", "slovenčina", "slovencina"]
    private static let czechCodes: Set<String> = ["cze", "ces", "cz", "cs", "czech", "čeština", "cestina"]

    /// Slovenské a za nimi české titulky, v poradí od najvhodnejších podľa addonu.
    /// - Parameter own: titulky, ktoré patria priamo k tomuto videu; v rámci jazyka sú prvé.
    static func find(type: String, id: String, url: URL, filename: String?,
                     headers: [String: String], own: [SubtitleItem] = [], addons: [InstalledAddon]) async -> [OnlineSubtitle] {
        let hash = await OSHash.compute(url: url, headers: headers)
        var extras: [(String, String)] = []
        if let h = hash {
            extras.append(("videoHash", h.hash))
            extras.append(("videoSize", String(h.size)))
        }
        if let f = filename ?? url.lastPathComponent.removingPercentEncoding, !f.isEmpty {
            extras.append(("filename", f))
        }

        var bases = builtinBases
        for a in addons where a.manifest.resources.contains(where: { $0.name == "subtitles" }) {
            let b = AddonClient.baseString(a.manifestURL)
            if !bases.contains(b) { bases.append(b) }
        }

        let lists = await withTaskGroup(of: (Int, [SubtitleItem]).self) { group in
            for (i, b) in bases.enumerated() {
                group.addTask {
                    let r = try? await AddonClient.subtitles(base: b, type: type, id: id, extras: extras)
                    return (i, r ?? [])
                }
            }
            var all: [(Int, [SubtitleItem])] = []
            for await x in group { all.append(x) }
            return all.sorted { $0.0 < $1.0 }.flatMap(\.1)
        }

        return sort(own + lists)
    }

    static func sort(_ items: [SubtitleItem], perLanguage: Int = 8) -> [OnlineSubtitle] {
        var seen = Set<URL>()
        var slovak: [URL] = [], czech: [URL] = []
        for item in items {
            guard let u = URL(string: item.url), seen.insert(u).inserted else { continue }
            let lang = (item.lang ?? "").lowercased()
            let known = LangDetector.classifyTrack(lang)
            if slovakCodes.contains(lang) || known == .sk { slovak.append(u) }
            else if czechCodes.contains(lang) || known == .cz { czech.append(u) }
        }
        func list(_ urls: [URL], _ lang: StreamLang) -> [OnlineSubtitle] {
            urls.prefix(perLanguage).enumerated().map { OnlineSubtitle(url: $1, lang: lang, number: $0 + 1) }
        }
        return list(slovak, .sk) + list(czech, .cz)
    }
}

/// OpenSubtitles hash: veľkosť súboru + súčet 64-bitových slov z prvých a posledných 64 KB.
/// Berie sa len z dvoch malých HTTP Range požiadaviek, súbor sa nesťahuje.
enum OSHash {
    private static let chunkSize = 65536

    static func compute(url: URL, headers: [String: String]) async -> (hash: String, size: Int64)? {
        guard url.scheme?.hasPrefix("http") == true else { return nil }
        // Nie je známe, či si FastShare z kreditu neodráta pri každej požiadavke celý súbor.
        if FastShare.site(of: url.host) != nil, BuiltInSource.fastShare.savedCredit?.unlimited != true { return nil }
        guard let head = await chunk(url, headers, range: "bytes=0-\(chunkSize - 1)"),
              let size = head.size, size >= Int64(chunkSize * 2),
              let tail = await chunk(url, headers, range: "bytes=\(size - Int64(chunkSize))-\(size - 1)")
        else { return nil }

        var h = UInt64(size)
        for data in [head.data, tail.data] {
            data.withUnsafeBytes { raw in
                var i = 0
                while i + 8 <= raw.count {
                    h = h &+ UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: i, as: UInt64.self))
                    i += 8
                }
            }
        }
        return (String(format: "%016llx", h), size)
    }

    private static func chunk(_ url: URL, _ headers: [String: String], range: String) async -> (data: Data, size: Int64?)? {
        var req = URLRequest(url: url)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        // Inak by systém hlavičku Cookie nahradil svojimi.
        req.httpShouldHandleCookies = headers[FastShare.cookieHeader] == nil
        req.setValue(range, forHTTPHeaderField: "Range")
        req.timeoutInterval = 15
        do {
            let (bytes, resp) = try await AddonClient.session.bytes(for: req)
            // Ak server Range ignoruje (200), skončíme hneď, aby sa nesťahoval celý súbor.
            guard let http = resp as? HTTPURLResponse, http.statusCode == 206 else { return nil }
            var size: Int64?
            if let cr = http.value(forHTTPHeaderField: "Content-Range"),
               let total = cr.split(separator: "/").last { size = Int64(total) }
            var data = Data()
            data.reserveCapacity(chunkSize)
            for try await b in bytes {
                data.append(b)
                if data.count >= chunkSize { break }
            }
            return data.count == chunkSize ? (data, size) : nil
        } catch {
            return nil
        }
    }
}
