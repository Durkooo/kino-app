import Foundation
import FoundationNetworking
// FastShare: otázky, čítanie odpovedí, výber súborov, prihlásenie a kredit, účet cez iCloud, spoločné hľadanie, skúška prehrávania.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
let FS = BuiltInSource.fastShare
func item(size: Double) -> StreamItem { StoredFile(id: "1", name: "x.mkv", address: "https://data3.fastshare.cloud/download.php?id=3600001&s=x", size: size).stream }
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
func http(_ p: String) async -> Data { try! await URLSession.shared.data(from: URL(string: root + p)!).0 }
func log() async -> [String] { try! JSONDecoder().decode([String].self, from: await http("/log")) }
func tell(_ q: String) async { _ = await http("/set?" + q); _ = await log() }
func film(_ id: String, _ name: String, _ year: Int? = nil) -> PlaybackTarget { PlaybackTarget(metaId: id, type: "movie", name: name, poster: nil, videoId: id, season: nil, episode: nil, year: year) }
func part(_ id: String, _ name: String, _ s: Int, _ e: Int) -> PlaybackTarget { PlaybackTarget(metaId: id, type: "series", name: name, poster: nil, videoId: "\(id):\(s):\(e)", season: s, episode: e, year: nil) }
let matrix = film("tt0133093", "The Matrix", 1999), friends = part("tt0108778", "Friends", 2, 5)
let secret = "tajné & heslo?=+#%"
func account(_ n: String, _ p: String = secret) -> SourceAccount { SourceAccount(login: n, password: p) }
func use(_ a: SourceAccount?) { FS.save(a) }
func names(_ r: SourceBridge.Result) -> [String] { r.streams.compactMap { $0.behaviorHints?.filename } }

func texts() {
  let m = matrix, s = friends
  check("kratky nazov aj s rokom, bez clena", FileSearch.queries(["Matrix", "The Matrix"], year: 1999, m) == ["Matrix 1999", "Matrix"])
  check("dlhy nazov staci bez roka, slovensky podobny sa neopakuje", FileSearch.queries(["Pán prstenů: Dvě věže", "Pán prsteňov: Dve veže", "The Lord of the Rings: The Two Towers"], year: 2002, m) == ["Pan prstenu Dve veze", "Lord of the Rings The Two Towers"])
  check("diakritika, apostrof a cudzie pismena", FileSearch.plain("Ocean’s Eleven") == [["Oceans", "Eleven"]] && FileSearch.plain("Smrtonosná pasca: Žižkov – Łódź") == [["Smrtonosna", "pasca", "Zizkov", "Lodz"]])
  check("skratka", FileSearch.plain("M*A*S*H") == [["MASH"], ["M", "A", "S", "H"]] && FileSearch.plain("F1") == [["F1"]] && FileSearch.plain("A") == [["A"]] && FileSearch.plain("Простоквашино").joined().joined() != "")
  check("cast serialu", FileSearch.queries(["Přátelé", "Priatelia", "Friends"], year: 1994, s) == ["Pratele S02E05", "Priatelia S02E05", "Friends S02E05"])
  check("bez roka", FileSearch.queries(["To"], year: nil, m) == ["To"] && FileSearch.queries([], year: 2000, m).isEmpty)
  func q(_ s: String) -> Int? { FastShareFile.quality(s) }
  check("rozlisenie", q("1080p") == VideoQuality.fullHD && q("1920x800") == VideoQuality.fullHD && q("720p") == VideoQuality.hd && q("3840x1600")! > VideoQuality.fullHD && q("480p") == VideoQuality.sd)
  check("nezmyselne rozlisenie", q("N/AxN/A") == nil && q("coded_600xcoded_900") == nil && q("7671 px") == nil && q("") == nil)
  check("entity", FastShareFile.unescape("Ocean&#39;s &amp; Co &amp;lt;") == "Ocean's & Co &lt;")
  let u = URL(string: "https://data7.fastshare.cloud/download.php?id=1")!
  check("cookie pre VLC", FastShare.jar("FASTSHARE=abc", for: u) == ["FASTSHARE=abc; domain=fastshare.cloud; path=/; secure"])
  check("viac cookies, cudzi server", FastShare.jar("a=1; b=2;x", for: URL(string: "http://video.example.com/1")!) == ["a=1; path=/", "b=2; path=/"])
  check("domena", FastShare.site(of: "S1.FastShare.cloud") == "fastshare.cloud" && FastShare.site(of: "fastshare.cz") == "fastshare.cz" && FastShare.site(of: "zlyfastshare.cz") == nil && FastShare.site(of: "fastshare.cz.example.com") == nil && FastShare.site(of: nil) == nil)
  let c = SourceCredit(unlimited: false, bytes: 4e9), n = SourceCredit(unlimited: true, bytes: 0)
  check("kredit", c.covers(3.9e9) && !c.covers(4e9) && !c.isEmpty && n.covers(9e12) && !n.isEmpty && SourceCredit(unlimited: false, bytes: 5e7).isEmpty && c.label("VIP") == "Kredit 4,0 GB" && n.label("VIP") == "Neobmedzené sťahovanie")
  check("vety", SourceProblem.badLogin.sentence == "Nesprávne meno alebo heslo." && SourceProblem.signedOut.isAccount && !SourceProblem.noCredit.isAccount && !SourceProblem.unavailable("x").isAccount)
}

