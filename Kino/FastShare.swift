import Foundation

/// Účet na fastshare.cz. Ukladá sa do zariadenia a do iCloudu používateľa, odkiaľ ho prevezme Apple TV.
struct FastShareAccount: Codable, Hashable {
    var login: String
    var password: String
}

/// Čo sa dá s účtom prehrať.
struct FastShareCredit: Codable, Hashable {
    var unlimited: Bool
    /// V bajtoch.
    var bytes: Double

    func covers(_ size: Double?) -> Bool { unlimited || bytes > max(size ?? 0, 0) }
    /// Najmenší film má niekoľko stoviek MB.
    var isEmpty: Bool { !covers(100e6) }
    var label: String { unlimited ? "Neobmedzené sťahovanie" : "Kredit " + VideoQuality.format(bytes) }
}

/// Vstavaný zdroj FastShare. Hľadá sa bez prihlásenia, na prehratie treba účet s neobmedzeným sťahovaním alebo kreditom.
/// Heslo je v adrese prihlásenia a relácia v cookie, preto sa nikde nevypisujú ani neukladajú do histórie.
enum FastShare {
    /// V zozname zdrojov sa správa ako addon, medzi nainštalované však nepatrí.
    static let addon = InstalledAddon(manifestURL: URL(string: "https://fastshare.cz")!,
                                      manifest: AddonManifest(id: "kino.fastshare", name: "FastShare",
                                                              resources: [ResourceDecl(name: "stream")], types: ["movie", "series"]))

    enum Problem: Error, Hashable {
        case signedOut, badLogin, noCredit, unavailable(String)

        /// Za „FastShare: “
        var note: String {
            switch self {
            case .signedOut: return "chýba prihlásenie"
            case .badLogin: return "nesprávne meno alebo heslo"
            case .noCredit: return "účet nemá neobmedzené sťahovanie ani dosť kreditu"
            case .unavailable(let why): return why
            }
        }
        var sentence: String { note.prefix(1).uppercased() + note.dropFirst() + "." }
        /// S týmto účtom sa teraz neprehrá žiadny súbor; pri výpadku spojenia to neplatí.
        var isAccount: Bool { self == .signedOut || self == .badLogin }
    }

    // MARK: Účet

    static let accountKey = "fastshare.account.v1"
    /// Záznam v iCloude po odhlásení. Keby tam nebol žiadny, nedalo by sa to rozoznať od prihlásenia, ktoré tam ešte nedošlo.
    static let signedOut = Data("-".utf8)
    private static let creditKey = "fastshare.credit.v1"

    /// Čitateľné aj mimo hlavného vlákna, kde sa hľadajú zdroje.
    static var savedAccount: FastShareAccount? { UserDefaults.standard.data(forKey: accountKey).flatMap(decode) }
    /// Stav pri poslednom prihlásení; po odmietnutí hesla prázdny.
    static var savedCredit: FastShareCredit? { UserDefaults.standard.data(forKey: creditKey).flatMap(decode) }

    static func decode<T: Decodable>(_ data: Data) -> T? { try? JSONDecoder().decode(T.self, from: data) }

    static func save(_ account: FastShareAccount?) {
        if account != savedAccount { save(FastShareCredit?.none) }
        UserDefaults.standard.set(account.flatMap { try? JSONEncoder().encode($0) }, forKey: accountKey)
    }

    fileprivate static func save(_ credit: FastShareCredit?) {
        UserDefaults.standard.set(credit.flatMap { try? JSONEncoder().encode($0) }, forKey: creditKey)
    }

    struct Login {
        let session: String
        let credit: FastShareCredit
        var date = Date()

        /// Relácia mohla medzitým prestať platiť, napr. po prihlásení na inom zariadení.
        func isOld(now: Date = Date()) -> Bool { now.timeIntervalSince(date) > 5 }
    }

    static func login(_ a: FastShareAccount) async throws -> Login {
        let data = try await ask("login", [("login", a.login), ("password", a.password)])
        guard let user = try? JSONDecoder().decode(FastShareLogin.self, from: data).user, let session = user.hash,
              !session.isEmpty, session.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_.~%+/=".contains($0)) })
        else { throw Problem.unavailable("odpovedi na prihlásenie appka nerozumie") }
        return Login(session: session, credit: FastShareCredit(unlimited: user.unlimited, bytes: user.megabytes * 1_048_576))
    }

    // MARK: Prehrávanie

    /// - Parameter id: `RankedStream.id`
    static func owns(_ id: String) -> Bool { id.hasPrefix(addon.id + "#") }

