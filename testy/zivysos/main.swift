import Foundation
import FoundationNetworking
// Vstavaný Sosáč proti skutočnému serveru, bez účtu a bez TMDB. Adresy videí sa nevypisujú.
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func check(_ n: String, _ c: Bool) { print(c ? "ok  " : "FAIL", n); if !c { bad += 1 } }
func film(_ name: String, _ local: String?, _ year: Int) -> PlaybackTarget { PlaybackTarget(metaId: "tt1", type: "movie", name: name, poster: nil, videoId: "tt1", season: nil, episode: nil, year: year, localName: local) }
func part(_ name: String, _ local: String?, _ s: Int, _ e: Int) -> PlaybackTarget { PlaybackTarget(metaId: "tt1", type: "series", name: name, poster: nil, videoId: "tt1:\(s):\(e)", season: s, episode: e, year: nil, localName: local) }
let targets = [film("The Matrix", "Matrix", 1999), film("Moana 2", "Vaiana 2", 2024), film("Ocean's Eleven", "Dannyho parťáci", 2001), film("The Shawshank Redemption", "Vykoupení z věznice Shawshank", 1994), part("Stranger Things", nil, 4, 1), part("Friends", "Přátelé", 2, 5), film("It", "To", 2017), film("Dune", "Duna", 2021), part("Grey's Anatomy", "Chirurgové", 20, 1), film("Neexistujúci film xyzq", nil, 2020)]
await withTaskGroup(of: (Int, String).self) { g in
  for (i, t) in targets.enumerated() { g.addTask {
    let t0 = Date(), r = await SourceBridge.all(from: Sosac.addon, for: t), took = Date().timeIntervalSince(t0)
    let ranked = RankedStreams.build(from: [StreamGroup(addon: Sosac.addon, streams: r.streams)], for: TitleMatcher(t))
    var s = String(format: "== %@: %d zdrojov, %.1f s%@ %@", t.fullTitle, r.streams.count, took, r.failed ? " VYPADOK" : "", r.note ?? "")
    for x in ranked.items { s += "\n   \(x.lang.badge) \(x.summary) | \(x.stream.title ?? "-") | \(Int((x.stream.duration ?? 0) / 60)) min | titulky \(x.stream.subtitles?.items.compactMap(\.lang).joined(separator: ",") ?? "-")" }
    return (i, s + (ranked.items.count < r.streams.count ? "\n   skryté: \(r.streams.count - ranked.items.count)" : ""))
  } }
  var all: [Int: String] = [:]
  for await (i, s) in g { all[i] = s }
  for i in targets.indices { print(all[i]!) }
}
// Zoznamy a názvy rovnaké ako v addone.
let lists = Sosac.addon.manifest.catalogs ?? []
let addon = try JSONDecoder().decode(AddonManifest.self, from: try await URLSession.shared.data(from: URL(string: "https://stremio.sosac.tv/cs/manifest.json")!).0)
let old = InstalledAddon(manifestURL: URL(string: "https://stremio.sosac.tv/cs/manifest.json")!, manifest: addon)
print("vlastné zoznamy:", lists.count, "addon:", addon.catalogs?.count ?? 0)
await withTaskGroup(of: String.self) { g in
  for c in lists where c.extra?.isEmpty != false { g.addTask {
    do { let a = try await AddonClient.page(Sosac.addon, c), b = try await AddonClient.page(Sosac.addon, c, skip: a.next(after: 0) ?? 9999)
      return "\(c.name ?? "-"): \(a.count) / \(a.items.count), ďalšia \(b.items.count), bez plagátu \(a.items.filter { $0.poster == nil }.count)" } catch { return "FAIL \(c.id) \(SourceProblem(error).sentence)" }
  } }
  for await s in g { print("  ", s) }
}
func same(_ mine: [MetaItem], _ theirs: [MetaItem], _ what: String) {
  let t = Dictionary(theirs.map { ($0.id, $0) }) { a, _ in a }; var equal = 0, differ: [String] = []
  for m in mine { guard let o = t[m.id] else { continue }; if o.name == m.name && o.releaseInfo == m.releaseInfo && o.type == m.type { equal += 1 } else { differ.append("\(m.name) ≠ \(o.name)") } }
  print("\(what): spoločných \(equal + differ.count) z \(mine.count), rovnaké názvy \(equal)"); for d in differ.prefix(4) { print("     ", d) }
}
for (mine, theirs, type) in [("movies/lists/popular", "sosac2-movies-popular", "movie"), ("movies/lists/news-with-dubbing", "sosac2-movies-news-with-dubbing", "movie"), ("serials/lists/popular", "sosac2-series-popular", "series"), ("episodes/lists/news-with-dubbing", "sosac2-series-news-with-dubbing", "series")] {
  do { let a = try await AddonClient.page(Sosac.addon, lists.first { $0.id == mine }!).items; let b = try await AddonClient.page(old, CatalogDecl(type: type, id: theirs)).items; same(a, b, mine) } catch { print("porovnanie", mine, SourceProblem(error).sentence) }
}
for id in ["sosac2_882:serials", "sosac2_123457:episodes"] { do {
  let a = try await AddonClient.meta(Sosac.addon, type: "series", id: id), b = try await AddonClient.meta(old, type: "series", id: id)
  print(id, a.name, "|", b.name, "| častí", a.videos?.count ?? 0, b.videos?.count ?? 0, "rovnaké ID:", Set(a.videos?.map(\.id) ?? []) == Set(b.videos?.map(\.id) ?? []), a.videos?.first.map { "\($0.season ?? -1)x\($0.episode ?? -1) \($0.title ?? "-")" } ?? "", "obrázok", a.videos?.first?.thumbnail != nil) } catch { check("\(id) \(error)", false) } }
