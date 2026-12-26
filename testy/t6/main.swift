import Foundation
var bad = 0
func check(_ n: String, _ c: Bool) { if !c { print("FAIL", n); bad += 1 } }
func lang(_ parts: [String?], _ addon: String = "Webshare") -> String { let l = LangDetector.classify(parts, addonName: addon); return l == .other ? "INY" : l.badge }

// 1) jazyk z názvu súboru
let names: [(String, String)] = [
 ("Matrix.1999.1080p.CZ.dabing.mkv", "CZ"), ("matrix 1999 1080p cz dabing.mkv", "CZ"), ("Matrix (1999) cz.avi", "CZ"),
 ("matrix.1999.sk.dabing.720p.mkv", "SK"), ("Matrix 1999 CZdabing 1080p.mkv", "CZ"), ("Matrix 1999 CZ-EN 1080p.mkv", "CZ"),
 ("Matrix 1999 czdab hd.mkv", "CZ"), ("Matrix 1999 SKdab 1080p.mkv", "SK"), ("Matrix 1999 Sk dabing.mkv", "SK"),
 ("Matrix 1999 Cz dabing 1080p.mkv", "CZ"), ("Matrix 1999 CZtit 1080p.mkv", "?"), ("Matrix 1999 EN cz titulky 1080p.mkv", "EN"),
 ("Matrix 1999 dabing 1080p.mkv", "CZ"), ("Matrix 1999 1080pHEVC CZ.mkv", "CZ"), ("Matrix 1999 BRRip xvid CZ.avi", "CZ"),
 ("Matrix 1999 CZ.SK.EN 1080p.mkv", "SK"), ("Matrix 1999 cz,sk,en 1080p.mkv", "SK"), ("Matrix.1999.czsk.mkv", "SK"),
 ("matrix cz dabing cz titulky.avi", "CZ"), ("matrix 1999 en titulky cz.mkv", "EN"), ("matrix 1999 en cz titulky.mkv", "EN"),
 ("Matrix 1999 cz tit.avi", "?"), ("Matrix 1999 titulky cz 1080p.mkv", "?"), ("Matrix CZ5.1 1080p.mkv", "CZ"),
 ("Pán prstenů - Společenstvo prstenu  - Prodloužená verze 2001 CZ dabing TOP kvalita.mkv", "CZ"),
 ("Miracle.Man.2024.1080p.EN.CZ.titulky.mkv", "EN"), ("Posledni-pisen-CZ.avi", "CZ"),
 ("Matrix.1999.cz.1080p.mkv", "CZ"), ("matrix.cz.mkv", "CZ"), ("Matrix 1999 1080p www.csfd.cz.mkv", "?"),
 ("Matrix 1999 1080p stiahnute z webshare.cz", "?"), ("Matrix 1999 bez dabingu CZ titulky.mkv", "?"),
 ("Matrix 1999 slovenský dabing.mkv", "SK"), ("Matrix 1999 český dabing.mkv", "CZ"), ("Matrix 1999 dabované.avi", "CZ"),
 ("Matrix 1999 German dabing.mkv", "INY"), ("Matrix 1999 GERMAN DL 1080p.mkv", "INY"), ("Hasta la vista de es.mkv", "?"),
 ("Bodies en route.mkv", "?"), ("Skyfall 2012 1080p.mkv", "?"), ("Skandal 2019 1080p.mkv", "?"), ("Czechoslovakia story 1080p.mkv", "?"),
 ("Sken.2019.1080p.mkv", "?"), ("The Task 2023 1080p.mkv", "?"), ("Matrix_1999_cz_dabing.mkv", "CZ"),
 ("Matrix 1999 CZ forced 1080p.mkv", "?"), ("Matrix 1999 EN SK forced.mkv", "EN"), ("Friends S01E02 cz dabing.avi", "CZ"),
 ("Friends.S01E02.sk.mkv", "SK"), ("Matrix.1999.1080p.en.mkv", "EN"), ("Matrix 1999 CZ + SK dabing", "SK"),
 ("Kolja 1996 cz film.avi", "CZ"), ("Matrix [CZ] 1080p.mkv", "CZ"), ("Matrix (cz-sk) 1080p.mkv", "SK"),
 ("Matrix 1999 5.1 CZ, 5.1 EN.mkv", "CZ"), ("Matrix 1999 Czech dub.mkv", "CZ"), ("Matrix 1999 dub 1080p.mkv", "?"),
 // viac jazykov titulkov naraz (skutočné názvy)
 ("The.Last.of.Us.S01E03.720p.WEBRip.x265-MiNX SK a CZ Titulky.mkv", "?"), ("House.of.the.Dragon.S01E02.1080p.WEB.H264-CAKES - vlozene cz a sk titulky - malasorte.mkv", "?"),
 ("Joker (2019) CZ + SK titulky ,BluRay,1080p,5.1,.mkv", "?"), ("Film 2020 EN slovenské a české titulky.mkv", "EN"), ("Film.2020.EN.SK.a.CZ.titulky.mkv", "EN"),
 ("Film 2020 titulky SK a CZ 1080p.mkv", "?"), ("Film 2020 SK dabing a CZ titulky.mkv", "SK"), ("Film 2020 CZ dabing i SK titulky.mkv", "CZ"),
 ("300 Bitva u Thermopyl - 2006 - CZ,ENG a CZ tit.mkv", "CZ"), ("Film 2020 CZ a SK 1080p.mkv", "SK"), ("Pán Prsteňov Dve Veže Rozšírená verzia SK SK titulky.mkv", "SK"),
]
for (n, want) in names { let got = lang([n]); check("\(n) → \(got), cakane \(want)", got == want) }