    /// Prihlásenie pre prehrávač. Do adresy videa sa nedostane.
    struct Ticket {
        let headers: [String: String]
        /// Keď súbor zlyhá, oplatí sa ho skúsiť ešte raz s novým prihlásením.
        let isOld: Bool
    }

    static func ticket(size: Double?, fresh: Bool = false) async throws -> Ticket {
        let l = try await FastShareSession.shared.login(fresh: fresh)
        guard l.credit.covers(size) else { throw Problem.noCredit }
        return Ticket(headers: [cookieHeader: "\(cookieName)=\(l.session)"], isOld: l.isOld())
    }

    static let cookieHeader = "Cookie"
    private static let cookieName = "FASTSHARE"
    private static let sites = ["fastshare.cloud", "fastshare.cz"]

    /// Doména, na ktorej cookie platí. Video môže byť na inom serveri, než kam vedie odkaz.
    static func site(of host: String?) -> String? {
        guard let host = host?.lowercased() else { return nil }
        return sites.first { host == $0 || host.hasSuffix("." + $0) }
    }

    /// Hlavička `Cookie` tak, ako ju chce VLC: každá zvlášť aj s doménou. Pri cudzom serveri platí len preň.
    static func jar(_ cookies: String, for url: URL) -> [String] {
        let scope = (site(of: url.host).map { "; domain=\($0)" } ?? "") + "; path=/" + (url.scheme == "https" ? "; secure" : "")
        return cookies.components(separatedBy: ";").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.contains("=") }.map { $0 + scope }
    }

    // MARK: Hľadanie

    /// Súbory k filmu alebo časti seriálu, ktoré sa s účtom dajú prehrať, najvýstižnejšie prvé.
    static func streams(for target: PlaybackTarget) async -> SourceBridge.Result {
        guard target.type == "movie" || target.season != nil && target.episode != nil else {
            return SourceBridge.Result(note: "hľadať sa dajú len filmy a časti seriálov")
        }
        async let login = signIn()
        let found = await find(target)
        var credit: FastShareCredit?
        switch await login {
        case .success(let l): credit = l.credit
        // Účet, s ktorým sa nič neprehrá, nie je výpadok: opakované hľadanie by dopadlo rovnako.
        case .failure(let p) where p.isAccount: return SourceBridge.Result(note: p.note)
        // Prihlásenie sa pri prehrávaní skúsi znova.
        case .failure: break
        }
        let affordable = found.files.filter { credit?.covers($0.size) ?? true }
        if credit?.isEmpty == true || affordable.isEmpty && !found.files.isEmpty { return SourceBridge.Result(note: Problem.noCredit.note) }

        let list = pick(affordable, found.title)
        let note = found.failed ? "neodpovedal pri hľadaní „\(target.fullTitle)“" : "„\(target.fullTitle)“ sa nenašlo"
        return SourceBridge.Result(streams: list.map(\.stream), note: list.isEmpty ? note : nil, failed: found.failed)
    }

    private static func signIn() async -> Result<Login, Problem> {
        do { return .success(try await FastShareSession.shared.login()) } catch { return .failure(error as? Problem ?? .unavailable("neodpovedá")) }
    }

    /// Všetko, čo sa k titulu našlo, bez ohľadu na účet. `failed` = niektorá otázka zlyhala.
    static func find(_ target: PlaybackTarget) async -> (files: [FastShareFile], title: TitleMatcher, failed: Bool) {
        let own = Recommendations.names(id: target.metaId, name: target.name)
        let credential = TMDBStore.savedCredential
        async let title = withDeadline(seconds: 8) { await LocalTitles.shared.matcher(for: target, credential: credential) }
        async let known = withDeadline(seconds: 8) { await LocalTitles.shared.title(imdbID: target.metaId, credential: credential) }
        // Na názvy, ktoré už máme, sa pýta hneď. Ostatné doplní TMDB.
        let names = own.names + [target.localName].compactMap { $0 }
        let first = queries(names, year: target.year ?? own.year, target)
        async let early = files(for: first)
        let info = await known ?? nil
        let more = queries(names + (info?.names ?? []), year: target.year ?? own.year ?? info?.year, target).filter { !first.contains($0) }
        let answers = await files(for: more) + early

        let matcher = await title ?? TitleMatcher(target)
        return (merge(answers.compactMap { $0 }).filter { accepts($0, matcher) }, matcher, answers.contains { $0 == nil })
    }

    /// Otázky, ktoré spolu nájdu takmer všetko. Dlhší názov je presný sám; ku krátkemu treba rok, no ten niekedy
    /// výsledky aj celkom zruší, preto sa hľadá s ním aj bez neho.
    static func queries(_ names: [String], year: Int?, _ target: PlaybackTarget) -> [String] {
        var words: [[String]] = []
        for w in names.flatMap(plain) where !words.contains(where: { isSimilar($0, w) }) { words.append(w) }
        return words.flatMap { w -> [String] in
            let name = w.joined(separator: " ")
            if target.type != "movie" {
                guard let s = target.season, let e = target.episode else { return [] }
                return [name + String(format: " S%02dE%02d", s, e)]
            }
            return (w.count <= 2 ? [year.map { "\(name) \($0)" }] : []).compactMap { $0 } + [name]
        }
    }

    /// Slová názvu tak, ako sa majú hľadať: s diakritikou alebo apostrofom FastShare nenájde nič.
    static func plain(_ name: String) -> [[String]] {
        let special: [Character: String] = ["ł": "l", "Ł": "L", "ø": "o", "Ø": "O", "đ": "d", "Đ": "D", "ß": "ss", "æ": "ae", "Æ": "Ae"]
        let text = name.replacingOccurrences(of: #"['’‘´`]"#, with: "", options: .regularExpression)
            .folding(options: .diacriticInsensitive, locale: nil).map { special[$0] ?? String($0) }.joined()
        let all = ReleaseName.tokens(text)
        let words = all.count > 1 && ["the", "a", "an"].contains(all[0].lowercased()) ? Array(all.dropFirst()) : all
        // „M*A*S*H“ je v názvoch súborov skôr „MASH“.
        if all.count >= 3, all.allSatisfy({ $0.count == 1 && $0.allSatisfy(\.isLetter) }) { return [[all.joined()], all] }
        return words.isEmpty ? [] : [words]
    }

    /// „Pan prstenu Dve veze“ a „Pan prstenov Dve veze“ nájdu to isté.
    private static func isSimilar(_ a: [String], _ b: [String]) -> Bool {
        let a = Array(a.joined(separator: " ").lowercased().utf8), b = Array(b.joined(separator: " ").lowercased().utf8)
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var last = row[0]
            row[0] = i + 1
            for (j, y) in b.enumerated() {
                let changed = min(row[j] + 1, row[j + 1] + 1, last + (x == y ? 0 : 1))
                last = row[j + 1]
                row[j + 1] = changed
            }
        }
        return row[b.count] * 5 <= max(a.count, b.count)
    }

    static func accepts(_ f: FastShareFile, _ title: TitleMatcher) -> Bool {
        title.mentions(f.name) && title.judge(f.name, size: f.size, duration: f.duration) != .other
    }

    private static let copies = 8

    /// Populárny film máva desiatky kópií. Z každého druhu ich stačí pár, a radšej rôzne veľkých.
    static func pick(_ files: [FastShareFile], _ title: TitleMatcher) -> [FastShareFile] {
        struct Kind: Hashable { let lang: StreamLang, quality: Int, match: TitleMatch }
        let kinds = files.map { f in
            Kind(lang: LangDetector.classify([f.name], addonName: addon.manifest.name), quality: f.quality ?? VideoQuality.detect([f.name]),
                 match: title.judge(f.name, size: f.size, duration: f.duration))
        }
        var sizes: [Kind: [Double]] = [:]
        var chosen = Set<Int>()
        for wantsNewSize in [true, false] {
            for (i, kind) in kinds.enumerated() where !chosen.contains(i) {
                let size = files[i].size ?? 0, taken = sizes[kind] ?? []
                if taken.count >= copies || wantsNewSize && taken.contains(where: { abs($0 - size) < size * 0.05 }) { continue }
                sizes[kind] = taken + [size]
                chosen.insert(i)
            }
        }
        return files.indices.filter(chosen.contains).map { files[$0] }
    }

    /// Každý súbor raz; ten istý býva nahraný viackrát. Poradie podľa najlepšieho miesta v niektorej z odpovedí.
    static func merge(_ answers: [[FastShareFile]]) -> [FastShareFile] {
        var ids = Set<String>(), sizes = Set<Double>()
        let all = answers.enumerated().flatMap { n, list in list.enumerated().map { (place: $0.offset, answer: n, file: $0.element) } }
        return all.sorted { ($0.place, $0.answer) < ($1.place, $1.answer) }.map(\.file).filter { f in
            ids.insert(f.id).inserted && (f.size.map { sizes.insert($0).inserted } ?? true)
        }
    }

    /// Odpovede v poradí otázok, nil = otázka zlyhala.
    private static func files(for queries: [String]) async -> [[FastShareFile]?] {
        await withTaskGroup(of: (Int, [FastShareFile]?).self) { group in
            for (i, q) in queries.enumerated() { group.addTask { (i, try? await search(q)) } }
            var out = [[FastShareFile]?](repeating: nil, count: queries.count)
            for await (i, list) in group { out[i] = list }
            return out
        }
    }

    static func search(_ query: String) async throws -> [FastShareFile] {
        let data = try await ask("search", [("pagination", "200"), ("term", query), ("adult", "false")])
        guard let a = try? JSONDecoder().decode(FastShareAnswer.self, from: data) else { throw Problem.unavailable("odpovedi appka nerozumie") }
        return a.files
    }

    // MARK: Kontrola účtu a prehrávania (Nastavenia)

    static func status() async -> AddonStatus {
        do {
            let c = try await FastShareSession.shared.login(fresh: true).credit
            return c.isEmpty ? AddonStatus(level: .warning, text: Problem.noCredit.sentence) : AddonStatus(level: .ok, text: c.label)
        } catch {
            return problem(error)
        }
    }

    private static func problem(_ e: Error) -> AddonStatus {
        AddonStatus(level: .problem, text: (e as? Problem ?? .unavailable("neodpovedá")).sentence)
    }

    /// Prejde celú cestu od prihlásenia po kúsok filmu a povie, kde to viazne.
    static func tryPlayback() async -> AddonStatus {
        let login: Login
        do { login = try await FastShareSession.shared.login(fresh: true) } catch { return problem(error) }
        guard !login.credit.isEmpty else { return problem(Problem.noCredit) }
        let found = await find(Dubbing.control)
        let files = found.files.filter { ($0.size ?? 0) > 300e6 && login.credit.covers($0.size) }.sorted { ($0.size ?? 0) < ($1.size ?? 0) }
        guard !files.isEmpty else {
            return problem(Problem.unavailable(found.failed ? "hľadanie neodpovedá" : "skúšobný film Matrix sa nenašiel"))
        }
        var first: AddonStatus?
        // Jeden súbor môže byť zmazaný alebo na pokazenom serveri.
        for f in files.prefix(3) {
            let r = await probe(f, login)
            if r.level == .ok { return r }
            first = first ?? r
        }
        return first ?? problem(Problem.unavailable("skúška sa nepodarila"))
    }

    /// Sťahovanie s prihlásením, ktoré platí aj po presmerovaní na server so súborom.
    private static func downloads(_ login: Login) -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        for site in sites {
            let cookie = HTTPCookie(properties: [.name: cookieName, .value: login.session, .domain: "." + site, .path: "/", .secure: "TRUE"])
            if let cookie { config.httpCookieStorage?.setCookie(cookie) }
        }
        return config
    }

    /// Na skúšku rýchlosti. Sťahovanie na kredit by ho míňalo, preto sa vtedy nemeria.
    static func meterConfiguration() async throws -> URLSessionConfiguration {
        let l = try await FastShareSession.shared.login()
        guard l.credit.unlimited else { throw Problem.unavailable("nemeria sa, míňal by sa kredit") }
        return downloads(l)
    }

    /// Začiatok súboru a kúsok zo stredu, tak ako ich pýta prehrávač.
    private static func probe(_ f: FastShareFile, _ login: Login) async -> AddonStatus {
        guard let url = URL(string: f.url) else { return problem(Problem.unavailable("chybná adresa súboru")) }
        let config = downloads(login)
        config.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        func piece(from offset: Int64) async throws -> (code: Int, isPage: Bool) {
            var req = URLRequest(url: url)
            req.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range")
            let (bytes, resp) = try await session.bytes(for: req)
            defer { bytes.task.cancel() }
            var data = Data()
            for try await b in bytes {
                data.append(b)
                if data.count >= 65_536 { break }
            }
            guard let first = data.first else { throw Problem.unavailable("server súboru nič neposlal") }
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, resp.mimeType?.hasPrefix("text/") == true || first == UInt8(ascii: "<"))
        }
        let account = "Skontrolujte na fastshare.cz, či má účet neobmedzené sťahovanie alebo dosť kreditu."
        do {
            let t0 = Date()
            let start = try await piece(from: 0)
            let time = String(format: "%.1f s", Date().timeIntervalSince(t0)).replacingOccurrences(of: ".", with: ",")
            switch start.code {
            case 200, 206: break
            case 401, 403: return AddonStatus(level: .problem, text: "Server súbor odmietol (\(start.code)). \(account)")
            case 404, 410: return AddonStatus(level: .problem, text: "Skúšobný súbor už na serveri nie je (\(start.code)).")
            case 429, 503: return AddonStatus(level: .problem, text: "Server je preťažený (\(start.code)), skúste to neskôr.")
            default: return AddonStatus(level: .problem, text: "Server súboru vrátil chybu \(start.code).")
            }
            if start.isPage { return AddonStatus(level: .problem, text: "Namiesto filmu prišla webová stránka. \(account)") }
            let middle = try? await piece(from: Int64((f.size ?? 0) / 2))
            guard start.code == 206, middle?.code == 206, middle?.isPage == false else {
                return AddonStatus(level: .warning, text: "Film prišiel za \(time), ale nedá sa v ňom pretáčať.")
            }
            return AddonStatus(level: .ok, text: "Film prišiel za \(time) a dá sa v ňom aj pretáčať.")
        } catch {
            return problem(connection(error))
        }
    }

    // MARK: Spojenie

    /// Bez vyrovnávacej pamäte a cookies, aby po hesle ani relácii neostala stopa.
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 12
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    private static let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// Prihlásiť sa dá len takto, heslo v tele požiadavky FastShare neprijíma.
    private static func ask(_ process: String, _ params: [(String, String)]) async throws -> Data {
        let query = params.map { "&\($0)=\($1.addingPercentEncoding(withAllowedCharacters: safe) ?? "")" }.joined()
        guard let url = URL(string: "https://fastshare.cz/api/api_kodi.php?process=\(process)\(query)") else {
            throw Problem.unavailable("chybná adresa")
        }
        do {
            let (data, resp) = try await session.data(from: url)
            switch (resp as? HTTPURLResponse)?.statusCode ?? 0 {
            // V názvoch bývajú poškodené znaky, na ktorých by sa čítanie celej odpovede zastavilo.
            case 200..<300: return Data(String(decoding: data, as: UTF8.self).utf8)
            case 400, 401: throw process == "login" ? Problem.badLogin : .unavailable("odmietol hľadanie")
            case let code: throw Problem.unavailable("server vrátil chybu \(code)")
            }
        } catch {
            throw connection(error)
        }
    }

    /// Chyba obsahuje celú adresu, teda aj heslo. Ďalej ide len jej druh.
    private static func connection(_ e: Error) -> Problem {
        if let p = e as? Problem { return p }
        switch (e as? URLError)?.code {
        case .timedOut?: return .unavailable("neodpovedá (vypršal čas)")
        case .notConnectedToInternet?, .networkConnectionLost?, .dataNotAllowed?:
            return .unavailable("zariadenie je bez internetu alebo spojenie vypadlo")
        default: return .unavailable("spojenie zlyhalo")
        }
    }
}

