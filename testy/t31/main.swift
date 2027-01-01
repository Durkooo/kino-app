import Foundation
import FoundationNetworking
// Zámeny seriálov pri hľadaní podľa slov: Bluey × Blue Planet II, Blue Planet II × III. Súbory zo skutočných odpovedí Webshare.
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
func m(_ n: [String], _ y: Int, _ s: Int, _ e: Int, _ aliases: [String] = []) -> TitleMatcher {
  TitleMatcher(wanted: KnownTitle(names: n, aliases: aliases, years: [y], votes: 500, season: s), isSeries: true, season: s, episode: e)
}
func streams(_ l: [String], _ scheme: String) -> [StreamItem] { l.enumerated().map { i, f in StoredFile(id: "a\(i)", name: f, address: "\(scheme)a\(i)", size: 2e9 + Double(i)).stream } }
let other = InstalledAddon(manifestURL: URL(string: "https://x.test/manifest.json")!, manifest: try! JSONDecoder().decode(AddonManifest.self, from: Data(#"{"id":"x","name":"Iny","version":"1","resources":["stream"],"types":["series"],"catalogs":[]}"#.utf8)))
func plays(_ t: TitleMatcher, _ l: [String], _ a: InstalledAddon = Webshare.addon) -> String? {
  RankedStreams.build(from: [StreamGroup(addon: a, streams: streams(l, a.id == other.id ? "https://x.test/" : "webshare:"))], for: t).pick(like: nil)?.hint.label
}
let blue = "Blue Planet II S00E05 Oceans of Wonder 1080p iP WEB-DL AAC2 0 H 264-Kitsune.mkv", three = "Blue Planet III S01E01 Tropical Seas 1080p iP WEB-DL AAC2 0 H 264-playWEB.mkv"
for a in [[], ["Blue"], ["Bluey", "Blue"], ["Blue Planet"]] {
  let t = m(["Bluey"], 2018, 0, 5, a)
  check("Bluey nepusti Blue Planet II \(a)", plays(t, [blue]) == nil)
  check("Bluey sa najde \(a)", plays(t, [blue, "Bluey.S00E05.1080p.CZ.mkv"]) == "Bluey.S00E05.1080p.CZ.mkv")
}
check("II nie je III", m(["Blue Planet II"], 2017, 1, 1).judge(three) == .other)
check("II je II", m(["Blue Planet II"], 2017, 1, 1).judge("Blue.Planet.II.S01E01.One.Ocean.1080p.mkv") == .right)
check("prvy nie je druhy", m(["The Blue Planet"], 2001, 1, 1).judge("Blue.Planet.II.S01E01.One.Ocean.1080p.mkv") == .other)
check("poradie casti bez oznacenia", m(["Planet Earth"], 2006, 1, 3).judge("Planet.Earth.03.Fresh.Water.2006.1080p.HDDVD.x264-AJP.mkv") == .unsure)
check("cislo serie v nazve", m(["Ulice"], 2005, 3, 4).judge("Ulice 3 S03E04 CZ.mkv") == .right)
check("cislo 1 v nazve", m(["Ulice"], 2005, 3, 4).judge("Ulice 1 S03E04 CZ.mkv") == .right)
let bbc = "BBC Planet Earth S01E01 1080p CZ.mkv", t = m(["Planet Earth"], 2006, 1, 1)
check("neisty", t.judge(bbc) == .unsure); check("addon ho pusti", plays(t, [bbc], other) == bbc); check("Webshare nie", plays(t, [bbc]) == nil)
check("ostane v zozname", RankedStreams.build(from: [StreamGroup(addon: Webshare.addon, streams: streams([bbc], "webshare:"))], for: t).unsure.count == 1)
// Skutočné odpovede: rovnaký počet ako vo webovom Kine.
let data = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: [[Any]]]
func right(_ q: String, _ t: TitleMatcher) -> Int { data[q]!.filter { let f = $0[0] as! String, s = ($0[1] as! NSNumber).doubleValue; return t.mentions(f) && t.judge(f, size: s) == .right }.count }
check("Sherlock", right("Sherlock S01E01", m(["Sherlock"], 2010, 1, 1)) == 24); check("Wednesday", right("Wednesday S01E01", m(["Wednesday"], 2022, 1, 1)) == 50)
check("Bluey", right("Bluey S01E01", m(["Bluey"], 2018, 1, 1)) == 11); check("Breaking Bad", right("Breaking Bad S01E01", m(["Breaking Bad", "Perníkový táta"], 2008, 1, 1)) == 36)
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)"); exit(bad == 0 ? 0 : 1)
