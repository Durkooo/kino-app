import Foundation

/// Patrí súbor k hľadanému titulu? Addony posielajú aj iné diely a filmy, ktoré sa len podobne volajú.
enum TitleMatch: Int, Comparable {
    case right, unsure, other

    static func < (a: TitleMatch, b: TitleMatch) -> Bool { a.rawValue < b.rawValue }
}

// MARK: - Slová

struct TitleWord {
    /// Bez diakritiky, malými písmenami. Rímske čísla a číslovky sú číslice: „II“ aj „druhá“ = „2“.
    let text: [UInt8]
    /// 1 až 99, môže to byť poradové číslo dielu.
    let number: Int?
    /// Číslica, rímske číslo alebo číslovka pri slove „časť“. Samotné „dva“ môže byť obyčajné slovo.
    let sure: Bool
    /// Číslo stojí pri slove „časť“, „diel“, „vol.“…
    let byPart: Bool
    /// Rok, jazyk alebo technický údaj: v názve súboru sa tu končí názov filmu.
    let stop: Bool
    let year: Int?
}

enum TitleText {
    private static let articles: Set<String> = ["the", "a", "an", "and"]
    private static let partWords: Set<String> = [
        "part", "pt", "chapter", "kapitola", "cast", "casti", "dil", "dilu", "diel", "dielu", "vol", "volume", "epizoda", "episode", "ep",
    ]
    private static let romans = ["ii": 2, "iii": 3, "iv": 4, "vi": 6, "vii": 7, "viii": 8, "ix": 9, "xi": 11, "xii": 12, "xiii": 13]
    /// Jedno písmeno je číslom len na konci názvu alebo pri slove „časť“ („Rocky V“, nie „V hlave“).
    private static let loneRomans = ["i": 1, "v": 5, "x": 10]
    private static let numerals: [String: Int] = {
        let lists: [Int: String] = [
            1: "one first prvni prva prvy prve jedna", 2: "two second druhy druha druhe dva dve", 3: "three third treti tretia tretie tri",
            4: "four fourth ctvrty ctvrta ctvrte stvrty stvrta stvrte ctyri styri", 5: "five fifth paty pata pate piaty piata piate pet",
            6: "six sixth sesty sesta seste siesty siesta sieste sest", 7: "seven seventh sedmy sedma sedme siedmy siedma siedme sedm sedem",
            8: "eight eighth osmy osma osme osm osem", 9: "nine ninth devaty devata devate deviaty deviata deviate devet",
            10: "tenth desaty desata desate desiaty desiata desiate deset", 11: "eleven", 12: "twelve dvanact dvanast", 13: "thirteen trinact trinast",
        ]
        return Dictionary(uniqueKeysWithValues: lists.flatMap { n, words in words.split(separator: " ").map { (String($0), n) } })
    }()

    /// - Parameter segments: časti názvu oddelené dvojbodkou, pomlčkou a pod.; súbor má jedinú.
    static func words(_ segments: [[String]]) -> [[TitleWord]] {
        segments.map { segment in
            // „A“ v „M*A*S*H“ nie je člen.
            func isInitial(_ i: Int) -> Bool { segment.indices.contains(i) && segment[i].count == 1 && segment[i].allSatisfy(\.isLetter) }
            let kept = segment.indices.filter { i in
                !articles.contains(segment[i].lowercased()) || isInitial(i) && (isInitial(i - 1) || isInitial(i + 1))
            }.map { segment[$0] }
            let tokens = kept.isEmpty ? segment : kept
            let low = tokens.map { $0.lowercased() }
            let values = low.map { t in
                (t.count <= 2 ? Int(t) : nil).flatMap { $0 > 0 ? $0 : nil } ?? romans[t] ?? loneRomans[t] ?? numerals[t]
            }
            let isPart = low.indices.map { i in
                partWords.contains(low[i]) && (i > 0 && values[i - 1] != nil || i + 1 < low.count && values[i + 1] != nil)
            }
            let stops = tokens.map(isStop)
            return tokens.indices.compactMap { i -> TitleWord? in
                guard !isPart[i] else { return nil }
                let t = low[i]
                let byPart = i > 0 && isPart[i - 1] || i + 1 < low.count && isPart[i + 1]
                let isLast = i + 1 == low.count || stops[i + 1]
                let written = Int(t) != nil || romans[t] != nil
                let number = loneRomans[t] == nil || byPart || i > 0 && isLast ? values[i] : nil
                return TitleWord(text: Array((number.map(String.init) ?? t).utf8), number: number, sure: number != nil && (written || byPart),
                                 byPart: number != nil && byPart, stop: stops[i] && number == nil, year: ReleaseName.isYear(t) ? Int(t) : nil)
            }
        }
    }

