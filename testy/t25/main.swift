import Foundation
import FoundationNetworking
// Webshare: odtlačok hesla, prihlásenie a VIP, hľadanie, údaje o súboroch, odkaz na video, zdvojené súbory z addonu, účet cez iCloud, skúšky, prenos na televízor.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
let WS = BuiltInSource.webshare, FS = BuiltInSource.fastShare
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
func http(_ p: String) async -> Data { try! await URLSession.shared.data(from: URL(string: root + p)!).0 }
func log() async -> [String] { try! JSONDecoder().decode([String].self, from: await http("/log")) }
func tell(_ q: String) async { _ = await http("/set?" + q); _ = await log() }
func text(_ p: String) async -> String { try! JSONDecoder().decode([String].self, from: Data("[".utf8) + (await http(p)) + Data("]".utf8))[0] }
func film(_ id: String, _ name: String, _ year: Int? = nil) -> PlaybackTarget { PlaybackTarget(metaId: id, type: "movie", name: name, poster: nil, videoId: id, season: nil, episode: nil, year: year) }
let matrix = film("tt0133093", "The Matrix", 1999), friends = PlaybackTarget(metaId: "tt0108778", type: "series", name: "Friends", poster: nil, videoId: "tt0108778:2:5", season: 2, episode: 5, year: nil)
let secret = "Tajné & heslo?=+#% 123"
nonisolated(unsafe) var key = ""
func account(_ n: String = "vip", _ k: String? = nil) -> SourceAccount { SourceAccount(login: n, password: k ?? key) }
func use(_ a: SourceAccount?) { WS.save(a) }
func names(_ r: SourceBridge.Result) -> [String] { r.streams.compactMap { $0.behaviorHints?.filename } }
func why(_ f: () async throws -> Void) async -> SourceProblem? { do { try await f(); return nil } catch { return error as? SourceProblem ?? .unavailable("INA CHYBA \(error)") } }
func session() -> SourceSession { SourceSession.of(WS) }
func item(_ id: String) -> StreamItem { StoredFile(id: id, name: "x.mkv", address: "webshare:\(id)", size: 1e9).stream }

func crypt() async {
  for (p, s) in [("a", "x"), ("password", "abcdefgh"), ("presne16znakov!!", "12345678"), ("sedemnast znakov!", "./aZ09"), ("velmi dlhe heslo, dlhsie nez dva bloky odtlacku", "aB3xY9zQ"), ("Žluťoučký kôň €", "soľ"), ("dvakrat sestnast znakov, teda 32", "q")] {
    let q = [p, s].map { $0.addingPercentEncoding(withAllowedCharacters: .alphanumerics)! }
    if s == "soľ" { continue }
    let want = await text("/crypt?pw=\(q[0])&salt=\(q[1])"), got = Webshare.md5Crypt(Array(p.utf8), salt: s); check("odtlacok \(p.count) znakov ako openssl", got == want)
    check("sol aj s predponou", Webshare.md5Crypt(Array(p.utf8), salt: "$1$\(s)$zvysok") == want)
  }
  check("sol najviac osem znakov", Webshare.md5Crypt(Array("a".utf8), salt: "123456789") == Webshare.md5Crypt(Array("a".utf8), salt: "12345678"))
  key = await text("/key")
  do { let a = try await Webshare.account(name: "vip", password: secret); check("ulozi sa odtlacok, nie heslo", a.password == key && a.login == "vip"); let saved = String(decoding: try JSONEncoder().encode(a), as: UTF8.self); check("heslo v ulozenom ucte nie je", !saved.contains("heslo")) } catch { check("ucet: \(error)", false) }
  check("neznamy pouzivatel", await why { _ = try await Webshare.account(name: "nikto", password: "x") } == .badLogin)
  await tell("salt=500"); check("vypadok nie je zle heslo", await why { _ = try await Webshare.account(name: "vip", password: "x") } == .unavailable("server vrátil chybu 500"))
  await tell("salt=html"); check("udrzba", await why { _ = try await Webshare.account(name: "vip", password: "x") } == .unavailable("odpovedi appka nerozumie")); await tell("x=1")
}

