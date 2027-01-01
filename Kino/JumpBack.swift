import Foundation

/// „Späť na 1:12:30“: miesto, z ktorého sa odskočilo inam.
struct JumpBack: Equatable {
    /// Kratší skok sa vráti tlačidlom o 10 s.
    static let shortest = 60.0
    /// Ako dlho po skoku sa návrat ponúka.
    static let offered = 120.0
    /// Hľadanie správneho miesta býva na viac skokov; platí miesto pred prvým.
    private static let series = 20.0

    private var origin: Double?
    /// O koľko sa odvtedy odskočilo, bez času, ktorý film medzitým prešiel sám.
    private var moved = 0.0
    private var at = Date.distantPast

    mutating func jumped(from: Double, to: Double, now: Date = Date()) {
        // Krátky skok na novom mieste návrat na to pôvodné nezruší.
        let isShort = abs(to - from) < Self.shortest && abs(moved) >= Self.shortest
        if origin == nil || now.timeIntervalSince(at) > (isShort ? Self.offered : Self.series) {
            origin = from
            moved = 0
        }
        moved += to - from
        at = now
    }

    mutating func clear() {
        origin = nil
        moved = 0
    }

    /// Kam sa dá vrátiť; nil = nie je čo ponúknuť.
    func offer(now: Date = Date()) -> Double? {
        guard let origin, origin >= 10, abs(moved) >= Self.shortest, now.timeIntervalSince(at) < Self.offered else { return nil }
        return origin
    }
}