    /// Slová textu bez diakritiky; zlepené časti oddelené: „Story5CZ“, „5CZ“, „2026CZ“, „13th“. „F9“ či „1080p“ ostáva.
    static func tokens(_ text: String) -> [String] { ReleaseName.tokens(text).flatMap(pieces) }

    private static func pieces(_ t: String) -> [String] {
        guard t.contains(where: \.isNumber), t.contains(where: \.isLetter), !isStop(t) else { return [t] }
        let head = t.prefix { $0.isNumber }, rest = t[head.endIndex...]
        if !head.isEmpty, !rest.contains(where: \.isNumber) {
            if head.count <= 2, ["st", "nd", "rd", "th"].contains(rest.lowercased()) { return [String(head)] }
            if head.count <= 2 || ReleaseName.isYear(String(head)), isStop(String(rest)) { return [String(head), String(rest)] }
        }
        let word = t.prefix { $0.isLetter }, digits = t[word.endIndex...].prefix { $0.isNumber }, tail = t[digits.endIndex...]
        if digits.count <= 2 || ReleaseName.isYear(String(digits)), word.count >= 3 || partWords.contains(word.lowercased()),
           tail.isEmpty || isStop(String(tail)) { return [word, digits, tail].filter { !$0.isEmpty }.map { String($0) } }
        return [t]
    }

    // MARK: Koniec názvu v súbore

    private static let technical = try! NSRegularExpression(pattern:
        #"^(?:\d{3,4}[pi]\w*|[xh]26[45]\w*|\d{1,2}(?:bit|ch|fps)|\d+(?:[gm]i?b|[km]bps)|e?ac3\w*|dts\w*|aac\w*|ddp?\d*|truehd|atmos|flac|mp[34]|avc|av1|hevc|xvid|divx|(?:web|hd|dvd|bd|br|tv|sat|vhs|vod|cam|ts|kino|blu|bluray)(?:rip|dl|tv|scr|cam|ts)?|(?:bd)?remux|brip|uhd|hdr\d*|sdr|dv|[23]d|h?sbs|hou|cd\d|dvd\d|v\d|\d?x(?:cz|sk|en)\w*)$"#)

    static func isStop(_ token: String) -> Bool {
        let low = token.lowercased()
        return ReleaseName.isMarker(low) || LangDetector.isMark(token)
            || technical.firstMatch(in: low, range: NSRange(low.startIndex..., in: low)) != nil
    }

    static func fold(_ s: String) -> String { s.folding(options: .diacriticInsensitive, locale: nil) }
}

// MARK: - Hľadaný názov

/// Jeden z názvov titulu: „Toy Story 5: Príbeh hračiek“ → séria „toy story“, číslo 5, podnázov „pribeh hraciek“.
struct TitleName {
    /// Všetky slová za sebou aj s číslom. Bez medzier, aby sa „Spider-Man“ rovnalo „Spiderman“.
    let full: [UInt8]
    let bare: [UInt8]
    let head: [UInt8]?
    let sub: [UInt8]?
    let number: Int?
    /// Bez poradového čísla.
    let words: [[UInt8]]
    /// Slová pred poradovým číslom; bez čísla všetky.
    let prefix: [[UInt8]]