func signingIn() async {
  use(nil); check("bez uctu", await why { _ = try await session().login() } == .signedOut)
  await tell("n=0"); use(account("konci")); _ = try? await session().login(); await tell("n=0"); use(account())
  await withTaskGroup(of: String?.self) { g in for _ in 0..<12 { g.addTask { try? await session().login().session } }; for await s in g where s != "vip-1" { check("relacia \(s ?? "-")", false) } }
  var l = await log(); check("dvanast naraz, jedno prihlasenie: \(l)", l == ["login vip", "user_data vip-1"] && WS.savedCredit == SourceCredit(unlimited: true, bytes: 0, days: 120))
  _ = try? await session().login(); l = await log(); check("pamata si ho", l.isEmpty && Webshare.validity > 5 * 60 && FastShare.validity == 5 * 60)
  check("napis", WS.savedCredit!.label("VIP") == "VIP ešte 120 dní" && SourceCredit(unlimited: true, bytes: 0, days: 1).label("VIP") == "VIP ešte 1 deň" && SourceCredit(unlimited: true, bytes: 0, days: 0).label("VIP") == "VIP" && SourceCredit(unlimited: true, bytes: 0).label("VIP") == "Neobmedzené sťahovanie")
  use(account("konci")); let c = try? await session().login().credit; check("posledny den VIP este plati", c?.isEmpty == false)
  use(account("bez")); var r = await WS.streams(for: matrix); check("bez VIP: \(r.note ?? "-")", r.streams.isEmpty && r.note!.contains("nemá VIP") && !r.failed && WS.savedCredit?.isEmpty == true)
  check("bez VIP sa neprehra", await why { _ = try await WS.ticket(for: item("id00000x")) } == .noVIP); var s = await WS.status(); check("stav: \(s.text)", s.level == .warning && s.text.contains("VIP"))
  use(account("vip", String(repeating: "0", count: 40))); _ = await log(); r = await WS.streams(for: matrix); _ = await WS.streams(for: friends); l = await log().filter { $0.hasPrefix("login") }
  check("zmenene heslo: \(r.note ?? "-"), neskusa sa dookola \(l)", r.note == "nesprávne meno alebo heslo" && l.count == 1 && WS.savedCredit?.isEmpty == true)
  s = await WS.status(); check("stav: \(s.text)", s.level == .problem)
  for (q, want) in [("login=LOGIN_FATAL_3", "účet je zablokovaný"), ("login=LOGIN_FATAL_2", "odmietol prihlásenie"), ("user_data=GET_USER_DATA_1", "odmietol prihlásenie"), ("login=500", "server vrátil chybu 500"), ("busy=login", "má priveľa otázok, skúste to o chvíľu")] {
    await tell(q); use(nil); use(account()); let p = await why { _ = try await session().login(fresh: true) }; check("\(q): \(p?.note ?? "-")", p == .unavailable(want) && WS.savedCredit?.isEmpty != true) }
  await tell("busy=login&times=1"); check("jedno pretazenie pocka", await why { _ = try await session().login(fresh: true) } == nil); l = await log(); check("skusi druhykrat: \(l)", l.filter { $0 == "login vip" }.count == 2)
  await tell("login=500"); use(nil); use(account()); r = await WS.streams(for: matrix); check("prihlasenie neodpoveda, zdroje ostanu: \(r.streams.count)", r.streams.count >= 6 && !r.failed); await tell("x=1")
}

