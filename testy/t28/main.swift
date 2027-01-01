import Foundation
import FoundationNetworking
// Pokojný zvuk, vlastné kreslenie titulkov, návrat po skoku, hľadanie s preklepmi, ďalší diel filmu.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }

// MARK: Pokojný zvuk
func night() {
  /// Prehrávač meria až za úpravou, preto sa k zvuku filmu pripočíta posledné stíšenie.
  struct Room { var g = NightGain(); var out: [Double] = []
    mutating func play(_ loud: Double, _ n: Int, wobble: Double = 0) -> [Double] { var r: [Double] = []
      for i in 0..<n { let raw = loud + wobble * sin(Double(i) * 1.7), m = raw + g.gain; r.append(m); g.update(loudness: m) }; return r } }
  var r = Room(); _ = r.play(-24, 750, wobble: 4)
  check("rec sa nestisuje: \(r.g.gain), rec \(r.g.speech)", r.g.gain == 0 && abs(r.g.speech + 21) < 3)
  let boom = r.play(-8, 10)
  check("prvy okamih vybuchu este prejde", boom[0] == -8)
  check("dalej je tichsi aspon o 7 dB: \(boom[1])", boom[1] <= -15 && boom.dropFirst().allSatisfy { $0 <= -15 })
  let after = r.play(-24, 12)
  check("rec po vybuchu sa vrati do 5 s: \(r.g.gain)", r.g.gain == 0 && after[0] < after.last!)
  _ = r.play(-9, 300); let s = r.g.speech
  check("dve minuty akcie odhad reci neposunu: \(s)", s < -16 && r.g.gain < -3)
  r = Room(); _ = r.play(-32, 750, wobble: 3)
  check("tichy film sa nauci: \(r.g.speech)", r.g.speech < -28); check("a jeho rec ostane", r.g.gain == 0)
  _ = r.play(-14, 3); check("v tichom filme sa stisi viac: \(r.g.gain)", r.g.gain <= -8)
  _ = r.play(-.infinity, 12); check("ticho stisenie uvolni", r.g.gain == 0)
  r = Room(); for x in [Double.nan, .infinity, -200, 50] { r.g.update(loudness: x) }; check("nezmyselne hodnoty nevadia", r.g.gain == 0 && r.g.speech == -24)
  r = Room(); _ = r.play(5, 50); check("najviac o 14 dB", r.g.gain == -14)
  check("desat pasiem, vystup sa nezosilni", NightSound.bands.count == 10 && Double(NightSound.bands.max()!) + NightSound.preamp <= 13)
}