    private static let separator = try! NSRegularExpression(pattern: #"\s*[:|()\[\]!?–—]\s*|\s+-\s+"#)

    init?(_ name: String) {
        let text = TitleText.fold(name)
        let cut = Self.separator.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "\n")
        let segments = TitleText.words(cut.components(separatedBy: "\n").map(TitleText.tokens)).filter { !$0.isEmpty }
        let all = segments.flatMap { $0 }
        guard !all.isEmpty else { return nil }

        // Poradové číslo stojí na konci časti názvu alebo pri slove „časť“, nikdy nie na začiatku („12 opíc“).
        var at: Int?
        var i = 0
        for s in segments {
            for (k, w) in s.enumerated() {
                if i > 0, w.number != nil, k == s.count - 1 || w.byPart { at = i }
                i += 1
            }
        }
        func joined(_ list: ArraySlice<TitleWord>) -> [UInt8]? { list.isEmpty ? nil : Array(list.map(\.text).joined()) }
        full = joined(all[...]) ?? []
        if let at {
            number = all[at].number
            head = joined(all[..<at])
            sub = joined(all[(at + 1)...])
            bare = (head ?? []) + (sub ?? [])
            words = (all[..<at] + all[(at + 1)...]).map(\.text)
            prefix = all[..<at].map(\.text)
        } else {
            let last = segments.count > 1 ? segments[segments.count - 1].count : 0
            number = nil
            head = last > 0 ? joined(all.dropLast(last)) : nil
            sub = last > 0 ? joined(all.suffix(last)) : nil
            bare = full
            words = all.map(\.text)
            prefix = words
        }
    }
}

/// Film alebo seriál, s ktorým sa názov súboru porovnáva.
struct KnownTitle {
    /// Názov série a poradie v nej podľa TMDB: „Avatar“, 2 z 3.
    struct Part: Hashable {
        let name: [UInt8]
        let number: Int
        let count: Int
    }

    let names: [TitleName]
    /// Názvy z iných trhov, napr. „Spider-Man 3“ pre No Way Home. Prebije ich film, ktorý sa tak naozaj volá.
    let aliases: [TitleName]
    /// Zdroje sa v roku môžu líšiť.
    let years: Set<Int>
    /// Počet hodnotení na TMDB: podľa neho sa pozná, či je rovnomenný film dosť známy na to, aby sa plietol.
    let votes: Int
    let parts: [Part]
    fileprivate let numbers: Set<Int>
    fileprivate let vocabulary: Set<[UInt8]>

    init(names: [String], aliases: [String] = [], years: Set<Int> = [], votes: Int = 0, parts: [Part] = [], season: Int? = nil) {
        var seen = Set<[UInt8]>()
        let main = names.compactMap(TitleName.init).filter { seen.insert($0.full).inserted }
        // Samotný názov série patrí prvému filmu, nie jej druhému dielu.
        let series = Set(main.filter { ($0.number ?? 1) > 1 }.compactMap(\.head) + parts.filter { $0.number > 1 }.map(\.name))
        self.names = main
        self.aliases = aliases.compactMap(TitleName.init).filter { !series.contains($0.full) && seen.insert($0.full).inserted }
        self.years = years
        self.votes = votes
        self.parts = parts
        let all = main + self.aliases
        numbers = Set(all.compactMap(\.number) + parts.map(\.number) + [season].compactMap { $0 })
        vocabulary = Set(all.flatMap { $0.words + [$0.full, $0.bare] + [$0.head, $0.sub].compactMap { $0 } })
    }
}

/// Poradie v sérii, ktoré v názve nie je: „Avatar: Cesta vody“ sa medzi súbormi volá „Avatar 2“.
enum TitleSeries {
    /// - Parameter names: názvy všetkých dielov v jednom jazyku, podľa dátumu premiéry.
    static func parts(of index: Int, in names: [TitleName?]) -> [KnownTitle.Part] {
        guard let mine = names[index] else { return [] }
        let starts = names.map { n in Set((n?.prefix.indices ?? 0..<0).map { Array(n!.prefix[...$0].joined()) }) }
        let numbered = names.map { n in n?.number != nil ? Array(n!.prefix.joined()) : nil }

        // Spoločný začiatok názvov: „Harry Potter“. Z dvoch pre tie isté diely platí dlhší.
        var phrases: [[Int]: [UInt8]] = [:]
        let own = mine.prefix.indices.map { Array(mine.prefix[...$0].joined()) }
        for p in numbered.compactMap({ $0 }) + own where p.count >= 3 {
            let members = names.indices.filter { starts[$0].contains(p) }
            if members.count >= 2, (phrases[members]?.count ?? 0) <= p.count { phrases[members] = p }
        }
        return phrases.compactMap { members, p -> KnownTitle.Part? in
            guard numbered[index] != p else { return nil }
            // Čísla v názvoch ostatných dielov prezradia, či sa rátajú len tieto diely, alebo celá séria.
            let given = members.filter { numbered[$0] == p }
            if let at = members.firstIndex(of: index), given.allSatisfy({ members.firstIndex(of: $0)! + 1 == names[$0]!.number }) {
                return KnownTitle.Part(name: p, number: at + 1, count: members.count)
            }
            guard !given.isEmpty, given.allSatisfy({ $0 + 1 == names[$0]!.number }) else { return nil }
            return KnownTitle.Part(name: p, number: index + 1, count: names.count)
        }
    }
}

// MARK: - Názov súboru

struct FileTitle {
    let words: [TitleWord]
    let season: Int?
    let episodes: ClosedRange<Int>?
    /// Ukážka, soundtrack a podobne.
    let clip: String?

