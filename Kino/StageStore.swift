import Foundation
import Observation

/// Čo sa o titule zistilo. Každý titul má vlastný záznam, aby sa po odpovedi prekreslil len jeho obrázok.
@MainActor @Observable
final class StageEntry {
    fileprivate(set) var loaded: StageInfo?

    /// Zistené údaje, chýbajúce doplnené z toho, čo má zoznam.
    func info(_ t: StageTitle) -> StageInfo { loaded?.filled(from: t.base) ?? t.base }
}

/// Údaje k veľkým obrázkom. Pamätá si ich aj po reštarte, aby bol Domov po otvorení hneď celý.
@MainActor
final class StageStore {
    static let shared = StageStore()

    private struct Saved: Codable {
        var at: Date
        var info: StageInfo
        /// Starší záznam nemá vek ani hodnotenie z IMDb: ukáže sa, no hneď sa aj obnoví.
        var version: Int?
    }

    private static let version = 2

    /// Hodnotenie ani počet sérií sa za ten čas veľmi nezmení.
    static let validity: Double = 7 * 86_400
    static let limit = 400

    private var entries: [String: StageEntry] = [:]
    private var saved: [String: Saved] = [:]
    private var running: [String: Task<Void, Never>] = [:]
    /// Údaje z addonu, keď ich nemá TMDB. Nabudúce sa skúsi znova.
    private var fromAddon = Set<String>()
    /// Na hodnotenie z IMDb sa už od spustenia appky pýtalo.
    private var rated = Set<String>()
    private var isSaving = false
    private let file: URL?

    nonisolated static var cacheFile: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("stage.json")
    }

    init(file: URL? = StageStore.cacheFile) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file) {
            saved = (try? JSONDecoder().decode([String: Saved].self, from: data)) ?? [:]
        }
    }

    func entry(_ t: StageTitle) -> StageEntry {
        if let e = entries[t.id] { return e }
        let e = StageEntry()
        e.loaded = saved[t.id]?.info
        entries[t.id] = e
        return e
    }

    /// Doplní údaje, ktoré zoznam nemal. Čo je čerstvé, sa znova nesťahuje a na rozbehnutú otázku sa len počká.
    func load(_ t: StageTitle, addons: AddonStore, credential: String, now: Date = Date()) async {
        let id = t.id
        if let s = saved[id], s.version == Self.version, now.timeIntervalSince(s.at) < Self.validity { return rate(t) }
        if credential.isEmpty && fromAddon.contains(id) { return }
        if let task = running[id] { return await task.value }
        let task = Task { await fetch(t, addons: addons, credential: credential, now: now) }
        running[id] = task
        await task.value
        running[id] = nil
    }

    private func fetch(_ t: StageTitle, addons: AddonStore, credential: String, now: Date) async {
        if let info = await fromTMDB(t, addons: addons, credential: credential) {
            var info = info
            // Hodnotenie, ktoré už je na obrazovke, nesmie kým príde nové zmiznúť.
            info.imdbRating = entry(t).loaded?.imdbRating
            entry(t).loaded = info
            saved[t.id] = Saved(at: now, info: info, version: Self.version)
            save()
            rate(t, again: true)
        } else if entry(t).loaded == nil, let item = t.item, let m = await addons.meta(type: item.type, id: item.id) {
            entry(t).loaded = StageInfo(m)
            fromAddon.insert(t.id)
        }
    }

    /// Hodnotenie z IMDb má Cinemeta. Obrázok ani ostatné údaje naň nečakajú.
    private func rate(_ t: StageTitle, again: Bool = false) {
        let id = t.id, isMovie = t.isMovie
        guard let imdb = saved[id]?.info.imdb, again || saved[id]?.info.imdbRating == nil, rated.insert(id).inserted else { return }
        Task {
            guard let found = await Cinemeta.rating(imdb, isMovie: isMovie) else {
                // Bez internetu sa to skúsi nabudúce.
                rated.remove(id)
                return
            }
            guard let found, saved[id] != nil else { return }
            entry(t).loaded?.imdbRating = found
            saved[id]?.info.imdbRating = found
            save()
        }
    }

    private func fromTMDB(_ t: StageTitle, addons: AddonStore, credential: String) async -> StageInfo? {
        if let tmdb = t.title.tmdbID {
            return await LocalTitles.shared.title(tmdbID: tmdb, isMovie: t.isMovie, credential: credential).map(StageInfo.init)
        }
        guard let item = t.item else { return nil }
        var imdb = item.id
        if !imdb.hasPrefix("tt") {
            // Titul zo Sosáča.
            guard let link = await addons.link(item, credential: credential) else { return nil }
            imdb = link.imdb
        }
        return await LocalTitles.shared.title(imdbID: imdb, credential: credential).map(StageInfo.init)
    }

    /// Naraz príde údajov viac, zapíšu sa spolu.
    private func save() {
        guard !isSaving else { return }
        isSaving = true
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            isSaving = false
            for (id, _) in saved.sorted(by: { $0.value.at > $1.value.at }).dropFirst(Self.limit) { saved[id] = nil }
            if let file, let data = try? JSONEncoder().encode(saved) { try? data.write(to: file, options: .atomic) }
        }
    }
}
