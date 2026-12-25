import Foundation

/// Rozlíšenie a veľkosť zdroja z textov, ktoré posielajú addony.
enum VideoQuality {
    static let unknown = 0, sd = 1, hd = 2, fullHD = 3, aboveFullHD = 4

    /// Od tejto veľkosti sa zdroje neponúkajú.
    static let maxSize: Double = 20e9

    static func label(_ q: Int) -> String? {
        switch q {
        case fullHD: return "Full HD"
        case hd: return "HD"
        case sd: return "SD"
        default: return nil
        }
    }

    static func format(_ size: Double) -> String {
        size >= 1e9 ? String(format: "%.1f GB", size / 1e9).replacingOccurrences(of: ".", with: ",")
                    : "\(Int(size / 1e6)) MB"
    }

    static func detect(_ parts: [String?]) -> Int {
        let text = parts.compactMap { $0 }.joined(separator: " ").lowercased()
        var t = Set(ReleaseName.tokens(text))
        // Aj zlepené s ďalším údajom: „1080pHEVC“, „HD1080p“.
        for m in glued.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            if let r = Range(m.range(at: 1), in: text) { t.insert(text[r] + "p") }
        }
        func has(_ words: String...) -> Bool { words.contains { t.contains($0) } }

        // Presné rozlíšenie má prednosť: „4K remaster 1080p“ je Full HD.
        if has("2160p", "2160", "4320p", "4320", "1440p") { return aboveFullHD }
        if let w = width(in: text) { return w > 1920 ? aboveFullHD : w > 1280 ? fullHD : w >= 1200 ? hd : sd }
        if has("1080p", "1080i", "1080") { return fullHD }
        if has("720p", "720i", "720") { return hd }
        if has("576p", "576i", "480p", "480i", "360p") { return sd }
        if has("4k", "uhd", "8k") { return aboveFullHD }
        if has("fhd", "fullhd") || text.contains("full hd") || text.contains("full-hd") { return fullHD }
        if has("hd") { return hd }
        if has("sd", "dvdrip") { return sd }
        return unknown
    }

    /// Odhad, keď rozlíšenie v názve nie je: podľa pôvodu, formátu a veľkosti súboru.
    static func estimate(_ parts: [String?], size: Double?, isEpisode: Bool) -> Int {
        let text = parts.compactMap { $0 }.joined(separator: " ").lowercased()
        let t = Set(ReleaseName.tokens(text))
        if !t.isDisjoint(with: ["avi", "xvid", "divx", "dvd", "dvd5", "dvd9", "dvdscr", "vhs", "vhsrip", "tvrip", "satrip", "dvbrip", "mpg", "wmv"]) {
            return sd
        }
        let isHD = !t.isDisjoint(with: ["bluray", "brrip", "bdrip", "web", "webdl", "webrip", "hdtv", "hdrip"]) || text.contains("blu-ray")
        guard let size else { return isHD ? hd : unknown }
        // Časť seriálu trvá asi polovicu filmu.
        let film = isEpisode ? size * 2.2 : size
        if film >= (isHD ? 4.5e9 : 5e9) { return fullHD }
        return film >= (isHD ? 0.9e9 : 2e9) ? hd : unknown
    }

    /// Prvá veľkosť v texte, napr. „4.2 GB“ alebo „850 MB“.
    static func size(in parts: [String?]) -> Double? {
        let text = parts.compactMap { $0 }.joined(separator: " ")
        guard let m = sizePattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let n = Range(m.range(at: 1), in: text), let u = Range(m.range(at: 2), in: text),
              let value = Double(text[n].replacingOccurrences(of: ",", with: ".")) else { return nil }
        return value * (text[u].uppercased().hasPrefix("G") ? 1e9 : 1e6)
    }

    /// Bez známej veľkosti vyradíme aspoň neskomprimované kópie diskov (bežne 20 – 40 GB aj v 1080p).
    static func isTooBig(size: Double?, parts: [String?]) -> Bool {
        if let size { return size >= maxSize }
        let t = Set(ReleaseName.tokens(parts.compactMap { $0 }.joined(separator: " ").lowercased()))
        return !t.isDisjoint(with: ["remux", "bdremux", "bdmv", "iso"])
    }

    /// Skutočná veľkosť súboru od servera (bez sťahovania). nil = nepodarilo sa zistiť.
    static func probeSize(url: URL, headers: [String: String]) async -> Double? {
        guard url.scheme?.hasPrefix("http") == true else { return nil }
        var req = URLRequest(url: url)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        req.timeoutInterval = 5
        guard let (bytes, resp) = try? await AddonClient.session.bytes(for: req) else { return nil }
        bytes.task.cancel()
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
        if let total = http.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last,
           let n = Double(total) { return n }
        return http.statusCode == 200 && http.expectedContentLength > 0 ? Double(http.expectedContentLength) : nil
    }

    private static let glued = try! NSRegularExpression(pattern: #"(?<![a-z0-9])(?:f?hd)?(2160|1440|1080|720|576|480|360)[pi]"#)
    private static let sizePattern = try! NSRegularExpression(
        pattern: #"(?<![\w.,])(\d{1,5}(?:[.,]\d{1,2})?)\s?(GB|GiB|MB|MiB)\b"#, options: [.caseInsensitive])
    private static let widthPattern = try! NSRegularExpression(pattern: #"\b(\d{3,4})\s?[x×]\s?\d{3,4}\b"#)

    private static func width(in text: String) -> Int? {
        guard let m = widthPattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return Int(text[r])
    }
}

/// Slová v názve súboru: „Matrix.1999.1080p.CZ.mkv“.
enum ReleaseName {
    static func tokens(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    /// Rok alebo technický údaj; pred ním je názov filmu, za ním už len popis súboru.
    static func isMarker(_ token: String) -> Bool { isYear(token) || technical.contains(token) }

    static func isYear(_ token: String) -> Bool {
        token.count == 4 && (token.hasPrefix("19") || token.hasPrefix("20")) && token.allSatisfy(\.isNumber)
    }

    private static let technical: Set<String> = [
        "2160p", "1440p", "1080p", "1080i", "1080", "720p", "720i", "720", "576p", "480p", "4k", "uhd", "fhd", "fullhd", "hd", "sd",
        "web", "webdl", "webrip", "bluray", "bdrip", "brrip", "hdrip", "dvdrip", "dvd", "hdtv", "tvrip",
        "x264", "x265", "h264", "h265", "hevc", "xvid", "divx",
    ]
}

/// Nahrávka z kina: CAM, TS, HDTS, TELESYNC, kinorip…
enum CinemaRecording {
    static func detect(_ parts: [String?]) -> Bool {
        parts.compactMap { $0 }.flatMap { $0.components(separatedBy: .newlines) }.contains { isRecording($0) }
    }

    private static let certain = try! NSRegularExpression(
        pattern: #"(?<![a-z0-9])(?:(?:hd|hq)[ .-]?cam(?:[ .-]?rip)?|(?:hd|hq)[ -]?t[sc](?:[ .-]?rip)?|(?:cam|ts)[ .-]?rip|tele[ .-]?(?:sync|cine)|kino[ .-]?(?:rip|zaznam)|(?:zaznam|nahravka|natocen[aeoy]|obraz|rip)[ .-]+[zv][ .-]+kin[aeu])(?![a-z0-9])"#,
        options: [.caseInsensitive])
    /// Pri záznamoch z televízie znamená TS formát súboru, nie kameru v kine.
    private static let broadcast: Set<String> = ["hdtv", "dvb", "dvbt", "dvbs", "dvbt2", "tvrip", "satrip", "iptv", "pvr", "1080i"]

    private static func isRecording(_ raw: String) -> Bool {
        let line = raw.replacingOccurrences(of: "_", with: " ").folding(options: .diacriticInsensitive, locale: nil)
        if certain.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil { return true }

        // Samotné „CAM“ a „TS“ môžu byť aj slovom v názve („Nanny Cam“) alebo príponou súboru („film.ts“).
        let tokens = ReleaseName.tokens(line)
        let low = tokens.map { $0.lowercased() }
        let loud = tokens.map { $0 == $0.uppercased() }
        for (i, t) in low.enumerated() where t == "cam" || t == "ts" || (t == "tc" && loud[i]) {
            if tokens.count == 1 { return true }
            if i == 0 { continue }
            if t == "ts" {
                let isExtension = i == tokens.count - 1 && line.lowercased().trimmingCharacters(in: .whitespaces).hasSuffix(".ts")
                if isExtension || low[i - 1] == "video" || !broadcast.isDisjoint(with: low) { continue }
            }
            if low[..<i].contains(where: ReleaseName.isMarker) { return true }      // Novinka 2026 CAM
            guard loud[i] else { continue }
            if tokens.indices.allSatisfy({ loud[$0] && tokens[$0].count <= 4 }) { return true }     // CZ - CAM
            if t != "tc", tokens[..<i].contains(where: { $0.count > 2 && $0.contains(where: \.isLowercase) }) { return true }  // Novinka CAM 2026
        }
        return false
    }
}

/// Počet zvukových kanálov z názvu zdroja.
enum AudioFormat {
    static func detect(_ parts: [String?]) -> String? {
        let text = parts.compactMap { $0 }.joined(separator: " ")
        let range = NSRange(text.startIndex..., in: text)
        if atmos.firstMatch(in: text, range: range) != nil { return "Atmos" }
        for pattern in [withCodec, bare] {
            guard let m = pattern.firstMatch(in: text, range: range),
                  let a = Range(m.range(at: 1), in: text), let b = Range(m.range(at: 2), in: text) else { continue }
            return text[a] == "2" ? "stereo" : "\(text[a]).\(text[b])"
        }
        return nil
    }

    private static let atmos = try! NSRegularExpression(pattern: #"\batmos\b"#, options: [.caseInsensitive])
    /// „DDP5.1“, „AC3 5.1“, „DTS-HD MA 7 1“, „AAC2.0“
    private static let withCodec = try! NSRegularExpression(
        pattern: #"(?:\bDDP?|\bDD\+|\bE?-?AC-?3|\bDTS(?:-?HD)?(?:[ ._-]?MA)?|\bAAC|\bTrueHD|\bFLAC)[ ._-]*(7|5|2)[ ._]([01])(?!\d)(?!\s?[GM]i?B)"#,
        options: [.caseInsensitive])
    /// Samotné „5.1“; „5.1 GB“ je veľkosť, nie zvuk.
    private static let bare = try! NSRegularExpression(
        pattern: #"(?<!\d)(?<!\d[.,])(7|5)\.(1)(?!\d)(?!\s?[GM]i?B)"#, options: [.caseInsensitive])
}