func finding() async {
  await tell("n=0"); use(nil); use(account()); _ = try? await session().login(); _ = await log()
  var r = await WS.streams(for: matrix), l = await log()
  let found = Set(names(r)), by = { (n: String) in r.streams.first { $0.fileName == n } }
  check("otazky \(l.filter { $0.hasPrefix("search") })", Set(l.filter { $0.hasPrefix("search") }) == ["search Matrix 1999", "search Matrix"])
  check("bez hesla, zvuku, prazdnych, druheho dielu a kratkeho filmu: \(found)", found.isDisjoint(with: ["Matrix 1999 na heslo CZ.mkv", "Matrix 1999 CZ zvuk.mka", "Matrix 1999 CZ prazdny.mkv", "Matrix Reloaded 2003 CZ 1080p.mkv", "Matrix.mkv"]) && found.contains("Matrix 1999 & bonus CZ 1080p.mkv") && r.note == nil && !r.failed)
  check("jazyk zo samotneho videa", by("Matrix 1999.mkv")?.lang == .cz && by("Matrix.1999.BluRay.mkv")?.lang == .sk && by("The.Matrix.1999.mkv")?.lang == .en && by("Matrix 1999 rip.avi")?.lang == .other && by("Matrix 1999 HQ.mkv")?.lang == nil && by("Matrix 1999 HQ.mkv")?.duration == 8160)
  check("rozlisenie a dlzka", by("Matrix 1999.mkv")?.quality == VideoQuality.fullHD && by("The.Matrix.1999.mkv")?.quality == VideoQuality.hd && by("Matrix 1999.mkv")?.duration == 8160)
  let info = l.filter { $0.hasPrefix("file_info") }; check("na jasne subory sa nepyta: \(info.count)", !info.contains("file_info id00000x") && !info.contains("file_info id00011x") && info.contains("file_info id00001x") && Set(info).count == info.count)
  check("adresa nie je odkaz na video ani relacia", r.streams.allSatisfy { $0.url!.hasPrefix("webshare:id") } && !l.contains { $0.hasPrefix("file_link") })
  let g = [StreamGroup(addon: Webshare.addon, streams: r.streams)], m = await LocalTitles.shared.matcher(for: matrix, credential: "k"), b = RankedStreams.build(from: g, for: m)
  check("poradie: \(b.items.map { $0.lang.badge + " " + $0.stream.fileName! })", b.items.map(\.lang) == b.items.map(\.lang).sorted() && b.items.first?.lang == .sk && b.items.filter { $0.lang == .cz }.count == 3 && b.hiddenOtherLanguage == 1 && b.hiddenTooBig == 1)
  _ = await WS.streams(for: matrix); l = await log().filter { $0.hasPrefix("file_info") }; check("druhykrat uz len to, co sa nedozvedel: \(l)", l.isEmpty)
  r = await WS.streams(for: friends); l = await log(); check("cast serialu: \(names(r)) \(l.filter { $0.hasPrefix("search") })", Set(names(r)) == ["Přátelé S02E05 FHD 1080p CZ.mkv", "Friends.S02E05.mkv"] && r.streams.first { $0.fileName == "Friends.S02E05.mkv" }?.lang == .sk && Set(l.filter { $0.hasPrefix("search") }) == ["search Pratele S02E05", "search Priatelia S02E05", "search Friends S02E05"])
  // tretí diel sa volá ako prvý
  let ocean = film("tt0240772", "Ocean's Eleven", 2001); r = await WS.streams(for: ocean); let om = await LocalTitles.shared.matcher(for: ocean, credential: "k"), ob = RankedStreams.build(from: [StreamGroup(addon: Webshare.addon, streams: r.streams)], for: om)
  check("Dannyho partaci bez tretieho dielu: \(ob.items.map { $0.stream.fileName! })", Set(ob.items.map { $0.stream.fileName! }) == ["Oceans Eleven (2001).mkv", "Ocean's Eleven 2001 CZ 1080p.mkv"])
  _ = await log(); r = await WS.streams(for: film("tt0099785", "Home Alone", 1990)); l = await log().filter { $0.hasPrefix("file_info") }; check("najviac 24 otazok na udaje: \(l.count) z \(r.streams.count)", l.count <= 24 && l.count >= 8 && !r.streams.isEmpty)
  // pomale udaje hladanie nezdrzia
  await tell("wait=30"); let t0 = Date(); r = await WS.streams(for: film("tt0099785", "Home Alone", 1990)); let t = Date().timeIntervalSince(t0); check(String(format: "pomale udaje: %.1f s, suborov \(r.streams.count)", t), t < 6 && !r.streams.isEmpty)
  await tell("search=500"); r = await WS.streams(for: matrix); check("hladanie nejde: \(r.note ?? "-")", r.streams.isEmpty && r.failed && r.note!.contains("neodpovedal"))
  await tell("busy=search"); check("pretazene hladanie", await why { _ = try await Webshare.search("Matrix") } == .unavailable("má priveľa otázok, skúste to o chvíľu"))
  await tell("search=SEARCH_FATAL_1"); check("odmietnute hladanie", await why { _ = try await Webshare.search("Matrix") } == .unavailable("odmietol hľadanie")); await tell("x=1")
  let broken = WebshareAnswer(text: "<response><status>OK</status><file><ident>../x</ident><name>a.mkv</name><size>5</size></file><file><ident>ok1</ident><name>b.mkv</name><size>5</size><password>0</password></file><file><ident>ok2</ident><name>c.mkv</name>"); check("citanie znaciek", broken.parts("file").count == 3 && broken.value("status") == "OK" && broken.value("nic") == nil && broken.parts("file")[2].value("size") == nil)
  check("jazyky stop", StreamLang(tracks: []) == nil && StreamLang(tracks: ["cze"]) == .cz && StreamLang(tracks: ["ENG", "CES"]) == .cz && StreamLang(tracks: ["CZE", "SLK"]) == .sk && StreamLang(tracks: ["ENG", "FRE"]) == .en && StreamLang(tracks: ["FRE", "UND"]) == nil && StreamLang(tracks: ["SLV"]) == .other)
}

