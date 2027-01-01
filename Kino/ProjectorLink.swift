#if os(iOS)
import CryptoKit
#endif
import Foundation
#if os(iOS)
import Network
import UIKit
#endif

/// Prenos addonov, TMDB kľúča, zoznamu a rozpozeraných filmov do Kina na Samsung televízore alebo projektore.
/// Televízor sa pripojí na iPhone v domácej sieti, ukáže číslo a údaje dostane až po potvrdení, zašifrované len preňho.
enum ProjectorLink {
    static let port: UInt16 = 8099
    static let site = "https://durkooo.github.io/kino-app/"

    // MARK: Číslo namiesto adresy

    /// 192.168.x.y → x · 256 + y, najviac päť číslic. Iné domáce siete majú číslo dlhšie.
    static func code(for ip: String) -> Int? {
        let p = ip.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }.map(Int.init)
        guard p.count == 4 else { return nil }
        let tail = p[2] * 256 + p[3]
        if p[0] == 192, p[1] == 168 { return tail }
        if p[0] == 172, (16...31).contains(p[1]) { return 1_000_000 + (p[1] - 16) * 65_536 + tail }
        if p[0] == 10 { return 100_000_000 + p[1] * 65_536 + tail }
        return nil
    }

    /// „41 482“
    static func grouped(_ code: Int) -> String {
        var out = ""
        for (i, c) in String(code).reversed().enumerated() {
            if i > 0, i % 3 == 0 { out.append("\u{a0}") }
            out.append(c)
        }
        return String(out.reversed())
    }

    // MARK: Otázky z televízora

    struct Request: Equatable {
        let method: String
        let path: String
        /// Verejný kľúč televízora z adresy.
        let key: Data?
    }

    /// nil = hlavička ešte neprišla celá alebo to nie je HTTP.
    static func parse(_ data: Data) -> Request? {
        guard let text = String(data: data, encoding: .utf8), text.contains("\r\n\r\n"),
              let line = text.components(separatedBy: "\r\n").first else { return nil }
        let parts = line.split(separator: " ")
        guard parts.count == 3, parts[2].hasPrefix("HTTP/"), let url = URLComponents(string: String(parts[1])) else { return nil }
        let key = url.queryItems?.first { $0.name == "k" }?.value.flatMap(decode)
        // Nestlačený bod na krivke P-256.
        return Request(method: String(parts[0]), path: url.path, key: key?.count == 65 && key?.first == 4 ? key : nil)
    }

    static func decode(_ s: String) -> Data? {
        let t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        return Data(base64Encoded: t + String(repeating: "=", count: (4 - t.count % 4) % 4))
    }

    static func encode(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Štyri číslice z odtlačku kľúča. Rovnaké musia byť na televízore aj na iPhone.
    static func check(_ digest: some Sequence<UInt8>) -> String {
        let n = digest.prefix(4).reduce(0) { ($0 << 8 | Int($1)) % 10_000 }
        return String(repeating: "0", count: max(0, 4 - String(n).count)) + String(n)
    }

    // MARK: Čo sa prenáša

    static func payload(addons: [String], tmdb: String, webshare: SourceAccount? = nil, sosac: SourceAccount? = nil, watchlist: [MetaItem], progress: [WatchProgress], watched: Set<String>,
                        layout: HomeLayout = HomeLayout(), reports: [MetaItem] = []) -> Data {
        func ms(_ d: Date) -> Int { Int(d.timeIntervalSince1970 * 1000) }
        let list = watchlist.prefix(150).enumerated().map { i, m -> [String: Any] in
            var o: [String: Any] = ["id": m.id, "type": m.type, "name": m.name, "added": ms(Date()) - i]
            o["poster"] = m.poster
            o["year"] = m.releaseInfo.flatMap { Int($0.prefix(4)) }
            return o
        }
        let rows = progress.filter { $0.moved != true }.sorted { $0.updated > $1.updated }.prefix(120).map { p -> [String: Any] in
            var o: [String: Any] = ["videoId": p.videoId, "metaId": p.metaId, "type": p.type, "name": p.name,
                                    "position": Int(p.position), "duration": Int(p.duration), "updated": ms(p.updated)]
            o["localName"] = p.localName
            o["poster"] = p.poster
            o["season"] = p.season
            o["episode"] = p.episode
            o["year"] = p.year
            o["dismissed"] = p.dismissed
            o["next"] = p.next.map { ["videoId": $0.videoId, "season": $0.season, "episode": $0.episode] as [String: Any] }
            // FastShare na televízore nie je, tento zdroj by tam nenašlo.
            if let s = p.source { o["source"] = ["addon": s.addon, "lang": s.lang, "quality": s.quality, "label": String(s.label.prefix(120))] as [String: Any] }
            return o
        }
        let sent = Set(rows.compactMap { $0["videoId"] as? String })
        var all: [String: Any] = ["v": 1, "addons": addons, "tmdb": tmdb, "list": list, "progress": rows,
                                  "watched": Array(watched.subtracting(sent).sorted().prefix(800))]
        // Heslá v tom nie sú, Webshare aj Streamuj.tv prijímajú ich odtlačok.
        if let webshare { all["webshare"] = ["login": webshare.login, "key": webshare.password] }
        if let sosac { all["sosac"] = ["login": sosac.login, "key": sosac.password] }
        if !layout.isOriginal { all["lists"] = ["order": layout.order, "hidden": layout.hidden] }
        all["hideWatched"] = !layout.showsWatched
        if !reports.isEmpty { all["reports"] = reports.prefix(200).map { [$0.id, $0.type] } }
        return (try? JSONSerialization.data(withJSONObject: all)) ?? Data()
    }

    // MARK: Stránka pre prehliadač v televízore

    /// Bez kľúča len vysvetlí, čo treba; s kľúčom čaká na potvrdenie a potom sa vráti do Kina.
    static func page(check: String?) -> String {
        """
        <!DOCTYPE html><html lang="sk"><meta charset="utf-8"><title>Kino</title><meta name="viewport" content="width=device-width">\
        <style>body{margin:0;height:100vh;display:grid;place-content:center;justify-items:center;gap:3vh;background:#121217;color:#fff;\
        font:500 4vh/1.35 system-ui,sans-serif;text-align:center}b{font-size:16vh;line-height:1;letter-spacing:.06em}a{color:#ffd157}</style>\
        <p id="t">\(check == nil ? "Prenos sa začína v Kine na televízore." : "Na iPhone povoľte prenos pre číslo")</p>\
        <b id="c">\(check ?? "")</b><p><a href="\(site)">Späť do Kina</a></p>
        """ + (check == nil ? "" : """
        <script>const t=document.getElementById('t'),c=document.getElementById('c');let bad=0;
        async function ask(){try{const r=await(await fetch('/data'+location.search,{cache:'no-store'})).json();bad=0;
        if(r.state==='ok'){t.textContent='Hotovo, vraciam sa do Kina…';location.replace('\(site)#prenos='+r.data);return}
        if(r.state==='no'){t.textContent='Prenos bol na iPhone zamietnutý.';c.textContent='';return}
        if(r.state==='busy')t.textContent='iPhone čaká na iný televízor, chvíľu počkajte.'}
        catch(e){if(++bad>8)t.textContent='iPhone neodpovedá. Nechajte na ňom otvorené Kino na televízore.'}
        setTimeout(ask,1000)}ask()</script>
        """)
    }
}

