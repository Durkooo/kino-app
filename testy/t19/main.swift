import Foundation
import FoundationNetworking
// Značky na plagátoch, ukladanie podržaním, ďalší diel, dabing pod návrhmi, „Stále pozeráte?“ a začiatok zoznamu častí.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
func http(_ p: String) async -> Data { try! await URLSession.shared.data(from: URL(string: root + p)!).0 }
func log() async -> [String] { try! JSONDecoder().decode([String].self, from: await http("/log")) }
func tell(_ q: String) async { _ = await http("/set?" + q); _ = await log() }
func addon(_ id: String, _ json: String) -> InstalledAddon { InstalledAddon(manifestURL: URL(string: root + "/\(id)/manifest.json")!, manifest: try! JSONDecoder().decode(AddonManifest.self, from: Data(json.utf8))) }
let cine = addon("cine", #"{"id":"cine","name":"Cinemeta","types":["movie","series"],"resources":["meta"],"idPrefixes":["tt"]}"#)
let ws = addon("ws", #"{"id":"ws","name":"Webshare","types":["movie","series"],"resources":["stream"],"idPrefixes":["tt"]}"#)
func sosac() async -> InstalledAddon { let u = URL(string: root + "/sos/manifest.json")!; return InstalledAddon(manifestURL: u, manifest: try! await AddonClient.fetchManifest(u)) }
func film(_ id: String, _ name: String, year: String? = nil) -> MetaItem { var m = MetaItem(id: id, type: "movie", name: name, poster: "p"); m.releaseInfo = year; return m }
func p(_ id: String, _ type: String = "movie", name: String, pos: Double = 5900, dur: Double = 6000, year: Int? = nil, local: String? = nil, video: String? = nil) -> WatchProgress {
  var x = WatchProgress(videoId: video ?? id, metaId: id, type: type, name: name, poster: nil, position: pos, duration: dur, updated: Date(), year: year); x.localName = local; return x }
func tmdb(_ id: Int, _ names: [String], _ year: Int?, _ type: String = "movie") -> PosterTitle { PosterTitle(tmdbID: id, type: type, raw: names[0], names: names, year: year) }
func rec(_ id: Int, _ name: String, _ imdb: String?, _ year: Int? = nil, movie: Bool = true) -> RecommendedTitle { RecommendedTitle(tmdbID: id, isMovie: movie, title: name, poster: "p", year: year, imdbID: imdb) }
func until(_ seconds: Double = 6, _ f: @MainActor () -> Bool) async -> Bool {
  let end = Date().addingTimeInterval(seconds)
  while Date() < end { if await f() { return true }; try? await Task.sleep(nanoseconds: 10_000_000) }
  return await f() }

func marks() {
  let l = [p("tt1", name: "The Matrix", year: 1999, local: "Matrix"), p("tt2", name: "Half", pos: 900, year: 2010), p("sosac2_9:movies", name: "Duna - (Dune) - CZ - (2021)"), p("tt5", "series", name: "Lost", pos: 100, dur: 100, year: 2004, video: "tt5:1:1")]
  let ix = TitleIndex(progress: Dictionary(uniqueKeysWithValues: l.map { ($0.videoId, $0) }), archive: ["tt77", "tt5:1:0"],
                      watchlist: [film("tt3", "Kolja", year: "1996"), film("sosac2_7:movies", "Pelíšky - CZ - (1999)"), MetaItem(id: "tt4", type: "series", name: "Lost"), film("tt8", "Bez roka")])
  func m(_ t: PosterTitle, _ id: String? = nil) -> String { let x = ix.marks(for: t, imdb: id); return (x.isWatched ? "P" : "") + (x.isSaved ? "U" : "") }
  check("pozrety podla IMDb ID", m(PosterTitle(film("tt1", "Čokoľvek"))) == "P" && m(tmdb(603, ["Úplne iný názov"], 2050), "tt1") == "P")
  check("plagat z TMDB podla nazvu a roka", m(tmdb(603, ["Matrix", "The Matrix"], 1999)) == "P" && m(tmdb(603, ["Matrix"], 2000)) == "P")
  check("rovnaky nazov z ineho roka ani bez roka nie", m(tmdb(1, ["Matrix"], 2021)) == "" && m(tmdb(1, ["Matrix"], nil)) == "" && m(tmdb(1, ["Bez roka"], 2001)) == "")
  check("rovnaky nazov a rok, ale ine IMDb ID", m(tmdb(1, ["Matrix"], 1999), "tt999") == "")
  check("rozpozerany nie je pozrety", m(PosterTitle(film("tt2", "Half"))) == "" && m(tmdb(1, ["Half"], 2010)) == "")
  check("film zo Sosaca aj z TMDB", m(PosterTitle(film("sosac2_9:movies", "Duna - (Dune) - CZ - (2021)"))) == "P" && m(tmdb(1, ["Duna: Část první", "Dune"], 2021), "tt1160419") == "P" && m(tmdb(1, ["Duna", "Dune"], 1984)) == "")
  check("stary zaznam, z ktoreho ostala fajka", m(PosterTitle(film("tt77", "X"))) == "P")
  check("v zozname", m(PosterTitle(film("tt3", "Kolja"))) == "U" && m(tmdb(1, ["Kolja"], 1996)) == "U" && m(tmdb(1, ["Pelíšky"], 1999), "tt0167331") == "U")
  check("serial len ako ulozeny", m(PosterTitle(MetaItem(id: "tt4", type: "series", name: "Lost"))) == "U" && m(PosterTitle(MetaItem(id: "tt5", type: "series", name: "Lost"))) == "" && m(tmdb(1, ["Kolja"], 1996, "series")) == "")
}
func ratings() {
  check("hodnotenie do desat", Rating.value("7.5") == 7.5 && Rating.value("8") == 8 && Rating.value("9,1") == 9.1)
  check("percenta zo Sosaca", Rating.value("75", isOwn: true) == 7.5 && Rating.value("100", isOwn: true) == 10 && Rating.value("6.4", isOwn: true) == 6.4)
  check("nejasne a chybajuce nic", Rating.value("8", isOwn: true) == nil && Rating.value("") == nil && Rating.value("N/A") == nil && Rating.value("0") == nil && Rating.value(nil) == nil && Rating.value("750") == nil)
  check("na plagate", Rating.text(7.46) == "7,5" && Rating.text(8) == "8,0")
  var s = film("sosac2_1:movies", "Temný rytíř - (The Dark Knight) - CZ - (2008)"); s.imdbRating = "90"
  let t = PosterTitle(s); check("plagat zo Sosaca", t.name == "Temný rytíř" && t.names == ["Temný rytíř", "The Dark Knight"] && t.year == 2008 && t.ratingText == "9,0" && t.isMovie)
}
func parts() {
  let l = (1...10).map { Video(id: "v\($0)", season: 1, episode: $0) }
  func s(_ from: Int?) -> [Int] { let r = Episodes.split(l, from: from); return [r.earlier.count, r.rest.first?.episodeNumber ?? 0, r.earlier.count + r.rest.count] }
  check("zoznam od spravnej casti", s(5) == [4, 5, 10] && s(10) == [9, 10, 10] && s(3) == [2, 3, 10])
  check("pre jednu cast sa neskryva", s(2) == [0, 1, 10] && s(1) == [0, 1, 10] && s(nil) == [0, 1, 10] && s(50) == [0, 1, 10])
  let gap = Episodes.split([1, 2, 3, 7, 8].map { Video(id: "\($0)", season: 1, episode: $0) }, from: 5); check("chybajuca cast", gap.rest.map(\.episodeNumber) == [7, 8])
  var w = StillWatching(); var asked: [Bool] = []
  for _ in 0..<3 { asked.append(w.asks); w.continued() }
  check("po troch castiach bez dotyku sa spyta", asked == [false, false, false] && w.asks)
  w.touched(); check("dotyk pocitadlo vynuluje", !w.asks); w.continued(); w.continued(); w.touched(); w.continued(); w.continued(); check("a rata sa odznova", !w.asks); w.continued(); check("az po dalsich troch", w.asks)
}

@MainActor func manager() async {
  let d = UserDefaults(suiteName: "kino19-\(UUID())")!; TestDefaults.current = d; NSUbiquitousKeyValueStore.default = NSUbiquitousKeyValueStore()
  d.set(try! JSONEncoder().encode([cine, await sosac(), ws]), forKey: "installedAddons.v1"); d.set("k", forKey: "tmdbCredential.v1"); d.set(["862": "tt0114709"], forKey: "watchlist.tmdbToImdb.v1")
  let addons = AddonStore(), library = LibraryStore(), w = WatchlistManager(); w.attach(library: library)
  check("prevezme stare ID filmov", TitleIDs.shared.imdb(862, isMovie: true) == "tt0114709" && TitleIDs.shared.imdb(862, isMovie: false) == nil && d.object(forKey: "watchlist.tmdbToImdb.v1") == nil)
  func toggle(_ t: PosterTitle) async { await w.set(t, saved: !w.marks(for: t).isSaved, credential: "k", addons: addons); try? await Task.sleep(nanoseconds: 15_000_000) }
  let ts5 = tmdb(1084244, ["Toy Story 5"], 2026)
  await toggle(ts5)
  check("ulozeny z plagatu TMDB", library.watchlist.map(\.id) == ["tt29355505"] && library.watchlist[0].releaseInfo == "2026" && w.marks(for: ts5) == PosterMarks(isWatched: false, isSaved: true))
  await toggle(ts5); check("a odstraneny", library.watchlist.isEmpty && !w.marks(for: ts5).isSaved)
  _ = await log(); await toggle(ts5); let again = await log(); check("ID si uz pamata: \(again)", again.isEmpty && library.watchlist.count == 1)
  let ts4 = tmdb(301528, ["Toy Story 4"], 2019)
  func save(_ t: PosterTitle, _ on: Bool) async { await w.set(t, saved: on, credential: "k", addons: addons) }
  async let x1: Void = save(ts4, true), y1: Void = save(ts4, true); _ = await (x1, y1); await save(ts4, true); try? await Task.sleep(nanoseconds: 15_000_000); await save(ts4, true)
  check("dve rychle podrzania sa nezrusia", library.watchlist.contains { $0.id == "tt1979376" } && w.busy.isEmpty)
  await save(ts4, false); await save(ts4, false); try? await Task.sleep(nanoseconds: 15_000_000); await save(ts4, false); check("ani dve odstranenia", !library.watchlist.contains { $0.id == "tt1979376" }); await toggle(ts4)
  let dk = PosterTitle(film("sosac2_1:movies", "Temný rytíř - (The Dark Knight) - CZ - (2008)"))
  await toggle(dk); check("film zo Sosaca sa ulozi pod IMDb ID", library.watchlist.first?.id == "tt0468569" && library.watchlist[0].name == "Temný rytíř" && w.marks(for: dk).isSaved && w.marks(for: tmdb(155, ["Temný rytier", "The Dark Knight"], 2008)).isSaved)
  await toggle(dk); check("a odstrani", !library.watchlist.contains { $0.id == "tt0468569" })
  let un = PosterTitle(film("sosac2_5:movies", "Neznámy film - CZ - (2024)"))
  await toggle(un); check("neznamy ostane pod vlastnym ID aj s celym nazvom", library.watchlist.first?.id == "sosac2_5:movies" && library.watchlist[0].name == "Neznámy film - CZ - (2024)" && w.marks(for: un).isSaved)
  await toggle(un); check("a da sa odstranit", !library.watchlist.contains { $0.id == "sosac2_5:movies" })
  await toggle(tmdb(7005, ["Bez IMDb"], 2020)); check("bez IMDb ID sa to povie", w.failed == "Bez IMDb" && !library.watchlist.contains { $0.name == "Bez IMDb" })

  library.record(target: PlaybackTarget(metaId: "tt0435761", type: "movie", name: "Úplne iný názov", poster: nil, videoId: "tt0435761", season: nil, episode: nil), position: 6100, duration: 6180)
  library.record(target: PlaybackTarget(metaId: "sosac2_4:movies", type: "movie", name: "Kolja - CZ - (1996)", poster: nil, videoId: "sosac2_4:movies", season: nil, episode: nil), position: 6200, duration: 6300)
  try? await Task.sleep(nanoseconds: 15_000_000)
  let ts3 = tmdb(10193, ["Toy Story 3"], 2010); check("kym sa ID nezisti, znacka chyba", !w.marks(for: ts3).isWatched)
  await w.identify(credential: "k", addons: addons); try? await Task.sleep(nanoseconds: 15_000_000)
  check("po zisteni ID je na plagate fajka", w.marks(for: ts3).isWatched && TitleIDs.shared.imdb(10193, isMovie: true) == "tt0435761")
  check("film zo Sosaca z historie sa prepojil", library.progress["tt0116790"]?.isWatched == true && library.progress["sosac2_4:movies"]?.moved == true && w.marks(for: tmdb(7004, ["Kolja"], 1996)).isWatched)
  _ = await log(); await w.identify(credential: "k", addons: addons); let l = await log(); check("druhy raz sa uz nepyta: \(l)", l.isEmpty)
  try? await Task.sleep(nanoseconds: 1_200_000_000); let saved = TitleIDs(); check("ID si pamata aj po restarte", saved.imdb(862, isMovie: true) == "tt0114709" && saved.imdb(155, isMovie: true) == "tt0468569" && saved.imdb(1084244, isMovie: true) == "tt29355505" && saved.known == TitleIDs.shared.known)
  await tell("down-3=1"); await toggle(tmdb(863, ["Toy Story 2"], 1999)); check("bez odpovede TMDB sa to povie", w.failed == "Toy Story 2"); await tell("down-3=0")
}

func sequels() async {
  func seed(_ id: String, _ name: String) -> RecommendationSeed { RecommendationSeed(p(id, name: name)) }
  func ask(_ id: String) async -> [RecommendedTitle]? { await TMDBClient.recommendations(for: seed(id, "x"), credential: "k") }
  let one = await ask("tt0114709") ?? []
  check("dalsie diely prve, najblizsi najprv: \(one.map(\.tmdbID))", one.prefix(3).map(\.tmdbID) == [863, 10193, 301528] && one.prefix(3).allSatisfy { $0.isSequel == true } && one.dropFirst(3).allSatisfy { $0.isSequel == nil } && one.count > 8)
  check("kazdy raz, s hodnotenim", Set(one.map(\.id)).count == one.count && one[0].rating == 7.4 && !one.contains { $0.tmdbID == 862 || $0.tmdbID == 600 })
  let four = await ask("tt1979376") ?? []; check("co este nevyslo, nema plagat alebo datum, nie", four.filter { $0.isSequel == true }.map(\.tmdbID) == [1084244])
  let five = await ask("tt29355505") ?? []; check("posledny diel pokracovanie nema", !five.isEmpty && !five.contains { $0.isSequel == true })
  let lone = await ask("tt0500000") ?? []; check("zmazana seria nevadi", !lone.isEmpty && !lone.contains { $0.isSequel == true })
  let broken = await ask("tt0500001"); check("pri vypadku sa skusi neskor", broken == nil)
  let gone = await TMDBClient.localTitle(imdbID: "tt0500000", credential: "k")!.title, down = await TMDBClient.localTitle(imdbID: "tt0500001", credential: "k")!.title
  let r1 = await TMDBClient.relatives(of: gone, credential: "k"), r2 = await TMDBClient.relatives(of: down, credential: "k")
  check("zrusena seria nezahodi ostatne udaje o filme", gone.collection == 404 && r1 != nil && r1!.parts.isEmpty && r2 == nil)
  let s = [seed("tt0114709", "Toy Story")], known = KnownTitles(ids: ["tt0120363", "tt0435761"], progress: [], watchlist: [film("tt0435761", "Toy Story 3")])
  let named = await TMDBClient.withIMDbIDs(one, credential: "k")
  func first(_ keeps: @escaping (RecommendedTitle) -> Bool) -> [Int] { Recommendations.sections(s, known: known, keeps: keeps) { _ in named }[0].titles!.prefix(2).map(\.tmdbID) }
  check("pozrety diel sa preskoci: \(first { _ in false })", first { _ in false }.first == 301528)
  check("prave ulozeny ostane, kde je", first { $0.tmdbID == 10193 } == [10193, 301528])
  check("popis pod plagatom", one[0].caption(dubbing: nil) == "ďalší diel · 1999" && one[0].caption(dubbing: "po česky") == "ďalší diel · po česky" && one[5].caption(dubbing: "po slovensky") == "2014 · po slovensky" && one[5].caption(dubbing: nil) == "2014" && rec(1, "X", nil).caption(dubbing: nil) == nil)
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kino19-\(UUID())"); try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  let old = dir.appendingPathComponent("recommendations.json"), new = dir.appendingPathComponent("recommendations-2.json"); try! Data("{}".utf8).write(to: old)
  await MainActor.run { _ = RecommendationsModel(file: new) }; check("stary subor navrhov zmizne", !FileManager.default.fileExists(atPath: old.path))
}

@MainActor func hints() async {
  TestDefaults.current.set("k", forKey: "tmdbCredential.v1")
  let file = FileManager.default.temporaryDirectory.appendingPathComponent("hints-\(UUID()).json"), h = DubbingHints(file: file)
  await tell("cz-tt29355505=1&sk-tt1979376=1&err-tt0435761=1&none-tt0468569=1")
  let ts5 = rec(1084244, "Toy Story 5", "tt29355505", 2026), ts4 = rec(301528, "Toy Story 4", "tt1979376", 2019), ts3 = rec(10193, "Toy Story 3", "tt0435761", 2010), ts2 = rec(863, "Toy Story 2", "tt0120363", 1999), dark = rec(155, "Temný rytíř", "tt0468569", 2008)
  for t in [ts5, ts3, ts4, ts2, dark, rec(1416, "Chirurgové", "tt0413573", 2005, movie: false), rec(5, "Bez ID", nil)] { h.show(t); h.show(t) }
  let job = Task { await h.run(addons: [cine, ws], delay: 0.02) }
  let done = await until { h.caption("tt29355505") != nil && h.caption("tt1979376") != nil }
  try? await Task.sleep(nanoseconds: 400_000_000)
  let l = await log().filter { $0.hasPrefix("/ws/") }
  check("dabing pod plagatom", done && h.caption("tt29355505") == "po česky" && h.caption("tt1979376") == "po slovensky")
  check("bez dabingu, bez zdrojov a pri chybe nic", h.caption("tt0120363") == nil && h.caption("tt0468569") == nil && h.caption("tt0435761") == nil && h.caption(nil) == nil)
  check("kazdy film raz, serial vobec: \(l.map { $0.suffix(16) })", l == ["tt29355505", "tt0435761", "tt1979376", "tt0120363", "tt0468569"].map { "/ws/stream/movie/\($0).json" })
  h.hide(ts5); let kolja = rec(7004, "Kolja", "tt0116790", 1996); h.show(kolja); h.hide(kolja); h.show(rec(500, "Osamelý", "tt0500000", 2015))
  try? await Task.sleep(nanoseconds: 400_000_000)
  let m = await log().filter { $0.hasPrefix("/ws/") }; check("len to, co je na obrazovke: \(m)", m == ["/ws/stream/movie/tt0500000.json"] || m == ["/ws/stream/movie/tt0116790.json", "/ws/stream/movie/tt0500000.json"])
  job.cancel(); await job.value; h.show(rec(501, "Iný", "tt0500001", 2015)); try? await Task.sleep(nanoseconds: 100_000_000)
  check("po odchode z navrhov ticho", await log().isEmpty)

  let h2 = DubbingHints(file: file); [ts5, ts2, ts3, dark].forEach { h2.show($0) }
  let j2 = Task { await h2.run(addons: [ws], delay: 0.02) }; _ = await until { h2.caption("tt29355505") != nil }
  try? await Task.sleep(nanoseconds: 300_000_000); j2.cancel(); await j2.value
  let n = await log().filter { $0.hasPrefix("/ws/") }
  check("po restarte sa pyta len na nezistene: \(n)", h2.caption("tt29355505") == "po česky" && n == ["/ws/stream/movie/tt0435761.json", "/ws/stream/movie/tt0468569.json"])
  let h3 = DubbingHints(file: nil); await tell("down-ws=1"); (0..<6).forEach { h3.show(rec(600 + $0, "Podobný \($0)", "tt060000\($0)", 2014)) }
  let end = Date(); await h3.run(addons: [ws], delay: 0.02); let o = await log().filter { $0.hasPrefix("/ws/") }.count
  check("ked addon nejde, po troch pokusoch prestane (\(o))", o == 3 && Date().timeIntervalSince(end) < 5); await tell("down-ws=0")
  let h4 = DubbingHints(file: nil); h4.show(ts5); await h4.run(addons: [cine], delay: 0.02); check("bez addonu so zdrojmi nic", h4.caption("tt29355505") == nil)
  try? FileManager.default.removeItem(at: file)
}
@MainActor func platforms() async {
  let m = DiscoverModel(); m.credential = "k"; _ = await log(); await m.reload()
  func step(_ f: () async -> Void) async -> [String] { await f(); return await log().filter { $0.contains("discover") } }
  check("na zaciatku vsetky platformy", await log() == ["/3/discover/movie|-|-"] && m.provider == nil && m.results.count == 15)
  let n = await step { await m.setProvider(8) }; check("Netflix: \(n)", n == ["/3/discover/movie|8|-"] && m.results.first?.id == 900800)
  let same = await step { await m.setProvider(8) }; check("ta ista platforma sa znova nepyta", same.isEmpty && m.results.count == 15)
  _ = await step { await m.setGenre(16) }
  let tv = await step { await m.setType(false) }; check("pri serialoch platforma aj zaner ostanu: \(tv)", tv == ["/3/discover/tv|8|16"] && m.provider == 8 && m.genre == 16 && m.results.first?.id == 900850)
  let bez = await step { await m.setGenre(nil) }; check("vsetky zanre: \(bez)", bez == ["/3/discover/tv|8|-"] && m.genre == nil && m.isList)
  let all = await step { await m.setProvider(nil) }; check("vsetky ju zrusia: \(all)", all == ["/3/discover/tv|-|-"] && m.provider == nil)
  let none = await step { await m.setProvider(nil) }; check("dvakrat vsetky nic nerobi", none.isEmpty)
  await tell("bad=discover"); let e = await step { await m.setProvider(337) }; check("vypadok ukaze chybu: \(e)", m.provider == 337 && m.results.isEmpty && m.error != nil && !m.loading)
  await tell("bad=-"); let r = await step { await m.setProvider(337) }; check("po vypadku ta ista platforma skusi znova: \(r)", r == ["/3/discover/tv|337|-"] && m.results.first?.id == 933750 && m.error == nil)
  check("sest platforiem, kazda raz", DiscoverModel.platforms.count == 6 && Set(DiscoverModel.platforms.map(\.id)).count == 6)
}
func speed() {
  let prog = Dictionary(uniqueKeysWithValues: (0..<600).map { i in let x = p("tt\(i + 100000)", name: "Pán prstenov: Spoločenstvo prsteňa \(i)", year: 2001, local: "Príbeh číslo \(i)"); return (x.videoId, x) })
  let list = (0..<300).map { film("tt\($0 + 200000)", "Môj obľúbený film \($0)", year: "2001") }
  var t = Date(); var ix = TitleIndex(); for _ in 0..<5 { ix = TitleIndex(progress: prog, archive: [], watchlist: list) }
  let build = Date().timeIntervalSince(t) * 200; t = Date(); var n = 0
  for i in 0..<1000 { if ix.marks(for: tmdb(i, ["Návrh číslo \(i)", "Suggestion \(i)"], 2001), imdb: nil).isSaved { n += 1 } }
  print(String(format: "    zoznam znaciek pri 900 tituloch: %.1f ms, jeden plagat: %.3f ms", build, Date().timeIntervalSince(t)), n)
}
marks(); ratings(); parts(); await manager(); await sequels(); await hints(); await platforms(); speed()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
exit(bad == 0 ? 0 : 1)
