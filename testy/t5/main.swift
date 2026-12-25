import Foundation
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
func at(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
let now = at("2026-12-24T18:00:00Z")

// Kalendár + nové časti
func v(_ s: Int, _ e: Int, _ d: String?) -> Video { Video(id: "tt1:\(s):\(e)", season: s, episode: e, released: d.map { $0 + "T02:00:00.000Z" }) }
let from = NewEpisodes.windowStart(now: now), to = NewEpisodes.windowEnd(now: now)
let a = NewEpisodes.episodes(in: [v(1,1,"2020-01-01"),v(2,4,"2026-12-23"),v(2,3,"2026-12-16"),v(2,5,"2026-12-24"),v(2,6,"2026-12-25"),v(2,7,"2027-01-01"),v(0,1,"2026-12-26"),v(2,9,"2027-09-01"),v(2,8,nil)], from: from, to: to)
check("okno -21 az +90 dni", a.map(\.episode) == [3,4,5,6,7])
let b = NewEpisodes.episodes(in: (1...8).map { v(3,$0,"2026-12-25") }, from: from, to: to)
let news = [SeriesNews(seriesId: "tt1", name: "Beta", poster: nil, episodes: a), SeriesNews(seriesId: "tt2", name: "Alfa", poster: nil, episodes: b)]
let cal = NewEpisodes.calendar(from: news, now: now)
for d in cal { print("   ", d.title, d.entries.map { $0.meta.name + " " + $0.episodes }) }
check("kalendar", cal.map(\.day) == ["2026-12-24","2026-12-25","2027-01-01"] && cal[1].entries.map(\.episodes) == ["S3E1–E8","S2E6"] && cal[1].entries.map(\.episode) == [1, 6])
check("limit kalendara", NewEpisodes.calendar(from: news, now: now, limit: 2).flatMap(\.entries).count == 2)
let it = NewEpisodes.items(from: news, watched: [], offered: [], now: now)
check("nove casti bez buducich", it.count == 1 && it[0].caption == "3 nové časti")
check("zajtra sa z kalendara stane nova cast", NewEpisodes.items(from: news, watched: [], offered: [], now: at("2026-12-25T10:00:00Z")).map(\.caption).sorted() == ["4 nové časti","8 nových častí"])

// Časovač
@MainActor func timer() {
  let s = SleepTimer(); s.set(.minutes(30), now: now)
  check("zostava", s.remaining(now: now) == "30 min" && s.remaining(now: now.addingTimeInterval(29.5*60)) == "1 min")
  check("ticho", s.check(now: now.addingTimeInterval(60)) == nil)
  check("upozornenie raz", s.check(now: now.addingTimeInterval(29.2*60)) == .warning && s.check(now: now.addingTimeInterval(29.3*60)) == nil)
  check("stop a vypnutie", s.check(now: now.addingTimeInterval(1801)) == .stop && s.choice == nil && s.check(now: now.addingTimeInterval(1802)) == nil)
  s.set(.endOfEpisode); check("po casti", s.check(now: now) == nil && s.remaining() == "po časti")
  s.set(nil); check("vypnuty", s.remaining() == nil)
  check("film nema koniec casti", !SleepTimer.options(series: false).contains(.endOfEpisode))
}
timer()

// Odporúčania
func p(_ id: String, _ name: String, _ frac: Double, _ ago: Double, type: String = "movie", year: Int? = nil, dismissed: Bool? = nil) -> WatchProgress {
  WatchProgress(videoId: id + (type == "series" ? ":1:1" : ""), metaId: id, type: type, name: name, poster: nil, position: frac*100, duration: 100, updated: now.addingTimeInterval(-ago), season: nil, episode: nil, year: year, dismissed: dismissed) }
let prog = [p("tt1","Dune",0.97,10,year:2021), p("tt2","Zacaty",0.31,5), p("tt3","Dark",0.99,20,type:"series"), p("tt4","Odlozeny",0.7,1,dismissed:true), p("sosac1","Bez IMDb",1,2), p("tt5","Arrival",0.8,30), p("tt6","Stary",1,99)]
let films = Recommendations.recent(prog, movies: true, now: now)
check("posledne filmy: dopozerane aj rozpozerane, odlozeny nie", films.map(\.name) == ["Bez IMDb","Zacaty","Dune","Arrival","Stary"] && films.map(\.unfinished) == [false,true,false,true,false])
check("serialy zvlast", Recommendations.recent(prog, movies: false, now: now).map(\.name) == ["Dark"])
func t(_ i: Int, _ n: String, _ o: String? = nil, _ y: Int? = nil, movie: Bool = true) -> RecommendedTitle { RecommendedTitle(tmdbID: i, isMovie: movie, title: n, originalTitle: o, poster: nil, year: y) }
let known = KnownTitles(ids: [], progress: prog, watchlist: [MetaItem(id:"tt9",type:"movie",name:"V zozname")])
let vis = [t(1,"Duna","Dune",2021), t(2,"Duna","Dune",1984), t(3,"Prichádzajú","Arrival",2016), t(4,"Tma","Dark",2017,movie:false), t(5,"Nove"), t(6,"V zozname")].filter { !known.contains($0) }
check("bez videnych, povodna Duna 1984 ostane", vis.map(\.tmdbID) == [2,5])

// Stav addonov
@MainActor func health() async {
  let port = Int(CommandLine.arguments[1])!
  func addon(_ n: String, _ res: String = "stream", port q: Int? = nil) -> InstalledAddon { InstalledAddon(manifestURL: URL(string:"http://127.0.0.1:\(q ?? port)/\(n)/manifest.json")!, manifest: try! JSONDecoder().decode(AddonManifest.self, from: Data(#"{"id":"\#(n)","name":"\#(n)","types":["movie"],"idPrefixes":["tt"],"resources":["\#(res)"]}"#.utf8))) }
  for (n, res, lvl) in [("ok","stream",AddonStatus.Level.ok),("forb","stream",.problem),("down","stream",.problem),("empty","stream",.warning),("strm500","stream",.problem),("html","meta",.problem),("okmeta","meta",.ok)] {
    let s = await AddonHealth.check(addon(n, res)); check("\(n): \(s.text)", s.level == lvl) }
  let off = await AddonHealth.check(addon("x", "stream", port: 9)); check("vypnuty: \(off.text)", off.level == .problem)
}
await health()
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