/// Prihlásenie sa chvíľu pamätá, aby sa pri každom hľadaní a spustení neopakovalo.
actor FastShareSession {
    static let shared = FastShareSession()
    /// Relácia vydrží dlhšie, ale kredit sa medzitým mení.
    static let validity: Double = 5 * 60

    private var last: (account: FastShareAccount, result: Result<FastShare.Login, FastShare.Problem>, date: Date)?
    private var running: (account: FastShareAccount, job: Task<FastShare.Login, Error>)?

    /// - Parameter fresh: overiť účet znova, aj keď si ho ešte pamätáme (Nastavenia, zlyhané prehrávanie).
    func login(fresh: Bool = false) async throws -> FastShare.Login {
        guard let account = FastShare.savedAccount else { throw FastShare.Problem.signedOut }
        if !fresh, let l = last, l.account == account, Date().timeIntervalSince(l.date) < Self.validity { return try l.result.get() }
        let job: Task<FastShare.Login, Error>
        if let r = running, r.account == account {
            job = r.job
        } else {
            job = Task { try await FastShare.login(account) }
            running = (account, job)
        }
        do {
            let l = try await job.value
            finish(account, .success(l))
            return l
        } catch {
            let p = error as? FastShare.Problem ?? .unavailable("neodpovedá")
            // Odmietnuté heslo sa neskúša stále dookola; po výpadku sa môže hneď znova.
            finish(account, p == .badLogin ? .failure(p) : nil)
            throw p
        }
    }

    private func finish(_ account: FastShareAccount, _ result: Result<FastShare.Login, FastShare.Problem>?) {
        if running?.account == account { running = nil }
        guard account == FastShare.savedAccount else { return }
        switch result {
        case .success(let l)?:
            // Prázdny účet môže byť o chvíľu dobitý, preto sa nepamätá.
            last = l.credit.isEmpty ? nil : (account, .success(l), Date())
            FastShare.save(l.credit)
        case .failure(let p)?:
            last = (account, .failure(p), Date())
            FastShare.save(FastShareCredit(unlimited: false, bytes: 0))
        case nil:
            last = nil
        }
    }
}

