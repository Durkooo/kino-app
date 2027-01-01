import Foundation

/// Filmy na jednu tému (lúpeže, vesmír…) alebo slovenské a české filmy. Vyberá ich TMDB, preto sa zoznam sám dopĺňa.
struct FilmTopic: Identifiable, Hashable {
    let id: String
    let title: String
    /// Jednou vetou, o čom tie filmy sú.
    let text: String
    /// IMDb ID filmu, ktorého obrázok je na karte.
    var cover = ""
    /// Kľúčové slová TMDB, stačí jedno z nich.
    var keywords: [Int] = []
    /// Film musí mať aspoň jeden z týchto žánrov. Kľúčové slovo má občas aj film, v ktorom je téma len na okraj.
    var genres: [Int] = []
    /// Žáner, ktorý film mať nesmie.
    var without: Int?
    /// Pôvodný jazyk filmu, v poradí, v akom sa dajú zoradiť.
    var languages: [String] = []

    /// Karta na Domove.
    var card: MetaItem { MetaItem(id: cover, type: "movie", name: title, poster: nil) }

    /// Čo sa pridá k otázke na TMDB.
    func query(_ sort: DiscoverModel.Sort) -> [String: String] {
        func any(_ list: [Int]) -> String { list.map(String.init).joined(separator: "|") }
        var q: [String: String] = [:]
        if !keywords.isEmpty { q["with_keywords"] = any(keywords) }
        if !genres.isEmpty { q["with_genres"] = any(genres) }
        if let without { q["without_genres"] = String(without) }
        if languages.isEmpty {
            // Film, ktorý skoro nikto nehodnotil, často ešte ani nevyšiel.
            switch sort {
            case .popular: q["vote_count.gte"] = "50"
            case .rating: q["vote_count.gte"] = "300"
            case .newest: q["vote_count.gte"] = "20"
            }
        } else {
            q["with_original_language"] = languages.joined(separator: "|")
            // Hodnotí ich málo ľudí. Krátke a študentské filmy sa vynechajú podľa dĺžky.
            q["with_runtime.gte"] = "60"
            switch sort {
            case .popular: q["vote_count.gte"] = "3"
            case .rating: q["vote_count.gte"] = "30"
            case .newest: q["vote_count.gte"] = "1"
            }
        }
        return q
    }
}

extension FilmTopic {
    /// Slovenské a české filmy, na Domove majú vlastný riadok. Dokumenty sú vynechané, medzi novinkami by ich bola väčšina.
    static let local = FilmTopic(id: "sk-cz", title: "Slovenské a české filmy", text: "Filmy nakrútené po slovensky alebo po česky.",
                                 without: 99, languages: ["sk", "cs"])

