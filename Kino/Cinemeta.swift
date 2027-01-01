import Foundation

/// Cinemeta zabudovaná v Kine: zoznamy na Domov, hľadanie a časti seriálov. Pýta sa jej servera ako addonu, netreba ju však inštalovať.
/// Kto má aj jej addon, používa ten; po jeho odstránení sa nič nezmení.
enum Cinemeta {
    static let addon = InstalledAddon(manifestURL: URL(string: "https://v3-cinemeta.strem.io/manifest.json")!,
                                      manifest: AddonManifest(id: "com.linvo.cinemeta", name: "Cinemeta",
                                                              resources: ["catalog", "meta"].map { ResourceDecl(name: $0) },
                                                              types: ["movie", "series"], catalogs: catalogs, idPrefixes: ["tt"]))

    private static let catalogs: [CatalogDecl] = {
        func list(_ type: String, _ id: String, _ name: String, _ extra: [String]) -> CatalogDecl {
            CatalogDecl(type: type, id: id, name: name, extra: extra.map { CatalogDecl.ExtraDecl(name: $0) })
        }
        return [list("movie", "top", "Populárne", ["search", "skip"]), list("series", "top", "Populárne", ["search", "skip"]),
                list("movie", "imdbRating", "Odporúčané", ["skip"]), list("series", "imdbRating", "Odporúčané", ["skip"])]
    }()

    private struct Rated: Decodable {
        let meta: Lossy<MetaItem>?
        let metasDetailed: [Lossy<MetaItem>]?
    }

    /// Hodnotenie z IMDb, 0 až 10. nil = Cinemeta neodpovedala, `.some(nil)` = titul hodnotenie nemá.
    static func rating(_ imdb: String, isMovie: Bool) async -> Double?? {
        // Celý seriál by mal aj stovky častí, tento zoznam má len posledné.
        let path = isMovie ? "meta/movie/\(imdb)" : "catalog/series/last-videos/lastVideosIds=\(imdb)"
        guard let url = URL(string: AddonClient.baseString(addon.manifestURL) + "/\(path).json"),
              let (data, resp) = try? await AddonClient.session.data(from: url), (resp as? HTTPURLResponse)?.statusCode == 200,
              let found = try? JSONDecoder().decode(Rated.self, from: data) else { return nil }
        let item = found.meta?.value ?? found.metasDetailed?.compactMap(\.value).first
        return .some(item?.id == imdb ? Rating.value(item?.imdbRating) : nil)
    }
}
