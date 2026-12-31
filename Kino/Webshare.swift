import CryptoKit
import Foundation

/// Webshare. Hľadá sa bez prihlásenia, na prehratie treba účet s VIP. Odkaz na video dá server až pri prehrávaní a po čase prestane platiť.
enum Webshare: FileService {
    static let addon = InstalledAddon(manifestURL: URL(string: "https://webshare.cz")!,
                                      manifest: AddonManifest(id: "kino.webshare", name: "Webshare",
                                                              resources: [ResourceDecl(name: "stream")], types: ["movie", "series"]))
    static let unpaid = SourceProblem.noVIP
    /// Každé prihlásenie je pre server nové zariadenie. Neplatné sa spozná podľa pomalého odkazu.
    static let validity: Double = 60 * 60

    /// Ten istý súbor vie nájsť aj addon tohto úložiska.
    static func isAddon(_ name: String) -> Bool { name.lowercased().contains("webshare") }

    // MARK: Účet

    /// Heslo sa nikam neposiela ani neukladá, server chce jeho odtlačok. Ten prestane platiť až po zmene hesla.
    static func account(name: String, password: String) async throws -> SourceAccount {
        do {
            guard let salt = try await ask("salt", [("username_or_email", name)]).value("salt"), !salt.isEmpty else {
                throw SourceProblem.unavailable("odpovedi na prihlásenie appka nerozumie")
            }
            return SourceAccount(login: name, password: fingerprint(of: password, salt: salt))
        } catch let r as Refusal {
            throw r.code == "SALT_FATAL_1" ? SourceProblem.badLogin : r.problem("odmietol prihlásenie")
        }
    }

    static func login(_ a: SourceAccount) async throws -> SourceLogin {
        do {
            let digest = hex(Insecure.MD5.hash(data: Data("\(a.login):Webshare:\(a.password)".utf8)))
            let answer = try await ask("login", [("username_or_email", a.login), ("password", a.password), ("digest", digest), ("keep_logged_in", "1")])
            guard let token = answer.value("token"), !token.isEmpty else { throw SourceProblem.unavailable("odpovedi na prihlásenie appka nerozumie") }
            let user = try await ask("user_data", [("wst", token)])
            return SourceLogin(session: token, credit: SourceCredit(unlimited: user.value("vip") != "0", bytes: 0,
                                                                    days: user.value("vip_days").flatMap(Int.init) ?? 0))
        } catch let r as Refusal {
            switch r.code {
            case "LOGIN_FATAL_1": throw SourceProblem.badLogin
            case "LOGIN_FATAL_3": throw SourceProblem.unavailable("účet je zablokovaný")
            default: throw r.problem("odmietol prihlásenie")
            }
        }
    }

    /// SHA1(MD5-crypt(heslo))
    static func fingerprint(of password: String, salt: String) -> String {
        hex(Insecure.SHA1.hash(data: Data(md5Crypt(Array(password.utf8), salt: salt).utf8)))
    }

    private static func hex(_ digest: some Sequence<UInt8>) -> String { digest.map { String(format: "%02x", $0) }.joined() }

