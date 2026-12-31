import Foundation
import FoundationNetworking
// Vypíše výsledky pravidiel appky pre všetky zaznamenané názvy, aby sa s nimi dal porovnať web.
let dir = CommandLine.arguments[1]
struct File: Codable { let name: String; let size: Double?; let duration: Double? }
struct Other: Encodable { let names: [String]; let year: Int; let votes: Int; init(_ n: [String], _ y: Int, _ v: Int) { names = n; year = y; votes = v } }
struct SE: Encodable { let s: Int; let e: Int; init(_ a: Int, _ b: Int) { s = a; e = b } }
struct Film: Encodable { let names: [String]; let year: Int; let runtime: Int?; var series: [[String]] = []; var at = 0; var others: [Other] = []; var se: SE? }
let films: [String: Film] = [
 "Matrix": Film(names: ["Matrix", "The Matrix"], year: 1999, runtime: 136, series: [["Matrix", "Matrix Reloaded", "Matrix Revolutions", "Matrix Resurrections"], ["The Matrix", "The Matrix Reloaded", "The Matrix Revolutions", "The Matrix Resurrections"]], others: [Other(["Matrix Reloaded", "The Matrix Reloaded"], 2003, 11000), Other(["Matrix Revolutions", "The Matrix Revolutions"], 2003, 10000), Other(["Matrix Resurrections", "The Matrix Resurrections"], 2021, 6000), Other(["Animatrix", "The Animatrix"], 2003, 1500)]),
 "Dve veze": Film(names: ["Pán prstenů: Dvě věže", "Pán prsteňov: Dve veže", "The Lord of the Rings: The Two Towers"], year: 2002, runtime: 179, series: [["Pán prstenů: Společenstvo Prstenu", "Pán prstenů: Dvě věže", "Pán prstenů: Návrat krále"], ["The Lord of the Rings: The Fellowship of the Ring", "The Lord of the Rings: The Two Towers", "The Lord of the Rings: The Return of the King"]], at: 1, others: [Other(["Pán prstenů: Společenstvo Prstenu", "Pán prsteňov: Spoločenstvo prsteňa", "The Lord of the Rings: The Fellowship of the Ring"], 2001, 20000), Other(["Pán prstenů: Návrat krále", "Pán prsteňov: Návrat kráľa", "The Lord of the Rings: The Return of the King"], 2003, 20000), Other(["Pán prstenů", "The Lord of the Rings"], 1978, 700)]),
 "Duna": Film(names: ["Duna", "Dune"], year: 2021, runtime: 155, series: [["Duna", "Duna: Část druhá"], ["Dune", "Dune: Part Two"]], others: [Other(["Duna", "Dune"], 1984, 3000), Other(["Duna: Část druhá", "Duna: Časť druhá", "Dune: Part Two"], 2024, 6000), Other(["Jodorowsky's Dune"], 2013, 500)]),
 "Kolja": Film(names: ["Kolja", "Kolya"], year: 1996, runtime: 105),
 "Spider-Man Bez domova": Film(names: ["Spider-Man: Bez domova", "Spider-Man: No Way Home"], year: 2021, runtime: 148, series: [["Spider-Man: Homecoming", "Spider-Man: Daleko od domova", "Spider-Man: Bez domova"], ["Spider-Man: Homecoming", "Spider-Man: Far From Home", "Spider-Man: No Way Home"]], at: 2, others: [Other(["Spider-Man: Homecoming", "Spider-Man: Návrat domov"], 2017, 20000), Other(["Spider-Man: Daleko od domova", "Spider-Man: Ďaleko od domova", "Spider-Man: Far From Home"], 2019, 15000), Other(["Spider-Man"], 2002, 18000), Other(["Spider-Man 2"], 2004, 14000), Other(["Spider-Man 3"], 2007, 13000), Other(["Spider-Man: Paralelní světy", "Spider-Man: Into the Spider-Verse"], 2018, 15000), Other(["Spider-Man: Napříč paralelními světy", "Spider-Man: Across the Spider-Verse"], 2023, 7000), Other(["Amazing Spider-Man", "The Amazing Spider-Man"], 2012, 16000)]),
 "Dannyho partaci": Film(names: ["Dannyho parťáci", "Dannyho jedenástka", "Ocean's Eleven"], year: 2001, runtime: 116, series: [["Dannyho parťáci", "Dannyho parťáci 2", "Dannyho parťáci 3"], ["Ocean's Eleven", "Ocean's Twelve", "Ocean's Thirteen"]], others: [Other(["Dannyho parťáci 2", "Dannyho dvanástka", "Ocean's Twelve"], 2004, 7000), Other(["Dannyho parťáci 3", "Dannyho trinástka", "Ocean's Thirteen"], 2007, 6000), Other(["Dannyho jedenáctka", "Ocean's Eleven"], 1960, 300)]),
 "Vzhuru do oblak": Film(names: ["Vzhůru do oblak", "Hore", "Up"], year: 2009, runtime: 96, others: [Other(["Lítám v tom", "Lietam v tom", "Up in the Air"], 2009, 3500)]),
 "To": Film(names: ["To", "It"], year: 2017, runtime: 135, series: [["To", "To Kapitola 2"], ["It", "It Chapter Two"]], others: [Other(["To Kapitola 2", "To: Kapitola 2", "It Chapter Two"], 2019, 8000), Other(["To", "It"], 1990, 1500), Other(["Neutečeš", "It Follows"], 2014, 6000)]),
 "Toy Story 5": Film(names: ["Toy Story 5: Příběh hraček", "Toy Story 5: Príbeh hračiek", "Toy Story 5"], year: 2026, runtime: 102, series: [["Toy Story: Příběh hraček", "Toy Story 2: Příběh hraček", "Toy Story 3: Příběh hraček", "Toy Story 4: Příběh hraček", "Toy Story 5: Příběh hraček"], ["Toy Story", "Toy Story 2", "Toy Story 3", "Toy Story 4", "Toy Story 5"]], at: 4, others: [Other(["Toy Story: Příběh hraček", "Toy Story"], 1995, 18000), Other(["Toy Story 2: Příběh hraček", "Toy Story 2"], 1999, 13000), Other(["Toy Story 3: Příběh hraček", "Toy Story 3"], 2010, 14000), Other(["Toy Story 4: Příběh hraček", "Toy Story 4"], 2019, 9000)]),
 "Perinbaba": Film(names: ["Paní Zima", "Perinbaba"], year: 1985, runtime: 93, others: [Other(["Perinbaba a dva svety", "Peřinbaba a dva světy"], 2023, 12)]),
 "Joker": Film(names: ["Joker"], year: 2019, runtime: 122, series: [["Joker", "Joker: Folie à Deux"]], others: [Other(["Joker: Folie à Deux"], 2024, 3000)]),
 "300": Film(names: ["300: Bitva u Thermopyl", "300"], year: 2006, runtime: 117, series: [["300: Bitva u Thermopyl", "300: Vzestup říše"], ["300", "300: Rise of an Empire"]], others: [Other(["300: Vzestup říše", "300: Vzostup impéria", "300: Rise of an Empire"], 2014, 6000), Other(["Bitva u Thermopyl", "The 300 Spartans"], 1962, 120)]),
 "Sam doma": Film(names: ["Sám doma", "Home Alone"], year: 1990, runtime: 103, series: [["Sám doma", "Sám doma 2: Ztracen v New Yorku", "Sám doma 3", "Sám doma 4", "Sám doma 5"], ["Home Alone", "Home Alone 2: Lost in New York", "Home Alone 3", "Home Alone 4", "Home Alone: The Holiday Heist"]], others: [Other(["Sám doma 2: Ztracen v New Yorku", "Sám doma 2: Stratený v New Yorku", "Home Alone 2: Lost in New York"], 1992, 9000), Other(["Sám doma 3", "Home Alone 3"], 1997, 2000), Other(["Sám doma 4", "Home Alone 4"], 2002, 1100), Other(["Sám doma 5", "Home Alone: The Holiday Heist"], 2012, 600)]),
 "F1": Film(names: ["F1"], year: 2025, runtime: 155),
 "Avatar 2": Film(names: ["Avatar: Cesta vody", "Avatar: The Way of Water"], year: 2022, runtime: 192, series: [["Avatar", "Avatar: Cesta vody", "Avatar: Oheň a popel"], ["Avatar", "Avatar: The Way of Water", "Avatar: Fire and Ash"]], at: 1, others: [Other(["Avatar"], 2009, 30000), Other(["Avatar: Oheň a popel", "Avatar: Oheň a popol", "Avatar: Fire and Ash"], 2025, 2000)]),
 "Oppenheimer": Film(names: ["Oppenheimer"], year: 2023, runtime: 181, others: [Other(["Oppenheimer: The Real Story"], 2023, 30)]),
 "S Rod draka": Film(names: ["Rod draka", "House of the Dragon"], year: 2022, runtime: nil, se: SE(1, 2)),
 "S Hra o truny": Film(names: ["Hra o trůny", "Hra o tróny", "Game of Thrones"], year: 2011, runtime: nil, se: SE(1, 2)),
 "S Pratele": Film(names: ["Přátelé", "Priatelia", "Friends"], year: 1994, runtime: nil, se: SE(2, 5)),
 "S Chirurgove": Film(names: ["Chirurgové", "Klinika Grace", "Grey's Anatomy"], year: 2005, runtime: nil, se: SE(20, 3)),
 "S Simpsonovi": Film(names: ["Simpsonovi", "Simpsonovci", "The Simpsons"], year: 1989, runtime: nil, se: SE(5, 3)),
 "S Wednesday": Film(names: ["Wednesday"], year: 2022, runtime: nil, se: SE(2, 1)),
 "S Last of Us": Film(names: ["The Last of Us"], year: 2023, runtime: nil, se: SE(1, 3)),
]
let files = try! JSONDecoder().decode([File].self, from: Data(contentsOf: URL(fileURLWithPath: dir + "/subory.json")))
var out: [[Any]] = []
for f in files {
  let p = [f.name]
  let q = VideoQuality.detect(p)
  out.append([LangDetector.classify(p, addonName: "x").rawValue, LangDetector.classify(p, addonName: "Sosáč").rawValue, LangDetector.subtitleLanguages(p).map(\.rawValue),
              LangDetector.classifyTrack(f.name)?.rawValue ?? -1, q, VideoQuality.estimate(p, size: f.size, isEpisode: false), VideoQuality.estimate(p, size: f.size, isEpisode: true),
              VideoQuality.size(in: p).map { Int($0) } ?? -1, VideoQuality.isTooBig(size: nil, parts: p), CinemaRecording.detect(p), AudioFormat.detect(p) ?? ""])
}
var judged: [String: [[Int]]] = [:]
for (key, f) in films {
  let parts = Array(Set(f.series.flatMap { TitleSeries.parts(of: f.at, in: $0.map(TitleName.init)) }))
  let m = TitleMatcher(wanted: KnownTitle(names: f.names, years: [f.year], votes: 10000, parts: parts, season: f.se?.s),
                       others: f.others.map { KnownTitle(names: $0.names, years: [$0.year], votes: $0.votes) }, isSeries: f.se != nil, season: f.se?.s, episode: f.se?.e, runtime: f.runtime)
  judged[key] = files.map { [m.judge($0.name, size: $0.size).rawValue, m.judge($0.name, size: $0.size, duration: $0.duration).rawValue, m.mentions($0.name) ? 1 : 0] }
}
let d = try! JSONSerialization.data(withJSONObject: ["files": out, "judged": judged])
try! d.write(to: URL(fileURLWithPath: dir + "/swift.json"))
print("ok", files.count, films.count)

