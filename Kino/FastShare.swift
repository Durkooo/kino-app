import Foundation

/// FastShare. Hľadá sa bez prihlásenia, na prehratie treba účet s neobmedzeným sťahovaním alebo kreditom.
/// Heslo je v adrese prihlásenia a relácia v cookie, preto sa nikde nevypisujú ani neukladajú do histórie.
enum FastShare: FileService {
    static let addon = InstalledAddon(manifestURL: URL(string: "https://fastshare.cz")!,
                                      manifest: AddonManifest(id: "kino.fastshare", name: "FastShare",
                                                              resources: [ResourceDecl(name: "stream")], types: ["movie", "series"]))
    static let unpaid = SourceProblem.noCredit
    static let advice = "Skontrolujte na fastshare.cz, či má účet neobmedzené sťahovanie alebo dosť kreditu."

    static func login(_ a: SourceAccount) async throws -> SourceLogin {
        let data = try await ask("login", [("login", a.login), ("password", a.password)])
        guard let user = try? JSONDecoder().decode(FastShareLogin.self, from: data).user, let session = user.hash,
              !session.isEmpty, session.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_.~%+/=".contains($0)) })
        else { throw SourceProblem.unavailable("odpovedi na prihlásenie appka nerozumie") }
        return SourceLogin(session: session, credit: SourceCredit(unlimited: user.unlimited, bytes: user.megabytes * 1_048_576))
    }

    // MARK: Prehrávanie

    static func ticket(for address: String, login: SourceLogin) async throws -> PlayTicket {
        guard let url = URL(string: address) else { throw SourceProblem.file("chybná adresa súboru") }
        return PlayTicket(url: url, headers: [cookieHeader: "\(cookieName)=\(login.session)"])
    }

    /// Prihlásenie platí aj po presmerovaní na server so súborom.
    static func downloads(_ login: SourceLogin) -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        for site in sites {
            let cookie = HTTPCookie(properties: [.name: cookieName, .value: login.session, .domain: "." + site, .path: "/", .secure: "TRUE"])
            if let cookie { config.httpCookieStorage?.setCookie(cookie) }
        }
        return config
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

    // MARK: Spojenie

    static func search(_ query: String) async throws -> [StoredFile] {
        let data = try await ask("search", [("pagination", "200"), ("term", query), ("adult", "false")])
        guard let a = try? JSONDecoder().decode(FastShareAnswer.self, from: data) else { throw SourceProblem.unavailable("odpovedi appka nerozumie") }
        return a.files
    }

    /// Prihlásiť sa dá len takto, heslo v tele požiadavky FastShare neprijíma.
    private static func ask(_ process: String, _ params: [(String, String)]) async throws -> Data {
        guard let url = URL(string: "https://fastshare.cz/api/api_kodi.php?" + ServiceConnection.form([("process", process)] + params)) else {
            throw SourceProblem.unavailable("chybná adresa")
        }
        do {
            let (data, resp) = try await ServiceConnection.session.data(from: url)
            switch (resp as? HTTPURLResponse)?.statusCode ?? 0 {
            // V názvoch bývajú poškodené znaky, na ktorých by sa čítanie celej odpovede zastavilo.
            case 200..<300: return Data(String(decoding: data, as: UTF8.self).utf8)
            case 400, 401: throw process == "login" ? SourceProblem.badLogin : .unavailable("odmietol hľadanie")
            case let code: throw SourceProblem.unavailable("server vrátil chybu \(code)")
            }
        } catch {
            throw ServiceConnection.problem(error)
        }
    }
}

// MARK: - Odpovede servera

/// Jeden výsledok hľadania.
struct FastShareFile: Decodable {
    let file: StoredFile

    private enum Keys: String, CodingKey {
        case id, filename, data, resolution, duration
        case url = "download_url"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let url = try c.decode(String.self, forKey: .url)
        guard let u = URL(string: url), u.scheme == "https", FastShare.site(of: u.host) != nil else {
            throw DecodingError.dataCorruptedError(forKey: .url, in: c, debugDescription: "")
        }
        file = StoredFile(id: try c.decode(String.self, forKey: .id), name: Self.unescape(try c.decode(String.self, forKey: .filename)), address: url,
                          size: (try? c.decode(FastShareAmount.self, forKey: .data))?.value.flatMap { $0 > 0 ? $0 : nil },
                          // Okrúhle hodiny server dopĺňa, keď dĺžku nezistil.
                          duration: (try? c.decode(FastShareAmount.self, forKey: .duration))?.value
                              .flatMap { $0 > 0 && $0.truncatingRemainder(dividingBy: 3600) != 0 ? $0 : nil },
                          quality: (try? c.decode(String.self, forKey: .resolution)).flatMap(Self.quality))
    }

    /// „1080p“, „1920x800“; „N/AxN/A“, „7671 px“ a „coded_600xcoded_900“ nič neznamenajú.
    static func quality(_ resolution: String) -> Int? {
        guard resolution.range(of: #"^\d{3,4}(p|x\d{3,4})$"#, options: .regularExpression) != nil else { return nil }
        let q = VideoQuality.detect([resolution])
        return q == VideoQuality.unknown ? nil : q
    }

    static func unescape(_ s: String) -> String {
        guard s.contains("&") else { return s }
        return [("&#39;", "'"), ("&#039;", "'"), ("&apos;", "'"), ("&quot;", "\""), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&amp;", "&")]
            .reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
}

struct FastShareAnswer: Decodable {
    let files: [StoredFile]

    private enum Keys: String, CodingKey { case search, file }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self).nestedContainer(keyedBy: Keys.self, forKey: .search)
        if let list = try? c.decode([Lossy<FastShareFile>].self, forKey: .file) {
            files = list.compactMap(\.value?.file)
        } else {
            // Jediný výsledok môže prísť aj bez zoznamu.
            files = [try? c.decode(FastShareFile.self, forKey: .file).file].compactMap { $0 }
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
