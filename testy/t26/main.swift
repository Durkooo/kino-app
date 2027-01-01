import Foundation
import FoundationNetworking
// Vstavaný Sosáč: účet na Streamuj.tv, zoznamy, tituly, zdroje, odkaz na video, titulky, zdvojené zdroje z addonu, iCloud, prenos na televízor.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
let SO = BuiltInSource.sosac, WS = BuiltInSource.webshare, FS = BuiltInSource.fastShare
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
func http(_ p: String) async -> Data { try! await URLSession.shared.data(from: URL(string: root + p)!).0 }
func list(_ p: String) async -> [String] { try! JSONDecoder().decode([String].self, from: await http(p)) }
func log() async -> [String] { await list("/log") }
func tell(_ q: String) async { _ = await http("/set?" + q); _ = await log() }
func film(_ id: String, _ name: String, _ year: Int? = nil) -> PlaybackTarget { PlaybackTarget(metaId: id, type: "movie", name: name, poster: nil, videoId: id, season: nil, episode: nil, year: year) }
func part(_ id: String, _ name: String, _ s: Int, _ e: Int) -> PlaybackTarget { PlaybackTarget(metaId: id, type: "series", name: name, poster: nil, videoId: "\(id):\(s):\(e)", season: s, episode: e, year: nil) }
let matrix = film("tt0133093", "The Matrix", 1999), friends = part("tt0108778", "Friends", 2, 5), secret = "Tajné & heslo?=+#% 123"
nonisolated(unsafe) var key = ""
func account(_ n: String = "premium", _ k: String? = nil) -> SourceAccount { SourceAccount(login: n, password: k ?? key) }
func use(_ a: SourceAccount?) { SO.save(a) }
func why(_ f: () async throws -> Void) async -> SourceProblem? { do { try await f(); return nil } catch { return error as? SourceProblem ?? .unavailable("INA CHYBA \(error)") } }
func session() -> SourceSession { SourceSession.of(SO) }
func titles(_ r: SourceBridge.Result) -> [String] { r.streams.compactMap { $0.title } }
func item(_ address: String) -> StreamItem { var s = StreamItem(); s.url = address; return s }
func catalog(_ id: String) -> CatalogDecl { (Sosac.addon.manifest.catalogs ?? []).first { $0.id == id }! }

func signingIn() async {
  key = await list("/key")[0]
  do { let a = try await Sosac.account(name: "premium", password: secret); let text = String(decoding: try JSONEncoder().encode(a), as: UTF8.self); check("ulozi sa odtlacok, nie heslo", a.password == key && a.login == "premium" && !text.contains("heslo")) } catch { check("ucet: \(error)", false) }
  use(nil); check("bez uctu", await why { _ = try await session().login() } == .signedOut); use(account()); _ = await log()
  let l0 = try? await session().login(); var l = await log(); check("prihlasenie jednou otazkou: \(l)", l == ["check-user - - premium"] && l0?.credit == SourceCredit(unlimited: true, bytes: 0, days: 100))
  var s = await SO.status(); check("stav: \(s.text)", s == AddonStatus(level: .ok, text: "Premium ešte 100 dní"))
  use(account("datum")); s = await SO.status(); check("datum textom: \(s.text)", s.text == "Premium ešte 10 dní" || s.text == "Premium ešte 11 dní")
  use(account("divny")); s = await SO.status(); l = await log(); check("odmietnuty ucet, ktory vsak prehrava: \(s.text) \(l)", s == AddonStatus(level: .ok, text: "Premium") && l.suffix(2) == ["check-user - - divny", "get-video-links 6fcb548442d588f6dd73 1 divny"])
  use(account("bez")); s = await SO.status(); check("bez premium: \(s.text)", s.level == .warning && s.text.contains("nemá premium"))
  var r = await SO.streams(for: matrix); check("bez premium ziadne zdroje: \(r.note ?? "-")", r.streams.isEmpty && !r.failed && r.note!.contains("premium") && SO.savedCredit?.isEmpty == true)
  check("bez premium sa neprehra", await why { _ = try await SO.ticket(for: item("sosac:aaa1/CZ/HD")) } == .noPremium)
  for a in [account("nikto"), account("premium", String(repeating: "0", count: 32))] { use(a); s = await SO.status(); check("zly ucet: \(s.text)", s.level == .problem && s.text == "Nesprávne meno alebo heslo."); r = await SO.streams(for: matrix); check("zly ucet, zdroje: \(r.note ?? "-")", r.streams.isEmpty && !r.failed && r.note == "nesprávne meno alebo heslo") }
  for (q, want) in [("player=check-user", "server vrátil chybu 500"), ("player=html", "odpovedi appka nerozumie")] { await tell(q); use(nil); use(account()); let p = await why { _ = try await session().login(fresh: true) }; check("\(q): \(p?.note ?? "-")", p == .unavailable(want)) }
  await tell("player=check-user"); use(nil); use(account()); r = await SO.streams(for: matrix); check("prihlasenie neodpoveda, zdroje ostanu: \(r.streams.count)", r.streams.count == 4 && !r.failed); await tell("x=1")
  let day = { (t: String) -> Int? in try! JSONDecoder().decode(StreamujUser.self, from: Data("{\"result\":2,\"expiration\":\(t)}".utf8)).days(now: Date(timeIntervalSince1970: 1_800_000_000)) }
  check("platnost premium", day("0") == nil && day("null") == nil && day("\"\"") == nil && day("1800086400") == 1 && day("\"1800090000\"") == 2 && day("1800086400000") == 1 && day("1700000000") == nil && day("\"2027-01-25 08:00:00\"") == 10 && day("\"25. 1. 2027\"") == 10 && day("\"nikdy\"") == nil)
}

