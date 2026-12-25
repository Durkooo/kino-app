import Foundation

/// Čo vieme o dabingu jedného filmu. iPhone aj telka zisťujú samostatne a záznamy sa zlučujú,
/// preto sú tu len časy; či dabing pribudol, vyplynie až z nich.
struct DubbingRecord: Codable, Hashable {
    var checked: Date
    /// Kedy sa prvýkrát zistilo, že dabing nie je.
    var missing: Date?
    /// Kedy sa dabing prvýkrát našiel.
    var found: Date?
    /// `StreamLang` nájdeného dabingu.
    var lang: Int?
    var hidden: Bool?

    /// nil aj pri filme, ktorý mal dabing už pri prvom zisťovaní.
    var gained: Date? {
        guard let found, let missing, missing < found else { return nil }
        return found
    }

    func merged(with o: DubbingRecord) -> DubbingRecord {
        DubbingRecord(checked: max(checked, o.checked),
                      missing: [missing, o.missing].compactMap { $0 }.min(),
                      found: [found, o.found].compactMap { $0 }.min(),
                      lang: [lang, o.lang].compactMap { $0 }.min(),
                      hidden: hidden == true || o.hidden == true ? true : nil)
    }
}

struct DubbedFilm: Identifiable, Hashable {
    let meta: MetaItem
    let caption: String
    let isSlovak: Bool
    var id: String { meta.id }
}

enum Dubbing {
    /// Ako dlho je dabing na Domove novinkou.
    static let days = 30
    static let perRun = 15

    /// Film, ktorý má dabing v každom fungujúcom addone. Keď ho práve nevidno, nedá sa nič povedať ani o ostatných.
    static let control = PlaybackTarget(metaId: "tt0133093", type: "movie", name: "The Matrix", poster: nil,
                                        videoId: "tt0133093", season: nil, episode: nil, year: 1999)

