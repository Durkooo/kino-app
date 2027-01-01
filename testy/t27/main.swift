import Foundation
import FoundationNetworking
// Film sa seká, nahlásené súbory, správa o chybe, koniec predplatného, poradie zoznamov, čas konca.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
let SO = BuiltInSource.sosac, WS = BuiltInSource.webshare, FS = BuiltInSource.fastShare
func film(_ id: String, _ name: String, _ year: Int? = nil) -> PlaybackTarget { PlaybackTarget(metaId: id, type: "movie", name: name, poster: nil, videoId: id, season: nil, episode: nil, year: year) }
let matrix = film("tt0133093", "The Matrix", 1999), dune = film("tt1160419", "Dune", 2021)
let GB = 1_073_741_824.0

func stutters() {
  /// Plán: (čas beží, hlási načítavanie, koľko polsekúnd). Vráti polsekundu, v ktorej sa to ohlásilo.
  func run(_ w: inout StutterWatch, _ plan: [(Bool, Bool, Int)]) -> Int? { var n = 0; for (m, b, c) in plan { for _ in 0..<c { n += 1; if w.tick(moving: m, buffering: b) { return n } } }; return nil }
  let play = { (c: Int) in (true, false, c) }, stop = { (c: Int) in (false, true, c) }, quiet = { (c: Int) in (false, false, c) }
  var w = StutterWatch(); check("dlhe nacitanie na zaciatku nie je sekanie", run(&w, [stop(60), play(400)]) == nil)
  w = StutterWatch(); check("tri zastavenia", run(&w, [play(20), stop(4), play(20), stop(4), play(20), stop(3)]) == 71)
  w = StutterWatch(); check("dve zastavenia nie", run(&w, [play(20), stop(6), play(20), stop(6), play(500)]) == nil)
  w = StutterWatch(); check("jedno dlhe zastavenie", run(&w, [play(20), stop(24)]) == 44); check("suhrn: \(w.summary)", w.summary == "1× za 5 min, spolu 12 s")
  w = StutterWatch(); check("trhnutie do sekundy nevadi", run(&w, Array(repeating: [play(10), stop(2)], count: 30).flatMap { $0 }) == nil)
  w = StutterWatch(); check("tri zastavenia dlho po sebe nie", run(&w, Array(repeating: [play(400), stop(4)], count: 6).flatMap { $0 }) == nil)
  w = StutterWatch(); check("obraz ide zo zasoby, len cas stoji", run(&w, Array(repeating: [play(20), quiet(8)], count: 20).flatMap { $0 }) == nil)
  w = StutterWatch(); check("nacitanie ohlasene az na konci sa rata", run(&w, Array(repeating: [play(20), quiet(6), (true, true, 1)], count: 3).flatMap { $0 }) == 81)
  w = StutterWatch(); check("dlhe statie sa rata aj bez hlasenia", run(&w, [play(20), quiet(14), play(20), quiet(14)]) == 66)
  w = StutterWatch(); check("seka sa od prvej chvile", run(&w, [stop(10)] + Array(repeating: [play(3), stop(6)], count: 10).flatMap { $0 }) != nil)
  w = StutterWatch(); var hit = false
  for _ in 0..<5 { _ = run(&w, [play(20)]); w.interrupted(); if run(&w, [stop(30), play(10)]) != nil { hit = true } }
  check("nacitanie po skoku sa nerata", !hit)
}

func ranked(_ id: String, _ lang: StreamLang, _ q: String, gb: Double?, _ addon: InstalledAddon = Webshare.addon) -> StreamItem {
  var s = StreamItem(); s.url = (addon.id == Sosac.addon.id ? "sosac:" : "webshare:") + id; s.title = "\(id) \(lang == .cz ? "CZ" : lang == .sk ? "SK" : "EN") \(q)" + (gb.map { " \(String(format: "%.2f", $0)) GB" } ?? "")
  s.behaviorHints = gb.map { StreamItem.Hints(filename: "\(id).mkv", videoSize: FlexibleNumber($0 * GB)) }; return s
}