#if os(iOS)
extension ProjectorLink {
    /// Adresa iPhonu vo Wi-Fi.
    static func wifiAddress() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var next = list
        while let i = next?.pointee {
            next = i.ifa_next
            guard let a = i.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), String(cString: i.ifa_name) == "en0" else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(a, socklen_t(a.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 { return String(cString: host) }
        }
        return nil
    }

    /// Zašifruje údaje tak, že ich otvorí len televízor, ktorý o ne požiadal.
    static func seal(_ data: Data, for key: Data) throws -> String {
        let theirs = try P256.KeyAgreement.PublicKey(x963Representation: key)
        let mine = P256.KeyAgreement.PrivateKey()
        let secret = try mine.sharedSecretFromKeyAgreement(with: theirs)
            .hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: Data("kino-prenos-1".utf8), outputByteCount: 32)
        guard let box = try AES.GCM.seal(data, using: secret).combined else { throw URLError(.cannotParseResponse) }
        return encode(mine.publicKey.x963Representation + box)
    }
}

/// Čaká na televízor, kým je obrazovka prenosu otvorená.
@MainActor
final class ProjectorServer: ObservableObject {
    enum Phase: Equatable {
        case starting, noWiFi, blocked, ready(code: Int)
        /// Televízor žiada o údaje a ukazuje toto číslo.
        case asked(check: String)
        case sending, done, refused
    }

