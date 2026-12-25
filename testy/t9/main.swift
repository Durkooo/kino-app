import Foundation
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
func film(_ id: String, _ name: String? = nil) -> MetaItem { MetaItem(id: id, type: "movie", name: name ?? id) }

@MainActor final class Device {
  let name: String, kvs = NSUbiquitousKeyValueStore(), d: UserDefaults
  var store: LibraryStore!, old: [MetaItem]? = nil
  init(_ n: String) { name = n; d = UserDefaults(suiteName: "kino-\(n)-\(UUID())")! }
  func start() { NSUbiquitousKeyValueStore.default = kvs; TestDefaults.current = d; store = LibraryStore() }
  var ids: [String] { old?.map(\.id) ?? store.watchlist.map(\.id) }
  func toggle(_ m: MetaItem) { TestDefaults.current = d
    if old != nil { if let i = old!.firstIndex(where: { $0.id == m.id }) { old!.remove(at: i) } else { old!.insert(m, at: 0) }
      kvs.set(try! JSONEncoder().encode(old!), forKey: "watchlist.v1"); d.set(try! JSONEncoder().encode(old!), forKey: "watchlist.v1") }
    else { store.toggle(m) } }
  func sync(_ c: Cloud, loses: Bool = false) async { TestDefaults.current = d
    if kvs.sync(c, loses: loses) { let k = kvs; await Task.detached { NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: k) }.value }
    try? await Task.sleep(nanoseconds: 12_000_000)
    // stará verzia: celý zoznam sa nahradí tým z iCloudu
    if old != nil, let x = kvs.data(forKey: "watchlist.v1") { old = try! JSONDecoder().decode([MetaItem].self, from: x); d.set(x, forKey: "watchlist.v1") } }
  func startOld(_ items: [MetaItem]) { old = items; d.set(try! JSONEncoder().encode(items), forKey: "watchlist.v1") }
  func update() { old = nil; start() }
}
@MainActor func settle(_ a: Device, _ b: Device, _ c: Cloud, loses: Bool) async -> Int {
  for _ in 0..<4 { await a.sync(c); await b.sync(c, loses: loses) }
  let w = a.kvs.writes + b.kvs.writes
  for _ in 0..<3 { await a.sync(c); await b.sync(c) }
  return a.kvs.writes + b.kvs.writes - w     // po ustálení sa už nesmie nič posielať
}

