import Foundation
import FoundationNetworking
// Rýchlosť pripojenia: aký veľký súbor sa stihne, poradie zdrojov, platnosť merania, samotné meranie a skúška v Nastaveniach.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
func log() async -> [String] { try! JSONDecoder().decode([String].self, from: try! await URLSession.shared.data(from: URL(string: root + "/log")!).0) }
func near(_ a: Double?, _ b: Double, _ part: Double = 0.3) -> Bool { a.map { abs($0 - b) < b * part } ?? false }

func addon(_ name: String) -> InstalledAddon { InstalledAddon(manifestURL: URL(string: "http://x/\(name)/manifest.json")!, manifest: try! JSONDecoder().decode(AddonManifest.self, from: Data(#"{"id":"\#(name)","name":"\#(name)","version":"1","resources":["stream"],"types":["movie"],"catalogs":[]}"#.utf8))) }
func group(_ name: String, _ files: [(String, Double)]) -> StreamGroup {
  StreamGroup(addon: addon(name), streams: files.map { f in try! JSONDecoder().decode(StreamItem.self, from: Data(#"{"title":"\#(f.0)","url":"http://x/\#(f.0.replacingOccurrences(of: " ", with: "_"))","behaviorHints":{"filename":"\#(f.0)","videoSize":\#(Int(f.1 * 1e9))}}"#.utf8)) })
}
func order(_ r: RankedStreams) -> [String] { r.items.map { "\($0.addonName) \(Int((($0.size ?? 0) / 1e8).rounded()))\($0.isHeavy ? "!" : "")" } }

func rules() {
  check("20 Mb/s = film do 8 GB", near(ConnectionSpeed.maxSize(speed: 20e6, length: 7200), 12e9, 0.001) && near(ConnectionSpeed.maxSize(speed: 20e6, length: 2700), 4.5e9, 0.001))
  let s = ConnectionSpeed(sources: ["A": 10e6, "B": 50e6])
  check("prilis velky len z pomaleho zdroja", s.isHeavy(size: 8e9, from: "A", length: 7200) && !s.isHeavy(size: 8e9, from: "B", length: 7200) && !s.isHeavy(size: 5.9e9, from: "A", length: 7200))
  check("nemerany zdroj a neznama velkost sa neobmedzuju", !s.isHeavy(size: 19e9, from: "C", length: 7200) && !s.isHeavy(size: nil, from: "A", length: 7200))
  let g = [group("A", [("Film 2020 CZ 1080p velky.mkv", 15), ("Film 2020 CZ 1080p.mkv", 8), ("Film 2020 CZ 720p.mkv", 3), ("Film 2020 SK 1080p.mkv", 9)]), group("B", [("Film 2020 CZ 1080p b.mkv", 14), ("Film 2020 EN 1080p.mkv", 4)])]
  check("bez merania ako doteraz: \(order(.build(from: g)))", order(.build(from: g)) == ["A 90", "A 150", "A 80", "B 140", "A 30", "B 40"])
  let r = RankedStreams.build(from: g, speed: s)
  check("v ramci jazyka idu plynule prve, z tazkych najmensi: \(order(r))", order(r) == ["A 90!", "B 140", "A 30", "A 80!", "A 150!", "B 40"])
  func hint(_ a: String, _ l: StreamLang, _ q: Int, _ label: String = "") -> SourceHint { SourceHint(addon: a, lang: l.rawValue, quality: q, label: label) }
  let same = hint("A", .cz, VideoQuality.fullHD)
  check("dalsia cast: ten isty jazyk, ale plynulo", r.pick(like: same)?.isHeavy == false && r.pick(like: same)?.lang == .cz && !r.hasCloseMatch(to: same) && RankedStreams.build(from: g).hasCloseMatch(to: same))
  check("rucne vybrany subor plati", r.pick(like: hint("A", .cz, VideoQuality.fullHD, "Film 2020 CZ 1080p velky.mkv"))?.size == 15e9)
  check("bez napovedy slovensky, aj ked je velky", r.pick(like: nil)?.lang == .sk)
  check("jazyk je viac ako plynulost", r.pick(like: hint("A", .sk, VideoQuality.fullHD))?.lang == .sk)
  check("nahrada po zlyhani zacne plynulou", SourceFailover().next(in: r.pool.filter { $0.lang == .cz }, after: .cz)?.addonName == "B")
  // Časť seriálu trvá kratšie, rovnaký súbor je v nej náročnejší. Známa dĺžka má prednosť.
  let t = TitleMatcher(PlaybackTarget(metaId: "tt1", type: "series", name: "Serial", poster: nil, videoId: "tt1:1:2", season: 1, episode: 2, year: nil))
  let e = [group("A", [("Serial S01E02 CZ 1080p.mkv", 3)])]
  check("cast 3 GB pri 10 Mb/s", RankedStreams.build(from: e, for: t, speed: s).items.first?.isHeavy == true && !RankedStreams.build(from: e, speed: s).items[0].isHeavy)
  var long = e[0].streams[0]; long.duration = 7000; var odd = long; odd.duration = 0
  let k = RankedStreams.build(from: [StreamGroup(addon: e[0].addon, streams: [long, odd])], for: t, speed: s).items.map(\.isHeavy)
  check("znama dlzka, nezmyselna nie: \(k)", k == [false, true])
  check("texty", ConnectionSpeed.format(48.4e6) == "48 Mb/s" && ConnectionSpeed.format(3.46e6) == "3,5 Mb/s" && ConnectionSpeed.meaning(50e6) == "Stačí na všetky filmy." && ConnectionSpeed.meaning(10e6) == "Plynulo pôjdu filmy asi do 6,0 GB." && ConnectionSpeed.meaning(0.9e6) == "Na plynulé pozeranie je to málo.")
}

func saving() {
  ConnectionSpeed.Link.test = .wifi
  check("nic nezmerane", ConnectionSpeed.current == nil)
  let a = ConnectionSpeed(sources: ["A": 1e7]), b = ConnectionSpeed(sources: ["A": 2e6])
  ConnectionSpeed.save(a, on: .wifi); ConnectionSpeed.save(b, on: .cellular)
  check("wifi", ConnectionSpeed.current?.sources == ["A": 1e7]); ConnectionSpeed.Link.test = .cellular; check("mobil", ConnectionSpeed.current?.sources == ["A": 2e6])
  ConnectionSpeed.Link.test = .wired; check("na kabli nemerane", ConnectionSpeed.current == nil); ConnectionSpeed.Link.test = nil; check("bez pripojenia", ConnectionSpeed.current == nil)
  ConnectionSpeed.save(nil, on: .cellular); check("vymazat len jedno", ConnectionSpeed.saved(on: .cellular) == nil && ConnectionSpeed.saved(on: .wifi) != nil)
  ConnectionSpeed.save(ConnectionSpeed(sources: ["A": 1e7], date: Date().addingTimeInterval(-31 * 86_400)), on: .wifi); ConnectionSpeed.Link.test = .wifi
  check("po mesiaci uz neplati", ConnectionSpeed.current == nil && ConnectionSpeed.saved(on: .wifi)?.isOld() == true); ConnectionSpeed.save(nil, on: .wifi)
}

func meter() async {
  func m(_ k: String, _ s: Double = 2, _ limit: Int = 60_000_000) async -> (Double?, Double) { let t = Date(); let r = await DownloadMeter.speed(of: URLRequest(url: URL(string: root + "/file/\(k)")!), seconds: s, limit: limit); return (r, Date().timeIntervalSince(t)) }
  async let a = m("16"), b = m("3"), c = m("chyba"), d = m("stranka"), e = m("80", 5, 5_000_000), f = m("0.2", 2)
  var r = await a; check("16 Mb/s: \(r)", near(r.0, 16e6) && r.1 < 3); r = await b; check("3 Mb/s: \(r)", near(r.0, 3e6))
  r = await c; check("chyba servera: \(r)", r.0 == nil && r.1 < 1); r = await d; check("stranka namiesto filmu", r.0 == nil && r.1 < 1)
  r = await e; check("skonci pri limite: \(r)", near(r.0, 80e6, 0.5) && r.1 < 2); r = await f; check("takmer nic: \(r)", r.0 == nil)
  r = await DownloadMeter.speed(of: URLRequest(url: URL(string: "http://127.0.0.1:1/x")!), seconds: 2).map { ($0, 0) } ?? (nil, 0); check("nedostupny server", r.0 == nil)
  let early = Task { try? await Task.sleep(nanoseconds: 50_000_000); return await m("16", 6) }; early.cancel(); let q = await early.value; check("zastavene este pred zaciatkom: \(q)", q.1 < 2)
  let t = Date(), job = Task { await m("16", 6) }; try? await Task.sleep(nanoseconds: 700_000_000); job.cancel(); _ = await job.value; check("da sa zastavit", Date().timeIntervalSince(t) < 2)
}

@MainActor func settings() async {
  TestDefaults.current = UserDefaults(suiteName: "speed\(getpid())")!; ConnectionSpeed.Link.test = .wifi
  let store = AddonStore(); try? await Task.sleep(nanoseconds: 300_000_000)
  var list: [InstalledAddon] = []; for n in ["rychly", "pomaly", "pokazeny", "mrtvy", "prazdny", "zoznam"] { let u = URL(string: "\(root)/\(n)/manifest.json")!; list.append(InstalledAddon(manifestURL: u, manifest: try! await AddonClient.fetchManifest(u))) }
  store.setForTest(list)
  let c = SpeedCheck(); c.load(on: .wifi); check("zatial nic", c.rows.isEmpty && c.date == nil && c.step == nil)
  let job = Task { await c.run(store, on: .wifi) }; try? await Task.sleep(nanoseconds: 1_500_000_000)
  check("pise, co robi: \(c.step ?? "-")", c.step == "Meriam Rychly…"); await c.run(store, on: .wifi); check("druhe spustenie nic nerobi", c.step != nil)
  await job.value
  let r = Dictionary(uniqueKeysWithValues: c.rows.map { ($0.name, $0) })
  check("vsetky zdroje v poradi: \(c.rows.map(\.name))", c.rows.map(\.name) == ["Rychly", "Pomaly", "Pokazeny", "Mrtvy", "Prazdny", "Zoznam"] && c.step == nil && c.date != nil)
  check("rychly \(r["Rychly"]?.speed ?? 0)", near(r["Rychly"]?.speed, 40e6)); check("pomaly \(r["Pomaly"]?.speed ?? 0)", near(r["Pomaly"]?.speed, 4e6))
  check("pokazeny az treti subor \(r["Pokazeny"]?.speed ?? 0)", near(r["Pokazeny"]?.speed, 20e6)); check("nestiahol sa", r["Mrtvy"]?.speed == nil && r["Mrtvy"]?.note == "Súbor sa nepodarilo stiahnuť.")
  check("nema film", r["Prazdny"]?.note == "Skúšobný film v ňom teraz nie je." && r["Zoznam"]?.note != nil)
  check("ulozene len zmerane", Set(ConnectionSpeed.current?.sources.keys.map { $0 } ?? []) == ["Rychly", "Pomaly", "Pokazeny"])
  let found = await store.ranked(for: Dubbing.control).streams.items
  check("hned plati pri hladani: \(found.map { $0.addonName + ($0.isHeavy ? "!" : "") })", found.first?.lang == .sk && found.first?.isHeavy == true && found.filter { $0.addonName == "Pomaly" && $0.lang == .cz }.allSatisfy { !$0.isHeavy })
  let d = SpeedCheck(); d.load(on: .wifi); check("po navrate do Nastaveni", d.rows.map(\.name) == ["Pokazeny", "Pomaly", "Rychly"] && !d.isOld)
  // Zastavené meranie nechá predošlé.
  let before = ConnectionSpeed.current; let stopped = Task { await d.run(store, on: .wifi) }; try? await Task.sleep(nanoseconds: 1_200_000_000); stopped.cancel(); await stopped.value
  check("zastavene meranie nic nezmeni", ConnectionSpeed.current == before && d.rows.count == 3 && d.date != nil && d.step == nil)
  d.forget(); check("vymazat", ConnectionSpeed.current == nil && d.rows.isEmpty && d.date == nil)
}

rules(); TestDefaults.current = UserDefaults(suiteName: "speedsave\(getpid())")!; saving(); await meter(); await settings()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)"); exit(bad == 0 ? 0 : 1)