func catalogs() async {
  let c = Sosac.addon.manifest.catalogs ?? [], home = c.filter(\.isHomeCatalog), search = c.filter(\.isSearchCatalog)
  check("zoznamy: \(home.count) na Domove, \(search.count) na hladanie", home.count == 13 && search.count == 2 && Set(c.map(\.id)).count == 15 && home.allSatisfy { $0.name!.hasPrefix("Sosáč: ") })
  let popular = catalog("movies/lists/popular"); _ = await log()
  let a = try! await AddonClient.page(Sosac.addon, popular), b = try! await AddonClient.page(Sosac.addon, popular, skip: a.next(after: 0)), e = try! await AddonClient.page(Sosac.addon, popular, skip: 200), l = await log()
  check("strany: \(a.count)/\(a.items.count) \(b.count) \(e.count) \(l)", a.count == 99 && a.items.count == 97 && b.items.contains { $0.id == "sosac2_2000:movies" } && e.items.isEmpty && e.count == 0 && l == ["sosac movies/lists/popular", "sosac movies/lists/popular 2", "sosac movies/lists/popular 3"])
  let by = { (i: Int) in a.items.first { $0.id == "sosac2_\(i):movies" } }
  let m = by(2241)!; check("zapis ako v addone: \(m.name)", m.name == "Matrix - (The Matrix) - CZ, EN, EN + CZ titulky - (1999)" && m.type == "movie" && m.releaseInfo == "1999" && m.runtime == "136 min" && m.imdbRating == "87" && m.genres == ["Akční"] && m.description == "Popis" && m.poster == "https://kodi-api.sosac.to/obrazky/300s/2241.jpg" && m.background == "https://kodi-api.sosac.to/obrazky/960s/2241.jpg")
  check("bez nazvu sa neukaze, nahradny obrazok tiez nie", by(3) == nil && by(5)?.poster == nil)
  check("pomlcka v nazve: \(by(5)?.name ?? "-") \(by(5)?.aliases ?? [])", by(5)?.name == "Pomsta: Návrat - CZ - (2026)" && by(5)?.aliases == ["Odveta", "Pomsta podruhé"].sorted { $0 > $1 } && SourceBridge.parse(by(5)!.name).titles == ["Pomsta: Návrat"])
  check("original len cudzi nazov: \(by(6)?.name ?? "-") | \(by(8)?.name ?? "-")", by(6)?.name == "Vlak - (The Train) - EN + CZ titulky - (1964)" && by(6)?.aliases == ["Rýchlik"] && by(8)?.name == "Gladiátor - SK, JA - (2000)")
  let parts = try! await AddonClient.page(Sosac.addon, catalog("episodes/lists/news-with-dubbing")).items; check("casti v katalogu: \(parts.map(\.id))", parts.map(\.id) == ["sosac2_205:episodes", "sosac2_210:episodes"] && parts[0].name == "Přátelé - (Friends) - CZ - (1994)" && parts[0].type == "series")
  let s = try! await AddonClient.meta(Sosac.addon, type: "series", id: "sosac2_10:serials"); check("serial: \(s.name) \(s.videos?.map(\.id) ?? [])", s.id == "sosac2_10:serials" && s.videos?.map(\.id) == ["sosac2_900:0:0", "sosac2_101:1:1", "sosac2_102:1:2", "sosac2_205:2:5", "sosac2_210:2:10"] && s.videos?[3].title == "Piata" && s.videos?[3].season == 2 && s.videos?[3].episodeNumber == 5 && s.videos?[3].thumbnail != nil)
  let p = try! await AddonClient.meta(Sosac.addon, type: "series", id: "sosac2_205:episodes"); check("cast: \(p.name)", p.name == "Přátelé - (Friends) - CZ - (1994) - 2x5" && p.videos == nil)
  let f = try! await AddonClient.meta(Sosac.addon, type: "movie", id: "sosac2_2241:movies"); check("film", f.name == m.name)
  check("co neexistuje", await why { _ = try await Sosac.meta("sosac2_99:movies") } == .file("titul tam už nie je")); check("cudzie ID", await why { _ = try await Sosac.meta("tt1") } != nil); check("film bez nazvu", await why { _ = try await Sosac.meta("sosac2_3:movies") } != nil)
  await tell("sosac=html"); check("udrzba", await why { _ = try await Sosac.page(popular, search: nil, skip: 0) } == .unavailable("odpovedi appka nerozumie")); await tell("empty=1"); let none = try? await Sosac.page(catalog("movies/simple-search"), search: "xyzq", skip: 0); check("prazdny vysledok ako {}", none?.items == [] && none?.count == 0); await tell("x=1")
}

