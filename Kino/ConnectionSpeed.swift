import Foundation
#if canImport(Network)
import Network
#endif

/// Nameraná rýchlosť jednotlivých zdrojov. Pomalý býva skôr server so súbormi než samotný internet, preto má každý vlastnú.
/// Platí len na pripojení, na ktorom sa merala, a na iné zariadenia sa neprenáša.
struct ConnectionSpeed: Codable, Hashable {
    enum Link: String, Codable, CaseIterable {
        case wifi, cellular, wired, other

        /// „Zmerané 3. 1. na Wi-Fi“
        var label: String {
            switch self {
            case .wifi: return "na Wi-Fi"
            case .cellular: return "na mobilných dátach"
            case .wired: return "na kábli"
            case .other: return "na tomto pripojení"
            }
        }
    }

    /// Názov addonu → bity za sekundu.
    var sources: [String: Double]
    var date = Date()

    // MARK: Aký veľký súbor sa stihne

    /// Akčné scény potrebujú viac ako priemer súboru, preto treba rezervu.
    static let reserve = 1.5

    /// Keď dĺžku nepoznáme: film dve hodiny, časť seriálu trištvrte hodiny.
    static func usualLength(isEpisode: Bool) -> Double { isEpisode ? 45 * 60 : 2 * 3600 }

    static func maxSize(speed: Double, length: Double) -> Double { speed / 8 * length / reserve }

    /// Film by sa z tohto zdroja pravdepodobne sekal. Čo sa nemeralo, to sa neobmedzuje.
    func isHeavy(size: Double?, from addon: String, length: Double) -> Bool {
        guard let size, let speed = sources[addon] else { return false }
        return size > Self.maxSize(speed: speed, length: length)
    }

    // MARK: Uloženie

    private static let key = "connectionSpeed.v1"
    /// Pripojenie sa časom mení a staré meranie by zbytočne vyraďovalo dobré súbory.
    static let validity: Double = 30 * 86_400

    static func saved(on link: Link?) -> ConnectionSpeed? { link.flatMap { all[$0.rawValue] } }

    static func save(_ speed: ConnectionSpeed?, on link: Link) {
        var a = all
        a[link.rawValue] = speed
        UserDefaults.standard.set(try? JSONEncoder().encode(a), forKey: key)
    }

    private static var all: [String: ConnectionSpeed] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([String: ConnectionSpeed].self, from: $0) } ?? [:]
    }

    func isOld(now: Date = Date()) -> Bool { now.timeIntervalSince(date) > Self.validity }

    /// Meranie, ktoré platí pre súčasné pripojenie.
    static var current: ConnectionSpeed? { saved(on: Link.current).flatMap { $0.isOld() ? nil : $0 } }

    /// „48 Mb/s“, „3,5 Mb/s“
    static func format(_ speed: Double) -> String {
        let m = speed / 1e6
        return (m >= 10 ? String(Int(m.rounded())) : String(format: "%.1f", m).replacingOccurrences(of: ".", with: ",")) + " Mb/s"
    }

    /// Čo taká rýchlosť znamená pri dvojhodinovom filme.
    static func meaning(_ speed: Double) -> String {
        let size = maxSize(speed: speed, length: usualLength(isEpisode: false))
        if size >= VideoQuality.maxSize { return "Stačí na všetky filmy." }
        if size < 0.7e9 { return "Na plynulé pozeranie je to málo." }
        return "Plynulo pôjdu filmy asi do \(VideoQuality.format(size))."
    }
}

extension ConnectionSpeed.Link {
    #if canImport(Network)
    private static let monitor: NWPathMonitor = {
        let m = NWPathMonitor()
        m.start(queue: .global(qos: .utility))
        return m
    }()

    /// Prvá odpoveď prichádza až chvíľu po spustení, preto sa sledovanie zapína hneď so štartom appky.
    static func watch() { _ = monitor }

    static var current: Self? {
        let p = monitor.currentPath
        guard p.status != .unsatisfied else { return nil }
        if p.usesInterfaceType(.wifi) { return .wifi }
        if p.usesInterfaceType(.cellular) { return .cellular }
        return p.usesInterfaceType(.wiredEthernet) ? .wired : .other
    }
    #endif
}

// MARK: - Meranie

