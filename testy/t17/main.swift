import Foundation
import FoundationNetworking
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool, _ x: Any = "") { print(c ? "ok  " : "FAIL", n, c ? "" : "\(x)"); if !c { bad += 1 } }
let port = CommandLine.arguments[1]
func http(_ p: String) async -> [String] { let (d, _) = try! await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)\(p)")!); return (try? JSONDecoder().decode([String].self, from: d)) ?? [] }
func film(_ id: String, _ n: String, _ y: Int?) -> PlaybackTarget { PlaybackTarget(metaId: id, type: "movie", name: n, poster: nil, videoId: id, season: nil, episode: nil, year: y) }
func judge(_ name: String, _ m: TitleMatcher, _ right: [String], unsure: [String] = [], other: [String] = [], unsureNot: [String] = []) {
  for f in unsureNot { check("\(name): \(f) nie je spravny", m.judge(f) != .right) }
  for (want, l) in [(TitleMatch.right, right), (.unsure, unsure), (.other, other)] { for f in l { let g = m.judge(f); check("\(name): \(f) = \(want)", g == want, g) } } }

// Poradie v sérii z názvov
func parts(_ i: Int, _ n: [String]) -> Set<String> { Set(TitleSeries.parts(of: i, in: n.map(TitleName.init)).map { String(decoding: $0.name, as: UTF8.self) + " \($0.number)/\($0.count)" }) }
let hp = ["Harry Potter a Kámen mudrců", "Harry Potter a Tajemná komnata", "Harry Potter a vězeň z Azkabanu", "Harry Potter a Ohnivý pohár", "Harry Potter a Fénixův řád", "Harry Potter a Princ dvojí krve", "Harry Potter a Relikvie smrti – část 1", "Harry Potter a Relikvie smrti – část 2"]
check("Harry Potter 2", parts(1, hp) == ["harrypotter 2/8"], parts(1, hp)); check("Harry Potter 8", parts(7, hp) == ["harrypotter 8/8"], parts(7, hp))
let ff = ["Rychle a zběsile", "Rychle a zběsile 2", "Rychle a zběsile: Tokijská jízda", "Rychlí a zběsilí", "Rychle a zběsile 5", "Rychle a zběsile 6"]
check("Tokijska jazda je 3", parts(2, ff) == ["rychlezbesile 3/6"], parts(2, ff)); check("Rychli a zbesili je 4", parts(3, ff) == ["rychlezbesile 4/6"], parts(3, ff)); check("s cislom v nazve netreba", parts(4, ff) == [], parts(4, ff))
let sw = ["Star Wars: Epizoda IV – Nová naděje", "Star Wars: Epizoda V – Impérium vrací úder", "Star Wars: Epizoda VI – Návrat Jediů", "Star Wars: Epizoda I – Skrytá hrozba", "Star Wars: Epizoda II – Klony útočí", "Star Wars: Epizoda III – Pomsta Sithů", "Star Wars: Síla se probouzí", "Star Wars: Poslední z Jediů"]
check("Star Wars maju vlastne cislovanie", parts(0, sw).isEmpty && parts(3, sw).isEmpty && parts(7, sw).isEmpty, parts(7, sw))
let mi = ["Mission: Impossible", "Mission: Impossible 2", "Mission: Impossible III", "Mission: Impossible - Ghost Protocol", "Mission: Impossible - Národ grázlů", "Mission: Impossible - Fallout", "Mission: Impossible Odplata – První část", "Mission: Impossible – Poslední zúčtování"]
check("Mission Impossible", parts(5, mi) == ["missionimpossible 6/8"] && parts(6, mi) == ["missionimpossible 7/8"] && parts(1, mi).isEmpty, parts(6, mi))
check("chybajuci nazov", TitleSeries.parts(of: 1, in: [TitleName("A b"), nil]).isEmpty && TitleSeries.parts(of: 0, in: [TitleName("Sam"), nil]).isEmpty)
for (n, w) in [("Toy Story 5", "Toy Story"), ("Dune: Part Two", "Dune"), ("Dune Part Two", "Dune"), ("Spider-Man: No Way Home", "Spider-Man"), ("Rocky V", "Rocky"), ("12 Monkeys", "12 Monkeys"), ("Blade Runner 2049", "Blade Runner 2049"), ("Kolja", "Kolja"), ("Se7en", "Se7en"), ("Star Trek II: The Wrath of Khan", "Star Trek"), ("Harry Potter a Relikvie smrti – část 2", "Harry Potter a Relikvie smrti"), ("Muž v černém", "Muž v černém"), ("V", "V")] { let g = TMDBClient.series(n); check("seria \(n)", g == w, g) }

