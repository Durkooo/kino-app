import Foundation

/// Hľadanie zdrojov k jednému filmu alebo časti. Začne ho už detail a „Prehrať“ sa k nemu len pridá,
/// takže čas, kým sa vyberá, sa nestratí.
@MainActor
final class SourceSearch {
    private(set) var streams = RankedStreams()
    private(set) var notes: [String] = []
    /// Hľadá sa už dlhšie; na pomalé addony netreba čakať, ak je čo prehrať.
    private(set) var isLate = false
    private(set) var isDone = false
    /// Odpovedali všetky addony. Nie nevyhnutne tým, že niečo majú.
    private(set) var isComplete = false
    private var finished = Date.distantPast
    private var listeners: [AsyncStream<Void>.Continuation] = []

    init(_ target: PlaybackTarget, addons: AddonStore) {
        Task {
            let r = await addons.ranked(for: target) { found, late in
                self.streams = found
                self.isLate = late
                for l in self.listeners { l.yield() }
                return false
            }
            streams = r.streams
            notes = r.notes
            isComplete = r.isComplete
            isDone = true
            finished = Date()
            for l in listeners {
                l.yield()
                l.finish()
            }
            listeners = []
        }
    }

    /// Niektorý súbor sa medzitým nahlásil alebo vrátil.
    fileprivate func apply(_ reported: ReportedFiles) { streams = streams.applying(reported) }

    /// Ohlási sa hneď a potom po každej odpovedi. Skončí sa spolu s hľadaním.
    func changes() -> AsyncStream<Void> {
        let (stream, out) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        out.yield()
        if isDone { out.finish() } else { listeners.append(out) }
        return stream
    }

    /// Bežiace alebo čerstvé a úplné. Po výpadku addonu sa hľadá odznova.
    fileprivate func isUsable(_ now: Date) -> Bool {
        !isDone || (isComplete && !(streams.items.isEmpty && streams.reported.isEmpty) && now.timeIntervalSince(finished) < SourceSearches.validity)
    }
}

@MainActor
final class SourceSearches {
    static let shared = SourceSearches()
    /// Odkazy na videá časom prestávajú platiť.
    nonisolated static let validity: Double = 10 * 60

    private struct Key: Hashable {
        let target: PlaybackTarget, sources: [String], accounts: [BuiltInSource: SourceAccount], working: [String], speed: ConnectionSpeed?
    }

    private var searches: [Key: SourceSearch] = [:]

    func search(for target: PlaybackTarget, addons: AddonStore, now: Date = Date()) -> SourceSearch {
        searches = searches.filter { $0.value.isUsable(now) }
        let key = Key(target: target, sources: addons.sources.map(\.id), accounts: addons.accounts,
                      working: addons.workingSources.map(\.id), speed: ConnectionSpeed.current)
        if let s = searches[key] {
            s.apply(addons.reported(for: target))
            return s
        }
        let s = SourceSearch(target, addons: addons)
        searches[key] = s
        return s
    }
}
