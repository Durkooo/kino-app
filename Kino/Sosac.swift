import CryptoKit
import Foundation

/// Sosáč. Zoznam filmov a seriálov je verejný, videá sú na Streamuj.tv a celé ich pustí len účtu s premium. Účet na sosac.tv netreba.
/// Kino sa ho pýta ako addonu a tituly majú rovnaké ID ako v addone Sosáča, takže história aj Môj zoznam platia pri oboch.
enum Sosac: SourceService {
    static let addon = InstalledAddon(manifestURL: URL(string: "https://kodi-api.sosac.to")!,
                                      manifest: AddonManifest(id: "kino.sosac", name: "Sosáč",
                                                              resources: ["catalog", "meta", "stream"].map { ResourceDecl(name: $0) },
                                                              types: ["movie", "series"], catalogs: catalogs, idPrefixes: [prefix]))
    static let unpaid = SourceProblem.noPremium
    static let plan = "Premium"
    static let advice = "Skontrolujte na streamuj.tv, či účtu platí premium."

    static func isAddon(_ name: String) -> Bool {
        name.folding(options: .diacriticInsensitive, locale: nil).lowercased().contains("sosac")
    }

    // MARK: Zoznamy

    static let prefix = "sosac2_"
    private static let pageSize = 100

    /// ID je rovno cesta na serveri.
    private static let catalogs: [CatalogDecl] = {
        func list(_ path: String, _ name: String) -> CatalogDecl {
            CatalogDecl(type: path.hasPrefix("movies") ? "movie" : "series", id: path, name: "Sosáč: \(name)")
        }
        func search(_ kind: String) -> CatalogDecl {
            CatalogDecl(type: kind == "movies" ? "movie" : "series", id: "\(kind)/simple-search", extra: [CatalogDecl.ExtraDecl(name: "search", isRequired: true)])
        }
        return [search("movies"), search("serials"),
                list("movies/lists/news-with-dubbing", "nové s dabingom"), list("movies/lists/news-with-subtitles", "nové s titulkami"),
                list("movies/lists/news-popular", "populárne novinky"), list("movies/lists/popular", "populárne"),
                list("movies/lists/news-top-rated", "najlepšie novinky"), list("movies/lists/top-rated", "najlepšie"),
                list("serials/lists/last-added", "naposledy pridané"), list("episodes/lists/news-with-dubbing", "nové časti s dabingom"),
                list("episodes/lists/news-with-subtitles", "nové časti s titulkami"),
                list("serials/lists/news-popular", "populárne novinky"), list("serials/lists/popular", "populárne"),
                list("serials/lists/news-top-rated", "najlepšie novinky"), list("serials/lists/top-rated", "najlepšie")]
    }()

    static func page(_ list: CatalogDecl, search: String?, skip: Int) async throws -> CatalogPage {
        let found = try await ask(SosacList.self, list.id, (search.map { [("q", $0)] } ?? [])
            + [("pocet", String(pageSize)), ("stranka", String((skip + pageSize - 1) / pageSize + 1))])
        let kind = Kind(rawValue: String(list.id.prefix { $0 != "/" })) ?? .movies
        await SosacVideos.shared.remember(found.titles, kind)
        var seen = Set<Int>()
        return CatalogPage(items: found.titles.filter { seen.insert($0.id).inserted }.compactMap { $0.meta(kind) }, count: found.count)
    }

    // MARK: Titul

    enum Kind: String { case movies, serials, episodes }

    /// „sosac2_2241:movies“, „sosac2_882:serials“, „sosac2_37496:episodes“; časť v zozname seriálu „sosac2_37496:1:1“
    static func id(_ number: Int, _ kind: Kind) -> String { "\(prefix)\(number):\(kind.rawValue)" }

    private static func parse(_ id: String) -> (number: Int, kind: Kind)? {
        let parts = id.dropFirst(prefix.count).split(separator: ":")
        guard id.hasPrefix(prefix), parts.count >= 2, let number = Int(parts[0]) else { return nil }
        if parts.count == 3 { return (number, .episodes) }
        return Kind(rawValue: String(parts[1])).map { (number, $0) }
    }

