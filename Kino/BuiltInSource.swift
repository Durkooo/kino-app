import Foundation

/// Zdroj zabudovaný priamo v Kine, na ktorý treba vlastný účet. V zozname zdrojov sa správa ako addon, medzi nainštalované však nepatrí.
enum BuiltInSource: String, CaseIterable, Identifiable {
    case webshare, fastShare

    var id: String { rawValue }

    var service: any FileService.Type {
        switch self {
        case .webshare: return Webshare.self
        case .fastShare: return FastShare.self
        }
    }

    var addon: InstalledAddon { service.addon }
    var name: String { service.addon.manifest.name }

    static func of(_ addon: InstalledAddon) -> BuiltInSource? { allCases.first { $0.addon.id == addon.id } }

    /// - Parameter id: `RankedStream.id`
    static func owner(of id: String) -> BuiltInSource? { allCases.first { id.hasPrefix($0.addon.id + "#") } }
}

/// Úložisko súborov, v ktorom sa hľadá podľa názvu.
protocol FileService {
    static var addon: InstalledAddon { get }
    /// Prečo sa s prihláseným účtom nedá prehrávať.
    static var unpaid: SourceProblem { get }
    /// Ako dlho sa prihlásenie pamätá.
    static var validity: Double { get }
    /// Čo z mena a hesla sa uloží.
    static func account(name: String, password: String) async throws -> SourceAccount
    static func login(_ account: SourceAccount) async throws -> SourceLogin
    static func search(_ query: String) async throws -> [StoredFile]
    /// Doplní, čo hľadanie o súboroch neprezradilo.
    static func detailed(_ files: [StoredFile], for title: TitleMatcher) async -> [StoredFile]
    /// - Parameter address: `StoredFile.address`
    static func ticket(for address: String, login: SourceLogin) async throws -> PlayTicket
    /// Na vlastné sťahovanie appky, teda na skúšky.
    static func downloads(_ login: SourceLogin) -> URLSessionConfiguration
}

extension FileService {
    /// Relácia vydrží dlhšie, ale kredit sa medzitým mení.
    static var validity: Double { 5 * 60 }
    static func account(name: String, password: String) async throws -> SourceAccount { SourceAccount(login: name, password: password) }
    static func detailed(_ files: [StoredFile], for title: TitleMatcher) async -> [StoredFile] { files }
    static func downloads(_ login: SourceLogin) -> URLSessionConfiguration { .ephemeral }
}

// MARK: - Účet

/// Ukladá sa do zariadenia a do iCloudu používateľa, odkiaľ ho prevezme Apple TV.
struct SourceAccount: Codable, Hashable {
    var login: String
    /// Webshare namiesto hesla prijíma aj jeho odtlačok, ukladá sa teda len ten.
    var password: String
}

/// Čo sa dá s účtom prehrať.
struct SourceCredit: Codable, Hashable {
    var unlimited: Bool
    /// V bajtoch.
    var bytes: Double
    /// Koľko dní ešte platí VIP. Na FastShare sa neuvádza.
    var days: Int?

    func covers(_ size: Double?) -> Bool { unlimited || bytes > max(size ?? 0, 0) }
    /// Najmenší film má niekoľko stoviek MB.
    var isEmpty: Bool { !covers(100e6) }

    var label: String {
        if let days, unlimited { return days > 0 ? "VIP ešte " + plural(days, "deň", "dni", "dní") : "VIP" }
        return unlimited ? "Neobmedzené sťahovanie" : "Kredit " + VideoQuality.format(bytes)
    }
}

enum SourceProblem: Error, Hashable {
    case signedOut, badLogin, noCredit, noVIP, unavailable(String)
    /// Týka sa jediného súboru, ostatné môžu ísť.
    case file(String)

