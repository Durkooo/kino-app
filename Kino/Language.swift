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

    // Zmienky o titulkoch ("CZ titulky", "EN subs") nie sú jazykom zvuku.
    private static let subtitlePhrase = try! NSRegularExpression(
        pattern: #"\b(?:(?:cz|sk|cs|en|eng|czech|slovak|english|cesk\w*|slovensk\w*)[\s._+-]*(?:titulk\w*|tit|subs?|subtitles?)|(?:titulk\w*|tit|subs?|subtitles?)[\s._:+-]*(?:cz|sk|cs|en|eng|czech|slovak|english))\b"#,
        options: [.caseInsensitive])

    private static let skWords: Set<String> = ["slovak", "slovensky", "slovencina", "slovenska", "slovenske", "slk", "slo", "svk"]
    private static let czWords: Set<String> = ["czech", "cesky", "cestina", "ceska", "cze", "ces"]
    private static let enWords: Set<String> = ["english", "anglicky", "eng"]
    private static let otherWords: Set<String> = [
        "german", "deutsch", "french", "francais", "russian", "polish", "polski", "hungarian", "magyar",
        "spanish", "espanol", "italian", "italiano", "japanese", "korean", "hindi", "tamil", "telugu",
        "turkish", "portuguese", "dutch", "ukrainian", "arabic", "chinese", "thai", "hebrew", "greek",
        "romanian", "bulgarian", "croatian", "serbian", "swedish", "norwegian", "danish", "finnish",
    ]
    // Krátke kódy berieme len VEĽKÝMI písmenami (inak by sme zhodili "it", "de" v názvoch).
    private static let skCodes: Set<String> = ["SK"]
    private static let czCodes: Set<String> = ["CZ", "CS"]
    private static let enCodes: Set<String> = ["EN"]
    private static let otherCodes: Set<String> = [
        "DE", "FR", "RU", "PL", "HU", "ES", "JP", "KR", "NL", "GER", "FRE", "FRA", "RUS", "POL", "HUN",
        "SPA", "ITA", "JPN", "KOR", "HIN", "TUR", "POR", "UKR", "TAM", "TEL", "CHI", "ARA",
    ]

    private static func detect(_ raw: String, stripSubtitleMentions: Bool) -> Set<Found> {
        var text = raw
        if stripSubtitleMentions {
            let r = NSRange(text.startIndex..., in: text)
            text = subtitlePhrase.stringByReplacingMatches(in: text, range: r, withTemplate: " ")
        }
        var out = Set<Found>()
        if text.contains("🇸🇰") { out.insert(.sk) }
        if text.contains("🇨🇿") { out.insert(.cz) }
        if text.contains("🇬🇧") || text.contains("🇺🇸") { out.insert(.en) }
        for f in ["🇩🇪", "🇫🇷", "🇷🇺", "🇵🇱", "🇭🇺", "🇪🇸", "🇮🇹", "🇯🇵", "🇰🇷"] where text.contains(f) { out.insert(.other) }

        let tokens = text.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        for t in tokens {
            let low = t.folding(options: .diacriticInsensitive, locale: nil).lowercased()
            if skWords.contains(low) || skCodes.contains(t) { out.insert(.sk) }
            else if czWords.contains(low) || czCodes.contains(t) { out.insert(.cz) }
            else if enWords.contains(low) || enCodes.contains(t) { out.insert(.en) }
            else if otherWords.contains(low) || otherCodes.contains(t) { out.insert(.other) }
        }
        return out
    }

    /// Jazyk zvuku zdroja podľa textu (názov, popis, názov súboru).
    static func classify(_ parts: [String?], addonName: String) -> StreamLang {
        let text = parts.compactMap { $0 }.joined(separator: " ")
        let found = detect(text, stripSubtitleMentions: true)
        if found.contains(.sk) { return .sk }
        if found.contains(.cz) { return .cz }
        if found.contains(.en) { return .en }
        if found.contains(.other) { return .other }
        // Sosáč má slovenský/český obsah aj bez značky v názve.
        let a = addonName.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        if a.contains("sosac") { return .cz }
        return .unknown
    }

    /// Slovenské a české titulky, ktoré zdroj uvádza v texte (napr. „CZ titulky“, „subtitles : CZ“).
    static func subtitleLanguages(_ parts: [String?]) -> [StreamLang] {
        let text = parts.compactMap { $0 }.joined(separator: " ")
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
    /// Veľkosť v bajtoch, ak ju addon uvádza.
    let size: Double?
    /// „5.1“, „7.1“, „Atmos“ alebo „stereo“, ak to zdroj uvádza.
    let audio: String?
    let subtitles: [StreamLang]

    /// Hlavný riadok v zozname: „Full HD · 8,4 GB · 5.1 · titulky CZ“
    var summary: String {
        var parts = [VideoQuality.label(quality) ?? "Neuvedená kvalita"]
        if let size { parts.append(VideoQuality.format(size)) }
        if let audio { parts.append(audio) }
        if !subtitles.isEmpty { parts.append("titulky " + subtitles.map(\.badge).joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }

    /// Pôvodný text z addonu v jednom odseku.
    var originalText: String {
        let texts = [stream.title, stream.description, stream.behaviorHints?.filename, stream.name]
        let text = texts.compactMap { $0 }.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? ""
        return text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// „Full HD · 8,4 GB“
    var details: String? {
        let parts = [VideoQuality.label(quality), size.map(VideoQuality.format)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var hint: SourceHint {
        SourceHint(addon: addonName, lang: lang.rawValue, quality: quality,
                   label: String((stream.behaviorHints?.filename ?? stream.title ?? stream.name ?? "").prefix(120)))
    }
}

struct RankedStreams {
    var items: [RankedStream] = []
    /// SD zdroje, ktoré sa nezobrazujú, ale poslúžia, keď HD nejdú.
    var hiddenSD: [RankedStream] = []

    /// Z čoho sa vyberá náhrada za nefunkčný zdroj.
    var pool: [RankedStream] { items + hiddenSD }

    /// Zdroj na automatické spustenie: ten istý ako naposledy, inak najpodobnejší, inak prvý v poradí.
    func pick(like hint: SourceHint?) -> RankedStream? {
        best(like: hint)?.stream
    }

    /// Rovnaký addon, jazyk aj kvalita ako naposledy: na pomalšie addony už netreba čakať.
    func hasCloseMatch(to hint: SourceHint?) -> Bool {
        (best(like: hint)?.score ?? 0) >= 14
    }

    private func best(like hint: SourceHint?) -> (stream: RankedStream, score: Int)? {
        guard let hint else { return items.first.map { ($0, 0) } }
        func score(_ s: RankedStream) -> Int {
            let h = s.hint
            var n = 0
            if h.addon == hint.addon && h.label == hint.label && !h.label.isEmpty { n += 100 }
            if h.lang == hint.lang { n += 8 }
            if h.addon == hint.addon { n += 4 }
            if h.quality == hint.quality { n += 2 }
            return n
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
    /// SD ostane (na konci) len vtedy, keď niet HD s dabingom alebo vôbec nič iné.
    static func build(from groups: [StreamGroup]) -> RankedStreams {
        var out = RankedStreams()
        var tmp: [(Int, RankedStream)] = []
        var n = 0
        for g in groups {
            for (i, s) in g.streams.enumerated() {
                n += 1
                guard s.isPlayable else { out.hiddenUnsupported += 1; continue }
                let fileName = s.behaviorHints?.filename
                    ?? s.url.flatMap { URL(string: $0)?.lastPathComponent.removingPercentEncoding }
                let parts = [s.name, s.title, s.description, fileName]
                let lang = LangDetector.classify(parts, addonName: g.addon.manifest.name)
                if lang == .other { out.hiddenOtherLanguage += 1; continue }
                let quality = VideoQuality.detect(parts)
                let size = s.behaviorHints?.videoSize?.value ?? VideoQuality.size(in: parts)
                if quality > VideoQuality.fullHD || VideoQuality.isTooBig(size: size, parts: parts) {
                    out.hiddenTooBig += 1
                    continue
                }
                tmp.append((n, RankedStream(id: "\(g.addon.id)#\(i)", addonName: g.addon.manifest.name,
                                            stream: s, lang: lang, quality: quality, size: size,
                                            audio: AudioFormat.detect(parts),
                                            subtitles: LangDetector.subtitleLanguages(parts))))
            }
        }

        let isSD = { (x: (Int, RankedStream)) in x.1.quality == VideoQuality.sd }
        let better = tmp.filter { !isSD($0) }
        let hasDubbing = better.contains { $0.1.lang <= .cz }
        let showSD = { (x: (Int, RankedStream)) in better.isEmpty || (!hasDubbing && x.1.lang <= .cz) }
        let sd = tmp.filter(isSD)
        out.items = order(better) + order(sd.filter(showSD))
        out.hiddenSD = order(sd.filter { !showSD($0) })
        return out
    }

    private static func order(_ list: [(Int, RankedStream)]) -> [RankedStream] {
        list.sorted {
            if $0.1.lang != $1.1.lang { return $0.1.lang < $1.1.lang }
            if $0.1.quality != $1.1.quality { return $0.1.quality > $1.1.quality }
            return $0.0 < $1.0
        }.map(\.1)
    }
}