@MainActor func lists() async {
  for loses in [false, true] {
    let c = Cloud(), a = Device("a"), b = Device("b"); a.start(); b.start()
    a.toggle(film("tt1")); a.toggle(film("tt2")); a.toggle(film("tt3")); _ = await settle(a, b, c, loses: loses)
    check("zakladny prenos", a.ids == ["tt3","tt2","tt1"] && b.ids == a.ids)
    // naraz: a pridá tt4 a odstráni tt1, b pridá tt5 a odstráni tt2
    a.toggle(film("tt4")); a.toggle(film("tt1")); try? await Task.sleep(nanoseconds: 3_000_000); b.toggle(film("tt5")); b.toggle(film("tt2"))
    let extra = await settle(a, b, c, loses: loses)
    check("naraz na dvoch (\(loses ? "druhy prehral" : "druhy prepisal")): \(a.ids)", a.ids == ["tt5","tt4","tt3"] && b.ids == a.ids)
    check("po ustaleni ticho", extra == 0)
    b.toggle(film("tt1")); _ = await settle(a, b, c, loses: loses)
    check("odstraneny sa da pridat znova", a.ids == ["tt1","tt5","tt4","tt3"] && b.ids == a.ids)
    a.start(); check("po restarte rovnako", a.ids == b.ids)
  }
  // Prechod: a sa aktualizuje, b má ešte starú verziu
  let c = Cloud(), a = Device("a"), b = Device("b")
  let base = [film("tt3"), film("tt2"), film("tt1")]
  a.startOld(base); b.startOld(base)
  a.kvs.set(try! JSONEncoder().encode(base), forKey: "watchlist.v1"); await a.sync(c); await b.sync(c)
  a.update(); await a.sync(c); await b.sync(c)
  check("prvy start novej verzie nic nestrati", a.ids == ["tt3","tt2","tt1"] && b.ids == a.ids)
  a.toggle(film("tt4")); await a.sync(c); await b.sync(c)
  check("stara verzia vidi pridany", b.ids == ["tt4","tt3","tt2","tt1"])
  b.toggle(film("tt5")); b.toggle(film("tt1")); await b.sync(c); await a.sync(c); await b.sync(c)
  check("nova verzia prevezme upravy starej: \(a.ids)", a.ids == ["tt5","tt4","tt3","tt2"] && b.ids == a.ids)
  // naraz: stará odošle zoznam bez práve pridaného filmu
  a.toggle(film("tt6")); b.toggle(film("tt7")); await a.sync(c); await b.sync(c); await a.sync(c); await b.sync(c); await a.sync(c); await b.sync(c)
  check("cerstvo pridany sa nestrati: \(a.ids)", Set(a.ids) == ["tt7","tt6","tt5","tt4","tt3","tt2"] && Set(b.ids) == Set(a.ids))
  let w = a.kvs.writes; for _ in 0..<4 { await a.sync(c); await b.sync(c) }
  check("po ustaleni ticho (stara + nova)", a.kvs.writes == w)
  b.toggle(film("tt8")); await b.sync(c); b.update(); let extra = await settle(a, b, c, loses: false)
  check("aj druha sa aktualizuje: \(b.ids)", Set(b.ids) == ["tt8","tt7","tt6","tt5","tt4","tt3","tt2"] && a.ids == b.ids && extra == 0)
  a.toggle(film("tt8")); b.toggle(film("tt3")); _ = await settle(a, b, c, loses: true)
  check("a potom uz obe nove", Set(a.ids) == ["tt7","tt6","tt5","tt4","tt2"] && a.ids == b.ids)
}

func p(_ id: String, _ meta: String, _ type: String, pos: Double, dur: Double, ago: Double, next: NextEpisode? = nil) -> WatchProgress {
  WatchProgress(videoId: id, metaId: meta, type: type, name: meta, poster: nil, position: pos, duration: dur, updated: Date().addingTimeInterval(-ago), next: next) }

func history() {
  check("film zavrety v titulkoch je dopozerany", p("tt1","tt1","movie", pos: 6720, dur: 7200, ago: 0).isWatched)            // ešte 8 min z 2 h
  check("film s 12 minutami do konca nie", !p("tt1","tt1","movie", pos: 6480, dur: 7200, ago: 0).isWatched)
  check("cast serialu po starom", !p("tt1:1:1","tt1","series", pos: 2400, dur: 2600, ago: 0).isWatched)
  check("z pokracovania zmizne", LibraryStore.resumeItems(from: [p("tt1","tt1","movie", pos: 6720, dur: 7200, ago: 0), p("tt2","tt2","movie", pos: 3000, dur: 7200, ago: 9)]).map(\.id) == ["tt2"])
  var all: [String: WatchProgress] = [:]
  for i in 0..<1000 { let s = "tt\(9000 + i / 20)"; let x = p("\(s):1:\(i % 20 + 1)", s, "series", pos: i % 97 == 0 ? 700 : 2590, dur: 2600, ago: Double(i) * 3600); all[x.videoId] = x }
  for i in 0..<100 { let x = p("tt\(i)", "tt\(i)", "movie", pos: 7100, dur: 7200, ago: Double(i) * 40_000); all[x.videoId] = x }
  let before = LibraryStore.resumeItems(from: Array(all.values)).map(\.id)
  let r = History.compact(all)!
  let bytes = try! JSONEncoder().encode(r.keep).count, w = try! JSONEncoder().encode(r.watched).count
  print("    1100 zaznamov → \(r.keep.count) celych (\(bytes/1024) KB) + \(r.watched.count) fajok (\(w/1024) KB), predtym \(try! JSONEncoder().encode(all).count/1024) KB")
  check("nic sa nestrati", r.keep.count + r.watched.count == all.count && r.watched.allSatisfy { all[$0]!.isWatched })
  check("pokracovanie rovnake", LibraryStore.resumeItems(from: Array(r.keep.values)).map(\.id) == before)
  check("druhykrat uz nic", History.compact(r.keep) == nil || History.compact(r.keep)!.watched.isEmpty == false)
  check("malo zaznamov sa necisti", History.compact(Dictionary(uniqueKeysWithValues: all.prefix(400).map { ($0, $1) })) == nil)
  var big: [String: WatchProgress] = [:]; for i in 0..<5000 { let x = p("tt\(i)","tt\(i)","movie", pos: 100, dur: 7200, ago: Double(i)); big[x.videoId] = x }
  check("strop 600", History.compact(big)!.keep.count == 600)
  check("stare kluce titulkov", History.staleKeys(["subtitleChoice.tt1:1:1","subtitleDelay.tt2","subtitleSize","subtitleChoice.tt3"], keeping: ["tt3"]).sorted() == ["subtitleChoice.tt1:1:1","subtitleDelay.tt2"])
}

