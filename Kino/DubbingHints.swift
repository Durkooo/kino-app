import Foundation
import Observation

/// „po česky“ a „po slovensky“ pod plagátmi v Návrhoch. Zisťuje sa potichu, po jednom a len pri filmoch,
/// ktoré sú práve na obrazovke: pri každom sa treba opýtať všetkých addonov.
@MainActor @Observable
final class DubbingHints {
    private struct Entry: Codable {
        var checked: Date
        /// `StreamLang` dabingu, nil = film dabing nemá.
        var lang: Int?
    }

    /// Najviac toľko filmov za jedno otvorenie Návrhov.
    static let perRun = 40

    private var known: [String: Entry] = [:]
    @ObservationIgnored private var visible: [MetaItem] = []
    /// Skúšané, odkedy appka beží. Čo sa nepodarilo zistiť, sa skúsi až nabudúce.
    @ObservationIgnored private var tried = Set<String>()
    @ObservationIgnored private var isLoaded = false
    private let file: URL?

    nonisolated static var cacheFile: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("dubbing-hints.json")
    }

    init(file: URL? = DubbingHints.cacheFile) { self.file = file }

    func caption(_ id: String?) -> String? { id.flatMap { known[$0]?.lang }.map { Dubbing.spoken($0) } }

    /// Plagát prišiel na obrazovku.
    func show(_ t: RecommendedTitle) {
        guard t.isMovie, let id = t.imdbID, id.hasPrefix("tt"), !visible.contains(where: { $0.id == id }) else { return }
        var film = MetaItem(id: id, type: "movie", name: t.title, poster: t.poster)
        film.releaseInfo = t.year.map(String.init)
        visible.append(film)
    }

    func hide(_ t: RecommendedTitle) { visible.removeAll { $0.id == t.imdbID } }

    /// Beží, kým sú Návrhy na obrazovke.
    func run(addons: [InstalledAddon], delay: Double = 1) async {
        load()
        let sources = addons.filter { $0.manifest.resources.contains { $0.name == "stream" } }
        guard !sources.isEmpty else { return }
        var asked = 0, misses = 0
        while asked < Self.perRun, misses < 3 {
            guard let film = visible.first(where: isDue) else {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                if Task.isCancelled { return }
                continue
            }
            let r = await DubbingWatch.look(for: film, in: sources)
            if Task.isCancelled { return }
            tried.insert(film.id)
            asked += 1
            misses = r.lang == nil && !r.complete ? misses + 1 : 0
            // Bez jediného zdroja sa nedá povedať nič: film je ešte len v kinách alebo addon práve nefunguje.
            guard r.lang != nil || r.complete && r.hasSources else { continue }
            known[film.id] = Entry(checked: Date(), lang: r.lang?.rawValue)
            save()
        }
    }

    /// Dabing nezmizne, ale pribudnúť môže.
    private func isDue(_ f: MetaItem) -> Bool {
        guard !tried.contains(f.id) else { return false }
        guard let k = known[f.id] else { return true }
        return Date().timeIntervalSince(k.checked) > (k.lang == nil ? 5 : 90) * 86_400
    }

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        if let file, let data = try? Data(contentsOf: file) {
            known = (try? JSONDecoder().decode([String: Entry].self, from: data)) ?? [:]
        }
    }

    private func save() {
        for (id, _) in known.sorted(by: { $0.value.checked > $1.value.checked }).dropFirst(1000) { known[id] = nil }
        if let file, let data = try? JSONEncoder().encode(known) { try? data.write(to: file, options: .atomic) }
    }
}