    static func meta(_ id: String) async throws -> MetaItem {
        guard let (number, kind) = parse(id) else { throw SourceProblem.file("titul nie je zo Sosáča") }
        switch kind {
        case .movies:
            let t = try await ask(SosacTitle.self, "movies/\(number)")
            await SosacVideos.shared.remember([t], .movies)
            return try checked(t.meta(.movies))
        case .serials:
            return try await serial(number)
        case .episodes:
            // V katalógu častí je položkou jedna z nich. Číslo má za názvom, podľa neho ju Kino nájde aj pod IMDb ID.
            let t = try await ask(SosacTitle.self, "episodes/\(number)")
            await SosacVideos.shared.remember([t], .episodes)
            var m = try checked(t.meta(.episodes))
            if let s = t.season, let e = t.episode { m.name += " - \(s)x\(e)" }
            return m
        }
    }

    private static func serial(_ number: Int) async throws -> MetaItem {
        let s = try await ask(SosacSerial.self, "serials/\(number)")
        await SosacVideos.shared.remember(s.episodes.map(\.title), .episodes)
        var m = try checked(s.info?.meta(.serials, number: number))
        m.videos = s.episodes.map { e in
            Video(id: "\(prefix)\(e.title.id):\(e.season):\(e.number)", title: e.title.names?.main, season: e.season, episode: e.number,
                  thumbnail: e.title.poster)
        }
        return m
    }

    private static func checked(_ m: MetaItem?) throws -> MetaItem {
        guard let m else { throw SourceProblem.file("údajom o titule appka nerozumie") }
        return m
    }

    // MARK: Zdroje

    private static let scheme = "sosac:"

    static func streams(for target: PlaybackTarget, credit: @escaping @Sendable () async -> SourceCredit?) async -> SourceBridge.Result {
        await SourceBridge.all(from: addon, for: target)
    }

    static func samples(_ credit: SourceCredit) async -> (files: [StreamItem], failed: Bool) {
        let r = await SourceBridge.all(from: addon, for: Dubbing.control)
        return (r.streams, r.failed)
    }

    /// Jazyky, kvality a titulky filmu alebo časti. Zistia sa aj bez účtu, odkaz na video dá server až pri prehrávaní.
    static func streams(_ id: String) async throws -> [StreamItem] {
        guard let (number, kind) = parse(id), kind != .serials else { return [] }
        var video = await SosacVideos.shared.video(number, kind)
        if video == nil {
            do {
                let t = try await ask(SosacTitle.self, "\(kind.rawValue)/\(number)")
                video = t.link.map { SosacVideo(link: $0, duration: t.duration) }
            } catch SourceProblem.file {
                return []
            }
        }
        guard let video else { return [] }
        return try await links(to: video.link).variants.map { v in
            var s = StreamItem()
            // Rovnaký popis ako v addone.
            s.title = "\(v.lang) - \(v.quality)" + (v.subtitles.isEmpty ? "" : " - subtitles : " + v.subtitles.map(\.lang).joined(separator: ", "))
            s.url = "\(scheme)\(video.link)/\(v.lang)/\(v.quality)"
            s.duration = video.duration
            s.subtitles = StreamSubtitles(items: v.subtitles.map { SubtitleItem(url: $0.url, lang: $0.lang) })
            return s
        }
    }