    /// Kľúčové slová sú overené na stránkach TMDB a zoznamy skúšané na 5 000 filmoch.
    static let all: [FilmTopic] = [
        FilmTopic(id: "lupeze", title: "Lúpeže", text: "Dokonalý plán, partia odborníkov a trezor, ktorý sa nedá otvoriť.",
                  cover: "tt0240772", keywords: [10051, 159343]),
        FilmTopic(id: "vesmir", title: "Vesmír", text: "Lety ku hviezdam, stratené posádky a cudzie planéty.",
                  cover: "tt0816692", keywords: [9882, 3801, 14626, 4040, 156039]),
        FilmTopic(id: "cas", title: "Cestovanie v čase", text: "Návraty do minulosti, skoky do budúcnosti a dni, ktoré sa opakujú.",
                  cover: "tt0088763", keywords: [4379, 10854]),
        FilmTopic(id: "skutocne", title: "Podľa skutočnej udalosti", text: "Príbehy, ktoré sa naozaj stali.",
                  cover: "tt2084970", keywords: [9672]),
        FilmTopic(id: "superhrdinovia", title: "Superhrdinovia", text: "Mimoriadne schopnosti, masky a záchrana sveta.",
                  cover: "tt0848228", keywords: [9715]),
        FilmTopic(id: "spioni", title: "Špióni", text: "Tajní agenti, dvojitá hra a misie, o ktorých sa nesmie vedieť.",
                  cover: "tt4912910", keywords: [470, 4289]),
        FilmTopic(id: "vrah", title: "Kto je vrah?", text: "Prípad, v ktorom je podozrivý každý a pravda príde až na konci.",
                  cover: "tt8946378", keywords: [12570]),
        FilmTopic(id: "prezitie", title: "Boj o prežitie", text: "Ľudia proti prírode, zime, hladu a času.",
                  cover: "tt1663202", keywords: [10349]),
        FilmTopic(id: "po-konci", title: "Po konci sveta", text: "Ako vyzerá život, keď sa svet, ktorý poznáme, skončil.",
                  cover: "tt1392190", keywords: [4458]),
        FilmTopic(id: "katastrofy", title: "Katastrofy", text: "Zemetrasenia, tornáda, záplavy a všetko, čo príde naraz.",
                  cover: "tt0319262", keywords: [5096, 189411], genres: [28, 12, 53, 18], without: 35),
        FilmTopic(id: "druha-vojna", title: "Druhá svetová vojna", text: "Front, odboj aj obyčajní ľudia vo vojne.",
                  cover: "tt0120815", keywords: [1956], genres: [10752, 18, 53, 28, 36]),
        FilmTopic(id: "mafia", title: "Mafia", text: "Ponuky, ktoré sa neodmietajú.",
                  cover: "tt0068646", keywords: [10391]),
        FilmTopic(id: "seriovi-vrahovia", title: "Sérioví vrahovia", text: "Vyšetrovatelia o krok za niekým, kto neprestane sám.",
                  cover: "tt0114369", keywords: [10714]),
        FilmTopic(id: "roboti", title: "Roboti a umelá inteligencia", text: "Stroje, ktoré začali myslieť.",
                  cover: "tt0343818", keywords: [310, 14544]),
        FilmTopic(id: "dinosaury", title: "Dinosaury", text: "Praveké obry medzi ľuďmi aj vo vlastnom svete.",
                  cover: "tt0107290", keywords: [12616], genres: [12, 28, 878, 16, 10751]),
        FilmTopic(id: "kuzla", title: "Kúzla a čarodejníci", text: "Čarovné školy, prútiky a dávne zaklínadlá.",
                  cover: "tt0241527", keywords: [2343, 177912], genres: [14]),
        FilmTopic(id: "pirati", title: "Piráti", text: "Lode, poklady a kapitáni, ktorým sa nedá veriť.",
                  cover: "tt0325980", keywords: [12988], genres: [12, 14, 16, 10751]),
        FilmTopic(id: "auta", title: "Rýchle autá", text: "Preteky na okruhu aj v nočných uliciach.",
                  cover: "tt1979320", keywords: [830, 9666, 159953, 298953]),
        FilmTopic(id: "sport", title: "Šport", text: "Cesta na vrchol, prehry a jeden posledný zápas.",
                  cover: "tt0075148", keywords: [6075], genres: [18]),
        FilmTopic(id: "bojove-umenia", title: "Bojové umenia", text: "Kung-fu, karate a súboje, pri ktorých sa nedýcha.",
                  cover: "tt0190332", keywords: [779], genres: [28]),
        FilmTopic(id: "zombici", title: "Zombíci", text: "Mŕtvi vstali a živých ubúda.",
                  cover: "tt0816711", keywords: [12377], genres: [27, 28, 878]),
        FilmTopic(id: "upiri", title: "Upíri", text: "Od Draculu až po lásku na celú večnosť.",
                  cover: "tt0110148", keywords: [3133]),
        FilmTopic(id: "vazenie", title: "Útek z väzenia", text: "Múry, stráže a plán, na ktorý treba roky.",
                  cover: "tt0111161", keywords: [9777, 191047]),
        FilmTopic(id: "psy", title: "Psy", text: "Štvornohí hrdinovia pre celú rodinu.",
                  cover: "tt1028532", keywords: [15162], genres: [10751]),
    ]
}
