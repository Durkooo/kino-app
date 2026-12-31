import Foundation

/// Súbor na úložisku, tak ako ho nájde hľadanie.
struct StoredFile: Hashable {
    let id: String
    let name: String
    /// Čomu rozumie `FileService.ticket`. Webshare dá odkaz na video až pri prehrávaní.
    let address: String
    let size: Double?
    /// V sekundách, nil = server ju nepozná.
    var duration: Double?
    /// `VideoQuality` podľa samotného videa, nie podľa názvu. nil = server ju nepozná.
    var quality: Int?
    /// Jazyk zvuku podľa samotného videa.
    var lang: StreamLang?

    var stream: StreamItem {
        var s = StreamItem()
        s.url = address
        s.behaviorHints = StreamItem.Hints(filename: name, videoSize: size.map(FlexibleNumber.init))
        s.quality = quality
        s.duration = duration
        s.lang = lang
        return s
    }
}

/// Hľadanie filmov a častí seriálov tam, kde sa dá pýtať len na názov súboru.
enum FileSearch {
    /// Všetko, čo sa k titulu našlo, bez ohľadu na účet. `failed` = niektorá otázka zlyhala.
    static func find(_ target: PlaybackTarget, in service: any FileService.Type) async -> (files: [StoredFile], title: TitleMatcher, failed: Bool) {
        let own = Recommendations.names(id: target.metaId, name: target.name)
        let credential = TMDBStore.savedCredential
        async let title = withDeadline(seconds: 8) { await LocalTitles.shared.matcher(for: target, credential: credential) }
        async let known = withDeadline(seconds: 8) { await LocalTitles.shared.title(imdbID: target.metaId, credential: credential) }
        // Na názvy, ktoré už máme, sa pýta hneď. Ostatné doplní TMDB.
        let names = own.names + [target.localName].compactMap { $0 }
        let first = queries(names, year: target.year ?? own.year, target)
        async let early = files(for: first, in: service)
        let info = await known ?? nil
        let more = queries(names + (info?.names ?? []), year: target.year ?? own.year ?? info?.year, target).filter { !first.contains($0) }
        let answers = await files(for: more, in: service) + early

        let matcher = await title ?? TitleMatcher(target)
        return (merge(answers.compactMap { $0 }).filter { accepts($0, matcher) }, matcher, answers.contains { $0 == nil })
    }

    /// Otázky, ktoré spolu nájdu takmer všetko. Dlhší názov je presný sám; ku krátkemu treba rok, no ten niekedy
    /// výsledky aj celkom zruší, preto sa hľadá s ním aj bez neho.
    static func queries(_ names: [String], year: Int?, _ target: PlaybackTarget) -> [String] {
        var words: [[String]] = []
        for w in names.flatMap(plain) where !words.contains(where: { isSimilar($0, w) }) { words.append(w) }
        return words.flatMap { w -> [String] in
            let name = w.joined(separator: " ")
            if target.type != "movie" {
                guard let s = target.season, let e = target.episode else { return [] }
                return [name + String(format: " S%02dE%02d", s, e)]
            }
            return (w.count <= 2 ? [year.map { "\(name) \($0)" }] : []).compactMap { $0 } + [name]
        }
    }

    /// Slová názvu tak, ako sa majú hľadať: s diakritikou alebo apostrofom FastShare nenájde nič, Webshare to nevadí.
    static func plain(_ name: String) -> [[String]] {
        let special: [Character: String] = ["ł": "l", "Ł": "L", "ø": "o", "Ø": "O", "đ": "d", "Đ": "D", "ß": "ss", "æ": "ae", "Æ": "Ae"]
        let text = name.replacingOccurrences(of: #"['’‘´`]"#, with: "", options: .regularExpression)
            .folding(options: .diacriticInsensitive, locale: nil).map { special[$0] ?? String($0) }.joined()
        let all = ReleaseName.tokens(text)
        let words = all.count > 1 && ["the", "a", "an"].contains(all[0].lowercased()) ? Array(all.dropFirst()) : all
        // „M*A*S*H“ je v názvoch súborov skôr „MASH“.
        if all.count >= 3, all.allSatisfy({ $0.count == 1 && $0.allSatisfy(\.isLetter) }) { return [[all.joined()], all] }
        return words.isEmpty ? [] : [words]
    }

    /// „Pan prstenu Dve veze“ a „Pan prstenov Dve veze“ nájdu to isté.
    private static func isSimilar(_ a: [String], _ b: [String]) -> Bool {
        let a = Array(a.joined(separator: " ").lowercased().utf8), b = Array(b.joined(separator: " ").lowercased().utf8)
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var last = row[0]
            row[0] = i + 1
            for (j, y) in b.enumerated() {
                let changed = min(row[j] + 1, row[j + 1] + 1, last + (x == y ? 0 : 1))
                last = row[j + 1]
                row[j + 1] = changed
            }
        }
        return row[b.count] * 5 <= max(a.count, b.count)
    }

    static func accepts(_ f: StoredFile, _ title: TitleMatcher) -> Bool {
        title.mentions(f.name) && title.judge(f.name, size: f.size, duration: f.duration) != .other
    }

    private static let copies = 8

    /// Populárny film máva desiatky kópií. Z každého druhu ich stačí pár, a radšej rôzne veľkých.
    static func pick(_ files: [StoredFile], _ title: TitleMatcher) -> [StoredFile] {
        struct Kind: Hashable { let lang: StreamLang, quality: Int, match: TitleMatch }
        let kinds = files.map { f in
            Kind(lang: LangDetector.classify([f.name], addonName: ""), quality: f.quality ?? VideoQuality.detect([f.name]),
                 match: title.judge(f.name, size: f.size, duration: f.duration))
        }
        var sizes: [Kind: [Double]] = [:]
        var chosen = Set<Int>()
        for wantsNewSize in [true, false] {
            for (i, kind) in kinds.enumerated() where !chosen.contains(i) {
                let size = files[i].size ?? 0, taken = sizes[kind] ?? []
                if taken.count >= copies || wantsNewSize && taken.contains(where: { abs($0 - size) < size * 0.05 }) { continue }
                sizes[kind] = taken + [size]
                chosen.insert(i)
            }
        }
        return files.indices.filter(chosen.contains).map { files[$0] }
    }

    /// Každý súbor raz; ten istý býva nahraný viackrát. Poradie podľa najlepšieho miesta v niektorej z odpovedí.
    static func merge(_ answers: [[StoredFile]]) -> [StoredFile] {
        var ids = Set<String>(), sizes = Set<Double>()
        let all = answers.enumerated().flatMap { n, list in list.enumerated().map { (place: $0.offset, answer: n, file: $0.element) } }
        return all.sorted { ($0.place, $0.answer) < ($1.place, $1.answer) }.map(\.file).filter { f in
            ids.insert(f.id).inserted && (f.size.map { sizes.insert($0).inserted } ?? true)
        }
    }

    /// Odpovede v poradí otázok, nil = otázka zlyhala.
    private static func files(for queries: [String], in service: any FileService.Type) async -> [[StoredFile]?] {
        await withTaskGroup(of: (Int, [StoredFile]?).self) { group in
            for (i, q) in queries.enumerated() { group.addTask { (i, try? await service.search(q)) } }
            var out = [[StoredFile]?](repeating: nil, count: queries.count)
            for await (i, list) in group { out[i] = list }
            return out
        }
    }
}