    static func ticket(for address: String, login: SourceLogin) async throws -> PlayTicket {
        let parts = address.dropFirst(scheme.count).split(separator: "/").map(String.init)
        guard address.hasPrefix(scheme), parts.count == 3 else { throw SourceProblem.file("chybná adresa videa") }
        var problem = SourceProblem.file("video tam teraz nie je")
        // Streamuj.tv má dve skupiny serverov, z druhej môže video ísť, aj keď z prvej nejde.
        for place in 1...2 {
            do {
                let found = try await links(to: parts[0], login: login.session, place: place)
                if let refusal = found.refusal { throw refusal }
                guard let v = found.variants.first(where: { $0.lang == parts[1] && $0.quality == parts[2] }) else { continue }
                // Na tejto adrese je len text s adresou videa. Platí pre zariadenie, ktoré si ju vypýtalo.
                let text = String(decoding: try await get(v.url), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                if let url = URL(string: text), url.scheme?.hasPrefix("http") == true, url.host != nil { return PlayTicket(url: url) }
            } catch {
                let p = ServiceConnection.problem(error)
                if p == .badLogin || p == .noPremium { throw p }
                problem = p
            }
        }
        throw problem
    }

    // MARK: Účet

    /// Streamuj.tv namiesto hesla prijíma jeho odtlačok, ukladá sa teda len ten.
    static func account(name: String, password: String) async throws -> SourceAccount {
        SourceAccount(login: name, password: ServiceConnection.hex(Insecure.MD5.hash(data: Data(password.utf8))))
    }

    /// Film Matrix. Na ňom sa overí, čo účet naozaj prehrá.
    private static let sample = "6fcb548442d588f6dd73"

    static func login(_ a: SourceAccount) async throws -> SourceLogin {
        let session = ServiceConnection.form([("login", a.login), ("password", a.password)])
        let user = try await player(StreamujUser.self, [("action", "check-user"), ("passwordinmd5", "1")], body: session)
        // 0 = účet nepozná, 1 = bez premium, 2 = s premium
        guard let level = user.result else { throw SourceProblem.unavailable("odpovedi na prihlásenie appka nerozumie") }
        func answer(paid: Bool) -> SourceLogin {
            SourceLogin(session: session, credit: SourceCredit(unlimited: paid, bytes: 0, days: paid ? user.days() ?? 0 : nil))
        }
        if level >= 2 { return answer(paid: true) }
        // Táto otázka vraj niekedy odmietne aj dobrý účet. Rozhodne, či s ním server dá celé video.
        let found = try await links(to: sample, login: session)
        switch found.refusal {
        case nil where !found.variants.isEmpty && found.message == nil: return answer(paid: true)
        case .noPremium?: return answer(paid: false)
        default:
            if level == 0 { throw SourceProblem.badLogin }
            return answer(paid: false)
        }
    }

    // MARK: Spojenie

    private static func ask<T: Decodable>(_ type: T.Type, _ path: String, _ params: [(String, String)] = []) async throws -> T {
        let data = try await get("https://kodi-api.sosac.to/\(path)" + (params.isEmpty ? "" : "?" + ServiceConnection.form(params)))
        guard let a = try? JSONDecoder().decode(T.self, from: data) else { throw SourceProblem.unavailable("odpovedi appka nerozumie") }
        return a
    }

    private static func links(to video: String) async throws -> StreamujLinks { try await player(StreamujLinks.self, question(video, 1)) }

    private static func links(to video: String, login: String, place: Int = 1) async throws -> StreamujLinks {
        let a = try await player(StreamujLinks.self, question(video, place), body: login)
        // Odkaz na celé video má prihlásenie v sebe. Keby ho server z tela požiadavky neprevzal, v adrese ho prijme určite.
        if a.message != nil || a.variants.isEmpty || a.variants.allSatisfy({ $0.url.contains("pass=") }) { return a }
        return try await player(StreamujLinks.self, question(video, place), more: "&" + login)
    }

    private static func question(_ video: String, _ place: Int) -> [(String, String)] {
        [("action", "get-video-links"), ("d", "19"), ("link", video), ("location", String(place))]
    }

    private static func player<T: Decodable>(_ type: T.Type, _ params: [(String, String)], more: String = "", body: String? = nil) async throws -> T {
        let data = try await get("https://www.streamuj.tv/json_api_player.php?" + ServiceConnection.form(params) + more, body: body)
        guard let a = try? JSONDecoder().decode(T.self, from: data) else { throw SourceProblem.unavailable("odpovedi appka nerozumie") }
        return a
    }

    /// Adresa môže obsahovať prihlásenie, do chyby sa preto nedostane.
    private static func get(_ address: String, body: String? = nil) async throws -> Data {
        guard let url = URL(string: address) else { throw SourceProblem.unavailable("chybná adresa") }
        var request = URLRequest(url: url)
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(body.utf8)
        }
        do {
            let (data, resp) = try await ServiceConnection.session.data(for: request)
            switch (resp as? HTTPURLResponse)?.statusCode ?? 0 {
            case 200..<300: return data
            case 404: throw SourceProblem.file("titul tam už nie je")
            case let code: throw SourceProblem.unavailable("server vrátil chybu \(code)")
            }
        } catch {
            throw ServiceConnection.problem(error)
        }
    }
}

