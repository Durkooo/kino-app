import Foundation

/// Do kedy platí predplatné a kedy sa to zisťovalo.
struct PlanDates: Codable, Hashable {
    var ends: Date
    var checked: Date

    /// Koľko dní ešte platí, povie účet pri každom prihlásení. Posledný deň a po konci už nie, vtedy ostáva, čo je známe.
    static func next(after old: PlanDates?, days: Int?, now: Date = Date()) -> PlanDates? {
        if let days, days > 0 { return PlanDates(ends: now.addingTimeInterval(Double(days) * 86_400), checked: now) }
        return old.map { PlanDates(ends: $0.ends, checked: now) }
    }
}

/// Predplatné, ktoré čoskoro skončí alebo nedávno skončilo.
struct PlanNotice: Identifiable, Hashable {
    let source: BuiltInSource
    let ends: Date
    /// 0 = dnes, záporné = už neplatí.
    let days: Int

    var id: String { source.rawValue }

    /// Týždeň vopred a týždeň potom; kto si ho nepredĺžil zámerne, tomu by stále zavadzalo.
    init?(_ source: BuiltInSource, _ credit: SourceCredit?, ends: Date?, now: Date = Date()) {
        guard let credit, let ends else { return nil }
        let c = Calendar.current
        let days = c.dateComponents([.day], from: c.startOfDay(for: now), to: c.startOfDay(for: ends)).day ?? 0
        guard (-7...7).contains(days) else { return nil }
        // Kým účet prehráva, predplatné platí, nech je dátum akýkoľvek. Prázdny účet pred koncom znamená zlé heslo.
        guard credit.isEmpty ? days <= 0 : days >= 0 else { return nil }
        self.source = source
        self.ends = ends
        self.days = credit.isEmpty ? min(days, -1) : days
    }

    private var plan: String { source == .sosac ? "Premium na Streamuj.tv" : "VIP na \(source.name)" }
    private var site: String { source == .sosac ? "streamuj.tv" : "webshare.cz" }

    /// „VIP na Webshare končí o 5 dní“
    var title: String { "\(plan) \(when)" }

    /// V Nastaveniach pri zdroji: „predplatné končí zajtra“
    var short: String { "predplatné \(when)" }

    private var when: String {
        switch days {
        case ..<0: return "skončilo"
        case 0: return "končí dnes"
        case 1: return "končí zajtra"
        default: return "končí o " + plural(days, "deň", "dni", "dní")
        }
    }

    var text: String { (days < 0 ? "Filmy odtiaľ teraz nepôjdu." : "Potom filmy odtiaľ nepôjdu.") + " Predĺžite ho na \(site)." }
    /// Na telke za nadpisom.
    var advice: String { "predĺžite ho na \(site)" }

    /// Čo sa pamätá po „Rozumiem“. Posledný deň sa pripomenie ešte raz a po konci tiež.
    var mark: String { "\(NewEpisodes.localDay(ends)) \(days < 0 ? "po" : days <= 1 ? "zajtra" : "skoro")" }
}

/// Kedy film skončí, keď pôjde bez prestávky.
enum EndTime {
    /// „Skončí o 22:40“
    static func text(remaining seconds: Double, now: Date = Date()) -> String? {
        guard seconds.isFinite, seconds >= 60, seconds < 86_400 else { return nil }
        let c = Calendar.current.dateComponents([.hour, .minute], from: now.addingTimeInterval(seconds))
        return "Skončí o \(c.hour ?? 0):" + String(format: "%02d", c.minute ?? 0)
    }
}