func decoding() async throws {
  let one = #"{"search":{"total":"1","file":{"id":"1","filename":"A.mkv","download_url":"https://data3.fastshare.cloud/d?id=1","data":{"unit":"B","value":"0"},"duration":{"unit":"s","value":"3600"}}}}"#
  let f = try JSONDecoder().decode(FastShareAnswer.self, from: Data(one.utf8)).files
  check("jediny vysledok bez zoznamu, nulova velkost a okruhla hodina su nezname", f.count == 1 && f[0].size == nil && f[0].duration == nil && f[0].quality == nil)
  let hostile = #"{"search":{"file":[{"id":"1","filename":"A","download_url":"http://data3.fastshare.cloud/d"},{"id":"2","filename":"B","download_url":"https://example.com/d"},{"id":3,"filename":"C","download_url":"https://s1.fastshare.cloud/d"},{"id":"4","filename":"D","download_url":"https://s1.fastshare.cloud/d"}]}}"#
  check("len https a len servery FastShare", try JSONDecoder().decode(FastShareAnswer.self, from: Data(hostile.utf8)).files.map(\.id) == ["4"])
  check("prazdna odpoved", try JSONDecoder().decode(FastShareAnswer.self, from: Data(#"{"search":{"total":0,"file":[]}}"#.utf8)).files.isEmpty)
  let r = try await FastShare.search("Matrix 1999")
  check("poskodeny znak odpoved nepokazi: \(r.count)", r.count == 8 && r.contains { $0.name.hasPrefix("Matrix '99 & bo") })
  check("udaje suboru", r[0].size.map { Int($0 / 1e6) } == 4200 && r[0].duration == 8160 && r[0].stream.fileName == r[0].name && r[0].stream.quality == VideoQuality.fullHD && r[0].stream.isPlayable)
  let copy = try JSONDecoder().decode(StreamItem.self, from: JSONEncoder().encode(r[0].stream))
  check("vlastne udaje sa do JSON nedostanu", copy.quality == nil && copy.duration == nil && copy.lang == nil && copy.url == r[0].address)
  let a = Array(r.prefix(3)), b = [r[2], r[4], r[0]]
  check("spojenie odpovedi podla najlepsieho miesta: \(FileSearch.merge([a, b]).map(\.id))", FileSearch.merge([a, b]).map(\.id) == [r[0], r[2], r[1], r[4]].map(\.id))
}

func finding() async {
  use(account("neobmedzene")); _ = await log()
  var r = await FS.streams(for: matrix), l = await log()
  check("matrix: otazky \(l)", Set(l) == ["login neobmedzene", "Matrix 1999", "Matrix"] && l.count == 3)
  check("matrix: bez druheho dielu, poloviciek a dokumentu: \(names(r))", names(r).count == 6 && !names(r).contains { $0.contains("Reloaded") || $0.contains("cd1") || $0.contains("dokument") } && r.note == nil && !r.failed)
  r = await FS.streams(for: film("tt1396484", "It", 2017)); l = await log()
  check("to: otazky \(l)", Set(l) == ["It 2017", "It", "To 2017", "To"])
  check("to: len ten film: \(names(r))", Set(names(r)) == ["To (2017) CZ dabing.mkv", "It.2017.1080p.CZ.mkv", "To.mkv"])
  r = await FS.streams(for: film("tt16311594", "F1", 2025)); check("f1: bez pretekov: \(names(r))", Set(names(r)) == ["F1 (2025) CZ.mkv", "F1.mkv"])
  let duna = film("tt1160419", "Dune", 2021)
  r = await FS.streams(for: duna); check("duna: bez starsieho filmu, aj ked rok v nazve nema: \(names(r))", Set(names(r)) == ["Duna SK dabing.mkv", "Duna 2021 CZ.mkv", "Duna.mkv"])
  let m = await LocalTitles.shared.matcher(for: duna, credential: "k")
  check("presna dlzka rozhodne pri rovnakom nazve", m.judge("Duna SK dabing.mkv") == .unsure && m.judge("Duna SK dabing.mkv", duration: 155 * 60) == .right && m.judge("Duna.mkv", duration: 137 * 60) == .unsure)
  check("polovica filmu a dva spolu nie su ten film", m.judge("Duna 2021.mkv", duration: 77 * 60) == .other && m.judge("Duna 2021.mkv", duration: 300 * 60) == .other && m.judge("Duna 2021.mkv", duration: 200 * 60) == .right && m.judge("Duna 2021.mkv") == .right)
  r = await FS.streams(for: friends); l = await log()
  check("priatelia: bez LEGO a cudzieho serialu: \(names(r))", Set(names(r)) == ["Přátelé S02E05 CZ dabing 1080p.mkv", "Friends.S02E05.1080p.mkv", "Přátelé 2. série 5. díl.avi"])
  r = await FS.streams(for: film("tt0099785", "Home Alone", 1990))
  let cz = r.streams.filter { $0.fileName!.contains("CZ") }, sizes = Set(cz.compactMap { $0.behaviorHints?.videoSize?.value }.map { Int($0 / 1e9) })
  check("z 31 kopii osem kazdeho druhu, rozne velke: \(cz.count) \(sizes.sorted())", cz.count == 8 && sizes.count == 8 && names(r).contains("Sám doma 1990 SK dabing.mkv"))
  r = await FS.streams(for: PlaybackTarget(metaId: "x", type: "series", name: "X", poster: nil, videoId: "x", season: nil, episode: nil, year: nil))
  _ = await log(); check("cely serial sa nehlada", r.streams.isEmpty && !r.failed && r.note != nil)
  // vypadky
  await tell("search=500"); r = await FS.streams(for: matrix); check("hladanie nejde: \(r.note ?? "-")", r.streams.isEmpty && r.failed && r.note!.contains("neodpovedal"))
  await tell("search=Matrix"); r = await FS.streams(for: matrix); check("cast odpovedi chyba", !r.streams.isEmpty && r.failed && r.note == nil)
  await tell("x=1"); r = await FS.streams(for: film("tt9", "Neexistujuci", 2020)); check("nic sa nenaslo: \(r.note ?? "-")", r.note == "„Neexistujuci“ sa nenašlo" && !r.failed)
}

func accounts() async {
  use(nil); await tell("x=1")
  var r = await FS.streams(for: matrix); check("bez uctu", r.streams.isEmpty && r.note == "chýba prihlásenie" && !r.failed)
  _ = await log()
  use(account("cislo")); check("novy ucet kredit este nepozna", FS.savedCredit == nil)
  await withTaskGroup(of: String?.self) { g in for _ in 0..<12 { g.addTask { try? await SourceSession.of(FS).login().session } }; for await s in g where s != "abc123" { check("relacia", false) } }
  var l = await log(); check("dvanast naraz, jedno prihlasenie: \(l)", l == ["login cislo"] && FS.savedCredit?.unlimited == true)
  let h = try? await FS.ticket(for: item(size: 5e9)); check("hlavicka", h?.headers == ["Cookie": "FASTSHARE=abc123"] && h?.isOld == false); _ = try? await FS.ticket(for: item(size: 5e9))
  let fl = try! await SourceSession.of(FS).login(); check("po chvili uz relacia nie je cerstva", !fl.isOld(now: fl.date.addingTimeInterval(4)) && fl.isOld(now: fl.date.addingTimeInterval(6)))
  l = await log(); check("pamata si ju", l.isEmpty)
  await tell("hash=nova-1"); let n = try? await FS.ticket(for: item(size: 5e9), fresh: true).headers, again = try? await FS.ticket(for: item(size: 5e9)).headers
  l = await log(); check("po zlyhani nova relacia: \(l)", n == ["Cookie": "FASTSHARE=nova-1"] && again == n && l == ["login cislo"])
  for u in ["neobmedzene", "pravda"] { use(account(u)); let c = try? await SourceSession.of(FS).login().credit; check("neobmedzene ako \(u)", c?.unlimited == true) }
  // zle heslo
  await tell("x=1"); use(account("neobmedzene", "zle"))
  r = await FS.streams(for: matrix); check("zle heslo: \(r.note ?? "-")", r.streams.isEmpty && r.note == "nesprávne meno alebo heslo" && !r.failed && FS.savedCredit?.isEmpty == true)
  _ = await FS.streams(for: friends); l = await log().filter { $0.hasPrefix("login") }; check("zle heslo sa neskusa dookola: \(l)", l.count == 1)
  use(account("neobmedzene")); r = await FS.streams(for: matrix); check("oprava hesla plati hned", !r.streams.isEmpty && FS.savedCredit?.unlimited == true)
  // kredit
  use(account("kredit")); r = await FS.streams(for: matrix); check("vacsie subory nez kredit sa neukazu: \(names(r))", !names(r).isEmpty && r.streams.allSatisfy { $0.behaviorHints!.videoSize!.value! < 4500 * 1_048_576 })
  do { _ = try await FS.ticket(for: item(size: 9e9)); check("malo kreditu", false) } catch { check("malo kreditu", error as? SourceProblem == .noCredit) }
  use(account("maly")); r = await FS.streams(for: film("tt1396484", "It", 2017)); check("ziadny subor sa nezmesti: \(r.note ?? "-")", r.streams.isEmpty && r.note!.contains("kreditu") && !r.failed)
  use(account("prazdny")); _ = await log(); _ = await FS.streams(for: matrix); r = await FS.streams(for: matrix); l = await log().filter { $0.hasPrefix("login") }
  check("prazdny ucet sa overi pri kazdom hladani: \(l)", l.count == 2 && r.note!.contains("kreditu") && FS.savedCredit?.isEmpty == true)
  use(account("neznamy")); let c = try? await SourceSession.of(FS).login().credit; check("neznamy stav = nic", c?.isEmpty == true)
  // vypadok prihlasenia
  use(account("neobmedzene")); await tell("login=500"); r = await FS.streams(for: matrix)
  check("prihlasenie neodpoveda, zdroje ostanu", r.streams.count == 6 && !r.failed)
  do { _ = try await FS.ticket(for: item(size: 1)); check("a prehravac to povie", false) } catch { check("a prehravac to povie: \((error as! SourceProblem).sentence)", (error as? SourceProblem)?.isAccount == false) }
  await tell("login=403"); do { _ = try await SourceSession.of(FS).login(fresh: true); check("odmietnute spojenie", false) } catch { check("odmietnute spojenie nie je zle heslo: \((error as! SourceProblem).sentence)", (error as? SourceProblem)?.isAccount == false && FS.savedCredit?.isEmpty != true) }
  await tell("hash=a%0d%0ab"); do { _ = try await SourceSession.of(FS).login(); check("podvrhnuta relacia", false) } catch { check("podvrhnuta relacia neprejde", (error as? SourceProblem)?.isAccount == false) }
  // heslo sa nikam nedostane
  await tell("x=1"); let texts = [SourceProblem.signedOut, .badLogin, .noCredit, .unavailable("x")].map(\.sentence).joined()
  check("bez hesla v textoch", !texts.contains("tajn"))
  // zmena uctu pocas prihlasovania
  await tell("slow=0.4"); use(account("neobmedzene")); let t = Task { try? await SourceSession.of(FS).login() }; try? await Task.sleep(nanoseconds: 100_000_000); use(account("prazdny")); _ = await t.value
  check("stary ucet neprepise stav noveho", FS.savedCredit == nil); await tell("x=1")
}

@MainActor func devices() async {
  let cloud = Cloud()
  @MainActor final class Device { let kvs = NSUbiquitousKeyValueStore(), d: UserDefaults; var store: AddonStore!
    init(_ n: String) { d = UserDefaults(suiteName: n)!; d.removePersistentDomain(forName: n); kvs.local["addonURLs.v1"] = [String](); start() }
    func start() { NSUbiquitousKeyValueStore.default = kvs; TestDefaults.current = d; store = AddonStore() }
    func on(_ f: (AddonStore) -> Void) { TestDefaults.current = d; f(store) }
    func sync(_ c: Cloud) async { TestDefaults.current = d; if kvs.sync(c) { NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs); try? await Task.sleep(nanoseconds: 100_000_000) } } }
  let phone = Device("t22-phone"), tv = Device("t22-tv"), a = account("neobmedzene")
  await phone.sync(cloud); await tv.sync(cloud)
  phone.on { $0.setAccount(a, for: FS) }
  check("iPhone: prihlaseny", phone.store.accounts[FS] == a && phone.store.sources.map(\.id) == ["kino.fastshare"] && phone.store.addons.isEmpty && FS.savedAccount == a)
  await phone.sync(cloud); check("telka este nie", tv.store.accounts[FS] == nil && tv.store.sources.isEmpty)
  await tv.sync(cloud); check("telka prevzala ucet", tv.store.accounts[FS] == a && FS.savedAccount == a && tv.store.sources.count == 1)
  tv.start(); check("po spusteni ostane", tv.store.accounts[FS] == a)
  tv.on { s in FS.save(nil); FS.save(a); check("nepouzitelny ucet nie je pre strazcu dabingu", s.workingSources.count == 1) }
  _ = try? await SourceSession.of(FS).login(); check("neobmedzeny ucet je", tv.store.workingSources.count == 1)
  // poskodeny zaznam z novsej verzie nikoho neodhlasi
  tv.kvs.local[FS.accountKey] = Data("{}".utf8); NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: tv.kvs); try? await Task.sleep(nanoseconds: 100_000_000)
  check("nezrozumitelny zaznam nic nezmeni", tv.store.accounts[FS] == a)
  tv.on { $0.setAccount(nil, for: FS) }; check("odhlasenie na telke", tv.store.accounts[FS] == nil && FS.savedAccount == nil && FS.savedCredit == nil && tv.kvs.data(forKey: FS.accountKey) == BuiltInSource.signedOut)
  await tv.sync(cloud); await phone.sync(cloud); check("odhlasi aj iPhone", phone.store.accounts[FS] == nil && FS.savedAccount == nil && phone.store.sources.isEmpty)
  check("heslo v iCloude neostalo", (cloud.data[FS.accountKey]?.value as? Data) == BuiltInSource.signedOut)
  // odhlasenie, kym appka na telke nebezala
  phone.on { $0.setAccount(a, for: FS) }; await phone.sync(cloud); await tv.sync(cloud); phone.on { $0.setAccount(nil, for: FS) }; await phone.sync(cloud); _ = tv.kvs.sync(cloud)
  check("telka o odhlaseni este nevie", tv.store.accounts[FS] == a); tv.start(); check("dozvie sa pri spusteni", tv.store.accounts[FS] == nil && FS.savedAccount == nil)
  // iCloud prihlasenie zahodil (prvy zapis po instalacii)
  phone.on { $0.setAccount(a, for: FS) }; phone.kvs.local[FS.accountKey] = nil; phone.kvs.pending = []
  NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: phone.kvs); try? await Task.sleep(nanoseconds: 100_000_000)
  check("prihlaseny ostane a posle sa znova", phone.store.accounts[FS] == a && phone.kvs.pending.contains(FS.accountKey)); await phone.sync(cloud); await tv.sync(cloud); check("a telka ho dostane", tv.store.accounts[FS] == a)
  tv.on { $0.setAccount(nil, for: FS) }; await tv.sync(cloud); await phone.sync(cloud); check("a znova odhlasene", phone.store.accounts[FS] == nil)

  // spolocne hladanie
  phone.on { $0.setAccount(a, for: FS) }; TestDefaults.current.set("k", forKey: "tmdbCredential.v1"); _ = await log()
  let s = SourceSearches.shared.search(for: matrix, addons: phone.store); for await _ in s.changes() {}
  let l = await log(); check("zdroje FastShare v zozname: \(s.streams.items.count), \(l), nejasne \(s.streams.unsure.map { $0.stream.behaviorHints?.filename ?? $0.stream.title ?? "-" })", s.streams.items.count == 4 && s.streams.unsure.count == 1 && s.streams.items.allSatisfy { $0.addonName == "FastShare" && BuiltInSource.owner(of: $0.id) == FS } && s.streams.hiddenTooBig == 1 && s.isComplete && s.notes.isEmpty)
  check("poradie: \(s.streams.items.map { $0.lang.badge + " " + $0.summary })", s.streams.items.map(\.lang) == [.sk, .cz, .cz, .en] && s.streams.items[0].quality == VideoQuality.hd)
  check("ten isty titul sa nehlada dvakrat", SourceSearches.shared.search(for: matrix, addons: phone.store) === s)
  phone.on { $0.setAccount(account("neobmedzene", "zle"), for: FS) }; let w = SourceSearches.shared.search(for: matrix, addons: phone.store); for await _ in w.changes() {}
  check("iny ucet hlada odznova: \(w.notes)", w !== s && w.streams.items.isEmpty && w.notes == ["FastShare: nesprávne meno alebo heslo"] && w.isComplete)
  check("odmietnuty ucet strazca dabingu vynecha", phone.store.workingSources.isEmpty && phone.store.sources.count == 1)
  phone.on { $0.setAccount(a, for: FS) }; let v = SourceSearches.shared.search(for: matrix, addons: phone.store); for await _ in v.changes() {}; check("opraveny ucet hned najde", v !== w && v.streams.items.count == 4)
  let g = await AddonStore.streams(from: FastShare.addon, for: matrix); check("dabing sa v nom najde", Dubbing.language(in: [StreamGroup(addon: FastShare.addon, streams: g.streams)], for: TitleMatcher(matrix)) == .sk)
}