// MARK: - Čo už prišlo

struct SosacVideo {
    let link: String
    let duration: Double?
}

/// Označenia videí zo zoznamov, aby sa na ne pri hľadaní zdrojov netrebalo pýtať druhýkrát.
actor SosacVideos {
    static let shared = SosacVideos()
    private var videos: [String: SosacVideo] = [:]

    func remember(_ titles: [SosacTitle], _ kind: Sosac.Kind) {
        if videos.count > 5000 { videos = [:] }
        for t in titles { if let link = t.link { videos[Sosac.id(t.id, kind)] = SosacVideo(link: link, duration: t.duration) } }
    }

    func video(_ number: Int, _ kind: Sosac.Kind) -> SosacVideo? { videos[Sosac.id(number, kind)] }
}

// MARK: - Odpovede Sosáča

private struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { Int(stringValue) }
    init(stringValue: String) { self.stringValue = stringValue }
    init(intValue: Int) { stringValue = String(intValue) }
}

private extension KeyedDecodingContainer where Key == AnyKey {
    func value<T: Decodable>(_ key: String, as type: T.Type = T.self) -> T? { try? decode(T.self, forKey: AnyKey(stringValue: key)) }
    func number(_ key: String) -> Double? { value(key, as: FlexibleNumber.self)?.value }
    /// Jeden text, alebo prvý zo zoznamu.
    func text(_ key: String) -> String? { value(key, as: String.self) ?? value(key, as: [String].self)?.first }
}

/// Film, seriál alebo časť. Server používa jednopísmenové názvy.
struct SosacTitle: Decodable {
    let id: Int
    /// Pri časti zo zoznamu noviniek je to názov seriálu, v zozname častí seriálu názov časti.
    let names: SosacNames?
    let link: String?
    /// V sekundách.
    let duration: Double?
    let season: Int?
    let episode: Int?
    let poster: String?
    private let background: String?
    private let year: String?
    private let rating: Double?
    private let genres: [String]
    private let text: String?
    private let languages: [String]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        // Súhrn seriálu má číslo tiež, ale keby chýbalo, poznáme ho z otázky.
        id = c.number("_id").map(Int.init) ?? 0
        names = c.value("n")
        link = c.text("l").flatMap { !$0.isEmpty && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } ? $0 : nil }
        duration = c.number("dl").flatMap { $0 > 0 ? $0 : nil }
        season = c.value("s", as: Int.self)
        episode = c.value("ep", as: Int.self)
        poster = Self.picture(c.text("i"))
        background = Self.picture(c.text("b"))
        year = c.number("y").map { String(Int($0)) }
        rating = c.number("m").flatMap { $0 > 0 ? $0 : nil }
        genres = c.value("g") ?? []
        text = c.text("p").flatMap { $0.isEmpty ? nil : $0 }
        languages = c.value("d") ?? []
    }

    /// Nezabezpečené adresy iOS nenačíta a „default…“ je len náhradný obrázok.
    private static func picture(_ address: String?) -> String? {
        guard let address, address.hasPrefix("http"), !address.contains("/default") else { return nil }
        return address.hasPrefix("http://") ? "https://" + address.dropFirst("http://".count) : address
    }

    /// nil = nemá názov.
    func meta(_ kind: Sosac.Kind, number: Int? = nil) -> MetaItem? {
        guard let names else { return nil }
        // Ten istý zápis ako v addone: „Kolja - (Kolya) - CZ, EN + CZ titulky - (1996)“
        let spoken = languages.map { d -> String in
            let p = d.uppercased().components(separatedBy: "+")
            return p[0] + (p.count > 1 ? " + \(p[1].replacingOccurrences(of: "TIT", with: "")) titulky" : "")
        }
        let parts = [names.main, names.original.map { "(\($0))" }, spoken.isEmpty ? nil : spoken.joined(separator: ", "), year.map { "(\($0))" }]
        var m = MetaItem(id: Sosac.id(number ?? id, kind), type: kind == .movies ? "movie" : "series",
                         name: parts.compactMap { $0 }.joined(separator: " - "), poster: poster)
        m.background = background
        m.description = text
        m.releaseInfo = year
        m.runtime = duration.map { "\(Int($0 / 60)) min" }
        m.genres = genres.isEmpty ? nil : genres
        m.imdbRating = rating.map { String(Int($0)) }
        m.aliases = names.others
        return m
    }
}

