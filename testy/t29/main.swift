import Foundation
import FoundationNetworking
// Skryť pozreté, „Stihnem do…“, tematické výbery, ďalší diel a oprava hľadania cez TMDB.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
func log() async -> [String] { (try? JSONDecoder().decode([String].self, from: try! await URLSession.shared.data(from: URL(string: root + "/log")!).0)) ?? [] }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Bratislava")!
func day(_ s: String) -> Date { let f = ISO8601DateFormatter(); f.timeZone = cal.timeZone; f.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withSpaceBetweenDateAndTime]; return f.date(from: s)! }

func times() {
  let t = day("2027-01-05 19:40:12"), c = TimeLimit.choices(now: t, calendar: cal).map { TimeLimit.text($0, calendar: cal) }
  check("casy: \(c)", c == ["21:00", "21:30", "22:00", "22:30", "23:00", "23:30", "0:00", "0:30", "1:00"])
  check("presne o pol", TimeLimit.text(TimeLimit.choices(now: day("2027-01-05 19:30:00"), calendar: cal)[0], calendar: cal) == "20:30"); check("sekundu po", TimeLimit.text(TimeLimit.choices(now: day("2027-01-05 19:30:01"), calendar: cal)[0], calendar: cal) == "21:00")
  let u = day("2027-01-05 22:30:00"); check("minuty \(TimeLimit.minutes(u, now: t))", TimeLimit.minutes(u, now: t) == 169); check("plati", !TimeLimit.isOver(u, now: t) && TimeLimit.isOver(u, now: day("2027-01-05 21:55:00")))
  func r(_ id: String, _ left: Double?, _ type: String = "movie") -> ResumeItem { ResumeItem(target: PlaybackTarget(metaId: id, type: type, name: id, poster: nil, videoId: id, season: nil, episode: nil), fraction: 0.5, remaining: left) }
  check("rozpozerane, ktore sa stihnu", TimeLimit.unfinished([r("a", 3000), r("b", 20000), r("c", nil), r("d", 3000, "series"), r("e", 10180)], until: u, now: t).map(\.id) == ["a", "e"])
}