// Zdroje pod tým istým ID
for id in ["sosac2_123457:20:1"] { let a = try? await AddonClient.streams(Sosac.addon, type: "series", id: id), b = try? await AddonClient.streams(old, type: "series", id: id); print(id, a?.compactMap(\.title) ?? [], b?.compactMap(\.title) ?? []) }
if let m = try? await AddonClient.page(Sosac.addon, lists[0], search: "matrix").items.first { print(m.id, m.name, m.runtime ?? "-", m.imdbRating ?? "-", m.genres ?? [], m.poster?.hasPrefix("https://") == true, m.aliases)
  let a = try await AddonClient.streams(Sosac.addon, type: "movie", id: m.id), b = try await AddonClient.streams(old, type: "movie", id: m.id); print("   popisy:", a.compactMap(\.title), b.compactMap(\.title), "titulky addonu:", b.first?.subtitles?.items.compactMap(\.lang) ?? [])
  let both = RankedStreams.build(from: [StreamGroup(addon: old, streams: b), StreamGroup(addon: Sosac.addon, streams: a)], for: TitleMatcher(film("The Matrix", "Matrix", 1999))); print("   spolu v zozname:", both.items.map { "\($0.addonName) \($0.stream.title ?? "")" }, "náhrady:", both.copies.count)
  if let s = a.first(where: { !($0.subtitles?.items.isEmpty ?? true) })?.subtitles?.items.first, let u = URL(string: s.url) { let (d, r) = try await URLSession.shared.data(from: u); print("   titulky:", (r as? HTTPURLResponse)?.statusCode ?? 0, d.count, String(decoding: d, as: UTF8.self).contains("-->")) } }
let who = SourceAccount(login: "kinoskuska\(UInt32.random(in: 1...UInt32.max))", password: String(repeating: "0", count: 32))
do { _ = try await Sosac.login(who); check("prešiel?!", false) } catch { print("vymyslený účet:", SourceProblem(error).sentence) }
do { _ = try await Sosac.ticket(for: "sosac:6fcb548442d588f6dd73/CZ/HD", login: SourceLogin(session: ServiceConnection.form([("login", who.login), ("password", who.password)]), credit: SourceCredit(unlimited: true, bytes: 0))); check("lístok?!", false) } catch { print("odkaz bez účtu:", SourceProblem(error).sentence) }
do { let t = try await Sosac.ticket(for: "sosac:6fcb548442d588f6dd73/CZ/HD", login: SourceLogin(session: "", credit: SourceCredit(unlimited: true, bytes: 0))); print("anonymný odkaz na ukážku:", t.url.scheme ?? "", t.url.host?.hasSuffix(".streamuj.tv") == true, t.url.pathExtension) } catch { print("anonymne:", SourceProblem(error).sentence) }
print(bad == 0 ? "VSETKO OK" : "CHYBY \(bad)")