/// `{"cs": ["Kolja"], "us": ["Kolya"]}`, pri seriáloch aj `{"cs": "Ztraceni"}`. Kľúčom je krajina.
struct SosacNames: Decodable {
    let main: String
    let original: String?
    /// Ostatné názvy, napr. slovenský. Na obrazovku nejdú, film sa však podľa nich dá nájsť.
    let others: [String]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        let first = ["cs", "sk", "en", "us", "uk", "gb", "au", "ca"]
        let keys = first + c.allKeys.map(\.stringValue).filter { !first.contains($0) }.sorted()
        // Pomlčka s medzerami v zápise názvu oddeľuje jeho časti.
        let named = keys.flatMap { k in (c.value(k, as: [String].self) ?? c.text(k).map { [$0] } ?? []).map { (key: k, name: Self.clean($0)) } }
            .filter { !$0.name.isEmpty }
        guard let main = named.first?.name else { throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "")) }
        let rest = named.filter { SourceBridge.normalize($0.name) != SourceBridge.normalize(main) }
        let original = rest.first { $0.key != "cs" && $0.key != "sk" }?.name
        self.main = main
        self.original = original
        others = rest.map(\.name).filter { $0 != original }
    }

    private static func clean(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: #"\s+[-–]\s+"#, with: ": ", options: .regularExpression)
    }
}

struct SosacList: Decodable {
    let titles: [SosacTitle]
    /// Koľko ich server poslal, aj s takými, ktorým appka nerozumie.
    let count: Int

    init(from decoder: Decoder) throws {
        // Prázdny výsledok býva aj `{}`.
        let all = try (try? decoder.singleValueContainer().decode([Lossy<SosacTitle>].self))
            ?? Array(decoder.singleValueContainer().decode([String: Lossy<SosacTitle>].self).values)
        titles = all.compactMap(\.value).filter { $0.id > 0 }
        count = all.count
    }
}

/// `{"1": {"1": {…}, "2": {…}}, "2": {…}, "info": {…}}`
struct SosacSerial: Decodable {
    let info: SosacTitle?
    let episodes: [(season: Int, number: Int, title: SosacTitle)]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        info = c.value("info")
        var all: [(season: Int, number: Int, title: SosacTitle)] = []
        for key in c.allKeys {
            guard let season = key.intValue else { continue }
            // Séria číslovaná od nuly príde ako obyčajný zoznam.
            let list = c.value(key.stringValue, as: [String: Lossy<SosacTitle>].self)
                ?? Dictionary(uniqueKeysWithValues: (c.value(key.stringValue, as: [Lossy<SosacTitle>].self) ?? []).enumerated().map { (String($0), $1) })
            for (number, t) in list { if let n = Int(number), let t = t.value, t.id > 0 { all.append((season, n, t)) } }
        }
        episodes = all.sorted { ($0.season, $0.number) < ($1.season, $1.number) }
    }
}