func themes() {
  let all = FilmTheme.all; check("vybery: \(all.count), filmov \(all.reduce(0) { $0 + $1.films.count })", all.count == 48 && all.allSatisfy { $0.films.count >= 2 })
  check("kazdy raz", Set(all.map(\.id)).count == all.count); check("kazdy film vo vybere raz", all.allSatisfy { Set($0.films.map(\.id)).count == $0.films.count })
  check("udaje", all.flatMap(\.films).allSatisfy { $0.id.range(of: #"^tt\d{7,8}$"#, options: .regularExpression) != nil && !$0.name.isEmpty && $0.releaseInfo?.count == 4 && $0.poster != nil && $0.type == "movie" })
  check("serie podla premiery", all.filter { $0.group == .series && $0.note != "podľa deja" }.allSatisfy { t in let y = t.films.map { $0.releaseInfo! }; return y == y.sorted() || ["stredozem"].contains(t.id) })
  for t in all where t.group == .series && t.note != "podľa deja" { let y = t.films.map { $0.releaseInfo! }; if y != y.sorted() { print("   poradie:", t.id, y) } }
  check("oscary od najnovsich", all.filter { $0.group == .oscars }.allSatisfy { t in let y = t.films.map { Int($0.releaseInfo!)! }; return zip(y, y.dropFirst()).allSatisfy { $0 >= $1 } })
  check("vianoce v decembri prve", FilmTheme.sorted(day("2026-12-20 10:00:00"), calendar: cal).first?.id == "vianoce" && FilmTheme.sorted(day("2027-01-06 23:00:00"), calendar: cal).first?.id == "vianoce" && FilmTheme.sorted(day("2026-11-15 00:10:00"), calendar: cal).first?.id == "vianoce")
  check("v januari uz posledne", FilmTheme.sorted(day("2027-01-07 00:01:00"), calendar: cal).last?.group == .christmas && FilmTheme.sorted(day("2026-07-01 10:00:00"), calendar: cal).first?.group == .series)
  let hp = all.first { $0.id == "harry-potter" }!, two = Set(hp.films.prefix(2).map(\.id)), i = ThemeItem(hp, watched: two)
  check("pozrete a dalsi diel na karte: \(i.caption)", i.caption == "8 filmov · pozreté 2" && i.cover.id == hp.films[2].id && i.cover.name == "Harry Potter"); check("nic a vsetko", ThemeItem(hp, watched: []).caption == "8 filmov" && ThemeItem(hp, watched: Set(hp.films.map(\.id))).caption == "8 filmov · všetky pozreté")
  check("mena: \(i.names)", i.names.hasSuffix(" a ďalšie") && hp.row.isOrdered && !all[0].row.isOrdered && hp.row.source == nil); check("dva poradia", all.filter { $0.title == "Star Wars" }.map(\.fullTitle) == ["Star Wars (podľa premiéry)", "Star Wars (podľa deja)"])
  check("karta vyberu", StageItem.theme(i).title.title.name == "Harry Potter" && StageItem.theme(i).id == "theme/harry-potter" && !StageItem.theme(i).isRemovable)
  check("zly zapis nevadi", FilmTheme.parse("tt1|x|2000\n@a|Nič|b|\ntt2|y|2000\n@c|Oscary|d|\n@e|Oscary|f|\ntt3|z|1999\nhlúposť").map(\.id) == ["e"])
}

func layout() {
  var l = HomeLayout(); check("povodne sa ukazuju", l.showsWatched); l.setShowsWatched(false); let first = l.changed
  let back = try! JSONDecoder().decode(HomeLayout.self, from: JSONEncoder().encode(l)); check("zapise sa", !back.showsWatched && back.isOriginal && back == l)
  l.setOrder(["a"]); l.reset(); check("povodne poradie nastavenie nezmeni", !l.showsWatched && l.changed > first)
  let old = try! JSONDecoder().decode(HomeLayout.self, from: Data(#"{"order":["a"],"hidden":[],"changed":700000000}"#.utf8)); check("stary zapis", old.showsWatched && old.order == ["a"])
  func sent(_ l: HomeLayout) -> [String: Any] { try! JSONSerialization.jsonObject(with: ProjectorLink.payload(addons: [], tmdb: "", watchlist: [], progress: [], watched: [], layout: l)) as! [String: Any] }
  check("prenos do projektora", sent(l)["hideWatched"] as? Bool == true && sent(l)["lists"] == nil && sent(old)["hideWatched"] as? Bool == false && sent(old)["lists"] != nil)
}

@MainActor func discover() async {
  let m = DiscoverModel(); m.credential = "k"; _ = await log()
  let until = Date().addingTimeInterval(130 * 60 + 20)
  await m.setUntil(until); var l = await log(); check("dlzka: \(l)", l == ["movie|-|1|40-130"] && m.isList && m.until == until)
  await m.setGenre(27); l = await log(); check("so zanrom: \(l)", l == ["movie|27|1|40-130"]); await m.setType(false); l = await log(); check("serialy cas zrusia: \(l)", m.until == nil && l.first?.hasPrefix("tv") == true && l.first?.hasSuffix("--") == true)
  await m.setUntil(until); check("a cas serialy", m.isMovie && m.until != nil); _ = await log(); await m.setUntil(until); l = await log(); check("ten isty cas sa znova nepyta", l.isEmpty)
  await m.refreshUntil(); l = await log(); check("hned po nacitani netreba", l.isEmpty); await m.refreshUntil(now: Date().addingTimeInterval(20 * 60)); l = await log(); check("po dvadsiatich minutach ano", l.count == 1 && m.until != nil)
  await m.refreshUntil(now: Date().addingTimeInterval(100 * 60)); check("cas uz presiel", m.until == nil); await m.close(); check("domov", !m.isList)
  await m.setUntil(until); await m.setUntil(nil); check("telka: spat na domov", !m.isList); await m.setUntil(until, keepsList: true); await m.setUntil(nil, keepsList: true); check("iPhone: ostanu vsetky filmy", m.isList && m.browsing && m.isMovie)
  await m.setUntil(until); await m.pick(genre: nil, movies: false); check("vyber serialov cas zrusi", m.until == nil); await m.close(); await m.setType(true); _ = await log()

  // Pozreté
  m.setHidden { $0.id % 2 == 0 }; check("skryte hned", m.results.map(\.id) == Array(stride(from: 1, to: 20, by: 2))); try? await Task.sleep(nanoseconds: 300_000_000); l = await log()
  check("a doplnilo sa: \(l), \(m.results.count)", l == ["movie|-|2|---", "movie|-|3|---"] && m.results.count == 30 && m.results.allSatisfy { $0.id % 2 == 1 })
  await m.reload(); check("aj dalsie nacitanie: \(m.results.count)", m.results.count == 20); _ = await log()
  await m.setType(false); check("serialy sa neskryvaju", m.results.count == 20 && m.results.contains { $0.id == 2 }); await m.setType(true)
  m.setHidden(nil); check("spat vsetky: \(m.results.count)", m.results.count == 40 && Set(m.results.map(\.id)).count == 40)
  let p = DiscoverModel(); p.credential = "k"; p.fillsHome = false; p.setHidden { $0.id < 38 }; await p.loadPopular(); check("populárne: prva strana je cela pozreta: \(p.popular.map(\.id).prefix(3))", p.popular.count >= 5 && p.popular.first?.id == 38)
  p.setHidden { _ in true }; while !p.popularEnded { await p.loadPopular() }; check("vsetko pozrete", p.popular.isEmpty && p.popularEnded)
}

@MainActor func online() async {
  let s = await FilmSequel.find(after: "tt0000901", watched: [], credential: "k"); check("dalsi diel: \(s?.title ?? "-")", s?.metaId == "tt0000902" && s?.name == "Second" && s?.localName == "Druhý" && s?.year == 2004 && s?.poster != nil && s?.videoId == "tt0000902")
  check("druhy uz pozrety", await FilmSequel.find(after: "tt0000901", watched: ["tt0000902"], credential: "k")?.metaId == "tt0000903"); check("posledny, ktory vysiel", await FilmSequel.find(after: "tt0000903", watched: [], credential: "k") == nil)
  let none = await FilmSequel.find(after: "tt0133093", watched: [], credential: "k"), noKey = await FilmSequel.find(after: "tt0000901", watched: [], credential: ""); check("mimo serie a bez kluca", none == nil && noKey == nil)
  let found = await TMDBClient.search("matrxi", credential: "k"); check("preklep na TMDB najde len neznamy film", found.titles.map(\.id) == [5] && SearchRepair.isNeeded("matrxi", found: found.titles))
  let row = CatalogRow(id: "c", title: "Cinemeta", items: [MetaItem(id: "tt0133093", type: "movie", name: "The Matrix", poster: nil), MetaItem(id: "own1", type: "movie", name: "x", poster: nil)])
  let r = await SearchRepair.titles("matrxi", found: found.titles, rows: [row], credential: "k"); check("z Cinemety: \(r?.map(\.id) ?? [])", r?.first?.id == 603 && r?.first?.mediaType == "movie")
  let w = await SearchRepair.titles("matrxi", found: [], rows: [], credential: "k"); check("bez Cinemety podla zaciatku slova: \(w?.map(\.id) ?? [])", w?.map(\.id) == [603]); check("nezmysel", await SearchRepair.titles("qwrtzp", found: [], rows: [row], credential: "k") == nil)
  check("v hladani je film raz", SearchMerger.merge(tmdb: r ?? [], rows: [row]).filter { $0.title.contains("Matrix") }.count == 1)
}
times(); themes(); layout()
Task { @MainActor in await discover(); await online(); print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)"); exit(bad == 0 ? 0 : 1) }
RunLoop.main.run()