// MARK: - Odpovede servera

struct FastShareFile: Decodable, Hashable {
    let id: String
    let name: String
    let url: String
    let size: Double?
    /// V sekundách, nil = server ju nepozná.
    let duration: Double?
    /// `VideoQuality` podľa samotného videa, nie podľa názvu. nil = server ju nepozná.
    let quality: Int?

    private enum Keys: String, CodingKey {
        case id, filename, data, resolution, duration
        case url = "download_url"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(String.self, forKey: .id)
        name = Self.unescape(try c.decode(String.self, forKey: .filename))
        url = try c.decode(String.self, forKey: .url)
        guard let u = URL(string: url), u.scheme == "https", FastShare.site(of: u.host) != nil else {
            throw DecodingError.dataCorruptedError(forKey: .url, in: c, debugDescription: "")
        }
        size = (try? c.decode(FastShareAmount.self, forKey: .data))?.value.flatMap { $0 > 0 ? $0 : nil }
        // Okrúhle hodiny server dopĺňa, keď dĺžku nezistil.
        duration = (try? c.decode(FastShareAmount.self, forKey: .duration))?.value.flatMap { $0 > 0 && $0.truncatingRemainder(dividingBy: 3600) != 0 ? $0 : nil }
        quality = (try? c.decode(String.self, forKey: .resolution)).flatMap(Self.quality)
    }

