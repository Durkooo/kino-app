import Foundation

// MARK: - Herci a tvorcovia (TMDB)

/// Človek v detaile filmu alebo seriálu.
struct Person: Identifiable, Hashable {
    let id: Int
    let name: String
    /// Postava, „Réžia“ alebo „Tvorca seriálu“.
    let role: String?
    let photo: String?

    var photoURL: String? { photo.map { "https://image.tmdb.org/t/p/w185\($0)" } }
}

struct TMDBCastMember: Decodable {
    struct Role: Decodable { let character: String? }

    let id: Int
    let name: String?
    let character: String?
    /// Seriály (`aggregate_credits`) majú postavy v zozname rolí.
    let roles: [Role]?
    let profilePath: String?

    enum CodingKeys: String, CodingKey {
        case id, name, character, roles
        case profilePath = "profile_path"
    }
}

/// Výsledok hľadania: titul alebo človek (`media_type`).
enum TMDBSearchHit: Decodable {
    case title(TMDBItem)
    case person(Person)

    private struct Human: Decodable {
        let id: Int
        let name: String?
        let profilePath: String?
        let knownFor: [Lossy<TMDBItem>]?

        enum CodingKeys: String, CodingKey {
            case id, name
            case profilePath = "profile_path"
            case knownFor = "known_for"
        }
    }

    private enum CodingKeys: String, CodingKey { case mediaType = "media_type" }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard try c.decode(String.self, forKey: .mediaType) == "person" else {
            self = .title(try TMDBItem(from: decoder))
            return
        }
        let h = try Human(from: decoder)
        // Podľa známych filmov sa ľahšie spozná ten pravý.
        let films = (h.knownFor ?? []).compactMap(\.value).map(\.displayName).filter { $0 != "?" }.prefix(2)
        self = .person(Person(id: h.id, name: h.name ?? "", role: films.isEmpty ? nil : films.joined(separator: ", "), photo: h.profilePath))
    }
}

struct TMDBSearchPage: Decodable {
    let results: [Lossy<TMDBSearchHit>]
}

struct TMDBFound {
    var titles: [TMDBItem] = []
    var people: [Person] = []
    /// Hľadá sa skôr človek než film, preto patria mená navrch.
    var peopleFirst = false

    init(hits: [TMDBSearchHit] = [], query: String = "") {
        func words(_ s: String) -> [String] {
            s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        }
        let wanted = words(query)
        for (i, h) in hits.enumerated() {
            switch h {
            case .title(let t):
                if t.mediaType == "movie" || t.mediaType == "tv", t.posterPath != nil { titles.append(t) }
            case .person(let p):
                let name = words(p.name)
                let matches = wanted.allSatisfy { w in name.contains { $0.hasPrefix(w) } }
                // Menovci bez fotky a ľudia, ktorí hľadané slovo v mene nemajú, by len zavadzali.
                guard !name.isEmpty, i == 0 || matches && p.photo != nil, people.count < 10 else { continue }
                // „Tom Hanks“ je zjavne meno; pri jednom slove rozhodne, čo dalo TMDB na prvé miesto.
                if i == 0 || wanted.count >= 2 { peopleFirst = true }
                people.append(p)
            }
        }
    }
}

struct TMDBSeriesPeople: Decodable {
    let createdBy: [Lossy<TMDBCrewMember>]?
    let aggregateCredits: TMDBCredits?

    enum CodingKeys: String, CodingKey {
        case createdBy = "created_by"
        case aggregateCredits = "aggregate_credits"
    }
}

/// Titul z filmografie; popri údajoch filmu nesie aj rolu.
struct TMDBPersonCredit: Decodable {
    let item: TMDBItem
    let character: String?
    let job: String?
    let episodeCount: Int?

    enum CodingKeys: String, CodingKey {
        case character, job
        case episodeCount = "episode_count"
    }

    init(from decoder: Decoder) throws {
        item = try TMDBItem(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        character = try? c.decodeIfPresent(String.self, forKey: .character)
        job = try? c.decodeIfPresent(String.self, forKey: .job)
        episodeCount = try? c.decodeIfPresent(Int.self, forKey: .episodeCount)
    }
}

struct TMDBPersonCredits: Decodable {
    let cast: [Lossy<TMDBPersonCredit>]?
    let crew: [Lossy<TMDBPersonCredit>]?
}

struct PersonTitle: Identifiable, Hashable {
    let item: TMDBItem
    let isMovie: Bool
    let role: String?

