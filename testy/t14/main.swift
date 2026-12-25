import Foundation
import FoundationNetworking
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let port = CommandLine.arguments[1]
func http(_ p: String) async -> Data { try! await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)\(p)")!).0 }
func log() async -> [String] { try! JSONDecoder().decode([String].self, from: await http("/log")) }
let now = Date()
func p(_ id: String, _ type: String = "movie", name: String? = nil, pos: Double = 7100, dur: Double = 7200, ago: Double, video: String? = nil, s: Int? = nil, e: Int? = nil, year: Int? = nil, dismissed: Bool? = nil, local: String? = nil) -> WatchProgress {
  var x = WatchProgress(videoId: video ?? id, metaId: id, type: type, name: name ?? "N " + id, poster: nil, position: pos, duration: dur, updated: now.addingTimeInterval(-ago), season: s, episode: e, year: year)
  x.dismissed = dismissed; x.localName = local; return x }
func tt(_ i: Int) -> String { String(format: "tt%07d", i) }
func rec(_ id: Int, _ name: String, _ imdb: String? = nil, orig: String? = nil, year: Int? = 2011, movie: Bool = true) -> RecommendedTitle { RecommendedTitle(tmdbID: id, isMovie: movie, title: name, originalTitle: orig, poster: nil, year: year, imdbID: imdb) }

func recent() {
  var all = (1...14).map { p(tt($0), ago: Double($0) * 3600) }
  all.append(p("tt0000091", "series", pos: 2590, dur: 2600, ago: 60, video: "tt0000091:2:5", s: 2, e: 5))
  let r = Recommendations.recent(all.shuffled(), movies: true, now: now)
  check("poslednych 10 filmov od najnovsieho", r.map(\.id) == (1...10).map(tt))
  check("serialy zvlast", Recommendations.recent(all, movies: false, now: now).map(\.id) == ["tt0000091"])
  check("odstraneny uvolni miesto dalsiemu", Recommendations.recent(all, movies: true, hidden: [tt(3)], now: now).map(\.id) == [1,2,4,5,6,7,8,9,10,11].map(tt))
  let mix = [p("a", pos: 20, ago: 1), p("b", pos: 300, ago: 2), p("c", pos: 3600, ago: 3, dismissed: true), p("d", ago: 4), p("e", pos: 6720, ago: 5)]
  let m = Recommendations.recent(mix, movies: true, now: now)
  check("rozpozerane ano, par sekund a odstranene nie", m.map(\.id) == ["b","d","e"])
  check("rozpozerany je oznaceny", m.map(\.unfinished) == [true, false, false] && m[0].caption == "Rozpozerané · ešte 1 h 55 min" && m[1].caption == "Dopozerané dnes")
  // seriál: rozhoduje najnovšia časť
  let ser = [p("s", "series", pos: 900, dur: 2600, ago: 10, video: "s:1:3", s: 1, e: 3, dismissed: true), p("s", "series", pos: 2600, dur: 2600, ago: 90000, video: "s:1:2", s: 1, e: 2),
             p("t", "series", pos: 10, dur: 2600, ago: 20, video: "t:4:2", s: 4, e: 2), p("t", "series", pos: 2600, dur: 2600, ago: 90000, video: "t:4:1", s: 4, e: 1)]
  let x = Recommendations.recent(ser, movies: false, now: now)
  check("serial odstraneny z pokracovania tu nie je, zacatych par sekund nevadi: \(x.map(\.caption))", x.map(\.id) == ["t"] && x[0].caption.hasPrefix("S4E1 · ") && !x[0].unfinished)
  let so = RecommendationSeed(p("sosac2_1:movies", name: "Další (ne)zdary Cliffa Boothe - (The Further Mis-Adventures of Cliff Booth) - CZ - (2026)", ago: 90000), now: now)
  check("nazov zo Sosaca: \(so.names) \(so.year ?? 0) \(so.caption)", so.name == "Další (ne)zdary Cliffa Boothe" && so.names.count == 2 && so.year == 2026 && ["Dopozerané včera", "Dopozerané pred 2 dňami"].contains(so.caption) && so.meta.id == "sosac2_1:movies")
  let mi = RecommendationSeed(p("tt4912910", name: "Mission: Impossible - Fallout", ago: 1, local: "Mission: Impossible – Fallout SK"), now: now)
  check("nazov s pomlckou ostane cely", mi.names == ["Mission: Impossible – Fallout SK", "Mission: Impossible - Fallout"])
}

