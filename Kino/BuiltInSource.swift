import Foundation

/// Zdroj zabudovaný priamo v Kine, na ktorý treba vlastný účet. V zozname zdrojov sa správa ako addon, medzi nainštalované však nepatrí.
enum BuiltInSource: String, CaseIterable, Identifiable {
    case webshare, sosac, fastShare

    var id: String { rawValue }

    var service: any SourceService.Type {
        switch self {
        case .webshare: return Webshare.self
        case .sosac: return Sosac.self
        case .fastShare: return FastShare.self
        }
    }

    var addon: InstalledAddon { service.addon }
    var name: String { service.addon.manifest.name }

    static func of(_ addon: InstalledAddon) -> BuiltInSource? { allCases.first { $0.addon.id == addon.id } }

    /// - Parameter id: `RankedStream.id`
    static func owner(of id: String) -> BuiltInSource? { allCases.first { id.hasPrefix($0.addon.id + "#") } }
}

protocol SourceService {
    static var addon: InstalledAddon { get }
    /// Prečo sa s prihláseným účtom nedá prehrávať.
    static var unpaid: SourceProblem { get }
    /// Ako sa predplatné volá.
    static var plan: String { get }
    /// Čo spraviť, keď server video odmietne.
    static var advice: String { get }
    /// Ako dlho sa prihlásenie pamätá.
    static var validity: Double { get }
    /// Čo z mena a hesla sa uloží.
    static func account(name: String, password: String) async throws -> SourceAccount
    static func login(_ account: SourceAccount) async throws -> SourceLogin
    /// - Parameter credit: počká na prihlásenie, ktoré beží popri hľadaní; nil = nezistil sa.
    static func streams(for target: PlaybackTarget, credit: @escaping @Sendable () async -> SourceCredit?) async -> SourceBridge.Result
    /// Film na skúšku prehrávania, v poradí, v akom sa majú súbory skúšať.
    static func samples(_ credit: SourceCredit) async -> (files: [StreamItem], failed: Bool)
    /// - Parameter address: `StreamItem.url`
    static func ticket(for address: String, login: SourceLogin) async throws -> PlayTicket
    /// Na vlastné sťahovanie appky, teda na skúšky.
    static func downloads(_ login: SourceLogin) -> URLSessionConfiguration
}

extension SourceService {
    static var plan: String { "VIP" }
    /// Relácia vydrží dlhšie, ale kredit sa medzitým mení.
    static var validity: Double { 5 * 60 }
    static func account(name: String, password: String) async throws -> SourceAccount { SourceAccount(login: name, password: password) }
    static func downloads(_ login: SourceLogin) -> URLSessionConfiguration { .ephemeral }
}

/// Úložisko súborov, v ktorom sa hľadá podľa názvu.
protocol FileService: SourceService {
    static func search(_ query: String) async throws -> [StoredFile]
    /// Doplní, čo hľadanie o súboroch neprezradilo.
    static func detailed(_ files: [StoredFile], for title: TitleMatcher) async -> [StoredFile]
}

extension FileService {
    static func detailed(_ files: [StoredFile], for title: TitleMatcher) async -> [StoredFile] { files }

    /// Súbory, ktoré sa s účtom dajú prehrať, najvýstižnejšie prvé.
    static func streams(for target: PlaybackTarget, credit: @escaping @Sendable () async -> SourceCredit?) async -> SourceBridge.Result {
        let found = await FileSearch.find(target, in: self)
        let credit = await credit()
        let affordable = found.files.filter { credit?.covers($0.size) ?? true }
        if credit?.isEmpty == true || affordable.isEmpty && !found.files.isEmpty { return SourceBridge.Result(note: unpaid.note) }

        let list = await detailed(FileSearch.pick(affordable, found.title), for: found.title)
        let note = found.failed ? "neodpovedal pri hľadaní „\(target.fullTitle)“" : "„\(target.fullTitle)“ sa nenašlo"
        return SourceBridge.Result(streams: list.map(\.stream), note: list.isEmpty ? note : nil, failed: found.failed)
    }

    static func samples(_ credit: SourceCredit) async -> (files: [StreamItem], failed: Bool) {
        let found = await FileSearch.find(Dubbing.control, in: self)
        let files = found.files.filter { ($0.size ?? 0) > 300e6 && credit.covers($0.size) }.sorted { ($0.size ?? 0) < ($1.size ?? 0) }
        return (files.map(\.stream), found.failed)
    }
}

// MARK: - Účet

/// Ukladá sa do zariadenia a do iCloudu používateľa, odkiaľ ho prevezme Apple TV.
struct SourceAccount: Codable, Hashable {
    var login: String
    /// Webshare a Streamuj.tv namiesto hesla prijímajú aj jeho odtlačok, ukladá sa teda len ten.
    var password: String
}

/// Čo sa dá s účtom prehrať.
struct SourceCredit: Codable, Hashable {
    var unlimited: Bool
    /// V bajtoch.
    var bytes: Double
    /// Koľko dní ešte platí predplatné, 0 = neuviedlo sa. Na FastShare predplatné nie je.
    var days: Int?

    func covers(_ size: Double?) -> Bool { unlimited || bytes > max(size ?? 0, 0) }
    /// Najmenší film má niekoľko stoviek MB.
    var isEmpty: Bool { !covers(100e6) }