    /// Za „FastShare: “
    var note: String {
        switch self {
        case .signedOut: return "chýba prihlásenie"
        case .badLogin: return "nesprávne meno alebo heslo"
        case .noCredit: return "účet nemá neobmedzené sťahovanie ani dosť kreditu"
        case .noVIP: return "účet nemá VIP, bez neho je sťahovanie na film pomalé"
        case .unavailable(let why), .file(let why): return why
        }
    }
    var sentence: String { note.prefix(1).uppercased() + note.dropFirst() + "." }
    /// S týmto účtom sa teraz neprehrá žiadny súbor; pri výpadku spojenia to neplatí.
    var isAccount: Bool { self == .signedOut || self == .badLogin }

    init(_ error: Error) { self = error as? SourceProblem ?? .unavailable("neodpovedá") }
}

extension BuiltInSource {
    var accountKey: String { rawValue.lowercased() + ".account.v1" }
    private var creditKey: String { rawValue.lowercased() + ".credit.v1" }
    /// Záznam v iCloude po odhlásení. Keby tam nebol žiadny, nedalo by sa to rozoznať od prihlásenia, ktoré tam ešte nedošlo.
    static let signedOut = Data("-".utf8)

    /// Čitateľné aj mimo hlavného vlákna, kde sa hľadajú zdroje.
    var savedAccount: SourceAccount? { UserDefaults.standard.data(forKey: accountKey).flatMap(Self.decode) }
    /// Stav pri poslednom prihlásení; po odmietnutí hesla prázdny.
    var savedCredit: SourceCredit? { UserDefaults.standard.data(forKey: creditKey).flatMap(Self.decode) }

    static func decode<T: Decodable>(_ data: Data) -> T? { try? JSONDecoder().decode(T.self, from: data) }

    func save(_ account: SourceAccount?) {
        if account != savedAccount { save(SourceCredit?.none) }
        UserDefaults.standard.set(account.flatMap { try? JSONEncoder().encode($0) }, forKey: accountKey)
    }

    fileprivate func save(_ credit: SourceCredit?) {
        UserDefaults.standard.set(credit.flatMap { try? JSONEncoder().encode($0) }, forKey: creditKey)
    }
}

// MARK: - Prihlásenie

struct SourceLogin {
    let session: String
    let credit: SourceCredit
    var date = Date()

    /// Relácia mohla medzitým prestať platiť, napr. po prihlásení na inom zariadení.
    func isOld(now: Date = Date()) -> Bool { now.timeIntervalSince(date) > 5 }
}

/// Prihlásenie sa chvíľu pamätá, aby sa pri každom hľadaní a spustení neopakovalo.
actor SourceSession {
    private static let all = Dictionary(uniqueKeysWithValues: BuiltInSource.allCases.map { ($0, SourceSession($0)) })
    static func of(_ source: BuiltInSource) -> SourceSession { all[source]! }

    private let source: BuiltInSource
    private var last: (account: SourceAccount, result: Result<SourceLogin, SourceProblem>, until: Date)?
    private var running: (account: SourceAccount, job: Task<SourceLogin, Error>)?

    private init(_ source: BuiltInSource) { self.source = source }

    /// - Parameter fresh: overiť účet znova, aj keď si ho ešte pamätáme (Nastavenia, zlyhané prehrávanie).
    func login(fresh: Bool = false) async throws -> SourceLogin {
        guard let account = source.savedAccount else { throw SourceProblem.signedOut }
        if !fresh, let l = last, l.account == account, Date() < l.until { return try l.result.get() }
        let job: Task<SourceLogin, Error>
        if let r = running, r.account == account {
            job = r.job
        } else {
            job = Task { [source] in try await source.service.login(account) }
            running = (account, job)
        }
        do {
            let l = try await job.value
            finish(account, .success(l))
            return l
        } catch {
            let p = SourceProblem(error)
            // Odmietnuté heslo sa neskúša stále dookola; po výpadku sa môže hneď znova.
            finish(account, p == .badLogin ? .failure(p) : nil)
            throw p
        }
    }

    private func finish(_ account: SourceAccount, _ result: Result<SourceLogin, SourceProblem>?) {
        if running?.account == account { running = nil }
        guard account == source.savedAccount else { return }
        switch result {
        case .success(let l)?:
            // Prázdny účet môže byť o chvíľu dobitý, preto sa nepamätá.
            last = l.credit.isEmpty ? nil : (account, .success(l), Date(timeIntervalSinceNow: source.service.validity))
            source.save(l.credit)
        case .failure(let p)?:
            last = (account, .failure(p), Date(timeIntervalSinceNow: 5 * 60))
            source.save(SourceCredit(unlimited: false, bytes: 0))
        case nil:
            last = nil
        }
    }
}

