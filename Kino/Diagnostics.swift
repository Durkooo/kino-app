import Foundation

/// Test addonov: čo ponúkajú a čo naozaj vrátia. Nevypisuje celé URL (môžu obsahovať prihlasovacie údaje).
enum AddonDiagnostics {
    static func run(_ addons: [InstalledAddon]) async -> [String] {
        var out: [String] = []
        for a in addons {
            let m = a.manifest
            out.append("■ \(m.name)" + (m.version.map { " v\($0)" } ?? ""))
            out.append("  zdroje: " + m.resources.map { r in
                r.name + (r.idPrefixes.map { " [" + $0.joined(separator: ",") + "]" } ?? "")
            }.joined(separator: ", "))
            if let p = m.idPrefixes, !p.isEmpty { out.append("  ID prefixy: " + p.joined(separator: ", ")) }
            if let t = m.types { out.append("  typy: " + t.joined(separator: ", ")) }

            let cats = m.catalogs ?? []
            let home = cats.filter(\.isHomeCatalog)
            let search = cats.filter(\.isSearchCatalog)
            out.append("  katalógy: \(cats.count) (domov \(home.count), vyhľadávanie \(search.count))")
            let other = cats.filter { !$0.isHomeCatalog && !$0.isSearchCatalog }
            if !other.isEmpty {
                out.append("  ostatné katalógy majú povinný parameter (napr. žáner) a v appke sa nezobrazia: "
                           + other.prefix(3).map { $0.name ?? $0.id }.joined(separator: ", "))
            }

            if let c = home.first {
                out.append("  test katalógu „\(c.name ?? c.id)“: " + (await probe(addon: a, cat: c, search: nil)))
            }
            if let c = search.first {
                out.append("  test hľadania „matrix“: " + (await probe(addon: a, cat: c, search: "matrix")))
            }
            if m.supports(resource: "stream", type: "movie", id: "tt0133093") {
                out.append("  test streamov (Matrix, tt0133093): " + (await probeStreams(a)))
            } else if m.resources.contains(where: { $0.name == "stream" }) {
                out.append("  streamy: addon nepodporuje IMDb ID (tt…), takže k filmom z Cinemeta/TMDB sa nezobrazia")
            } else {
                out.append("  streamy: addon ich neposkytuje")
            }
        }
        if addons.isEmpty { out.append("Žiadne addony.") }
        return out
    }

    private static func probe(addon: InstalledAddon, cat: CatalogDecl, search: String?) async -> String {
        var extras: [(String, String)] = []
        if let s = search { extras.append(("search", s)) }
        guard let url = AddonClient.resourceURL(addon, resource: "catalog", type: cat.type, id: cat.id, extras: extras) else {
            return "chybná adresa"
        }
        return await fetch(url) { data in
            guard let r = try? JSONDecoder().decode(CatalogResponse.self, from: data) else { return "neznámy formát odpovede" }
            let n = r.metas.compactMap(\.value).count
            return n == 0 ? "0 titulov" : "\(n) titulov ✓"
        }
    }

    private static func probeStreams(_ addon: InstalledAddon) async -> String {
        guard let url = AddonClient.resourceURL(addon, resource: "stream", type: "movie", id: "tt0133093") else {
            return "chybná adresa"
        }
        return await fetch(url) { data in
            guard let r = try? JSONDecoder().decode(StreamResponse.self, from: data) else { return "neznámy formát odpovede" }
            let list = r.streams.compactMap(\.value)
            return list.isEmpty ? "0 zdrojov" : "\(list.count) zdrojov ✓"
        }
    }

    private static func fetch(_ url: URL, parse: (Data) -> String) async -> String {
        do {
            let (data, resp) = try await AddonClient.session.data(from: url)
            if let h = resp as? HTTPURLResponse, !(200..<300).contains(h.statusCode) {
                let body = String(data: data.prefix(120), encoding: .utf8)?
                    .replacingOccurrences(of: "\n", with: " ") ?? ""
                return "HTTP \(h.statusCode) \(body)"
            }
            return parse(data)
        } catch {
            return "chyba: \(error.localizedDescription)"
        }
    }
}