func trial() async {
  use(account("neobmedzene")); await tell("x=1")
  var r = await FS.tryPlayback(), l = await log()
  let files = l.filter { $0.hasPrefix("file") }
  check("skuska: \(r.text)", r.level == .ok && r.text.contains("pretáčať"))
  check("najmensi subor, zaciatok a stred, relacia v cookie: \(files)", files.count == 2 && files[0].contains("bytes=0- ") && files[1].contains("bytes=450000") && files.allSatisfy { $0.hasSuffix("FASTSHARE=abc123") } && l.contains("login neobmedzene"))
  for (mode, level, word) in [("403", AddonStatus.Level.problem, "odmietol (403)"), ("html", .problem, "webová stránka"), ("503", .problem, "preťažený"), ("404", .problem, "nie je (404)"), ("500", .problem, "chybu 500"), ("empty", .problem, "nič neposlal"), ("norange", .warning, "nedá sa v ňom pretáčať")] {
    await tell("file=" + mode); r = await FS.tryPlayback(); check("\(mode): \(r.text)", r.level == level && r.text.contains(word))
  }
  await tell("file=404-1"); r = await FS.tryPlayback(); check("zmazany subor nevadi, skusi dalsi: \(r.text)", r.level == .ok)
  await tell("search=500"); r = await FS.tryPlayback(); check("hladanie: \(r.text)", r.level == .problem && r.text == "Hľadanie neodpovedá.")
  use(account("neobmedzene", "zle")); r = await FS.tryPlayback(); check("ucet: \(r.text)", r.text == "Nesprávne meno alebo heslo."); r = await FS.status(); check("stav uctu: \(r.text)", r.level == .problem)
  await tell("x=1"); use(account("kredit")); r = await FS.status(); check("stav: \(r.text)", r == AddonStatus(level: .ok, text: "Kredit 4,7 GB"))
  use(account("prazdny")); r = await FS.status(); check("stav: \(r.text)", r.level == .warning && r.text.contains("ani dosť kreditu")); r = await FS.tryPlayback(); check("bez kreditu sa neskusa: \(r.text)", r.level == .problem)
  use(nil); r = await FS.status(); check("odhlaseny: \(r.text)", r.text == "Chýba prihlásenie.")
}

TestDefaults.current = UserDefaults(suiteName: "t22")!; TestDefaults.current.removePersistentDomain(forName: "t22"); TestDefaults.current.set("k", forKey: "tmdbCredential.v1")
func meter() async {
  use(account("neobmedzene")); let c = try? await FS.download(of: item(size: 5e9)).configuration; check("skuska rychlosti: prihlasenie ide so suborom", c?.httpCookieStorage?.cookies?.contains { $0.name == "FASTSHARE" && $0.value == "abc123" } == true)
  use(account("kredit")); do { _ = try await FS.download(of: item(size: 5e9)).configuration; check("kredit sa meranim nemina", false) } catch { let t = (error as? SourceProblem)?.sentence ?? "-"; check("kredit sa meranim nemina: \(t)", t.contains("míňal by sa kredit")) }
  use(nil); do { _ = try await FS.download(of: item(size: 5e9)).configuration; check("bez uctu", false) } catch { check("bez uctu", (error as? SourceProblem) == .signedOut) }
}
texts(); try await decoding(); await finding(); await accounts(); await meter(); await trial(); await devices()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)"); exit(bad == 0 ? 0 : 1)
