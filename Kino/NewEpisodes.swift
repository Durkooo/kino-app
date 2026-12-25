import Foundation

struct AiredEpisode: Codable, Hashable {
    var videoId: String
    var season: Int
    var episode: Int
    /// yyyy-MM-dd
    var released: String
}

/// Nedávno odvysielané a ohlásené časti jedného seriálu.
struct SeriesNews: Codable, Hashable {
    var seriesId: String
    var name: String
    var poster: String?
    var episodes: [AiredEpisode]
}

struct NewEpisodeItem: Identifiable, Hashable {
    let meta: MetaItem
    /// Prvá nevidená nová časť (detail sa otvorí na nej).
    let season: Int
    let episode: Int
    let videoIds: [String]
    let caption: String
    let released: String
    var id: String { meta.id }
}

/// Jeden seriál v jednom dni kalendára.
struct CalendarEntry: Identifiable, Hashable {
    let meta: MetaItem
    let day: String
    /// Prvá časť, ktorá v ten deň vyjde.
    let season: Int
    let episode: Int
    /// „S2E5“, „S3E1–E8“
    let episodes: String
    var id: String { meta.id + day }
}

struct CalendarDay: Identifiable, Hashable {
    let day: String
    let title: String
    let entries: [CalendarEntry]
    var id: String { day }
}

enum NewEpisodes {
    /// Ako dlho je časť „nová“.
    static let days = 21
    /// Ako ďaleko dopredu siaha kalendár.
    static let horizon = 90

    static func windowStart(now: Date = Date()) -> String { day(now.addingTimeInterval(-Double(days) * 86_400)) }

    static func windowEnd(now: Date = Date()) -> String { day(now.addingTimeInterval(Double(horizon) * 86_400)) }

    static func episodes(in videos: [Video], from: String, to: String) -> [AiredEpisode] {
        videos.compactMap { v -> AiredEpisode? in
            guard let r = v.released, r.count >= 10, (v.season ?? 1) > 0 else { return nil }
            let d = String(r.prefix(10))
            guard d >= from, d <= to else { return nil }
            return AiredEpisode(videoId: v.id, season: v.season ?? 1, episode: v.episodeNumber, released: d)
        }
        .sorted { $0.season != $1.season ? $0.season < $1.season : $0.episode < $1.episode }
    }

    /// Seriály s nevidenou novou časťou, najnovšie prvé.
    /// `offered` = časti, ktoré už ponúka „Pokračovať v pozeraní“ (aby neboli na obrazovke dvakrát).
    static func items(from news: [SeriesNews], watched: Set<String>, offered: Set<String>, now: Date = Date()) -> [NewEpisodeItem] {
        let from = windowStart(now: now), today = day(now)
        return news.compactMap { s -> NewEpisodeItem? in
            let fresh = s.episodes.filter { $0.released >= from && $0.released <= today && !watched.contains($0.videoId) }
            guard let first = fresh.first, let last = fresh.map(\.released).max(),
                  !offered.contains(first.videoId) else { return nil }
            let caption = fresh.count == 1
                ? "S\(first.season)E\(first.episode) · \(ago(first.released, now: now))"
                : plural(fresh.count, "nová časť", "nové časti", "nových častí")
            return NewEpisodeItem(meta: MetaItem(id: s.seriesId, type: "series", name: s.name, poster: s.poster),
                                  season: first.season, episode: first.episode, videoIds: fresh.map(\.videoId), caption: caption, released: last)
        }
        .sorted { $0.released > $1.released }
    }

    /// Od dneška dopredu, po dňoch. Časti jedného seriálu v ten istý deň sú spolu.
    static func calendar(from news: [SeriesNews], now: Date = Date(), limit: Int = 40) -> [CalendarDay] {
        let today = day(now), end = windowEnd(now: now)
        var byDay: [String: [CalendarEntry]] = [:]
        for s in news {
            let upcoming = Dictionary(grouping: s.episodes.filter { $0.released >= today && $0.released <= end }, by: \.released)
            for (d, eps) in upcoming {
                guard let first = eps.first else { continue }
                let meta = MetaItem(id: s.seriesId, type: "series", name: s.name, poster: s.poster)
                byDay[d, default: []].append(CalendarEntry(meta: meta, day: d, season: first.season, episode: first.episode, episodes: label(eps)))
            }
        }
        var left = limit
        var out: [CalendarDay] = []
        for d in byDay.keys.sorted() where left > 0 {
            let entries = Array((byDay[d] ?? []).sorted { $0.meta.name < $1.meta.name }.prefix(left))
            left -= entries.count
            out.append(CalendarDay(day: d, title: dayTitle(d, now: now), entries: entries))
        }
        return out
    }

    private static func label(_ eps: [AiredEpisode]) -> String {
        guard let first = eps.first, let last = eps.last else { return "" }
        if eps.count == 1 { return "S\(first.season)E\(first.episode)" }
        if first.season == last.season, last.episode - first.episode == eps.count - 1 {
            return "S\(first.season)E\(first.episode)–E\(last.episode)"
        }
        return plural(eps.count, "časť", "časti", "častí")
    }