func twins() {
  let l = [p("tt1160419", name: "Dune", ago: 1, year: 2021, local: "Duna"), p("sosac2_9:movies", name: "Duna - (Dune) - CZ - (2021)", ago: 2), p("tt0087182", name: "Dune", ago: 3, year: 1984), p("sosac2_8:movies", name: "Duna - (Dune) - CZ - (1984)", ago: 4), p("tt5", name: "Iný", ago: 5)]
  let r = Recommendations.recent(l, movies: true, now: now)
  check("ten isty film pod dvoma ID je raz: \(r.map(\.id))", r.map(\.id) == ["tt1160419","tt0087182","tt5"])
  check("odstraneny sa nevrati pod druhym ID", Recommendations.recent(l, movies: true, hidden: ["tt1160419"], now: now).map(\.id) == ["tt0087182","tt5"])
  check("bez roka sa film radsej neskryje", Recommendations.recent([p("sosac2_9:movies", name: "Duna - (Dune) - CZ - (2021)", ago: 1), p("tt0087182", name: "Dune", ago: 2)], movies: true, now: now).count == 2)
  var d = l; d[0].dismissed = true
  check("ani odstraneny z pokracovania", Recommendations.recent(d, movies: true, now: now).map(\.id) == ["tt0087182","tt5"])
}

func known() {
  let k = KnownTitles(ids: ["tt1675434", "tt1160419", "tt9"], progress: [p("tt1675434", name: "The Intouchables", ago: 1, year: 2011), p("tt1160419", name: "Dune", ago: 1, year: 2021),
      p("sosac2_5:movies", name: "Pomsta - (Revenge) - CZ - (2026)", ago: 1), p("sosac2_10:serials", "series", name: "Ztraceni - (Lost) - CZ - (2004)", ago: 1)],
      watchlist: [MetaItem(id: "tt9", type: "movie", name: "V zozname"), MetaItem(id: "sosac2_7:movies", type: "movie", name: "Kolja - CZ - (1996)")])
  check("podla IMDb ID", k.contains(rec(1, "Nedotknuteľní", "tt1675434", orig: "Intouchables")) && !k.contains(rec(2, "Amélia", "tt0211915")))
  check("bez ID podla nazvu a roka", k.contains(rec(4, "Dune", year: 2021)) && !k.contains(rec(4, "Dune", year: 1984)) && k.contains(rec(5, "V zozname")))
  check("rovnaky nazov s inym IMDb ID nie je ten isty film", !k.contains(rec(6, "Dune", "tt0087182", year: 2021)))
  check("film zo Sosaca podla nazvu a roka, aj ked navrh ma IMDb ID", k.contains(rec(7, "Odplata", "tt777", orig: "Revenge", year: 2026)) && !k.contains(rec(8, "Pomsta", "tt778", year: 1990)) && k.contains(rec(9, "Kolja", "tt0116790", year: 1996)))
  check("serial zo Sosaca", k.contains(rec(10, "Nezvestní", "tt0411008", orig: "Lost", year: 2004, movie: false)) && !k.contains(rec(11, "Lost", "tt5", year: 2004)))
  let seeds = [p("a", ago: 1), p("b", ago: 2), p("c", ago: 3)].map { RecommendationSeed($0, now: now) }
  let l = ["a": [rec(1, "A", "tta"), rec(2, "B", "ttb"), rec(3, "Dune", year: 2021)], "b": [rec(2, "B", "ttb"), rec(4, "D", "ttd"), rec(1, "A", "tta"), rec(5, "E", "tte")]]
  let s = Recommendations.sections(seeds, known: k) { l[$0] }
  check("opakovane idu na koniec, poznane prec, nenacitane nil", s.map(\.id) == ["a","b","c"] && s[0].titles!.map(\.tmdbID) == [1,2] && s[1].titles!.map(\.tmdbID) == [4,5,2,1] && s[2].titles == nil)
}

