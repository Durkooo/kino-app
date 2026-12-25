import Foundation
import FoundationNetworking
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool, _ extra: Any? = nil) { print(c ? "ok  " : "FAIL", n + (extra.map { ": \($0)" } ?? "")); if !c { bad += 1 } }
let port = Int(CommandLine.arguments[1])!
func dec<T: Decodable>(_ t: T.Type, _ j: String) -> T { try! JSONDecoder().decode(t, from: Data(j.utf8)) }

// ── 7: počet snímok
for (a, b) in [(24000.0/1001, 23.976), (23.9762, 23.976), (23.98, 23.976), (24, 24), (25, 25), (25.02, 25), (29.97, 29.97), (30000.0/1001, 29.97), (30, 30), (50, 50), (60000.0/1001, 59.94), (60, 60)] as [(Double, Double?)] {
  if FrameRate.snap(a) != b { check("snímky \(a)", false, FrameRate.snap(a) as Any) } }
check("nezmyselné údaje", [0, .nan, .infinity, 12.5, 1000, 27, 90000, -24].allSatisfy { FrameRate.snap($0) == nil })

// ── 9: spoznanie dabingu
func man(_ n: String, _ extra: String = "") -> AddonManifest { dec(AddonManifest.self, #"{"id":"\#(n)","name":"\#(n)","types":["movie"],"resources":["stream"]\#(extra)}"#) }
func addon(_ path: String, _ name: String, _ extra: String = "") -> InstalledAddon { InstalledAddon(manifestURL: URL(string: "http://127.0.0.1:\(port)/\(path)/manifest.json")!, manifest: man(name, extra)) }
let WS = addon("ws", "Webshare", #","idPrefixes":["tt"]"#), SOS = addon("sos", "Sosáč TV", #","idPrefixes":["sos:"],"catalogs":[{"type":"movie","id":"m","name":"F","extra":[{"name":"search","isRequired":true}]}]"#)
func ws(_ t: String, _ gb: Double? = 3, note: String = "Likely title match", file: Bool = true) -> StreamItem {
  let d = [t, gb.map { "💾 \($0) GB" } ?? "Size unknown", note].joined(separator: "\\n")
  return dec(StreamItem.self, #"{"name":"Webshare ✅","description":"\#(d)","url":"http://x/a"\#(file ? #","behaviorHints":{"filename":"\#(t)"}"# : "")}"#) }
func sos(_ t: String) -> StreamItem { dec(StreamItem.self, #"{"title":"\#(t)","url":"http://x/a"}"#) }
func L(_ w: [StreamItem], _ s: [StreamItem] = []) -> String { Dubbing.language(in: [StreamGroup(addon: WS, streams: w), StreamGroup(addon: SOS, streams: s)].filter { !$0.streams.isEmpty })?.badge ?? "-" }
let cases: [(String, String, String)] = [
  ("Sosáč CZ", L([], [sos("CZ - HD - subtitles : CZ")]), "CZ"), ("Sosáč SK", L([], [sos("SK - HD")]), "SK"), ("Sosáč len EN s titulkami", L([], [sos("EN - HD - subtitles : CZ")]), "-"),
  ("Sosáč nórsky", L([], [sos("NO - HD - subtitles : CZ")]), "-"),
  ("jeden súbor CZ nestačí", L([ws("Film.2026.1080p.CZ.mkv")]), "-"), ("dva rôzne CZ stačia", L([ws("Film.2026.1080p.CZ.mkv"), ws("Film.2026.720p.CZ.mkv")]), "CZ"),
  ("ten istý súbor dvakrát nestačí", L([ws("Film.2026.1080p.CZ.mkv"), ws("Film.2026.1080p.CZ.mkv")]), "-"),
  ("CZ dabing stačí raz", L([ws("Film 2026 CZ dabing 1080p.mkv")]), "CZ"), ("cz_dab malé", L([ws("film_2026_1080p_cz_dab.mkv")]), "CZ"), ("SK dabing", L([ws("Film.2026.SK.dabing.1080p.mkv")]), "SK"), ("SKdab", L([ws("Film.2026.1080p.SKdab.mkv")]), "SK"),
  ("len titulky", L([ws("Film.2026.1080p.EN.CZ.titulky.mkv"), ws("Film.2026.EN.cz.tit.mkv"), ws("Film 2026 1080p CZ titulky.mkv")]), "-"),
  ("kino dabing", L([ws("Film 2026 1080p CZ kino dabing.mkv")]), "-"), ("dabing z kina", L([ws("Film 2026 1080p CZ dabing z kina.mkv"), ws("Film 2026 720p CZ zvuk z kina.mkv")]), "-"), ("CZ audio kino", L([ws("Film.2026.1080p.CZ.audio.kino.mkv"), ws("Film.2026.WEB.CZ.KINO.ZVUK.mkv")]), "-"),
  ("CAM", L([ws("Film.2026.CAM.CZ.dabing.mkv"), ws("Film.2026.HDTS.CZ.mkv"), ws("Film.2026.TS.CZ.720p.mkv")]), "-"),
  ("trailer malý", L([ws("Film 2026 CZ dabing trailer.mkv", 0.05)]), "-"), ("trailer bez veľkosti", L([ws("Film 2026 CZ dabing trailer.mkv", nil)]), "-"), ("ukážka bez veľkosti", L([ws("Film 2026 CZ dabing ukázka.mkv", nil)]), "-"),
  ("slovo trailer v názve filmu", L([ws("Trailer Park Boys 2006 CZ dabing.mkv", 1.2)]), "CZ"),
  ("možno iný film", L([ws("Film.CZ.dabing.mkv", 3, note: "Possible title match (based on filename)")]), "-"),
  ("priveľký súbor sa pustiť nedá", L([ws("Film.2026.1080p.REMUX.CZ.dabing.mkv", 34)]), "-"),
  ("len SD dabing", L([ws("Film.2026.DVDRip.CZ.dabing.avi", 0.9)]), "CZ"),
  ("jeden SK a jeden CZ", L([ws("Film.2026.1080p.SK.mkv"), ws("Film.2026.720p.CZ.mkv")]), "CZ"), ("dva SK a jeden CZ", L([ws("Film.2026.1080p.SK.mkv"), ws("Film.2026.720p.SK.mkv"), ws("Film.2026.720p.CZ.mkv")]), "SK"),
  ("Kinoman nie je kino", L([ws("Kinoman 2026 CZ dabing.mkv")]), "CZ"), ("nič", L([]), "-"),
]
for (n, got, want) in cases where got != want { check(n, false, "\(got), malo byť \(want)") }
check("spoznanie dabingu (\(cases.count) prípadov)", cases.allSatisfy { $0.1 == $0.2 })

// ── 9: záznamy, novinky, zlučovanie
let now = Date(), H = 3600.0, D = 86400.0
func film(_ n: Int, _ type: String = "movie") -> MetaItem { var m = MetaItem(id: String(format: "tt%07d", n), type: type, name: "Film \(n)", poster: nil); m.releaseInfo = "\(2000 + n % 20)"; return m }
func id(_ n: Int) -> String { film(n).id }
let recs: [String: DubbingRecord] = [
  id(1): DubbingRecord(checked: now, missing: now - 10*D, found: now, lang: 1), id(2): DubbingRecord(checked: now, missing: nil, found: now - D, lang: 0),
  id(3): DubbingRecord(checked: now - 21*H, missing: now - 5*D), id(4): DubbingRecord(checked: now - 5*H, missing: now - 5*D),
  id(5): DubbingRecord(checked: now, missing: now - 90*D, found: now - 31*D, lang: 1), id(6): DubbingRecord(checked: now, missing: now - 9*D, found: now - 3*D, lang: 0),
  id(7): DubbingRecord(checked: now, missing: now - 9*D, found: now - D, lang: 0, hidden: true), id(8): DubbingRecord(checked: now, missing: now - 9*D, found: now - D, lang: 0)]
let list = (1...9).map { film($0) } + [film(10, "series"), MetaItem(id: "sos:1", type: "movie", name: "X", poster: nil)]
check("na rade sú nové a včerajšie", Dubbing.due(list, records: recs, now: now).map(\.id) == [id(9), id(3)], Dubbing.due(list, records: recs, now: now).map(\.id))
check("najviac 15 naraz", Dubbing.due((20..<60).map { film($0) }, records: [:]).count == 15)
let nn = Dubbing.news(list, records: recs, watched: [id(8)], now: now)
check("novinky", nn.map(\.id) == [id(1), id(6)] && nn.map(\.caption) == ["po česky · dnes", "po slovensky · pred 3 dňami"], nn.map(\.caption))
check("popisky v zozname", [1, 2, 3, 9].map { Dubbing.caption(recs[id($0)]) } == ["po česky", "po slovensky", "zatiaľ bez dabingu", nil])
func rnd() -> Date? { Bool.random() ? nil : now - Double(Int.random(in: 0..<4)) * D }
var law = true
for _ in 0..<3000 {
  func r() -> DubbingRecord { DubbingRecord(checked: rnd() ?? now, missing: rnd(), found: rnd(), lang: [nil, 0, 1].randomElement()!, hidden: [nil, true].randomElement()!) }
  let a = r(), b = r(), c = r()
  if a.merged(with: b) != b.merged(with: a) || a.merged(with: b).merged(with: c) != a.merged(with: b.merged(with: c)) || a.merged(with: a) != a { law = false }
}
check("zlučovanie nezávisí od poradia", law)
var many: [String: DubbingRecord] = [:]; for i in 0..<900 { many[id(i)] = DubbingRecord(checked: now - Double(i / 3) * H, missing: now) }
let sh = Dubbing.shared(many); check("do iCloudu 400 najnovších", sh.count == 400 && Dubbing.shared(sh) == sh && sh[id(0)] != nil && sh[id(899)] == nil, "\((try! JSONEncoder().encode(sh)).count / 1000) KB")

// ── 9: naživo so serverom
func http(_ p: String) async -> Data { (try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)\(p)")!))?.0 ?? Data() }
func set(_ q: String) async { _ = await http("/set?" + q) }
func log() async -> [String] { (try? JSONDecoder().decode([String].self, from: await http("/log"))) ?? [] }

@MainActor final class Device {
  let kvs = NSUbiquitousKeyValueStore(), d: UserDefaults; var w: DubbingWatch!, h: SearchHistory!
  init(_ n: String) { UserDefaults().removePersistentDomain(forName: n); d = UserDefaults(suiteName: n)!; boot() }
  func use() { TestDefaults.current = d; NSUbiquitousKeyValueStore.default = kvs }
  func boot() { use(); w = DubbingWatch(); h = SearchHistory() }
  func sync(_ c: Cloud, loses: Bool = false) async {
    use(); if kvs.sync(c, loses: loses) { let k = kvs; await Task.detached { NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: k) }.value }
    try? await Task.sleep(nanoseconds: 15_000_000) }
  func run(_ films: [MetaItem], _ a: [InstalledAddon] = [WS, SOS]) async { use(); await w.refresh(films: films, addons: a, delay: 0.01) }
  /// Posunie uložené časy do minulosti, akoby ubehli dni.
  func age(_ days: Double) {
    use(); var r = w.records
    for (k, v) in r { r[k] = DubbingRecord(checked: v.checked - days*D, missing: v.missing.map { $0 - days*D }, found: v.found.map { $0 - days*D }, lang: v.lang, hidden: v.hidden) }
    let data = try! JSONEncoder().encode(r); d.set(data, forKey: "dubbing.v2"); kvs.set(data, forKey: "dubbing.v2"); w = DubbingWatch() }
}
@MainActor func live() async {
  let films = (1...6).map { film($0) }
  let a = Device("t11a")
  await set("dub-ws-tt0000002=1&err-tt0000003=1&err-sos-tt0000004=1")
  await a.run(films)
  func cap(_ d: Device, _ n: Int) -> String? { Dubbing.caption(d.w.records[id(n)]) }
  func news(_ d: Device, _ f: [MetaItem]? = nil) -> [String] { Dubbing.news(f ?? films, records: d.w.records, watched: []).map { $0.meta.name + " " + $0.caption } }
  check("prvá kontrola je len východisko", news(a).isEmpty && cap(a, 1) == "zatiaľ bez dabingu" && cap(a, 2) == "po česky")
  check("výpadok addonu neznamená „bez dabingu“", cap(a, 3) == nil && cap(a, 4) == nil && a.w.records[id(3)]?.missing == nil)
  _ = await log(); await a.run(films); let quiet = await log(); check("v ten istý deň sa už nepýta", quiet.isEmpty, quiet.count)

  a.age(2); await set("dub-sos-tt0000001=1&err-tt0000003=0&err-sos-tt0000004=0&dub-ws-tt0000003=1")
  await a.run(films)
  check("o dva dni pribudol dabing", news(a) == ["Film 1 po česky · dnes"], news(a))
  check("film bez východiska sa neohlási", cap(a, 3) == "po česky" && a.w.records[id(3)]?.gained == nil)

  a.age(2); await set("nomatrix-ws=1&down-sos=1"); _ = await log()
  let before = a.w.records; await a.run(films); let l1 = await log()
  check("keď addony nejdú, nič sa nezapíše", a.w.records == before && !l1.contains { $0.contains("tt0000005") }, l1.count)
  await set("nomatrix-ws=0&down-sos=0"); _ = await log(); await a.run(films); let l2 = await log(); check("a hodinu sa to neskúša", l2.isEmpty)

  a.boot(); await set("nomatrix-ws=1&dub-sos-tt0000005=1"); let f6 = a.w.records[id(6)]!.missing, f7 = film(7); await a.run(films + [f7])
  check("bez jedného addonu sa dabing nájde, ale „bez dabingu“ nie", cap(a, 5) == "po česky" && a.w.records[f7.id]?.missing == nil && a.w.records[f7.id] != nil && a.w.records[id(6)]!.missing == f6, news(a))
  await set("nomatrix-ws=0")

  // Prvá verzia zapísala aj dabing iných dielov
  let m = Device("t11m"), v1 = [id(1): DubbingRecord(checked: now, missing: now - 9*D, found: now - D, lang: 0), id(2): DubbingRecord(checked: now - 2*D, missing: now - 5*D)]
  m.d.removeObject(forKey: "dubbing.v2"); m.d.set(try! JSONEncoder().encode(v1), forKey: "dubbing.v1"); m.kvs.local["dubbing.v1"] = try! JSONEncoder().encode(v1); m.kvs.local["dubbing.v2"] = nil; m.boot()
  check("z prvej verzie len to, že dabing nebol", m.w.records.count == 1 && m.w.records[id(2)]?.missing == v1[id(2)]!.missing && m.d.data(forKey: "dubbing.v1") == nil && m.kvs.data(forKey: "dubbing.v1") != nil && m.kvs.data(forKey: "dubbing.v2") != nil, m.w.records)
  await set("other-ws-tt0000001=1&dub-ws-tt0000001=0&dub-sos-tt0000001=0"); await m.run([film(1), film(2)])
  check("dabing iného dielu sa neráta", cap(m, 1) == "zatiaľ bez dabingu" && cap(m, 2) == "po česky" && news(m) == ["Film 2 po česky · dnes"], (cap(m, 1), news(m)))
  await set("other-ws-tt0000001=0&dub-sos-tt0000001=1")

  // Odchod z Domova uprostred hľadania a hneď návrat
  let b = Device("t11b"), lot = (8...20).map { film($0) }
  await set("slow=0.12"); b.use()
  let first = Task { await b.w.refresh(films: lot, addons: [WS, SOS], delay: 0.01) }
  try? await Task.sleep(nanoseconds: 1_600_000_000); first.cancel()
  let second = Task { await b.w.refresh(films: lot, addons: [WS, SOS], delay: 0.05) }
  await first.value; let part = b.w.records.count; await set("slow=0"); _ = await log(); await second.value
  let asked = (await log()).filter { $0.contains("/ws/stream/movie/tt00000") }
  check("po prerušení pokračuje, kde skončil", part > 0 && part < lot.count && b.w.records.count == lot.count && asked.count == lot.count - part, "\(part) + \(asked.count)")

  // iPhone a telka
  let c = Cloud(), p = Device("t11p"), t = Device("t11t")
  await p.run([film(21), film(22)]); await t.run([film(22), film(23)])
  for _ in 0..<4 { await p.sync(c); await t.sync(c) }
  check("zariadenia majú rovnaké záznamy", p.w.records == t.w.records && p.w.records.count == 3)
  let w0 = p.kvs.writes + t.kvs.writes; for _ in 0..<3 { await p.sync(c); await t.sync(c) }; check("po ustálení ticho", p.kvs.writes + t.kvs.writes == w0)
  p.age(2); t.age(2); await set("dub-ws-tt0000021=1&dub-ws-tt0000022=1")
  await p.sync(c); await t.sync(c); await p.run([film(21), film(22)]); await t.run([film(23)])
  for _ in 0..<4 { await p.sync(c, loses: true); await t.sync(c, loses: true) }
  check("novinku vidno aj na telke", news(t, (21...23).map { film($0) }).count == 2 && t.w.records == p.w.records, news(t, (21...23).map { film($0) }))
  t.use(); t.w.hide(id(21)); for _ in 0..<3 { await t.sync(c); await p.sync(c) }
  check("skrytie platí všade", news(p, (21...23).map { film($0) }) == ["Film 22 po česky · dnes"], news(p, (21...23).map { film($0) }))
  t.boot(); check("po reštarte rovnako", t.w.records == p.w.records)

  // ── 11: naposledy hľadané
  func names(_ d: Device) -> [String] { d.h.recent.items.map(\.name) }
  p.use(); for i in 1...14 { p.h.add(film(i), caption: "Film · \(2000 + i)"); usleep(1000) }
  p.h.add(Person(id: 31, name: "Tom Hanks", role: "Forrest Gump", photo: "/h.jpg"))
  check("najviac 12, najnovšie prvé", names(p).count == 12 && names(p).prefix(2) == ["Tom Hanks", "Film 14"], names(p))
  usleep(1000); p.h.add(film(10), caption: nil); check("znova otvorený ide dopredu", names(p).first == "Film 10" && Set(names(p)).count == 12)
  t.use(); t.h.add(film(25), caption: "Film"); for _ in 0..<4 { await p.sync(c, loses: true); await t.sync(c, loses: true) }
  check("rovnako na iPhone aj telke", p.h.recent == t.h.recent && names(t).prefix(2) == ["Film 25", "Film 10"], names(t))
  let w1 = p.kvs.writes + t.kvs.writes; for _ in 0..<3 { await p.sync(c); await t.sync(c) }; check("ticho", p.kvs.writes + t.kvs.writes == w1)
  p.boot(); check("po reštarte", p.h.recent == t.h.recent)
  t.use(); t.h.clear(); p.use(); usleep(2000); p.h.add(film(26), caption: "Film")
  for _ in 0..<4 { await t.sync(c, loses: true); await p.sync(c, loses: true) }
  check("vymazané sa nevráti, nové ostane", names(p) == ["Film 26"] && names(t) == ["Film 26"], names(t))
  let per = p.h.recent; check("človek sa dá znova otvoriť", per.items.count == 1)
}

// ── 11: ľudia z TMDB
func found(_ q: String, _ j: String) -> TMDBFound { TMDBFound(hits: dec(TMDBSearchPage.self, #"{"page":1,"results":[\#(j)]}"#).results.compactMap(\.value), query: q) }
let hanks = #"{"id":31,"media_type":"person","name":"Tom Hanks","profile_path":"/h.jpg","known_for":[{"id":13,"media_type":"movie","title":"Forrest Gump","original_title":"Forrest Gump"},{"id":857,"media_type":"movie","title":"Zachráňte vojaka Ryana"},{"id":1,"media_type":"tv","name":"Tretí"}]}"#
let nofoto = #"{"id":32,"media_type":"person","name":"Tomáš Hanks","profile_path":null,"known_for":[]}"#
let movie = #"{"id":603,"media_type":"movie","title":"Matrix","original_title":"The Matrix","poster_path":"/m.jpg","release_date":"1999-03-31","original_language":"en"}"#
let tv = #"{"id":604,"media_type":"tv","name":"Seriál","poster_path":"/s.jpg","first_air_date":"2015-01-01"}"#
let rocky = #"{"id":33,"media_type":"person","name":"Rocky Carroll","profile_path":"/r.jpg","known_for":null}"#
var r = found("tom hanks", [movie, nofoto, hanks, tv].joined(separator: ","))
check("herec podľa mena", r.people.map(\.name) == ["Tom Hanks"] && r.people[0].role == "Forrest Gump, Zachráňte vojaka Ryana" && r.people[0].photoURL?.hasSuffix("/w185/h.jpg") == true && r.peopleFirst && r.titles.map(\.id) == [603, 604], r.people)
r = found("Hanks Tom", hanks); check("na poradí slov nezáleží", r.people.count == 1 && r.peopleFirst)
r = found("tom ha", hanks); check("stačí začiatok mena", r.people.count == 1 && r.peopleFirst)
r = found("rocky", [movie, rocky].joined(separator: ",")); check("pri názve filmu sú ľudia až pod filmami", r.people.count == 1 && !r.peopleFirst && r.people[0].role == nil)
r = found("matrix", [movie, hanks].joined(separator: ",")); check("nesúvisiaci človek sa neukáže", r.people.isEmpty && r.titles.count == 1)
r = found("tomáš hanks", nofoto); check("prvý výsledok aj bez fotky", r.people.count == 1 && r.peopleFirst)
r = found("x", #"{"id":5},{"media_type":"person"},{"media_type":"collection","id":7,"name":"K","poster_path":"/k"},"# + movie); check("chybné riadky neprekážajú", r.titles.map(\.id) == [603] && r.people.isEmpty, r)
check("prázdne hľadanie", TMDBFound().titles.isEmpty)

await live()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
exit(bad == 0 ? 0 : 1)
