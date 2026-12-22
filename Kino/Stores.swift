import Foundation

// MARK: - Addony

@MainActor
final class AddonStore: ObservableObject {
    static let defaultManifest = "https://v3-cinemeta.strem.io/manifest.json"

    @Published private(set) var addons: [InstalledAddon] = []
    private let key = "installedAddons.v1"
    private let cloudKey = "addonURLs.v1"
    private let kvs = NSUbiquitousKeyValueStore.default
    private var observer: NSObjectProtocol?

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([InstalledAddon].self, from: data) {
            addons = list
        }

        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.reconcileFromCloud() }
        }
        kvs.synchronize()

        if kvs.array(forKey: cloudKey) != nil {
            Task { await reconcileFromCloud() }
        } else if addons.isEmpty {
            // Predvolený addon sa inštaluje len lokálne, aby neprepísal zoznam z iného zariadenia.
            Task { try? await install(urlString: Self.defaultManifest, pushToCloud: false) }
        } else {
            pushToCloud()
        }
    }

    func install(urlString: String, pushToCloud push: Bool = true) async throws {
        guard let url = AddonClient.normalize(urlString) else { throw URLError(.badURL) }
        let manifest = try await AddonClient.fetchManifest(url)
        let addon = InstalledAddon(manifestURL: url, manifest: manifest)
        if let i = addons.firstIndex(where: { $0.id == addon.id }) {
            addons[i] = addon
        } else {
            addons.append(addon)
        }
        saveLocal()
        if push { pushToCloud() }
    }

    func remove(_ addon: InstalledAddon) {
        addons.removeAll { $0.id == addon.id }
        saveLocal()
        pushToCloud()
    }

    private func saveLocal() {
        if let data = try? JSONEncoder().encode(addons) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    // MARK: iCloud synchronizácia (stačí posielať len URL manifestov)

    private func pushToCloud() {
        kvs.set(addons.map { $0.manifestURL.absoluteString }, forKey: cloudKey)
        kvs.synchronize()
    }

    private func reconcileFromCloud() async {
        guard let urls = kvs.array(forKey: cloudKey) as? [String] else { return }
        let remote = urls.compactMap(AddonClient.normalize)
        let remoteSet = Set(remote.map(\.absoluteString))

        addons.removeAll { !remoteSet.contains($0.manifestURL.absoluteString) }
        for url in remote where !addons.contains(where: { $0.manifestURL == url }) {
            guard let manifest = try? await AddonClient.fetchManifest(url) else { continue }
            if !addons.contains(where: { $0.manifestURL == url }) {
                addons.append(InstalledAddon(manifestURL: url, manifest: manifest))
            }
        }
        let order = Dictionary(uniqueKeysWithValues: remote.enumerated().map { ($1.absoluteString, $0) })
        addons.sort { (order[$0.manifestURL.absoluteString] ?? .max) < (order[$1.manifestURL.absoluteString] ?? .max) }
        saveLocal()
    }

    // MARK: Načítanie dát zo všetkých addonov

    func homeRows() async -> [CatalogRow] {
        let jobs: [(Int, InstalledAddon, CatalogDecl)] = addons.flatMap { addon in
            (addon.manifest.catalogs ?? []).filter(\.isHomeCatalog).prefix(8).map { (addon, $0) }
        }.enumerated().map { ($0.offset, $0.element.0, $0.element.1) }

        return await withTaskGroup(of: (Int, CatalogRow?).self) { group in
            for (i, addon, cat) in jobs {
                group.addTask {
                    guard let items = try? await AddonClient.catalog(addon, cat), !items.isEmpty else { return (i, nil) }
                    let title = "\(cat.name ?? cat.id) · \(typeLabel(cat.type))"
                    return (i, CatalogRow(id: "\(addon.id)/\(cat.type)/\(cat.id)", title: title, items: items))
                }
            }
            var out: [(Int, CatalogRow)] = []
            for await (i, row) in group { if let row { out.append((i, row)) } }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    func search(_ query: String) async -> [CatalogRow] {
        let jobs: [(Int, InstalledAddon, CatalogDecl)] = addons.flatMap { addon in
            (addon.manifest.catalogs ?? []).filter(\.isSearchCatalog).map { (addon, $0) }
        }.enumerated().map { ($0.offset, $0.element.0, $0.element.1) }

        return await withTaskGroup(of: (Int, CatalogRow?).self) { group in
            for (i, addon, cat) in jobs {
                group.addTask {
                    guard let items = try? await AddonClient.catalog(addon, cat, search: query), !items.isEmpty else { return (i, nil) }
                    let title = "\(addon.manifest.name) · \(typeLabel(cat.type))"
                    return (i, CatalogRow(id: "\(addon.id)/\(cat.type)/\(cat.id)/search", title: title, items: items))
                }
            }
            var out: [(Int, CatalogRow)] = []
            for await (i, row) in group { if let row { out.append((i, row)) } }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    func meta(type: String, id: String) async -> MetaItem? {
        for addon in addons where addon.manifest.supports(resource: "meta", type: type, id: id) {
            if let m = try? await AddonClient.meta(addon, type: type, id: id) { return m }
        }
        return nil
    }

    /// Streamy zo všetkých addonov. Ak addon nepozná IMDb ID, film nájde podľa názvu a roka.
    /// `notes` vysvetľujú, prečo niektorý addon nič nevrátil.
    func streams(for target: PlaybackTarget) async -> (groups: [StreamGroup], notes: [String]) {
        let type = target.type, id = target.videoId
        let candidates = addons.filter { $0.manifest.resources.contains { $0.name == "stream" } }
        return await withTaskGroup(of: (Int, StreamGroup?, String?).self) { group in
            for (i, addon) in candidates.enumerated() {
                group.addTask {
                    var s: [StreamItem] = []
                    var note: String?
                    if addon.manifest.supports(resource: "stream", type: type, id: id) {
                        s = (try? await AddonClient.streams(addon, type: type, id: id)) ?? []
                    }
                    if s.isEmpty, id.hasPrefix("tt") {
                        let r = await SourceBridge.resolve(addon: addon, target: target)
                        s = r.streams
                        note = r.note
                    }
                    if s.isEmpty {
                        return (i, nil, "\(addon.manifest.name): \(note ?? "žiadne zdroje")")
                    }
                    return (i, StreamGroup(addon: addon, streams: s), nil)
                }
            }
            var groups: [(Int, StreamGroup)] = []
            var notes: [(Int, String)] = []
            for await (i, g, n) in group {
                if let g { groups.append((i, g)) }
                if let n { notes.append((i, n)) }
            }
            return (groups.sorted { $0.0 < $1.0 }.map(\.1), notes.sorted { $0.0 < $1.0 }.map(\.1))
        }
    }

    func streams(type: String, id: String) async -> [StreamGroup] {
        let candidates = addons.filter { $0.manifest.supports(resource: "stream", type: type, id: id) }
        return await withTaskGroup(of: (Int, StreamGroup?).self) { group in
            for (i, addon) in candidates.enumerated() {
                group.addTask {
                    guard let s = try? await AddonClient.streams(addon, type: type, id: id), !s.isEmpty else { return (i, nil) }
                    return (i, StreamGroup(addon: addon, streams: s))
                }
            }
            var out: [(Int, StreamGroup)] = []
            for await (i, g) in group { if let g { out.append((i, g)) } }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }
}

// MARK: - Knižnica a história

struct WatchProgress: Codable, Hashable {
    var videoId: String
    var metaId: String
    var type: String
    var name: String
    var poster: String?
    var position: Double
    var duration: Double
    var updated: Date
    var season: Int?
    var episode: Int?

    var fraction: Double { duration > 0 ? min(position / duration, 1) : 0 }
}

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var watchlist: [MetaItem] = []
    @Published private(set) var progress: [String: WatchProgress] = [:]

    private let listKey = "watchlist.v1"
    private let progressKey = "progress.v1"
    private let kvs = NSUbiquitousKeyValueStore.default
    private var observer: NSObjectProtocol?
    private var lastProgressPush = Date.distantPast

    init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: listKey), let v = try? JSONDecoder().decode([MetaItem].self, from: data) { watchlist = v }
        if let data = d.data(forKey: progressKey), let v = try? JSONDecoder().decode([String: WatchProgress].self, from: data) { progress = v }

        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.pullFromCloud() }
        }
        kvs.synchronize()
        pullFromCloud()
    }

    func contains(_ item: MetaItem) -> Bool { watchlist.contains { $0.id == item.id } }

    func toggle(_ item: MetaItem) {
        if let i = watchlist.firstIndex(where: { $0.id == item.id }) {
            watchlist.remove(at: i)
        } else {
            watchlist.insert(MetaItem(id: item.id, type: item.type, name: item.name, poster: item.poster), at: 0)
        }
        saveLocal()
        pushWatchlist()
    }

    func record(target: PlaybackTarget, position: Double, duration: Double) {
        guard position.isFinite, duration.isFinite else { return }
        progress[target.videoId] = WatchProgress(
            videoId: target.videoId, metaId: target.metaId, type: target.type, name: target.name,
            poster: target.poster, position: position, duration: duration, updated: Date(),
            season: target.season, episode: target.episode)
        saveLocal()
        if Date().timeIntervalSince(lastProgressPush) > 30 { pushProgress() }
    }

    /// Zavolá sa po skončení prehrávania, aby sa posledná pozícia hneď synchronizovala.
    func flushCloud() { pushProgress() }

    func resumePosition(for videoId: String) -> Double {
        guard let p = progress[videoId], p.fraction < 0.95 else { return 0 }
        return p.position
    }

    /// Posledné rozpozerané (nedokončené) položky, jedna na film/seriál.
    var continueWatching: [WatchProgress] {
        var seen = Set<String>()
        return progress.values
            .filter { $0.position > 30 && $0.fraction < 0.95 }
            .sorted { $0.updated > $1.updated }
            .filter { seen.insert($0.metaId).inserted }
    }

    func lastProgress(forMeta metaId: String) -> WatchProgress? {
        progress.values.filter { $0.metaId == metaId }.max { $0.updated < $1.updated }
    }

    // MARK: Ukladanie a iCloud

    private func saveLocal() {
        let d = UserDefaults.standard
        if let data = try? JSONEncoder().encode(watchlist) { d.set(data, forKey: listKey) }
        if let data = try? JSONEncoder().encode(progress) { d.set(data, forKey: progressKey) }
    }

    private func pushWatchlist() {
        if let data = try? JSONEncoder().encode(Array(watchlist.prefix(150))) {
            kvs.set(data, forKey: listKey)
            kvs.synchronize()
        }
    }

    private func pushProgress() {
        lastProgressPush = Date()
        let latest = progress.values.sorted { $0.updated > $1.updated }.prefix(100)
        let dict = Dictionary(uniqueKeysWithValues: latest.map { ($0.videoId, $0) })
        if let data = try? JSONEncoder().encode(dict) {
            kvs.set(data, forKey: progressKey)
            kvs.synchronize()
        }
    }

    private func pullFromCloud() {
        if let data = kvs.data(forKey: listKey),
           let remote = try? JSONDecoder().decode([MetaItem].self, from: data) {
            watchlist = remote
        }
        if let data = kvs.data(forKey: progressKey),
           let remote = try? JSONDecoder().decode([String: WatchProgress].self, from: data) {
            for (k, v) in remote where (progress[k]?.updated ?? .distantPast) < v.updated {
                progress[k] = v
            }
        }
        saveLocal()
    }
}