func smaller() {
  let g = StreamGroup(addon: Webshare.addon, streams: [ranked("a", .cz, "1080p", gb: 12), ranked("b", .cz, "1080p", gb: 11), ranked("c", .cz, "1080p", gb: 8.5), ranked("d", .cz, "1080p", gb: 5), ranked("e", .cz, "720p", gb: 2), ranked("f", .en, "1080p", gb: 6.5), ranked("x", .cz, "1080p", gb: nil), ranked("y", .cz, "720p", gb: nil)])
  let pool = RankedStreams.build(from: [g], for: nil).pool, name = { (s: RankedStream?) in s?.stream.behaviorHints?.filename ?? s?.stream.url }
  check("zaklad: \(pool.count)", pool.count == 8)
  let a = pool.first { name($0) == "a.mkv" }!
  check("citelne mensi v rovnakom jazyku: \(name(SmallerFile.pick(from: pool, lang: .cz, size: a.size, quality: a.quality)) ?? "-")", name(SmallerFile.pick(from: pool, lang: .cz, size: a.size, quality: a.quality)) == "d.mkv")
  check("uz skusany sa vynecha", name(SmallerFile.pick(from: pool, lang: .cz, size: a.size, quality: a.quality) { name($0) != "d.mkv" }) == "e.mkv")
  check("trochu mensi, ked iny nie je", name(SmallerFile.pick(from: pool.filter { ["a.mkv", "b.mkv", "c.mkv"].contains(name($0)) }, lang: .cz, size: a.size, quality: a.quality)) == "c.mkv")
  check("skoro rovnaky nepomoze", SmallerFile.pick(from: pool.filter { ["a.mkv", "b.mkv"].contains(name($0)) }, lang: .cz, size: a.size, quality: a.quality) == nil)
  check("iny jazyk nie", SmallerFile.pick(from: pool, lang: .sk, size: 12 * GB, quality: a.quality) == nil)
  check("bez velkosti rozhodne kvalita: \(name(SmallerFile.pick(from: pool, lang: .cz, size: nil, quality: a.quality)) ?? "-")", name(SmallerFile.pick(from: pool, lang: .cz, size: nil, quality: a.quality)) == "e.mkv")
  check("najmensi uz nema kam", SmallerFile.pick(from: pool, lang: .cz, size: 2 * GB, quality: pool.first { name($0) == "e.mkv" }!.quality) == nil)
}

func reports() {
  func addon(_ id: String, _ name: String) -> InstalledAddon { InstalledAddon(manifestURL: URL(string: "https://\(id).test/manifest.json")!, manifest: AddonManifest(id: id, name: name, resources: [ResourceDecl(name: "stream")], types: ["movie"])) }
  var copy = ranked("film", .cz, "1080p", gb: 8); copy.url = "https://x.test/jednorazova/1"
  let own = StreamGroup(addon: Webshare.addon, streams: [ranked("film", .cz, "1080p", gb: 8), ranked("iny", .cz, "1080p", gb: 4), ranked("anglicky", .en, "1080p", gb: 4)]), foreign = StreamGroup(addon: addon("web.share", "Webshare"), streams: [copy])
  let r = RankedStreams.build(from: [foreign, own], for: nil), first = r.items.first { $0.stream.behaviorHints?.filename == "film.mkv" }!
  let alone = RankedStreams.build(from: [foreign], for: nil).items[0]; check("rovnaky subor z addonu aj vstavany: \(alone.identity)", alone.identity == first.identity && alone.identity == RankedStreams.build(from: [own], for: nil).items.first { $0.stream.behaviorHints?.filename == "film.mkv" }!.identity)
  var list = SyncedList(); list.add(MetaItem(id: ReportedFiles.key(matrix.videoId, first.identity), type: FileReason.sound.rawValue, name: ""))
  let here = ReportedFiles(list, for: matrix.videoId), there = ReportedFiles(list, for: dune.videoId)
  check("dovod", here.reason(first.identity) == .sound && there.reason(first.identity) == nil)
  let after = r.applying(here); check("nahlaseny zmizol aj s kopiou: \(after.items.count)/\(after.reported.count)/\(after.copies.count)", after.items.count == r.items.count - 1 && after.reported.count == 1 && after.copies.isEmpty && !after.pool.contains { $0.identity == first.identity } && after.reason(after.reported[0]) == .sound)
  check("samo sa nepusti", after.pick(like: first.hint)?.identity != first.identity)
  check("pri inom filme ostava", r.applying(there).items.count == r.items.count)
  check("vratenie", after.applying(ReportedFiles()).items.map(\.id) == r.items.map(\.id))
  check("rovnake nahlasenia nic neprepocitaju", after.applying(here).items.map(\.id) == after.items.map(\.id))
  check("adresa ani nazov nie su v iCloude: \(ReportedFiles.key(matrix.videoId, first.identity))", !ReportedFiles.key(matrix.videoId, first.identity).contains("film") && ReportedFiles.key(matrix.videoId, first.identity).hasPrefix("tt0133093#"))
  let s1 = RankedStreams.build(from: [StreamGroup(addon: Sosac.addon, streams: [ranked("aaa1/CZ/HD", .cz, "HD", gb: nil), ranked("aaa1/EN/HD", .en, "HD", gb: nil)])], for: nil).items; check("sosac bez velkosti ma rozne znacky: \(s1.map(\.identity))", Set(s1.map(\.identity)).count == 2)
  var nameless = copy; nameless.behaviorHints = nil; nameless.title = nil
  let bare = RankedStreams.build(from: [StreamGroup(addon: addon("iny", "Iny"), streams: [copy, nameless])], for: nil), every = bare.items + bare.unsure + bare.others
  check("zdroj bez popisu: \(every.map(\.identity))", Set(every.map(\.identity)).count == every.count)
}