    private static let clips: Set<String> = ["trailer", "teaser", "ukazka", "ukazky", "sample", "soundtrack", "ost", "featurette", "gameplay",
                                             "audiokniha", "audiobook", "ebook"]
    /// Slová, ktoré uploaderi pridávajú k názvu a nič nemenia na tom, o aký film ide.
    private static let neutral: Set<[UInt8]> = Set("""
        film filmy movie cely cele novinka novinky premiera novy nova nove new top super hit kvalita kvalite cinema final verze verzia version edice \
        edicia edition extended uncut unrated theatrical directors director cut remastered remaster rezisersky reziserska rozsirena rozsireny \
        prodlouzena prodlouzeny predlzena predlzeny necenzurovana necenzurovany special specialni imax open matte proper repack limited internal \
        original orig vision dolby walt disney disneys pixar marvel marvels dreamworks netflix hbo max amazon amzn nf dsnp paramount universal \
        sony warner lucasfilm illumination nejlepsi najlepsia najlepsi animovany animovana animovane animak rodinny rodinna pohadka rozpravka komedie komedia akcni akcny akcna \
        horor horror thriller triler scifi sci fi fantasy drama dobrodruzny dobrodruzna romanticky romanticka valecny vojnovy historicky western \
        krimi zivotopisny muzikal dokument detsky detska detske rok vyroba by od www com
        """.split(whereSeparator: \.isWhitespace).map { Array($0.utf8) })