// Poradie zdrojov s nameranou rýchlosťou aj bez nej: náhodné, ale stále rovnaké zoznamy.
var seed: UInt64 = 7
func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
struct Case: Encodable { let groups: [[[String]]]; let speeds: [String: Double]?; let series: Bool; let hint: [String]?; let items: [String]; let sd: [String]; let pick: String; let close: Bool }
let langs = ["SK dabing", "CZ dabing", "EN", ""], kinds = ["1080p", "720p", "480p", "", "CAM"]
var cases: [Case] = []
for c in 0..<400 {
  let series = c % 4 == 3, tag = series ? "Serial S01E02" : "Film 2020"
  let groups: [[[String]]] = (0..<3).map { g in (0..<random(7)).map { i in ["\(tag) \(langs[random(4)]) \(kinds[random(5)]) \(g)\(i).mkv", String((random(180) + 2) * (series ? 20_000_000 : 100_000_000))] } }
  let speeds: [String: Double]? = c % 5 == 0 ? nil : Dictionary(uniqueKeysWithValues: (0..<3).filter { _ in random(4) > 0 }.map { ("A\($0)", Double(random(40) + 1) * 1e6) })
  let list = groups.enumerated().map { g, files in StreamGroup(addon: InstalledAddon(manifestURL: URL(string: "http://x/\(g)")!, manifest: try! JSONDecoder().decode(AddonManifest.self, from: Data(#"{"id":"a\#(g)","name":"A\#(g)","version":"1","resources":["stream"],"types":["movie","series"],"catalogs":[]}"#.utf8))),
    streams: files.map { f in try! JSONDecoder().decode(StreamItem.self, from: Data(#"{"url":"http://x/v.mkv","behaviorHints":{"filename":"\#(f[0])","videoSize":\#(f[1])}}"#.utf8)) }) }
  let t = series ? TitleMatcher(wanted: KnownTitle(names: ["Serial"], years: [2020], votes: 1, parts: [], season: 1), others: [], isSeries: true, season: 1, episode: 2, runtime: nil) : TitleMatcher(wanted: KnownTitle(names: ["Film"], years: [2020], votes: 1, parts: [], season: nil), others: [], isSeries: false, season: nil, episode: nil, runtime: nil)
  let r = RankedStreams.build(from: list, for: t, speed: speeds.map { ConnectionSpeed(sources: $0) })
  let h: SourceHint? = c % 3 == 0 ? nil : SourceHint(addon: "A\(random(3))", lang: random(3), quality: [VideoQuality.fullHD, VideoQuality.hd][random(2)], label: "")
  func name(_ s: RankedStream?) -> String { s.map { ($0.stream.behaviorHints?.filename ?? "") + ($0.isHeavy ? "!" : "") } ?? "" }
  cases.append(Case(groups: groups, speeds: speeds, series: series, hint: h.map { [$0.addon, String($0.lang), String($0.quality)] }, items: r.items.map(name), sd: r.hiddenSD.map(name), pick: name(r.pick(like: h)), close: r.hasCloseMatch(to: h)))
}
try! JSONEncoder().encode(cases).write(to: URL(fileURLWithPath: dir + "/poradie.json"))
print("poradie", cases.count, "tazkych", cases.flatMap(\.items).filter { $0.hasSuffix("!") }.count, "z", cases.flatMap(\.items).count)

// Vstavaný Webshare a addon, ktorý nájde tie isté súbory: zdvojené, údaje zo samotného videa a pokračovanie rozpozeraného.
struct Known: Encodable { let lang: Int?; let quality: Int?; let duration: Double? }
struct Own: Encodable { let addon: [[String]]; let other: [[String]]; let own: [[String]]; let known: [Known]; let speeds: [String: Double]?; let hint: [String]?; let items: [String]; let unsure: [String]; let others: [String]; let copies: [String]; let pool: [String]; let pick: String; let close: Bool; let hidden: [Int] }
let names3 = ["Film 2020 CZ 1080p", "Film 2020 1080p", "Film 2020", "Film 2020 EN 720p", "Film 2020 SK dabing", "Film 2 2022 CZ 1080p", "Film CZ dvd", "Film 2020 GER 1080p", "Film 2020 CZ 2160p", "film 2020 cz 1080P"]
var owns: [Own] = []
for c in 0..<300 {
  func files(_ n: Int, _ tail: String) -> [[String]] { (0..<n).map { _ in ["\(names3[random(10)])\(["", " \(random(3))"][random(2)]).mkv", String((random(24) + 2) * 1_000_000_000 + random(3) * 90_000_000)] } }
  let a = files(random(7), "a"), b = files(random(4), "b"); var o = files(random(7), "o")
  for f in a where random(2) == 0 { o.append([random(2) == 0 ? f[0] : f[0].uppercased().replacingOccurrences(of: ".MKV", with: ".mkv"), String(Int(Double(f[1])! * [1, 1.05, 0.93, 1.4][random(4)]))]) }
  let known = o.map { _ in Known(lang: [nil, nil, 0, 1, 2, 9][random(6)], quality: [nil, 1, 2, 3, 4][random(5)], duration: [nil, 7000, 7200, 3000, 290][random(5)]) }
  func group(_ id: String, _ name: String, _ f: [[String]]) -> StreamGroup { StreamGroup(addon: InstalledAddon(manifestURL: URL(string: "http://x/\(id)")!, manifest: AddonManifest(id: id, name: name, resources: [], types: [])), streams: f.map { f in try! JSONDecoder().decode(StreamItem.self, from: Data(#"{"url":"http://x/v.mkv","behaviorHints":{"filename":"\#(f[0])","videoSize":\#(f[1])}}"#.utf8)) }) }
  let mine = StreamGroup(addon: Webshare.addon, streams: zip(o, known).map { f, k in var x = StoredFile(id: f[0], name: f[0], address: "webshare:a", size: Double(f[1])!); x.lang = k.lang.flatMap(StreamLang.init(rawValue:)); x.quality = k.quality; x.duration = k.duration; return x.stream })
  let speeds: [String: Double]? = c % 3 == 0 ? nil : ["Webshare": Double(random(40) + 1) * 1e6, "Webshare.cz": Double(random(40) + 1) * 1e6]
  let t = TitleMatcher(wanted: KnownTitle(names: ["Film"], years: [2020], votes: 1, parts: [], season: nil), others: [KnownTitle(names: ["Film 2"], years: [2022], votes: 1)], isSeries: false, season: nil, episode: nil, runtime: 120)
  let r = RankedStreams.build(from: [group("ws", "Webshare.cz", a), group("iny", "Iny", b), mine], for: t, speed: speeds.map { ConnectionSpeed(sources: $0) })
  let pickFrom = a + o + b, chosen = pickFrom.isEmpty ? nil : pickFrom[random(pickFrom.count)]
  let h: SourceHint? = c % 4 == 0 ? nil : SourceHint(addon: ["Webshare.cz", "Webshare", "Iny"][random(3)], lang: random(3), quality: [VideoQuality.fullHD, VideoQuality.hd][random(2)], label: c % 4 == 1 ? "" : chosen?[0] ?? "")
  func name(_ s: RankedStream?) -> String { s.map { "\($0.addonName)|\($0.stream.behaviorHints?.filename ?? "")|\(Int($0.size ?? 0))|\($0.lang.rawValue)|\($0.quality)\($0.isHeavy ? "!" : "")" } ?? "" }
  owns.append(Own(addon: a, other: b, own: o, known: known, speeds: speeds, hint: h.map { [$0.addon, String($0.lang), String($0.quality), $0.label] }, items: r.items.map(name), unsure: r.unsure.map(name), others: r.others.map(name), copies: r.copies.map(name), pool: r.pool(for: .unsure).map(name), pick: name(r.pick(like: h)), close: r.hasCloseMatch(to: h), hidden: [r.hiddenOtherLanguage, r.hiddenTooBig, r.hiddenSD.count]))
}
try! JSONEncoder().encode(owns).write(to: URL(fileURLWithPath: dir + "/vlastne.json"))
print("vlastne", owns.count, "kopii", owns.flatMap(\.copies).count)

try! JSONEncoder().encode(films).write(to: URL(fileURLWithPath: dir + "/filmy.json"))