// MARK: - Hľadanie a prehrávanie

/// Kam má ísť prehrávač. Prihlásenie sa do adresy videa ani do histórie nedostane.
struct PlayTicket {
    let url: URL
    var headers: [String: String] = [:]
    /// Server dal pomalý odkaz, aký dostane aj neprihlásený.
    var isSlow = false
    /// Keď súbor zlyhá, oplatí sa ho skúsiť ešte raz s novým prihlásením.
    var isOld = false
}

extension BuiltInSource {
    /// Súbory k filmu alebo časti seriálu, ktoré sa s účtom dajú prehrať, najvýstižnejšie prvé.
    func streams(for target: PlaybackTarget) async -> SourceBridge.Result {
        guard target.type == "movie" || target.season != nil && target.episode != nil else {
            return SourceBridge.Result(note: "hľadať sa dajú len filmy a časti seriálov")
        }
        async let login = signIn()
        let found = await FileSearch.find(target, in: service)
        var credit: SourceCredit?
        switch await login {
        case .success(let l): credit = l.credit
        // Účet, s ktorým sa nič neprehrá, nie je výpadok: opakované hľadanie by dopadlo rovnako.
        case .failure(let p) where p.isAccount: return SourceBridge.Result(note: p.note)
        // Prihlásenie sa pri prehrávaní skúsi znova.
        case .failure: break
        }
        let affordable = found.files.filter { credit?.covers($0.size) ?? true }
        if credit?.isEmpty == true || affordable.isEmpty && !found.files.isEmpty { return SourceBridge.Result(note: service.unpaid.note) }

        let list = await service.detailed(FileSearch.pick(affordable, found.title), for: found.title)
        let note = found.failed ? "neodpovedal pri hľadaní „\(target.fullTitle)“" : "„\(target.fullTitle)“ sa nenašlo"
        return SourceBridge.Result(streams: list.map(\.stream), note: list.isEmpty ? note : nil, failed: found.failed)
    }

    private func signIn() async -> Result<SourceLogin, SourceProblem> {
        do { return .success(try await SourceSession.of(self).login()) } catch { return .failure(SourceProblem(error)) }
    }

    func ticket(for stream: StreamItem, fresh: Bool = false) async throws -> PlayTicket {
        let size = stream.behaviorHints?.videoSize?.value
        func ask(fresh: Bool) async throws -> (login: SourceLogin, ticket: PlayTicket) {
            let l = try await SourceSession.of(self).login(fresh: fresh)
            guard l.credit.covers(size) else { throw service.unpaid }
            return (l, try await service.ticket(for: stream.url ?? "", login: l))
        }
        var r = try await ask(fresh: fresh)
        // Neplatnú reláciu Webshare neohlási, len dá odkaz ako neprihlásenému.
        if r.ticket.isSlow, r.login.isOld() { r = try await ask(fresh: true) }
        r.ticket.isOld = r.login.isOld()
        return r.ticket
    }

    // MARK: Skúšky (Nastavenia)

    func status() async -> AddonStatus {
        do {
            let c = try await SourceSession.of(self).login(fresh: true).credit
            return c.isEmpty ? AddonStatus(level: .warning, text: service.unpaid.sentence) : AddonStatus(level: .ok, text: c.label)
        } catch {
            return Self.problem(error)
        }
    }

    private static func problem(_ e: Error) -> AddonStatus { AddonStatus(level: .problem, text: SourceProblem(e).sentence) }

