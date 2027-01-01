import Foundation

/// Od koľkých rokov film alebo seriál je, podľa údajov TMDB. Každá krajina to píše inak: „12“, „12A“, „FSK 16“, „PG-13“.
enum AgeLimit {
    /// Prednosť má Slovensko a Česko, potom krajiny, ktoré vek uvádzajú číslom. Americké označenie je najmenej presné, preto je posledné.
    static let countries = ["SK", "CZ", "DE", "AT", "HU", "NL", "FR", "GB", "US"]

    /// 0 = pre všetkých, nil = nedá sa povedať.
    static func years(_ certification: String, country: String) -> Int? {
        let text = certification.trimmingCharacters(in: .whitespaces).uppercased()
        guard !text.isEmpty else { return nil }
        if country == "US" {
            switch text {
            case "G", "TV-Y", "TV-G": return 0
            case "R", "TV-MA": return 17
            case "NC-17": return 18
            case "TV-Y7", "TV-Y7-FV": return 7
            case "PG-13": return 13
            case "TV-14": return 14
            // „PG“ znamená len to, že majú rozhodnúť rodičia.
            default: return nil
            }
        }
        if let digits = text.range(of: #"\d+"#, options: .regularExpression) {
            return Int(text[digits]).flatMap { $0 <= 18 ? $0 : nil }
        }
        return ["U", "AL", "TP", "KN", "T"].contains(text) ? 0 : nil
    }

    /// - Parameter known: označenia podľa krajín; krajina ich môže mať viac, platí prvé, ktorému sa dá rozumieť.
    static func best(_ known: [String: [String]]) -> Int? {
        for c in countries {
            if let y = (known[c] ?? []).lazy.compactMap({ years($0, country: c) }).first { return y }
        }
        return nil
    }

    /// Na obrazovke: „12+“ alebo „pre všetkých“.
    static func label(_ years: Int) -> String { years == 0 ? "pre všetkých" : "\(years)+" }
    /// Nahlas: „od 12 rokov“.
    static func spoken(_ years: Int) -> String { years == 0 ? "Pre všetkých" : "Od \(years) rokov" }
}

/// `release_dates` pri filme: krajina má označenie pre kiná, televíziu aj disky.
struct TMDBReleaseDates: Decodable {
    struct Country: Decodable {
        struct Release: Decodable { let certification: String?; let type: Int? }
        let code: String?
        let releases: [Lossy<Release>]?
        enum CodingKeys: String, CodingKey {
            case code = "iso_3166_1"
            case releases = "release_dates"
        }
    }
    let results: [Lossy<Country>]?

    /// Najprv označenie z kina (typ 3), až potom ostatné.
    var certifications: [String: [String]] {
        var out: [String: [String]] = [:]
        for c in (results ?? []).compactMap(\.value) {
            guard let code = c.code else { continue }
            let all = (c.releases ?? []).compactMap(\.value)
            out[code] = (all.filter { $0.type == 3 } + all.filter { $0.type != 3 }).compactMap(\.certification)
        }
        return out
    }
}

/// `content_ratings` pri seriáli.
struct TMDBContentRatings: Decodable {
    struct Country: Decodable {
        let code: String?
        let rating: String?
        enum CodingKeys: String, CodingKey {
            case rating
            case code = "iso_3166_1"
        }
    }
    let results: [Lossy<Country>]?

    var certifications: [String: [String]] {
        Dictionary((results ?? []).compactMap(\.value).compactMap { c in c.code.map { ($0, [c.rating].compactMap { $0 }) } }, uniquingKeysWith: +)
    }
}