// Proti umelému TMDB
let L = LocalTitles.shared
let m5 = await L.matcher(for: film("tt0000005", "Toy Story 5", 2026), credential: "k")
judge("TS5", m5, ["Toy.Story.5.2026.1080p.WEB-DL.mkv", "Toy Story 5 CZ dabing.mkv", "Příběh hraček 5 CZ dabing.mkv", "Toy Story 5 Pribeh hraciek SK dabing 1080p.mkv", "Toy Story 5 KINO CZ.mkv"],
  other: ["Toy Story 3 SK(1).avi", "Toy Story Prehistorický SK CZ.mkv".replacingOccurrences(of: "Prehistorický", with: "Prehistoricke hracky"), "Toy.Story.That.Time.Forgot.WEBRip.SK.mkv.mkv", "Toy Story 2 Příběh hraček [CZ EN 1080p].mkv", "Toy.Story.II.3D.SBS.1080p.CZ.mkv", "Toy Story CZ.avi", "Toy Story Pribeh hracek CZ.avi"])
judge("TS5 bez serie v nazve", m5, [], unsure: ["Pribeh hracek CZ.avi"])
let log1 = await http("/log"); check("otazky: find, detail, 2x kolekcia, 2x hladanie", log1.sorted() == ["/3/collection/100", "/3/collection/100", "/3/find/tt0000005", "/3/movie/5", "/3/search/movie?Toy Story", "/3/search/movie?Toy Story"], log1)
_ = await L.matcher(for: film("tt0000005", "Toy Story 5", 2026), credential: "k"); let log2 = await http("/log"); check("druhykrat bez otazok", log2.isEmpty, log2)
judge("TS1", await L.matcher(for: film("tt0000001", "Toy Story", 1995), credential: "k"), ["Toy Story CZ.avi", "Toy Story 1 CZ.avi", "Toy Story Pribeh hracek CZ dabing.avi"], other: ["Toy Story 2 Příběh hraček [CZ EN 1080p].mkv", "Toy Story 5 CZ.mkv", "Toy.Story.That.Time.Forgot.WEBRip.SK.mkv.mkv", "Toy Story of Terror CZ.avi"])
judge("Avatar 2", await L.matcher(for: film("tt0000012", "Avatar: The Way of Water", 2022), credential: "k"), ["Avatar 2 CZ dabing 1080p.mkv", "Avatar Cesta vody SK.mkv", "Avatar 2 Cesta vody CZ.mkv", "Avatar.The.Way.of.Water.2022.mkv"], other: ["Avatar CZ.avi", "Avatar 3 CZ.mkv", "Avatar Ohen a popel CZ.mkv", "Avatar 2009 CZ.avi", "Avatar 4 CZ.mkv"])
judge("Avatar 1", await L.matcher(for: film("tt0000011", "Avatar", 2009), credential: "k"), ["Avatar CZ.avi", "Avatar 1 CZ.mkv", "Avatar prodlouzena verze 1080p CZ.mkv"], other: ["Avatar 2 CZ.mkv", "Avatar Cesta vody CZ.mkv", "Avatar 3 Ohen a popel CZ.mkv"])
judge("No Way Home", await L.matcher(for: film("tt0000026", "Spider-Man: No Way Home", 2021), credential: "k"), ["Spiderman Bez domova CZ dabing.mkv", "Spider Man 3 Bez domova 2021 CZ.mkv", "Spider-Man.No.Way.Home.mkv"], other: ["Spiderman 3 CZ.avi", "Spider-Man 2 CZ.avi", "Spider-Man Daleko od domova CZ.mkv", "Spiderman CZ.avi", "Spider-Man Navrat domov SK.mkv"])
judge("Stratený svet", await L.matcher(for: film("tt0000032", "The Lost World: Jurassic Park", 1997), credential: "k"), ["Jursky park 2 CZ.avi", "Jursky park 2 Ztraceny svet CZ.avi", "Ztraceny svet Jursky park CZ.avi", "Jurassic.Park.II.1997.mkv", "Strateny svet Jursky park SK.avi"], other: ["Jursky park CZ.avi", "Jursky park 3 CZ.avi", "Jursky svet 2 CZ.mkv", "Jursky svet CZ.avi"])
judge("Zánik ríše", await L.matcher(for: film("tt0000035", "Jurassic World: Fallen Kingdom", 2018), credential: "k"), ["Jursky svet 2 CZ.mkv", "Jursky svet Zanik rise CZ.mkv", "Jurassic World 2 EN.mkv", "Jursky svet 2 Zanik rise.mkv"], other: ["Jursky svet 4 CZ.mkv", "Jursky svet CZ.mkv", "Jursky svet 3 CZ.mkv", "Jursky park 2 CZ.avi", "Jursky svet Nadvlada CZ.mkv"])
judge("Vetřelci", await L.matcher(for: film("tt0000042", "Aliens", 1986), credential: "k"), ["Vetrelci CZ.avi", "Vetrelec 2 CZ.avi", "Vetrelec 2 Vetrelci CZ.avi", "Aliens.1986.mkv"], other: ["Vetrelec CZ.avi", "Vetrelec 3 CZ.avi", "Vetrelec Vzkriseni CZ.avi"], unsureNot: ["Vetrelec Covenant CZ.mkv"])
judge("Vzkriesenie", await L.matcher(for: film("tt0000044", "Alien Resurrection", 1997), credential: "k"), ["Vetrelec 4 CZ.avi", "Vetrelec 4 Vzkriseni CZ.avi", "Votrelec Vzkriesenie SK.avi", "Vetrelec Vzkriseni CZ.avi"], other: ["Vetrelec CZ.avi", "Vetrelec 3 CZ.avi", "Vetrelci CZ.avi"])
judge("Duna 2", await L.matcher(for: film("tt0000053", "Dune: Part Two", 2024), credential: "k"), ["Duna 2 CZ dabing.mkv", "Duna Cast druha 2024 CZ.mkv", "Duna II CZ.mkv"], other: ["Duna CZ dabing.mkv", "Duna 2021 CZ.mkv"])
judge("Duna 1", await L.matcher(for: film("tt0000052", "Dune", 2021), credential: "k"), ["Duna 2021 CZ.mkv", "Duna 1 CZ.mkv"], unsure: ["Duna CZ dabing.mkv"], other: ["Duna 2 CZ.mkv", "Duna 1984 CZ.avi"])
judge("Kolja", await L.matcher(for: film("tt0000061", "Kolya", 1996), credential: "k"), ["Kolja CZ.avi", "Kolya 1996.mkv"], unsure: ["Neznamy film.avi"])
let twd = PlaybackTarget(metaId: "tt0000090", type: "series", name: "The Walking Dead", poster: nil, videoId: "tt0000090:1:1", season: 1, episode: 1, year: 2010)
judge("Živí mŕtvi", await L.matcher(for: twd, credential: "k"), ["Zivi mrtvi S01E01 CZ.avi", "The.Walking.Dead.S01E01.mkv"], other: ["Zivi mrtvi Pocatek konce S01E01 CZ.avi", "Fear.the.Walking.Dead.S01E01.mkv", "Zivi mrtvi S01E02.avi"])
let twd2 = await L.matcher(for: twd.moved(to: NextEpisode(videoId: "tt0000090:1:2", season: 1, episode: 2)), credential: "k"); judge("dalsia cast", twd2, ["Zivi mrtvi S01E02.avi"], other: ["Zivi mrtvi S01E01 CZ.avi"])