    /// Na skúšku rýchlosti. Sťahovanie na kredit by ho míňalo, preto sa vtedy nemeria.
    func download(of stream: StreamItem) async throws -> (request: URLRequest, configuration: URLSessionConfiguration) {
        let l = try await SourceSession.of(self).login()
        guard l.credit.unlimited else { throw l.credit.isEmpty ? service.unpaid : SourceProblem.unavailable("nemeria sa, míňal by sa kredit") }
        return (URLRequest(url: try await ticket(for: stream).url), service.downloads(l))
    }

    /// Prejde celú cestu od prihlásenia po kúsok filmu a povie, kde to viazne.
    func tryPlayback() async -> AddonStatus {
        let login: SourceLogin
        do { login = try await SourceSession.of(self).login(fresh: true) } catch { return Self.problem(error) }
        guard !login.credit.isEmpty else { return Self.problem(service.unpaid) }
        let found = await FileSearch.find(Dubbing.control, in: service)
        let files = found.files.filter { ($0.size ?? 0) > 300e6 && login.credit.covers($0.size) }.sorted { ($0.size ?? 0) < ($1.size ?? 0) }
        guard !files.isEmpty else {
            return Self.problem(SourceProblem.unavailable(found.failed ? "hľadanie neodpovedá" : "skúšobný film Matrix sa nenašiel"))
        }
        var first: AddonStatus?
        // Jeden súbor môže byť zmazaný alebo na pokazenom serveri.
        for f in files.prefix(3) {
            let r = await probe(f, login)
            if r.level == .ok { return r }
            first = first ?? r
        }
        return first ?? Self.problem(SourceProblem.unavailable("skúška sa nepodarila"))
    }

    /// Začiatok súboru a kúsok zo stredu, tak ako ich pýta prehrávač.
    private func probe(_ f: StoredFile, _ login: SourceLogin) async -> AddonStatus {
        let ticket: PlayTicket
        do { ticket = try await service.ticket(for: f.address, login: login) } catch { return Self.problem(error) }
        let config = service.downloads(login)
        config.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        func piece(from offset: Int64) async throws -> (code: Int, isPage: Bool) {
            var req = URLRequest(url: ticket.url)
            req.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range")
            let (bytes, resp) = try await session.bytes(for: req)
            defer { bytes.task.cancel() }
            var data = Data()
            for try await b in bytes {
                data.append(b)
                if data.count >= 65_536 { break }
            }
            guard let first = data.first else { throw SourceProblem.unavailable("server súboru nič neposlal") }
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, resp.mimeType?.hasPrefix("text/") == true || first == UInt8(ascii: "<"))
        }
        let account = self == .webshare ? "Skontrolujte na webshare.cz, či účtu platí VIP."
            : "Skontrolujte na fastshare.cz, či má účet neobmedzené sťahovanie alebo dosť kreditu."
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
            if ticket.isSlow { return AddonStatus(level: .warning, text: "Film prišiel, ale len pomalým odkazom bez VIP. \(account)") }
            return AddonStatus(level: .ok, text: "Film prišiel za \(time) a dá sa v ňom aj pretáčať.")
        } catch {
            return Self.problem(ServiceConnection.problem(error))
        }
    }
}

// MARK: - Spojenie

enum ServiceConnection {
    /// Bez vyrovnávacej pamäte a cookies, aby po hesle ani relácii neostala stopa.
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 12
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    private static let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// „a=1&b=2“
    static func form(_ params: [(String, String)]) -> String {
        params.map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: safe) ?? "")" }.joined(separator: "&")
    }

    /// Chyba obsahuje celú adresu, teda pri FastShare aj heslo. Ďalej ide len jej druh.
    static func problem(_ e: Error) -> SourceProblem {
        if let p = e as? SourceProblem { return p }
        switch (e as? URLError)?.code {
        case .timedOut?: return .unavailable("neodpovedá (vypršal čas)")
        case .notConnectedToInternet?, .networkConnectionLost?, .dataNotAllowed?:
            return .unavailable("zariadenie je bez internetu alebo spojenie vypadlo")
        default: return .unavailable("spojenie zlyhalo")
        }
    }
}
