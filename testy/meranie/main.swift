import Foundation
import FoundationNetworking
setvbuf(stdout, nil, _IOLBF, 0)
let dir = "/tmp/claude-0/s/774781586305/scratchpad/fslive/korpus/"
struct Film { let names: [String]; let year: Int; let runtime: Int?; var series: [[String]] = []; var at = 0; var others: [([String], Int, Int)] = []; var se: (Int, Int)? }
let films: [String: Film] = [
 "Matrix": Film(names: ["Matrix", "The Matrix"], year: 1999, runtime: 136, series: [["Matrix", "Matrix Reloaded", "Matrix Revolutions", "Matrix Resurrections"], ["The Matrix", "The Matrix Reloaded", "The Matrix Revolutions", "The Matrix Resurrections"]], others: [(["Matrix Reloaded", "The Matrix Reloaded"], 2003, 11000), (["Matrix Revolutions", "The Matrix Revolutions"], 2003, 10000), (["Matrix Resurrections", "The Matrix Resurrections"], 2021, 6000), (["Animatrix", "The Animatrix"], 2003, 1500)]),
 "Dve veze": Film(names: ["Pán prstenů: Dvě věže", "Pán prsteňov: Dve veže", "The Lord of the Rings: The Two Towers"], year: 2002, runtime: 179, series: [["Pán prstenů: Společenstvo Prstenu", "Pán prstenů: Dvě věže", "Pán prstenů: Návrat krále"], ["The Lord of the Rings: The Fellowship of the Ring", "The Lord of the Rings: The Two Towers", "The Lord of the Rings: The Return of the King"]], at: 1, others: [(["Pán prstenů: Společenstvo Prstenu", "Pán prsteňov: Spoločenstvo prsteňa", "The Lord of the Rings: The Fellowship of the Ring"], 2001, 20000), (["Pán prstenů: Návrat krále", "Pán prsteňov: Návrat kráľa", "The Lord of the Rings: The Return of the King"], 2003, 20000), (["Pán prstenů", "The Lord of the Rings"], 1978, 700)]),
 "Duna": Film(names: ["Duna", "Dune"], year: 2021, runtime: 155, series: [["Duna", "Duna: Část druhá"], ["Dune", "Dune: Part Two"]], others: [(["Duna", "Dune"], 1984, 3000), (["Duna: Část druhá", "Duna: Časť druhá", "Dune: Part Two"], 2024, 6000), (["Jodorowsky's Dune"], 2013, 500)]),
 "Kolja": Film(names: ["Kolja", "Kolya"], year: 1996, runtime: 105),
 "Spider-Man Bez domova": Film(names: ["Spider-Man: Bez domova", "Spider-Man: No Way Home"], year: 2021, runtime: 148, series: [["Spider-Man: Homecoming", "Spider-Man: Daleko od domova", "Spider-Man: Bez domova"], ["Spider-Man: Homecoming", "Spider-Man: Far From Home", "Spider-Man: No Way Home"]], at: 2, others: [(["Spider-Man: Homecoming", "Spider-Man: Návrat domov"], 2017, 20000), (["Spider-Man: Daleko od domova", "Spider-Man: Ďaleko od domova", "Spider-Man: Far From Home"], 2019, 15000), (["Spider-Man"], 2002, 18000), (["Spider-Man 2"], 2004, 14000), (["Spider-Man 3"], 2007, 13000), (["Spider-Man: Paralelní světy", "Spider-Man: Into the Spider-Verse"], 2018, 15000), (["Spider-Man: Napříč paralelními světy", "Spider-Man: Across the Spider-Verse"], 2023, 7000), (["Amazing Spider-Man", "The Amazing Spider-Man"], 2012, 16000)]),
 "Dannyho partaci": Film(names: ["Dannyho parťáci", "Dannyho jedenástka", "Ocean's Eleven"], year: 2001, runtime: 116, series: [["Dannyho parťáci", "Dannyho parťáci 2", "Dannyho parťáci 3"], ["Ocean's Eleven", "Ocean's Twelve", "Ocean's Thirteen"]], others: [(["Dannyho parťáci 2", "Dannyho dvanástka", "Ocean's Twelve"], 2004, 7000), (["Dannyho parťáci 3", "Dannyho trinástka", "Ocean's Thirteen"], 2007, 6000), (["Dannyho jedenáctka", "Ocean's Eleven"], 1960, 300)]),
 "Vzhuru do oblak": Film(names: ["Vzhůru do oblak", "Hore", "Up"], year: 2009, runtime: 96, others: [(["Lítám v tom", "Lietam v tom", "Up in the Air"], 2009, 3500)]),
 "To": Film(names: ["To", "It"], year: 2017, runtime: 135, series: [["To", "To Kapitola 2"], ["It", "It Chapter Two"]], others: [(["To Kapitola 2", "To: Kapitola 2", "It Chapter Two"], 2019, 8000), (["To", "It"], 1990, 1500), (["Neutečeš", "It Follows"], 2014, 6000)]),
 "Toy Story 5": Film(names: ["Toy Story 5: Příběh hraček", "Toy Story 5: Príbeh hračiek", "Toy Story 5"], year: 2026, runtime: 102, series: [["Toy Story: Příběh hraček", "Toy Story 2: Příběh hraček", "Toy Story 3: Příběh hraček", "Toy Story 4: Příběh hraček", "Toy Story 5: Příběh hraček"], ["Toy Story", "Toy Story 2", "Toy Story 3", "Toy Story 4", "Toy Story 5"]], at: 4, others: [(["Toy Story: Příběh hraček", "Toy Story"], 1995, 18000), (["Toy Story 2: Příběh hraček", "Toy Story 2"], 1999, 13000), (["Toy Story 3: Příběh hraček", "Toy Story 3"], 2010, 14000), (["Toy Story 4: Příběh hraček", "Toy Story 4"], 2019, 9000)]),
 "Perinbaba": Film(names: ["Paní Zima", "Perinbaba"], year: 1985, runtime: 93, others: [(["Perinbaba a dva svety", "Peřinbaba a dva světy"], 2023, 12)]),
 "Joker": Film(names: ["Joker"], year: 2019, runtime: 122, series: [["Joker", "Joker: Folie à Deux"]], others: [(["Joker: Folie à Deux"], 2024, 3000)]),
 "300": Film(names: ["300: Bitva u Thermopyl", "300"], year: 2006, runtime: 117, series: [["300: Bitva u Thermopyl", "300: Vzestup říše"], ["300", "300: Rise of an Empire"]], others: [(["300: Vzestup říše", "300: Vzostup impéria", "300: Rise of an Empire"], 2014, 6000), (["Bitva u Thermopyl", "The 300 Spartans"], 1962, 120)]),
 "Sam doma": Film(names: ["Sám doma", "Home Alone"], year: 1990, runtime: 103, series: [["Sám doma", "Sám doma 2: Ztracen v New Yorku", "Sám doma 3", "Sám doma 4", "Sám doma 5"], ["Home Alone", "Home Alone 2: Lost in New York", "Home Alone 3", "Home Alone 4", "Home Alone: The Holiday Heist"]], others: [(["Sám doma 2: Ztracen v New Yorku", "Sám doma 2: Stratený v New Yorku", "Home Alone 2: Lost in New York"], 1992, 9000), (["Sám doma 3", "Home Alone 3"], 1997, 2000), (["Sám doma 4", "Home Alone 4"], 2002, 1100), (["Sám doma 5", "Home Alone: The Holiday Heist"], 2012, 600)]),
 "F1": Film(names: ["F1"], year: 2025, runtime: 155),
 "Avatar 2": Film(names: ["Avatar: Cesta vody", "Avatar: The Way of Water"], year: 2022, runtime: 192, series: [["Avatar", "Avatar: Cesta vody", "Avatar: Oheň a popel"], ["Avatar", "Avatar: The Way of Water", "Avatar: Fire and Ash"]], at: 1, others: [(["Avatar"], 2009, 30000), (["Avatar: Oheň a popel", "Avatar: Oheň a popol", "Avatar: Fire and Ash"], 2025, 2000)]),
 "Oppenheimer": Film(names: ["Oppenheimer"], year: 2023, runtime: 181, others: [(["Oppenheimer: The Real Story"], 2023, 30)]),
 "S Rod draka": Film(names: ["Rod draka", "House of the Dragon"], year: 2022, runtime: nil, se: (1, 2)),
 "S Hra o truny": Film(names: ["Hra o trůny", "Hra o tróny", "Game of Thrones"], year: 2011, runtime: nil, se: (1, 2)),
 "S Pratele": Film(names: ["Přátelé", "Priatelia", "Friends"], year: 1994, runtime: nil, se: (2, 5)),
 "S Chirurgove": Film(names: ["Chirurgové", "Klinika Grace", "Grey's Anatomy"], year: 2005, runtime: nil, se: (20, 3)),
 "S Simpsonovi": Film(names: ["Simpsonovi", "Simpsonovci", "The Simpsons"], year: 1989, runtime: nil, se: (5, 3)),
 "S Wednesday": Film(names: ["Wednesday"], year: 2022, runtime: nil, se: (2, 1)),
 "S Last of Us": Film(names: ["The Last of Us"], year: 2023, runtime: nil, se: (1, 3)),
]
let only = CommandLine.arguments.dropFirst().first
var t0 = Date(), judged = 0
for (key, f) in films.sorted(by: { $0.key < $1.key }) where only == nil || key == only {
  let target = PlaybackTarget(metaId: "tt1", type: f.se == nil ? "movie" : "series", name: f.names.last!, poster: nil, videoId: "tt1", season: f.se?.0, episode: f.se?.1, year: f.year)
  let parts = Array(Set(f.series.flatMap { TitleSeries.parts(of: f.at, in: $0.map(TitleName.init)) }))
  let m = TitleMatcher(wanted: KnownTitle(names: f.names, years: [f.year], votes: 10000, parts: parts, season: f.se?.0), others: f.others.map { KnownTitle(names: $0.0, years: [$0.1], votes: $0.2) }, isSeries: f.se != nil, season: f.se?.0, episode: f.se?.1, runtime: f.runtime)
  let qs = FileSearch.queries(f.names, year: f.year, target)
  var answers: [[FastShareFile]] = [], labels: [String] = []
  for q in qs {
    let p = dir + q.lowercased().replacingOccurrences(of: " ", with: "_") + ".json"
    guard let d = FileManager.default.contents(atPath: p) else { print("   chyba subor", q); continue }
    answers.append(try! JSONDecoder().decode(FastShareAnswer.self, from: Data(String(decoding: d, as: UTF8.self).utf8)).files); labels.append(q)
  }
  let all = FileSearch.merge(answers)
  let t = Date()
  let accepted = all.filter { FastShare.accepts($0, m) }
  let ok = ProcessInfo.processInfo.environment["ALL"] != nil ? accepted : FileSearch.pick(accepted, m)
  judged += all.count; t0 = t0.addingTimeInterval(0)
  let ms = Date().timeIntervalSince(t) * 1000
  let right = ok.filter { m.judge($0.name, size: $0.size, duration: $0.duration) == .right }, rid = Set(right.map(\.id))
  let ranked = RankedStreams.build(from: [StreamGroup(addon: FastShare.addon, streams: ok.map(\.stream))], for: m)
  print("== \(key): suborov \(all.count), prijate \(accepted.count), vybrane \(ok.count), spravne \(right.count) (\(Int(ms)) ms) | v zozname \(ranked.items.count), neiste \(ranked.unsure.count), 4K/20GB \(ranked.hiddenTooBig), ine jazyky \(ranked.hiddenOtherLanguage), SD \(ranked.hiddenSD.count)")
  let classes = Dictionary(grouping: ranked.items, by: { $0.lang.badge + " " + (VideoQuality.label($0.quality) ?? "?") }).mapValues(\.count)
  print("   triedy:", classes.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
  let sets = answers.map { Set($0.map(\.id)).intersection(rid) }
  for (i, l) in labels.enumerated() {
    let rest = sets.enumerated().filter { $0.offset != i }.reduce(Set<String>()) { $0.union($1.element) }
    print("   „\(l)“: \(answers[i].count) súborov, správnych \(sets[i].count), len odtiaľto \(sets[i].subtracting(rest).count)")
  }
  if ProcessInfo.processInfo.environment["HIST"] != nil {
    for x in all where m.judge(x.name, size: x.size) == .right && m.mentions(x.name) {
      let r = x.duration.flatMap { d in f.runtime.map { d / Double($0 * 60) } }
      let mbps = x.duration.flatMap { d in x.size.map { $0 * 8 / d / 1e6 } }
      let l = LangDetector.classify([x.name], addonName: "FastShare")
      print("HIST\t\(key)\t\(r.map { String(format: "%.3f", $0) } ?? "-")\t\(mbps.map { String(format: "%.2f", $0) } ?? "-")\t\(x.quality ?? 0)\t\(l.badge)\t\(x.name)")
    }
    continue
  }
  if only != nil {
    print("-- prve v zozname"); for r in ranked.items.prefix(25) { print("  ", r.lang.badge, r.summary, "|", r.stream.behaviorHints?.filename ?? "") }
    print("-- neiste"); for r in ranked.unsure.prefix(60) { print("  ", r.lang.badge, r.summary, "|", r.stream.behaviorHints?.filename ?? "") }
    print("-- vyradene podla dlzky"); for x in all where m.judge(x.name, size: x.size, duration: x.duration) == .other && m.judge(x.name, size: x.size) != .other && m.mentions(x.name) { print("  ", Int((x.duration ?? 0) / 60), "min", x.name) }
  }
}