// 2) formát Webshare addonu: name + description, filename v behaviorHints
let ws: [(String, String, String, String)] = [   // názov, popis, súbor, jazyk
 ("Webshare ✅ · 1080p", "matrix 1999 1080p cz dabing.mkv\n🌐 CZ\n👍 3 👎 0\n💾 8.32 GB\nLikely title match (based on filename)", "matrix 1999 1080p cz dabing.mkv", "CZ"),
 ("Webshare · 720p", "Matrix.1999.720p.EN.CZ.titulky.mkv\n🌐 EN, CZ titulky\n👍 0 👎 0\n💾 2.32 GB\nPossible title match (based on filename)", "Matrix.1999.720p.EN.CZ.titulky.mkv", "EN"),
 ("Webshare", "matrix cz dabing cz titulky.avi\n🌐 CZ titulky\n👍 0 👎 0\n💾 700 MB\nPossible title match (based on filename)", "matrix cz dabing cz titulky.avi", "CZ"),
 ("Webshare ✅", "Matrix dabing.avi\n👍 0 👎 0\nSize unknown\nLikely title match (based on filename)", "Matrix dabing.avi", "CZ"),
 ("Webshare ✅ · 1080p", "The.Matrix.1999.1080p.BluRay.x264.mkv\n👍 0 👎 0\n💾 9 GB\nLikely title match (based on filename)", "The.Matrix.1999.1080p.BluRay.x264.mkv", "?"),
]
for (n, d, f, want) in ws { let got = lang([n, nil, d, f]); check("webshare \(f) → \(got), cakane \(want)", got == want) }

// 3) Sosáč: jazyk je vždy prvý údaj
let sos: [(String, String)] = [("CZ - HD - subtitles : CZ","CZ"),("EN - SD - subtitles : CZ","EN"),("CZ - FHD","CZ"),("NO - SD - subtitles : CZ","INY"),
 ("polszczyzna - HD - subtitles : CZ","INY"),("PT - HD - subtitles : CZ","INY"),("ES - HD - subtitles : CZ","INY"),("Afaraf - HD - subtitles : CZ","INY"),
 ("RU - SD - subtitles : CZ","INY"),("CN - HD","INY"),("SK - HD","SK"),("FR - UHD - subtitles : CZ","INY"),("","CZ"),("Kolja (1996)","CZ")]
for (t, want) in sos { let got = lang([nil, t], "SosacTV2"); check("sosac \(t) → \(got), cakane \(want)", got == want) }

// 4) titulky v zdroji a názvy stôp
func subs(_ s: String) -> String { LangDetector.subtitleLanguages([s]).map(\.badge).joined(separator: ",") }
for (t, want) in [("EN - HD - subtitles : CZ","CZ"),("Matrix EN cz titulky","CZ"),("Matrix EN titulky CZ/SK","SK,CZ"),("Matrix cztit","CZ"),("Matrix cz dabing",""),
                  ("titulky.cz Matrix EN",""),("Matrix CZ forced","CZ"),("Matrix SK a CZ Titulky","SK,CZ"),("Matrix české a slovenské titulky","SK,CZ"),("Matrix SK dabing a CZ titulky","CZ")] { let g = subs(t); check("titulky \(t) → \(g), cakane \(want)", g == want) }
func track(_ s: String) -> String { LangDetector.classifyTrack(s)?.badge ?? "-" }
for (t, want) in [("Track 1 - [Czech]","CZ"),("Czech titulky - [Czech]","CZ"),("Slovak","SK"),("CZ 5.1 - [Czech]","CZ"),("Stopa 2 - [Angličtina]","-"),("English","EN"),("cz forced","CZ"),("sk","SK"),("Slovenčina","SK"),("Titulky","-"),
                  ("dabing","CZ"),("Disable","-")] { let g = track(t); check("stopa \(t) → \(g), cakane \(want)", g == want) }

