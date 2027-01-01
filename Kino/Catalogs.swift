import Foundation

/// Katalóg jedného addonu, napr. „Populární filmy“ zo Sosáča.
struct CatalogSource: Identifiable, Hashable {
    let addon: InstalledAddon
    let catalog: CatalogDecl

    var id: String { "\(addon.id)/\(catalog.type)/\(catalog.id)" }
    var title: String { "\(catalog.name ?? catalog.id) · \(typeLabel(catalog.type))" }
}

/// Jedna strana katalógu.
struct CatalogPage: Hashable {
    var items: [MetaItem]
    /// Koľko titulov addon poslal, aj s opakovanými.
    var count: Int

    /// Odkiaľ žiadať ďalšiu stranu. Sosáč má strany po 100, no na niektorých pár titulov chýba;
    /// podľa prijatých by poslal tú istú stranu znova.
    func next(after skip: Int) -> Int { skip + (count >= 90 && count < 100 ? 100 : count) }

    /// Každý titul raz. Katalógy epizód majú záznam na každú časť, seriál v nich stačí ukázať raz.
    static func unique(_ items: [MetaItem], seen: inout Set<String>) -> [MetaItem] {
        items.filter { i in
            guard seen.insert(i.id).inserted else { return false }
            let p = SourceBridge.parse(i.name)
            guard !i.id.hasPrefix("tt"), i.type == "series", let year = p.year else { return true }
            return seen.insert("\(p.titles.map(SourceBridge.normalize).joined(separator: "|")) \(year)").inserted
        }
    }
}

struct CatalogRow: Identifiable, Hashable {
    let id: String
    let title: String
    var items: [MetaItem]
    /// Odkiaľ riadok je; bez toho sa celý zoznam otvoriť nedá.
    var source: CatalogSource?
    /// Od koľkého titulu pokračuje druhá strana.
    var next = 0
    /// Na poradí záleží, tituly sa číslujú.
    var isOrdered = false
}

/// Riadky „Katalógy addonov“ na Domove. Pribúdajú zhora nadol, ako addony odpovedajú.
@MainActor
final class CatalogRowsModel: ObservableObject {
    private struct Answer {
        /// nil = katalóg je prázdny alebo addon neodpovedal.
        var row: CatalogRow?
        var at: Date
    }

    @Published private var answers: [String: Answer] = [:]

    func rows(_ sources: [CatalogSource]) -> [CatalogRow] {
        sources.prefix { answers[$0.id] != nil }.compactMap { answers[$0.id]?.row }
    }

    func isLoading(_ sources: [CatalogSource]) -> Bool { sources.contains { answers[$0.id] == nil } }

    /// Najviac štyri otázky naraz. Čo je načítané, sa obnoví až po troch hodinách.
    func load(_ sources: [CatalogSource], now: Date = Date()) async {
        var waiting = sources.filter { s in answers[s.id].map { now.timeIntervalSince($0.at) > 3 * 3600 } ?? true }[...]
        await withTaskGroup(of: (CatalogSource, CatalogPage?).self) { group in
            func page(_ s: CatalogSource) -> @Sendable () async -> (CatalogSource, CatalogPage?) {
                { (s, await withDeadline(seconds: 20) { try? await AddonClient.page(s.addon, s.catalog) } ?? nil) }
            }
            for s in waiting.prefix(4) { group.addTask(operation: page(s)) }
            waiting = waiting.dropFirst(4)
            while let (s, found) = await group.next() {
                if Task.isCancelled { return }
                if let found {
                    let row = CatalogRow(id: s.id, title: s.title, items: found.items, source: s, next: found.next(after: 0))
                    answers[s.id] = Answer(row: found.items.isEmpty ? nil : row, at: now)
                } else {
                    // Po chybe ostane, čo už na obrazovke je, a nabudúce sa skúsi znova.
                    answers[s.id] = Answer(row: answers[s.id]?.row, at: .distantPast)
                }
                if let s = waiting.popFirst() { group.addTask(operation: page(s)) }
            }
        }
    }
}

/// Celý zoznam jedného katalógu, strany sa načítavajú pri rolovaní.
@MainActor
final class CatalogListModel: ObservableObject {
    @Published private(set) var items: [MetaItem] = []
    @Published private(set) var loading = false
    @Published private(set) var failed = false

    private let source: CatalogSource?
    private var seen = Set<String>()
    private var skip: Int
    private var ended: Bool

    init(_ row: CatalogRow) {
        source = row.source
        skip = row.next
        ended = row.source == nil || row.next == 0
        items = CatalogPage.unique(row.items, seen: &seen)
    }

    func loadMoreIfNeeded(current item: MetaItem) {
        guard !failed, items.suffix(12).contains(where: { $0.id == item.id }) else { return }
        Task { await loadMore() }
    }

    /// Katalóg bez strán pošle znova to isté, takže nič nepribudne a zoznam sa skončí.
    func loadMore() async {
        guard let source, !loading, !ended else { return }
        loading = true
        failed = false
        defer { loading = false }
        // V katalógu epizód môže celá strana patriť seriálom, ktoré už v zozname sú.
        for _ in 0..<5 where !ended {
            guard let page = try? await AddonClient.page(source.addon, source.catalog, skip: skip) else {
                failed = true
                return
            }
            let known = seen
            let fresh = CatalogPage.unique(page.items, seen: &seen)
            ended = page.items.allSatisfy { known.contains($0.id) } || page.next(after: skip) == skip
            skip = page.next(after: skip)
            items += fresh
            if fresh.count >= 6 { return }
        }
    }
}