@MainActor func model() async {
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kino-\(UUID())"); try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  let f = dir.appendingPathComponent("r.json"), cred = "k"
  TestDefaults.current.set(Data([1]), forKey: "recommendations.v2")
  var m = RecommendationsModel(file: f)
  check("stary zaznam z nastaveni zmizne", TestDefaults.current.data(forKey: "recommendations.v2") == nil)
  let seeds = (1...10).map { RecommendationSeed(p(tt($0), ago: Double($0)), now: now) }
  await m.refresh(seeds, credential: ""); var l = await log(); check("bez kluca ziadna otazka", l.isEmpty)
  let t0 = Date(); await m.refresh(seeds, credential: cred); let took = Date().timeIntervalSince(t0)
  l = await log()
  check("kazdy film ma navrhy (\(l.count) otazok, \(String(format: "%.1f", took)) s)", seeds.allSatisfy { m.titles($0.id)?.count == 12 } && m.failed.isEmpty)
  check("odhora", l.filter { $0.contains("/find/") } == seeds.map { "/3/find/\($0.id)" })
  check("IMDb ID doplnene", m.titles(tt(1))!.filter { $0.imdbID == nil }.map { $0.tmdbID % 10 } == [9] && m.titles(tt(1))![0].imdbID?.hasPrefix("tt00000") == true)
  await m.refresh(seeds, credential: cred); l = await log(); check("druhykrat ziadna otazka", l.isEmpty)
  m = RecommendationsModel(file: f); await m.refresh(seeds.reversed(), credential: cred); l = await log()
  check("po restarte zo suboru (\((try! Data(contentsOf: f)).count / 1024) KB)", l.isEmpty && m.titles(tt(10))?.count == 12)
  let new = RecommendationSeed(p(tt(11), ago: 0), now: now)
  await m.refresh([new] + seeds.dropLast(), credential: cred); l = await log(); check("novy film: len jeho otazky", l.filter { $0.contains("/find/") } == ["/3/find/\(tt(11))"] && l.count <= 14)

  // Sosáč a seriály
  let so = [p("sosac2_1:movies", name: "Pomsta - CZ - (2026)", ago: 1), p("sosac2_2:movies", name: "Další (ne)zdary Cliffa Boothe - (The Further Mis-Adventures of Cliff Booth) - CZ - (2026)", ago: 2),
            p("sosac2_3:movies", name: "Kolja - CZ - (1997)", ago: 3), p("sosac2_4:movies", name: "Neznámy film - CZ - (2020)", ago: 4)].map { RecommendationSeed($0, now: now) }
  await m.refresh(so, credential: cred); l = await log()
  l.filter { !$0.contains("external") }.forEach { print("   ", $0) }
  check("spravna Pomsta (rok)", l.contains("/3/movie/7002") && !l.contains("/3/movie/7001"))
  check("podla povodneho nazvu", l.contains("/3/movie/7003"))
  check("rok o jeden vedla", l.contains("/3/movie/7004"))
  check("neznamy film: prazdne, nie chyba", m.titles("sosac2_4:movies") == [] && m.failed.isEmpty)
  let tv = RecommendationSeed(p("tt0000091", "series", pos: 2600, dur: 2600, ago: 1, video: "tt0000091:1:1", s: 1, e: 1), now: now)
  await m.refresh([tv], credential: cred); l = await log()
  check("serial cez tv", l.contains("/3/tv/3091") && m.titles(tv.id)?.count == 12 && m.titles(tv.id)!.allSatisfy { !$0.isMovie })
  let odd = [29, 30].map { RecommendationSeed(p(tt($0), ago: 1), now: now) }
  await m.refresh(odd, credential: cred); check("bez navrhov a 404 nie su vypadok", m.titles(tt(29)) == [] && m.titles(tt(30)) == [] && m.failed.isEmpty); _ = await log()

  // výpadok
  let more = (12...20).map { RecommendationSeed(p(tt($0), ago: Double($0)), now: now) }
  _ = await http("/set?bad=\(tt(13))"); await m.refresh(Array(more.prefix(4)), credential: cred)
  check("jeden zlyha, ostatne pokracuju", m.failed == [tt(13)] && m.titles(tt(12)) != nil && m.titles(tt(14)) != nil && m.titles(tt(15)) != nil)
  _ = await http("/set?bad=nic"); _ = await log(); await m.refresh(Array(more.prefix(4)), credential: cred); l = await log()
  check("skusit znova: len ten chybajuci", m.failed.isEmpty && m.titles(tt(13)) != nil && l.filter { $0.contains("/find/") }.count == 1)
  _ = await http("/set?down=1"); await m.refresh(more, credential: cred); l = await log()
  check("ked TMDB nejde, pyta sa najviac dvakrat (\(l.count))", l.count == 2 && m.failed == Set((16...20).map(tt)) && m.titles(tt(12)) != nil)
  _ = await http("/set?down=0"); await m.refresh(more, credential: cred); check("po vypadku sa doplnia", m.failed.isEmpty && more.allSatisfy { m.titles($0.id) != nil })

  // staré návrhy sa obnovia, pri výpadku ostanú
  var raw = try! JSONSerialization.jsonObject(with: Data(contentsOf: f)) as! [String: [String: Any]]
  let live = Set(seeds.dropLast().map(\.id))
  check("strop 30 zaznamov (\(raw.count))", raw.count <= 30)
  for k in raw.keys { raw[k]!["made"] = Date().addingTimeInterval(-4 * 86_400).timeIntervalSinceReferenceDate }
  try! JSONSerialization.data(withJSONObject: raw).write(to: f)
  m = RecommendationsModel(file: f); _ = await log(); _ = live
  let old = raw.keys.filter { $0.hasPrefix("tt") }.sorted().prefix(3).map { RecommendationSeed(p($0, ago: 1), now: now) }
  _ = await http("/set?down=1"); await m.refresh(old, credential: cred); check("po 3 dnoch sa pyta znova, stare ostanu", m.titles(old[0].id) != nil && m.titles(old[2].id) != nil); _ = await http("/set?down=0")
  _ = await log(); await m.refresh(old, credential: cred); l = await log(); check("obnovia sa", l.filter { $0.contains("/find/") }.count == 3 && m.failed.isEmpty)

  // prepnutie záložky uprostred
  _ = await http("/set?slow=0.08"); let six = (21...26).map { RecommendationSeed(p(tt($0), ago: Double($0)), now: now) }
  let job = Task { await m.refresh(six, credential: cred) }; try? await Task.sleep(nanoseconds: 900_000_000); job.cancel()
  let again = Task { await m.refresh(six, credential: cred) }; await again.value; await job.value
  l = await log(); _ = await http("/set?slow=0")
  check("prerusenie: hotove sa nepytaju znova, ostatne dobehnu", six.allSatisfy { m.titles($0.id)?.count == 12 } && l.filter { $0.contains("/find/") }.count <= 7 && m.failed.isEmpty)
  try? FileManager.default.removeItem(at: dir)
}

