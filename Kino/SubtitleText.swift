import Foundation

/// Kde sú titulky. Vo filme, ktorý je užší než obrazovka, sa „Celkom dole“ zmestia do čierneho pásu.
enum SubtitlePlace: Int, CaseIterable, Identifiable {
    case bottom = -1, normal = 0, higher = 1, highest = 2

    static let key = "subtitlePlace"

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .bottom: return "Celkom dole"
        case .normal: return "Normálne"
        case .higher: return "Vyššie"
        case .highest: return "Oveľa vyššie"
        }
    }

    func stepped(by delta: Int) -> SubtitlePlace { Self(rawValue: rawValue + delta) ?? self }

    /// O koľko výšok obrazu sú titulky zo súboru vyššie než obvykle. VLC ich mimo obrazu nekreslí, nižšie je preto len jeho okraj.
    var margin: Double {
        switch self {
        case .bottom: return -0.05
        case .normal: return 0
        case .higher: return 0.09
        case .highest: return 0.2
        }
    }

    static var saved: SubtitlePlace { SubtitlePlace(rawValue: UserDefaults.standard.integer(forKey: key)) ?? .normal }
}

/// Veľkosť textových titulkov. Hodnota je delič výšky obrazu vo VLC (menšie číslo = väčšie písmo).
enum SubtitleSize: Int, CaseIterable, Identifiable {
    case small = 18, medium = 14, large = 10, extraLarge = 8

    static let key = "subtitleSize"
    /// 10 je pôvodná veľkosť VLCKit.
    static let standard = SubtitleSize.large

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .small: return "Malé"
        case .medium: return "Stredné"
        case .large: return "Veľké"
        case .extraLarge: return "Veľmi veľké"
        }
    }

    func stepped(by delta: Int) -> SubtitleSize {
        let all = Self.allCases
        let i = (all.firstIndex(of: self) ?? 0) + delta
        return all[min(max(0, i), all.count - 1)]
    }
}

/// Titulky z internetu na vlastné kreslenie.
struct SubtitleCues: Equatable {
    struct Cue: Equatable {
        var start: Double
        var end: Double
        var text: String
    }

    /// Podľa začiatku.
    private(set) var cues: [Cue]
    /// Najdlhší titulok; ďalej dozadu sa pri hľadaní netreba pozerať.
    private let longest: Double

    init(cues: [Cue]) {
        self.cues = cues.filter { $0.end > $0.start && !$0.text.isEmpty }.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        longest = self.cues.map { $0.end - $0.start }.max() ?? 0
    }

    /// Čo má byť na obrazovke. Titulky, ktoré sa prekrývajú, sú pod sebou.
    func text(at time: Double) -> String? {
        var low = 0, high = cues.count
        while low < high {
            let mid = (low + high) / 2
            if cues[mid].start <= time { low = mid + 1 } else { high = mid }
        }
        var shown: [String] = []
        for c in cues[..<low].reversed() {
            if c.start < time - longest { break }
            if c.end > time && !shown.contains(c.text) { shown.insert(c.text, at: 0) }
        }
        return shown.isEmpty ? nil : shown.joined(separator: "\n")
    }

    // MARK: Čítanie

