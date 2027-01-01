import Foundation

// MARK: - Modely (TMDB API v3)

struct TMDBItem: Decodable, Identifiable, Hashable {
    let id: Int
    let title: String?
    let name: String?
    let originalTitle: String?
    let originalName: String?
    let posterPath: String?
    let backdropPath: String?
    // Pre SimilarMovieEngine (v zozname `discover` sú tiež, no nepoužívajú sa).
    let genreIds: [Int]?
    let releaseDate: String?
    let voteAverage: Double?
    let voteCount: Int?
    // Vyhľadávanie (`search/multi`) a popisy.
    var mediaType: String?
    let firstAirDate: String?
    let overview: String?
    let originalLanguage: String?

    enum CodingKeys: String, CodingKey {
        case id, title, name, overview
        case mediaType = "media_type"
        case firstAirDate = "first_air_date"
        case originalTitle = "original_title"
        case originalName = "original_name"
        case originalLanguage = "original_language"
        case posterPath = "poster_path"
        case backdropPath = "backdrop_path"
        case genreIds = "genre_ids"
        case releaseDate = "release_date"
        case voteAverage = "vote_average"
        case voteCount = "vote_count"
    }

    var year: Int? { (releaseDate ?? firstAirDate).flatMap { $0.count >= 4 ? Int($0.prefix(4)) : nil } }

    var displayName: String {
        [title, name, originalTitle, originalName]
            .compactMap { $0 }
            .first(where: { !$0.isEmpty }) ?? "?"
    }

    var posterURL: String? { posterPath.map { "https://image.tmdb.org/t/p/w342\($0)" } }

    /// Mimo spoločného hľadania TMDB druh titulu neuvádza.
    func typed(_ type: String) -> TMDBItem {
        var t = self
        t.mediaType = type
        return t
    }
}

struct TMDBPage: Decodable {
    let page: Int
    let results: [Lossy<TMDBItem>]
    let totalPages: Int

    enum CodingKeys: String, CodingKey {
        case page, results
        case totalPages = "total_pages"
    }
}

struct TMDBGenre: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String
}

struct TMDBProvider: Decodable, Identifiable, Hashable {
    let providerId: Int
    let providerName: String
    let displayPriority: Int?
    var id: Int { providerId }

    enum CodingKeys: String, CodingKey {
        case providerId = "provider_id"
        case providerName = "provider_name"
        case displayPriority = "display_priority"
    }
}

struct StreamingPlatform: Identifiable, Hashable {
    let id: Int
    let name: String
    /// Typy ponuky v TMDB (`|` = alebo). Rakuten je skôr voľne dostupný/s reklamou než predplatné.
    var monetization = "flatrate"
}

struct TMDBProviderList: Decodable {
    let results: [TMDBProvider]
}

struct TMDBExternalIDs: Decodable {
    let imdbId: String?

    enum CodingKeys: String, CodingKey {
        case imdbId = "imdb_id"
    }
}

enum TMDBError: LocalizedError {
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .http(401): return "TMDB odmietol kľúč (401). Skontroluj ho v Nastaveniach."
        case .http(let c): return "TMDB vrátil chybu \(c)."
        }
    }
}

// MARK: - Klient