func playing() async {
  await tell("n=0"); use(nil); use(account()); _ = try? await session().login(fresh: true); let id = "id00001x"
  var t = try? await WS.ticket(for: item(id)), l = await log()
  check("odkaz: \(l)", t?.url.path == "/vip/\(id)" && t?.url.query == "a=1&b=2" && t?.headers.isEmpty == true && t?.isSlow == false && t?.isOld == false && l == ["login vip", "user_data vip-1", "file_link \(id) vip-1"] || l == ["user_data vip-1", "login vip", "file_link \(id) vip-1"])
  _ = try? await WS.ticket(for: item(id)); l = await log(); check("dalsi odkaz bez prihlasenia: \(l)", l == ["file_link \(id) vip-1"])
  // relácia prestala platiť: server dá pomalý odkaz
  try? await Task.sleep(nanoseconds: 5_100_000_000); await tell("from=2&n=1"); t = try? await WS.ticket(for: item(id)); l = await log(); check("neplatna relacia sa spozna a obnovi: \(l)", t?.isSlow == false && l == ["file_link \(id) vip-1", "login vip", "user_data vip-2", "file_link \(id) vip-2"])
  await tell("slow=always"); t = try? await WS.ticket(for: item(id)); l = await log(); check("cerstve prihlasenie sa neopakuje: \(l)", t?.isSlow == true && l.count == 1)
  for (c, want) in [("1", SourceProblem.file("súbor už na serveri nie je")), ("3", .file("súbor je na heslo")), ("4", .file("súbor je teraz nedostupný")), ("5", .unavailable("prehráva sa už na priveľa zariadeniach")), ("6", .file("súbor nie je verejný")), ("9", .unavailable("odkaz na video neposlal"))] {
    await tell("file_link=FILE_LINK_FATAL_\(c)"); let p = await why { _ = try await WS.ticket(for: item(id)) }; check("odkaz \(c): \(p?.sentence ?? "-")", p == want) }
  await tell("x=1"); check("cudzia adresa", await why { _ = try await Webshare.ticket(for: "https://example.com/a", login: SourceLogin(session: "s", credit: SourceCredit(unlimited: true, bytes: 0))) } == .file("chybná adresa súboru"))
  check("komu zdroj patri", BuiltInSource.owner(of: "kino.webshare#3") == WS && BuiltInSource.owner(of: "kino.fastshare#3") == FS && BuiltInSource.owner(of: "webshare#3") == nil && BuiltInSource.of(Webshare.addon) == WS)
  // skúšky v Nastaveniach
  var r = await WS.tryPlayback(); l = await log(); check("skuska: \(r.text)", r.level == .ok && r.text.contains("pretáčať") && l.filter { $0.hasPrefix("video") }.count == 2 && l.filter { $0.hasPrefix("video") }.allSatisfy { $0.hasSuffix(" -") })
  await tell("slow=always"); r = await WS.tryPlayback(); check("skuska, pomaly odkaz: \(r.text)", r.level == .warning && r.text.contains("VIP")); await tell("file=403"); r = await WS.tryPlayback(); check("skuska 403: \(r.text)", r.level == .problem && r.text.contains("webshare.cz"))
  await tell("file_link=FILE_LINK_FATAL_5"); r = await WS.tryPlayback(); check("skuska, vela zariadeni: \(r.text)", r.level == .problem && r.text.contains("zariadeniach")); await tell("x=1"); r = await WS.status(); check("stav: \(r.text)", r == AddonStatus(level: .ok, text: "VIP ešte 120 dní"))
  let d = try? await WS.download(of: item(id)); check("na skusku rychlosti ide skutocny odkaz", d?.request.url?.path == "/vip/\(id)"); use(account("bez")); check("bez VIP sa nemeria", await why { _ = try await WS.download(of: item(id)) } == .noVIP); use(account())
}