    /// `$1$soľ$odtlačok`, tak ako `openssl passwd -1`.
    static func md5Crypt(_ password: [UInt8], salt: String) -> String {
        func md5(_ b: [UInt8]) -> [UInt8] { Array(Insecure.MD5.hash(data: Data(b))) }
        let magic = "$1$"
        let salt = String((salt.hasPrefix(magic) ? String(salt.dropFirst(magic.count)) : salt).prefix { $0 != "$" }.prefix(8)), s = Array(salt.utf8)

        let mixed = md5(password + s + password)
        var start = password + Array(magic.utf8) + s
        for i in password.indices { start.append(mixed[i % 16]) }
        var n = password.count
        while n > 0 {
            start.append(n & 1 == 1 ? 0 : password[0])
            n >>= 1
        }
        var d = md5(start)
        for i in 0..<1000 {
            var round = i & 1 == 1 ? password : d
            if i % 3 != 0 { round += s }
            if i % 7 != 0 { round += password }
            round += i & 1 == 1 ? d : password
            d = md5(round)
        }

        let letters = Array("./0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
        var out = magic + salt + "$"
        func add(_ value: Int, _ count: Int) {
            var v = value
            for _ in 0..<count {
                out.append(letters[v & 63])
                v >>= 6
            }
        }
        for (a, b, c) in [(0, 6, 12), (1, 7, 13), (2, 8, 14), (3, 9, 15), (4, 10, 5)] { add(Int(d[a]) << 16 | Int(d[b]) << 8 | Int(d[c]), 4) }
        add(Int(d[11]), 2)
        return out
    }

    // MARK: Prehrávanie

    private static let scheme = "webshare:"

    static func ticket(for address: String, login: SourceLogin) async throws -> PlayTicket {
        guard address.hasPrefix(scheme) else { throw SourceProblem.file("chybná adresa súboru") }
        do {
            let answer = try await ask("file_link", [("ident", String(address.dropFirst(scheme.count))), ("wst", login.session), ("download_type", "video_stream"),
                                                     ("device_uuid", device), ("force_https", "1")])
            guard let link = answer.value("link"), let url = URL(string: link), url.scheme?.hasPrefix("http") == true else {
                throw SourceProblem.unavailable("odkaz na video neposlal")
            }
            return PlayTicket(url: url, isSlow: url.host?.hasPrefix("free.") == true)
        } catch let r as Refusal {
            switch r.code {
            case "FILE_LINK_FATAL_1": throw SourceProblem.file("súbor už na serveri nie je")
            case "FILE_LINK_FATAL_3": throw SourceProblem.file("súbor je na heslo")
            case "FILE_LINK_FATAL_4": throw SourceProblem.file("súbor je teraz nedostupný")
            case "FILE_LINK_FATAL_5": throw SourceProblem.unavailable("prehráva sa už na priveľa zariadeniach")
            case "FILE_LINK_FATAL_6": throw SourceProblem.file("súbor nie je verejný")
            default: throw r.problem("odkaz na video neposlal")
            }
        }
    }

    /// Náhodné číslo tejto inštalácie, aby server nerátal každé video za ďalšie zariadenie.
    private static var device: String {
        let key = "webshare.device.v1"
        if let saved = UserDefaults.standard.string(forKey: key) { return saved }
        let new = UUID().uuidString.lowercased()
        UserDefaults.standard.set(new, forKey: key)
        return new
    }

    // MARK: Hľadanie

    static func search(_ query: String) async throws -> [StoredFile] {
        do {
            return try await ask("search", [("what", query), ("category", "video"), ("limit", "120"), ("offset", "0")]).parts("file").compactMap(file)
        } catch let r as Refusal {
            throw r.problem("odmietol hľadanie")
        }
    }

    /// Medzi videami bývajú aj zvukové stopy a obrazy diskov.
    private static let unplayable: Set<String> = ["mka", "m4a", "mp3", "ac3", "iso", "img", "nrg", "rar", "zip", "srt", "sub"]

    private static func file(_ a: WebshareAnswer) -> StoredFile? {
        guard let id = a.value("ident"), !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }), let name = a.value("name"),
              a.value("password") != "1", !unplayable.contains((name as NSString).pathExtension.lowercased()),
              let size = a.value("size").flatMap(Double.init), size > 0 else { return nil }
        return StoredFile(id: id, name: name, address: scheme + id, size: size)
    }

    /// Hľadanie vráti len názov a veľkosť. Server však pozná aj skutočný jazyk zvuku, dĺžku a rozlíšenie; pýta sa na ne,
    /// len keď ich názov neprezradí, a dlho sa na ne nečaká.
    static func detailed(_ files: [StoredFile], for title: TitleMatcher) async -> [StoredFile] {
        let asked = files.filter { f in
            LangDetector.classify([f.name], addonName: "") == .unknown || VideoQuality.detect([f.name]) == VideoQuality.unknown
                || title.judge(f.name, size: f.size) == .unsure
        }.prefix(24).map(\.id)
        guard !asked.isEmpty else { return files }
        _ = await withDeadline(seconds: 4) {
            await withTaskGroup(of: Void.self) { group in
                for lane in 0..<6 {
                    group.addTask {
                        for i in stride(from: lane, to: asked.count, by: 6) where !Task.isCancelled { await WebshareDetails.shared.load(asked[i]) }
                    }
                }
            }
        }
        let known = await WebshareDetails.shared.known
        return files.map { f in
            guard let d = known[f.id] else { return f }
            var f = f
            f.duration = d.duration
            f.quality = d.quality
            f.lang = d.lang
            return f
        }.filter { FileSearch.accepts($0, title) }
    }

    // MARK: Spojenie

    struct Refusal: Error {
        let code: String
        let isBusy: Bool

        func problem(_ otherwise: String) -> SourceProblem { .unavailable(isBusy ? "má priveľa otázok, skúste to o chvíľu" : otherwise) }
    }

    /// Odmietnutie hlási server v odpovedi, nie stavom HTTP. V tele býva odtlačok hesla alebo relácia, preto sa nikde nevypisuje.
    fileprivate static func ask(_ function: String, _ params: [(String, String)]) async throws -> WebshareAnswer {
        var request = URLRequest(url: URL(string: "https://webshare.cz/api/\(function)/")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.setValue("text/xml; charset=UTF-8", forHTTPHeaderField: "Accept")
        request.httpBody = Data(ServiceConnection.form(params).utf8)
        for attempt in 0... {
            let answer: WebshareAnswer
            do {
                let (data, resp) = try await ServiceConnection.session.data(for: request)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                guard (200..<300).contains(code) else { throw SourceProblem.unavailable("server vrátil chybu \(code)") }
                answer = WebshareAnswer(text: String(decoding: data, as: UTF8.self))
            } catch {
                throw ServiceConnection.problem(error)
            }
            guard let status = answer.value("status") else { throw SourceProblem.unavailable("odpovedi appka nerozumie") }
            if status == "OK" { return answer }
            let isBusy = (answer.value("error") ?? answer.value("message") ?? "").lowercased().contains("too many requests")
            guard isBusy, attempt == 0 else { throw Refusal(code: answer.value("code") ?? "", isBusy: isBusy) }
            do { try await Task.sleep(nanoseconds: 1_500_000_000) } catch { throw SourceProblem.unavailable("hľadanie sa prerušilo") }
        }
        throw SourceProblem.unavailable("neodpovedá")
    }
}

