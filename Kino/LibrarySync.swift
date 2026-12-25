import Foundation

/// Zoznam titulov (Môj zoznam, odstránené z Návrhov) po položkách s časom poslednej zmeny.
/// Zoznamy z iPhonu a telky sa tak zlúčia, namiesto toho, aby neskorší prepísal celý ten druhý.
struct SyncedList {
    struct Entry: Codable, Hashable {
        var item: MetaItem
        var changed: Date
        /// Odstránený titul: záznam ostáva, aby ho späť nepridalo zariadenie, ktoré o tom ešte nevie.
        var removed: Bool?
    }

    private(set) var entries: [String: Entry] = [:]

    init() {}

    init(_ list: [Entry], now: Date = Date()) {
        list.forEach { put($0) }
        prune(now: now)
    }

    /// Zoznam zo staršej verzie appky bez časov: každá skutočná zmena má pred ním prednosť.
    init(legacy items: [MetaItem]) {
        for (i, m) in items.enumerated() where entries[m.id] == nil {
            entries[m.id] = Entry(item: m.forList, changed: Date(timeIntervalSince1970: -Double(i)))
        }
    }

    /// Najnovšie pridané prvé.
    var items: [MetaItem] { active.map(\.item) }

    private var active: [Entry] { entries.values.filter { $0.removed != true }.sorted(by: Self.wins) }

    /// Čo sa posiela do iCloudu. Z rovnakých záznamov vznikne na každom zariadení rovnaký zoznam.
    var shared: [Entry] { active.prefix(500) + entries.values.filter { $0.removed == true }.sorted(by: Self.wins) }

    func contains(_ id: String) -> Bool { entries[id].map { $0.removed != true } ?? false }

    mutating func add(_ item: MetaItem, at now: Date = Date()) {
        entries[item.id] = Entry(item: item.forList, changed: time(after: item.id, now))
    }

    mutating func remove(_ id: String, at now: Date = Date()) {
        guard let e = entries[id] else { return }
        entries[id] = Entry(item: MetaItem(id: id, type: e.item.type, name: ""), changed: time(after: id, now), removed: true)
        prune(now: now)
    }

    /// Ten istý titul pod iným ID; miesto v zozname mu ostane.
    mutating func replace(_ id: String, with item: MetaItem, at now: Date = Date()) {
        guard contains(id), let old = entries[id] else { return }
        if !contains(item.id) {
            entries[item.id] = Entry(item: item.forList, changed: max(old.changed, (entries[item.id]?.changed ?? .distantPast).addingTimeInterval(0.001)))
        }
        remove(id, at: now)
    }

    mutating func merge(_ other: SyncedList, now: Date = Date()) {
        other.entries.values.forEach { put($0) }
        prune(now: now)
    }

    /// Úpravy zo staršej verzie appky, ktorá posiela len celý zoznam: čo pribudlo a čo zmizlo oproti
    /// `base`, teda tomu, čo od nás dostala naposledy.
    mutating func applyLegacyEdits(_ list: [MetaItem], base: Set<String>, at now: Date = Date()) {
        let ids = Set(list.map(\.id))
        for (i, m) in list.reversed().enumerated() where !base.contains(m.id) && !contains(m.id) {
            add(m, at: now.addingTimeInterval(Double(i) / 1000))
        }
        for id in base.subtracting(ids) where contains(id) {
            // Čerstvo pridaný titul druhé zariadenie ešte nemuselo vidieť, takže ho ani nemohlo odstrániť.
            if let e = entries[id], now.timeIntervalSince(e.changed) > 600 { remove(id, at: now) }
        }
    }

    // MARK: Zlučovanie

    private mutating func put(_ e: Entry) {
        if let mine = entries[e.item.id], !Self.wins(e, over: mine) { return }
        entries[e.item.id] = e
    }

    /// Platí novšia zmena. Zhoda sa rozhoduje podľa obsahu, aby obe zariadenia vybrali to isté.
    private static func wins(_ a: Entry, over b: Entry) -> Bool {
        if a.changed != b.changed { return a.changed > b.changed }
        if (a.removed == true) != (b.removed == true) { return b.removed == true }
        func key(_ e: Entry) -> String { [e.item.id, e.item.name, e.item.poster ?? "", e.item.releaseInfo ?? ""].joined(separator: "\n") }
        return key(a) < key(b)
    }

    /// Hodiny zariadení sa môžu líšiť; nová zmena musí byť vždy novšia než tá predošlá.
    private func time(after id: String, _ now: Date) -> Date {
        max(now, (entries[id]?.changed ?? .distantPast).addingTimeInterval(0.001))
    }

    /// Odstránené sa pamätajú pol roka, najviac 300.
    private mutating func prune(now: Date) {
        let old = entries.values.filter { $0.removed == true }.sorted(by: Self.wins)
        for (i, e) in old.enumerated() where i >= 300 || now.timeIntervalSince(e.changed) > 180 * 86_400 {
            entries[e.item.id] = nil
        }
    }
}

extension MetaItem {
    /// Do zoznamu sa ukladá len to, čo treba na plagát a na hľadanie zdrojov.
    var forList: MetaItem {
        var m = MetaItem(id: id, type: type, name: name, poster: poster)
        m.releaseInfo = releaseInfo
        return m
    }
}

/// Celá história by na Apple TV časom prekročila 1 MB, pri ktorom systém appku ukončí.
enum History {
    /// Toľko najnovších záznamov ostáva vždy celých.
    static let full = 300
    static let trigger = 400
    static let limit = 600

    /// nil = netreba nič robiť. Inak záznamy, ktoré ostanú celé, a dopozerané videá (od najstaršieho),
    /// z ktorých stačí fajka. Rozpozerané tituly a posledná časť každého seriálu ostávajú.
    static func compact(_ all: [String: WatchProgress]) -> (keep: [String: WatchProgress], watched: [String])? {
        guard all.count > trigger else { return nil }
        var keep: [String: WatchProgress] = [:]
        var watched: [String] = []
        var titles = Set<String>()
        for (i, p) in all.values.sorted(by: { $0.updated > $1.updated }).enumerated() {
            let isLatest = titles.insert(p.metaId).inserted
            if i < full || keep.count < limit && (!p.isWatched || p.type == "series" && isLatest) {
                keep[p.videoId] = p
            } else if p.isWatched {
                watched.append(p.videoId)
            }
        }
        return keep.count < all.count ? (keep, watched.reversed()) : nil
    }

    /// Voľba a posun titulkov majú zmysel len pri videách, ktoré ešte v histórii sú.
    static func staleKeys(_ keys: [String], keeping ids: Set<String>) -> [String] {
        keys.filter { k in
            ["subtitleChoice.", "subtitleDelay."].contains { k.hasPrefix($0) && !ids.contains(String(k.dropFirst($0.count))) }
        }
    }
}
