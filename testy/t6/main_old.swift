import Foundation
// Typické názvy, aké ľudia dávajú súborom na úložiskách. Druhý stĺpec = čo by človek čakal.
let names: [(String, String, String)] = [
 ("Matrix.1999.1080p.CZ.dabing.mkv", "CZ", "FHD"),
 ("matrix 1999 1080p cz dabing.mkv", "CZ", "FHD"),
 ("Matrix (1999) cz.avi", "CZ", "-"),
 ("matrix.1999.sk.dabing.720p.mkv", "SK", "HD"),
 ("Matrix 1999 CZdabing 1080p.mkv", "CZ", "FHD"),
 ("Matrix 1999 CZ-EN 1080p.mkv", "CZ", "FHD"),
 ("Matrix 1999 czdab hd.mkv", "CZ", "HD"),
 ("Matrix 1999 SKdab 1080p.mkv", "SK", "FHD"),
 ("Matrix 1999 Sk dabing.mkv", "SK", "-"),
 ("Matrix 1999 Cz dabing 1080p.mkv", "CZ", "FHD"),
 ("Matrix 1999 CZtit 1080p.mkv", "?/EN", "FHD"),
 ("Matrix 1999 EN cz titulky 1080p.mkv", "EN", "FHD"),
 ("Matrix 1999 dabing 1080p.mkv", "CZ", "FHD"),
 ("Matrix 1999 1080pHEVC CZ.mkv", "CZ", "FHD"),
 ("Matrix 1999 BRRip xvid CZ.avi", "CZ", "SD"),
 ("Matrix 1999 TVRip CZ.avi", "CZ", "SD"),
 ("Matrix 1999 FullHD CZ.mkv", "CZ", "FHD"),
 ("Matrix 1999 CZ HDTV.mkv", "CZ", "HD"),
 ("Matrix 1999 m1080p CZ.mkv", "CZ", "FHD"),
 ("Matrix 1999 CZ.SK.EN 1080p.mkv", "SK", "FHD"),
 ("Matrix 1999 cz,sk,en 1080p.mkv", "SK", "FHD"),
]
func lang(_ s: String) -> String { let l = LangDetector.classify([s], addonName: "Webshare"); return l == .other ? "INY" : l.badge }
func q(_ s: String) -> String { ["-","SD","HD","FHD","4K"][VideoQuality.detect([s])] }
var badL = 0, badQ = 0
for (n, l, k) in names { let a = lang(n), b = q(n); let okL = l.contains(a), okQ = k == b
  if !okL { badL += 1 }; if !okQ { badQ += 1 }
  print((okL ? "ok  " : "ZLE ") + (okQ ? "ok  " : "ZLE "), n, "→", a, b, okL && okQ ? "" : "   (cakane \(l) \(k))") }
print("zly jazyk: \(badL)/\(names.count), zla kvalita: \(badQ)/\(names.count)")

// Kinozáznamy: kde skončia v poradí?
func st(_ t: String) -> StreamItem { try! JSONDecoder().decode(StreamItem.self, from: Data("{\"title\":\"\(t)\",\"url\":\"http://x/a\"}".utf8)) }
let man = try! JSONDecoder().decode(AddonManifest.self, from: Data(#"{"id":"a","name":"Webshare","resources":["stream"]}"#.utf8))
let r = RankedStreams.build(from: [StreamGroup(addon: InstalledAddon(manifestURL: URL(string:"http://a/manifest.json")!, manifest: man), streams:
  ["Novinka 2026 720p WEB-DL CZ 3.1 GB", "Novinka 2026 1080p HDTS CZ 2.2 GB", "Novinka 2026 1080p CAM CZ 1.9 GB", "Novinka 2026 1080p WEB-DL CZ 0.7 GB", "Novinka 2026 1080p WEB-DL CZ 7.8 GB"].map(st))])
print("--- poradie zdrojov:"); for (i, x) in r.items.enumerated() { print("  \(i+1).", x.originalText) }