    private static let explicit = try! NSRegularExpression(
        pattern: #"(?<![a-z])(?:cz|sk)?[ .-]?(?:dab|dabing|dabovan[a-z]*|dub|dubbed|dubbing)(?![a-z])"#)
    /// Zvuk nahratý v kine a súbory, pri ktorých si addon nie je istý, že je to ten film.
    private static let doubtful = try! NSRegularExpression(
        pattern: #"(?<![a-z])(?:kino[ .-]*(?:dab|zvuk|audio)|(?:dab[a-z]*|zvuk|audio)[ .-]*(?:z[ .-]*)?kin[oa](?![a-z]))|possible title match"#)
    private static let clip = try! NSRegularExpression(pattern: #"(?<![a-z])(?:trailer|teaser|ukazk[ay]|sample)(?![a-z])"#)

    /// Jazyk dabingu, ktorý sa dá naozaj pustiť. Samotné „CZ“ v názve súboru môže znamenať aj titulky,
    /// preto stačí jeden zdroj len zo Sosáča alebo so slovom dabing, inak musia byť aspoň dva rôzne.
    /// - Parameter title: vyradí súbory s iným filmom, inak by „Toy Story 3 SK“ bol dabing k piatemu dielu.
    static func language(in groups: [StreamGroup], for title: TitleMatcher? = nil) -> StreamLang? {
        func has(_ r: NSRegularExpression, _ s: String) -> Bool { r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
        var sure: [StreamLang] = []
        var maybe: [String: StreamLang] = [:]
        for s in RankedStreams.build(from: groups, for: title).pool where s.lang == .sk || s.lang == .cz {
            let text = [s.stream.name, s.stream.title, s.stream.description, s.stream.behaviorHints?.filename]
                .compactMap { $0 }.joined(separator: "\n").replacingOccurrences(of: "_", with: " ")
                .folding(options: .diacriticInsensitive, locale: nil).lowercased()
            // Ukážku prezradí veľkosť; slovo „trailer“ môže byť aj v názve filmu.
            if has(doubtful, text) || (s.size.map { $0 < 300e6 } ?? has(clip, text)) { continue }
            let sosac = s.addonName.folding(options: .diacriticInsensitive, locale: nil).lowercased().contains("sosac")
            if sosac || has(explicit, text) { sure.append(s.lang) } else { maybe[s.hint.label] = s.lang }
        }
        if let best = sure.min() { return best }
        guard maybe.count >= 2 else { return nil }
        return maybe.values.filter { $0 == .sk }.count >= 2 ? .sk : .cz
    }

    /// Filmy, ktoré treba teraz skúsiť: najdlhšie neskúšané prvé, každý najviac raz denne.
    static func due(_ films: [MetaItem], records: [String: DubbingRecord], now: Date = Date()) -> [MetaItem] {
        let waiting = films.filter { f in
            guard f.type == "movie", f.id.hasPrefix("tt") else { return false }
            guard let r = records[f.id] else { return true }
            return r.found == nil && now.timeIntervalSince(r.checked) > 20 * 3600
        }
        func last(_ f: MetaItem) -> Date { records[f.id]?.checked ?? .distantPast }
        return Array(waiting.sorted { last($0) < last($1) }.prefix(perRun))
    }

    /// Filmy z Môjho zoznamu, ktorým dabing pribudol, najnovšie prvé.
    static func news(_ films: [MetaItem], records: [String: DubbingRecord], watched: Set<String>, now: Date = Date()) -> [DubbedFilm] {
        let since = now.addingTimeInterval(-Double(days) * 86_400)
        return films.compactMap { f -> (MetaItem, DubbingRecord, Date)? in
            guard let r = records[f.id], let g = r.gained, g > since, r.hidden != true, !watched.contains(f.id) else { return nil }
            return (f, r, g)
        }
        .sorted { $0.2 > $1.2 }
        .map { DubbedFilm(meta: $0.0, caption: spoken($0.1.lang) + " · " + NewEpisodes.ago(NewEpisodes.localDay($0.2), today: NewEpisodes.localDay(now)),
                          isSlovak: $0.1.lang == StreamLang.sk.rawValue) }
    }

    /// Pod plagát v Mojom zozname.
    static func caption(_ r: DubbingRecord?) -> String? {
        guard let r else { return nil }
        if r.found != nil { return spoken(r.lang) }
        return r.missing != nil ? "zatiaľ bez dabingu" : nil
    }

    /// Nie „CZ dabing“: v zozname môže byť aj český film.
    static func spoken(_ lang: Int?) -> String { lang == StreamLang.sk.rawValue ? "po slovensky" : "po česky" }

    /// Do iCloudu idú naposledy skúšané; obe zariadenia vyberú z rovnakých záznamov tie isté.
    static func shared(_ records: [String: DubbingRecord]) -> [String: DubbingRecord] {
        guard records.count > 400 else { return records }
        let newest = records.sorted { $0.value.checked != $1.value.checked ? $0.value.checked > $1.value.checked : $0.key < $1.key }
        return Dictionary(uniqueKeysWithValues: newest.prefix(400).map { ($0.key, $0.value) })
    }
}

/// Strážca dabingu: raz denne pozrie, či filmy z Môjho zoznamu, ktoré dabing nemali, už slovenský alebo český majú.
@MainActor
final class DubbingWatch: ObservableObject {
    @Published private(set) var records: [String: DubbingRecord] = [:]

    private let key = "dubbing.v2"
    /// Do prvej verzie sa zapísal aj dabing iných dielov. Platí z nej len to, že dabing ešte nebol.
    private let oldKey = "dubbing.v1"
    /// Addony, ktoré už niekedy dabing ukázali; bez niektorého z nich sa nedá povedať, že film dabing nemá.
    private let sourcesKey = "dubbing.sources.v1"
    private let kvs = NSUbiquitousKeyValueStore.default
    private var observer: NSObjectProtocol?
    private var running = false
    private var pausedUntil = Date.distantPast

    init() {
        let d = UserDefaults.standard
        records = Self.decode(d.data(forKey: key)) ?? (Self.decode(d.data(forKey: oldKey)) ?? [:]).filter { $0.value.found == nil }
        d.removeObject(forKey: oldKey)
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.pull() }
        }
        pull()
    }

    func hide(_ id: String) {
        records[id]?.hidden = true
        save()
        push()
    }

    /// Volá sa z Domova; keď z neho odídeš (napr. pustíš film), hľadanie sa preruší a nabudúce pokračuje.
    func refresh(films: [MetaItem], addons: [InstalledAddon], delay: Double = 8) async {
        let sources = addons.filter { $0.manifest.resources.contains { $0.name == "stream" } }
        guard Date() >= pausedUntil, !sources.isEmpty, !Dubbing.due(films, records: records).isEmpty else { return }
        // Najprv nech sa načíta Domov a dobehne prerušené hľadanie.
        repeat {
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            if Task.isCancelled { return }
        } while running
        running = true
        defer { running = false }

        let working = await Self.working(sources)
        if Task.isCancelled { return }
        guard !working.isEmpty else {
            pausedUntil = Date().addingTimeInterval(3600)
            return
        }
        let d = UserDefaults.standard
        let usual = Set(d.stringArray(forKey: sourcesKey) ?? []).intersection(sources.map(\.id)).union(working.map(\.id))
        d.set(usual.sorted(), forKey: sourcesKey)

        var changed = false
        for film in Dubbing.due(films, records: records) {
            let (lang, complete, _) = await Self.look(for: film, in: working)
            if Task.isCancelled { break }
            let now = Date()
            var r = records[film.id] ?? DubbingRecord(checked: now)
            r.checked = now
            if let lang {
                r.found = r.found ?? now
                r.lang = lang.rawValue
            } else if complete && usual.count == working.count {
                r.missing = r.missing ?? now
            }
            records[film.id] = r
            changed = true
            save()
        }
        if changed { push() }
    }

    // MARK: Hľadanie (mimo hlavného vlákna, aby sa Domov netrhal)

    /// Addony, ktoré pri skúšobnom filme dabing ukázali.
    private nonisolated static func working(_ addons: [InstalledAddon]) async -> [InstalledAddon] {
        let title = TitleMatcher(Dubbing.control)
        return await streams(for: Dubbing.control, from: addons).groups.filter { Dubbing.language(in: [$0], for: title) != nil }.map(\.addon)
    }

    /// `complete` = všetky addony odpovedali, takže sa dá veriť aj tomu, že dabing nie je.
    nonisolated static func look(for f: MetaItem, in addons: [InstalledAddon]) async -> (lang: StreamLang?, complete: Bool, hasSources: Bool) {
        let year = f.releaseInfo.flatMap { Int($0.prefix(4)) }
        let target = PlaybackTarget(metaId: f.id, type: f.type, name: f.name, poster: f.poster, videoId: f.id,
                                    season: nil, episode: nil, year: year)
        async let title = LocalTitles.shared.matcher(for: target, credential: TMDBStore.savedCredential)
        let r = await streams(for: target, from: addons)
        return (Dubbing.language(in: r.groups, for: await title), r.complete, !r.groups.isEmpty)
    }

    private nonisolated static func streams(for target: PlaybackTarget, from addons: [InstalledAddon]) async -> (groups: [StreamGroup], complete: Bool) {
        await withTaskGroup(of: (InstalledAddon, SourceBridge.Result?).self) { group in
            for a in addons {
                group.addTask { (a, await withDeadline(seconds: 20) { await AddonStore.streams(from: a, for: target) }) }
            }
            var groups: [StreamGroup] = []
            var complete = true
            for await (a, r) in group {
                if r?.failed ?? true { complete = false }
                if let r, !r.streams.isEmpty { groups.append(StreamGroup(addon: a, streams: r.streams)) }
            }
            return (groups, complete)
        }
    }

    // MARK: Ukladanie a iCloud

    private static func decode(_ data: Data?) -> [String: DubbingRecord]? {
        data.flatMap { try? JSONDecoder().decode([String: DubbingRecord].self, from: $0) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(Dubbing.shared(records)) { UserDefaults.standard.set(data, forKey: key) }
    }

    private func push() {
        guard let data = try? JSONEncoder().encode(Dubbing.shared(records)) else { return }
        kvs.set(data, forKey: key)
        kvs.synchronize()
    }

    private func pull() {
        let cloud = Self.decode(kvs.data(forKey: key)) ?? [:]
        let all = records.merging(cloud) { $0.merged(with: $1) }
        if all != records {
            records = all
            save()
        }
        if Dubbing.shared(all) != cloud { push() }
    }
}
