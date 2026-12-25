import Foundation
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
for (s, v) in [("Film DDP5.1 H.264", "5.1"), ("5.1 GB SK 1080p", nil), ("SK 5.1 4.2 GB", "5.1"), ("DTS-HD MA 7 1", "7.1"), ("DTS-HD.MA.7.1", "7.1"), ("AAC2.0 WEB", "stereo"), ("Ra One 2.0 1080p", nil), ("15.1 GB", nil), ("TrueHD Atmos 7.1", "Atmos"), ("AC3 5.1GB", nil), ("EAC3 5.1", "5.1"), ("Movie 2015.1080p", nil), ("8,45.1", nil), ("H.265.1080p", nil), ("E-AC-3 5.1", "5.1"), ("S01E05.1080p", nil)] as [(String, String?)] {
  let r = AudioFormat.detect([s]); check("zvuk \(s) → \(r ?? "-")", r == v) }
for (s, v) in [("EN - HD - subtitles : CZ", [StreamLang.cz]), ("CZ titulky", [.cz]), ("sk tit, cz tit", [.sk, .cz]), ("SK dabing 1080p", []), ("Film EN subs", [])] as [(String, [StreamLang])] {
  check("titulky \(s)", LangDetector.subtitleLanguages([s]) == v) }
func st(_ j: String) -> StreamItem { try! JSONDecoder().decode(StreamItem.self, from: Data(j.utf8)) }
let man = try! JSONDecoder().decode(AddonManifest.self, from: Data(#"{"id":"a","name":"Webshare","resources":["stream"]}"#.utf8))
let r = RankedStreams.build(from: [StreamGroup(addon: InstalledAddon(manifestURL: URL(string:"http://a/manifest.json")!, manifest: man), streams: [
 st(#"{"name":"WS","title":"Film.2020.1080p.CZ.DDP5.1.mkv\n💾 8.4 GB \n","url":"http://x/a"}"#), st(#"{"title":"EN - HD - subtitles : CZ","url":"http://x/b"}"#), st(#"{"name":"EN film","url":"http://x/c"}"#)])])
for i in r.items { print("   ", i.lang.badge, "|", i.summary, "|", i.originalText) }
check("riadky", r.items.map(\.summary) == ["Full HD · 8,4 GB · 5.1", "HD · titulky CZ", "Neuvedená kvalita"] && r.items[0].originalText == "Film.2020.1080p.CZ.DDP5.1.mkv · 💾 8.4 GB")

func dec<T: Decodable>(_ t: T.Type, _ j: String) -> T { try! JSONDecoder().decode(t, from: Data(j.utf8)) }
let mc = dec(TMDBCredits.self, #"{"cast":[{"id":1,"name":"A","character":"Cobb","profile_path":"/a.jpg","order":0},{"id":2,"name":"B","character":""},{"bad":1},{"id":3,"name":"Rez","character":"X"}],"crew":[{"id":3,"name":"Rez","job":"Director","profile_path":null},{"id":4,"name":"P","job":"Producer"}]}"#)
let ppl = People.merge(makers: mc.crew!.compactMap(\.value).filter { $0.job == "Director" }, label: "Réžia", cast: mc.cast!.compactMap(\.value))
check("ludia pri filme", ppl.map(\.name) == ["Rez","A","B"] && ppl.map(\.role) == ["Réžia","Cobb",nil] && ppl[1].photoURL == "https://image.tmdb.org/t/p/w185/a.jpg")
let tv = dec(TMDBSeriesPeople.self, #"{"created_by":[{"id":9,"name":"T","profile_path":null}],"aggregate_credits":{"cast":[{"id":5,"name":"H","roles":[{"character":"Walter"}],"profile_path":null}],"crew":[{"id":7,"name":"Z","jobs":[{"job":"Director"}]}]}}"#)
let tp = People.merge(makers: tv.createdBy!.compactMap(\.value), label: "Tvorca seriálu", cast: tv.aggregateCredits!.cast!.compactMap(\.value))
check("ludia pri seriali", tp.map(\.role) == ["Tvorca seriálu","Walter"])
let pc = dec(TMDBPersonCredits.self, #"{"cast":[{"id":10,"media_type":"movie","title":"Velky","poster_path":"/p","vote_count":900,"release_date":"2010-07-15","character":"Cobb"},{"id":10,"media_type":"tv","name":"Serial","poster_path":"/p","vote_count":950,"first_air_date":"2015-01-01","character":"Joe","episode_count":10},{"id":11,"media_type":"tv","name":"Host","poster_path":"/p","vote_count":9999,"character":"Guest","episode_count":1},{"id":12,"media_type":"tv","name":"Talk","poster_path":"/p","vote_count":9999,"genre_ids":[10767],"character":"Z","episode_count":8},{"id":13,"media_type":"movie","title":"Dok","poster_path":"/p","vote_count":9999,"character":"Self (archive)"},{"id":14,"media_type":"movie","title":"Bez plagatu","vote_count":9999,"character":"Q"},{"id":15,"media_type":"movie","title":"Reziroval","poster_path":"/p","vote_count":100,"character":"Y"}],"crew":[{"id":15,"media_type":"movie","title":"Reziroval","poster_path":"/p","vote_count":100,"job":"Director","release_date":""},{"id":16,"media_type":"movie","title":"Prod","poster_path":"/p","vote_count":5000,"job":"Producer"}]}"#)
let ti = People.titles(cast: pc.cast!.compactMap(\.value), crew: pc.crew!.compactMap(\.value))
print("   ", ti.map { "\($0.item.displayName) [\($0.caption ?? "")]" })
check("filmografia", ti.map(\.item.displayName) == ["Serial","Velky","Reziroval"] && ti[1].caption == "2010 · Cobb" && ti[2].caption == "réžia" && Set(ti.map(\.id)).count == 3)
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