    private static func regex(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    private static let fileExtension = regex(#"(?:\.(?:mkv|avi|mp4|m4v|ts|m2ts|mov|wmv|mpe?g|divx|webm|flv|vob|iso|ogm|3gp|rmvb|srt|rar|zip))+\s*$"#)
    private static let copyMark = regex(#"\s*\(\d{1,2}\)\s*$"#)
    /// „5.1“ je zvuk a „1.8 GB“ veľkosť, nie poradové číslo. V „Film.5.1080p“ je päťka naopak číslo.
    private static let noise = regex(#"(?<![\d.,])[1-7][.,][01](?:ch)?(?!\d)|(?<![\d])\d{1,4}(?:[.,]\d{1,2})?\s?(?:gb|gib|mb|mib|kbps|mbps|fps)\b"#)
    private static let episodeMarks = [
        regex(#"(?<![a-z0-9])s(\d{1,2})[ ._-]{0,3}ep?[ ._]?(\d{1,3})(?:(?:[ ._-]{0,2}ep?|-)(\d{1,3}))?(?![0-9pi])"#),
        regex(#"(?<![a-z0-9])(\d{1,2})x(\d{2,3})()(?![0-9])"#),
        regex(#"(?<![a-z0-9])(\d{1,2})\.?\s?(?:serie|seria|sezona|season|rada)[ ._,-]{0,3}(\d{1,3})()\.?\s?(?:dil|diel|epizoda|cast|episode)(?![a-z])"#),
        regex(#"(?<![a-z])(?:serie|seria|sezona|season)[ ._]?(\d{1,2})[ ._,-]{0,3}(?:dil|diel|epizoda|cast|episode|ep)[ ._]?(\d{1,3})()(?!\d)"#),
    ]

    init(_ fileName: String) {
        func without(_ r: NSRegularExpression, _ s: String, _ with: String = "") -> String {
            r.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: with)
        }
        let decoded = fileName.contains("%") ? fileName.removingPercentEncoding ?? fileName : fileName
        var text = without(Self.copyMark, without(Self.fileExtension, TitleText.fold(decoded).replacingOccurrences(of: "_", with: " ")))
        text = without(Self.noise, text, " ")

        var season: Int?
        var episodes: ClosedRange<Int>?
        for r in Self.episodeMarks {
            guard let m = r.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let whole = Range(m.range, in: text) else { continue }
            func number(_ i: Int) -> Int? { Range(m.range(at: i), in: text).flatMap { Int(text[$0]) } }
            guard let s = number(1), let first = number(2) else { continue }
            season = s
            episodes = first...max(first, number(3) ?? first)
            // Za označením časti býva jej názov; meno seriálu je pred ním.
            let before = String(text[..<whole.lowerBound])
            text = before.contains(where: \.isLetter) ? before : String(text[whole.upperBound...])
            break
        }
        self.season = season
        self.episodes = episodes
        let tokens = TitleText.tokens(text)
        clip = tokens.lazy.map { $0.lowercased() }.first(where: Self.clips.contains)
        words = TitleText.words([tokens])[0]
    }

    // MARK: Hľadanie názvu v súbore

    /// Súvislé slová, ktoré spolu dajú hľadaný názov. Poradové číslo medzi nimi môže byť navyše: „Avengers 4 Endgame“.
    fileprivate func find(_ phrase: [UInt8]) -> (at: ClosedRange<Int>, inserted: [Int])? {
        guard !phrase.isEmpty else { return nil }
        for start in words.indices {
            var pos = 0
            var inserted: [Int] = []
            for j in start..<words.count {
                let w = words[j]
                if phrase[pos...].starts(with: w.text) {
                    pos += w.text.count
                    if pos == phrase.count { return (start...j, inserted) }
                } else if j > start, let n = w.number, w.sure {
                    inserted.append(n)
                } else {
                    break
                }
            }
        }
        return nil
    }

    /// Začína sa tým istým miestom aj kratší názov?
    fileprivate func isPrefix(_ name: [UInt8], of r: ClosedRange<Int>) -> Bool {
        find(name).map { $0.inserted.isEmpty && $0.at.lowerBound == r.lowerBound && $0.at.upperBound < r.upperBound } ?? false
    }

    /// Poradové čísla za názvom, po najbližší rok, jazyk alebo technický údaj.
    fileprivate func numbers(after i: Int, byPartOnly: Bool = false) -> [Int] {
        var out: [Int] = []
        for j in words.indices.dropFirst(i + 1) {
            let w = words[j]
            if w.stop { break }
            guard let n = w.number, w.byPart || !byPartOnly else { continue }
            if w.sure || j == i + 1 && (j + 1 == words.count || words[j + 1].stop) { out.append(n) }
        }
        return out
    }

    /// Je pred názvom alebo za ním slovo, ktoré k filmu nepatrí?
    fileprivate func strangers(around r: ClosedRange<Int>, _ known: Set<[UInt8]>) -> (before: Bool, after: Bool) {
        (words[..<r.lowerBound].reversed().prefix { !$0.stop }.contains { Self.isStranger($0, known) },
         words[(r.upperBound + 1)...].prefix { !$0.stop }.contains { Self.isStranger($0, known) })
    }

    /// To isté kdekoľvek v názve súboru, aj za rokom.
    fileprivate func hasStrangers(_ known: Set<[UInt8]>) -> Bool { words.contains { !$0.stop && Self.isStranger($0, known) } }

    /// Počet písmen na mieste, kde sa názov našiel.
    fileprivate func length(_ r: ClosedRange<Int>?) -> Int { r.map { words[$0].reduce(0) { $0 + $1.text.count } } ?? 0 }

    fileprivate static func isStranger(_ w: TitleWord, _ known: Set<[UInt8]>) -> Bool {
        !w.sure && w.text.count > 1 && !known.contains(w.text) && !neutral.contains(w.text) && !w.text.allSatisfy { (48...57).contains($0) }
    }

    /// Prvý súvislý úsek pred technickými údajmi (súbor môže začínať aj značkou jazyka).
    fileprivate var title: ArraySlice<TitleWord> { words.drop { $0.stop }.prefix { !$0.stop } }

    fileprivate func years(outside r: ClosedRange<Int>?) -> [Int] {
        words.indices.compactMap { i in r?.contains(i) == true ? nil : words[i].year }
    }
}

// MARK: - Porovnanie

/// Porovnáva súbory s hľadaným titulom.
struct TitleMatcher {
    let wanted: KnownTitle
    /// Iné filmy s podobným názvom (z TMDB).
    var others: [KnownTitle] = []
    var isSeries = false
    var season: Int?
    var episode: Int?
    /// Dĺžka filmu v minútach.
    var runtime: Int?

    /// Od najslabšej zhody po najsilnejšiu. `missing` a `conflict` znamenajú iný diel tej istej série,
    /// `unnumbered` je celý názov aj s podnázvom, len bez čísla: „Sám doma: Ztracen v New Yorku“.
    private enum Fit: Int { case none, partial, missing, conflict, unnumbered, part, exact }

    private struct Found {
        var fit = Fit.none
        var at: ClosedRange<Int>?
        /// Zhodu potvrdilo aj poradové číslo.
        var numbered = false
    }

    /// - Parameter duration: skutočná dĺžka videa v sekundách, ak ju zdroj uvádza.
    func judge(_ fileName: String, size: Double? = nil, duration: Double? = nil) -> TitleMatch {
        let file = FileTitle(fileName)
        // „2012 CZ.avi“: aj samotný rok môže byť názvom filmu.
        guard file.words.contains(where: { !$0.stop }) || wanted.names.contains(where: { file.find($0.full) != nil }) else { return .unsure }
        if isSeries { return judgeEpisode(file) }
        // Do 100 MB sa zmestí ukážka, celý film nie.
        let match = max(judgeFilm(file, size: size), size.map { $0 < 100e6 } ?? false ? .unsure : .right)
        guard let duration, let runtime, runtime > 0 else { return match }
        let part = duration / Double(runtime * 60)
        // Kratší býva jeden z dvoch diskov alebo iný film, dlhší viac filmov spolu. Predĺžené verzie majú do 1,4 násobku.
        if part < 0.8 || part > 1.6 { return .other }
        // Čo sa nedá poznať z názvu, rozhodne presná dĺžka: „Duna SK dabing“ je film z roku 2021, nie z 1984.
        return match == .unsure && abs(part - 1) <= 0.02 && mentions(file) ? .right : match
    }

    /// Týka sa súbor hľadaného titulu? Voľné hľadanie (FastShare) vráti aj také, ktoré majú s názvom spoločné len jedno slovo.
    func mentions(_ fileName: String) -> Bool { mentions(FileTitle(fileName)) }

    private func mentions(_ f: FileTitle) -> Bool {
        let a = best(f, wanted)
        guard a.fit != .none, !isSeries || f.episodes != nil else { return false }
        // „To“ je v kadejakom názve a „F1 2025“ v každom zázname pretekov.
        if f.length(a.at) < 4 { return a.fit != .partial && !f.hasStrangers(wanted.vocabulary) }
        guard a.fit == .partial else { return true }
        // „LEGO Friends“ nie sú Priatelia, ale „Hra o trůny - Rod draka“ je Rod draka. Pri filme ostatné rozhodne rok a dĺžka.
        return isSeries ? (a.at?.count ?? 0) > 1 : isTelling(f, a)
    }

    /// Krátke slovo v dlhšom názve o filme nič nehovorí.
    private func isTelling(_ f: FileTitle, _ a: Found) -> Bool { f.length(a.at) >= 5 }

    private func judgeEpisode(_ f: FileTitle) -> TitleMatch {
        if let s = f.season, let season, s != season { return .other }
        if let e = f.episodes, let episode, !e.contains(episode) { return .other }
        let a = best(f, wanted)
        let years = f.years(outside: a.at)
        // Rok pri časti býva aj rokom série, preto prekáža len starší než celý seriál.
        if let first = wanted.years.min(), years.contains(where: { $0 < first - 1 }) { return .other }
        if a.fit == .exact { return f.season == nil ? .unsure : .right }
        // „Blue Planet III S01E01“ nie je „Blue Planet II“. Bez označenia časti môže byť číslo za názvom jej poradím: „Planet Earth 03“.
        if a.fit == .conflict, f.season != nil { return .other }
        return others.contains { best(f, $0).fit == .exact } ? .other : .unsure
    }

    private func judgeFilm(_ f: FileTitle, size: Double?) -> TitleMatch {
        if f.season != nil { return .other }
        if let c = f.clip, !wanted.vocabulary.contains(Array(c.utf8)), size.map({ $0 < 500e6 }) ?? true { return .other }

        let a = best(f, wanted)
        let years = f.years(outside: a.at)
        let sameYear = !wanted.years.isDisjoint(with: years)
        let wrongYear = !years.isEmpty && !Self.isNear(years, wanted.years)

        func isOther(_ level: Fit = .exact) -> Bool {
            others.contains { o in
                let b = best(f, o)
                guard b.fit.rawValue >= level.rawValue else { return false }
                let y = f.years(outside: b.at)
                return y.isEmpty || Self.isNear(y, o.years)
            }
        }
        switch a.fit {
        case .exact:
            if wrongYear { return a.numbered && !isOther() ? .unsure : .other }
            // „Dannyho parťáci – Ocean's Thirteen“ má český názov prvého dielu, ale číslo tretieho.
            if !a.numbered, wanted.names.contains(where: { $0.number != nil && fit(f, $0, wanted).fit == .conflict }) { return sameYear ? .unsure : .other }
            // Remake: súbor bez roka je skôr ten starší film.
            let isNamesake = years.isEmpty && others.contains { o in
                let b = best(f, o)
                return (b.fit == .exact || b.fit == .part) && (b.numbered && !a.numbered || isOlderNamesake(o) && b.numbered == a.numbered)
            }
            return isNamesake ? .unsure : .right
        case .part:
            if wrongYear { return .other }
            return sameYear || !isOther() ? .right : .other
        case .unnumbered:
            // Podnázov môžu mať diely spoločný: „Toy Story: Příběh hraček“ je prvý z nich.
            if wrongYear || !sameYear && isOther() { return .other }
            return sameYear || !others.isEmpty ? .right : .unsure
        case .conflict:
            return sameYear ? .unsure : .other
        case .missing:
            return sameYear ? .right : .other
        case .partial:
            if wrongYear || isOther(.part) { return .other }
            return sameYear && isTelling(f, a) ? .right : .unsure
        case .none:
            return wrongYear || isOther(.part) ? .other : .unsure
        }
    }

    private func isOlderNamesake(_ o: KnownTitle) -> Bool {
        guard let mine = wanted.years.min(), let his = o.years.max(), his < mine - 1 else { return false }
        return o.votes * 10 >= wanted.votes && o.votes > 0
    }

    /// Najviac o rok vedľa; neznámy rok neprekáža.
    private static func isNear(_ years: [Int], _ known: Set<Int>) -> Bool {
        known.isEmpty || years.contains { y in known.contains { abs($0 - y) <= 1 } }
    }

    // MARK: Zhoda s jedným titulom

    private func best(_ f: FileTitle, _ t: KnownTitle) -> Found {
        var out = Found()
        for n in t.names {
            let r = fit(f, n, t)
            if r.fit.rawValue > out.fit.rawValue { out = r }
            if out.fit == .exact { return out }
        }
        for var r in t.aliases.map({ fit(f, $0, t) }) + t.parts.map({ fit(f, $0, t) }) {
            if r.fit == .exact { r.fit = .part }
            if r.fit.rawValue > out.fit.rawValue { out = r }
        }
        return out
    }

    private func fit(_ f: FileTitle, _ n: TitleName, _ t: KnownTitle) -> Found {
        // Cudzie slovo navyše môže znamenať iný film; za poradovým číslom je to už len popis.
        func whole(_ r: ClosedRange<Int>, numbered: Bool) -> Found {
            let s = f.strangers(around: r, t.vocabulary)
            return Found(fit: !s.before && (numbered || !s.after) ? .exact : .partial, at: r, numbered: numbered)
        }

        if let r = f.find(n.full) {
            if let number = n.number {
                if let extra = f.numbers(after: r.at.upperBound, byPartOnly: true).first, extra != number { return Found(fit: .conflict, at: r.at) }
                return whole(r.at, numbered: true)
            }
            var next = f.numbers(after: r.at.upperBound).first
            // „Toy Story 2 Příběh hraček“ nie je „Toy Story: Příběh hraček“, ale „Avengers 4 Endgame“ je „Avengers: Endgame“.
            if next == nil, !r.inserted.isEmpty, t.names.contains(where: { f.isPrefix($0.full, of: r.at) }) { next = r.inserted.first }
            if let next, next != 1, !t.numbers.contains(next) { return Found(fit: .conflict, at: r.at) }
            return whole(r.at, numbered: next.map(t.numbers.contains) ?? false)
        }

        if let number = n.number {
            let bare = f.find(n.bare)
            if let r = bare ?? n.head.flatMap(f.find) {
                let after = f.numbers(after: r.at.upperBound)
                if number == 1 { return (after.first ?? 1) == 1 ? whole(r.at, numbered: !after.isEmpty) : Found(fit: .conflict, at: r.at) }
                if after.first == number || r.inserted.contains(number) { return whole(r.at, numbered: true) }
                if after.isEmpty {
                    let hasSubtitle = bare != nil && n.head != nil && n.sub != nil
                    return Found(fit: !r.inserted.isEmpty ? .partial : hasSubtitle ? .unnumbered : .missing, at: r.at)
                }
                return Found(fit: .conflict, at: r.at)
            }
            if let sub = n.sub, sub.count >= 6, let r = f.find(sub) {
                let after = f.numbers(after: r.at.upperBound)
                if after.contains(number) { return whole(r.at, numbered: true) }
                return Found(fit: after.isEmpty ? .partial : .conflict, at: r.at)
            }
        }

        // Chýba len málo podstatné slovo: „Pán prsteňov Spoločenstvo“.
        let title = f.title
        if !title.isEmpty, !title.contains(where: { FileTitle.isStranger($0, Set(n.words)) }) {
            let used = Set(title.map(\.text)), all = Set(n.words)
            let numbers = title.filter(\.sure).compactMap(\.number)
            let covered = Double(all.intersection(used).joined().count) / Double(max(all.joined().count, 1))
            if covered >= 0.5, n.number.map({ $0 == 1 ? numbers.isEmpty : numbers.contains($0) }) ?? numbers.allSatisfy({ t.numbers.contains($0) }) {
                return Found(fit: covered >= 0.75 ? .exact : .partial, at: title.startIndex...(title.endIndex - 1), numbered: !numbers.isEmpty)
            }
        }
        if n.number == nil, let r = n.head.flatMap(f.find) ?? n.sub.flatMap({ $0.count >= 8 ? f.find($0) : nil }) {
            return Found(fit: .partial, at: r.at)
        }
        return Found()
    }

    /// „Avatar 2“: číslo nie je v názve filmu, vyplýva z poradia v sérii.
    private func fit(_ f: FileTitle, _ p: KnownTitle.Part, _ t: KnownTitle) -> Found {
        guard let r = f.find(p.name) else { return Found() }
        let s = f.strangers(around: r.at, t.vocabulary)
        guard !s.before else { return Found(fit: .partial, at: r.at) }
        // „Jurský svět 4“ nie je štvrtý z filmov, ktoré sa začínajú slovom „Jurský“.
        let adjacent = r.at.upperBound + 1 < f.words.count && f.words[r.at.upperBound + 1].number == p.number
        let fit: Fit
        switch f.numbers(after: r.at.upperBound).first {
        case p.number?: fit = adjacent && (p.number > 1 || !s.after) ? .part : .partial
        case let n?: fit = n <= p.count ? .conflict : .partial
        case nil: fit = s.after ? .partial : p.number == 1 ? .part : .missing
        }
        return Found(fit: fit, at: r.at, numbered: fit == .part && p.number > 1)
    }
}