    func label(_ plan: String) -> String {
        if let days, unlimited { return days > 0 ? "\(plan) ešte " + plural(days, "deň", "dni", "dní") : plan }
        return unlimited ? "Neobmedzené sťahovanie" : "Kredit " + VideoQuality.format(bytes)
    }
}

enum SourceProblem: Error, Hashable {
    case signedOut, badLogin, noCredit, noVIP, noPremium, unavailable(String)
    /// Týka sa jediného súboru, ostatné môžu ísť.
    case file(String)

    /// Za „FastShare: “
    var note: String {
        switch self {
        case .signedOut: return "chýba prihlásenie"
        case .badLogin: return "nesprávne meno alebo heslo"
        case .noCredit: return "účet nemá neobmedzené sťahovanie ani dosť kreditu"
        case .noVIP: return "účet nemá VIP, bez neho je sťahovanie na film pomalé"
        case .noPremium: return "účet na Streamuj.tv nemá premium, bez neho pustí len časť filmu"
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
    private var planKey: String { rawValue.lowercased() + ".plan.v1" }
    /// Záznam v iCloude po odhlásení. Keby tam nebol žiadny, nedalo by sa to rozoznať od prihlásenia, ktoré tam ešte nedošlo.
    static let signedOut = Data("-".utf8)

    /// Čitateľné aj mimo hlavného vlákna, kde sa hľadajú zdroje.
    var savedAccount: SourceAccount? { UserDefaults.standard.data(forKey: accountKey).flatMap(Self.decode) }
    /// Stav pri poslednom prihlásení; po odmietnutí hesla prázdny.
    var savedCredit: SourceCredit? { UserDefaults.standard.data(forKey: creditKey).flatMap(Self.decode) }

    var savedPlan: PlanDates? { UserDefaults.standard.data(forKey: planKey).flatMap(Self.decode) }

    static func decode<T: Decodable>(_ data: Data) -> T? { try? JSONDecoder().decode(T.self, from: data) }

    func save(_ account: SourceAccount?) {
        if account != savedAccount { save(SourceCredit?.none) }
        UserDefaults.standard.set(account.flatMap { try? JSONEncoder().encode($0) }, forKey: accountKey)
    }

    fileprivate func save(_ credit: SourceCredit?) {
        let plan = credit.flatMap { PlanDates.next(after: savedPlan, days: $0.days) }
        UserDefaults.standard.set(plan.flatMap { try? JSONEncoder().encode($0) }, forKey: planKey)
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
    /// Čo sa s účtom dá prehrať k filmu alebo časti seriálu.
    func streams(for target: PlaybackTarget) async -> SourceBridge.Result {
        guard target.type == "movie" || target.season != nil && target.episode != nil else {
            return SourceBridge.Result(note: "hľadať sa dajú len filmy a časti seriálov")
        }
        let login = Task { await signIn() }
        let found = await service.streams(for: target) {
            switch await login.value {
            case .success(let l): return l.credit
            case .failure(let p): return p.isAccount ? SourceCredit(unlimited: false, bytes: 0) : nil
            }
        }
        // Účet, s ktorým sa nič neprehrá, nie je výpadok: opakované hľadanie by dopadlo rovnako.
        switch await login.value {
        case .success(let l): return l.credit.isEmpty ? SourceBridge.Result(note: service.unpaid.note) : found
        case .failure(let p) where p.isAccount: return SourceBridge.Result(note: p.note)
        // Prihlásenie sa pri prehrávaní skúsi znova.
        case .failure: return found
        }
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
            return c.isEmpty ? AddonStatus(level: .warning, text: service.unpaid.sentence) : AddonStatus(level: .ok, text: c.label(service.plan))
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
        let found = await service.samples(login.credit)
        guard !found.files.isEmpty else {
            return Self.problem(SourceProblem.unavailable(found.failed ? "hľadanie neodpovedá" : "skúšobný film Matrix sa nenašiel"))
        }
        var first: AddonStatus?
        // Jeden súbor môže byť zmazaný alebo na pokazenom serveri.
        for f in found.files.prefix(3) {
            let r = await probe(f, login)
            if r.level == .ok { return r }
            first = first ?? r
        }
        return first ?? Self.problem(SourceProblem.unavailable("skúška sa nepodarila"))
    }

    /// Začiatok súboru a kúsok zo stredu, tak ako ich pýta prehrávač.
    private func probe(_ f: StreamItem, _ login: SourceLogin) async -> AddonStatus {
        let ticket: PlayTicket
        do { ticket = try await service.ticket(for: f.url ?? "", login: login) } catch { return Self.problem(error) }
        let config = service.downloads(login)
        config.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        func piece(from offset: Int64) async throws -> (code: Int, isPage: Bool, size: Int64?) {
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
            let http = resp as? HTTPURLResponse
            return (http?.statusCode ?? 0, resp.mimeType?.hasPrefix("text/") == true || first == UInt8(ascii: "<"),
                    http?.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap { Int64($0) })
        }
        let account = service.advice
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
            let middle = try? await piece(from: (start.size ?? Int64(f.behaviorHints?.videoSize?.value ?? 0)) / 2)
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

    static func hex(_ digest: some Sequence<UInt8>) -> String { digest.map { String(format: "%02x", $0) }.joined() }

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
