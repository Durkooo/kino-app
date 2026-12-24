import Foundation

/// Slovenský (inak český) názov a popis titulu a všetky názvy, pod ktorými ho môže mať addon.
struct LocalTitle: Hashable {
    /// nil = TMDB vlastný slovenský ani český názov nemá, platí ten z addonu.
    var name: String?
    var overview: String?
    /// Český, slovenský, pôvodný a anglický názov, na hľadanie v addonoch.
    var names: [String]
    var year: Int?
}

struct TMDBTranslations: Decodable {
    struct Entry: Decodable {
        /// Film má `title`, seriál `name`.
        struct Texts: Decodable { let title: String?; let name: String?; let overview: String? }
        let language: String?
        let data: Texts?

        enum CodingKeys: String, CodingKey {
            case data
            case language = "iso_639_1"
        }
    }
    let translations: [Lossy<Entry>]?
}

extension LocalTitle {
    init(item: TMDBItem, translations: [TMDBTranslations.Entry]) {
        func text(_ lang: String, _ field: (TMDBTranslations.Entry.Texts) -> String?) -> String? {
            translations.lazy.filter { $0.language == lang }.compactMap(\.data).compactMap(field)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
        }
        // Prázdny preklad názvu znamená aj „rovnaký ako pôvodný“.
        let original = item.originalTitle ?? item.originalName
        func title(_ lang: String) -> String? {
            text(lang) { $0.title ?? $0.name } ?? (item.originalLanguage == lang ? original : nil)
        }
        let sk = title("sk"), cs = title("cs")
        name = sk ?? cs
        overview = text("sk", \.overview) ?? text("cs", \.overview)
        year = item.year

        var seen = Set<String>()
        // Názvy v inom písme (japončina, azbuka) addony nepoznajú.
        names = [cs, sk, original, title("en")].compactMap { $0 }.filter {
            $0.range(of: "[A-Za-z]", options: .regularExpression) != nil && seen.insert(SourceBridge.normalize($0)).inserted
        }
    }
}

extension TMDBClient {
    /// `complete` = odpovedali obe otázky, výsledok sa oplatí zapamätať.
    static func localTitle(imdbID: String, credential: String) async -> (title: LocalTitle, complete: Bool)? {
        guard let found = try? await get(TMDBFindResult.self, path: "find/\(imdbID)",
                                         query: ["external_source": "imdb_id", "language": "sk-SK"], credential: credential) else { return nil }
        let movie = found.movieResults.compactMap(\.value).first
        guard let item = movie ?? (found.tvResults ?? []).compactMap(\.value).first else { return nil }
        let all = try? await get(TMDBTranslations.self, path: "\(movie != nil ? "movie" : "tv")/\(item.id)/translations", credential: credential)
        var t = LocalTitle(item: item, translations: (all?.translations ?? []).compactMap(\.value))
        if t.overview == nil, let o = item.overview, !o.isEmpty { t.overview = o }
        return (t, all != nil)
    }
}

/// Názvy si pamätá, kým appka beží, aby sa na ne detail a hľadanie zdrojov nepýtali dvakrát.
actor LocalTitles {
    static let shared = LocalTitles()

    private var known: [String: LocalTitle] = [:]
    private var running: [String: Task<(title: LocalTitle, complete: Bool)?, Never>] = [:]

    func title(imdbID: String, credential: String) async -> LocalTitle? {
        guard imdbID.hasPrefix("tt"), !credential.isEmpty else { return nil }
        if let t = known[imdbID] { return t }
        let job = running[imdbID] ?? Task { await TMDBClient.localTitle(imdbID: imdbID, credential: credential) }
        running[imdbID] = job
        let r = await job.value
        running[imdbID] = nil
        if let r, r.complete { known[imdbID] = r.title }
        return r?.title
    }
}
