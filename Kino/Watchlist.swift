import Foundation
import Combine
import Observation

/// Rýchle ukladanie na neskôr. Údaje žijú v `LibraryStore` (jedna Knižnica, iCloud synchronizácia),
/// tento manažér pridáva `@Observable` rozhranie a podporu pre TMDB ID (karty podobných filmov).
@MainActor @Observable
final class WatchlistManager {
    private(set) var savedIMDb: Set<String> = []
    private(set) var busy: Set<Int> = []
    @ObservationIgnored private var tmdbToIMDb: [Int: String]
    @ObservationIgnored private var library: LibraryStore?
    @ObservationIgnored private var cancellable: AnyCancellable?
    private static let mapKey = "watchlist.tmdbToImdb.v1"

    init() {
        let raw = UserDefaults.standard.dictionary(forKey: Self.mapKey) as? [String: String] ?? [:]
        tmdbToIMDb = Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in Int(k).map { ($0, v) } })
    }

    func attach(library: LibraryStore) {
        guard self.library !== library else { return }
        self.library = library
        savedIMDb = Set(library.watchlist.map(\.id))
        cancellable = library.$watchlist.sink { [weak self] list in
            self?.savedIMDb = Set(list.map(\.id))
        }
    }

    func isSaved(imdb id: String) -> Bool { savedIMDb.contains(id) }

    func isSaved(tmdb id: Int) -> Bool {
        tmdbToIMDb[id].map(savedIMDb.contains) ?? false
    }

    func toggle(_ item: MetaItem) {
        library?.toggle(item)
    }

    /// Film z TMDB (podobné filmy): ak ešte nepoznáme IMDb ID, najprv sa dohľadá.
    func toggle(tmdb item: TMDBItem, credential: String) async {
        guard !busy.contains(item.id) else { return }
        busy.insert(item.id)
        defer { busy.remove(item.id) }

        if let imdb = tmdbToIMDb[item.id] {
            library?.toggle(MetaItem(id: imdb, type: "movie", name: item.displayName, poster: item.posterURL))
            return
        }
        guard let meta = await TMDBClient.resolveMovie(item, credential: credential) else { return }
        tmdbToIMDb[item.id] = meta.id
        let raw = Dictionary(uniqueKeysWithValues: tmdbToIMDb.map { (String($0.key), $0.value) })
        UserDefaults.standard.set(raw, forKey: Self.mapKey)
        library?.toggle(meta)
    }
}