func plans() {
  let c = Calendar.current, now = c.date(from: DateComponents(year: 2027, month: 1, day: 10, hour: 21))!, paid = SourceCredit(unlimited: true, bytes: 0, days: 5), none = SourceCredit(unlimited: false, bytes: 0, days: nil)
  func inDays(_ d: Double) -> Date { now.addingTimeInterval(d * 86_400) }
  let five = PlanNotice(WS, paid, ends: inDays(5), now: now); check("o 5 dni: \(five?.title ?? "-")", five?.title == "VIP na Webshare končí o 5 dní" && five?.text == "Potom filmy odtiaľ nepôjdu. Predĺžite ho na webshare.cz.")
  check("zajtra a dnes", PlanNotice(SO, paid, ends: inDays(1), now: now)?.title == "Premium na Streamuj.tv končí zajtra" && PlanNotice(SO, paid, ends: inDays(0), now: now)?.title == "Premium na Streamuj.tv končí dnes")
  check("o 8 dni este nie, bez datumu nie", PlanNotice(WS, paid, ends: inDays(8), now: now) == nil && PlanNotice(WS, paid, ends: nil, now: now) == nil && PlanNotice(WS, nil, ends: inDays(2), now: now) == nil)
  let over = PlanNotice(WS, none, ends: inDays(-2), now: now); check("po konci: \(over?.title ?? "-") | \(over?.text ?? "-")", over?.title == "VIP na Webshare skončilo" && over!.text.hasPrefix("Filmy odtiaľ teraz nepôjdu."))
  check("skoncilo uz dnes", PlanNotice(WS, none, ends: inDays(0), now: now)?.days == -1)
  check("po tyzdni uz nie, predlzene nie, prazdny ucet pred koncom nie", PlanNotice(WS, none, ends: inDays(-9), now: now) == nil && PlanNotice(WS, paid, ends: inDays(-1), now: now) == nil && PlanNotice(WS, none, ends: inDays(4), now: now) == nil)
  check("rozumiem plati, kym sa nezmeni situacia", five!.mark == PlanNotice(WS, paid, ends: inDays(5), now: inDays(1))!.mark && five!.mark != PlanNotice(WS, paid, ends: inDays(5), now: inDays(4))!.mark && five!.mark != PlanNotice(WS, none, ends: inDays(5), now: inDays(6))!.mark)
  let d = PlanDates.next(after: nil, days: 5, now: now)!; check("datum z poctu dni", d.ends == inDays(5) && PlanDates.next(after: d, days: nil, now: inDays(6)) == PlanDates(ends: inDays(5), checked: inDays(6)) && PlanDates.next(after: d, days: 0, now: now)?.ends == d.ends && PlanDates.next(after: nil, days: nil, now: now) == nil && PlanDates.next(after: d, days: 30, now: inDays(6))?.ends == inDays(36))
  check("kedy skonci: \(EndTime.text(remaining: 100 * 60, now: now) ?? "-")", EndTime.text(remaining: 100 * 60, now: now) == "Skončí o 22:40" && EndTime.text(remaining: 185 * 60, now: now) == "Skončí o 0:05")
  check("bez dlzky nic", EndTime.text(remaining: 0, now: now) == nil && EndTime.text(remaining: -5, now: now) == nil && EndTime.text(remaining: .nan, now: now) == nil && EndTime.text(remaining: .infinity, now: now) == nil)
}