func finding() async {
  use(nil); use(account()); _ = try? await session().login(); _ = await log()
  var r = await SO.streams(for: matrix), l = await log(); let f = r.streams.first
  check("zdroje: \(titles(r)) \(l)", titles(r) == ["CZ - HD", "CZ - SD", "EN - HD - subtitles : CZ, SK", "EN - SD - subtitles : CZ, SK"] && r.note == nil && !r.failed)
  check("dlzka, adresa bez prihlasenia", f?.url == "sosac:aaa1/CZ/HD" && f?.duration == 8160 && r.streams.allSatisfy { !($0.url! + ($0.subtitles?.items.map(\.url).joined() ?? "")).contains("pass") })
  check("film sa po hladani nepyta znova a odkazy su anonymne: \(l)", !l.contains("sosac movies/2241") && l.filter { $0.hasPrefix("get-video-links") } == ["get-video-links aaa1 1 -"])
  let m = await LocalTitles.shared.matcher(for: matrix, credential: "k"), b = RankedStreams.build(from: [StreamGroup(addon: Sosac.addon, streams: r.streams)], for: m)
  check("poradie: \(b.items.map { $0.lang.badge + " " + $0.summary })", b.items.map { $0.stream.url! } == ["sosac:aaa1/CZ/HD", "sosac:aaa1/EN/HD"] && b.items[1].subtitles == [.sk, .cz])
  r = await SO.streams(for: friends); l = await log(); check("cast serialu: \(titles(r)) \(l)", r.streams.map(\.url) == ["sosac:eee205/CZ/HD"] && !l.contains("sosac episodes/205"))
  r = await SO.streams(for: part("tt0108778", "Friends", 2, 6)); check("chybajuca cast: \(r.note ?? "-")", r.streams.isEmpty && !r.failed && r.note != nil)
  r = await SourceBridge.all(from: Sosac.addon, for: film("tt5", "Rýchlik", 1964)); check("podla slovenskeho nazvu: \(titles(r))", titles(r) == ["EN - FHD - subtitles : CZ", "EN - HD - subtitles : CZ", "EN - SD - subtitles : CZ"])
  r = await SourceBridge.all(from: Sosac.addon, for: film("tt6", "Rýchlik", 1990)); check("iny rok je iny film", r.streams.isEmpty)
  r = await SourceBridge.all(from: Sosac.addon, for: film("tt7", "Gladiator", 2000)); let g = RankedStreams.build(from: [StreamGroup(addon: Sosac.addon, streams: r.streams)], for: nil); check("kvality a jazyky: \(titles(r)) -> \(g.items.map { $0.lang.badge + " " + $0.summary })", r.streams.count == 4 && g.items.first?.lang == .sk && g.items.allSatisfy { $0.lang == .sk } && g.hiddenOtherLanguage == 2)
  for (id, n) in [("sosac2_2241:movies", 4), ("sosac2_7:movies", 0), ("sosac2_9:movies", 0), ("sosac2_99:movies", 0), ("sosac2_10:serials", 0), ("sosac2_102:1:2", 1), ("sosac2_210:episodes", 1)] { let s = try? await AddonClient.streams(Sosac.addon, type: "movie", id: id); check("pod vlastnym ID \(id): \(s?.count ?? -1)", s?.count == n) }
  var t = film("sosac2_2241:movies", "Matrix - (The Matrix) - CZ - (1999)"); r = await SO.streams(for: t); check("titul zo Sosaca bez IMDb ID", r.streams.count == 4); t = PlaybackTarget(metaId: "sosac2_10:serials", type: "series", name: "Přátelé", poster: nil, videoId: "sosac2_205:2:5", season: 2, episode: 5, year: nil); r = await SO.streams(for: t); check("cast zo Sosaca bez IMDb ID", r.streams.map(\.url) == ["sosac:eee205/CZ/HD"])
  await tell("sosac=500"); r = await SO.streams(for: matrix); check("hladanie nejde: \(r.note ?? "-")", r.streams.isEmpty && r.failed && r.note!.contains("neodpovedal")); await tell("player=get-video-links"); r = await SO.streams(for: matrix); check("odkazy nejdu", r.streams.isEmpty && r.failed); await tell("x=1")
}

