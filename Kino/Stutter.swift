import Foundation

/// Pozná, že sa film seká: zdroj ide, ale pripojenie naň nestačí. Ráta sa v tikoch prehrávača (pol sekundy).
struct StutterWatch {
    /// Po spustení, skoku alebo zmene zvuku sa video načítava vždy. Ráta sa až to, čo príde po troch sekundách obrazu.
    private static let settled = 6
    /// Kratšie zastavenie si človek nevšimne a čas z prehrávača nechodí celkom presne.
    private static let pause = 3
    /// Čas stojí aj vtedy, keď sieť na chvíľu zaspí a obraz ide ďalej zo zásoby. Zásoba má najviac šesť sekúnd.
    private static let reserve = 12
    /// Päť minút.
    private static let window = 600

    private var now = 0
    private var still = 0
    private var counted = false
    private var toSettle = settled
    private var stops: [(at: Int, length: Int)] = []

    mutating func interrupted() {
        toSettle = Self.settled
        still = 0
        counted = false
    }

    /// - Parameter buffering: prehrávač od posledného pohybu ohlásil, že sa mu minula zásoba
    /// - Returns: `true`, keď by pomohol menší súbor: tri zastavenia alebo spolu dvanásť sekúnd čakania za päť minút.
    mutating func tick(moving: Bool, buffering: Bool) -> Bool {
        now += 1
        guard toSettle == 0 else {
            if moving { toSettle -= 1 }
            return false
        }
        if !moving { still += 1 }
        if still >= Self.pause && (buffering || still >= Self.reserve) {
            if counted { stops[stops.count - 1].length = still } else { stops.append((now, still)) }
            counted = true
        }
        if moving {
            still = 0
            counted = false
        }
        stops.removeAll { now - $0.at > Self.window }
        return stops.count >= 3 || stops.reduce(0) { $0 + $1.length } >= 24
    }

    /// Do správy o chybe: „3× za 5 min, spolu 9 s“
    var summary: String { "\(stops.count)× za 5 min, spolu \(stops.reduce(0) { $0 + $1.length } / 2) s" }
}

enum SmallerFile {
    /// Najväčší súbor v rovnakom jazyku, ktorý je citeľne menší než ten, čo sa seká.
    /// Kde veľkosť chýba (Sosáč), rozhodne nižšia kvalita. SD až keď nič iné nie je.
    static func pick(from pool: [RankedStream], lang: StreamLang, size: Double?, quality: Int, isUsable: (RankedStream) -> Bool = { _ in true }) -> RankedStream? {
        var best: (stream: RankedStream, cost: Int)?
        for s in pool where s.lang == lang && isUsable(s) {
            var cost = (s.quality == VideoQuality.sd ? 8 : 0) + (s.isHeavy ? 4 : 0)
            if let size, let mine = s.size {
                guard mine <= size * 0.8 else { continue }
                if mine > size * 0.6 { cost += 2 }
            } else {
                guard s.quality != VideoQuality.unknown, s.quality < quality else { continue }
                cost += 1
            }
            if let b = best, (b.cost, -(b.stream.size ?? 0)) <= (cost, -(s.size ?? 0)) { continue }
            best = (s, cost)
        }
        return best?.stream
    }
}
