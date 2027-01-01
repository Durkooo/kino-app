import Foundation
// Prenos do televízora: číslo z adresy, HTTP otázka, kontrolné číslo a obsah. Výstupy porovnáva webtest/beh_prenos.js so stránkou.
var bad = 0, n = 0
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { n += 1; if a != b { bad += 1; print("✗ \(what): \(a) ≠ \(b)") } }
eq(ProjectorLink.code(for: "192.168.1.50"), 306, "bežná adresa"); eq(ProjectorLink.code(for: "192.168.0.7"), 7, "nízka"); eq(ProjectorLink.code(for: "192.168.255.254"), 65534, "vysoká")
eq(ProjectorLink.code(for: "10.0.0.5"), 100_000_005, "10."); eq(ProjectorLink.code(for: "172.20.10.3"), 1_264_707, "172.")
for x in ["169.254.1.1", "8.8.8.8", "172.32.0.1", "192.168.1", "192.168.1.300", "fe80::1", ""] { eq(ProjectorLink.code(for: x), nil, x) }
eq(ProjectorLink.grouped(306), "306", "g1"); eq(ProjectorLink.grouped(41482), "41\u{a0}482", "g2"); eq(ProjectorLink.grouped(100_000_005), "100\u{a0}000\u{a0}005", "g3")
let key = Data([4] + (0..<64).map { UInt8($0 * 3 % 256) }), k = ProjectorLink.encode(key)
eq(ProjectorLink.decode(k), key, "tam a späť"); eq(k.contains("="), false, "bez vyplne")
func ask(_ s: String) -> ProjectorLink.Request? { ProjectorLink.parse(Data(s.utf8)) }
eq(ask("GET /data?k=\(k) HTTP/1.1\r\nHost: x\r\n\r\n"), .init(method: "GET", path: "/data", key: key), "otázka")
eq(ask("GET /data?k=\(k) HTTP/1.1\r\nHost: x\r\n"), nil, "neúplná hlavička"); eq(ask("GET / HTTP/1.1\r\n\r\n"), .init(method: "GET", path: "/", key: nil), "bez kľúča")
eq(ask("GET /?k=abc HTTP/1.1\r\n\r\n")?.key, nil, "krátky kľúč"); eq(ask("GET /?k=\(ProjectorLink.encode(Data(count: 65))) HTTP/1.1\r\n\r\n")?.key, nil, "nie bod"); eq(ask("nezmysel\r\n\r\n"), nil, "nezmysel"); eq(ask("GET  HTTP/1.1\r\n\r\n"), nil, "bez cesty")
eq(ProjectorLink.check([0, 0, 0, 7, 9]), "0007", "nuly"); eq(ProjectorLink.check([255, 255, 255, 255]), String(4_294_967_295 % 10_000), "veľké")
var m = MetaItem(id: "tt7000009", type: "movie", name: "Tichý \"ostrov\"", poster: "https://image.tmdb.org/t/p/w342/p9.jpg"); m.releaseInfo = "2019–2020"
func p(_ id: String, _ meta: String, _ type: String, _ pos: Double, _ ago: Double) -> WatchProgress { WatchProgress(videoId: id, metaId: meta, type: type, name: "Lost Train", poster: nil, position: pos, duration: 7200, updated: Date(timeIntervalSince1970: 1_790_000_000 - ago)) }
var a = p("tt7000002", "tt7000002", "movie", 3000, 0); a.localName = "Stratený vlak"; a.year = 2023; a.source = SourceHint(addon: "Webshare", lang: 0, quality: 3, label: "x")
var b = p("tt8000004:1:3", "tt8000004", "series", 7100, 10); b.season = 1; b.episode = 3; b.next = NextEpisode(videoId: "tt8000004:1:4", season: 1, episode: 4)
var c = p("sosac2_1", "sosac2_1", "movie", 100, 5); c.moved = true
let data = ProjectorLink.payload(addons: ["https://web.test/manifest.json", "https://sosac.test/cs/manifest.json?userId=x"], tmdb: "skusobny", webshare: SourceAccount(login: "skuska", password: String(repeating: "0123456789abcdef", count: 3).prefix(40).description), sosac: SourceAccount(login: "skuska2", password: String(repeating: "0123456789abcdef", count: 2)), watchlist: [m], progress: [b, c, a], watched: ["tt7000002", "tt7000030", "tt8000004:1:1"])
let o = try! JSONSerialization.jsonObject(with: data) as! [String: Any], rows = o["progress"] as! [[String: Any]]
eq(rows.count, 2, "presunuté vynechané"); eq(rows[0]["videoId"] as? String, "tt7000002", "najnovšie prvé"); eq((o["watched"] as! [String]), ["tt7000030", "tt8000004:1:1"], "pozreté bez poslaných"); eq((o["list"] as! [[String: Any]])[0]["year"] as? Int, 2019, "rok"); eq(rows[0]["updated"] as? Int, 1_790_000_000_000, "čas")
eq(o["webshare"] as? [String: String], ["login": "skuska", "key": "0123456789abcdef0123456789abcdef01234567"], "účet Webshare"); eq(o["sosac"] as? [String: String], ["login": "skuska2", "key": String(repeating: "0123456789abcdef", count: 2)], "účet Sosáča")
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try! data.write(to: out.appendingPathComponent("obsah.json"))
try! Data(ProjectorLink.page(check: "0427").utf8).write(to: out.appendingPathComponent("stranka.html")); try! Data(ProjectorLink.page(check: nil).utf8).write(to: out.appendingPathComponent("bez.html"))
var pairs: [String: Int] = [:]
for x in stride(from: 0, to: 256, by: 5) { for y in stride(from: 1, to: 255, by: 11) { for pre in ["192.168", "10.\(y)", "172.\(16 + x % 16)"] { pairs["\(pre).\(x).\(y)"] = ProjectorLink.code(for: "\(pre).\(x).\(y)")! } } }
try! JSONSerialization.data(withJSONObject: pairs).write(to: out.appendingPathComponent("cisla.json"))
print(bad == 0 ? "VSETKO ok (\(n))" : "ZLE \(bad)"); exit(bad == 0 ? 0 : 1)