@MainActor func errorReports() {
  let secret = "a1b2c3d4".appending("a1b2c3d4").appending("a1b2c3d4").appending("a1b2c3d4")
  let dirty = ["https://x.test/a?pass=" + "tajne", "odkaz sosac://x/y", "password=tajne", "login=peter&password=tajne", "pass: nic", "peter@posta.sk", "hash \(secret)", "token=abc", "WST=abc", "http://u:p@h/cesta"]
  check("tajne veci zmiznu: \(dirty.map(PlayLog.clean))", dirty.allSatisfy { let t = PlayLog.clean($0); return !t.contains("tajne") && !t.contains("peter") && !t.contains(secret) && !t.contains("abc") && !t.contains("x.test") && !t.contains("cesta") })
  let fine = "Webshare · CZ · Full HD · 8,4 GB · Matrix.1999.1080p.BluRay.DTS-HD.CZ.mkv"; check("obycajny popis ostane", PlayLog.clean(fine) == fine && PlayLog.clean("Webshare: súbor tam už nie je") == "Webshare: súbor tam už nie je")
  TestDefaults.current = UserDefaults(suiteName: "t27-log")!; TestDefaults.current.removePersistentDomain(forName: "t27-log")
  let log = PlayLog(); log.add("bez filmu"); check("bez filmu sa nepise", log.films.isEmpty)
  for i in 1...8 { log.begin("Film \(i)"); log.add("start"); log.end() }; check("poslednych 6 filmov", log.films.map(\.title) == (3...8).map { "Film \($0)" })
  log.begin("Film 8"); check("ten isty film raz", log.films.count == 6)
  for i in 1...60 { log.add("riadok \(i)") }; let lines = log.films.last!.lines; check("zaciatok aj koniec: \(lines.count)", lines.count == 40 && lines[0].text == "start" && lines[11].text == "riadok 11" && lines.last!.text == "riadok 60")
  let again = PlayLog(); check("pad pocas filmu", again.films.last!.lines.last!.text.contains("zatvorilo") && again.films.count == 6); again.end(); check("po konci uz nie", PlayLog().films.last!.lines.count == again.films.last!.lines.count)
  let t = ErrorReport.text(["Kino 1", "Účty: login=peter"], again.films); check("text: \(t.prefix(60))", t.hasPrefix("Kino 1\nÚčty: …\n\n■ Film 8 · ") && t.contains("riadok 60") && t.range(of: "Film 8")!.lowerBound < t.range(of: "Film 3")!.lowerBound)
  check("prazdna sprava", ErrorReport.text(["x"], []).contains("Zatiaľ sa nič neprehrávalo."))
  let cloud = Cloud(), tv = NSUbiquitousKeyValueStore(), phone = NSUbiquitousKeyValueStore()
  NSUbiquitousKeyValueStore.default = tv; ErrorReport(device: "Apple TV", date: Date(timeIntervalSince1970: 5), text: t).share(); _ = tv.sync(cloud); _ = phone.sync(cloud); NSUbiquitousKeyValueStore.default = phone
  check("sprava z telky je na iPhone", ErrorReport.received(except: "iPhone").map(\.text) == [t] && ErrorReport.received(except: "Apple TV").isEmpty)
}