func playing() async {
  use(nil); use(account()); _ = try? await session().login(); _ = await log()
  var t = try? await SO.ticket(for: item("sosac:aaa1/EN/HD")), l = await log()
  check("odkaz: \(l.map { $0.replacingOccurrences(of: key, with: "#") })", t?.url.path == "/video/1/aaa1-EN-HD.mp4" && t?.headers.isEmpty == true && t?.isSlow == false && l == ["get-video-links aaa1 1 premium", "variant 1 EN HD premium:::\(key)"])
  for how in ["down=1", "down=1&how=html", "gone=1"] { await tell(how); t = try? await SO.ticket(for: item("sosac:aaa1/CZ/HD")); check("\(how): druha skupina serverov", t?.url.path == "/video/2/aaa1-CZ-HD.mp4") }
  await tell("blind=1"); t = try? await SO.ticket(for: item("sosac:aaa1/CZ/HD")); l = await log(); check("prihlasenie z tela neprevzal, skusi sa v adrese", t != nil && l.last == "variant 1 CZ HD premium:::\(key)" && l.contains { $0.hasSuffix("v adrese") }); _ = await list("/urls"); await tell("x=1")
  for (a, want) in [("sosac:aaa1/SK/HD", "video tam teraz nie je"), ("sosac:nic/CZ/HD", "video tam teraz nie je"), ("https://example.com/a", "chybná adresa videa"), ("sosac:aaa1", "chybná adresa videa")] { let p = await why { _ = try await SO.ticket(for: item(a)) }; check("\(a): \(p?.note ?? "-")", p == .file(want)) }
  await tell("player=get-video-links"); check("server nejde", await why { _ = try await SO.ticket(for: item("sosac:aaa1/CZ/HD")) } == .unavailable("server vrátil chybu 500")); await tell("x=1")
  let L = SourceLogin(session: "login=bez&password=\(key)", credit: SourceCredit(unlimited: true, bytes: 0)); check("premium medzitym skoncilo", await why { _ = try await Sosac.ticket(for: "sosac:aaa1/CZ/HD", login: L) } == .noPremium)
  check("heslo sa medzitym zmenilo", await why { _ = try await Sosac.ticket(for: "sosac:aaa1/CZ/HD", login: SourceLogin(session: "login=premium&password=x", credit: L.credit)) } == .badLogin)
  check("komu zdroj patri", BuiltInSource.owner(of: "kino.sosac#3") == SO && BuiltInSource.of(Sosac.addon) == SO && BuiltInSource.allCases == [WS, SO, FS])
  var r = await SO.tryPlayback(); l = await log().filter { $0.hasPrefix("video") }; check("skuska: \(r.text) \(l)", r.level == .ok && r.text.contains("pretáčať") && l == ["video /video/1/aaa1-CZ-HD.mp4 bytes=0-", "video /video/1/aaa1-CZ-HD.mp4 bytes=450000000-"])
  await tell("file=403"); r = await SO.tryPlayback(); check("skuska 403: \(r.text)", r.level == .problem && r.text.contains("streamuj.tv")); await tell("x=1"); use(account("bez")); r = await SO.tryPlayback(); check("skuska bez premium: \(r.text)", r.level != .ok && r.text.contains("premium")); use(account())
  let d = try? await SO.download(of: item("sosac:aaa1/CZ/HD")); check("na skusku rychlosti ide skutocny odkaz", d?.request.url?.path == "/video/1/aaa1-CZ-HD.mp4")
  let own = [SubtitleItem(url: root + "/tit/aaa1-CZ.srt", lang: "CZ"), SubtitleItem(url: root + "/tit/aaa1-SK.srt", lang: "SK")], s = SubtitleService.sort(own + [SubtitleItem(url: "https://x.test/1", lang: "slk"), SubtitleItem(url: "https://x.test/2", lang: "cze")]); check("vlastne titulky prve v jazyku: \(s.map(\.label))", s.map(\.url.absoluteString) == [own[1].url, "https://x.test/1", own[0].url, "https://x.test/2"])
}

func copies() {
  func foreign(_ t: String, _ subs: String = "") -> StreamItem { try! JSONDecoder().decode(StreamItem.self, from: Data("{\"title\":\"\(t)\",\"url\":\"https://x.test/\(t.count)\"\(subs)}".utf8)) }
  func own(_ l: String, _ q: String) -> StreamItem { var s = item("sosac:aaa1/\(l)/\(q)"); s.title = "\(l) - \(q)" + (l == "EN" ? " - subtitles : CZ" : ""); return s }
  func addon(_ id: String, _ name: String) -> InstalledAddon { InstalledAddon(manifestURL: URL(string: "https://\(id).test/manifest.json")!, manifest: AddonManifest(id: id, name: name, resources: [ResourceDecl(name: "stream")], types: ["movie", "series"])) }
  let A = StreamGroup(addon: addon("com.sosac2.addon", "SosacTV2"), streams: [foreign("CZ - SD"), foreign("CZ - HD"), foreign("EN - HD - subtitles : CZ"), foreign("CZ - FHD")]), B = StreamGroup(addon: addon("iny", "Iny"), streams: [foreign("CZ - HD")]), C = StreamGroup(addon: Sosac.addon, streams: [own("CZ", "HD"), own("EN", "HD")])
  let r = RankedStreams.build(from: [A, B, C], for: nil); check("zdroj aj z addonu je v zozname raz: \(r.items.map { $0.addonName + " " + $0.stream.title! })", r.items.map(\.addonName) == ["SosacTV2", "Sosáč", "Iny", "Sosáč"] && r.copies.map(\.addonName) == ["SosacTV2", "SosacTV2"])
  var f = SourceFailover(); for x in r.items { f.skip(id: x.id) }; check("kopia z addonu ostane ako nahrada", f.next(in: r.pool, after: .cz)?.addonName == "SosacTV2")
  let before = SourceHint(addon: "SosacTV2", lang: 1, quality: 2, label: "cz - hd"), p = RankedStreams.build(from: [C, B], for: nil); check("po odstraneni addonu sa pokracuje rovnakym zdrojom", p.pick(like: before)?.addonName == "Sosáč" && p.pick(like: before)?.stream.url == "sosac:aaa1/CZ/HD")
  check("bez vstavaneho sa nic neskryva", RankedStreams.build(from: [A, B], for: nil).copies.isEmpty)
  check("nazov addonu", Sosac.isAddon("SosacTV2") && Sosac.isAddon("Sosáč") && !Sosac.isAddon("Webshare"))
  let s = foreign("EN - HD", ",\"subtitles\":[{\"url\":\"https://x.test/s\",\"lang\":\"CZ\"},{\"lang\":\"SK\"},7]"); check("titulky pri zdroji z addonu", s.subtitles?.items == [SubtitleItem(url: "https://x.test/s", lang: "CZ")]); check("necakany tvar titulkov zdroj nezahodi", foreign("EN - HD", ",\"subtitles\":\"x\"").subtitles?.items == [] && foreign("EN - HD").subtitles == nil)
}

@MainActor func devices() async {
  let cloud = Cloud()
  @MainActor final class Device { let kvs = NSUbiquitousKeyValueStore(), d: UserDefaults; var store: AddonStore!
    init(_ n: String, cloud: Bool = true) { d = UserDefaults(suiteName: n)!; d.removePersistentDomain(forName: n); if cloud { kvs.local["addonURLs.v1"] = [String]() }; NSUbiquitousKeyValueStore.default = kvs; TestDefaults.current = d; store = AddonStore() }
    func on(_ f: (AddonStore) -> Void) { TestDefaults.current = d; f(store) }
    func sync(_ c: Cloud) async { TestDefaults.current = d; if kvs.sync(c) { NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs); try? await Task.sleep(nanoseconds: 100_000_000) } } }
  func lists(_ s: AddonStore) -> [String: Int] { Dictionary(grouping: s.homeCatalogs, by: \.addon.id).mapValues(\.count) }
  let phone = Device("t26-phone"), tv = Device("t26-tv"), a = account()
  check("bez uctu ziadne zoznamy Sosaca", lists(phone.store) == ["com.linvo.cinemeta": 4])
  phone.on { $0.setAccount(a, for: SO) }; await phone.sync(cloud); await tv.sync(cloud)
  check("telka prevzala ucet aj zoznamy", tv.store.accounts == [SO: a] && tv.store.sources.map(\.id) == ["kino.sosac"] && lists(tv.store) == ["com.linvo.cinemeta": 4, "kino.sosac": 13])
  check("v iCloude nie je heslo", !cloud.data.values.contains { ($0.value as? Data).map { String(decoding: $0, as: UTF8.self).contains("heslo") } ?? false })
  TestDefaults.current = phone.d; TestDefaults.current.set("k", forKey: "tmdbCredential.v1")
  let rows = await phone.store.search("pratele"); check("hladanie: \(rows.map(\.title))", rows.map(\.title) == ["Sosáč · Seriály"] || rows.count == 1 && rows[0].items.map(\.id) == ["sosac2_10:serials"])
  let m = await phone.store.meta(type: "movie", id: "sosac2_2241:movies"); check("titul z historie", m?.releaseInfo == "1999")
  let s = SourceSearches.shared.search(for: matrix, addons: phone.store); for await _ in s.changes() {}
  check("spolocne hladanie: \(s.streams.items.map { $0.stream.title! })", s.streams.items.map { $0.stream.title! } == ["CZ - HD", "EN - HD - subtitles : CZ, SK"] && s.isComplete && s.notes.isEmpty)
  phone.on { $0.setAccount(nil, for: SO) }; let old = await phone.store.meta(type: "movie", id: "sosac2_2241:movies"); check("historia po addone funguje aj bez uctu", old?.id == "sosac2_2241:movies" && lists(phone.store) == ["com.linvo.cinemeta": 4])
  // Bez jediného addonu: časti seriálov ostanú a odstránený addon sa dá vrátiť.
  let friendsMeta = await phone.store.meta(type: "series", id: "tt0108778"); check("casti serialu bez addonov: \(friendsMeta?.videos?.count ?? 0)", phone.store.addons.isEmpty && friendsMeta?.videos?.count == 3)
  let next = await phone.store.nextEpisode(after: part("tt0108778", "Friends", 1, 1)); check("dalsia cast bez addonov", next?.episode == 2)
  let found = await phone.store.search("friends"); check("hladanie cez vstavanu Cinemetu: \(found.map(\.title))", found.map(\.title) == ["Cinemeta · Seriály"] && found.first?.items.first?.id == "tt0108778")
  let cine = InstalledAddon(manifestURL: URL(string: "https://cine.test/manifest.json")!, manifest: AddonManifest(id: Cinemeta.addon.id, name: "Cinemeta", resources: [ResourceDecl(name: "catalog")], catalogs: [CatalogDecl(type: "movie", id: "top", name: "Popular")]))
  phone.on { $0.setForTest([cine]) }; check("s addonom sa zoznamy nezdvoja", lists(phone.store) == ["com.linvo.cinemeta": 1]); phone.on { $0.setForTest([]) }
  let fresh = Device("t26-fresh", cloud: false); try? await Task.sleep(nanoseconds: 200_000_000); check("nove zariadenie nic neinstaluje a iCloud neprepise", fresh.store.addons.isEmpty && fresh.kvs.array(forKey: "addonURLs.v1") == nil && lists(fresh.store)["com.linvo.cinemeta"] == 4)
  let other = InstalledAddon(manifestURL: URL(string: "https://web.test/abc/manifest.json")!, manifest: AddonManifest(id: "web.share", name: "Webshare", resources: [ResourceDecl(name: "stream")]))
  phone.on { $0.setForTest([other]); $0.remove(other) }; check("odstraneny addon ostal v zalohe", phone.store.addons.isEmpty && phone.store.removed == [other] && (phone.kvs.array(forKey: "addonURLs.v1") as? [String]) == [])
  check("zaloha prezije restart", { TestDefaults.current = phone.d; NSUbiquitousKeyValueStore.default = phone.kvs; return AddonStore().removed == [other] }())
  check("zaloha nejde do iCloudu", !phone.kvs.local.values.contains { "\($0)".contains("web.test") })
  phone.on { $0.restore(other) }; check("vrateny addon", phone.store.addons == [other] && phone.store.removed.isEmpty && (phone.kvs.array(forKey: "addonURLs.v1") as? [String]) == ["https://web.test/abc/manifest.json"])
  phone.on { $0.restore(other) }; check("vrateny len raz", phone.store.addons.count == 1)
  phone.on { $0.remove(other); $0.forget(other) }; check("zabudnuta adresa", phone.store.removed.isEmpty && phone.d.data(forKey: "removedAddons.v1").map { String(decoding: $0, as: UTF8.self) } == "[]")
  let o = try! JSONSerialization.jsonObject(with: ProjectorLink.payload(addons: [], tmdb: "", sosac: a, watchlist: [], progress: [], watched: [])) as! [String: Any]; check("prenos na televizor", o["sosac"] as? [String: String] == ["login": "premium", "key": key] && o["webshare"] == nil)
}

TestDefaults.current = UserDefaults(suiteName: "t26")!; TestDefaults.current.removePersistentDomain(forName: "t26"); TestDefaults.current.set("k", forKey: "tmdbCredential.v1")
await signingIn(); await catalogs(); await finding(); await playing(); copies(); await devices()
// Prihlásenie smie byť len v adrese samotného videa, ktorú dal server.
let urls = await list("/urls"), leaks = urls.filter { !$0.hasPrefix("/v/") && ($0.contains(key) || $0.contains("login=") || $0.contains("premium")) }; check("prihlasenie v adrese otazok: \(leaks.count) z \(urls.count)", leaks.isEmpty && urls.count > 20)
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)"); exit(bad == 0 ? 0 : 1)
