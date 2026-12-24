import Foundation

/// Slovenské tvary podľa počtu: 1 zdroj, 2 zdroje, 5 zdrojov.
func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    "\(n) " + (n == 1 ? one : (2...4).contains(n) ? few : many)
}

/// Časovač spánku. Patrí prehrávaču, takže platí aj po prechode na ďalšiu časť alebo náhradný zdroj.
/// Kontroluje sa len počas prehrávania: ak čas uplynie pri načítavaní, zastaví sa hneď po spustení.
@MainActor
final class SleepTimer: ObservableObject {
    enum Choice: Hashable {
        case minutes(Int)
        case endOfEpisode

        var label: String {
            switch self {
            case .minutes(let m): return "\(m) minút"
            case .endOfEpisode: return "Po tejto časti"
            }
        }
    }

    enum Event { case warning, stop }

    @Published private(set) var choice: Choice?
    private var deadline: Date?
    private var warned = false

    static func options(series: Bool) -> [Choice] {
        [.minutes(15), .minutes(30), .minutes(60), .minutes(90)] + (series ? [.endOfEpisode] : [])
    }

    func set(_ new: Choice?, now: Date = Date()) {
        choice = new
        warned = false
        if case .minutes(let m)? = new { deadline = now.addingTimeInterval(Double(m) * 60) } else { deadline = nil }
    }

    /// `warning` = posledná minúta (raz), `stop` = čas uplynul a časovač sa vypol.
    func check(now: Date = Date()) -> Event? {
        guard let deadline else { return nil }
        let left = deadline.timeIntervalSince(now)
        if left <= 0 {
            set(nil)
            return .stop
        }
        if left <= 60 && !warned {
            warned = true
            return .warning
        }
        return nil
    }

    /// „24 min“, „po časti“ alebo nil, keď je vypnutý.
    func remaining(now: Date = Date()) -> String? {
        if choice == .endOfEpisode { return "po časti" }
        return deadline.map { "\(max(1, Int(($0.timeIntervalSince(now) / 60).rounded(.up)))) min" }
    }
}
