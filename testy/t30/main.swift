import Foundation
import FoundationNetworking
// Filmy podľa témy, slovenské a české filmy, od koľkých rokov a hodnotenie z IMDb.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
func log() async -> [String] { (try? JSONDecoder().decode([String].self, from: try! await URLSession.shared.data(from: URL(string: root + "/log")!).0)) ?? [] }
func set(_ q: String) async { _ = try! await URLSession.shared.data(from: URL(string: root + "/set?" + q)!) }
func wait(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }

func topics() {
  let all = FilmTopic.all; check("tem: \(all.count)", all.count == 24)
  check("kazda raz", Set(all.map(\.id)).count == all.count && Set(all.map(\.title)).count == all.count && Set(all.map(\.cover)).count == all.count && !all.contains(.local))
  check("udaje", all.allSatisfy { $0.cover.range(of: #"^tt\d{7,8}$"#, options: .regularExpression) != nil && !$0.keywords.isEmpty && Set($0.keywords).count == $0.keywords.count && $0.text.hasSuffix(".") && $0.languages.isEmpty })
  let c = all.first { $0.id == "katastrofy" }!
  check("otazka: \(c.query(.popular))", c.query(.popular) == ["with_keywords": "5096|189411", "with_genres": "28|12|53|18", "without_genres": "35", "vote_count.gte": "50"])
  check("najlepsie chcu viac hlasov", c.query(.rating)["vote_count.gte"] == "300" && c.query(.newest)["vote_count.gte"] == "20")
  let l = FilmTopic.local.query(.newest); check("slovenske a ceske: \(l)", l == ["with_original_language": "sk|cs", "without_genres": "99", "with_runtime.gte": "60", "vote_count.gte": "1"])
  let i = StageItem.topic(all[0]); check("karta", i.id == "topic/lupeze" && i.title.title.name == "Lúpeže" && i.title.item?.id == "tt0240772" && i.note == nil && !i.isRemovable && i.title.pictures(i.title.base, for: .card).first?.absoluteString == "https://images.metahub.space/background/medium/tt0240772/img")
}

func ages() {
  func y(_ c: String, _ k: String = "SK") -> Int? { AgeLimit.years(c, country: k) }
  check("slovensko a cesko", y("12") == 12 && y("U") == 0 && y("15+", "CZ") == 15 && y("") == nil && y(" ") == nil && y("7") == 7)
  check("ine krajiny", y("0", "DE") == 0 && y("FSK 16", "DE") == 16 && y("12A", "GB") == 12 && y("PG", "GB") == nil && y("R18", "GB") == 18 && y("TP", "FR") == 0 && y("KN", "HU") == 0 && y("AL", "NL") == 0 && y("99", "HU") == nil)
  check("amerika", y("PG-13", "US") == 13 && y("R", "US") == 17 && y("NC-17", "US") == 18 && y("PG", "US") == nil && y("NR", "US") == nil && y("G", "US") == 0 && y("TV-Y7", "US") == 7 && y("TV-14", "US") == 14 && y("TV-MA", "US") == 17 && y("TV-PG", "US") == nil)
  check("prednost", AgeLimit.best(["US": ["R"], "DE": ["12"], "CZ": ["", "15"]]) == 15 && AgeLimit.best(["US": ["R"], "DE": ["12"]]) == 12 && AgeLimit.best(["SK": [""], "US": ["R"]]) == 17 && AgeLimit.best(["IN": ["18"], "US": ["PG"]]) == nil && AgeLimit.best([:]) == nil)
  check("napis", AgeLimit.label(12) == "12+" && AgeLimit.label(0) == "pre všetkých" && AgeLimit.spoken(12) == "Od 12 rokov")
  let d = try! JSONDecoder().decode(TMDBReleaseDates.self, from: Data(#"{"results":[{"iso_3166_1":"SK","release_dates":[{"certification":"18","type":5},{"certification":"12","type":3},{"type":1}]}]}"#.utf8))
  check("prednost ma kino: \(d.certifications)", d.certifications == ["SK": ["12", "18"]])
}

func ratings() {
  var m = MetaItem(id: "tt1", type: "movie", name: "A"); m.imdbRating = "8.8"; let i = StageInfo(m)
  check("z addonu je to IMDb, nie dvakrat", i.rating == nil && i.imdbText == "8,8")
  var s = MetaItem(id: "sosac-1", type: "movie", name: "B"); s.imdbRating = "87"; check("Sosac ma vlastne", StageInfo(s).ratingText == "8,7" && StageInfo(s).imdbRating == nil)
  let both = StageInfo(rating: 8.4, age: 12).filled(from: i); check("vedla seba", both.ratingText == "8,4" && both.imdbText == "8,8" && both.age == 12 && StageInfo(imdbRating: 7).filled(from: i).imdbRating == 7)
}

@MainActor func lists() async {
  _ = await log(); let t = FilmTopic.all[0], m = DiscoverModel(topic: t); m.credential = "k"
  await m.reload(); var l = await log(); check("lupeze: \(l)", l == ["1|sort_by=popularity.desc&vote_count.gte=50&with_keywords=10051|159343"] && m.results.count == 20 && m.isMovie)
  await m.setSort(.rating); l = await log(); check("najlepsie: \(l)", l == ["1|sort_by=vote_average.desc&vote_count.gte=300&with_keywords=10051|159343"])
  await m.setSort(.newest); l = await log(); check("najnovsie: \(l)", l == ["1|primary_release_date.lte=\(Episodes.today)&sort_by=primary_release_date.desc&vote_count.gte=20&with_keywords=10051|159343"])
  m.loadMoreIfNeeded(current: m.results.last!); await wait(300); check("dalsia strana", m.results.count == 40); _ = await log()
  check("zoradenie temy sa nepamata", DiscoverModel(topic: t).sort == .popular)

  let c = DiscoverModel(topic: .local); c.credential = "k"; check("na zaciatku podla oblubenosti", c.sort == .popular && !c.isLoaded)
  await c.reload(); l = await log(); check("slovenske a ceske: \(l)", l == ["1|sort_by=popularity.desc&vote_count.gte=3&with_original_language=sk|cs&with_runtime.gte=60&without_genres=99"])
  await c.setSort(.newest); _ = await log(); check("zoradenie si pamata aj po restarte", DiscoverModel(topic: .local).sort == .newest && DiscoverModel().sort == .popular)
  await c.setLanguageOrder(true); l = await log(); check("najprv slovenske, potom ceske: \(l.count)", l.count == 2 && l[0].contains("with_original_language=sk&") && l[1].contains("with_original_language=cs&") && c.results.first?.id == 1000 && c.results.count == 24)
  for _ in 0..<4 { c.loadMoreIfNeeded(current: c.results.last!); await wait(200) }; l = await log(); check("a tym sa konci: \(l.count), \(c.results.count)", l.count == 2 && l.allSatisfy { $0.contains("=cs&") } && c.results.count == 64)
  let h = DiscoverModel(); h.credential = "k"; await h.setLanguageOrder(true); l = await log(); check("na Domove ostava aj anglictina", l.count == 2 && l[0].contains("=sk") && l[1].contains("=cs"))
  for _ in 0..<4 { h.loadMoreIfNeeded(current: h.results.last!); await wait(200) }; l = await log(); check("anglictina po cestine", l.last?.contains("with_original_language=en") == true)
  c.setHidden { $0.id >= 1000 }; check("pozrete sa skryju aj tu", c.results.allSatisfy { $0.id < 1000 })
}

@MainActor func stage() async {
  let f = FileManager.default.temporaryDirectory.appendingPathComponent("stage-\(UUID().uuidString).json"); _ = await log()
  let s = StageStore(file: f), a = AddonStore()
  func item(_ i: Int, _ movie: Bool = true) -> StageTitle { StageTitle(try! JSONDecoder().decode(TMDBItem.self, from: Data("{\"id\":\(i),\"title\":\"F\"}".utf8)), isMovie: movie) }
  func info(_ t: StageTitle) -> StageInfo { s.entry(t).info(t) }
  let one = item(1), two = item(2), nine = item(9, false)
  await s.load(one, addons: a, credential: "k"); check("vek hned, hodnotenie neskor: \(String(describing: info(one).age))", info(one).age == 15 && info(one).ratingText == "7,0")
  await wait(300); var l = await log(); check("imdb: \(l)", info(one).imdbText == "8,6" && l == ["/3/movie/1", "/cin/meta/movie/tt0000001.json"])
  await s.load(one, addons: a, credential: "k"); await wait(100); l = await log(); check("znova sa nepyta", l.isEmpty)
  await s.load(two, addons: a, credential: "k"); await wait(300); l = await log(); check("bez hodnotenia a veku", info(two).imdbRating == nil && info(two).age == nil && l.count == 2)
  await s.load(two, addons: a, credential: "k"); await wait(200); l = await log(); check("a uz sa nan nepyta", l.isEmpty)
  await s.load(nine, addons: a, credential: "k"); await wait(300); l = await log(); check("serial: \(l)", info(nine).imdbText == "9,1" && info(nine).age == 15 && l.last == "/cin/catalog/series/last-videos/lastVideosIds=tt0000009.json")
  for i in [3, 4] { let t = item(i); await s.load(t, addons: a, credential: "k"); check("zle udaje nevadia", info(t).age == nil && info(t).ratingText == "7,0") }; await wait(200); _ = await log()
  await set("down=1"); let other = StageStore(file: nil); await other.load(one, addons: a, credential: "k"); await wait(300); check("Cinemeta mlci", other.entry(one).info(one).imdbRating == nil)
  await set(""); await other.load(one, addons: a, credential: "k"); await wait(300); check("nabudúce to skúsi znova", other.entry(one).info(one).imdbText == "8,6")
  await wait(2300); let again = StageStore(file: f); _ = await log(); check("po restarte hned", again.entry(one).info(one).imdbText == "8,6" && again.entry(one).info(one).age == 15)
  await again.load(one, addons: a, credential: "k"); l = await log(); check("a bez otazky", l.isEmpty)
  // Záznam z predošlej verzie appky
  let old = FileManager.default.temporaryDirectory.appendingPathComponent("stage-\(UUID().uuidString).json"); let at = Date().timeIntervalSinceReferenceDate
  try! Data("{\"movie-1\":{\"at\":\(at),\"info\":{\"name\":\"Staré\",\"genres\":[],\"addonGenres\":[],\"imdb\":\"tt0000001\"}}}".utf8).write(to: old)
  let o = StageStore(file: old); check("stary zaznam sa ukaze", o.entry(one).info(one).name == "Staré"); await o.load(one, addons: a, credential: "k"); await wait(300); check("a obnovi", o.entry(one).info(one).age == 15 && o.entry(one).info(one).imdbText == "8,6")
}
func clean() { TestDefaults.current.removePersistentDomain(forName: "t30"); TestDefaults.current = UserDefaults(suiteName: "t30")!; for k in TestDefaults.current.dictionaryRepresentation().keys where k.hasPrefix("topic.") { TestDefaults.current.removeObject(forKey: k) } }
clean(); topics(); ages(); ratings()
await lists(); await stage(); clean()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)"); exit(bad == 0 ? 0 : 1)