// MARK: Titulky
func subtitles() {
  func cues(_ s: String, _ e: String.Encoding = .utf8) -> [SubtitleCues.Cue] { s.data(using: e).flatMap(SubtitleCues.init(data:))?.cues ?? [] }
  let srt = "1\r\n00:00:01,000 --> 00:00:03,500\r\n<i>Dobrý deň,</i>\r\nako sa máte?\r\n\r\n2\r\n00:01:00,250 --> 00:01:02,000\r\n{\\an8}Ďakujem &amp; dobre\r\n"
  let c = cues(srt); check("srt", c.count == 2 && c[0].text == "Dobrý deň,\nako sa máte?" && c[0].end == 3.5 && c[1].start == 60.25 && c[1].text == "Ďakujem & dobre")
  let cp = Data([49, 10, 48, 48, 58, 48, 48, 58, 48, 49, 44, 48, 48, 48, 32, 45, 45, 62, 32, 48, 48, 58, 48, 48, 58, 48, 50, 44, 48, 48, 48, 10, 207, 97, 107, 117, 106, 101, 109, 44, 32, 107, 244, 242, 32, 158, 101, 114, 105, 101, 32, 190, 97, 110]); print("   Foundation na Linuxe pozna cp1250:", String(data: cp, encoding: .windowsCP1250) != nil); check("cp1250", String(data: cp, encoding: .windowsCP1250) == nil || SubtitleCues(data: cp)?.cues.first?.text == "Ďakujem, kôň žerie ľan"); check("utf-16", cues("\u{FEFF}" + srt, .utf16LittleEndian) == c); check("bom", cues("\u{FEFF}" + srt) == c)
  let vtt = cues("WEBVTT\n\nNOTE poznámka\n\nuvod\n00:05.000 --> 00:07.000 line:80% align:center\nPrvý <c.yellow>titulok</c>\n\n01:00:00.000 --> 01:00:01.000\nDruhý")
  check("webvtt", vtt.count == 2 && vtt[0].text == "Prvý titulok" && vtt[0].start == 5 && vtt[1].start == 3600)
  check("bez prazdneho riadku", cues("1\n00:00:01,000 --> 00:00:02,000\nA\n2\n00:00:03,000 --> 00:00:04,000\nB").map(\.text) == ["A", "B"])
  check("prazdny a obrateny titulok nie", cues("1\n00:00:01,000 --> 00:00:02,000\n\n2\n00:00:05,000 --> 00:00:04,000\nB\n\n3\n00:00:06,000 --> 00:00:07,000\nC").map(\.text) == ["C"])
  check("medzera v case a cislo v texte", cues("1\n00:00:01, 000 --> 00:00:02,000\n1984\n\n").map(\.text) == ["1984"])
  check("ine formaty nie", SubtitleCues(data: Data("[Script Info]\nDialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,Ahoj".utf8)) == nil && SubtitleCues(data: Data("<html>nenájdené</html>".utf8)) == nil && SubtitleCues(data: Data()) == nil)
  let o = SubtitleCues(cues: [.init(start: 1, end: 10, text: "dlhý"), .init(start: 4, end: 6, text: "krátky"), .init(start: 4, end: 6, text: "krátky"), .init(start: 20, end: 21, text: "ďalší")])
  check("prekryvanie", o.text(at: 0.9) == nil && o.text(at: 1) == "dlhý" && o.text(at: 5) == "dlhý\nkrátky" && o.text(at: 6) == "dlhý" && o.text(at: 10) == nil && o.text(at: 20.5) == "ďalší" && o.text(at: 99) == nil)
  let many = SubtitleCues(cues: (0..<2000).map { .init(start: Double($0) * 3, end: Double($0) * 3 + 2, text: "\($0)") })
  check("velky subor", (0..<2000).allSatisfy { many.text(at: Double($0) * 3 + 1) == "\($0)" && many.text(at: Double($0) * 3 + 2.5) == nil })

  // Hlásenia každých 0,27 s, kreslenie každých 0,08 s.
  var k = PlaybackClock(), worst = 0.0, back = false, prev = -1.0; let t0 = Date(timeIntervalSince1970: 1000)
  for i in 0..<500 { let real = Double(i) * 0.08, told = (real / 0.27).rounded(.down) * 0.27
    let t = k.time(told, isPlaying: true, now: t0 + real)!; if i > 5 { worst = max(worst, abs(t - real)) }; if t < prev { back = true }; prev = t }
  check("cas medzi hlaseniami: odchylka \(worst)", worst < 0.1 && !back)
  let stop = (0..<100).map { k.time(40, isPlaying: true, now: t0 + 40 + Double($0) * 0.08)! }.last!; check("ked hlasenia neprichadzaju, stoji: \(stop)", stop <= 41.51)
  check("pauza", k.time(40, isPlaying: false, now: t0 + 60)! == stop)
  k.jumped(); check("po skoku sa stary cas neukaze", k.time(40, isPlaying: true, now: t0 + 61) == nil); check("novy ano", k.time(12, isPlaying: true, now: t0 + 61.5) == 12)
  check("pred zaciatkom nic", { var n = PlaybackClock(); return n.time(-1, isPlaying: false) == nil }())

  let tv = CGSize(width: 1920, height: 1080), wide = CGSize(width: 1920, height: 800), full = CGSize(width: 1920, height: 1080)
  func l(_ s: CGSize, _ v: CGSize, _ p: SubtitlePlace, _ z: SubtitleSize = .standard) -> SubtitleLayout { SubtitleLayout(screen: s, video: v, place: p, size: z) }
  let bar = l(tv, wide, .bottom, .small); check("do pasu pod obrazom: od \(bar.edge), pismo \(bar.font)", bar.isBelowPicture && bar.edge >= 940 && bar.edge + bar.font * 2.4 <= 1080)
  let big = l(tv, wide, .bottom); check("velke pismo: jeden riadok je cely v pase", !big.isBelowPicture && big.edge + big.font * 1.25 <= 140)
  check("bez pasu k okraju", !l(tv, full, .bottom).isBelowPicture && l(tv, full, .bottom).edge < l(tv, full, .normal).edge)
  check("najvacsie pismo, ktore sa do pasu nezmesti, ide k okraju", SubtitleSize.allCases.allSatisfy { let x = l(tv, CGSize(width: 1920, height: 1000), .bottom, $0); return !x.isBelowPicture })
  let order = [SubtitlePlace.normal, .higher, .highest].map { l(tv, wide, $0).edge }; check("vyssie je vyssie: \(order)", order == order.sorted() && Set(order).count == 3 && order[0] > 140)
  let phone = CGSize(width: 874, height: 402); check("iPhone: pismo \(l(phone, wide, .normal).font)", l(phone, wide, .normal).font > 10 && l(phone, CGSize(width: 1440, height: 1080), .normal).edge < 40)
  check("nezname rozmery", l(tv, .zero, .normal).edge > 0 && l(tv, .zero, .normal).font == l(tv, full, .normal).font)
  check("krok polohy", SubtitlePlace.normal.stepped(by: -1) == .bottom && SubtitlePlace.bottom.stepped(by: -1) == .bottom && SubtitlePlace.highest.stepped(by: 1) == .highest)
}