    static func dayTitle(_ day: String, now: Date) -> String {
        guard let d = formatter.date(from: day), let today = formatter.date(from: Self.day(now)) else { return day }
        let date = dayFormatter.string(from: d)
        switch Int((d.timeIntervalSince(today) / 86_400).rounded()) {
        case 0: return "Dnes · \(date)"
        case 1: return "Zajtra · \(date)"
        default: return date.prefix(1).uppercased() + date.dropFirst()
        }
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEEE d. M."
        f.locale = Locale(identifier: "sk_SK")
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    static func ago(_ released: String, now: Date) -> String { ago(released, today: day(now)) }

    static func ago(_ released: String, today: String) -> String {
        guard let d = formatter.date(from: released), let today = formatter.date(from: today) else { return released }
        let n = Int((today.timeIntervalSince(d) / 86_400).rounded())
        switch n {
        case ...0: return "dnes"
        case 1: return "včera"
        default: return "pred \(n) dňami"
        }
    }

    /// „zajtra“, „v piatok 1. 1.“, „8. 3. 2027“
    static func airs(_ day: String, today: String) -> String {
        guard let d = formatter.date(from: day), let t = formatter.date(from: today) else { return day }
        let n = Int((d.timeIntervalSince(t) / 86_400).rounded())
        if n == 1 { return "zajtra" }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let c = cal.dateComponents([.day, .month, .year, .weekday], from: d)
        let date = "\(c.day ?? 0). \(c.month ?? 0)."
        guard n > 1 && n < 7 else { return "\(date) \(c.year ?? 0)" }
        let names = ["v nedeľu", "v pondelok", "v utorok", "v stredu", "vo štvrtok", "v piatok", "v sobotu"]
        return "\(names[(c.weekday ?? 1) - 1]) \(date)"
    }

    /// Dnešný deň podľa hodín zariadenia.
    static func localDay(_ d: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func day(_ d: Date) -> String { formatter.string(from: d) }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()
}

/// Zisťuje nové a ohlásené časti sledovaných seriálov. Výsledok si pamätá, addony sa pýta najviac raz za 3 hodiny.
@MainActor
final class NewEpisodesModel: ObservableObject {
    private struct Cache: Codable {
        var checked: Date
        var ids: [String]
        var news: [SeriesNews]
    }

    @Published private(set) var news: [SeriesNews] = []
    /// Časti, ktoré používateľ z riadka odstránil.
    @Published private(set) var hidden: Set<String>
    private let hiddenKey = "newEpisodes.hidden.v1"
    private var checked = Date.distantPast
    private var checkedIds: Set<String> = []
    private var running = false
    private let key = "newEpisodes.v2"

    init() {
        hidden = Set(UserDefaults.standard.stringArray(forKey: hiddenKey) ?? [])
        if let data = UserDefaults.standard.data(forKey: key), let c = try? JSONDecoder().decode(Cache.self, from: data) {
            news = c.news
            checked = c.checked
            checkedIds = Set(c.ids)
        }
    }

    func hide(_ item: NewEpisodeItem) {
        // Staré záznamy, ktoré už v okne nie sú, netreba držať.
        let known = Set(news.flatMap(\.episodes).map(\.videoId))
        hidden = hidden.intersection(known).union(item.videoIds)
        UserDefaults.standard.set(Array(hidden), forKey: hiddenKey)
    }

    func refresh(series: [MetaItem], addons: AddonStore) async {
        guard !running, !series.isEmpty, !addons.addons.isEmpty else { return }
        let ids = Set(series.map(\.id))
        let stale = Date().timeIntervalSince(checked) > 3 * 3600
        // Pri pridaní seriálu stačí zistiť len ten nový.
        let todo = stale ? series : series.filter { !checkedIds.contains($0.id) }
        guard !todo.isEmpty else { return }
        running = true
        defer { running = false }

        let from = NewEpisodes.windowStart(), to = NewEpisodes.windowEnd()
        var found = Dictionary(news.map { ($0.seriesId, $0) }, uniquingKeysWith: { a, _ in a })
        var done = checkedIds
        var answered = false
        // Po štyroch, nech sa pri štarte nezahltí sieť.
        for start in stride(from: 0, to: todo.count, by: 4) {
            let batch = Array(todo[start..<min(start + 4, todo.count)])
            let results = await withTaskGroup(of: (MetaItem, MetaItem?).self) { group in
                for s in batch { group.addTask { (s, await addons.meta(type: s.type, id: s.id)) } }
                var out: [(MetaItem, MetaItem?)] = []
                for await r in group { out.append(r) }
                return out
            }
            if Task.isCancelled { return }
            for (s, meta) in results {
                // Keď addon neodpovie, ostane posledný známy stav.
                guard let meta else { continue }
                answered = true
                done.insert(s.id)
                found[s.id] = SeriesNews(seriesId: s.id, name: s.name, poster: s.poster ?? meta.poster,
                                         episodes: NewEpisodes.episodes(in: meta.videos ?? [], from: from, to: to))
            }
        }
        news = series.compactMap { found[$0.id] }.filter { !$0.episodes.isEmpty }
        checkedIds = done.intersection(ids)
        if stale && answered { checked = Date() }
        if let data = try? JSONEncoder().encode(Cache(checked: checked, ids: Array(checkedIds), news: news)) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
