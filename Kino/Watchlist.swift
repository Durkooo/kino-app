import Foundation
import Combine
import Observation

/// Značky na plagátoch a rýchle ukladanie na neskôr. Údaje žijú v `LibraryStore` (jedna Knižnica, iCloud synchronizácia),
/// tento manažér ich vie nájsť aj k titulom z TMDB a zo Sosáča, ktoré IMDb ID ešte nemajú.
@MainActor @Observable
final class WatchlistManager {
    private(set) var index = TitleIndex()
    /// Tituly, ktoré sa práve ukladajú.
    private(set) var busy: Set<PosterTitle> = []
    /// Titul, ktorý sa nepodarilo uložiť.
    var failed: String?
    /// Zmení sa, keď sa zistia ďalšie ID, aby sa značky prekreslili.
    private(set) var revision = 0
    @ObservationIgnored private var library: LibraryStore?
    @ObservationIgnored private var changes: [AnyCancellable] = []
    @ObservationIgnored private var indexed: (watched: Set<String>, list: [MetaItem])?
    @ObservationIgnored private var identifying = false

    func attach(library: LibraryStore) {
        guard self.library !== library else { return }
        self.library = library
        rebuild()
        // Hlásenie prichádza tesne pred zmenou, preto sa číta až po nej.
        let later: () -> Void = { [weak self] in Task { @MainActor in self?.rebuild() } }
        changes = [library.$watchlist.sink { _ in later() }, library.$progress.sink { _ in later() }]
    }

    func marks(for t: PosterTitle) -> PosterMarks {
        _ = revision
        return index.marks(for: t, imdb: Self.imdb(t))
    }

    /// Bez filmov, ktoré už boli pozreté.
    func unwatched(_ items: [MetaItem], if hides: Bool) -> [MetaItem] {
        hides ? items.filter { $0.type != "movie" || !marks(for: PosterTitle($0)).isWatched } : items
    }

    /// Uloží titul do zoznamu alebo ho z neho odstráni. Čo už platí, nechá tak.
    func set(_ t: PosterTitle, saved: Bool, credential: String, addons: AddonStore) async {
        guard let library, marks(for: t).isSaved != saved, busy.insert(t).inserted else { return }
        defer { busy.remove(t) }
        guard saved else {
            // Odstraňuje sa pod tým ID, pod ktorým v zozname naozaj je.
            if let saved = library.watchlist.first(where: { TitleIndex(progress: [:], archive: [], watchlist: [$0]).marks(for: t, imdb: Self.imdb(t)).isSaved }) {
                library.toggle(saved)
            }
            return
        }
        guard let item = await Self.item(for: t, credential: credential, addons: addons) else {
            failed = t.name
            return
        }
        if !library.contains(item) { library.toggle(item) }
    }

    /// Titulom z histórie a zo zoznamu doplní chýbajúce ID: k IMDb ID to z TMDB, aby ich značky spoznali na plagátoch,
    /// a titulom zo Sosáča IMDb ID, aby pri nich fungovalo všetko ostatné. Každému raz, výsledok sa pamätá.
    func identify(credential: String, addons: AddonStore) async {
        guard let library, !credential.isEmpty, !identifying else { return }
        identifying = true
        defer { identifying = false }

        var own: [String: MetaItem] = [:]
        for p in library.progress.values where p.moved != true { own[p.metaId] = MetaItem(id: p.metaId, type: p.type, name: p.name, poster: p.poster) }
        for m in library.watchlist { own[m.id] = m }
        for item in own.values.filter({ !$0.id.hasPrefix("tt") }).sorted(by: { $0.id < $1.id }).prefix(40) {
            let link = await addons.link(item, credential: credential)
            if Task.isCancelled { return }
            if let link { library.adopt(item.id, link: link) }
        }

        let known = TitleIDs.shared.known
        var seen = Set<String>()
        let watched = library.progress.values.filter { $0.type == "movie" && $0.isWatched }.sorted { $0.updated > $1.updated }.map(\.metaId)
        let todo = (library.watchlist.map(\.id) + watched).filter { $0.hasPrefix("tt") && !known.contains($0) && seen.insert($0).inserted }.prefix(200)
        for start in stride(from: 0, to: todo.count, by: 5) {
            await withTaskGroup(of: Void.self) { group in
                for id in todo[start..<min(start + 5, todo.count)] { group.addTask { _ = try? await TMDBClient.find(id, credential: credential) } }
            }
            if Task.isCancelled { return }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        if !todo.isEmpty { revision += 1 }
    }

    /// Titul s IMDb ID, na ktoré sa viažu detail, zdroje aj Knižnica. Zo Sosáča aj s vlastným, keď ho TMDB nepozná.
    static func item(for t: PosterTitle, credential: String, addons: AddonStore) async -> MetaItem? {
        var m = MetaItem(id: t.id ?? "", type: t.type, name: t.name, poster: t.poster)
        m.releaseInfo = t.year.map(String.init)
        if let id = t.id, !id.hasPrefix("tt") {
            var own = m
            own.name = t.raw
            guard let link = await addons.link(own, credential: credential) else { return own }
            m.id = link.imdb
            return m
        }
        if let id = imdb(t) {
            m.id = id
            return m
        }
        guard let tmdb = t.tmdbID else { return nil }
        return await TMDBClient.resolve(id: tmdb, isMovie: t.isMovie, name: t.name, poster: t.poster, year: t.year, credential: credential)
    }

    private static func imdb(_ t: PosterTitle) -> String? { t.id ?? t.tmdbID.flatMap { TitleIDs.shared.imdb($0, isMovie: t.isMovie) } }

    private func rebuild() {
        guard let library else { return }
        let watched = library.watchedIDs
        if let old = indexed, old.watched == watched, old.list == library.watchlist { return }
        indexed = (watched, library.watchlist)
        index = TitleIndex(progress: library.progress, archive: library.archive, watchlist: library.watchlist)
    }
}