enum TMDBClient {
    /// Dlhý reťazec (JWT) je „API Read Access Token" (Bearer), krátky je klasický API kľúč v30.
    static func get<T: Decodable>(_ type: T.Type, path: String, query: [String: String] = [:],
                                  credential: String) async throws -> T {
        guard var comps = URLComponents(string: "https://api.themoviedb.org/3/\(path)") else {
            throw URLError(.badURL)
        }
        var items = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        let bearer = credential.count > 60
        if !bearer { items.append(URLQueryItem(name: "api_key", value: credential)) }
        comps.queryItems = items
        guard let url = comps.url else { throw URLError(.badURL) }

        var req = URLRequest(url: url)
        if bearer { req.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization") }
        let (data, resp) = try await AddonClient.session.data(for: req)
        if let h = resp as? HTTPURLResponse, !(200..<300).contains(h.statusCode) {
            throw TMDBError.http(h.statusCode)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - Uloženie kľúča (lokálne + iCloud)

@MainActor
final class TMDBStore: ObservableObject {
    @Published private(set) var credential: String
    let region: String

    private nonisolated static let key = "tmdbCredential.v1"
    private var key: String { Self.key }
    /// Uložený kľúč pre hľadanie zdrojov, ktoré beží mimo hlavného vlákna.
    nonisolated static var savedCredential: String { UserDefaults.standard.string(forKey: key) ?? "" }
    private let kvs = NSUbiquitousKeyValueStore.default
    private var observer: NSObjectProtocol?

    var hasCredential: Bool { !credential.isEmpty }

    init() {
        credential = Self.savedCredential
        region = Locale.current.region?.identifier ?? "SK"

        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.pullFromCloud(clearIfMissing: true) }
        }
        kvs.synchronize()
        pullFromCloud(clearIfMissing: false)
    }

    func set(_ value: String) {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        credential = v
        UserDefaults.standard.set(v, forKey: key)
        if v.isEmpty { kvs.removeObject(forKey: key) } else { kvs.set(v, forKey: key) }
        kvs.synchronize()
    }

    private func pullFromCloud(clearIfMissing: Bool) {
        if let remote = kvs.string(forKey: key), !remote.isEmpty {
            if remote != credential {
                credential = remote
                UserDefaults.standard.set(remote, forKey: key)
            }
        } else if clearIfMissing && !credential.isEmpty {
            credential = ""
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

// MARK: - Model obrazovky Objavovať

@MainActor
final class DiscoverModel: ObservableObject {
    enum Sort: String, CaseIterable, Identifiable {
        case popular, rating, newest
        var id: String { rawValue }
        var label: String {
            switch self {
            case .popular: return "Populárne"
            case .rating: return "Najlepšie hodnotené"
            case .newest: return "Najnovšie"
            }
        }
        /// Na úzku obrazovku telefónu.
        var shortLabel: String { self == .rating ? "Najlepšie" : label }

        func order(isMovie: Bool) -> String {
            switch self {
            case .popular: return "popularity.desc"
            case .rating: return "vote_average.desc"
            case .newest: return isMovie ? "primary_release_date.desc" : "first_air_date.desc"
            }
        }
    }

    /// Pevný zoznam platforiem (TMDB watch provider ID), nech tam nie je balast z regiónu.
    static let platforms: [StreamingPlatform] = [
        StreamingPlatform(id: 8, name: "Netflix"),
        StreamingPlatform(id: 337, name: "Disney+"),
        StreamingPlatform(id: 1899, name: "Max"),
        StreamingPlatform(id: 119, name: "Prime Video"),
        StreamingPlatform(id: 350, name: "Apple TV+"),
        StreamingPlatform(id: 1773, name: "SkyShowtime"),
    ]

    @Published private(set) var results: [TMDBItem] = []
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private(set) var isMovie = true
    @Published private(set) var provider: Int?
    /// Vždy najviac jeden: nový výber nahradí predchádzajúci.
    @Published private(set) var genre: Int?
    @Published private(set) var sort: Sort
    /// Zoznam na jednu tému alebo slovenské a české filmy; nil = objavovanie na Domove.
    let topic: FilmTopic?
    /// Zoznam všetkých filmov alebo seriálov, bez zvolenej platformy a žánru.
    @Published private(set) var browsing = false

    /// Len filmy, ktoré sa skončia do tohto času.
    @Published private(set) var until: Date?

    /// Je zvolená platforma, žáner alebo čas, takže namiesto Domova je na obrazovke zoznam.
    var isList: Bool { provider != nil || genre != nil || until != nil || browsing }

    /// Ktoré filmy z TMDB na Domov nepatria, lebo ich už niekto videl; nil = ukazujú sa všetky.
    private var isHidden: ((TMDBItem) -> Bool)?
    /// Všetko načítané, aj skryté.
    private var allResults: [TMDBItem] = []
    private var allPopular: [TMDBItem] = []

    /// Poradie podľa pôvodného jazyka: najprv SK, potom CZ, potom EN (iné jazyky sa neponúkajú).
    @Published private(set) var languageOrder = false
    private var languages: [String] { topic.flatMap { $0.languages.isEmpty ? nil : $0.languages } ?? ["sk", "cs", "en"] }
    private var langIndex = 0

    /// Populárne filmy na Domove iPhonu. Výber platformy ani žánru ich nemení.
    @Published private(set) var popular: [TMDBItem] = []
    @Published private(set) var popularFailed = false
    /// Všetky populárne filmy, ktoré sa na Domove ukazujú, sú už načítané.
    var popularEnded: Bool { popularPage >= Self.popularPages }
    private var popularPage = 0
    private var popularLoading = false
    static let popularPages = 5

    var credential = ""
    var region = "SK"
    /// Telka má objavovanie na Domove stále, iPhone až po výbere platformy alebo žánru.
    var fillsHome = true

    private var page = 0
    private var totalPages = 1
    private var generation = 0
    /// Už sa o zoznam požiadalo; dovtedy prázdny zoznam nič neznamená.
    var isLoaded: Bool { generation > 0 }
    private var loadingGen: Int?
    private var loadedAt = Date.distantPast

    private var kind: String { isMovie ? "movie" : "tv" }

    init(topic: FilmTopic? = nil) {
        self.topic = topic
        sort = topic.flatMap { UserDefaults.standard.string(forKey: Self.sortKey($0)) }.flatMap(Sort.init) ?? .popular
    }

    /// Zoradenie slovenských a českých filmov si zariadenie pamätá, majú ho aj na Domove.
    private static func sortKey(_ t: FilmTopic) -> String { "topic.sort." + t.id }

    // MARK: Zmeny filtrov

    func setType(_ movie: Bool) async {
        guard movie != isMovie else { return }
        isMovie = movie
        if !movie { until = nil }
        if let g = genre {
            genre = Genres.counterpart(of: g, isMovie: movie)
            // Napríklad horory medzi seriálmi nie sú. Ukážu sa všetky, nie Domov.
            if genre == nil && provider == nil { browsing = true }
        }
        await reload()
    }

    /// - Parameters:
    ///   - id: nil = všetky platformy
    ///   - keepsList: zoznam všetkých filmov alebo seriálov ostane aj po zrušení platformy (iPhone)
    func setProvider(_ id: Int?, keepsList: Bool = false) async {
        let leaves = browsing && !keepsList
        // Po výpadku internetu tá istá platforma skúsi načítanie znova.
        guard id != provider || leaves || (results.isEmpty && !loading) else { return }
        provider = id
        if leaves { browsing = false }
        await reload()
    }

    /// - Parameter id: nil = všetky žánre
    func setGenre(_ id: Int?) async {
        guard id != genre || browsing || (results.isEmpty && !loading) else { return }
        genre = id
        browsing = false
        await reload()
    }

    /// Žáner aj typ naraz (iPhone). Bez žánru sú to všetky filmy alebo seriály.
    func pick(genre id: Int?, movies: Bool) async {
        isMovie = movies
        if !movies { until = nil }
        genre = id
        browsing = id == nil
        await reload()
    }

    /// „Stihnem do 22:30“. Seriály sa tak hľadať nedajú, preto sú to vždy filmy.
    /// - Parameter keepsList: po zrušení času ostanú všetky filmy, nie Domov (iPhone)
    func setUntil(_ date: Date?, keepsList: Bool = false) async {
        guard date != until || (results.isEmpty && !loading) else { return }
        if date != nil { isMovie = true } else if keepsList && genre == nil && provider == nil { browsing = true }
        until = date
        await reload()
    }

    /// Čas beží: čo sa ešte pred hodinou stihlo, teraz už nemusí.
    func refreshUntil(now: Date = Date()) async {
        guard let until else { return }
        if TimeLimit.isOver(until, now: now) { await setUntil(nil) } else if now.timeIntervalSince(loadedAt) > 15 * 60 { await reload() }
    }

    // MARK: Pozreté

    func setHidden(_ isHidden: ((TMDBItem) -> Bool)?) {
        self.isHidden = isHidden
        show()
        // Zo zoznamu mohlo ostať len pár filmov a ďalšie by sa načítali až pri posúvaní.
        if !allResults.isEmpty, results.count < 12 {
            let gen = generation
            Task { await fetchNext(gen) }
        }
    }

    private func show() {
        let r = shown(allResults, areMovies: isMovie), p = shown(allPopular, areMovies: true)
        if r != results { results = r }
        if p != popular { popular = p }
    }

    private func shown(_ items: [TMDBItem], areMovies: Bool) -> [TMDBItem] {
        guard areMovies, let isHidden else { return items }
        return items.filter { !isHidden($0) }
    }

    /// Späť na Domov.
    func close() async {
        provider = nil
        genre = nil
        until = nil
        browsing = false
        await reload()
    }

    func setLanguageOrder(_ on: Bool) async {
        languageOrder = on
        await reload()
    }

    func setSort(_ s: Sort) async {
        guard s != sort || (results.isEmpty && !loading) else { return }
        sort = s
        if let topic, !topic.languages.isEmpty { UserDefaults.standard.set(s.rawValue, forKey: Self.sortKey(topic)) }
        await reload()
    }

    // MARK: Načítanie

    /// Ďalšia strana populárnych filmov.
    func loadPopular() async {
        guard !credential.isEmpty, !popularLoading, popularPage < Self.popularPages else { return }
        popularLoading = true
        defer { popularLoading = false }
        let before = popular.count
        // Keď sú na strane skoro všetky už pozreté, berie sa aj ďalšia.
        repeat {
            let query = ["language": "sk-SK", "include_adult": "false", "sort_by": Sort.popular.order(isMovie: true), "page": String(popularPage + 1)]
            guard let r = try? await TMDBClient.get(TMDBPage.self, path: "discover/movie", query: query, credential: credential) else {
                popularFailed = !Task.isCancelled && popular.isEmpty
                return
            }
            popularFailed = false
            popularPage += 1
            var seen = Set(allPopular.map(\.id))
            allPopular += r.results.compactMap(\.value).filter { $0.posterPath != nil && seen.insert($0.id).inserted }
            show()
        } while popular.count < before + 5 && popularPage < Self.popularPages
    }

    /// Po chybe: prvá strana, prípadne len tá, ktorá chýba.
    func retry() async {
        guard !results.isEmpty else { return await reload() }
        error = nil
        await fetchNext(generation)
    }

    func reload() async {
        guard !credential.isEmpty else { return }
        generation += 1
        let gen = generation
        page = 0
        totalPages = 1
        langIndex = 0
        allResults = []
        results = []
        error = nil
        loadedAt = Date()
        guard fillsHome || isList else {
            // Nový výber sa začína filmami.
            isMovie = true
            return
        }
        await fetchNext(gen)
    }

    func loadMoreIfNeeded(current item: TMDBItem) {
        guard results.suffix(6).contains(where: { $0.id == item.id }) else { return }
        let gen = generation
        Task { await fetchNext(gen) }
    }

    private var hasMore: Bool {
        if page < totalPages { return true }
        return languageOrder && langIndex + 1 < languages.count
    }

    private func fetchNext(_ gen: Int) async {
        if loading && loadingGen == gen { return }
        guard hasMore else { return }
        loading = true
        loadingGen = gen
        defer {
            if loadingGen == gen {
                loading = false
                loadingGen = nil
            }
        }

        // Ak je jazyk (napr. SK) prázdny alebo malý, pokračujeme rovno ďalším, nech sa zoznam nezasekne.
        var added = 0
        while added < 12 && hasMore {
            if page >= totalPages {
                langIndex += 1
                page = 0
                totalPages = 1
            }
            guard let n = await fetchPage(gen) else { return }
            added += n
        }
    }

    /// Vráti počet pridaných titulov, alebo nil pri chybe či zastaranom načítaní.
    private func fetchPage(_ gen: Int) async -> Int? {
        var q: [String: String] = [
            "language": "sk-SK",
            "include_adult": "false",
            "page": String(page + 1),
            "sort_by": sort.order(isMovie: isMovie),
        ]
        switch sort {
        case .popular:
            break
        case .rating:
            q["vote_count.gte"] = "300"
        case .newest:
            q[isMovie ? "primary_release_date.lte" : "first_air_date.lte"] = Episodes.today
            q["vote_count.gte"] = "10"
        }
        if let topic { q.merge(topic.query(sort)) { _, own in own } }
        if languageOrder { q["with_original_language"] = languages[langIndex] }
        if let until {
            q["with_runtime.gte"] = String(TimeLimit.shortest)
            q["with_runtime.lte"] = String(max(TimeLimit.shortest, TimeLimit.minutes(until)))
        }
        if let genre { q["with_genres"] = String(genre) }
        if let p = provider {
            q["with_watch_providers"] = String(p)
            q["watch_region"] = region
            q["with_watch_monetization_types"] = Self.platforms.first { $0.id == p }?.monetization ?? "flatrate"
        }

        do {
            let r = try await TMDBClient.get(TMDBPage.self, path: "discover/\(kind)", query: q, credential: credential)
            guard gen == generation else { return nil }
            page = r.page
            totalPages = min(r.totalPages, 500)
            if error != nil { error = nil }
            var seen = Set(allResults.map(\.id))
            let before = results.count
            allResults += r.results.compactMap(\.value).filter { $0.posterPath != nil && seen.insert($0.id).inserted }
            show()
            return results.count - before
        } catch {
            // Odchod z obrazovky nie je chyba.
            if gen == generation, !Task.isCancelled {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            return nil
        }
    }
}
