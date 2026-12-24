import Foundation

/// Titul alebo človek, ktorého si si otvoril z hľadania.
struct RecentSearch: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case movie, series, person }

    /// ID titulu v addone (IMDb) alebo človeka na TMDB.
    var ref: String
    var kind: Kind
    var name: String
    var image: String?
    var caption: String?
    var opened: Date

    var id: String { kind.rawValue + "-" + ref }
}

struct RecentSearches: Codable, Hashable {
    static let limit = 12

    private(set) var items: [RecentSearch] = []
    /// Kedy sa zoznam naposledy vymazal; staršie položky z druhého zariadenia sa už nevrátia.
    private(set) var cleared: Date?

    mutating func add(_ r: RecentSearch) { self = merged(with: RecentSearches(items: [r])) }

    mutating func clear(at now: Date = Date()) { self = RecentSearches(cleared: now) }

    func merged(with o: RecentSearches) -> RecentSearches {
        let cleared = [cleared, o.cleared].compactMap { $0 }.max()
        var newest: [String: RecentSearch] = [:]
        // Zhoda času sa rozhoduje podľa obsahu, aby obe zariadenia vybrali to isté.
        func order(_ r: RecentSearch) -> (Date, String, String, String) { (r.opened, r.name, r.image ?? "", r.caption ?? "") }
        for r in items + o.items where r.opened > cleared ?? .distantPast {
            if let old = newest[r.id], order(old) >= order(r) { continue }
            newest[r.id] = r
        }
        let sorted = newest.values.sorted { ($0.opened, $0.id) > ($1.opened, $1.id) }
        return RecentSearches(items: Array(sorted.prefix(Self.limit)), cleared: cleared)
    }
}

/// „Naposledy hľadané“, spoločné pre iPhone aj telku: čo nájdeš na iPhone, na telke už netreba písať.
@MainActor
final class SearchHistory: ObservableObject {
    @Published private(set) var recent = RecentSearches()

    private let key = "searchRecent.v1"
    private let kvs = NSUbiquitousKeyValueStore.default
    private var observer: NSObjectProtocol?

    init() {
        recent = Self.decode(UserDefaults.standard.data(forKey: key)) ?? RecentSearches()
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.pull() }
        }
        pull()
    }

    func add(_ item: MetaItem, caption: String?) {
        let kind: RecentSearch.Kind = item.type == "series" ? .series : .movie
        add(RecentSearch(ref: item.id, kind: kind, name: item.name, image: item.poster, caption: caption, opened: Date()))
    }

    func add(_ p: Person) {
        add(RecentSearch(ref: String(p.id), kind: .person, name: p.name, image: p.photo, caption: p.role, opened: Date()))
    }

    func clear() {
        recent.clear()
        save(push: true)
    }

    private func add(_ r: RecentSearch) {
        recent.add(r)
        save(push: true)
    }

    private static func decode(_ data: Data?) -> RecentSearches? {
        data.flatMap { try? JSONDecoder().decode(RecentSearches.self, from: $0) }
    }

    private func save(push: Bool) {
        guard let data = try? JSONEncoder().encode(recent) else { return }
        UserDefaults.standard.set(data, forKey: key)
        if push {
            kvs.set(data, forKey: key)
            kvs.synchronize()
        }
    }

    private func pull() {
        let cloud = Self.decode(kvs.data(forKey: key)) ?? RecentSearches()
        let all = recent.merged(with: cloud)
        guard all != recent || all != cloud else { return }
        if all != recent { recent = all }
        // Čo v iCloude chýba, treba doplniť.
        save(push: all != cloud)
    }
}