func v(_ e: Int, _ d: String?, s: Int = 2) -> Video { Video(id: "tt1:\(s):\(e)", season: s, episode: e, released: d.map { $0 + "T02:00:00.000Z" }) }
func airing() {
  let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 20))!
  let u = Episodes.upcoming(in: [v(3,"2026-12-25"), v(1,"2026-12-17"), v(2,"2026-12-24"), v(4,"2026-12-31"), v(5,"2027-01-01"), v(6,"2027-01-08"), v(7,nil)], now: now)
  for k in u.keys.sorted() { print("   ", k, "→", (u[k] ?? nil) ?? "dátum neznámy") }
  check("neodvysielane casti", u.keys.sorted() == ["tt1:2:3","tt1:2:4","tt1:2:5","tt1:2:6","tt1:2:7"])
  check("datumy", u["tt1:2:3"] == "zajtra" && u["tt1:2:4"] == "31. 12. 2026" && u["tt1:2:6"] == "8. 1. 2027" && (u["tt1:2:7"] ?? "x") == nil)
  check("den v tyzdni", NewEpisodes.airs("2026-12-26", today: "2026-12-24") == "v sobotu 26. 12." && NewEpisodes.airs("2026-12-30", today: "2026-12-24") == "v stredu 30. 12." && NewEpisodes.airs("2026-12-27", today: "2026-12-24") == "v nedeľu 27. 12.")
  check("bez datumov sa nic neskryva", Episodes.upcoming(in: [v(1,nil), v(2,nil)], now: now).isEmpty && Episodes.upcoming(in: [v(1,"2020-01-01"), v(2,nil)], now: now).isEmpty)
  check("dnesny den", Episodes.today.count == 10 && Episodes.today.hasPrefix("20"))
}

