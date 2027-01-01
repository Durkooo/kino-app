import Foundation

/// „Stihnem do 22:30“: len filmy, ktoré sa dovtedy skončia.
enum TimeLimit {
    /// Kratší film sa nehľadá, TMDB pri takých dĺžku často ani nevie.
    static let shortest = 40
    /// Čas, ktorý medzitým skoro prešiel, už neplatí.
    static func isOver(_ until: Date, now: Date = Date()) -> Bool { minutes(until, now: now) < shortest }

    static func minutes(_ until: Date, now: Date = Date()) -> Int { Int((until.timeIntervalSince(now) / 60).rounded(.down)) }

    /// Každá polhodina od najbližšej hodiny, zhruba do piatich hodín.
    static func choices(now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        let soon = now.addingTimeInterval(3600)
        let minute = calendar.component(.minute, from: soon), second = calendar.component(.second, from: soon)
        let wait = Double((30 - minute % 30) % 30 * 60 - second)
        let first = soon.addingTimeInterval(wait < 0 ? wait + 1800 : wait)
        return (0..<9).map { first.addingTimeInterval(Double($0) * 1800) }
    }

    static func text(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: d)
        return String(format: "%d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// Rozpozerané filmy, ktorých zvyšok sa stihne.
    static func unfinished(_ items: [ResumeItem], until: Date, now: Date = Date()) -> [ResumeItem] {
        items.filter { i in i.target.type == "movie" && i.remaining.map { $0 > 0 && now.addingTimeInterval($0) <= until } ?? false }
    }
}