func addon(_ id: String, _ name: String) -> InstalledAddon { InstalledAddon(manifestURL: URL(string: "https://\(id).test/manifest.json")!, manifest: AddonManifest(id: id, name: name, resources: [ResourceDecl(name: "stream")], types: ["movie", "series"])) }
func copies() {
  func foreign(_ f: String, _ gb: String, _ url: String = "https://x.test/v") -> StreamItem { var s = StreamItem(); s.name = "Webshare ✅ · 1080p"; s.description = "\(f)\n🌐 CZ\n💾 \(gb) GB"; s.url = url; s.behaviorHints = .init(filename: f); return s }
  func own(_ f: String, _ gb: Double, _ l: StreamLang? = nil) -> StreamItem { var s = StoredFile(id: f, name: f, address: "webshare:\(f.count)", size: gb * 1e9).stream; s.lang = l; return s }
  let a = addon("ws", "Webshare.cz"), s = addon("sos", "Iny addon"), m = TitleMatcher(wanted: KnownTitle(names: ["Matrix", "The Matrix"], years: [1999]))
  let A = StreamGroup(addon: a, streams: [foreign("Matrix 1999 1080p CZ.mkv", "4.20"), foreign("Matrix 1999 1080p CZ druhy.mkv", "5.00"), foreign("Matrix 1999.mkv", "9.00")]), B = StreamGroup(addon: s, streams: [foreign("Matrix 1999 1080p CZ.mkv", "4.20")])
  let C = StreamGroup(addon: Webshare.addon, streams: [own("Matrix 1999 1080p CZ novy.mkv", 6), own("matrix 1999 1080p cz.mkv", 4.4), own("Matrix 1999.mkv", 2.7, .cz)])
  let r = RankedStreams.build(from: [A, B, C], for: m)
  check("ten isty subor je v zozname raz: \(r.items.map { $0.addonName + " " + $0.stream.fileName! })", r.copies.map(\.addonName) == ["Webshare.cz"] && r.items.filter { $0.stream.fileName!.lowercased() == "matrix 1999 1080p cz.mkv" }.map(\.addonName) == ["Webshare", "Iny addon"])
  check("miesto po addone a prvy v poradi", r.items.first?.addonName == "Webshare" && r.items.first?.size == 4.4e9)
  check("rovnaky nazov, ina velkost je iny subor", r.items.contains { $0.addonName == "Webshare.cz" && $0.stream.fileName == "Matrix 1999.mkv" } && r.items.contains { $0.addonName == "Webshare" && $0.stream.fileName == "Matrix 1999.mkv" && $0.lang == .cz })
  var f = SourceFailover(); for x in r.pool where BuiltInSource.owner(of: x.id) != nil { f.skip(id: x.id) }; for x in r.items where x.addonName != "Webshare.cz" { f.skip(id: x.id) }
  check("kopia z addonu ostane ako nahrada", r.pool.contains { $0.addonName == "Webshare.cz" && $0.size.map { abs($0 - 4.2e9) < 4e8 } == true } && f.next(in: r.pool, after: .cz)?.addonName == "Webshare.cz")
  let before = SourceHint(addon: "Webshare.cz", lang: 1, quality: 3, label: "matrix 1999 1080p cz.mkv"); check("rozpozerany film z addonu pokracuje tym istym suborom", r.pick(like: before)?.addonName == "Webshare" && r.pick(like: before)?.size == 4.4e9 && r.hasCloseMatch(to: before))
  let alone = RankedStreams.build(from: [A, B], for: m); check("bez vstavaneho sa nic neskryva", alone.copies.isEmpty && alone.items.count == 4)
  let big = RankedStreams.build(from: [StreamGroup(addon: a, streams: [foreign("Matrix 1999 2160p CZ.mkv", "30")]), StreamGroup(addon: Webshare.addon, streams: [own("Matrix 1999 2160p CZ.mkv", 30)])], for: m); check("skryte sa neratia dvakrat", big.hiddenTooBig == 1)
}

