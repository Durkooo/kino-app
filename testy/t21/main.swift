import Foundation
import FoundationNetworking
// Javisko: výber platformy a žánru, populárne filmy na iPhone, obrázky žánrov, spoločné hľadanie zdrojov.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
func http(_ p: String) async -> [String] { (try? JSONDecoder().decode([String].self, from: try! await URLSession.shared.data(from: URL(string: root + p)!).0)) ?? [] }
func tell(_ q: String) async { _ = try! await URLSession.shared.data(from: URL(string: root + "/set?" + q)!); _ = await http("/log") }
func item(_ id: Int, _ genres: [Int], _ wide: String? = "x") -> TMDBItem { try! JSONDecoder().decode(TMDBItem.self, from: Data(#"{"id":\#(id),"title":"T\#(id)","poster_path":"/p.jpg","genre_ids":\#(genres)\#(wide.map { #","backdrop_path":"/\#($0)\#(id).jpg""# } ?? "")}"#.utf8)) }

@MainActor func lists() async {
  let m = DiscoverModel(); m.credential = "k"
  func step(_ f: () async -> Void) async -> [String] { _ = await http("/log"); await f(); return await http("/log") }
  check("pred prvym nacitanim", !m.isLoaded && !m.isList)
  var l = await step { await m.reload() }; check("domov: \(l)", l == ["movie|-|-|1|popularity.desc"] && !m.isList && m.isLoaded && m.results.count == 20)
  l = await step { await m.setGenre(27) }; check("horory: \(l)", l == ["movie|-|27|1|popularity.desc"] && m.isList && m.results.first?.id == 27000)
  l = await step { await m.setGenre(27) }; check("ten isty zaner sa znova nepyta", l.isEmpty)
  l = await step { await m.setType(false) }; check("medzi serialmi horory nie su, ostane zoznam vsetkych: \(l)", l == ["tv|-|-|1|popularity.desc"] && m.genre == nil && m.isList && m.browsing)
  l = await step { await m.setGenre(nil) }; check("vsetky zanre vedu na domov", !m.isList && l.count == 1)
  l = await step { await m.setGenre(10765) }; l = await step { await m.setType(true) }; check("zaner sa premeni: \(l)", l == ["movie|-|878|1|popularity.desc"] && m.genre == 878)
  l = await step { await m.setProvider(8) }; check("zaner na platforme: \(l)", l == ["movie|8|878|1|popularity.desc"])
  l = await step { await m.setType(false) }; check("platforma ostane", l == ["tv|8|10765|1|popularity.desc"])
  _ = await step { await m.setType(true) }; l = await step { await m.setSort(.rating) }; check("najlepsie: \(l)", l == ["movie|8|878|1|vote_average.desc"])
  l = await step { await m.setSort(.newest) }; check("najnovsie", l == ["movie|8|878|1|primary_release_date.desc"]); _ = await step { await m.setSort(.popular) }
  l = await step { await m.close() }; check("spat na domov", !m.isList && m.provider == nil && m.genre == nil && l == ["movie|-|-|1|popularity.desc"])
  _ = await step { await m.setProvider(8) }; _ = await step { await m.setProvider(nil) }; check("telka: vsetky platformy vedu na domov", !m.isList)
  // iPhone
  _ = await step { await m.setProvider(8, keepsList: true) }; check("iPhone: platforma otvori zoznam", m.isList && !m.browsing)
  _ = await step { await m.setProvider(nil, keepsList: true) }; check("a vsetky ju zavru, ked sa prislo z domova", !m.isList)
  l = await step { await m.pick(genre: nil, movies: false) }; check("serialy: \(l)", l == ["tv|-|-|1|popularity.desc"] && m.isList && m.browsing && !m.isMovie)
  _ = await step { await m.setProvider(8, keepsList: true) }; check("na platforme", m.provider == 8 && m.browsing)
  _ = await step { await m.setProvider(nil, keepsList: true) }; check("vsetky platformy nechaju zoznam serialov", m.isList && !m.isMovie)
  l = await step { await m.pick(genre: 878, movies: true) }; check("zaner aj typ naraz: \(l)", l == ["movie|-|878|1|popularity.desc"] && m.genre == 878 && !m.browsing)
  // dalsie strany
  l = await step { m.loadMoreIfNeeded(current: m.results.last!); try? await Task.sleep(nanoseconds: 400_000_000) }
  check("druha strana bez opakovania: \(l), \(m.results.count)", l == ["movie|-|878|2|popularity.desc"] && m.results.count == 38 && Set(m.results.map(\.id)).count == 38)
  await tell("badpage=3"); l = await step { m.loadMoreIfNeeded(current: m.results.last!); try? await Task.sleep(nanoseconds: 400_000_000) }
  check("vypadok na dalsej strane zoznam nechá", m.results.count == 38 && m.error != nil && !m.loading)
  await tell("x=1"); l = await step { await m.retry() }; check("skusit znova doplni len ju: \(l)", l == ["movie|-|878|3|popularity.desc"] && m.results.count == 56 && m.error == nil)
  await tell("down=1"); await m.setGenre(35); check("vypadok", m.results.isEmpty && m.error != nil); await tell("x=1"); l = await step { await m.retry() }; check("skusit znova od zaciatku: \(l)", l == ["movie|-|35|1|popularity.desc"] && m.error == nil)
  // rychle prepinanie
  await tell("slow=0.3"); let a = Task { await m.setGenre(28) }; try? await Task.sleep(nanoseconds: 50_000_000); await m.setGenre(12); await a.value
  check("plati posledny vyber", m.genre == 12 && m.results.first?.id == 12000 && m.results.count == 20); await tell("x=1")
}

// Na iPhone zoznam pod Domovom nevidno, po jeho zavretí sa preto nič nesťahuje.
@MainActor func phone() async {
  let m = DiscoverModel(); m.credential = "k"; m.fillsHome = false
  func step(_ f: () async -> Void) async -> [String] { _ = await http("/log"); await f(); return await http("/log") }
  var l = await step { await m.reload() }; check("iPhone: domov sa nepyta: \(l)", l.isEmpty && m.results.isEmpty && !m.isList)
  l = await step { await m.pick(genre: 10765, movies: false) }; check("iPhone: zaner serialov: \(l)", l == ["tv|-|10765|1|popularity.desc"] && m.isList && !m.isMovie && m.results.count == 20)
  l = await step { await m.close() }; check("iPhone: po zavreti nic a znova filmy: \(l)", l.isEmpty && !m.isList && m.isMovie && m.results.isEmpty && m.genre == nil)
  l = await step { await m.setProvider(8, keepsList: true) }; check("iPhone: platforma: \(l)", l == ["movie|8|-|1|popularity.desc"] && m.isList && m.results.count == 20)
  await tell("badpage=2"); _ = await step { m.loadMoreIfNeeded(current: m.results.last!); try? await Task.sleep(nanoseconds: 400_000_000) }; check("iPhone: vypadok", m.error != nil)
  await tell("x=1"); l = await step { m.loadMoreIfNeeded(current: m.results.last!); try? await Task.sleep(nanoseconds: 400_000_000) }
  check("podarena strana chybu zmaze: \(l)", l == ["movie|8|-|2|popularity.desc"] && m.error == nil && m.results.count == 38)
}

@MainActor func popular() async {
  let m = DiscoverModel(); await m.loadPopular(); check("bez kluca nic", await http("/log").isEmpty && !m.popularFailed)
  m.credential = "k"; await tell("down=1"); await m.loadPopular(); check("vypadok ohlasi", m.popularFailed && m.popular.isEmpty)
  await tell("x=1"); await m.loadPopular(); check("potom sa podari", !m.popularFailed && m.popular.count == 20 && m.results.isEmpty)
  async let x: Void = m.loadPopular(); async let y: Void = m.loadPopular(); _ = await (x, y)
  check("naraz len raz", await http("/log").count == 2 && m.popular.count == 38)
  for _ in 0..<8 { await m.loadPopular() }
  check("najviac pat stran, kazdy film raz: \(m.popular.count)", m.popular.count == 92 && Set(m.popular.map(\.id)).count == 92)
  _ = await http("/log"); await m.setGenre(27); check("vyber zanru ich nemeni", m.popular.count == 92); await tell("badpage=1"); await m.loadPopular(); check("hotove sa uz nepyta", !m.popularFailed && m.popular.count == 92); await tell("x=1")
}

@MainActor func tiles() async {
  let g = [Genre(1, "A", "A"), Genre(2, "B", "B"), Genre(3, "C", "C")]
  let c = GenrePictures.choose([1: [item(10, [2, 1]), item(11, [1])], 2: [item(11, [1, 2]), item(10, [2, 1])], 3: [item(11, [1]), item(12, [3], nil)]], genres: g)
  check("prednost ma hlavny zaner, film len raz: \(c)", c == [1: "/x11.jpg", 2: "/x10.jpg"])
  let f = FileManager.default.temporaryDirectory.appendingPathComponent("zanre-\(UUID().uuidString).json"); let p = GenrePictures(file: f)
  check("bez obrazkov", p.url(28, isMovie: true) == nil); await p.load(isMovie: true, credential: ""); check("bez kluca nic", await http("/log").isEmpty)
  await tell("bad=35&slow=0.05"); _ = await http("/most"); let t = Date(); await p.load(isMovie: true, credential: "k"); let most = Int(await http("/most").first ?? "") ?? 99
  let l = await http("/log"); check("otazka na kazdy zaner, najviac pat naraz: \(l.count), \(most)", l.count == 19 && most <= 5 && most > 1 && Date().timeIntervalSince(t) < 3)
  check("obrazky su rozne", Set(Genres.movies.compactMap { p.url($0.id, isMovie: true) }).count == 18 && p.url(28, isMovie: true)?.absoluteString == "https://image.tmdb.org/t/p/w780/b28000.jpg" && p.url(35, isMovie: true) == nil)
  await tell("x=1"); await p.load(isMovie: true, credential: "k"); check("co chybalo, sa skusi znova", await http("/log").count == 19 && p.url(35, isMovie: true) != nil)
  await p.load(isMovie: true, credential: "k"); check("potom uz tyzden nic", await http("/log").isEmpty)
  let q = GenrePictures(file: f); check("po restarte hned", q.url(35, isMovie: true) == p.url(35, isMovie: true)); await q.load(isMovie: true, credential: "k"); check("a bez otazok", await http("/log").isEmpty)
  await tell("down=1"); await q.load(isMovie: true, credential: "k", now: Date().addingTimeInterval(8 * 86_400)); check("vypadok stare nechá", q.url(35, isMovie: true) != nil); await tell("x=1")
  await q.load(isMovie: false, credential: "k"); check("serialy zvlast", await http("/log").allSatisfy { $0.hasPrefix("tv|") } && q.url(10765, isMovie: false) != nil && q.url(10765, isMovie: true) == nil)
  await tell("same=1"); let r = GenrePictures(file: nil); await r.load(isMovie: true, credential: "k"); let urls = Genres.movies.compactMap { r.url($0.id, isMovie: true) }
  check("rovnake zoznamy, aj tak kazdy obrazok iny", urls.count == 19 && Set(urls).count == 19); await tell("x=1")
}

func addon(_ n: String) -> InstalledAddon {
  InstalledAddon(manifestURL: URL(string: root + "/\(n)/manifest.json")!, manifest: try! JSONDecoder().decode(AddonManifest.self, from: Data(#"{"id":"\#(n)","name":"\#(n)","types":["movie"],"idPrefixes":["tt"],"resources":["stream"]}"#.utf8))) }

@MainActor func sources() async {
  let s = AddonStore(); s.setForTest([addon("rychly"), addon("pomaly")]); let all = SourceSearches()
  func film(_ id: String = "tt0133093", name: String = "Matrix") -> PlaybackTarget { PlaybackTarget(metaId: id, type: "movie", name: name, poster: nil, videoId: id, season: nil, episode: nil, year: 1999) }
  _ = await http("/log"); let t0 = Date(); let first = all.search(for: film(), addons: s)
  var steps: [[String]] = []; var early: Double?
  let detail = Task { for await _ in first.changes() { steps.append(first.streams.items.map { $0.lang.badge }); if early == nil, !first.streams.items.isEmpty { early = Date().timeIntervalSince(t0) } } }
  try? await Task.sleep(nanoseconds: 500_000_000)
  let second = all.search(for: film(), addons: s); check("prehrat sa prida k hladaniu z detailu", first === second && !second.isDone)
  var seen = 0; for await _ in second.changes() { seen += 1; if seen == 1 { check("co sa uz naslo, ma hned", second.streams.items.count == 1 && Date().timeIntervalSince(t0) < 0.9) } }
  await detail.value; print("   ", steps, String(format: "%.1f s", Date().timeIntervalSince(t0)))
  check("vysledky pribudaju", steps.last == ["SK", "CZ"] && (early ?? 9) < 0.9 && second.isDone && second.isComplete)
  let l = await http("/log").filter { $0.contains("/stream/") }; check("kazdy addon dostal jednu otazku: \(l)", l.count == 2)
  check("hotove sa pouzije znova", all.search(for: film(), addons: s) === first)
  var n = 0; for await _ in first.changes() { n += 1 }; check("hotove sa ohlasi raz a skonci", n == 1)
  check("ina cast, iny nazov alebo ine addony hladaju znova", all.search(for: film(name: "The Matrix"), addons: s) !== first)
  check("po desiatich minutach znova", all.search(for: film(), addons: s, now: Date().addingTimeInterval(601)) !== first)
  await tell("addon=pomaly"); let b = SourceSearches(), x = b.search(for: film(), addons: s); for await _ in x.changes() {}
  check("po vypadku addonu sa vysledok nepouzije znova", x.isDone && !x.isComplete && x.streams.items.count == 1 && b.search(for: film(), addons: s) !== x); await tell("x=1")
  let e = b.search(for: film("tt0000001"), addons: s); for await _ in e.changes() {}; check("prazdny vysledok tiez nie: \(e.notes)", e.streams.items.isEmpty && e.notes.count == 2 && b.search(for: film("tt0000001"), addons: s) !== e)
  let gone = Task { for await _ in b.search(for: film(name: "Iny"), addons: s).changes() {} ; return Date() }; try? await Task.sleep(nanoseconds: 200_000_000); let c = Date(); gone.cancel(); let end = await gone.value
  check("zrusene cakanie skonci hned", end.timeIntervalSince(c) < 0.3)
  let none = AddonStore(); none.setForTest([]); let z = b.search(for: film(), addons: none); for await _ in z.changes() {}; check("bez addonov skonci hned", z.isDone && z.streams.items.isEmpty)
}

@MainActor func shared() async {
  await tell("slow=0.3"); let s = StageStore(file: nil), a = AddonStore(), m = StageTitle(item(603, [28]), isMovie: true); _ = await http("/log")
  async let one: Void = s.load(m, addons: a, credential: "k"); try? await Task.sleep(nanoseconds: 80_000_000); let t = Date()
  await s.load(m, addons: a, credential: "k"); check("na rozbehnutu otazku sa pocka", s.entry(m).loaded?.runtime == 136 && Date().timeIntervalSince(t) > 0.1); await one
  check("a poslala sa raz", await http("/log") == ["/3/movie/603"]); await tell("x=1")
}

await lists(); await phone(); await popular(); await tiles(); await sources(); await shared()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)"); exit(bad == 0 ? 0 : 1)