    var id: String { "\(isMovie ? "movie" : "tv")-\(item.id)" }
    var caption: String? {
        let parts = [item.year.map(String.init), role].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

enum People {
    static let maxCast = 15

    /// Najprv réžia alebo tvorcovia, potom herci v poradí z titulkov. Každý človek len raz.
    static func merge(makers: [TMDBCrewMember], label: String, cast: [TMDBCastMember]) -> [Person] {
        var seen = Set<Int>()
        var out: [Person] = []
        for m in makers.prefix(3) {
            guard let name = m.name, !name.isEmpty, seen.insert(m.id).inserted else { continue }
            out.append(Person(id: m.id, name: name, role: label, photo: m.profilePath))
        }
        for c in cast.prefix(maxCast) {
            guard let name = c.name, !name.isEmpty, seen.insert(c.id).inserted else { continue }
            let role = [c.character, c.roles?.first?.character].compactMap { $0 }.first { !$0.isEmpty }
            out.append(Person(id: c.id, name: name, role: role, photo: c.profilePath))
        }
        return out
    }

    /// Filmografia od najznámejších. Vynechá relácie, kde človek vystupuje sám za seba, a krátke hosťovanie v seriáloch.
    static func titles(cast: [TMDBPersonCredit], crew: [TMDBPersonCredit]) -> [PersonTitle] {
        let talkNewsReality: Set<Int> = [10767, 10763, 10764]
        var seen = Set<String>()
        var out: [PersonTitle] = []

        func add(_ c: TMDBPersonCredit, role: String?) {
            let isMovie = c.item.mediaType != "tv"
            guard c.item.posterPath != nil,
                  talkNewsReality.isDisjoint(with: c.item.genreIds ?? []) else { return }
            let t = PersonTitle(item: c.item, isMovie: isMovie, role: role)
            if seen.insert(t.id).inserted { out.append(t) }
        }

        for c in crew where c.job == "Director" { add(c, role: "réžia") }
        for c in cast {
            let role = c.character.flatMap { $0.isEmpty ? nil : $0 }
            let words = Set((role ?? "").lowercased().components(separatedBy: CharacterSet.letters.inverted))
            if !words.isDisjoint(with: ["self", "himself", "herself"]) { continue }
            if c.item.mediaType == "tv", let n = c.episodeCount, n < 3 { continue }
            add(c, role: role)
        }
        return out.sorted {
            let a = $0.item.voteCount ?? 0, b = $1.item.voteCount ?? 0
            return a != b ? a > b : ($0.item.year ?? 0) > ($1.item.year ?? 0)
        }
    }
}

extension TMDBClient {
    static func people(imdbID: String, credential: String) async -> [Person] {
        guard imdbID.hasPrefix("tt"), !credential.isEmpty,
              let found = try? await get(TMDBFindResult.self, path: "find/\(imdbID)",
                                         query: ["external_source": "imdb_id"], credential: credential) else { return [] }
        if let movie = found.movieResults.compactMap(\.value).first {
            guard let c = try? await get(TMDBCredits.self, path: "movie/\(movie.id)/credits", credential: credential) else { return [] }
            return People.merge(makers: (c.crew ?? []).compactMap(\.value).filter { $0.job == "Director" }, label: "Réžia",
                                cast: (c.cast ?? []).compactMap(\.value))
        }
        if let show = (found.tvResults ?? []).compactMap(\.value).first {
            guard let s = try? await get(TMDBSeriesPeople.self, path: "tv/\(show.id)",
                                         query: ["append_to_response": "aggregate_credits"], credential: credential) else { return [] }
            return People.merge(makers: (s.createdBy ?? []).compactMap(\.value), label: "Tvorca seriálu",
                                cast: (s.aggregateCredits?.cast ?? []).compactMap(\.value))
        }
        return []
    }

    static func titles(personID: Int, credential: String) async throws -> [PersonTitle] {
        let r = try await get(TMDBPersonCredits.self, path: "person/\(personID)/combined_credits",
                              query: ["language": "sk-SK"], credential: credential)
        return People.titles(cast: (r.cast ?? []).compactMap(\.value), crew: (r.crew ?? []).compactMap(\.value))
    }
}
