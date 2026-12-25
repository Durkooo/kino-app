import Foundation
import FoundationNetworking
// Skutočný Sosáč bez osobného ID: všetky katalógy, celý zoznam a čitateľnosť názvov. Adresy videí sa nevypisujú.
setvbuf(stdout, nil, _IOLBF, 0)
@MainActor func go() async {
  let u = URL(string: "https://stremio.sosac.tv/cs/manifest.json")!
  guard let m = try? await AddonClient.fetchManifest(u) else { print("manifest nejde"); return }
  let a = InstalledAddon(manifestURL: u, manifest: m)
  let s = (m.catalogs ?? []).filter(\.isHomeCatalog).map { CatalogSource(addon: a, catalog: $0) }
  print("vlastne ID:", m.owns("sosac2_1:movies"), "| tt:", m.owns("tt1"), "| katalogov:", s.count)
  let rows = CatalogRowsModel(), t = Date(); await rows.load(s)
  let r = rows.rows(s)
  print(String(format: "riadkov %d z %d za %.1f s, nacitava: %@", r.count, s.count, Date().timeIntervalSince(t), rows.isLoading(s) ? "ano" : "nie"))
  for x in r {
    let l = CatalogListModel(x), p = l.items.map { PosterTitle($0) }
    print("  \(x.title): poslal \(x.items.count), na obrazovke \(l.items.count), dalsia od \(x.next), bez roka \(p.filter { $0.year == nil }.count), s hodnotenim \(p.filter { $0.rating != nil }.count) | \(p[0].name) (\(p[0].year ?? 0)) ★\(p[0].ratingText ?? "–")")
  }
  // tri strany z filmového, seriálového a epizódneho katalógu
  func deep(_ x: CatalogRow) async -> String {
    let l = CatalogListModel(x); var n = [l.items.count]
    for _ in 0..<3 { await l.loadMore(); n.append(l.items.count) }
    return "\(x.title): \(n) chyba=\(l.failed) opakovane=\(l.items.count - Set(l.items.map(\.id)).count)"
  }
  let pick = [r.first { $0.items.first?.id.hasSuffix(":movies") == true }, r.first { $0.items.first?.id.hasSuffix(":serials") == true }, r.first { $0.items.first?.id.hasSuffix(":episodes") == true }].compactMap { $0 }
  await withTaskGroup(of: String.self) { g in for x in pick { g.addTask { await deep(x) } }; for await o in g { print("strany", o) } }
  // údaje jednej epizódy: číslo časti
  if let e = pick.last?.items.first, let meta = try? await AddonClient.meta(a, type: "series", id: e.id) {
    let n = SourceBridge.episode(in: meta.name); print("epizoda:", PosterTitle(meta).name, n.map { "S\($0.season)E\($0.episode)" } ?? "bez cisla", "| v katalogu s cislom:", SourceBridge.episode(in: e.name) != nil)
  }
}
await go()
