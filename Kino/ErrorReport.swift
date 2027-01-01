import Foundation

/// Čo sa pri posledných filmoch dialo, na správu o chybe. Adresy, mená ani heslá sa sem nepíšu a `clean` by ich aj tak vyhodil.
@MainActor
final class PlayLog {
    static let shared = PlayLog()

    struct Line: Codable, Hashable {
        let at: Date
        let text: String
    }

    struct Film: Codable, Hashable {
        let title: String
        var lines: [Line]
    }

    private(set) var films: [Film] = []
    private let key = "playLog.v1"
    /// Zapísané, kým je prehrávač otvorený. Ak to tam je pri štarte, appka skončila počas filmu.
    private let openKey = "playLog.open.v1"

    init() {
        let d = UserDefaults.standard
        films = d.data(forKey: key).flatMap { try? JSONDecoder().decode([Film].self, from: $0) } ?? []
        if d.bool(forKey: openKey) {
            add("Kino sa počas prehrávania zatvorilo (pád alebo zatvorenie appky)")
            d.set(false, forKey: openKey)
        }
    }

    func begin(_ title: String) {
        if films.last?.title != title { films.append(Film(title: title, lines: [])) }
        films = films.suffix(6)
        UserDefaults.standard.set(true, forKey: openKey)
    }

    func end() { UserDefaults.standard.set(false, forKey: openKey) }

    func add(_ text: String, at now: Date = Date()) {
        guard !films.isEmpty else { return }
        films[films.count - 1].lines.append(Line(at: now, text: Self.clean(text)))
        // Začiatok povie, čo sa pustilo, koniec, ako to dopadlo.
        if films[films.count - 1].lines.count > 40 { films[films.count - 1].lines.remove(at: 12) }
        UserDefaults.standard.set(try? JSONEncoder().encode(films), forKey: key)
    }

    private nonisolated static let secrets: [NSRegularExpression] = [
        #"[a-z][a-z0-9+.-]*://\S+"#, #"\b(?:pass(?:word)?|pwd|heslo|login|user(?:name|id)?|wst|token|hash|key|sosac)[=:]\S+"#,
        #"\S+@\S+\.\S+"#, #"\b[0-9a-f]{20,}\b"#,
    ].map { try! NSRegularExpression(pattern: $0, options: .caseInsensitive) }

    nonisolated static func clean(_ text: String) -> String {
        secrets.reduce(text) { t, r in r.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: "…") }
    }
}

/// Správa o chybe z jedného zariadenia. Apple TV schránku nemá, preto ju cez iCloud prevezme iPhone.
struct ErrorReport: Codable, Hashable, Identifiable {
    /// „Apple TV“, „iPhone“
    var device: String
    var date: Date
    var text: String

    var id: String { device }

    private static let prefix = "errorReport.v1."

    /// - Parameter facts: riadky o zariadení a účtoch
    static func text(_ facts: [String], _ films: [PlayLog.Film]) -> String {
        let day = DateFormatter(), time = DateFormatter()
        day.dateFormat = "d. M. H:mm"
        time.dateFormat = "H:mm:ss"
        var out = facts.map(PlayLog.clean)
        for f in films.reversed() {
            out.append("")
            out.append("■ " + f.title + (f.lines.first.map { " · " + day.string(from: $0.at) } ?? ""))
            out += f.lines.map { "  \(time.string(from: $0.at)) \($0.text)" }
        }
        if films.isEmpty { out += ["", "Zatiaľ sa nič neprehrávalo."] }
        return out.joined(separator: "\n")
    }

    func share() {
        // iCloud znesie spolu 1 MB, správa má pár kB.
        guard text.utf8.count < 60_000, let data = try? JSONEncoder().encode(self) else { return }
        NSUbiquitousKeyValueStore.default.set(data, forKey: Self.prefix + device)
        NSUbiquitousKeyValueStore.default.synchronize()
    }

    /// Správy z ostatných zariadení.
    static func received(except mine: String) -> [ErrorReport] {
        ["Apple TV", "iPhone", "iPad"].filter { $0 != mine }.compactMap { d in
            NSUbiquitousKeyValueStore.default.data(forKey: prefix + d).flatMap { try? JSONDecoder().decode(ErrorReport.self, from: $0) }
        }
    }
}
