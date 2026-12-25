import Foundation
import FoundationNetworking
// Katalógy po stranách, prepojenie titulov zo Sosáča na IMDb, presun histórie a samočistenie zoznamu.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
func http(_ p: String) async -> Data { try! await URLSession.shared.data(from: URL(string: root + p)!).0 }
func log() async -> [String] { try! JSONDecoder().decode([String].self, from: await http("/log")) }
func tell(_ q: String) async { _ = await http("/set?" + q); _ = await log() }
func sosac() async -> InstalledAddon { let u = URL(string: root + "/sos/manifest.json")!; return InstalledAddon(manifestURL: u, manifest: try! await AddonClient.fetchManifest(u)) }
func addon(_ id: String, _ json: String) -> InstalledAddon { InstalledAddon(manifestURL: URL(string: root + "/\(id)/manifest.json")!, manifest: try! JSONDecoder().decode(AddonManifest.self, from: Data(json.utf8))) }
let cine = addon("cine", #"{"id":"cine","name":"Cinemeta","types":["movie","series"],"resources":["meta"],"idPrefixes":["tt"]}"#)
func film(_ id: String, _ name: String = "F", run: String? = nil, year: String? = nil) -> MetaItem { var m = MetaItem(id: id, type: "movie", name: name, poster: "p"); m.runtime = run; m.releaseInfo = year; return m }
func series(_ id: String, _ name: String) -> MetaItem { MetaItem(id: id, type: "series", name: name) }
let dark = "Temný rytíř - (The Dark Knight) - CZ - (2008)", grey = "Chirurgové - (Grey's Anatomy) - CZ - (2005)"

// MARK: katalógy
func pages() {
  func page(_ n: Int) -> CatalogPage { CatalogPage(items: [], count: n) }
  check("odkial zacina dalsia strana", page(100).next(after: 0) == 100 && page(97).next(after: 100) == 200 && page(40).next(after: 200) == 240 && page(0).next(after: 300) == 300)
  var seen = Set<String>()
  let l = [series("sosac2_1:episodes", grey + " - 23x5"), series("sosac2_2:episodes", grey + " - 23x6"), series("sosac2_3:episodes", "Chirurgové - (Grey's Anatomy) - CZ - (2010)"),
           film("sosac2_4:movies", "Pomsta - CZ - (2026)"), film("sosac2_5:movies", "Pomsta - CZ - (2026)"), film("tt1", "A"), film("tt1", "A"), series("tt2", "Lost"), series("tt3", "Lost")]
  check("kazdy serial raz, filmy vsetky", CatalogPage.unique(l, seen: &seen).map(\.id) == ["sosac2_1:episodes", "sosac2_3:episodes", "sosac2_4:movies", "sosac2_5:movies", "tt1", "tt2", "tt3"])
  check("na dalsej strane sa neopakuje", CatalogPage.unique([series("sosac2_9:episodes", grey + " - 1x1")], seen: &seen).isEmpty)
}
@MainActor func rows() async {
  let a = await sosac(), s = (a.manifest.catalogs ?? []).filter(\.isHomeCatalog).map { CatalogSource(addon: a, catalog: $0) }
  check("vsetkych 20 katalogov, hladanie nie", s.count == 20 && s[0].title == "Katalóg 0 · Filmy")
  let m = CatalogRowsModel()
  check("pred nacitanim", m.isLoading(s) && m.rows(s).isEmpty && !m.isLoading([]))
  await tell("bad=c5%7C0"); _ = await http("/most")
  let t = Date(); await m.load(s)
  let most = try! JSONDecoder().decode(Int.self, from: await http("/most")), r = m.rows(s)
  check("riadky v poradi, prazdny a zlyhany chybaju", r.map(\.title) == (0..<20).filter { $0 != 3 && $0 != 5 }.map { "Katalóg \($0) · Filmy" } && !m.isLoading(s))
  check(String(format: "naraz najviac styri otazky (%d), %.2f s", most, Date().timeIntervalSince(t)), (2...4).contains(most))
  check("riadok vie, odkial pokracovat", r[0].items.count == 100 && r[0].next == 100 && r[0].source == s[0])
  await tell("bad=-"); await m.load(s)
  let again = await log().filter { $0.hasPrefix("/sos/catalog") }
  check("nabuduce sa pyta len na zlyhany: \(again)", again.count == 1 && m.rows(s).count == 19)
  await m.load(s, now: Date().addingTimeInterval(4 * 3600))
  check("po styroch hodinach odznova", await log().filter { $0.hasPrefix("/sos/catalog") }.count == 20)
  await tell("down-sos=1"); await m.load(s, now: Date().addingTimeInterval(9 * 3600)); await tell("down-sos=0")
  check("neuspesna obnova riadky nezmaze", m.rows(s).count == 19)
  let job = Task { await m.load(s, now: Date().addingTimeInterval(20 * 3600)) }
  try? await Task.sleep(nanoseconds: 30_000_000); job.cancel(); await job.value
  check("prerusene nacitanie nic nepokazi", m.rows(s).count == 19)
}
@MainActor func list() async {
  let a = await sosac()
  func open(_ id: String, _ type: String = "movie") async -> CatalogListModel {
    let s = CatalogSource(addon: a, catalog: CatalogDecl(type: type, id: id, name: id)), p = try! await AddonClient.page(a, s.catalog)
    return CatalogListModel(CatalogRow(id: s.id, title: s.title, items: p.items, source: s, next: p.next(after: 0)))
  }
  let m = await open("c1")
  check("zoznam sa zacina riadkom z Domova", m.items.count == 100 && !m.loading)
  await m.loadMore(); check("druha strana (97 titulov)", m.items.count == 197)
  await tell("bad=c1%7C200"); await m.loadMore(); check("pri chybe sa ponukne zopakovanie", m.failed && !m.loading && m.items.count == 197)
  _ = await log(); m.loadMoreIfNeeded(current: m.items.last!); try? await Task.sleep(nanoseconds: 60_000_000)
  check("po chybe sa samo nepyta dookola", await log().isEmpty)
  await tell("bad=-"); await m.loadMore(); check("po chybe pokracuje tam, kde skoncil", !m.failed && m.items.count == 247)
  await m.loadMore(); _ = await log(); await m.loadMore(); m.loadMoreIfNeeded(current: m.items.last!)
  try? await Task.sleep(nanoseconds: 60_000_000)
  check("na konci sa uz nepyta", await log().isEmpty && m.items.count == 247 && Set(m.items.map(\.id)).count == 247)
  let n = await open("nopages"); await n.loadMore(); await n.loadMore()
  check("katalog bez stran sa neopakuje", await log().count == 2 && n.items.count == 100)
  let e = await open("episodes", "series"); check("z casti serialy", e.items.count == 10)
  _ = await log(); await e.loadMore()
  let asked = await log().count; check("strany so samymi znamymi serialmi preskoci", e.items.count == 20 && asked == 3)
  let r = CatalogListModel(CatalogRow(id: "x", title: "x", items: [film("tt1")])); await r.loadMore()
  check("riadok bez zdroja", r.items.count == 1 && !r.failed)
  let f = await open("c2"); m.loadMoreIfNeeded(current: f.items[0]); f.loadMoreIfNeeded(current: f.items[50]); try? await Task.sleep(nanoseconds: 60_000_000)
  check("uprostred zoznamu este nie", f.items.count == 100)
  f.loadMoreIfNeeded(current: f.items[95]); f.loadMoreIfNeeded(current: f.items[96]); try? await Task.sleep(nanoseconds: 200_000_000)
  check("pri konci ano, a len raz", f.items.count == 197)
}

// MARK: prepojenie
func names() {
  let e = SourceBridge.episode(in: grey + " - 23x5")
  check("cislo casti v nazve", e?.season == 23 && e?.episode == 5 && SourceBridge.episode(in: grey) == nil && SourceBridge.episode(in: "10x10 - CZ - (2020)") == nil)
  let p = SourceBridge.parse(grey + " - 23x5")
  check("nazov a rok aj s cislom casti", p.titles == ["Chirurgové", "Grey's Anatomy"] && p.year == 2005)
  check("vlastne ID addonu", addon("x", #"{"id":"x","name":"x","resources":[{"name":"catalog","idPrefixes":["sosac2_","tt"]}]}"#).manifest.owns("sosac2_1:movies") && !cine.manifest.owns("tt1"))
}
func links() async {
  let sos = await sosac()
  let meta: @Sendable (String) async -> MetaItem? = { id in try? await AddonClient.meta(id.hasPrefix("tt") ? cine : sos, type: id.hasSuffix(":movies") ? "movie" : "series", id: id) }
  let file = FileManager.default.temporaryDirectory.appendingPathComponent("links-\(UUID()).json"), t = TitleLinks(file: file)
  func link(_ m: MetaItem, _ t: TitleLinks) async -> TitleLink? { await t.link(m, credential: "k", meta: meta) }
  _ = await log()
  async let x = link(film("sosac2_1:movies", dark, run: "152 min"), t), y = link(film("sosac2_1:movies", dark, run: "152 min"), t)
  let both = await [x, y], l = await log()
  check("film podla ceskeho aj povodneho nazvu", both == [TitleLink(imdb: "tt0468569"), TitleLink(imdb: "tt0468569")])
  check("naraz a predsa raz, bez udajov z addonu: \(l)", l == ["/3/search/movie?Temný rytíř|2008", "/3/movie/155"])
  check("rovnaky nazov aj rok: rozhodne dlzka", await link(film("sosac2_2:movies", "Pomsta - CZ - (2026)", run: "131 min"), t)?.imdb == "tt9000002")
  check("ina dlzka je iny film", await link(film("sosac2_3:movies", "Pomsta - CZ - (2026)", run: "45 min"), t) == nil)
  check("rok o jeden vedla", await link(film("sosac2_4:movies", "Kolja - CZ - (1997)", run: "105 min"), t)?.imdb == "tt0116790")
  check("neznamy film", await link(film("sosac2_5:movies", "Neznámy film - CZ - (2024)"), t) == nil)
  check("film bez IMDb ID", await link(film("sosac2_6:movies", "Bez IMDb - (No Imdb) - CZ - (2020)"), t) == nil)
  _ = await log(); _ = await link(film("sosac2_5:movies", "Neznámy film - CZ - (2024)"), t)
  check("na neznamy sa v jednom behu dvakrat nepyta", await log().isEmpty)
  await tell("down-3=1"); let down = await link(series("sosac2_13:serials", grey), t); await tell("down-3=0")
  let later = await link(series("sosac2_13:serials", grey), t); check("ked TMDB neodpovie, skusi sa neskor", down == nil && later == TitleLink(imdb: "tt0413573"))
  await tell("down-sos=1"); let noPart = await link(series("sosac2_161554:episodes", grey), t); await tell("down-sos=0")
  check("bez udajov addonu sa z casti nestane cely serial", noPart == nil)
  await tell("down-cine=1"); let noVideos = await link(series("sosac2_161554:episodes", grey), t); await tell("down-cine=0")
  check("bez zoznamu casti sa serial neprepoji", noVideos == nil)
  check("cast z katalogu epizod", await link(series("sosac2_161554:episodes", grey), t) == TitleLink(imdb: "tt0413573", season: 23, episode: 5))
  check("serial, ktoreho casti Cinemeta nema", await link(series("sosac2_14:serials", "Bez častí - (No Episodes) - CZ - (2020)"), t) == nil)
  let noKey = await t.link(film("sosac2_9:movies", dark), credential: "", meta: meta), hasID = await link(film("tt1"), t); check("bez kluca a s IMDb ID nic", noKey == nil && hasID == nil)
  await tell("down-3=1&down-sos=1")
  let again = TitleLinks(file: file)
  let e2 = await link(series("sosac2_161554:episodes", grey), again), f2 = await link(film("sosac2_2:movies"), again); check("po restarte aj bez internetu", e2?.episode == 5 && f2?.imdb == "tt9000002")
  await tell("down-3=0&down-sos=0")
  func target(_ id: String, _ s: Int? = nil, _ e: Int? = nil) -> PlaybackTarget { PlaybackTarget(metaId: id, type: s == nil ? "movie" : "series", name: "x", poster: nil, videoId: s == nil ? id : "\(id):\(s!):\(e!)", season: s, episode: e) }
  check("vlastne ID filmu", await again.own(of: target("tt0468569")).map(\.id) == ["sosac2_1:movies"])
  check("vlastne ID casti ma prednost pred serialom", await again.own(of: target("tt0413573", 23, 5)).map(\.id) == ["sosac2_161554:episodes", "sosac2_13:serials"])
  check("ina cast len cez serial", await again.own(of: target("tt0413573", 1, 3)).map(\.id) == ["sosac2_13:serials"])
  try? FileManager.default.removeItem(at: file)
}
func sources() async {
  let sos = await sosac()
  let meta: @Sendable (String) async -> MetaItem? = { id in try? await AddonClient.meta(id.hasPrefix("tt") ? cine : sos, type: "series", id: id) }
  for m in [film("sosac2_1:movies", dark), series("sosac2_13:serials", grey), series("sosac2_161554:episodes", grey)] { _ = await TitleLinks.shared.link(m, credential: "k", meta: meta) }
  func ask(_ id: String, _ s: Int? = nil, _ e: Int? = nil) async -> (Int, [String]) {
    _ = await log()
    let r = await AddonStore.streams(from: sos, for: PlaybackTarget(metaId: id, type: s == nil ? "movie" : "series", name: "x", poster: nil, videoId: s == nil ? id : "\(id):\(s!):\(e!)", season: s, episode: e, year: 2008))
    return (r.streams.count, await log())
  }
  let f = await ask("tt0468569")
  check("zdroje filmu podla znameho ID, bez hladania: \(f.1)", f.0 == 2 && f.1.last == "/sos/stream/movie/sosac2_1:movies.json" && !f.1.contains { $0.contains("search") })
  let e = await ask("tt0413573", 23, 5); check("zdroje casti priamo: \(e.1)", e.0 == 2 && e.1.last == "/sos/stream/series/sosac2_161554:episodes.json")
  let o = await ask("tt0413573", 1, 3); check("zdroje inej casti cez serial: \(o.1)", o.0 == 2 && o.1.last == "/sos/stream/series/sosac2_141:1:3.json")
  let n = await ask("tt0413573", 9, 9); check("cast, ktoru addon nema", n.0 == 0)
  let u = film("sosac2_1:movies", dark, run: "152 min"); var v = u; v.imdbRating = "90"; let k = v.linked(to: "tt0468569")
  check("udaje z addonu pod IMDb ID", k.id == "tt0468569" && k.name == "The Dark Knight" && k.releaseInfo == "2008" && k.imdbRating == "9.0" && film("tt5").linked(to: "tt6").id == "tt5")
}

// MARK: história a zoznam
@MainActor final class Device {
  let kvs = NSUbiquitousKeyValueStore(), d: UserDefaults; var store: LibraryStore!
  init(_ n: String) { d = UserDefaults(suiteName: "kino18-\(n)-\(UUID())")! }
  func start() { NSUbiquitousKeyValueStore.default = kvs; TestDefaults.current = d; store = LibraryStore() }
  func on(_ f: (LibraryStore) -> Void) { TestDefaults.current = d; f(store); store.flushCloud() }
  func sync(_ c: Cloud) async { TestDefaults.current = d
    if kvs.sync(c) { let k = kvs; await Task.detached { NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: k) }.value }
    try? await Task.sleep(nanoseconds: 12_000_000) }
}
@MainActor func settle(_ a: Device, _ b: Device, _ c: Cloud) async -> Int {
  for _ in 0..<4 { await a.sync(c); await b.sync(c) }
  let w = a.kvs.writes + b.kvs.writes; for _ in 0..<3 { await a.sync(c); await b.sync(c) }
  return a.kvs.writes + b.kvs.writes - w }
func play(_ meta: String, _ name: String, video: String? = nil, s: Int? = nil, e: Int? = nil) -> PlaybackTarget { PlaybackTarget(metaId: meta, type: s == nil && !meta.contains("episodes") ? "movie" : "series", name: name, poster: "p", videoId: video ?? meta, season: s, episode: e) }
@MainActor func adopt() async {
  let c = Cloud(), a = Device("a"), b = Device("b"); a.start(); b.start()
  let own = "sosac2_1:movies", tt = "tt0468569", l = TitleLink(imdb: tt)
  a.on { $0.toggle(film("tt1")); $0.toggle(film(own, dark)); $0.toggle(film("tt2")); $0.record(target: play(own, dark), position: 3000, duration: 9120); $0.hideSeed(film(own)) }
  _ = await settle(a, b, c); check("pred prepojenim", b.store.continueWatching.map(\.id) == [own] && b.store.watchlist.map(\.id) == ["tt2", own, "tt1"])
  a.on { $0.adopt(own, link: l) }
  let r = a.store.continueWatching
  check("historia pod IMDb ID: \(r.map(\.id))", r.map(\.id) == [tt] && r[0].target.name == "The Dark Knight" && r[0].target.title == "Temný rytíř" && r[0].target.year == 2008 && a.store.resumePosition(for: tt) == 3000)
  check("v zozname ostane na mieste", a.store.watchlist.map(\.id) == ["tt2", tt, "tt1"] && a.store.watchlist[1].name == "Temný rytíř" && a.store.watchlist[1].releaseInfo == "2008")
  check("skryty z navrhov ostane skryty", a.store.hiddenSeeds.contains(tt))
  check("v navrhoch je raz", Recommendations.recent(Array(a.store.progress.values), movies: true).map(\.id) == [tt])
  let quiet = await settle(a, b, c)
  check("druhe zariadenie to prevezme a nic nevrati", b.store.continueWatching.map(\.id) == [tt] && b.store.watchlist.map(\.id) == ["tt2", tt, "tt1"] && quiet == 0)
  try? await Task.sleep(nanoseconds: 5_000_000)
  b.on { $0.record(target: play(own, dark), position: 5000, duration: 9120) }; _ = await settle(a, b, c)
  a.on { $0.adopt(own, link: l) }; _ = await settle(a, b, c)
  check("dalsie pozeranie pod starym ID sa pripoji", a.store.continueWatching.map(\.id) == [tt] && a.store.resumePosition(for: tt) == 5000 && b.store.resumePosition(for: tt) == 5000)
  a.on { $0.adopt(own, link: l) }; check("druhy raz uz nic nemeni", await settle(a, b, c) == 0 && a.store.continueWatching.map(\.id) == [tt])
  a.start(); check("po restarte", a.store.continueWatching.map(\.id) == [tt] && a.store.watchlist.map(\.id) == ["tt2", tt, "tt1"])
  a.on { $0.record(target: play(tt, "The Dark Knight"), position: 6000, duration: 9120) }
  a.on { $0.record(target: play("sosac2_2:movies", "Pomsta - CZ - (2026)"), position: 100, duration: 5400) }
  try? await Task.sleep(nanoseconds: 5_000_000)
  a.on { $0.record(target: play("tt9000002", "Pomsta"), position: 900, duration: 5400); $0.adopt("sosac2_2:movies", link: TitleLink(imdb: "tt9000002")) }
  check("novsi zaznam pod IMDb ID sa neprepise", a.store.resumePosition(for: "tt9000002") == 900 && a.store.continueWatching.map(\.id) == ["tt9000002", tt])
}
@MainActor func adoptSeries() async {
  let a = Device("s"); a.start()
  let own = "sosac2_13:serials", next = NextEpisode(videoId: "sosac2_141:1:4", season: 1, episode: 4)
  a.on { $0.record(target: play(own, grey, video: "sosac2_141:1:3", s: 1, e: 3), position: 2590, duration: 2600, next: next); $0.adopt(own, link: TitleLink(imdb: "tt0413573")) }
  let r = a.store.continueWatching
  check("serial pokracuje dalsou castou pod IMDb ID: \(r.map(\.target.videoId))", r.map(\.target.videoId) == ["tt0413573:1:4"] && a.store.isWatched("tt0413573:1:3") && r[0].target.title == "Chirurgové")
  a.on { $0.record(target: play("sosac2_161554:episodes", grey + " - 23x5"), position: 600, duration: 2600); $0.adopt("sosac2_161554:episodes", link: TitleLink(imdb: "tt0413573", season: 23, episode: 5)) }
  check("cast z katalogu epizod", a.store.continueWatching.map(\.target.videoId) == ["tt0413573:23:5"] && a.store.progress["tt0413573:23:5"]?.season == 23 && a.store.progress["tt0413573:23:5"]?.name == "Grey's Anatomy")
  check("sledovane serialy raz", a.store.followedSeries.map(\.id) == ["tt0413573"])
  a.on { $0.record(target: PlaybackTarget(metaId: "sosac2_20:serials", type: "series", name: grey, poster: nil, videoId: "v", season: nil, episode: nil), position: 600, duration: 2600); $0.adopt("sosac2_20:serials", link: TitleLink(imdb: "tt0413573")) }
  check("cast bez cisla ostane, kde je", a.store.progress["v"]?.moved == nil)
}
@MainActor func cleaning() async {
  let c = Cloud(), a = Device("c1"), b = Device("c2"); a.start(); b.start()
  a.on { $0.toggle(film("tt1")); $0.toggle(film("tt2")); $0.toggle(series("tt3", "S")) }; _ = await settle(a, b, c)
  try? await Task.sleep(nanoseconds: 5_000_000)
  a.on { $0.record(target: play("tt1", "F"), position: 3000, duration: 6000); $0.record(target: play("tt3", "S", video: "tt3:1:1", s: 1, e: 1), position: 2600, duration: 2600) }
  check("rozpozerany film a serial ostavaju", a.store.watchlist.map(\.id) == ["tt3", "tt2", "tt1"])
  a.on { $0.record(target: play("tt1", "F"), position: 5900, duration: 6000) }
  check("dopozerany film zo zoznamu zmizne", a.store.watchlist.map(\.id) == ["tt3", "tt2"])
  let q = await settle(a, b, c); check("aj na druhom zariadeni", b.store.watchlist.map(\.id) == ["tt3", "tt2"] && q == 0)
  b.on { $0.toggle(film("tt1")) }; _ = await settle(a, b, c)
  check("znova pridany ostane", a.store.watchlist.map(\.id) == ["tt1", "tt3", "tt2"] && b.store.watchlist.map(\.id) == ["tt1", "tt3", "tt2"])
  a.start(); b.start(); _ = await settle(a, b, c); check("aj po restarte", a.store.watchlist.map(\.id) == ["tt1", "tt3", "tt2"])
  try? await Task.sleep(nanoseconds: 5_000_000)
  a.on { $0.record(target: play("tt1", "F"), position: 60, duration: 6000) }; check("pri druhom pozerani este je", a.store.watchlist.count == 3)
  a.on { $0.record(target: play("tt1", "F"), position: 5990, duration: 6000) }; check("a po nom zmizne", a.store.watchlist.map(\.id) == ["tt3", "tt2"])
  // film dopozeraný ešte v staršej verzii, ktorá zoznam nečistila
  var p = a.store.progress; p["tt2"] = WatchProgress(videoId: "tt2", metaId: "tt2", type: "movie", name: "F", poster: nil, position: 5900, duration: 6000, updated: Date())
  a.d.set(try! JSONEncoder().encode(p), forKey: "progress.v1"); a.start()
  check("pri starte sa uprace, co ostalo", a.store.watchlist.map(\.id) == ["tt3"])
  // dopozeraný pod vlastným ID, uložený pod IMDb ID
  a.on { $0.toggle(film("tt0116790")); }; try? await Task.sleep(nanoseconds: 5_000_000)
  a.on { $0.record(target: play("sosac2_4:movies", "Kolja - CZ - (1996)"), position: 6250, duration: 6300) }; check("pod inym ID sa to este nevie", a.store.watchlist.count == 2)
  a.on { $0.adopt("sosac2_4:movies", link: TitleLink(imdb: "tt0116790")) }; check("po prepojeni zmizne", a.store.watchlist.map(\.id) == ["tt3"])
}
pages(); names(); await rows(); await list(); await links(); await sources(); await adopt(); await adoptSeries(); await cleaning()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
exit(bad == 0 ? 0 : 1)
