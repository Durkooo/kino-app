import Foundation

/// Ktoré zoznamy sú na Domove a v akom poradí. Platí na všetkých zariadeniach, rozhoduje posledná zmena.
struct HomeLayout: Codable, Hashable {
    /// Prázdne = tak, ako ich dávajú addony.
    private(set) var order: [String] = []
    private(set) var hidden: [String] = []
    private(set) var changed = Date.distantPast
    /// Filmy, ktoré už boli pozreté, sa na Domove neukazujú. Pribudlo neskôr, preto voliteľné.
    private var hidesWatched: Bool?

    var showsWatched: Bool { hidesWatched != true }

    var isOriginal: Bool { order.isEmpty && hidden.isEmpty }

    func isHidden(_ id: String) -> Bool { hidden.contains(id) }

    /// Zoznam, ktorý pribudol neskôr, ide na koniec.
    func sorted(_ all: [CatalogSource]) -> [CatalogSource] {
        guard !order.isEmpty else { return all }
        let place = Dictionary(order.enumerated().map { ($1, $0) }) { a, _ in a }
        return all.enumerated().sorted { (place[$0.element.id] ?? .max, $0.offset) < (place[$1.element.id] ?? .max, $1.offset) }.map(\.element)
    }

    mutating func setHidden(_ id: String, _ isHidden: Bool) {
        hidden.removeAll { $0 == id }
        if isHidden { hidden.append(id) }
        touch()
    }

    /// Zoznamy addonu, ktorý tu práve nie je (napr. po odhlásení zo Sosáča), si miesto pamätajú ďalej.
    mutating func setOrder(_ ids: [String]) {
        let shown = Set(ids)
        order = ids + order.filter { !shown.contains($0) }
        touch()
    }

    mutating func setShowsWatched(_ shows: Bool) {
        hidesWatched = !shows
        touch()
    }

    /// Len poradie a skryté zoznamy, pozretých filmov sa netýka.
    mutating func reset() {
        order = []
        hidden = []
        touch()
    }

    /// Hodiny zariadení sa môžu líšiť; nová zmena musí byť vždy novšia než tá predošlá.
    private mutating func touch() { changed = max(Date(), changed.addingTimeInterval(0.001)) }
}
