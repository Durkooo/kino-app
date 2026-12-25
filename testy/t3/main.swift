import Foundation
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
func st(_ t: String) -> StreamItem { try! JSONDecoder().decode(StreamItem.self, from: Data(#"{"title":"\#(t)","url":"http://x/\#(t.replacingOccurrences(of:" ",with:"_"))"}"#.utf8)) }
func addon(_ n: String, port: Int = 1) -> InstalledAddon {
  InstalledAddon(manifestURL: URL(string:"http://127.0.0.1:\(port)/\(n)/manifest.json")!, manifest: try! JSONDecoder().decode(AddonManifest.self, from: Data(#"{"id":"\#(n)","name":"\#(n)","types":["movie","series"],"idPrefixes":["tt"],"resources":["stream","meta"]}"#.utf8))) }
func g(_ n: String, _ l: [String]) -> StreamGroup { StreamGroup(addon: addon(n), streams: l.map(st)) }

// Náhrada zdroja
let r = RankedStreams.build(from: [g("Web", ["SK 1080p a","SK 1080p b","CZ 720p c","EN 1080p d","SK SD e"]), g("Sos", ["SK 720p f"])])
func seq(_ first: String, limit: Int = 9) -> [String] {
  var f = SourceFailover(); var cur = r.pool.first { $0.stream.title == first }!; var out: [String] = []
  let lang = cur.lang
  while !f.exhausted, out.count < limit { f.failed(id: cur.id, addon: cur.addonName); if f.exhausted { break }
    guard let n = f.next(in: r.pool, after: lang) else { break }; out.append(n.stream.title!); cur = n }
  return out }
print(seq("SK 1080p a"), seq("EN 1080p d"))
check("po dvoch chybach Webu ide Sosac", seq("SK 1080p a").prefix(2) == ["SK 1080p b","SK 720p f"])
check("najviac 5 pokusov", seq("SK 1080p a").count == 4)
check("SD je v zalohe, nie v zozname", !r.items.contains { $0.quality == 1 } && r.hiddenSD.count == 1)
var f = SourceFailover(); for _ in 0..<4 { f.failed(id: "x", addon: "y") }; f.played(); f.failed(id: "x", addon: "y"); check("po prehrati sa limit nuluje", !f.exhausted)
check("zhoda s predoslym", r.hasCloseMatch(to: r.items[0].hint) && !r.hasCloseMatch(to: SourceHint(addon: "Ine", lang: 0, quality: 3, label: "z")) && !r.hasCloseMatch(to: nil))

// Titulky
func sub(_ l: String, _ u: String) -> SubtitleItem { try! JSONDecoder().decode(SubtitleItem.self, from: Data(#"{"lang":"\#(l)","url":"http://s/\#(u)"}"#.utf8)) }
let subs = SubtitleService.sort([sub("eng","1"),sub("cze","2"),sub("slo","3"),sub("slo","3"),sub("slk","4"),sub("ces","5")])
check("titulky", subs.map(\.label) == ["Slovenské 1","Slovenské 2","České 1","České 2"] && subs[0].url.path == "/3")
check("limit titulkov", SubtitleService.sort((0..<30).map { sub("slo","\($0)") }).count == 8)

// Nové časti
let now = ISO8601DateFormatter().date(from: "2026-12-24T18:00:00Z")!
func v(_ s: Int, _ e: Int, _ d: String?) -> Video { Video(id: "tt1:\(s):\(e)", season: s, episode: e, released: d.map { $0 + "T02:00:00.000Z" }) }
let from = NewEpisodes.windowStart(now: now)
let rec = NewEpisodes.episodes(in: [v(1,1,"2020-01-01"),v(2,4,"2026-12-23"),v(2,3,"2026-12-16"),v(2,5,"2026-12-30"),v(0,1,"2026-12-20"),v(2,6,nil)], from: from, to: "2026-12-24")
check("okno 21 dni, bez buducich a specialov", rec.map(\.episode) == [3,4])
let news = [SeriesNews(seriesId: "tt1", name: "A", poster: nil, episodes: rec)]
func items(_ w: Set<String> = [], _ o: Set<String> = []) -> [NewEpisodeItem] { NewEpisodes.items(from: news, watched: w, offered: o, now: now) }
check("viac casti", items().first?.caption == "2 nové časti" && items().first?.season == 2 && items().first?.episode == 3)
check("jedna nevidena", items(["tt1:2:3"]).first?.caption == "S2E4 · včera" && items(["tt1:2:3"]).first?.episode == 4)
check("vsetko videne", items(["tt1:2:3","tt1:2:4"]).isEmpty)
check("uz v pokracovani", items([], ["tt1:2:3"]).isEmpty)
check("dnes / dni", NewEpisodes.ago("2026-12-24", now: now) == "dnes" && NewEpisodes.ago("2026-12-20", now: now) == "pred 4 dňami")

// Priebežné zdroje proti skutočnému serveru (rýchly, pomalý 3 s, mŕtvy)
@MainActor func net() async {
  let port = Int(CommandLine.arguments[1])!
  let store = AddonStore()
  store.setForTest([addon("slow", port: port), addon("fast", port: port)])
  let t = PlaybackTarget(metaId: "tt9", type: "movie", name: "X", poster: nil, videoId: "tt9", season: nil, episode: nil, year: 2020)
  var calls: [[String]] = []; var t0 = Date()
  let a = await store.ranked(for: t) { gs, _ in calls.append(gs.items.map(\.addonName)); return false }
  print("volania", calls, String(format: "%.1f s", Date().timeIntervalSince(t0)))
  check("rychly addon hned, poradie zachovane", calls.first { !$0.isEmpty } == ["fast"] && a.streams.items.map(\.addonName) == ["slow","fast"])
  t0 = Date()
  let b = await store.ranked(for: t) { gs, _ in !gs.items.isEmpty }
  check("skore ukoncenie necaka na pomaly", Date().timeIntervalSince(t0) < 1.5 && b.streams.items.count == 1)
  t0 = Date(); var lateSeen = false
  _ = await store.ranked(for: t, patience: 1) { gs, late in lateSeen = lateSeen || late; return late && !gs.items.isEmpty }
  let d = Date().timeIntervalSince(t0); check("trpezlivost 1 s", lateSeen && d > 0.8 && d < 2)
  t0 = Date(); let x = await withDeadline(seconds: 0.5) { () -> Int in try? await Task.sleep(nanoseconds: 5_000_000_000); return 1 }
  check("deadline", x == nil && Date().timeIntervalSince(t0) < 1.5)
}
await net()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
exit(bad == 0 ? 0 : 1)