/// Údaje zo samotných videí. Nemenia sa, preto stačí spýtať sa raz.
private actor WebshareDetails {
    static let shared = WebshareDetails()

    struct Details {
        var duration: Double?
        var quality: Int?
        var lang: StreamLang?
    }

    private(set) var known: [String: Details] = [:]

    func load(_ id: String) async {
        guard known[id] == nil, let a = try? await Webshare.ask("file_info", [("ident", id)]) else { return }
        if known.count > 2000 { known = [:] }
        known[id] = Details(duration: a.value("length").flatMap(Double.init).flatMap { $0 > 0 ? $0 : nil },
                            quality: a.value("width").flatMap { w in a.value("height").flatMap { FastShareFile.quality("\(w)x\($0)") } },
                            lang: StreamLang(tracks: a.parts("audio").flatMap { $0.parts("stream") }.map { $0.value("language") ?? "" }))
    }
}

extension StreamLang {
    /// - Parameter tracks: jazyky zvukových stôp podľa ISO 639-2, prázdny = stopa ho neuvádza.
    init?(tracks: [String]) {
        let codes = tracks.map { $0.uppercased() }
        if codes.contains(where: ["SLO", "SLK"].contains) {
            self = .sk
        } else if codes.contains(where: ["CZE", "CES"].contains) {
            self = .cz
        } else if codes.isEmpty || codes.contains(where: ["", "UND", "MUL", "MIS", "ZXX"].contains) {
            // Neoznačená stopa môže byť česká.
            return nil
        } else {
            self = codes.contains("ENG") ? .en : .other
        }
    }
}

/// Jednoduché XML. Číta sa po značkách, aby jeden poškodený znak v názve nezahodil celý zoznam.
struct WebshareAnswer {
    let text: String

    /// Obsah prvej značky s týmto názvom.
    func value(_ tag: String) -> String? {
        guard let start = text.range(of: "<\(tag)>"), let end = text.range(of: "</\(tag)>", range: start.upperBound..<text.endIndex) else { return nil }
        return FastShareFile.unescape(String(text[start.upperBound..<end.lowerBound])).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func parts(_ tag: String) -> [WebshareAnswer] {
        text.components(separatedBy: "<\(tag)>").dropFirst().map { WebshareAnswer(text: $0.components(separatedBy: "</\(tag)>")[0]) }
    }
}
