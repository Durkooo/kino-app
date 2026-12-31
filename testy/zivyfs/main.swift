import Foundation
import FoundationNetworking
// Hotové hľadanie proti skutočnému FastShare, bez účtu a bez TMDB. Adresy súborov sa nevypisujú.
let FS = BuiltInSource.fastShare
setvbuf(stdout, nil, _IOLBF, 0)
func film(_ name: String, _ local: String?, _ year: Int) -> PlaybackTarget { PlaybackTarget(metaId: "tt1", type: "movie", name: name, poster: nil, videoId: "tt1", season: nil, episode: nil, year: year, localName: local) }
func part(_ name: String, _ local: String?, _ s: Int, _ e: Int) -> PlaybackTarget { PlaybackTarget(metaId: "tt1", type: "series", name: name, poster: nil, videoId: "tt1:\(s):\(e)", season: s, episode: e, year: nil, localName: local) }
let targets = [film("Moana 2", "Vaiana 2", 2024), film("Pelíšky", nil, 1999), film("Inside Out 2", "V hlavě 2", 2024), film("The Shawshank Redemption", "Vykoupení z věznice Shawshank", 1994), part("Stranger Things", nil, 4, 1), part("Ordinace v růžové zahradě 2", nil, 1, 5), film("Neexistujúci film xyzq", nil, 2020)]
for t in targets {
  let t0 = Date(), r = await FileSearch.find(t, in: FastShare.self), kept = FileSearch.pick(r.files, r.title)
  let ranked = RankedStreams.build(from: [StreamGroup(addon: FastShare.addon, streams: kept.map(\.stream))], for: r.title)
  print(String(format: "== %@: našlo sa %d, vybrané %d, v zozname %d, neisté %d, %.1f s%@", t.fullTitle, r.files.count, kept.count, ranked.items.count, ranked.unsure.count, Date().timeIntervalSince(t0), r.failed ? " VYPADOK" : ""))
  for x in ranked.items.prefix(9) { print("  ", x.lang.badge, x.summary, "|", x.stream.behaviorHints?.filename ?? "") }
  if !ranked.unsure.isEmpty { print("   neisté:", ranked.unsure.prefix(4).map { $0.stream.behaviorHints?.filename ?? "" }.joined(separator: " | ")) }
}
do {
  do { _ = try await FastShare.login(SourceAccount(login: "skuska-neexistuje-1", password: "x")); print("prihlasenie preslo?!") } catch { print("vymyslený účet:", (error as? SourceProblem)?.sentence ?? "iná chyba") }
}
