import Foundation
import FoundationNetworking
// Veľký obrázok (Javisko): údaje k titulu, žánre po slovensky, farba podľa obrázka, poradie strán, texty.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
let root = "http://127.0.0.1:\(CommandLine.arguments[1])"
func http(_ p: String) async -> Data { try! await URLSession.shared.data(from: URL(string: root + p)!).0 }
func log() async -> [String] { try! JSONDecoder().decode([String].self, from: await http("/log")) }
func tell(_ q: String) async { _ = await http("/set?" + q); _ = await log() }
func item(_ j: String) -> TMDBItem { try! JSONDecoder().decode(TMDBItem.self, from: Data(j.utf8)) }

func genres() {
  check("vsetky filmove zanre su podla abecedy", Genres.movies.count == 19 && Genres.movies.map(\.name) == Genres.movies.map(\.name).sorted { $0.compare($1, locale: Locale(identifier: "sk")) == .orderedAscending })
  check("a serialove tiez", Genres.series.count == 16 && Genres.series.map(\.name) == Genres.series.map(\.name).sorted { $0.compare($1, locale: Locale(identifier: "sk")) == .orderedAscending })
  check("ID sa neopakuju", Set(Genres.movies.map(\.id)).count == 19 && Set(Genres.series.map(\.id)).count == 16)
  check("zanre pri titule", Genres.line([28, 878, 12], isMovie: true) == "Akčný, Sci-fi" && Genres.line([], isMovie: true) == nil && Genres.line([999], isMovie: true) == nil)
  check("zvoleny zaner je pri titule vzdy", Genres.line([28, 878, 12], isMovie: true, chosen: 12) == "Akčný, Dobrodružný" && Genres.line([28, 878, 12], isMovie: true, chosen: 12, limit: 1) == "Dobrodružný" && Genres.line([28, 12], isMovie: true, chosen: 28) == "Akčný, Dobrodružný")
  check("zaner, ktory titul nema, sa nevymysli", Genres.line([28], isMovie: true, chosen: 27) == "Akčný")
  check("prepnutie na serialy", Genres.counterpart(of: 878, isMovie: false) == 10765 && Genres.counterpart(of: 35, isMovie: false) == 35 && Genres.counterpart(of: 27, isMovie: false) == nil && Genres.counterpart(of: 10765, isMovie: true) == 878)
  check("prepnutie vzdy na existujuci zaner", Genres.movies.compactMap { Genres.counterpart(of: $0.id, isMovie: false) }.allSatisfy { Genres.find($0, isMovie: false) != nil } && Genres.series.compactMap { Genres.counterpart(of: $0.id, isMovie: true) }.allSatisfy { Genres.find($0, isMovie: true) != nil })
}

func texts() {
  let i = StageInfo(year: 2025, runtime: 138, genres: [878, 12, 28])
  check("riadok pri filme", i.line(isMovie: true) == "2025  ·  2 h 18 min  ·  Sci-fi, Dobrodružný" && i.line(isMovie: true, limit: 1) == "2025  ·  2 h 18 min  ·  Sci-fi")
  check("riadok pri seriali", StageInfo(year: 2011, seasons: 3, genres: [18]).line(isMovie: false) == "2011  ·  3 série  ·  Dráma" && StageInfo(seasons: 1).line(isMovie: false) == "1 séria" && StageInfo(seasons: 8).line(isMovie: false) == "8 sérií")
  check("prazdne udaje", StageInfo().line(isMovie: true) == "" && StageInfo(addonGenres: ["Action", "Drama", "War"]).line(isMovie: true) == "Action, Drama")
  check("dlzka", StageInfo.time(48) == "48 min" && StageInfo.time(60) == "1 h" && StageInfo.time(125) == "2 h 5 min")
  check("dlzka z addonu", StageInfo.minutes("138 min") == 138 && StageInfo.minutes("2h18min") == 138 && StageInfo.minutes("2h") == 120 && StageInfo.minutes("N/A") == nil && StageInfo.minutes(nil) == nil && StageInfo.minutes("0") == nil)
  check("doplnenie", StageInfo(name: "A", genres: []).filled(from: StageInfo(name: "B", year: 1999, genres: [18])) == StageInfo(name: "A", year: 1999, genres: [18]))
  check("tlacidlo", ResumeText.button(48 * 60) == "Pokračovať od 48. minúty" && ResumeText.button(89 * 60 + 30) == "Pokračovať od 1:29" && ResumeText.button(60 * 60 + 60) == "Pokračovať od 1:01" && ResumeText.button(20) == "Pokračovať od 1. minúty")
  func r(_ rem: Double?, s: Int? = nil, e: Int? = nil) -> ResumeItem { ResumeItem(target: PlaybackTarget(metaId: "tt1", type: s == nil ? "movie" : "series", name: "X", poster: nil, videoId: "tt1", season: s, episode: e, year: 2020), fraction: rem == nil ? nil : 0.5, remaining: rem) }
  check("kolko ostava", r(48 * 60).status == "ostáva 48 min" && r(72 * 60, s: 2, e: 5).status == "S2E5 · ostáva 1 h 12 min" && r(nil, s: 2, e: 6).status == "ďalšia časť S2E6")
  check("nad nazvom na telefone", StageItem.resume(r(48 * 60)).headline == "Ostáva 48 min" && StageItem.resume(r(nil, s: 2, e: 6)).headline == "Ďalšia časť S2E6")
  check("rok z historie", r(60).meta.releaseInfo == "2020")
}

