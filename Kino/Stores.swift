import Foundation

// MARK: - Addony

@MainActor
final class AddonStore: ObservableObject {
    @Published private(set) var addons: [InstalledAddon] = []
    /// Addony odstránené v tomto zariadení, posledný je prvý. Dajú sa vrátiť, aj keď si adresu nikto nepamätá.
    @Published private(set) var removed: [InstalledAddon] = []
    /// Účty na zdroje zabudované v appke.
    @Published private(set) var accounts = Dictionary(uniqueKeysWithValues: BuiltInSource.allCases.compactMap { s in s.savedAccount.map { (s, $0) } })
    /// Súbory nahlásené ako zlé: `id` z `ReportedFiles`, v type je dôvod.
    @Published private(set) var reports = SyncedList()
    @Published private(set) var layout = HomeLayout()
    /// „Rozumiem“ pri konci predplatného: zdroj → `PlanNotice.mark`
    @Published private var readPlans: [String: String] = [:]
    private let reportsKey = "fileReports.v1"
    private let layoutKey = "homeLayout.v1"
    private let readPlansKey = "plans.read.v1"
    private let key = "installedAddons.v1"
    private let removedKey = "removedAddons.v1"
    private let cloudKey = "addonURLs.v1"
    private let kvs = NSUbiquitousKeyValueStore.default
    private var observer: NSObjectProtocol?

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([InstalledAddon].self, from: data) {
            addons = list
        }
        if let data = UserDefaults.standard.data(forKey: removedKey) {
            removed = (try? JSONDecoder().decode([InstalledAddon].self, from: data)) ?? []
        }
        let d = UserDefaults.standard
        reports = SyncedList(d.data(forKey: reportsKey).flatMap(BuiltInSource.decode) ?? [])
        layout = d.data(forKey: layoutKey).flatMap(BuiltInSource.decode) ?? layout
        readPlans = d.dictionary(forKey: readPlansKey) as? [String: String] ?? [:]

        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.pullAccounts()
                self?.pullReports()
                self?.pullLayout()
                await self?.reconcileFromCloud()
            }
        }
        kvs.synchronize()
        pullAccounts()
        pullReports()
        pullLayout()

        if kvs.array(forKey: cloudKey) != nil {
            Task { await reconcileFromCloud() }
        } else if !addons.isEmpty {
            pushToCloud()
        }
    }

    func install(urlString: String) async throws {
        guard let url = AddonClient.normalize(urlString) else { throw URLError(.badURL) }
        let manifest = try await AddonClient.fetchManifest(url)
        let addon = InstalledAddon(manifestURL: url, manifest: manifest)
        if let i = addons.firstIndex(where: { $0.id == addon.id }) {
            addons[i] = addon
        } else {
            addons.append(addon)
        }
        saveLocal()
        pushToCloud()
    }

    func remove(_ addon: InstalledAddon) {
        addons.removeAll { $0.id == addon.id }
        removed = [addon] + removed.filter { $0.id != addon.id }
        saveLocal()
        pushToCloud()
    }

    /// Vráti addon tak, ako bol, aj keď práve neodpovedá.
    func restore(_ addon: InstalledAddon) {
        if !addons.contains(where: { $0.id == addon.id }) { addons.append(addon) }
        saveLocal()
        pushToCloud()
    }

    func forget(_ addon: InstalledAddon) {
        removed.removeAll { $0.id == addon.id }
        saveLocal()
    }

    private func saveLocal() {
        removed.removeAll { r in addons.contains { $0.id == r.id } }
        UserDefaults.standard.set(try? JSONEncoder().encode(removed), forKey: removedKey)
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

    // MARK: Účty vstavaných zdrojov

    func setAccount(_ account: SourceAccount?, for source: BuiltInSource) {
        apply(account, source)
        push(source)
    }

    private func push(_ source: BuiltInSource) {
        kvs.set(accounts[source].flatMap { try? JSONEncoder().encode($0) } ?? BuiltInSource.signedOut, forKey: source.accountKey)
        kvs.synchronize()
    }

    private func pullAccounts() {
        for source in BuiltInSource.allCases {
            guard let data = kvs.data(forKey: source.accountKey) else {
                // Prihlásenie sa do iCloudu nedostalo, napr. hneď po inštalácii.
                if accounts[source] != nil { push(source) }
                continue
            }
            let remote: SourceAccount? = BuiltInSource.decode(data)
            if remote != accounts[source], remote != nil || data == BuiltInSource.signedOut { apply(remote, source) }
        }
    }

    private func apply(_ account: SourceAccount?, _ source: BuiltInSource) {
        source.save(account)
        accounts[source] = account
    }

    /// Overí účet znova. Čo sa s ním dá prehrať, si pritom zapíše zdroj sám, obrazovky sa o tom dozvedia odtiaľto.
    func check(_ source: BuiltInSource) async -> AddonStatus {
        let s = await source.status()
        objectWillChange.send()
        return s
    }

    /// Predplatné, na ktorého koniec treba upozorniť.
    var planNotices: [PlanNotice] {
        BuiltInSource.allCases.filter { accounts[$0] != nil }
            .compactMap { PlanNotice($0, $0.savedCredit, ends: $0.savedPlan?.ends) }
            .filter { readPlans[$0.id] != $0.mark }
    }

    func markRead(_ n: PlanNotice) {
        readPlans[n.id] = n.mark
        UserDefaults.standard.set(readPlans, forKey: readPlansKey)
    }

    /// Kto dlhšie nič nepustil, toho účet sa medzitým nepýtal. Stačí raz za deň.
    func refreshPlans(now: Date = Date()) async {
        for source in BuiltInSource.allCases where accounts[source] != nil {
            guard let p = source.savedPlan, now.timeIntervalSince(p.checked) > 20 * 3600 else { continue }
            _ = await check(source)
        }
    }

    // MARK: Nahlásené súbory

    func reported(for target: PlaybackTarget) -> ReportedFiles { ReportedFiles(reports, for: target.videoId) }

    /// - Parameter reason: nil = medzi zdroje sa vráti
    func report(_ identity: String, for target: PlaybackTarget, _ reason: FileReason?) {
        let id = ReportedFiles.key(target.videoId, identity)
        if let reason { reports.add(MetaItem(id: id, type: reason.rawValue, name: "")) } else { reports.remove(id) }
        saveReports()
        pushReports()
    }

    private func saveReports() {
        UserDefaults.standard.set(try? JSONEncoder().encode(reports.shared), forKey: reportsKey)
    }

    private func pushReports() {
        guard let data = try? JSONEncoder().encode(reports.shared) else { return }
        kvs.set(data, forKey: reportsKey)
        kvs.synchronize()
    }

    private func pullReports() {
        let cloud = SyncedList(kvs.data(forKey: reportsKey).flatMap(BuiltInSource.decode) ?? [])
        let before = reports.shared
        reports.merge(cloud)
        if reports.shared != before { saveReports() }
        // Čo v iCloude chýba (druhé zariadenie medzitým zapísalo svoje), treba doplniť.
        if reports.shared != cloud.shared { pushReports() }
    }

    // MARK: Zoznamy na Domove

    func setLayout(_ new: HomeLayout) {
        layout = new
        saveLayout()
        pushLayout()
    }

    private func saveLayout() { UserDefaults.standard.set(try? JSONEncoder().encode(layout), forKey: layoutKey) }

    private func pushLayout() {
        kvs.set(try? JSONEncoder().encode(layout), forKey: layoutKey)
        kvs.synchronize()
    }

    private func pullLayout() {
        let cloud: HomeLayout? = kvs.data(forKey: layoutKey).flatMap(BuiltInSource.decode)
        if let cloud, cloud.changed > layout.changed {
            layout = cloud
            saveLayout()
        } else if layout.changed > (cloud?.changed ?? .distantPast) {
            pushLayout()
        }
    }

    /// Odkiaľ sa hľadajú zdroje: addony a vstavané zdroje s účtom. Tie medzi `addons` nepatria, neinštalujú sa.
    var sources: [InstalledAddon] {
        addons.filter { $0.manifest.resources.contains { $0.name == "stream" } } + BuiltInSource.allCases.filter { accounts[$0] != nil }.map(\.addon)
    }

    /// Pre strážcu dabingu: účet bez predplatného by vyzeral ako pokazený addon a „bez dabingu“ by sa už nikdy nezistilo.
    var workingSources: [InstalledAddon] {
        sources.filter { BuiltInSource.of($0)?.savedCredit?.isEmpty != true }
    }

    // MARK: Načítanie dát zo všetkých addonov

    /// Zoznamy dávajú addony. Kto addon Cinemeta alebo Sosáč nemá, dostane ich zo vstavaných (zo Sosáča po prihlásení).
    var catalogAddons: [InstalledAddon] {
        var all = usesOwnCinemeta ? [Cinemeta.addon] + addons : addons
        if accounts[.sosac] != nil && !addons.contains(where: { $0.manifest.owns(Sosac.prefix) }) { all.append(Sosac.addon) }
        return all
    }

    /// Addon Cinemeta nie je nainštalovaný, všetko z nej ide zo vstavanej.
    var usesOwnCinemeta: Bool { !addons.contains { $0.id == Cinemeta.addon.id } }

    /// Všetky katalógy, ktoré sa dajú ukázať na Domove, aj skryté.
    var allCatalogs: [CatalogSource] {
        layout.sorted(catalogAddons.flatMap { a in (a.manifest.catalogs ?? []).filter(\.isHomeCatalog).map { CatalogSource(addon: a, catalog: $0) } })
    }

    var homeCatalogs: [CatalogSource] { allCatalogs.filter { !layout.isHidden($0.id) } }

    func search(_ query: String) async -> [CatalogRow] {
        let jobs: [(Int, InstalledAddon, CatalogDecl)] = catalogAddons.flatMap { addon in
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
        // Sosáč vždy, aj bez účtu: tituly z neho ostali v histórii a v Mojom zozname.
        for addon in addons + (usesOwnCinemeta ? [Cinemeta.addon] : []) + [Sosac.addon]
        where addon.manifest.supports(resource: "meta", type: type, id: id) {
            if let m = try? await AddonClient.meta(addon, type: type, id: id) { return m }
        }
        return nil
    }

    /// IMDb ID titulu, ktorý má v katalógu vlastné ID (Sosáč).
    func link(_ item: MetaItem, credential: String) async -> TitleLink? {
        await TitleLinks.shared.link(item, credential: credential) { await self.meta(type: item.type, id: $0) }
    }

    /// Nasledujúca časť seriálu (nil pri filme, poslednej alebo ešte neodvysielanej časti).
    func nextEpisode(after t: PlaybackTarget) async -> NextEpisode? {
        guard t.type == "series", let s = t.season, let e = t.episode,
              let m = await meta(type: t.type, id: t.metaId) else { return nil }
        return Episodes.next(afterSeason: s, episode: e, in: m.videos ?? [])
    }

    /// Zoradené zdroje zo všetkých addonov. Ak addon nepozná IMDb ID, film nájde podľa názvu a roka.
    /// `notes` vysvetľujú, prečo niektorý addon nič nevrátil, `isComplete` hovorí, či žiadny nevypadol.
    /// - Parameter onPartial: volá sa po odpovedi každého addonu s tým, čo už máme. Po `patience` sekundách
    ///   sa zavolá ešte raz s `late = true`. Vrátenie `true` = stačí, na zvyšné addony sa nečaká.
    func ranked(for target: PlaybackTarget, patience: Double = 6,
                onPartial: (@MainActor (RankedStreams, _ late: Bool) -> Bool)? = nil)
        async -> (streams: RankedStreams, notes: [String], isComplete: Bool) {
        enum Event {
            case answer(Int, StreamGroup?, String?, failed: Bool)
            case title(TitleMatcher?)
            case late
        }
        let candidates = sources
        // Kým neodpovie TMDB, súbory sa porovnávajú len s názvom z addonu.
        let compares = !candidates.isEmpty && ["movie", "series"].contains(target.type)
        var title = compares ? TitleMatcher(target) : nil
        return await withTaskGroup(of: Event.self) { group in
            if compares {
                group.addTask {
                    .title(await withDeadline(seconds: 8) { await LocalTitles.shared.matcher(for: target, credential: TMDBStore.savedCredential) })
                }
            }
            for (i, addon) in candidates.enumerated() {
                group.addTask {
                    // Jeden nefunkčný addon nesmie držať celé hľadanie.
                    let r = await withDeadline(seconds: 20) { await Self.streams(from: addon, for: target) }
                    guard let r else { return .answer(i, nil, "\(addon.manifest.name): addon neodpovedal", failed: true) }
                    if r.streams.isEmpty {
                        return .answer(i, nil, "\(addon.manifest.name): \(r.note ?? "žiadne zdroje")", failed: r.failed)
                    }
                    return .answer(i, StreamGroup(addon: addon, streams: r.streams), nil, failed: false)
                }
            }
            if onPartial != nil {
                group.addTask {
                    try? await Task.sleep(nanoseconds: UInt64(patience * 1_000_000_000))
                    return .late
                }
            }

            var groups: [(Int, StreamGroup)] = []
            var notes: [(Int, String)] = []
            var waiting = candidates.count + (compares ? 1 : 0)
            var late = false, complete = true
            var out = RankedStreams()
            while waiting > 0, let event = await group.next() {
                switch event {
                case .answer(let i, let g, let n, let failed):
                    waiting -= 1
                    if failed { complete = false }
                    if let g { groups.append((i, g)) }
                    if let n { notes.append((i, n)) }
                case .title(let t):
                    waiting -= 1
                    title = t ?? title
                case .late:
                    late = true
                }
                out = await Self.rank(groups.sorted { $0.0 < $1.0 }.map(\.1), title, reported(for: target))
                if let onPartial, !Task.isCancelled, onPartial(out, late) { break }
            }
            group.cancelAll()
            return (out, notes.sorted { $0.0 < $1.0 }.map(\.1), complete && waiting == 0)
        }
    }

    /// Mimo hlavného vlákna: pri stovkách súborov by obrazovka zatrhla.
    private nonisolated static func rank(_ groups: [StreamGroup], _ title: TitleMatcher?, _ reported: ReportedFiles) async -> RankedStreams {
        RankedStreams.build(from: groups, for: title, speed: ConnectionSpeed.current, reported: reported)
    }

    nonisolated static func streams(from addon: InstalledAddon, for target: PlaybackTarget) async -> SourceBridge.Result {
        if let own = BuiltInSource.of(addon) { return await own.streams(for: target) }
        return await SourceBridge.all(from: addon, for: target)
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
    // Doplnené neskôr, preto voliteľné (staršie záznamy ich nemajú).
    var year: Int?
    var source: SourceHint?
    var next: NextEpisode?
    /// Používateľ položku odstránil z „Pokračovať v pozeraní“ (pozícia ostáva).
    var dismissed: Bool?
    var localName: String?
    /// Titul dostal IMDb ID a pokračuje pod ním. Záznam ostáva, aby ho pod starým ID nevrátilo druhé zariadenie.
    var moved: Bool?

    var title: String { localName ?? name }
    var fraction: Double { duration > 0 ? min(position / duration, 1) : 0 }
    /// Dopozerané. Film aj vtedy, keď si ho zavrel počas záverečných titulkov.
    var isWatched: Bool {
        fraction >= 0.95 || type == "movie" && fraction >= 0.9 && duration - position <= 600
    }

    var target: PlaybackTarget {
        PlaybackTarget(metaId: metaId, type: type, name: name, poster: poster,
                       videoId: videoId, season: season, episode: episode, year: year, localName: localName)
    }
}

/// Karta v „Pokračovať v pozeraní“: rozpozeraný titul alebo ďalšia časť seriálu.
struct ResumeItem: Identifiable, Hashable {
    let target: PlaybackTarget
    /// nil = ďalšia časť, ktorá sa ešte nezačala.
    let fraction: Double?
    let remaining: Double?
    var id: String { target.metaId }

    var caption: String {
        var parts: [String] = []
        if let s = target.subtitle { parts.append(s) }
        parts.append(remaining.map(Self.left) ?? "ďalšia časť")
        return parts.joined(separator: " · ")
    }

    static func left(_ seconds: Double) -> String {
        let m = max(1, Int(seconds / 60))
        return m >= 60 ? "ešte \(m / 60) h \(m % 60) min" : "ešte \(m) min"
    }

    /// Pri veľkom obrázku: „ostáva 48 min“, „S2E5 · ostáva 48 min“, „ďalšia časť S2E5“.
    var status: String {
        guard let remaining else { return ["ďalšia časť", target.subtitle].compactMap { $0 }.joined(separator: " ") }
        return [target.subtitle, "ostáva " + StageInfo.time(max(1, Int(remaining / 60)))].compactMap { $0 }.joined(separator: " · ")
    }

    var meta: MetaItem {
        var m = MetaItem(id: target.metaId, type: target.type, name: target.title, poster: target.poster)
        m.releaseInfo = target.year.map(String.init)
        return m
    }
}

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var watchlist: [MetaItem] = []
    @Published private(set) var progress: [String: WatchProgress] = [:]
    /// Staršie dopozerané videá, z ktorých ostala už len fajka.
    @Published private(set) var archive: Set<String> = []
    private var archiveOrder: [String] = []
    /// Tituly odstránené z Návrhov.
    @Published private(set) var hiddenSeeds: Set<String> = []
    private var hidden = SyncedList()
    private let hiddenKey = "suggestions.hidden.v1"

    private var list = SyncedList()
    private let listKey = "watchlist.v2"
    /// Celý zoznam pre staršie verzie appky. Náš zápis sa končí novým riadkom, ich nie.
    private let oldListKey = "watchlist.v1"
    /// Čo sme staršej verzii poslali naposledy.
    private let oldBaseKey = "watchlist.v1.base"
    private static let ourMark: UInt8 = 0x0A
    private let progressKey = "progress.v1"
    private let archiveKey = "watched.v1"
    private let kvs = NSUbiquitousKeyValueStore.default
    private var observer: NSObjectProtocol?
    private var lastProgressPush = Date.distantPast

    init() {
        let d = UserDefaults.standard
        if let v = Self.decode([SyncedList.Entry].self, d.data(forKey: listKey)) {
            list = SyncedList(v)
        } else if let v = Self.decode([MetaItem].self, d.data(forKey: oldListKey)) {
            list = SyncedList(legacy: v)
        }
        watchlist = list.items
        progress = Self.decode([String: WatchProgress].self, d.data(forKey: progressKey)) ?? [:]
        archiveOrder = d.stringArray(forKey: archiveKey) ?? []
        archive = Set(archiveOrder)
        hidden = SyncedList(Self.decode([SyncedList.Entry].self, d.data(forKey: hiddenKey)) ?? [])
        hiddenSeeds = Set(hidden.items.map(\.id))

        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.pullFromCloud() }
        }
        kvs.synchronize()
        pullFromCloud()
        for k in History.staleKeys(Array(d.dictionaryRepresentation().keys), keeping: Set(progress.keys)) { d.removeObject(forKey: k) }
    }

    func contains(_ item: MetaItem) -> Bool { list.contains(item.id) }

    func toggle(_ item: MetaItem) {
        if contains(item) { list.remove(item.id) } else { list.add(item) }
        saveList()
        pushWatchlist()
    }

    /// Titul z katalógu s vlastnými ID (Sosáč) už má IMDb ID: história aj miesto v zozname prejdú pod neho.
    func adopt(_ own: String, link: TitleLink) {
        guard own != link.imdb else { return }
        func video(_ s: Int, _ e: Int) -> String { "\(link.imdb):\(s):\(e)" }
        var changed = false
        for p in progress.values where p.metaId == own && p.moved != true {
            var n = p
            n.metaId = link.imdb
            n.videoId = link.imdb
            if p.type == "series" {
                guard let s = p.season ?? link.season, let e = p.episode ?? link.episode else { continue }
                n.season = s
                n.episode = e
                n.videoId = video(s, e)
                n.next = p.next.map { NextEpisode(videoId: video($0.season, $0.episode), season: $0.season, episode: $0.episode) }
            }
            let known = Recommendations.names(id: own, name: p.name)
            n.name = known.names.last ?? p.name
            n.localName = p.localName ?? known.names.first
            n.year = p.year ?? known.year
            if (progress[n.videoId]?.updated ?? .distantPast) < p.updated { progress[n.videoId] = n }
            var old = p
            old.moved = true
            old.dismissed = true
            old.updated = max(Date(), p.updated.addingTimeInterval(0.001))
            progress[p.videoId] = old
            changed = true
        }
        if changed {
            saveProgress()
            pushProgress()
        }
        if list.contains(own), let item = list.entries[own]?.item {
            let known = Recommendations.names(id: own, name: item.name)
            var m = MetaItem(id: link.imdb, type: item.type, name: known.names.first ?? item.name, poster: item.poster)
            m.releaseInfo = item.releaseInfo ?? known.year.map(String.init)
            list.replace(own, with: m)
            saveList()
            pushWatchlist()
        }
        if let h = hidden.entries[own]?.item, hidden.contains(own), !hidden.contains(link.imdb) {
            hideSeed(MetaItem(id: link.imdb, type: h.type, name: ""))
        }
        removeWatched()
    }

    /// Dopozeraný film v zozname na neskôr už nemá čo robiť. Kto si ho po dopozeraní pridá znova, tomu ostane.
    private func removeWatched() {
        let done = list.items.filter { m in
            guard m.type == "movie", let p = progress[m.id], p.isWatched, let e = list.entries[m.id] else { return false }
            return p.updated > e.changed
        }
        guard !done.isEmpty else { return }
        done.forEach { list.remove($0.id) }
        saveList()
        pushWatchlist()
    }

    func isWatched(_ videoId: String) -> Bool { progress[videoId]?.isWatched ?? archive.contains(videoId) }

    /// Dopozerané časti a filmy.
    var watchedIDs: Set<String> {
        archive.subtracting(progress.keys).union(progress.values.filter(\.isWatched).map(\.videoId))
    }

    /// Všetko, čo si pozeral alebo máš v zozname (IMDb ID titulov).
    var knownTitles: Set<String> {
        Set(watchlist.map(\.id)).union(progress.values.map(\.metaId))
            .union(archive.map { String($0.prefix { $0 != ":" }) })
    }

    func record(target: PlaybackTarget, position: Double, duration: Double,
                source: SourceHint? = nil, next: NextEpisode? = nil) {
        guard position.isFinite, duration.isFinite else { return }
        let old = progress[target.videoId]
        progress[target.videoId] = WatchProgress(
            videoId: target.videoId, metaId: target.metaId, type: target.type, name: target.name,
            poster: target.poster, position: position, duration: duration, updated: Date(),
            season: target.season, episode: target.episode, year: target.year ?? old?.year,
            source: source ?? old?.source, next: next ?? old?.next, localName: target.localName ?? old?.localName)
        saveProgress()
        if old?.isWatched != true, progress[target.videoId]?.isWatched == true { removeWatched() }
        if Date().timeIntervalSince(lastProgressPush) > 30 { pushProgress() }
    }

    /// Zavolá sa po skončení prehrávania, aby sa posledná pozícia hneď synchronizovala.
    func flushCloud() { pushProgress() }

    /// Hral iný film, než mal. Kam sa v ňom došlo, k tomuto titulu nepatrí.
    func undo(_ target: PlaybackTarget, to old: WatchProgress?) {
        guard var p = old ?? progress[target.videoId] else { return }
        if old == nil {
            p.position = 0
            p.source = nil
        }
        p.updated = Date()
        progress[target.videoId] = p
        saveProgress()
        pushProgress()
    }

    func resumePosition(for videoId: String) -> Double {
        guard let p = progress[videoId], p.fraction < 0.95 else { return 0 }
        return p.position
    }

    /// Rozpozerané filmy a seriály, najnovšie prvé. Pri dopozeranej časti sa ponúkne ďalšia.
    var continueWatching: [ResumeItem] {
        Self.resumeItems(from: Array(progress.values))
    }

    nonisolated static func resumeItems(from all: [WatchProgress]) -> [ResumeItem] {
        let byId = Dictionary(all.map { ($0.videoId, $0) }, uniquingKeysWith: { a, _ in a })
        var order: [String] = []
        var groups: [String: [WatchProgress]] = [:]
        for p in all.sorted(by: { $0.updated > $1.updated }) {
            if groups[p.metaId] == nil { order.append(p.metaId) }
            groups[p.metaId, default: []].append(p)
        }
        return order.compactMap { id in resumeItem(newestFirst: groups[id] ?? [], byId: byId) }
    }

    private nonisolated static func resumeItem(newestFirst: [WatchProgress], byId: [String: WatchProgress]) -> ResumeItem? {
        for p in newestFirst {
            if p.dismissed == true { return nil }
            if p.isWatched {
                guard let n = p.next else { return nil }
                if let started = byId[n.videoId] {
                    if started.isWatched { return nil }
                    if started.position > 30 { return unfinished(started) }
                }
                return ResumeItem(target: p.target.moved(to: n), fraction: nil, remaining: nil)
            }
            if p.position > 30 { return unfinished(p) }
            // Len pár sekúnd: rozhodne starší záznam toho istého titulu.
        }
        return nil
    }

    private nonisolated static func unfinished(_ p: WatchProgress) -> ResumeItem {
        ResumeItem(target: p.target, fraction: p.fraction, remaining: max(0, p.duration - p.position))
    }

    /// Seriály, pri ktorých sledujeme nové časti: zo zoznamu a tie, ktoré si za posledného pol roka pozeral.
    var followedSeries: [MetaItem] {
        var out = watchlist.filter { $0.type == "series" }
        var seen = Set(out.map(\.id))
        let since = Date().addingTimeInterval(-180 * 86_400)
        for p in progress.values.sorted(by: { $0.updated > $1.updated }) where p.type == "series" {
            guard seen.insert(p.metaId).inserted, p.updated > since, p.dismissed != true else { continue }
            out.append(MetaItem(id: p.metaId, type: p.type, name: p.title, poster: p.poster))
        }
        return Array(out.prefix(40))
    }

    /// Skryje titul z „Pokračovať v pozeraní“, kým ho znova nepustíš.
    func dismissFromContinue(metaId: String) {
        guard var p = lastProgress(forMeta: metaId) else { return }
        p.dismissed = true
        p.updated = Date()
        progress[p.videoId] = p
        saveProgress()
        pushProgress()
    }

    /// Podľa tohto titulu sa už nemá nič navrhovať (história ostáva).
    func hideSeed(_ item: MetaItem) {
        hidden.add(MetaItem(id: item.id, type: item.type, name: ""))
        saveHidden()
        pushHidden()
    }

    func restoreSeeds() {
        hiddenSeeds.forEach { hidden.remove($0) }
        saveHidden()
        pushHidden()
    }

    /// Zdroj naposledy použitý pri tomto videu, inak pri celom seriáli.
    func sourceHint(for target: PlaybackTarget) -> SourceHint? {
        progress[target.videoId]?.source ?? lastProgress(forMeta: target.metaId)?.source
    }

    func lastProgress(forMeta metaId: String) -> WatchProgress? {
        progress.values.filter { $0.metaId == metaId }.max { $0.updated < $1.updated }
    }

    // MARK: Ukladanie a iCloud

    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data?) -> T? {
        data.flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func saveList() {
        if watchlist != list.items { watchlist = list.items }
        if let data = try? JSONEncoder().encode(list.shared) { UserDefaults.standard.set(data, forKey: listKey) }
    }

    private func saveProgress() {
        let d = UserDefaults.standard
        if let r = History.compact(progress) {
            progress = r.keep
            let added = Set(r.watched)
            archiveOrder = Array((archiveOrder.filter { !added.contains($0) } + r.watched).suffix(6000))
            archive = Set(archiveOrder)
            d.set(archiveOrder, forKey: archiveKey)
        }
        if let data = try? JSONEncoder().encode(progress) { d.set(data, forKey: progressKey) }
    }

    private func pushWatchlist() {
        let old = Array(list.items.prefix(150))
        guard let new = try? JSONEncoder().encode(list.shared), var forOld = try? JSONEncoder().encode(old) else { return }
        forOld.append(Self.ourMark)
        kvs.set(new, forKey: listKey)
        kvs.set(forOld, forKey: oldListKey)
        UserDefaults.standard.set(old.map(\.id), forKey: oldBaseKey)
        kvs.synchronize()
    }

    private func pullWatchlist() {
        let cloud = Self.decode([SyncedList.Entry].self, kvs.data(forKey: listKey)).map { SyncedList($0) }
        if let cloud { list.merge(cloud) }

        // Na druhom zariadení môže ešte bežať staršia verzia, ktorá pozná len celý zoznam.
        var fromOld: [MetaItem]?
        if let data = kvs.data(forKey: oldListKey), data.last != Self.ourMark { fromOld = Self.decode([MetaItem].self, data) }
        if let fromOld {
            if let base = UserDefaults.standard.stringArray(forKey: oldBaseKey) {
                list.applyLegacyEdits(fromOld, base: Set(base))
            } else if cloud == nil {
                list = SyncedList(legacy: fromOld)
            } else {
                list.merge(SyncedList(legacy: fromOld))
            }
        }

        saveList()
        // Čo v iCloude chýba (druhé zariadenie medzitým zapísalo svoje), treba doplniť.
        if fromOld != nil || cloud?.shared ?? [] != list.shared { pushWatchlist() }
    }

    private func saveHidden() {
        let ids = Set(hidden.items.map(\.id))
        if hiddenSeeds != ids { hiddenSeeds = ids }
        if let data = try? JSONEncoder().encode(hidden.shared) { UserDefaults.standard.set(data, forKey: hiddenKey) }
    }

    private func pushHidden() {
        guard let data = try? JSONEncoder().encode(hidden.shared) else { return }
        kvs.set(data, forKey: hiddenKey)
        kvs.synchronize()
    }

    private func pullHidden() {
        let cloud = Self.decode([SyncedList.Entry].self, kvs.data(forKey: hiddenKey)) ?? []
        hidden.merge(SyncedList(cloud))
        saveHidden()
        // Čo v iCloude chýba (druhé zariadenie medzitým zapísalo svoje), treba doplniť.
        if SyncedList(cloud).shared != hidden.shared { pushHidden() }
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
        pullWatchlist()
        pullHidden()
        if let remote = Self.decode([String: WatchProgress].self, kvs.data(forKey: progressKey)) {
            for (k, v) in remote where (progress[k]?.updated ?? .distantPast) < v.updated {
                progress[k] = v
            }
        }
        saveProgress()
        removeWatched()
    }
}