// Bez kľúča, bez odpovede, titul mimo IMDb
judge("bez kluca", await L.matcher(for: film("tt0000012", "Avatar: The Way of Water", 2022), credential: ""), ["Avatar.The.Way.of.Water.2022.mkv"], unsure: ["Avatar 2 CZ dabing 1080p.mkv"], other: ["Avatar 2009 CZ.avi"])
_ = await http("/set?down=collection")
judge("kolekcia nejde", await LocalTitles().matcher(for: film("tt0000012", "Avatar: The Way of Water", 2022), credential: "k"), ["Avatar Cesta vody SK.mkv", "Avatar 2 CZ.mkv"], other: ["Avatar 2009 CZ.avi"])
_ = await http("/set?down=.")
judge("TMDB nejde", await LocalTitles().matcher(for: film("tt0000005", "Toy Story 5", 2026), credential: "k"), ["Toy Story 5 CZ dabing.mkv"], other: ["Toy Story 3 SK(1).avi"])
_ = await http("/set?down="); _ = await http("/log")
judge("Sosac", TitleMatcher(film("sosac2_1:movies", "Příběh hraček 5 - (Toy Story 5) - CZ - (2026)", nil)), ["Toy Story 5 CZ.mkv", "Pribeh hracek 5 CZ.mkv", "Toy Story 2026 CZ.mkv"], unsure: ["Toy Story 5 1999.avi"], other: ["Toy Story 3 CZ.avi"])