/// Stiahne kúsok súboru a zmeria, ako rýchlo ide. Jedným spojením, tak ako ho pýta prehrávač.
/// Všetko sa číta a mení len v rade úloh, ktorú dostane `URLSession`.
final class DownloadMeter: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let seconds: Double, limit: Int
    /// Rozbeh spojenia sa neráta.
    private let warmUp: Double
    private var first: Date?
    private var warm: (date: Date, bytes: Int)?
    private var total = 0
    private var done: CheckedContinuation<Double?, Never>?
    /// Zastaviť sa dá aj skôr, než sa sťahovanie rozbehne.
    private var isOver = false

    private init(seconds: Double, limit: Int) {
        self.seconds = seconds
        self.limit = limit
        warmUp = min(1, seconds / 4)
    }

    /// Bity za sekundu; nil = server súbor neposlal.
    static func speed(of request: URLRequest, configuration: URLSessionConfiguration = .ephemeral,
                      seconds: Double = 6, limit: Int = 60_000_000) async -> Double? {
        configuration.timeoutIntervalForRequest = 12
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        let meter = DownloadMeter(seconds: seconds, limit: limit)
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let session = URLSession(configuration: configuration, delegate: meter, delegateQueue: queue)
        let task = session.dataTask(with: request)
        defer { session.invalidateAndCancel() }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { c in
                queue.addOperation {
                    guard !meter.isOver else { return c.resume(returning: nil) }
                    meter.done = c
                    task.resume()
                }
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let isFile = [200, 206].contains((response as? HTTPURLResponse)?.statusCode ?? 0) && response.mimeType?.hasPrefix("text/") != true
        completionHandler(isFile ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard done != nil else { return }
        let now = Date()
        let start = first ?? now
        first = start
        total += data.count
        if warm == nil, now.timeIntervalSince(start) >= warmUp { warm = (now, total) }
        if now.timeIntervalSince(start) >= seconds || total >= limit {
            finish(at: now)
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        isOver = true
        finish(at: Date())
    }

    private func finish(at now: Date) {
        guard let done else { return }
        self.done = nil
        done.resume(returning: result(at: now))
    }

    private func result(at now: Date) -> Double? {
        // Z pár kilobajtov sa rýchlosť určiť nedá.
        guard let first, total >= 200_000 else { return nil }
        if let warm, now.timeIntervalSince(warm.date) >= warmUp { return Double(total - warm.bytes) * 8 / now.timeIntervalSince(warm.date) }
        return Double(total) * 8 / max(now.timeIntervalSince(first), 0.05)
    }
}

/// Skúška rýchlosti v Nastaveniach. Meria sa na skúšobnom filme zo skutočných zdrojov, po jednom, aby sa navzájom nebrzdili.
@MainActor
final class SpeedCheck: ObservableObject {
    struct Row: Identifiable, Hashable {
        let name: String
        var speed: Double?
        var note: String?
        var id: String { name }
    }

    @Published private(set) var rows: [Row] = []
    /// Čo sa práve deje, nil = nič.
    @Published private(set) var step: String?
    @Published private(set) var link: ConnectionSpeed.Link?
    @Published private(set) var date: Date?

    var isOld: Bool { date.map { ConnectionSpeed(sources: [:], date: $0).isOld() } ?? false }

    /// Posledné meranie na súčasnom pripojení.
    func load(on link: ConnectionSpeed.Link?) {
        let saved = ConnectionSpeed.saved(on: link)
        self.link = link
        date = saved?.date
        rows = (saved?.sources ?? [:]).sorted { $0.key < $1.key }.map { Row(name: $0.key, speed: $0.value) }
    }

    func forget() {
        if let link { ConnectionSpeed.save(nil, on: link) }
        load(on: link)
    }

    func run(_ addons: AddonStore, on link: ConnectionSpeed.Link?) async {
        guard step == nil else { return }
        let before = (rows, date)
        self.link = link
        rows = []
        date = nil
        step = "Hľadám skúšobný film…"
        defer { step = nil }
        let sources = addons.sources
        let found = await addons.ranked(for: Dubbing.control).streams
        var measured: [String: Double] = [:]
        for s in sources where !Task.isCancelled {
            step = "Meriam \(s.manifest.name)…"
            let r = await Self.measure(s, in: found)
            if Task.isCancelled { break }
            measured[s.manifest.name] = r.speed
            rows.append(r)
        }
        // Prerušené meranie ani výpadok nezahodí to predošlé.
        guard !Task.isCancelled else { return (rows, date) = before }
        guard let link, !measured.isEmpty else { return }
        let result = ConnectionSpeed(sources: measured)
        ConnectionSpeed.save(result, on: link)
        date = result.date
    }

    private static func measure(_ source: InstalledAddon, in found: RankedStreams) async -> Row {
        let name = source.manifest.name
        // Z malého súboru sa nestihne stiahnuť dosť; zoznam pre prehrávače (m3u8) súborom nie je.
        let files = (found.items + found.unsure + found.hiddenSD + found.others)
            .filter { $0.id.hasPrefix(source.id + "#") && ($0.size ?? 1e9) > 300e6 && $0.stream.url?.contains(".m3u8") == false }
        guard !files.isEmpty else { return Row(name: name, note: "Skúšobný film v ňom teraz nie je.") }
        var problem: SourceProblem?
        // Jeden súbor môže byť zmazaný alebo na pokazenom serveri.
        for f in files.prefix(3) where !Task.isCancelled {
            guard let url = f.stream.url.flatMap(URL.init(string:)) else { continue }
            var request = URLRequest(url: url), configuration = URLSessionConfiguration.ephemeral
            if let own = BuiltInSource.of(source) {
                do { (request, configuration) = try await own.download(of: f.stream) } catch {
                    problem = SourceProblem(error)
                    continue
                }
            }
            for (k, v) in f.stream.behaviorHints?.proxyHeaders?.request ?? [:] { request.setValue(v, forHTTPHeaderField: k) }
            if let speed = await DownloadMeter.speed(of: request, configuration: configuration) { return Row(name: name, speed: speed) }
        }
        if let problem { return Row(name: name, note: problem.sentence) }
        return Row(name: name, note: "Súbor sa nepodarilo stiahnuť.")
    }
}