func source() {
  func s(_ lang: StreamLang, _ q: Int, _ gb: Double?, cam: Bool = false) -> RankedStream { RankedStream(id: "1", addonName: "W", stream: try! JSONDecoder().decode(StreamItem.self, from: Data(#"{"url":"http://x/a.mkv"}"#.utf8)), lang: lang, quality: q, size: gb.map { $0 * 1e9 }, audio: nil, subtitles: [], fromCinema: cam) }
  let sk = s(.sk, VideoQuality.fullHD, 4.2).headline(original: "en"); print("   ", sk)
  check("zlaty riadok", sk == "Slovenský dabing · Full HD · 4,2 GB" && s(.cz, VideoQuality.fullHD, nil).headline(original: "en") == "Český dabing · Full HD")
  check("slovensky a cesky film dabing nema", s(.sk, VideoQuality.fullHD, nil).headline(original: "sk") == "Slovenský zvuk · Full HD" && s(.cz, VideoQuality.fullHD, nil).headline(original: "cs") == "Český zvuk · Full HD" && s(.sk, VideoQuality.fullHD, nil).headline(original: "cs") == "Slovenský dabing · Full HD")
  check("neznamy jazyk filmu", s(.sk, VideoQuality.fullHD, nil).headline(original: nil) == "Slovenský zvuk · Full HD")
  check("nahravka z kina", s(.cz, VideoQuality.fullHD, 2, cam: true).headline(original: "en") == "Český dabing · nahrávka z kina")
}

func tint() {
  func px(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ n: Int = 64) -> [UInt8] { Array(repeating: [r, g, b, 255], count: n).flatMap { $0 } }
  func lum(_ t: StageTint) -> Double { func l(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }; return 0.2126 * l(t.red) + 0.7152 * l(t.green) + 0.0722 * l(t.blue) }
  let red = StageTint(pixels: px(200, 40, 30)), green = StageTint(pixels: px(20, 160, 90)), sand = StageTint(pixels: px(220, 170, 90)), grey = StageTint(pixels: px(128, 128, 128))
  print("   ", red, sand, grey)
  check("farba zostava", red.red > red.green && red.red > red.blue && green.green > green.red && sand.red > sand.green && sand.green > sand.blue)
  check("siva ostane siva", grey.red == grey.green && grey.green == grey.blue)
  let all = [red, green, sand, grey, StageTint(pixels: px(255, 255, 255)), StageTint(pixels: px(0, 0, 0)), StageTint(pixels: px(255, 255, 0)), StageTint(pixels: [])]
  check("biely text je citatelny vzdy", all.allSatisfy { 1.05 / (lum($0) + 0.05) > 12 })
  check("prazdny a cierny obrazok", StageTint(pixels: []) == .neutral && StageTint(pixels: px(0, 0, 0)) == .neutral)
  check("malo farby rozhodne nad vela sivej", { let m = StageTint(pixels: px(90, 90, 90, 200) + px(20, 60, 200, 40)); return m.blue > m.red * 1.3 }())
}

func pages() {
  func r(_ id: String) -> ResumeItem { ResumeItem(target: PlaybackTarget(metaId: id, type: "movie", name: id, poster: nil, videoId: id, season: nil, episode: nil), fraction: 0.5, remaining: 600) }
  func e(_ id: String) -> NewEpisodeItem { NewEpisodeItem(meta: MetaItem(id: id, type: "series", name: id), season: 2, episode: 5, videoIds: [id + ":2:5"], caption: "S2E5 · včera", released: "2026-12-24") }
  func d(_ id: String, _ sk: Bool = true) -> DubbedFilm { DubbedFilm(meta: MetaItem(id: id, type: "movie", name: id), caption: "", isSlovak: sk) }
  func t(_ id: Int) -> TMDBItem { item(#"{"id":\#(id),"title":"T\#(id)","poster_path":"/p.jpg"}"#) }
  TitleIDs.shared.remember(3, isMovie: true, imdb: "tt1")
  let l = StagePages.build(resume: [r("tt1"), r("tt2"), r("tt3")], episodes: [e("tt4"), e("tt5"), e("tt6"), e("tt7")], dubbed: [d("tt8"), d("tt2")], popular: [t(1), t(2), t(3), t(2)])
  print("   ", l.map(\.id))
  check("poradie stran", l.map(\.id) == ["tt1", "tt4", "tt5", "tt6", "tt8", "tt2", "tt3", "tt7", "movie-1", "movie-2"])
  check("kazdy titul raz", Set(l.map(\.id)).count == l.count)
  check("bez histórie su prve popularne", StagePages.build(resume: [], episodes: [], dubbed: [], popular: [t(1)]).map(\.id) == ["movie-1"] && StagePages.build(resume: [], episodes: [], dubbed: [], popular: []).isEmpty)
  check("texty stran", StageItem.episode(e("x")).headline == "Nová časť · S2E5" && StageItem.dubbed(d("x")).headline == "Pribudol slovenský dabing" && StageItem.dubbed(d("x", false)).headline == "Pribudol český dabing" && StageItem.film(t(9), isMovie: false).headline == "Populárny seriál")
  check("odstranit sa da len vlastne", StageItem.resume(r("a")).isRemovable && !StageItem.film(t(9), isMovie: true).isRemovable && StageItem.resume(r("a")).progress == 0.5 && StageItem.film(t(9), isMovie: true).progress == nil)
}

func pictures() {
  var i = StageInfo(wide: "/b.jpg", tall: "/t.jpg", imdb: "tt1")
  let t = StageTitle(item(#"{"id":5,"title":"T","poster_path":"/p.jpg","backdrop_path":"/z.jpg","genre_ids":[18],"vote_average":7.46,"vote_count":100,"release_date":"2020-01-01"}"#), isMovie: true)
  print("   ", t.pictures(i, for: .page).map(\.absoluteString))
  check("obrazky na sirku", t.pictures(i, for: .screen).map(\.absoluteString) == ["https://image.tmdb.org/t/p/w1920_and_h1080_multi_faces/b.jpg", "https://image.tmdb.org/t/p/w1280/b.jpg", "https://images.metahub.space/background/medium/tt1/img"] && t.pictures(i, for: .card).first?.absoluteString == "https://image.tmdb.org/t/p/w780/b.jpg")
  check("na vysku najprv bez napisov", t.pictures(i, for: .page).first?.absoluteString == "https://image.tmdb.org/t/p/w1280/t.jpg" && t.pictures(i, for: .page).count == 4)
  i = StageInfo(wide: "https://x.y/bg.jpg"); check("adresa z addonu", t.pictures(i, for: .screen).first?.absoluteString == "https://x.y/bg.jpg")
  check("bez obrazka", t.pictures(StageInfo(), for: .screen).isEmpty && t.poster(StageInfo())?.absoluteString == "https://image.tmdb.org/t/p/w780/p.jpg")
  check("udaje zo zoznamu hned", t.base.wide == "/z.jpg" && t.base.ratingText == "7,5" && t.base.line(isMovie: true) == "2020  ·  Dráma" && t.id == "movie-5")
  check("prazdna adresa", StageTitle(MetaItem(id: "tt9", type: "movie", name: "X", poster: "")).pictures(StageInfo(wide: ""), for: .card).map(\.absoluteString) == ["https://images.metahub.space/background/medium/tt9/img"])
}

@MainActor func store() async {
  let f = FileManager.default.temporaryDirectory.appendingPathComponent("stage-\(UUID().uuidString).json")
  let s = StageStore(file: f), addons = AddonStore()
  let m = StageTitle(item(#"{"id":603,"title":"Matrix zo zoznamu","poster_path":"/p.jpg","backdrop_path":"/z.jpg","genre_ids":[28]}"#), isMovie: true)
  check("pred odpovedou udaje zo zoznamu", s.entry(m).info(m).name == "Matrix zo zoznamu" && s.entry(m).info(m).wide == "/z.jpg")
  await s.load(m, addons: addons, credential: "k")
  var i = s.entry(m).info(m); print("   ", i)
  check("film podla TMDB ID", i.name == "Matrix" && i.runtime == 136 && i.genres == [28, 878] && i.overview == "Slovenský popis" && i.wide == "/b.jpg" && i.tall == "/cisty.jpg" && i.imdb == "tt0133093" && i.language == "en" && i.poster != nil)
  check("jedna otazka", await log() == ["/3/movie/603"])
  check("IMDb ID si pamata", TitleIDs.shared.imdb(603, isMovie: true) == "tt0133093")
  await s.load(m, addons: addons, credential: "k"); check("druhy raz bez otazky", await log().isEmpty)
  let h = StageTitle(MetaItem(id: "tt0133093", type: "movie", name: "The Matrix"))
  await s.load(h, addons: addons, credential: "k")
  check("ten isty film z historie bez otazky", await log().isEmpty && s.entry(h).info(h).name == "Matrix")
  let g = StageTitle(item(#"{"id":1399,"name":"Hra","poster_path":"/p.jpg"}"#), isMovie: false)
  await s.load(g, addons: addons, credential: "k"); i = s.entry(g).info(g)
  check("serial", i.name == "Hra o trůny" && i.seasons == 8 && i.wide == "/gb.jpg" && i.rating == nil && i.line(isMovie: false) == "2011  ·  8 sérií  ·  Sci-fi a fantasy, Dráma")
  let n = StageTitle(item(#"{"id":77,"title":"Bez ničoho","poster_path":"/p.jpg"}"#), isMovie: true)
  await s.load(n, addons: addons, credential: "k"); i = s.entry(n).info(n)
  check("film bez udajov", i.name == "Bez ničoho" && i.runtime == nil && i.rating == nil && i.imdb == nil && i.line(isMovie: true) == "" && n.pictures(i, for: .screen).isEmpty)
  await tell("down=1")
  let x = StageTitle(item(#"{"id":78,"title":"X","poster_path":"/p.jpg","backdrop_path":"/x.jpg"}"#), isMovie: true)
  await s.load(x, addons: addons, credential: "k"); check("vypadok nic nepokazi", s.entry(x).info(x).name == "X" && s.entry(x).loaded == nil)
  await tell("x=1"); _ = await log(); await s.load(x, addons: addons, credential: "k"); check("a skusi sa znova", await log() == ["/3/movie/78"])
  await s.load(x, addons: addons, credential: ""); check("bez kluca ziadna otazka", await log().isEmpty)
  try? await Task.sleep(nanoseconds: 2_400_000_000)
  let again = StageStore(file: f)
  check("po restarte hned", again.entry(m).info(m).name == "Matrix" && again.entry(g).info(g).seasons == 8)
  await again.load(m, addons: addons, credential: "k", now: Date().addingTimeInterval(8 * 86_400)); check("po tyzdni sa obnovi z pamate appky alebo znova", again.entry(m).loaded?.name == "Matrix")
}

genres(); texts(); source(); tint(); pages(); pictures(); await store()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)"); exit(bad == 0 ? 0 : 1)
