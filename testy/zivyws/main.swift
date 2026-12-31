import Foundation
import FoundationNetworking
// Hotové hľadanie proti skutočnému Webshare, bez účtu a bez TMDB. Adresy súborov sa nevypisujú.
setvbuf(stdout, nil, _IOLBF, 0)
func film(_ name: String, _ local: String?, _ year: Int) -> PlaybackTarget { PlaybackTarget(metaId: "tt1", type: "movie", name: name, poster: nil, videoId: "tt1", season: nil, episode: nil, year: year, localName: local) }
func part(_ name: String, _ local: String?, _ s: Int, _ e: Int) -> PlaybackTarget { PlaybackTarget(metaId: "tt1", type: "series", name: name, poster: nil, videoId: "tt1:\(s):\(e)", season: s, episode: e, year: nil, localName: local) }
let targets = [film("The Matrix", "Matrix", 1999), film("Moana 2", "Vaiana 2", 2024), film("Ocean's Eleven", "Dannyho parťáci", 2001), film("The Shawshank Redemption", "Vykoupení z věznice Shawshank", 1994), part("Stranger Things", nil, 4, 1), part("Friends", "Přátelé", 2, 5), film("It", "To", 2017), film("Dune", "Duna", 2021), film("Neexistujúci film xyzq", nil, 2020)]
for t in targets {
  let t0 = Date(), r = await FileSearch.find(t, in: Webshare.self), t1 = Date(), picked = FileSearch.pick(r.files, r.title), kept = await Webshare.detailed(picked, for: r.title)
  let ranked = RankedStreams.build(from: [StreamGroup(addon: Webshare.addon, streams: kept.map(\.stream))], for: r.title)
  let better = zip(picked, picked).filter { p, _ in LangDetector.classify([p.name], addonName: "") == .unknown && kept.first { $0.id == p.id }?.lang != nil }.count
  print(String(format: "== %@: našlo sa %d, vybrané %d, po údajoch %d, v zozname %d, neisté %d, iný jazyk %d, veľké %d, jazyk navyše %d, hľadanie %.1f s, údaje %.1f s%@", t.fullTitle, r.files.count, picked.count, kept.count, ranked.items.count, ranked.unsure.count, ranked.hiddenOtherLanguage, ranked.hiddenTooBig, better, t1.timeIntervalSince(t0), Date().timeIntervalSince(t1), r.failed ? " VYPADOK" : ""))
  for x in ranked.items.prefix(6) { print("  ", x.lang.badge, x.stream.lang.map { "(\($0.badge))" } ?? "", x.summary, "|", x.stream.behaviorHints?.filename ?? "") }
  if !ranked.unsure.isEmpty { print("   neisté:", ranked.unsure.prefix(4).map { $0.stream.behaviorHints?.filename ?? "" }.joined(separator: " | ")) }
}
do { _ = try await Webshare.account(name: "kinoskuska\(UInt32.random(in: 1...UInt32.max))", password: "x"); print("vymyslený účet prešiel?!") } catch { print("vymyslený účet:", SourceProblem(error).sentence) }
do { _ = try await Webshare.login(SourceAccount(login: "kinoskuska\(UInt32.random(in: 1...UInt32.max))", password: String(repeating: "0", count: 40))); print("prešiel?!") } catch { print("vymyslený odtlačok:", SourceProblem(error).sentence) }
do { let f = try await Webshare.search("Matrix 1999"); let t = try await Webshare.ticket(for: f[1].address, login: SourceLogin(session: "neplatna", credit: SourceCredit(unlimited: true, bytes: 0))); print("neplatná relácia: pomalý odkaz", t.isSlow, t.url.scheme ?? "", t.headers) } catch { print("odkaz:", SourceProblem(error).sentence) }
do { _ = try await Webshare.ticket(for: "webshare:neexistuje1", login: SourceLogin(session: "x", credit: SourceCredit(unlimited: true, bytes: 0))) } catch { print("neexistujúci súbor:", error) }