// MARK: - Odpovede Streamuj.tv

/// `{"URL": {"CZ": {"SD": "https://…", "HD": "https://…", "subtitles": {"CZ": "https://…"}}}, "errormessage": null}`
struct StreamujLinks: Decodable {
    struct Variant {
        let lang: String
        let quality: String
        /// Obsahuje prihlásenie, ak bolo v otázke.
        let url: String
        let subtitles: [(lang: String, url: String)]
    }

    let variants: [Variant]
    let message: String?

    private static let qualities = ["UHD", "FHD", "HD", "SD"]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        message = c.text("errormessage").flatMap { $0.isEmpty ? nil : $0 }
        var all: [Variant] = []
        if let langs = try? c.nestedContainer(keyedBy: AnyKey.self, forKey: AnyKey(stringValue: "URL")) {
            for lang in langs.allKeys.sorted(by: { $0.stringValue < $1.stringValue }) where !lang.stringValue.contains("/") {
                guard let e = try? langs.nestedContainer(keyedBy: AnyKey.self, forKey: lang) else { continue }
                let subtitles = (e.value("subtitles", as: [String: String].self) ?? [:]).sorted { $0.key < $1.key }
                    .compactMap { s in Self.secure(s.value).map { (lang: s.key, url: $0) } }
                for q in Self.qualities {
                    if let url = Self.secure(e.text(q)) { all.append(Variant(lang: lang.stringValue, quality: q, url: url, subtitles: subtitles)) }
                }
            }
        }
        variants = all
    }

    /// Adresa s prihlásením nesmie ísť nezabezpečene ani na cudzí server.
    private static func secure(_ address: String?) -> String? {
        guard let address, let host = URL(string: address)?.host?.lowercased(), host == "streamuj.tv" || host.hasSuffix(".streamuj.tv") else { return nil }
        return address.hasPrefix("http://") ? "https://" + address.dropFirst("http://".count) : address
    }

    /// Bez platného premium pošle server odkazy tiež, ale len na časť filmu, a povie to iba touto vetou.
    var refusal: SourceProblem? {
        guard let text = message?.folding(options: .diacriticInsensitive, locale: nil).lowercased() else { return nil }
        if text.contains("neexistuje") && text.contains("jmenem") { return .badLogin }
        return ["cast videa", "premium", "vip"].contains { text.contains($0) } ? .noPremium : nil
    }
}

struct StreamujUser: Decodable {
    let result: Int?
    private let expiration: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        result = c.number("result").map(Int.init)
        expiration = c.number("expiration").map { String(Int($0)) } ?? c.text("expiration")
    }

    /// Koľko dní ešte platí premium; nil = server to neuviedol.
    func days(now: Date = Date()) -> Int? {
        guard let text = expiration, let end = Self.date(text), end > now else { return nil }
        return Int((end.timeIntervalSince(now) / 86_400).rounded(.up))
    }

    /// Čas v sekundách, „2027-03-01 12:00:00“ alebo „1.3.2027 12:00“
    private static func date(_ text: String) -> Date? {
        if let n = Double(text) { return n > 1e8 ? Date(timeIntervalSince1970: n > 1e12 ? n / 1000 : n) : nil }
        let n = text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        guard n.count >= 3 else { return nil }
        let (year, month, day) = n[0] > 31 ? (n[0], n[1], n[2]) : (n[2], n[1], n[0])
        var c = DateComponents(year: year, month: month, day: day)
        if n.count >= 5 { (c.hour, c.minute) = (n[3], n[4]) }
        return Calendar(identifier: .gregorian).date(from: c)
    }
}