func titles() {
  func item(_ j: String) -> TMDBItem { try! JSONDecoder().decode(TMDBItem.self, from: Data(j.utf8)) }
  func tr(_ j: String) -> [TMDBTranslations.Entry] { try! JSONDecoder().decode(TMDBTranslations.self, from: Data(j.utf8)).translations!.compactMap(\.value) }
  let intouch = LocalTitle(item: item(#"{"id":1,"title":"Nedotknuteľní","original_title":"Intouchables","original_language":"fr","release_date":"2011-11-02","overview":"x"}"#),
    translations: tr(#"{"id":1,"translations":[{"iso_3166_1":"US","iso_639_1":"en","name":"English","data":{"title":"The Intouchables","overview":"A"}},{"iso_639_1":"cs","data":{"title":"Nedotknutelní","overview":"CZ popis"}},{"iso_639_1":"sk","data":{"title":"Nedotknuteľní","overview":""}},{"iso_639_1":"fr","data":{"title":"","overview":"F"}}]}"#))
  print("   ", intouch)
  check("intouchables", intouch.name == "Nedotknuteľní" && intouch.overview == "CZ popis" && intouch.names == ["Nedotknutelní","Intouchables","The Intouchables"] && intouch.year == 2011)
  let kolja = LocalTitle(item: item(#"{"id":2,"title":"Kolja","original_title":"Kolja","original_language":"cs","release_date":"1996-05-15"}"#), translations: tr(#"{"translations":[{"iso_639_1":"en","data":{"title":"Kolya"}},{"iso_639_1":"cs","data":{"title":"","overview":"o"}}]}"#))
  check("kolja", kolja.name == "Kolja" && kolja.names == ["Kolja","Kolya"])
  let av = LocalTitle(item: item(#"{"id":3,"title":"Avatar","original_title":"Avatar","original_language":"en"}"#), translations: tr(#"{"translations":[{"iso_639_1":"sk","data":{"title":"","overview":"sk"}},{"iso_639_1":"cs","data":{"title":" ","overview":"cs"}}]}"#))
  check("avatar bez vlastneho nazvu", av.name == nil && av.overview == "sk" && av.names == ["Avatar"])
  let jp = LocalTitle(item: item(#"{"id":4,"name":"x","original_name":"進撃の巨人","original_language":"ja","first_air_date":"2013-04-07"}"#), translations: tr(#"{"translations":[{"iso_639_1":"cs","data":{"name":"Útok titánů"}},{"iso_639_1":"en","data":{"name":"Attack on Titan"}}]}"#))
  check("japonske pismo sa nehlada", jp.name == "Útok titánů" && jp.names == ["Útok titánů","Attack on Titan"] && jp.year == 2013)
}

func recs() {
  func t(_ id: Int, _ name: String, _ imdb: String?, orig: String? = nil, year: Int? = 2011) -> RecommendedTitle { RecommendedTitle(tmdbID: id, isMovie: true, title: name, originalTitle: orig, poster: nil, year: year, imdbID: imdb) }
  let list = [t(1,"Nedotknuteľní","tt1675434",orig:"Intouchables"), t(2,"Amélia z Montmartru","tt0211915"), t(3,"Bez ID",nil), t(4,"Dune",nil,year:2021)]
  var h = p("tt1675434","tt1675434","movie", pos: 7000, dur: 7200, ago: 1); h.name = "The Intouchables"
  var du = p("tt1160419","tt1160419","movie", pos: 7000, dur: 7200, ago: 1); du.name = "Dune"; du.year = 2021
  check("pozrety neanglicky film sa neponukne", list.filter { !KnownTitles(ids: ["tt1675434","tt1160419"], progress: [h, du], watchlist: []).contains($0) }.map(\.tmdbID) == [2,3])
}

@MainActor func store() async {
  let dev = Device("s"); dev.start()
  let t = PlaybackTarget(metaId: "tt5:0", type: "movie", name: "The Intouchables", poster: nil, videoId: "tt5", season: nil, episode: nil, year: 2011, localName: "Nedotknuteľní")
  dev.store.record(target: t, position: 100, duration: 7200)
  check("nazov v historii", dev.store.continueWatching.first?.target.title == "Nedotknuteľní" && dev.store.continueWatching.first?.target.name == "The Intouchables")
  dev.store.record(target: PlaybackTarget(metaId: "tt5:0", type: "movie", name: "The Intouchables", poster: nil, videoId: "tt5", season: nil, episode: nil), position: 200, duration: 7200)
  check("nazov ostane aj pri pokracovani", dev.store.progress["tt5"]?.localName == "Nedotknuteľní" && dev.store.progress["tt5"]?.year == 2011)
  for i in 0..<450 { dev.store.record(target: PlaybackTarget(metaId: "tt7", type: "series", name: "S", poster: nil, videoId: "tt7:1:\(i)", season: 1, episode: i), position: 2590, duration: 2600) }
  check("cistenie za behu", dev.store.progress.count <= 400 && dev.store.isWatched("tt7:1:0") && dev.store.watchedIDs.count == 450 && dev.store.knownTitles.contains("tt7"))
  dev.start(); check("fajky po restarte", dev.store.isWatched("tt7:1:0") && dev.store.watchedIDs.count == 450)
}
await lists(); history(); airing(); titles(); recs(); await store()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
