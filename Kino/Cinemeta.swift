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
}