    @Published private(set) var phase = Phase.starting

    private var listener: NWListener?
    /// Televízor, ktorý sa pýta, a kedy sa ozval naposledy.
    private var asking: (key: Data, seen: Date)?
    private var answer: String?
    private var code: Int?
    private let payload: () -> Data

    init(payload: @escaping () -> Data) { self.payload = payload }

    func start() {
        stop()
        guard let ip = ProjectorLink.wifiAddress(), let code = ProjectorLink.code(for: ip) else {
            phase = .noWiFi
            return
        }
        self.code = code
        let options = NWParameters.tcp
        options.allowLocalEndpointReuse = true
        guard let port = NWEndpoint.Port(rawValue: ProjectorLink.port), let l = try? NWListener(using: options, on: port) else {
            phase = .blocked
            return
        }
        l.stateUpdateHandler = { [weak self, weak l] state in
            Task { @MainActor in
                guard let self, let l, self.listener === l else { return }
                switch state {
                case .ready: self.phase = .ready(code: code)
                case .failed, .waiting: self.phase = .blocked
                default: break
                }
            }
        }
        l.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .main)
            Task { @MainActor in self?.read(connection, Data()) }
        }
        listener = l
        l.start(queue: .main)
    }

    func stop() {
        listener?.cancel()
        listener = nil
        asking = nil
        answer = nil
        phase = .starting
    }

    func approve() {
        guard let key = asking?.key, case .asked = phase else { return }
        guard let sealed = try? ProjectorLink.seal(payload(), for: key) else { return refuse() }
        answer = sealed
        phase = .sending
    }

    func refuse() { phase = .refused }

    /// Po dokončení alebo zamietnutí čaká na ďalší televízor.
    func again() {
        asking = nil
        answer = nil
        if let code { phase = .ready(code: code) }
    }

    // MARK: Spojenie

    private func read(_ c: NWConnection, _ before: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            Task { @MainActor in
                let all = before + (data ?? Data())
                if let r = ProjectorLink.parse(all) {
                    self?.reply(to: r, c)
                } else if isComplete || error != nil || all.count > 16_384 || self == nil {
                    c.cancel()
                } else {
                    self?.read(c, all)
                }
            }
        }
    }

    private func reply(to r: ProjectorLink.Request, _ c: NWConnection) {
        switch (r.method, r.path) {
        case ("OPTIONS", _): send(c, status: "204 No Content", type: nil, "")
        case ("GET", "/"): send(c, type: "text/html; charset=utf-8", ProjectorLink.page(check: r.key.map(Self.check)))
        case ("GET", "/data"):
            guard let key = r.key else { return send(c, status: "400 Bad Request", type: nil, "") }
            send(c, type: "application/json", state(for: key))
        default: send(c, status: "404 Not Found", type: nil, "")
        }
    }

    private static func check(_ key: Data) -> String { ProjectorLink.check(SHA256.hash(data: key)) }

    private func state(for key: Data) -> String {
        if asking?.key != key {
            // Druhý televízor nesmie vymeniť číslo, ktoré sa práve potvrdzuje.
            if let asking, Date().timeIntervalSince(asking.seen) < 6 {
                switch phase {
                case .asked, .sending: return #"{"state":"busy"}"#
                default: break
                }
            }
            answer = nil
            phase = .asked(check: Self.check(key))
        }
        asking = (key, Date())
        if phase == .refused { return #"{"state":"no"}"# }
        guard let answer else { return #"{"state":"wait","check":"\#(Self.check(key))"}"# }
        phase = .done
        return #"{"state":"ok","data":"\#(answer)"}"#
    }

    private func send(_ c: NWConnection, status: String = "200 OK", type: String?, _ body: String) {
        let body = Data(body.utf8)
        let head = ["HTTP/1.1 \(status)", type.map { "Content-Type: \($0)" }, "Content-Length: \(body.count)", "Connection: close", "Cache-Control: no-store",
                    // Nainštalované Kino sa pýta priamo, bez stránky z iPhonu.
                    "Access-Control-Allow-Origin: *", "Access-Control-Allow-Headers: *", "Access-Control-Allow-Private-Network: true"]
        c.send(content: Data((head.compactMap { $0 }.joined(separator: "\r\n") + "\r\n\r\n").utf8) + body, completion: .contentProcessed { _ in c.cancel() })
    }
}
#endif