// Kvalita
func q(_ n: String, _ gb: Double? = nil, ep: Bool = false) -> String { let s = VideoQuality.detect([n]); let e = s == 0 ? VideoQuality.estimate([n], size: gb.map { $0 * 1e9 }, isEpisode: ep) : s; return (s == 0 && e != 0 ? "asi " : "") + (VideoQuality.label(e) ?? (e > 3 ? "4K" : "?")) }
for (n, s, w) in [("Film 1080pHEVC CZ.mkv", nil, "Full HD"), ("Film 720pCZ.mkv", nil, "HD"), ("Film 2160pHDR.mkv", nil, "4K"), ("Film HD1080p.mkv", nil, "Full HD"), ("Film 1080p.avi", nil, "Full HD"), ("Film CZ.avi", 1.4, "asi SD"), ("Film BRRip XviD CZ.avi", 0.7, "asi SD"),
  ("Film BluRay x264 CZ.mkv", 8.7, "asi Full HD"), ("Film BluRay x264 CZ.mkv", 2.1, "asi HD"), ("Film.WEB-DL.CZ.mkv", nil, "asi HD"), ("Film HDTV CZ.mkv", 3.0, "asi HD"), ("Film WEBRip CZ.mkv", 0.28, "?"), ("Film CZ.mkv", 7.0, "asi Full HD"), ("Film CZ.mkv", 2.5, "asi HD"), ("Film CZ.mkv", 1.2, "?"), ("Film CZ.mkv", nil, "?"),
  ("Film TVRip CZ.mkv", 1.0, "asi SD"), ("Film Blu-Ray CZ.mkv", 5.0, "asi Full HD"), ("Film 480p WEB CZ.mkv", nil, "SD")] as [(String, Double?, String)] { let g = q(n, s); check("kvalita \(n) \(s ?? 0) = \(w)", g == w, g) }
check("cast serialu 2,4 GB", q("Serial S01E01 WEB-DL.mkv", 2.4, ep: true) == "asi Full HD" && q("Serial S01E01.mkv", 1.1, ep: true) == "asi HD" && q("Serial S01E01.avi", 0.35, ep: true) == "asi SD")

