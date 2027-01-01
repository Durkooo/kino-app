import Foundation

/// Ktorý zdroj skúsiť, keď aktuálny nejde.
struct SourceFailover {
    static let maxAttempts = 5

    private var tried: Set<String> = []
    private var attempts = 0
    private var failuresByAddon: [String: Int] = [:]

    var exhausted: Bool { attempts >= Self.maxAttempts }

    mutating func failed(id: String, addon: String) {
        attempts += 1
        tried.insert(id)
        failuresByAddon[addon, default: 0] += 1
    }

    /// Vyradí zdroj bez pokusu (napr. príliš veľký súbor).
    mutating func skip(id: String) { tried.insert(id) }

    func isFresh(_ id: String) -> Bool { !tried.contains(id) }

    /// Zdroj chvíľu hral, takže predošlé zlyhania sa už nerátajú do limitu.
    mutating func played() { attempts = 0 }

    /// Najprv rovnaký jazyk ako pri nefunkčnom, potom druhý dabing (aj v SD), až potom ostatné.
    /// Addon, z ktorého zlyhali už dva zdroje, ide na koniec.
    func next(in pool: [RankedStream], after lang: StreamLang) -> RankedStream? {
        func penalty(_ s: RankedStream) -> Int {
            var n = s.quality == VideoQuality.sd ? 2 : 0
            if s.lang != lang { n += lang <= .cz && s.lang <= .cz ? 1 : 4 }
            if (failuresByAddon[s.addonName] ?? 0) >= 2 { n += 10 }
            return n
        }
        var best: (stream: RankedStream, penalty: Int)?
        for s in pool where !tried.contains(s.id) {
            let p = penalty(s)
            if best.map({ p < $0.penalty }) ?? true { best = (s, p) }
        }
        return best?.stream
    }
}