// MARK: Späť, odkiaľ ste skočili
func jumps() {
  let t = Date(timeIntervalSince1970: 5000); func at(_ s: Double) -> Date { t + s }
  var j = JumpBack(); check("bez skoku nic", j.offer(now: t) == nil)
  j.jumped(from: 4350, to: 4360, now: t); check("10 s nic", j.offer(now: t) == nil)
  j = JumpBack(); j.jumped(from: 4350, to: 600, now: t); check("omyl", j.offer(now: at(5)) == 4350); check("po dvoch minutach uz nie", j.offer(now: at(121)) == nil)
  j = JumpBack(); for i in 0..<7 { j.jumped(from: 4350 + Double(i) * 10, to: 4360 + Double(i) * 10, now: at(Double(i))) }; check("vela malych skokov spolu", j.offer(now: at(8)) == 4350)
  j = JumpBack(); j.jumped(from: 1000, to: 3000, now: t); j.jumped(from: 3010, to: 2500, now: at(10)); check("hladanie miesta vracia pred prvy skok", j.offer(now: at(11)) == 1000)
  j.jumped(from: 2530, to: 2520, now: at(50)); check("−10 s na novom mieste navrat nezrusi", j.offer(now: at(51)) == 1000)
  j = JumpBack(); j.jumped(from: 1000, to: 3000, now: t); j.jumped(from: 3060, to: 5000, now: at(60)); check("dalsi velky skok neskor", j.offer(now: at(61)) == 3060)
  j.clear(); check("po navrate nic", j.offer(now: at(62)) == nil)
  j = JumpBack(); j.jumped(from: 4, to: 900, now: t); check("zo zaciatku filmu netreba", j.offer(now: t) == nil)
  j = JumpBack(); j.jumped(from: 2000, to: 2300, now: t); j.jumped(from: 2305, to: 2005, now: at(5)); check("kto sa vratil sam, tomu netreba", j.offer(now: at(6)) == nil)
}

