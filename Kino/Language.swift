import Foundation

/// Jazyk zvuku zdroja. Poradie = priorita v zozname (SK, potom CZ, potom EN).
enum StreamLang: Int, Comparable {
    case sk = 0, cz = 1, en = 2, unknown = 3, other = 9

    static func < (a: StreamLang, b: StreamLang) -> Bool { a.rawValue < b.rawValue }

    var badge: String {
        switch self {
        case .sk: return "SK"
        case .cz: return "CZ"
        case .en: return "EN"
        default: return "?"
        }
    }

    /// Pri anglickom (alebo neoznačenom) zvuku hľadáme slovenské, inak české titulky.
    var wantsSubtitles: Bool { self == .en || self == .unknown }
}

enum LangDetector {
    private enum Found { case sk, cz, en, other }

    /// Zmienky o titulkoch („CZ titulky“, „titulky CZ/SK“, „EN subs“, „CZ forced“) nie sú jazykom zvuku.
    /// „EN titulky CZ“ je anglický zvuk s českými titulkami, preto sa EN berie len vtedy, keď za ním CZ/SK nenasleduje.
    private static let subtitlePhrase: NSRegularExpression = {
        let word = #"(?:titulk\w*|titl|tit|subs?|subtitles?)"#
        let gap = #"[\s.:+-]*"#
        let ours = #"(?:cz|sk|cs|czech|slovak|cesk\w*|slovensk\w*)"#
        // Aj „SK a CZ titulky“.
        let list = ours + #"(?:(?:\s*[/,+&]\s*|[\s.]+(?:a|i|and)[\s.]+)"# + ours + #"\b)*"#
        let english = #"(?:en|eng|english|anglick\w*)"#
        let parts = [
            word + gap + list,
            list + gap + #"(?:forced|vynut\w*|vynuc\w*)?"# + gap + word,
            #"(?:cz|sk|cs)"# + gap + "forced",
            english + gap + word + #"\b(?!"# + gap + ours + #"\b)"#,
            word + gap + english,
        ]
        return try! NSRegularExpression(pattern: #"\b(?:"# + parts.joined(separator: "|") + #")\b"#, options: [.caseInsensitive])
    }()

    private static let skWords: Set<String> = ["slovak", "slovensky", "slovencina", "slovenska", "slovenske", "slk", "svk"]
    private static let czWords: Set<String> = ["czech", "cesky", "cestina", "ceska", "ceske", "cze"]
    private static let enWords: Set<String> = ["english", "anglicky", "eng"]
    private static let otherWords: Set<String> = [
        "german", "deutsch", "french", "francais", "russian", "polish", "polski", "hungarian", "magyar",
        "spanish", "espanol", "italian", "italiano", "japanese", "korean", "hindi", "tamil", "telugu",
        "turkish", "portuguese", "dutch", "ukrainian", "arabic", "chinese", "thai", "hebrew", "greek",
        "romanian", "bulgarian", "croatian", "serbian", "swedish", "norwegian", "danish", "finnish",
    ]
    // Tieto skratky berieme len VEĽKÝMI písmenami (inak by sme zhodili „it“, „de“, „ces“ v názvoch).
    private static let skCodes: Set<String> = ["SLO"]
    private static let czCodes: Set<String> = ["CS", "CES"]
    private static let otherCodes: Set<String> = [
        "DE", "FR", "RU", "PL", "HU", "ES", "JP", "KR", "NL", "GER", "FRE", "FRA", "RUS", "POL", "HUN",
        "SPA", "ITA", "JPN", "KOR", "HIN", "TUR", "POR", "UKR", "TAM", "TEL", "CHI", "ARA",
    ]

    /// CZ a SK akokoľvek napísané, aj zlepené: „cz“, „Sk“, „CZSK“, „czdab“, „SKdabing“, „CZ5.1“.
    private static let gluedCodes = try! NSRegularExpression(
        pattern: #"^((?:cz|sk|en)+)(?:dabing|dabbing|dab|dubbing|dub|audio|zvuk|titulk\w*|titl|tit|subs?|forced|[257][01]?)?$"#)
    /// „dabing“ bez uvedeného jazyka je na našich úložiskách český alebo slovenský.
    private static let dubbed = try! NSRegularExpression(
        pattern: #"(?<!\bbez )\b(?:dabing|dabovan\w*|dab)\b"#, options: [.caseInsensitive])
    /// Adresy stránok: „webshare.cz“ nie je český zvuk. V názve súboru (viac bodiek) je „.cz.“ naopak jazyk.
    private static let website = try! NSRegularExpression(
        pattern: #"(?:https?://|www\.)\S+|(?<![\w.-])(?=[\w-]*[a-z])[\w-]+\.(?:cz|sk|com|net|org|eu|to|tv|info)(?![\w-]|\.\w)|\b(?:webshare|csfd|titulky|sosac|fastshare|uloz|ulozto|sktorrent|cztorrent)\.(?:cz|sk|com|net|eu|to|tv)\b"#,
        options: [.caseInsensitive])
    /// Popis zdroja v Sosáči: „NO - HD - subtitles : CZ“. Prvý údaj je jazyk zvuku.
    private static let labelled = try! NSRegularExpression(
        pattern: #"^\s*(\p{L}{2,})\s+-\s+(?:SD|HD|FHD|UHD|4K)\b"#, options: [.caseInsensitive, .anchorsMatchLines])

    private static func matches(_ r: NSRegularExpression, _ text: String) -> Bool {
        r.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// Bez diakritiky, podčiarkovníkov a adries stránok.
    private static func prepare(_ raw: String) -> String {
        let t = raw.replacingOccurrences(of: "_", with: " ").folding(options: .diacriticInsensitive, locale: nil)
        return website.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: " ")
    }

    private static func codes(in token: String) -> Set<Found> {
        let low = token.lowercased()
        // „sken“ je aj obyčajné slovo.
        guard !(low == "sken" && token != token.uppercased()),
              let m = gluedCodes.firstMatch(in: low, range: NSRange(low.startIndex..., in: low)),
              let r = Range(m.range(at: 1), in: low) else { return [] }
        let body = low[r]
        var out = Set<Found>()
        if body.contains("cz") { out.insert(.cz) }
        if body.contains("sk") { out.insert(.sk) }
        if body.hasSuffix("en") || body.hasPrefix("en") { out.insert(.en) }
        return out
    }

    private static let marks: Set<String> = [
        "dab", "dabing", "dabbing", "dabingu", "dabovane", "dabovany", "dabovana", "dabovano", "dub", "dubbed", "dubbing", "dual", "multi",
        "titulky", "titulkami", "tit", "titl", "titulkovane", "sub", "subs", "subbed", "subtitles", "forced", "zvuk", "audio",
    ]

    /// Údaj o jazyku, dabingu alebo titulkoch: v názve súboru sa pri ňom končí názov filmu.
    static func isMark(_ token: String) -> Bool {
        let low = token.lowercased()
        let short = codes(in: token)
        if !short.isEmpty { return short != [.en] || low.count > 2 || token == token.uppercased() }
        return marks.contains(low) || skWords.contains(low) || czWords.contains(low) || enWords.contains(low) || otherWords.contains(low)
            || skCodes.contains(token) || czCodes.contains(token) || otherCodes.contains(token)
    }

    private static func detect(_ raw: String, stripSubtitleMentions: Bool) -> Set<Found> {
        var out = Set<Found>()
        if raw.contains("🇸🇰") { out.insert(.sk) }
        if raw.contains("🇨🇿") { out.insert(.cz) }
        if raw.contains("🇬🇧") || raw.contains("🇺🇸") { out.insert(.en) }
        for f in ["🇩🇪", "🇫🇷", "🇷🇺", "🇵🇱", "🇭🇺", "🇪🇸", "🇮🇹", "🇯🇵", "🇰🇷"] where raw.contains(f) { out.insert(.other) }

        var text = prepare(raw)
        if stripSubtitleMentions {
            text = subtitlePhrase.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        }
        for line in text.components(separatedBy: .newlines) {
            var afterTitle = false
            for t in ReleaseName.tokens(line) {
                let low = t.lowercased()
                let short = codes(in: t)
                if short == [.en] {
                    // Malé „en“ je v cudzích názvoch slovo, preto sa ráta až za rokom alebo kvalitou.
                    if t == t.uppercased() || afterTitle { out.insert(.en) }
                } else if !short.isEmpty {
                    out.formUnion(short)
                } else if skWords.contains(low) || skCodes.contains(t) { out.insert(.sk) }
                else if czWords.contains(low) || czCodes.contains(t) { out.insert(.cz) }
                else if enWords.contains(low) { out.insert(.en) }
                else if otherWords.contains(low) || otherCodes.contains(t) { out.insert(.other) }
                if ReleaseName.isMarker(low) { afterTitle = true }
            }
        }
        if out.isEmpty && matches(dubbed, text) { out.insert(.cz) }
        return out
    }

    /// Jazyk zvuku zdroja podľa textu (názov, popis, názov súboru).
    static func classify(_ parts: [String?], addonName: String) -> StreamLang {
        let text = parts.compactMap { $0 }.joined(separator: "\n")
        let found = detect(text, stripSubtitleMentions: true)
        if found.contains(.sk) { return .sk }
        if found.contains(.cz) { return .cz }
        if found.contains(.en) { return .en }
        if found.contains(.other) { return .other }
        // Sosáč má český obsah aj bez značky v názve; iný jazyk (NO, PT, polszczyzna…) však vždy uvádza.
        let a = addonName.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        if a.contains("sosac") { return matches(labelled, text) ? .other : .cz }
        return .unknown
    }

    /// Slovenské a české titulky, ktoré zdroj uvádza v texte (napr. „CZ titulky“, „subtitles : CZ“).
    static func subtitleLanguages(_ parts: [String?]) -> [StreamLang] {
        let text = prepare(parts.compactMap { $0 }.joined(separator: "\n"))
        var out = Set<Found>()
        for m in subtitlePhrase.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let r = Range(m.range, in: text) else { continue }
            out.formUnion(detect(text[r].uppercased(), stripSubtitleMentions: false))
        }
        return (out.contains(.sk) ? [.sk] : []) + (out.contains(.cz) ? [.cz] : [])
    }

    /// Jazyk zvukovej/titulkovej stopy z názvu v prehrávači (nil = nepoznáme).
    static func classifyTrack(_ name: String) -> StreamLang? {
        let found = detect(name, stripSubtitleMentions: false)
        if found.contains(.sk) { return .sk }
        if found.contains(.cz) { return .cz }
        if found.contains(.en) { return .en }
        return nil
    }
}

/// Jeden zdroj v spoločnom zozname (zo všetkých addonov).
struct RankedStream: Identifiable {
    let id: String
    let addonName: String
    let stream: StreamItem
    let lang: StreamLang
    let quality: Int
    /// Rozlíšenie zdroj neuvádza, `quality` je len odhad.
    var isEstimate = false
    /// Je to naozaj hľadaný titul?
    var match = TitleMatch.right
    /// Veľkosť v bajtoch, ak ju addon uvádza.
    let size: Double?
    /// „5.1“, „7.1“, „Atmos“ alebo „stereo“, ak to zdroj uvádza.
    let audio: String?
    let subtitles: [StreamLang]
    /// Natočené v kine (CAM, TS…): zobrazí sa na konci a nikdy sa nepustí samo.
    let fromCinema: Bool
    /// Na nameranú rýchlosť pripojenia je súbor priveľký.
    var isHeavy = false
    /// Našiel ho vstavaný zdroj, ktorý hľadá podľa slov. Addony hľadajú podľa čísla titulu.
    var isFoundByWords = false

    /// Hlavný riadok v zozname: „Full HD · 8,4 GB · 5.1 · titulky CZ“
    var summary: String {
        // Pri nahrávke z kina by „Full HD“ len zavádzalo.
        var parts = [fromCinema ? "Nahrávka z kina" : qualityLabel ?? "Neuvedená kvalita"]
        if let size { parts.append(VideoQuality.format(size)) }
        if let audio { parts.append(audio) }
        if !subtitles.isEmpty { parts.append("titulky " + subtitles.map(\.badge).joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }

    private var qualityLabel: String? { VideoQuality.label(quality).map { isEstimate ? "asi \($0)" : $0 } }

    /// Pôvodný text z addonu v jednom odseku.
    var originalText: String {
        let texts = [stream.title, stream.description, stream.behaviorHints?.filename, stream.name]
        let text = texts.compactMap { $0 }.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? ""
        return text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// Podľa čoho sa ten istý súbor spozná v inom zariadení aj v addone a vstavanom zdroji. Adresa videa sa stále mení.
    var identity: String {
        if let twin = RankedStreams.twin(stream, from: addonName) { return Webshare.isAddon(addonName) ? "webshare " + twin : twin }
        let label = hint.label
        return "\(addonName) " + (label.isEmpty ? "\(quality) \(Int(size ?? 0))" : label.lowercased())
    }

    /// „Full HD · 8,4 GB“
    var details: String? {
        let parts = [qualityLabel, size.map(VideoQuality.format)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var hint: SourceHint {
        SourceHint(addon: addonName, lang: lang.rawValue, quality: quality,
                   label: String((stream.behaviorHints?.filename ?? stream.title ?? stream.name ?? "").prefix(120)))
    }
}

struct RankedStreams {
    /// Zdroje, ktoré naozaj patria k titulu.
    var items: [RankedStream] = []
    /// Podobný názov, ale istota chýba (napr. rovnomenný film a súbor bez roka).
    var unsure: [RankedStream] = []
    /// Iné diely a filmy, zobrazia sa len na požiadanie.
    var others: [RankedStream] = []
    /// SD zdroje, ktoré sa nezobrazujú, ale poslúžia, keď HD nejdú.
    var hiddenSD: [RankedStream] = []
    /// Čo z addonu Webshare alebo Sosáč našiel aj vstavaný zdroj. V zozname to stačí raz, tu to čaká ako náhrada.
    var copies: [RankedStream] = []
    /// Súbory nahlásené pri tomto titule. Samy sa nepustia ani neposlúžia ako náhrada, ale dajú sa vrátiť.
    var reported: [RankedStream] = []
    /// Pri seriáli stačí na spustenie označenie časti, pri filme musí sedieť názov.
    var isSeries = false

    /// Z čoho zoznam vznikol, aby sa po nahlásení súboru nemuselo hľadať znova.
    private struct Origin {
        var groups: [StreamGroup] = []
        var title: TitleMatcher?
        var speed: ConnectionSpeed?
        var reported = ReportedFiles()
    }

    private var origin = Origin()

    func applying(_ reported: ReportedFiles) -> RankedStreams {
        reported == origin.reported ? self : Self.build(from: origin.groups, for: origin.title, speed: origin.speed, reported: reported)
    }

    func reason(_ s: RankedStream) -> FileReason? { origin.reported.reason(s.identity) }

    var pool: [RankedStream] { pool(for: .right) }

    /// Z čoho sa vyberá náhrada za nefunkčný zdroj. Nahrávka z kina ani iný film náhradou nie sú.
    func pool(for match: TitleMatch) -> [RankedStream] {
        match == .other ? [] : (items + unsure + hiddenSD + copies).filter { !$0.fromCinema && $0.match <= match }
    }

    /// Zdroj na automatické spustenie: ten istý ako naposledy, inak najpodobnejší, inak prvý v poradí.
    func pick(like hint: SourceHint?) -> RankedStream? {
        best(like: hint)?.stream
    }

    /// Rovnaký addon, jazyk aj kvalita ako naposledy: na pomalšie addony už netreba čakať.
    func hasCloseMatch(to hint: SourceHint?) -> Bool {
        (best(like: hint)?.score ?? 0) >= 14
    }

    /// Kto pozeral cez addon Webshare alebo Sosáč, pokračuje tým istým súborom aj cez vstavaný zdroj a naopak.
    private static func isSameAddon(_ a: String, _ b: String) -> Bool {
        a == b || Webshare.isAddon(a) && Webshare.isAddon(b) || Sosac.isAddon(a) && Sosac.isAddon(b)
    }

    /// Podľa čoho sa spozná ten istý súbor v addone aj vo vstavanom zdroji: Webshare má názov súboru, Sosáč „CZ - HD“.
    fileprivate static func twin(_ s: StreamItem, from name: String) -> String? {
        if Webshare.isAddon(name) { return s.fileName?.lowercased() }
        guard Sosac.isAddon(name), let title = s.title ?? s.name else { return nil }
        return "sosac " + title.components(separatedBy: " - ").prefix(2).joined(separator: " - ").lowercased()
    }

    private func best(like hint: SourceHint?) -> (stream: RankedStream, score: Int)? {
        // Súbor, ktorý si používateľ pri titule už vybral, platí vždy, aj nahrávka z kina.
        if let hint, !hint.label.isEmpty,
           let same = (items + unsure + others).first(where: { Self.isSameAddon($0.addonName, hint.addon) && $0.hint.label == hint.label }) { return (same, 100) }
        var items = self.items.filter { !$0.fromCinema }
        // Neistý súbor nájdený podľa slov by bol najskôr iný seriál, taký sa sám nepustí.
        if items.isEmpty, isSeries { items = unsure.filter { !$0.fromCinema && !$0.isFoundByWords } }
        guard let hint else { return items.first.map { ($0, 0) } }
        func score(_ s: RankedStream) -> Int {
            // Rovnaký jazyk je viac než plynulosť, tá zas viac než rovnaký addon a kvalita.
            (s.lang.rawValue == hint.lang ? 8 : 0) + (Self.isSameAddon(s.addonName, hint.addon) ? 4 : 0) + (s.quality == hint.quality ? 2 : 0) - (s.isHeavy ? 7 : 0)
        }
        // Pri rovnosti vyhráva skorší v zozname (jazyk, kvalita).
        var best: (stream: RankedStream, score: Int)?
        for s in items {
            let n = score(s)
            if best.map({ n > $0.score }) ?? true { best = (s, n) }
        }
        return best
    }

    var hiddenOtherLanguage = 0
    var hiddenUnsupported = 0
    var hiddenTooBig = 0

    /// Spojí zdroje zo všetkých addonov do jedného zoznamu: SK, CZ, EN, potom neoznačené.
    /// Skryjú sa iné jazyky, zdroje bez priameho odkazu (torrenty), všetko nad Full HD a súbory od 20 GB.
    /// SD ostane (na konci) len vtedy, keď niet HD s dabingom alebo vôbec nič iné. Úplne posledné sú nahrávky z kina.
    /// V rámci jazyka idú súbory, ktoré by sa na nameranom pripojení sekali, až za ostatné.
    /// - Parameter title: rozozná súbory s iným filmom; nil = všetky zdroje patria k titulu.
    static func build(from groups: [StreamGroup], for title: TitleMatcher? = nil, speed: ConnectionSpeed? = nil,
                      reported: ReportedFiles = ReportedFiles()) -> RankedStreams {
        var out = RankedStreams()
        out.origin = Origin(groups: groups, title: title, speed: speed, reported: reported)
        out.isSeries = title?.isSeries ?? false
        var tmp: [(Int, RankedStream)] = [], copies: [(Int, RankedStream)] = []
        var n = 0
        // Čo našiel vstavaný Webshare a Sosáč, aj s veľkosťou. Miesto v poradí im ostáva po addone.
        let ownIDs = [Webshare.addon.id, Sosac.addon.id]
        let own = Dictionary(groups.filter { ownIDs.contains($0.addon.id) }.flatMap { g in
            g.streams.compactMap { s in twin(s, from: g.addon.manifest.name).map { ($0, s.behaviorHints?.videoSize?.value) } }
        }) { a, _ in a }
        var places: [String: Int] = [:]
        for g in groups {
            let isOwn = ownIDs.contains(g.addon.id)
            for (i, s) in g.streams.enumerated() {
                n += 1
                guard s.isPlayable else { out.hiddenUnsupported += 1; continue }
                let fileName = s.behaviorHints?.filename
                    ?? s.url.flatMap { URL(string: $0)?.lastPathComponent.removingPercentEncoding }
                let parts = [s.name, s.title, s.description, fileName]
                var lang = LangDetector.classify(parts, addonName: g.addon.manifest.name)
                // Čo názov neprezradil, vie samotné video.
                if let known = s.lang, lang == .unknown || known <= .cz && known < lang { lang = known }
                let size = s.behaviorHints?.videoSize?.value ?? VideoQuality.size(in: parts)
                let key = twin(s, from: g.addon.manifest.name) ?? ""
                let isCopy = !isOwn && own[key].map { known in
                    guard let known, let size else { return true }
                    return abs(known - size) < known * 0.1
                } ?? false
                let match = title.flatMap { t in s.fileName.map { t.judge($0, size: size, duration: s.duration) } } ?? .right
                // Koľko je skrytých, zaujíma len pri zdrojoch, ktoré k titulu patria.
                let counts = match == .other || isCopy ? 0 : 1
                if lang == .other { out.hiddenOtherLanguage += counts; continue }
                let stated = s.quality ?? VideoQuality.detect(parts)
                if stated > VideoQuality.fullHD || VideoQuality.isTooBig(size: size, parts: parts) {
                    out.hiddenTooBig += counts
                    continue
                }
                let quality = stated == VideoQuality.unknown
                    ? VideoQuality.estimate(parts, size: size, isEpisode: out.isSeries) : stated
                let length = s.duration.flatMap { $0 > 300 ? $0 : nil } ?? ConnectionSpeed.usualLength(isEpisode: out.isSeries)
                let item = RankedStream(id: "\(g.addon.id)#\(i)", addonName: g.addon.manifest.name,
                                        stream: s, lang: lang, quality: quality,
                                        isEstimate: quality != stated, match: match, size: size,
                                        audio: AudioFormat.detect(parts),
                                        subtitles: LangDetector.subtitleLanguages(parts),
                                        fromCinema: CinemaRecording.detect(parts),
                                        isHeavy: speed?.isHeavy(size: size, from: g.addon.manifest.name, length: length) ?? false,
                                        isFoundByWords: BuiltInSource.of(g.addon) != nil)
                if reported.reason(item.identity) != nil {
                    if !isCopy { out.reported.append(item) }
                } else if isCopy {
                    places[key] = min(places[key] ?? n, n)
                    copies.append((n, item))
                } else {
                    tmp.append((isOwn ? places[key] ?? n : n, item))
                }
            }
        }

        out.copies = order(copies)
        out.others = order(tmp.filter { $0.1.match == .other })
        // Lepšie než SD môže byť pri neistých súboroch aj to, čo k titulu patrí určite.
        var better: [(Int, RankedStream)] = []
        func visible(_ list: [(Int, RankedStream)]) -> [RankedStream] {
            let cinema = list.filter { $0.1.fromCinema }
            let sd = list.filter { !$0.1.fromCinema && $0.1.quality == VideoQuality.sd }
            let hd = list.filter { !$0.1.fromCinema && $0.1.quality != VideoQuality.sd }
            better += hd
            let hasDubbing = better.contains { $0.1.lang <= .cz }
            let showSD = { (x: (Int, RankedStream)) in better.isEmpty || (!hasDubbing && x.1.lang <= .cz) }
            out.hiddenSD += order(sd.filter { !showSD($0) })
            return order(hd) + order(sd.filter(showSD)) + order(cinema)
        }
        out.items = visible(tmp.filter { $0.1.match == .right })
        out.unsure = visible(tmp.filter { $0.1.match == .unsure })
        return out
    }

    private static func order(_ list: [(Int, RankedStream)]) -> [RankedStream] {
        list.sorted {
            if $0.1.lang != $1.1.lang { return $0.1.lang < $1.1.lang }
            if $0.1.isHeavy != $1.1.isHeavy { return $1.1.isHeavy }
            // Keď sa nestíha žiadny, najmenej sa seká ten najmenší.
            if $0.1.isHeavy, let a = $0.1.size, let b = $1.1.size, a != b { return a < b }
            if $0.1.quality != $1.1.quality { return $0.1.quality > $1.1.quality }
            if $0.1.isEstimate != $1.1.isEstimate { return $1.1.isEstimate }
            return $0.0 < $1.0
        }.map(\.1)
    }
}