// Zoradenie: presne to, čo bolo na obrázku
struct F0 { let f: String; let gb: Double }
func stream(_ f: String, _ gb: Double) -> StreamItem { try! JSONDecoder().decode(StreamItem.self, from: JSONSerialization.data(withJSONObject: ["name": "Webshare ✅", "description": "\(f)\n👍 0 👎 0\n💾 \(gb < 1 ? "\(Int(gb * 1000)) MB" : "\(gb) GB")\nLikely title match (based on filename)", "url": "http://x/\(abs(f.hashValue))", "behaviorHints": ["filename": f]])) }
func addon(_ n: String) -> InstalledAddon { InstalledAddon(manifestURL: URL(string: "http://a/\(n)/manifest.json")!, manifest: try! JSONDecoder().decode(AddonManifest.self, from: Data("{\"id\":\"\(n)\",\"name\":\"\(n)\",\"resources\":[\"stream\"]}".utf8))) }
func ranked(_ l: [(String, Double)], _ m: TitleMatcher?) -> RankedStreams { RankedStreams.build(from: [StreamGroup(addon: addon("Webshare"), streams: l.map { stream($0.0, $0.1) })], for: m) }
let shot: [(String, Double)] = [("Toy Story 3 SK(1).avi", 1.4), ("Toy.Story.That.Time.Forgot.WEBRip.SK.mkv.mkv", 0.277), ("Toy Story 2 Příběh hraček [CZ EN 1080p].mkv", 6.1), ("Toy.Story.II.3D.SBS.1080p.CZ.mkv", 8.0)]
let a = ranked(shot, m5); check("obrazok: ziadny spravny, vsetky skryte", a.items.isEmpty && a.unsure.isEmpty && a.others.count == 4 && a.pick(like: nil) == nil && a.pool.isEmpty && !a.hasCloseMatch(to: nil), a.others.map(\.originalText))
let b = ranked(shot + [("Toy Story 5 2026 CZ dabing.mkv", 2.6), ("Toy Story 5 2026 1080p EN.mkv", 5), ("Toy.Story.5.2026.1080p.WEB-DL.CZ.mkv", 6), ("Toy Story 5 CZ.avi", 1.3), ("Hracky 5 SK 1080p.mkv", 5), ("Toy Story 5 2026 4K CZ.mkv", 12), ("Toy Story 3 4K.mkv", 15), ("Toy Story 5 CAM CZ.mkv", 1.5)], m5)
func files(_ l: [RankedStream]) -> [String] { l.map { $0.stream.fileName! } }
check("spravne: CZ Full HD, CZ asi HD, EN, kino", files(b.items) == ["Toy.Story.5.2026.1080p.WEB-DL.CZ.mkv", "Toy Story 5 2026 CZ dabing.mkv", "Toy Story 5 2026 1080p EN.mkv", "Toy Story 5 CAM CZ.mkv"], files(b.items))
check("popis odhadu", b.items.count > 1 && b.items[1].summary == "asi HD · 2,6 GB" && b.items[0].summary == "Full HD · 6,0 GB", b.items.map(\.summary))
check("neisty zvlast, SD skryte, 4K len spravny", files(b.unsure) == ["Hracky 5 SK 1080p.mkv"] && files(b.hiddenSD) == ["Toy Story 5 CZ.avi"] && b.hiddenTooBig == 1, (files(b.unsure), files(b.hiddenSD), b.hiddenTooBig))
check("samo len spravny", b.pick(like: nil)?.stream.fileName == "Toy.Story.5.2026.1080p.WEB-DL.CZ.mkv")
check("nahrady len spravne", files(b.pool).count == 4 && !files(b.pool).contains { $0.hasPrefix("Hracky") || $0.contains("Story 3") } && b.pool(for: .unsure).count == 5 && b.pool(for: .other).isEmpty)
let hint = SourceHint(addon: "Webshare", lang: 0, quality: 1, label: "Toy Story 3 SK(1).avi"); check("co si uz vybral, plati", b.pick(like: hint)?.stream.fileName == "Toy Story 3 SK(1).avi" && b.hasCloseMatch(to: hint))
check("podobny jazyk vyberie zo spravnych", b.pick(like: SourceHint(addon: "Webshare", lang: 0, quality: 3, label: "iny"))?.match == .right)
let un = ranked([("Hracky 5 SK 1080p.mkv", 5), ("Hracky.avi", 1)], m5); check("neisty film sa nespusti sam", un.items.isEmpty && un.pick(like: nil) == nil && un.unsure.count == 1)
let se = ranked([("Neznamy nazov S01E01 CZ 1080p.mkv", 2)], await L.matcher(for: twd, credential: "k")); check("neista cast serialu sa spusti", se.unsure.count == 1 && se.pick(like: nil) != nil && se.pool.isEmpty && se.pool(for: .unsure).count == 1)
let tiny = ranked([("Toy Story 5 CZ 1080p.mp4", 0.045), ("Toy Story 5 trailer CZ 1080p.mp4", 0.9)], m5); check("45 MB nie je cely film", files(tiny.unsure) == ["Toy Story 5 CZ 1080p.mp4"] && tiny.items.count == 1 && tiny.pick(like: nil)?.size == 0.9e9, files(tiny.items))
let old = ranked(shot, nil); check("bez porovnania ako predtym", old.others.isEmpty && old.items.count == 3 && old.hiddenSD.count == 1, files(old.items))
let sos = RankedStreams.build(from: [StreamGroup(addon: addon("SosacTV2"), streams: [try! JSONDecoder().decode(StreamItem.self, from: Data(#"{"title":"CZ - HD - subtitles : CZ","url":"http://x/abc.mp4?p=1"}"#.utf8))])], for: m5); check("Sosac bez nazvu suboru = spravny", sos.items.count == 1)
check("presny pred odhadom", files(ranked([("Toy Story 5 BluRay CZ.mkv", 7), ("Toy Story 5 1080p CZ.mkv", 7)], m5).items) == ["Toy Story 5 1080p CZ.mkv", "Toy Story 5 BluRay CZ.mkv"])

// Rýchlosť: 200 súborov
let many = (0..<200).map { i in ("Toy.Story.Neznamy.\(i).2026.1080p.WEB-DL.CZ.DDP5.1.H.264-GROUP.mkv", 4.0) }; let t0 = Date(); _ = ranked(many, m5); print(String(format: "200 suborov: %.0f ms", Date().timeIntervalSince(t0) * 1000))
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
exit(bad == 0 ? 0 : 1)
