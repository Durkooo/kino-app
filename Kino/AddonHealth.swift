import Foundation

/// Stav addonu zrozumiteľne: odpovedá, ako rýchlo, a ak nie, prečo.
struct AddonStatus: Hashable {
    enum Level { case ok, warning, problem }
    let level: Level
    let text: String
}

enum AddonHealth {
    static let slow: Double = 6
    /// Skúša sa film, ktorý má mať každý addon so zdrojmi.
    private static let sample = PlaybackTarget(metaId: "tt0133093", type: "movie", name: "The Matrix", poster: nil,
                                               videoId: "tt0133093", season: nil, episode: nil, year: 1999)

    static func check(_ addon: InstalledAddon) async -> AddonStatus {
        let m = addon.manifest
        if m.resources.contains(where: { $0.name == "stream" }) { return await checkStreams(addon) }

        // Ostatné addony: skúsi sa to, čo od nich appka naozaj používa.
        var url: URL? = addon.manifestURL
        if let c = (m.catalogs ?? []).first(where: \.isHomeCatalog) {
            url = AddonClient.resourceURL(addon, resource: "catalog", type: c.type, id: c.id)
        } else if m.supports(resource: "meta", type: sample.type, id: sample.videoId) {
            url = AddonClient.resourceURL(addon, resource: "meta", type: sample.type, id: sample.videoId)
        }
        return await checkURL(url)
    }

    /// Vstavané hľadanie titulkov (nie je v zozname addonov).
    static func checkBuiltinSubtitles() async -> AddonStatus {
        guard let base = SubtitleService.builtinBases.first else { return AddonStatus(level: .problem, text: "Chýba adresa") }
        return await checkURL(AddonClient.resourceURL(base: base, resource: "subtitles", type: sample.type, id: sample.videoId))
    }

    private static func checkURL(_ url: URL?) async -> AddonStatus {
        let t0 = Date()
        if let reason = await problem(at: url) { return AddonStatus(level: .problem, text: reason) }
        return answered("Odpovedá", after: Date().timeIntervalSince(t0))
    }

    private static func checkStreams(_ addon: InstalledAddon) async -> AddonStatus {
        let t0 = Date()
        let result = await withDeadline(seconds: 20) { await AddonStore.streams(from: addon, for: sample) }
        if let n = result?.streams.count, n > 0 {
            return answered("Našiel " + plural(n, "zdroj", "zdroje", "zdrojov"), after: Date().timeIntervalSince(t0))
        }

        // Nič neprišlo: je chyba v spojení, alebo len nemá skúšobný film?
        if let reason = await problem(at: addon.manifestURL) { return AddonStatus(level: .problem, text: reason) }
        if addon.manifest.supports(resource: "stream", type: sample.type, id: sample.videoId),
           let reason = await problem(at: AddonClient.resourceURL(addon, resource: "stream", type: sample.type, id: sample.videoId)) {
            return AddonStatus(level: .problem, text: "Pri hľadaní zdrojov: " + reason)
        }
        guard result != nil else {
            return AddonStatus(level: .problem, text: "Beží, ale zdroje nenašiel ani za 20 sekúnd")
        }
        return AddonStatus(level: .warning, text: "Beží, ale na skúšobný film Matrix nemá zdroje. Skontroluj prihlásenie v addone.")
    }

    private static func answered(_ what: String, after seconds: Double) -> AddonStatus {
        let time = String(format: "%.1f s", seconds).replacingOccurrences(of: ".", with: ",")
        return seconds >= slow ? AddonStatus(level: .warning, text: "\(what), ale pomaly (\(time))")
                               : AddonStatus(level: .ok, text: "\(what) za \(time)")
    }

    /// Dôvod, prečo adresa nefunguje, alebo nil. Samotná adresa sa nevypisuje (môže obsahovať prihlásenie).
    private static func problem(at url: URL?) async -> String? {
        guard let url else { return "Chybná adresa addonu" }
        do {
            let (data, resp) = try await AddonClient.session.data(from: url)
            if let code = (resp as? HTTPURLResponse)?.statusCode, !(200..<300).contains(code) { return reason(status: code) }
            return (try? JSONSerialization.jsonObject(with: data)) == nil ? "Vrátil odpoveď, ktorej appka nerozumie" : nil
        } catch {
            return reason(error: (error as? URLError)?.code)
        }
    }

    static func reason(status: Int) -> String {
        switch status {
        case 401, 403: return "Odmietol prístup (\(status)). Skontroluj prihlásenie v addone."
        case 404, 410: return "Na tejto adrese už nie je (\(status)). Pridaj ho znova."
        case 429: return "Priveľa požiadaviek (429), skús to neskôr"
        case 500...: return "Server addonu má poruchu (\(status))"
        default: return "Vrátil chybu \(status)"
        }
    }

    static func reason(error: URLError.Code?) -> String {
        switch error {
        case .timedOut: return "Neodpovedá (vypršal čas)"
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: return "Zariadenie je bez internetu alebo spojenie vypadlo"
        case .cannotFindHost, .dnsLookupFailed: return "Adresa addonu neexistuje"
        case .cannotConnectToHost: return "Server addonu je vypnutý"
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid:
            return "Server addonu má neplatný certifikát"
        default: return "Spojenie zlyhalo"
        }
    }
}