@MainActor func devices() async {
  let cloud = Cloud()
  @MainActor final class Device { let kvs = NSUbiquitousKeyValueStore(), d: UserDefaults; var store: AddonStore!
    init(_ n: String) { d = UserDefaults(suiteName: n)!; d.removePersistentDomain(forName: n); kvs.local["addonURLs.v1"] = [String](); use(); store = AddonStore() }
    func use() { NSUbiquitousKeyValueStore.default = kvs; TestDefaults.current = d }
    func on(_ f: (AddonStore) -> Void) { use(); f(store) }
    func sync(_ c: Cloud, loses: Bool = false) async { use(); if kvs.sync(c, loses: loses) { NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs); try? await Task.sleep(nanoseconds: 80_000_000) } } }
  let phone = Device("t27-phone"), tv = Device("t27-tv")
  // Nahlásenia z dvoch zariadení naraz
  phone.on { $0.report("jeden", for: matrix, .sound) }; tv.on { $0.report("dva", for: matrix, .otherTitle) }
  await phone.sync(cloud); await tv.sync(cloud, loses: true); await tv.sync(cloud); await phone.sync(cloud)
  for (n, d) in [("iphone", phone), ("telka", tv)] { let r = d.store.reported(for: matrix); check("\(n) ma obe nahlasenia", r.reason("jeden") == .sound && r.reason("dva") == .otherTitle) }
  phone.on { $0.report("jeden", for: matrix, nil) }; await phone.sync(cloud); await tv.sync(cloud); check("vratenie sa prenesie", tv.store.reported(for: matrix).reason("jeden") == nil && tv.store.reported(for: matrix).reason("dva") == .otherTitle)
  check("nahlasenie prezije restart", { tv.use(); return AddonStore().reported(for: matrix).reason("dva") == .otherTitle }())
  let quiet = (phone.kvs.writes, tv.kvs.writes); for _ in 0..<4 { await phone.sync(cloud); await tv.sync(cloud) }; check("zariadenia sa nepreposielaju dokola", quiet == (phone.kvs.writes, tv.kvs.writes))
  // Poradie zoznamov
  let ids = phone.store.homeCatalogs.map(\.id); check("povodne poradie: \(ids.count)", ids.count == 4 && phone.store.layout.isOriginal)
  phone.on { s in var l = s.layout; l.setOrder(ids.reversed()); l.setHidden(ids[1], true); s.setLayout(l) }
  check("skryty nie je na Domove, v uprave ano: \(phone.store.homeCatalogs.count)", phone.store.homeCatalogs.map(\.id) == [ids[3], ids[2], ids[0]] && phone.store.allCatalogs.count == 4)
  await phone.sync(cloud); await tv.sync(cloud); check("telka ma rovnake poradie", tv.store.homeCatalogs.map(\.id) == [ids[3], ids[2], ids[0]])
  check("poradie prezije restart", { tv.use(); return AddonStore().homeCatalogs.map(\.id) == [ids[3], ids[2], ids[0]] }())
  tv.on { $0.setAccount(SourceAccount(login: "premium", password: key), for: SO) }; let more = tv.store.homeCatalogs.map(\.id); check("novy zdroj pribudne, poradie ostane: \(more.count)", more.count == 16 && more.filter(ids.contains) == [ids[3], ids[2], ids[0]])
  try? await Task.sleep(nanoseconds: 20_000_000)
  tv.on { s in var l = s.layout; for c in s.allCatalogs { l.setHidden(c.id, true) }; s.setLayout(l) }; check("vsetko skryte", tv.store.homeCatalogs.isEmpty && !tv.store.allCatalogs.isEmpty)
  await tv.sync(cloud); await phone.sync(cloud); check("novsia zmena vyhra", phone.store.homeCatalogs.isEmpty)
  try? await Task.sleep(nanoseconds: 20_000_000)
  phone.on { s in var l = s.layout; l.reset(); s.setLayout(l) }; await phone.sync(cloud); await tv.sync(cloud); check("povodne poradie sa vrati vsade", phone.store.homeCatalogs.map(\.id).filter(ids.contains) == ids && tv.store.layout.isOriginal && tv.store.homeCatalogs.count == 17)
  // Prenos na projektor
  let o = try! JSONSerialization.jsonObject(with: ProjectorLink.payload(addons: [], tmdb: "", watchlist: [], progress: [], watched: [], layout: HomeLayout(), reports: tv.store.reports.items)) as! [String: Any]
  check("prenos nahlaseni: \(o["reports"] ?? "-")", o["lists"] == nil && (o["reports"] as? [[String]]) == [[ReportedFiles.key(matrix.videoId, "dva"), "title"]])
  var hide = HomeLayout(); hide.setHidden("a/movie/x", true); let o2 = try! JSONSerialization.jsonObject(with: ProjectorLink.payload(addons: [], tmdb: "", watchlist: [], progress: [], watched: [], layout: hide)) as! [String: Any]
  check("prenos poradia", (o2["lists"] as? [String: [String]]) == ["order": [], "hidden": ["a/movie/x"]] && o2["reports"] == nil)
  // Predplatné
  tv.use(); await tv.store.refreshPlans(); check("bez prvej kontroly sa nepyta", SO.savedPlan == nil)
  _ = await tv.store.check(SO); let p = SO.savedPlan; check("platnost po prihlaseni", p != nil && abs(p!.ends.timeIntervalSinceNow - 100 * 86_400) < 90 && tv.store.planNotices.isEmpty)
  TestDefaults.current.set(try! JSONEncoder().encode(PlanDates(ends: Date().addingTimeInterval(3 * 86_400), checked: Date())), forKey: "sosac.plan.v1")
  await tv.store.refreshPlans(); check("dnes uz kontrolovane: \(tv.store.planNotices.map(\.title))", tv.store.planNotices.map(\.title) == ["Premium na Streamuj.tv končí o 3 dni"])
  let n = tv.store.planNotices[0]; tv.store.markRead(n); check("rozumiem", tv.store.planNotices.isEmpty && { tv.use(); return AddonStore().planNotices.isEmpty }())
  TestDefaults.current.set(try! JSONEncoder().encode(PlanDates(ends: Date().addingTimeInterval(3 * 86_400), checked: Date().addingTimeInterval(-90_000))), forKey: "sosac.plan.v1")
  await tv.store.refreshPlans(); check("po dni sa opyta znova", abs(SO.savedPlan!.ends.timeIntervalSinceNow - 100 * 86_400) < 90)
  tv.on { $0.setAccount(nil, for: SO) }; check("po odhlaseni nic neostane", SO.savedPlan == nil && SO.savedCredit == nil)
}