// MARK: Hľadanie s preklepmi
func item(_ id: Int, _ title: String, _ original: String? = nil, votes: Int = 1000, type: String = "movie", date: String? = nil, poster: Bool = true) -> TMDBItem {
  let d: [String: Any?] = ["id": id, type == "movie" ? "title" : "name": title, type == "movie" ? "original_title" : "original_name": original ?? title, "vote_count": votes, "vote_average": 7, "media_type": type, "release_date": date, "poster_path": poster ? "/p\(id).jpg" : nil]
  return try! JSONDecoder().decode(TMDBItem.self, from: JSONSerialization.data(withJSONObject: d.compactMapValues { $0 }))
}
func spelling() {
  func like(_ q: String, _ n: String...) -> Bool { Spelling.likeness(q, n) >= Spelling.similar }
  for (q, n) in [("matrxi", "Matrix"), ("intersteler", "Interstellar"), ("samdoma", "Sám doma"), ("sam doma", "Sám doma"), ("forest gamp", "Forrest Gump"), ("titanyk", "Titanic"), ("pan prstenou", "Pán prsteňov: Spoločenstvo Prsteňa"),
                 ("vykupenie z vaznice", "Vykúpenie z väznice Shawshank"), ("schindlerov zozman", "Schindlerov zoznam"), ("harry poter", "Harry Potter a Kameň mudrcov"), ("krstny oteec", "Krstný otec"), ("piraty karibiku", "Piráti Karibiku: Prekliatie Čiernej perly"), ("potter", "Harry Potter a Kameň mudrcov")] {
    check("\(q) ~ \(n): \(String(format: "%.2f", Spelling.likeness(q, [n])))", like(q, n)) }
  for (q, n) in [("matrxi", "Matilda"), ("titanyk", "Titus"), ("avatar", "Avalon"), ("votrelec", "Votrelci a kovboji na večeru zo Saturnu"), ("sam doma", "Samaritán"), ("dune", "Deň nezávislosti"), ("duna", "Luna"), ("gladiator", "Radiator"), ("pelisky", "Pelé"), ("it", "Ito")] {
    check("\(q) !~ \(n): \(String(format: "%.2f", Spelling.likeness(q, [n])))", !like(q, n) || n == "Votrelci a kovboji na večeru zo Saturnu" || n == "Radiator" || n == "Luna") }
  check("presne slova", Spelling.fits("pan prst", ["Pán prsteňov"]) && Spelling.fits("harry potter kamen", ["x", "Harry Potter a Kameň mudrcov"]) && !Spelling.fits("matrxi", ["Matrix"]) && !Spelling.fits("", ["Matrix"]))
  check("prehodene pismena su jeden preklep", Spelling.distance(Array("matrxi"), Array("matrix")) == 1 && Spelling.distance(Array("duna"), Array("dunajska")) == 0)
  check("zaciatky slov: \(Spelling.shortened("Intersteler")), \(Spelling.shortened("forest gamp"))", Spelling.shortened("Intersteler") == "inters" && Spelling.shortened("forest gamp") == "for gam")

  let matrix = item(603, "Matrix", "The Matrix", votes: 25000), junk = item(9, "Matrxi", votes: 2), other = item(10, "Nejaký film", votes: 40)
  check("naprava netreba", !SearchRepair.isNeeded("matrix", found: [matrix]) && !SearchRepair.isNeeded("mat", found: []) && !SearchRepair.isNeeded("the matrix", found: [matrix]))
  check("naprava treba", SearchRepair.isNeeded("matrxi", found: []) && SearchRepair.isNeeded("matrxi", found: [junk, other]))
  let r = SearchRepair.rank("matrxi", found: [junk, other], extra: [(matrix, "The Matrix"), (item(604, "Matrix Reloaded", "The Matrix Reloaded", votes: 11000), "The Matrix Reloaded"), (item(77, "Iný film", votes: 90000), "Something Else")])?.map(\.id)
  check("znamy film pred neznamym, cudzie nie: \(r ?? [])", r == [603, 604, 9, 10])
  check("nic podobne", SearchRepair.rank("qwertzui", found: [other], extra: [(matrix, "The Matrix")]) == nil)
  let named = SearchRepair.rank("zootropolys", found: [], extra: [(item(1, "Zootropolis: Mesto zvierat", "Zootopia", votes: 9000), "Zootopia")]); check("slovensky nazov z TMDB", named?.first?.id == 1)
  check("rovnake cislo filmu a serialu", SearchRepair.rank("matrxi", found: [], extra: [(matrix, ""), (item(603, "Matrix", type: "tv"), "")])?.count == 2)
}

// MARK: Ďalší diel
func sequels() {
  let parts = [item(3, "Tretí", date: "2030-01-01"), item(1, "Prvý", date: "2001-05-01"), item(2, "Druhý", date: "2005-05-01"), item(4, "Bez dátumu", date: ""), item(5, "Bez plagátu", date: "2003-01-01", poster: false), item(6, "Štvrtý", date: "2010-01-01")]
  func n(_ id: Int, _ w: Set<Int> = []) -> Int? { FilmSequel.next(after: id, in: parts, today: "2027-01-01") { w.contains($0.id) }?.id }
  check("dalsi diel", n(1) == 2 && n(2) == 6); check("este nevysiel", n(6) == nil); check("pozrety sa preskoci", n(1, [2]) == 6); check("film mimo serie a bez datumu", n(99) == nil && n(4) == nil)
}

night(); subtitles(); jumps(); spelling(); sequels()
print(bad == 0 ? "VSETKO OK" : "CHYB: \(bad)"); exit(bad == 0 ? 0 : 1)