@MainActor func devices() async {
  let cloud = Cloud()
  @MainActor final class Device { let kvs = NSUbiquitousKeyValueStore(), d: UserDefaults; var store: AddonStore!
    init(_ n: String) { d = UserDefaults(suiteName: n)!; d.removePersistentDomain(forName: n); kvs.local["addonURLs.v1"] = [String](); NSUbiquitousKeyValueStore.default = kvs; TestDefaults.current = d; store = AddonStore() }
    func on(_ f: (AddonStore) -> Void) { TestDefaults.current = d; f(store) }
    func sync(_ c: Cloud) async { TestDefaults.current = d; if kvs.sync(c) { NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs); try? await Task.sleep(nanoseconds: 100_000_000) } } }
  let phone = Device("t25-phone"), tv = Device("t25-tv"), a = account(), f = SourceAccount(login: "f", password: "g")
  phone.on { $0.setAccount(a, for: WS); $0.setAccount(f, for: FS) }; check("oba ucty, Webshare prvy", phone.store.sources.map(\.id) == ["kino.webshare", "kino.fastshare"])
  await phone.sync(cloud); await tv.sync(cloud); check("telka prevzala oba", tv.store.accounts == [WS: a, FS: f] && WS.savedAccount == a && FS.savedAccount == f)
  check("v iCloude nie je heslo", !cloud.data.values.contains { ($0.value as? Data).map { String(decoding: $0, as: UTF8.self).contains("heslo") } ?? false })
  tv.on { $0.setAccount(nil, for: WS) }; await tv.sync(cloud); await phone.sync(cloud); check("odhlasenie jedneho druhy necha", phone.store.accounts == [FS: f] && phone.store.sources.map(\.id) == ["kino.fastshare"])
  phone.on { $0.setAccount(nil, for: FS); $0.setAccount(a, for: WS) }; TestDefaults.current.set("k", forKey: "tmdbCredential.v1")
  let s = SourceSearches.shared.search(for: matrix, addons: phone.store); for await _ in s.changes() {}
  check("spolocne hladanie: \(s.streams.items.count)", s.streams.items.count >= 5 && s.isComplete && s.notes.isEmpty && s.streams.items.first?.lang == .sk); check("nehlada sa dvakrat", SourceSearches.shared.search(for: matrix, addons: phone.store) === s)
  let data = ProjectorLink.payload(addons: [], tmdb: "", webshare: a, watchlist: [], progress: [], watched: []), o = try! JSONSerialization.jsonObject(with: data) as! [String: Any]; check("prenos na televizor", o["webshare"] as? [String: String] == ["login": "vip", "key": key])
  let none = try! JSONSerialization.jsonObject(with: ProjectorLink.payload(addons: [], tmdb: "", watchlist: [], progress: [], watched: [])) as! [String: Any]; check("bez uctu sa nic neposle", none["webshare"] == nil)
}

TestDefaults.current = UserDefaults(suiteName: "t25")!; TestDefaults.current.removePersistentDomain(forName: "t25"); TestDefaults.current.set("k", forKey: "tmdbCredential.v1")
await crypt(); await finding(); await signingIn(); await playing(); copies(); await devices()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)"); exit(bad == 0 ? 0 : 1)