@MainActor func wrongFilm() {
  let d = UserDefaults(suiteName: "t27-lib")!; d.removePersistentDomain(forName: "t27-lib"); TestDefaults.current = d; NSUbiquitousKeyValueStore.default = NSUbiquitousKeyValueStore()
  let lib = LibraryStore(); lib.record(target: matrix, position: 1200, duration: 8000); let old = lib.progress[matrix.videoId]
  lib.record(target: matrix, position: 4000, duration: 6000); lib.undo(matrix, to: old); check("iny film: vrati sa povodna pozicia", lib.resumePosition(for: matrix.videoId) == 1200 && lib.progress[matrix.videoId]?.duration == 8000)
  lib.record(target: dune, position: 900, duration: 6000); lib.undo(dune, to: nil); check("iny film bez historie: od zaciatku", lib.resumePosition(for: dune.videoId) == 0)
  lib.undo(film("tt5", "X"), to: nil); check("bez zaznamu nic nevznikne", lib.progress["tt5"] == nil)
}

TestDefaults.current = UserDefaults(suiteName: "t27")!; TestDefaults.current.removePersistentDomain(forName: "t27")
let key = try! JSONDecoder().decode([String].self, from: await URLSession.shared.data(from: URL(string: root + "/key")!).0)[0]
stutters(); smaller(); reports(); plans(); errorReports(); await devices(); wrongFilm()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)"); exit(bad == 0 ? 0 : 1)