    /// SRT alebo WebVTT; nil, keď to nie je ani jedno.
    init?(data: Data) {
        guard let text = Self.decode(data) else { return nil }
        var found: [Cue] = []
        var lines: [String] = []
        var time: (start: Double, end: Double)?
        func finish() {
            if let t = time { found.append(Cue(start: t.start, end: t.end, text: Self.clean(lines))) }
            time = nil
            lines = []
        }
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let t = Self.times(line) {
                // Chýbajúci prázdny riadok: číslo ďalšieho titulku ostalo pri predošlom.
                if time != nil, let last = lines.last, Int(last) != nil { lines.removeLast() }
                finish()
                time = t
            } else if line.isEmpty {
                // Prázdny riadok môže byť aj uprostred titulku, ten sa však aj tak končí.
                if !lines.isEmpty { finish() }
            } else if time != nil {
                lines.append(line)
            }
        }
        finish()
        self.init(cues: found)
        if cues.isEmpty { return nil }
    }

    /// „00:01:02,500 --> 00:01:04,000“, vo WebVTT aj bez hodín, s bodkou a s nastaveniami za časom.
    private static func times(_ line: String) -> (start: Double, end: Double)? {
        guard let arrow = line.range(of: "-->") else { return nil }
        let right = line[arrow.upperBound...].trimmingCharacters(in: .whitespaces).components(separatedBy: " ").first ?? ""
        guard let a = seconds(String(line[..<arrow.lowerBound])), let b = seconds(right) else { return nil }
        return (a, b)
    }

    private static func seconds(_ text: String) -> Double? {
        let parts = text.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".").components(separatedBy: ":")
        guard (2...3).contains(parts.count) else { return nil }
        let n = parts.compactMap { Double($0) }
        guard n.count == parts.count, n.allSatisfy({ $0 >= 0 }) else { return nil }
        return n.reduce(0) { $0 * 60 + $1 }
    }

    private static let names = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&nbsp;": " ", "&lrm;": "", "&rlm;": ""]

    /// Bez značiek ako <i> a {\an8}.
    private static func clean(_ lines: [String]) -> String {
        lines.map { l in
            var s = l.replacingOccurrences(of: "<[^<>]{1,80}>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\{[^{}]{1,80}\\}", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\N", with: "\n").replacingOccurrences(of: "\\h", with: " ")
            for (name, char) in names where s.contains(name) { s = s.replacingOccurrences(of: name, with: char) }
            return s.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Staršie slovenské a české titulky nebývajú v UTF-8.
    private static func decode(_ data: Data) -> String? {
        guard !data.isEmpty, data.count < 5_000_000 else { return nil }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16) }
        let plain = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data[...]
        return String(data: plain, encoding: .utf8) ?? String(data: plain, encoding: .windowsCP1250)
    }

    static func load(_ url: URL) async -> SubtitleCues? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        guard let (data, resp) = try? await AddonClient.session.data(for: req),
              (resp as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true else { return nil }
        return SubtitleCues(data: data)
    }
}

/// Čas filmu medzi dvoma hláseniami prehrávača, ktoré prichádzajú asi štyrikrát za sekundu.
struct PlaybackClock {
    private var raw = -1.0
    private var shown = 0.0
    private var last = Date.distantPast
    /// Po skoku prehrávač ešte chvíľu hlási starý čas.
    private var isOld = false

    mutating func jumped() { isOld = true }

    /// - Parameter new: čas, ktorý prehrávač hlási, v sekundách
    mutating func time(_ new: Double, isPlaying: Bool, now: Date = Date()) -> Double? {
        let passed = now.timeIntervalSince(last)
        last = now
        if new != raw {
            // Drobný krok späť je len nepresnosť hlásenia, titulok by kvôli nemu bliklo.
            shown = new < shown && shown - new < 0.2 && !isOld ? shown : new
            raw = new
            isOld = false
        } else if isPlaying {
            // Keď hlásenia dlho neprichádzajú, film stojí.
            shown = min(shown + min(max(passed, 0), 0.5), raw + 1.5)
        }
        return isOld || raw < 0 ? nil : shown
    }
}

/// Miesto a veľkosť titulkov, ktoré kreslí Kino. Veľkosť je rovnaká, akú dáva VLC: diel výšky obrazu.
struct SubtitleLayout: Equatable {
    let font: CGFloat
    /// Od spodku obrazovky po spodok textu, alebo od vrchu po jeho začiatok, keď sa zmestí celý pod obraz.
    let edge: CGFloat
    let isBelowPicture: Bool

    /// - Parameter video: rozmery filmu; kým nie sú známe, platí celá obrazovka
    init(screen: CGSize, video: CGSize, place: SubtitlePlace, size: SubtitleSize) {
        let scale = video.width > 0 && video.height > 0 ? min(screen.width / video.width, screen.height / video.height) : 0
        let picture = scale > 0 ? video.height * scale : screen.height
        let bar = (screen.height - picture) / 2
        font = picture / CGFloat(size.rawValue)
        // Dva riadky textu a medzera pod obrazom.
        let fits = bar >= font * 2.5 + picture * 0.02
        isBelowPicture = place == .bottom && fits
        switch place {
        case .bottom: edge = fits ? screen.height - bar + picture * 0.02 : max(screen.height * 0.025, 8)
        case .normal: edge = bar + picture * 0.055
        case .higher: edge = bar + picture * 0.145
        case .highest: edge = bar + picture * 0.255
        }
    }
}