@MainActor final class Device {
  let kvs = NSUbiquitousKeyValueStore(), d = UserDefaults(suiteName: "kino14-\(UUID())")!; var store: LibraryStore!
  func start() { NSUbiquitousKeyValueStore.default = kvs; TestDefaults.current = d; store = LibraryStore() }
  func sync(_ c: Cloud, loses: Bool = false) async { TestDefaults.current = d
    if kvs.sync(c, loses: loses) { let k = kvs; await Task.detached { NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: k) }.value }
    try? await Task.sleep(nanoseconds: 12_000_000) }
  func on(_ f: (LibraryStore) -> Void) { TestDefaults.current = d; f(store) }
}
@MainActor func hiding() async {
  let c = Cloud(), a = Device(), b = Device(); a.start(); b.start()
  func settle(loses: Bool = false) async -> Int { for _ in 0..<4 { await a.sync(c); await b.sync(c, loses: loses) }; let w = a.kvs.writes + b.kvs.writes; for _ in 0..<3 { await a.sync(c); await b.sync(c) }; return a.kvs.writes + b.kvs.writes - w }
  func film(_ i: Int, _ pos: Double) -> (LibraryStore) -> Void { { $0.record(target: PlaybackTarget(metaId: tt(i), type: "movie", name: "F\(i)", poster: nil, videoId: tt(i), season: nil, episode: nil), position: pos, duration: 7200); $0.flushCloud() } }
  func shown(_ d: Device) -> [String] { Recommendations.recent(Array(d.store.progress.values), movies: true, hidden: d.store.hiddenSeeds).map(\.id) }
  for i in 1...4 { a.on(film(i, 7100)); try? await Task.sleep(nanoseconds: 2_000_000) }; a.on(film(5, 3000)); _ = await settle()
  check("obe zariadenia maju rovnaky zoznam", shown(a) == [5,4,3,2,1].map(tt) && shown(b) == shown(a))
  a.on { $0.hideSeed(film14(2)) }; b.on { $0.hideSeed(film14(3)) }; let q = await settle(loses: true)
  check("odstranenie naraz na dvoch: \(shown(a))", shown(a) == [5,4,1].map(tt) && shown(b) == shown(a) && a.store.hiddenSeeds == [tt(2), tt(3)] && q == 0)
  check("historia ostala", a.store.isWatched(tt(2)) && b.store.isWatched(tt(3)) && a.store.knownTitles.contains(tt(2)))
  b.on { $0.dismissFromContinue(metaId: tt(5)) }; _ = await settle()
  check("rozpozerany odstraneny z pokracovania zmizne aj z navrhov", shown(a) == [4,1].map(tt) && shown(b) == shown(a) && a.store.continueWatching.isEmpty && a.store.resumePosition(for: tt(5)) == 3000)
  a.on(film(5, 3300)); _ = await settle(); check("po opatovnom pusteni sa vrati", shown(b) == [5,4,1].map(tt) && b.store.continueWatching.map(\.id) == [tt(5)])
  a.start(); check("po restarte", shown(a) == [5,4,1].map(tt))
  b.on { $0.restoreSeeds() }; let r = await settle()
  check("vratit odstranene: \(shown(a))", shown(a) == [5,4,3,2,1].map(tt) && shown(b) == shown(a) && a.store.hiddenSeeds.isEmpty && r == 0)
  a.on { $0.hideSeed(film14(2)) }; _ = await settle(); check("a da sa odstranit znova", b.store.hiddenSeeds == [tt(2)])
  a.on { $0.toggle(film14(2)) }; _ = await settle(); check("Moj zoznam a odstranene sa nemiesaju", b.store.watchlist.map(\.id) == [tt(2)] && b.store.hiddenSeeds == [tt(2)])
}
func film14(_ i: Int) -> MetaItem { MetaItem(id: tt(i), type: "movie", name: "F\(i)") }
func speed() {
  let prog = (0..<600).map { p(tt($0 + 100000), name: "Pán prstenov: Spoločenstvo prsteňa \($0)", ago: Double($0), local: "Príbeh číslo \($0)") }
  let list = (0..<300).map { MetaItem(id: tt($0 + 200000), type: "movie", name: "Môj obľúbený film \($0)") }
  let recs = (0..<10).map { r in (0..<20).map { rec(r * 20 + $0, "Návrh \($0)", "tt9\(r)\($0)") } }
  let t = Date(); var n = 0
  for _ in 0..<5 {
    let s = Recommendations.recent(prog, movies: true), x = Recommendations.recent(prog, movies: false)
    let k = KnownTitles(ids: Set(prog.map(\.metaId)), progress: prog, watchlist: list)
    n += Recommendations.sections(s, known: k) { id in recs[s.firstIndex { $0.id == id }!] }.count + x.count
  }
  print(String(format: "    prepocet zalozky pri 600 zaznamoch: %.1f ms", Date().timeIntervalSince(t) * 200), n)
}
recent(); twins(); known(); await model(); await hiding(); speed()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
exit(bad == 0 ? 0 : 1)