    /// „1080p“, „1920x800“; „N/AxN/A“, „7671 px“ a „coded_600xcoded_900“ nič neznamenajú.
    static func quality(_ resolution: String) -> Int? {
        guard resolution.range(of: #"^\d{3,4}(p|x\d{3,4})$"#, options: .regularExpression) != nil else { return nil }
        let q = VideoQuality.detect([resolution])
        return q == VideoQuality.unknown ? nil : q
    }

    static func unescape(_ s: String) -> String {
        guard s.contains("&") else { return s }
        return [("&#39;", "'"), ("&#039;", "'"), ("&quot;", "\""), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&amp;", "&")]
            .reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    var stream: StreamItem {
        var s = StreamItem()
        s.url = url
        s.behaviorHints = StreamItem.Hints(filename: name, videoSize: size.map(FlexibleNumber.init))
        s.quality = quality
        s.duration = duration
        return s
    }
}

struct FastShareAnswer: Decodable {
    let files: [FastShareFile]

    private enum Keys: String, CodingKey { case search, file }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self).nestedContainer(keyedBy: Keys.self, forKey: .search)
        if let list = try? c.decode([Lossy<FastShareFile>].self, forKey: .file) {
            files = list.compactMap(\.value)
        } else {
            // Jediný výsledok môže prísť aj bez zoznamu.
            files = [try? c.decode(FastShareFile.self, forKey: .file)].compactMap { $0 }
        }
    }
}

/// `{"unit": "B", "value": "1751198153"}`
private struct FastShareAmount: Decodable {
    let value: Double?

    private enum Keys: String, CodingKey { case value }

    init(from decoder: Decoder) throws {
        value = try decoder.container(keyedBy: Keys.self).decode(FlexibleNumber.self, forKey: .value).value
    }
}

private struct FastShareLogin: Decodable {
    struct User: Decodable {
        let hash: String?
        let unlimited: Bool
        let megabytes: Double

        private enum Keys: String, CodingKey { case hash, unlimited, data }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            hash = try? c.decode(String.self, forKey: .hash)
            let text = (try? c.decode(String.self, forKey: .unlimited))?.lowercased()
            unlimited = (try? c.decode(Bool.self, forKey: .unlimited)) ?? (try? c.decode(Int.self, forKey: .unlimited)).map { $0 != 0 }
                ?? (text == "true" || text == "1")
            megabytes = (try? c.decode(FastShareAmount.self, forKey: .data))?.value ?? 0
        }
    }
    let user: User
}