// 5) nahrávky z kina
let yes = ["Novinka 2026 1080p HDTS CZ 2.2 GB","Novinka 2026 1080p CAM CZ 1.9 GB","Novinka.2026.CAM.x264.mkv","Novinka 2026 cam cz.avi","Novinka 2026 TS CZ.avi","novinka.2026.ts.xvid.avi",
 "Novinka 2026 HDCAM.mkv","Novinka 2026 HD-CAM.mkv","Novinka 2026 HD-TS cz dabing.mkv","Novinka 2026 CAMRip.avi","Novinka 2026 TELESYNC","Novinka 2026 TeleCine","Novinka 2026 TC 1080p.mkv","Novinka HDTC 1080p.mkv",
 "Novinka kinorip cz.avi","Novinka 2026 kino rip.avi","Novinka 2026 záznam z kina CZ","Novinka nahrávka z kina.avi","Novinka 2026 obraz z kina zvuk cz","CZ - CAM","CAM","TS","Novinka CAM 2026.mkv","Novinka_2026_CAM_CZ.avi","Novinka 1080p TS.mkv",
 "Novinka 2026 (cam).mkv","Novinka.2026.HQCAM.CZ.mkv","Novinka 2026 natočené v kině","Webshare ✅ · 1080p\nNovinka.2026.1080p.HDTS.CZ.mkv\n🌐 CZ\n💾 2 GB"]
let no = ["Novinka 2026 1080p WEB-DL CZ 7.8 GB","Cam 2018 1080p WEB-DL.mkv","CAM (2018) CZ.mkv","Nanny Cam 2014 1080p CZ.mkv","film.2020.1080p.ts","Film 2020 HDTV.ts","Film 2020 1080i HDTV TS CZ","VIDEO_TS","Film 2019 VIDEO_TS CZ",
 "Matrix 1999 1080p DTS CZ.mkv","Matrix 1999 DTS-HD MA 5.1.mkv","Top Gun 2 kino dabing CZ 1080p WEB-DL","Avatar 2 1080p CZ zvuk z kina","Avatar 2 CZ kino zvuk 1080p WEB","The Camp 2023 1080p.mkv","Camera 2000.mkv","Kino 2020 CZ.mkv","Ts Eliot 1994 1080p.mkv",
 "Matrix tc 1999.mkv","Biograf 2020 1080p","Webcam Girls 1080p","Dash Cam 2021 1080p","EN - HD - subtitles : CZ","Zaznam 2020 1080p CZ","The Matrix"]
for n in yes { check("ma byt nahravka: \(n)", CinemaRecording.detect([n])) }
for n in no { check("nema byt nahravka: \(n)", !CinemaRecording.detect([n])) }

// 6) poradie, automatický výber, náhrady
func st(_ t: String) -> StreamItem { try! JSONDecoder().decode(StreamItem.self, from: JSONSerialization.data(withJSONObject: ["title": t, "url": "http://x/a"])) }
let man = try! JSONDecoder().decode(AddonManifest.self, from: Data(#"{"id":"a","name":"Webshare","resources":["stream"]}"#.utf8))
func build(_ t: [String]) -> RankedStreams { RankedStreams.build(from: [StreamGroup(addon: InstalledAddon(manifestURL: URL(string:"http://a/manifest.json")!, manifest: man), streams: t.map(st))]) }
let r = build(["Novinka 2026 720p WEB-DL CZ 3.1 GB", "Novinka 2026 1080p HDTS SK 2.2 GB", "Novinka 2026 1080p CAM CZ 1.9 GB", "Novinka 2026 1080p WEB-DL EN 0.7 GB", "Novinka 2026 1080p WEB-DL CZ 7.8 GB"])
print("--- poradie:"); for (i, x) in r.items.enumerated() { print("  \(i+1).", x.lang.badge, x.summary, "|", x.originalText) }
check("nahravky su posledne", r.items.map(\.fromCinema) == [false,false,false,true,true])
check("vyber = web-dl cz fhd", r.pick(like: nil)?.originalText.contains("7.8") == true)
check("nahrady bez nahravok", r.pool.count == 3)
let only = build(["Novinka 2026 1080p HDTS CZ 2.2 GB", "Novinka 2026 CAM EN"])
check("len nahravky: su v zozname, ale nic sa nepusti", only.items.count == 2 && only.pick(like: nil) == nil && only.pool.isEmpty && !only.hasCloseMatch(to: nil))
let h = only.items[0].hint
check("ta ista nahravka sa smie dopozerat", only.pick(like: h)?.id == only.items[0].id && only.hasCloseMatch(to: h))
let sd = build(["Novinka 2026 1080p HDTS CZ 2.2 GB", "Novinka 2026 480p CZ 0.7 GB", "Novinka 2026 1080p WEB-DL EN 3 GB"])
check("SD s dabingom pred nahravkou", sd.items.first!.quality == 3 && sd.items.contains { $0.quality == VideoQuality.sd } && sd.items.last!.fromCinema)
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
