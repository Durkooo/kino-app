// Filmy podľa témy a slovenské a české filmy. Vyberá ich TMDB, preto sa zoznamy samy dopĺňajú. Prenesené z Topics.swift.

/** Slovenské a české filmy, na Domove majú vlastný riadok. Dokumenty sú vynechané, medzi novinkami by ich bola väčšina. */
export const LOCAL = { id: 'sk-cz', title: 'Slovenské a české filmy', text: 'Filmy nakrútené po slovensky alebo po česky.', without: 99, languages: ['sk', 'cs'] };

/** cover = film, ktorého obrázok je na karte; keywords = kľúčové slová TMDB, stačí jedno z nich; genres = aspoň jeden z nich film mať musí. */
export const ALL = [
  { id: 'lupeze', title: 'Lúpeže', text: 'Dokonalý plán, partia odborníkov a trezor, ktorý sa nedá otvoriť.', cover: 'tt0240772', keywords: [10051, 159343] },
  { id: 'vesmir', title: 'Vesmír', text: 'Lety ku hviezdam, stratené posádky a cudzie planéty.', cover: 'tt0816692', keywords: [9882, 3801, 14626, 4040, 156039] },
  { id: 'cas', title: 'Cestovanie v čase', text: 'Návraty do minulosti, skoky do budúcnosti a dni, ktoré sa opakujú.', cover: 'tt0088763', keywords: [4379, 10854] },
  { id: 'skutocne', title: 'Podľa skutočnej udalosti', text: 'Príbehy, ktoré sa naozaj stali.', cover: 'tt2084970', keywords: [9672] },
  { id: 'superhrdinovia', title: 'Superhrdinovia', text: 'Mimoriadne schopnosti, masky a záchrana sveta.', cover: 'tt0848228', keywords: [9715] },
  { id: 'spioni', title: 'Špióni', text: 'Tajní agenti, dvojitá hra a misie, o ktorých sa nesmie vedieť.', cover: 'tt4912910', keywords: [470, 4289] },
  { id: 'vrah', title: 'Kto je vrah?', text: 'Prípad, v ktorom je podozrivý každý a pravda príde až na konci.', cover: 'tt8946378', keywords: [12570] },
  { id: 'prezitie', title: 'Boj o prežitie', text: 'Ľudia proti prírode, zime, hladu a času.', cover: 'tt1663202', keywords: [10349] },
  { id: 'po-konci', title: 'Po konci sveta', text: 'Ako vyzerá život, keď sa svet, ktorý poznáme, skončil.', cover: 'tt1392190', keywords: [4458] },
  { id: 'katastrofy', title: 'Katastrofy', text: 'Zemetrasenia, tornáda, záplavy a všetko, čo príde naraz.', cover: 'tt0319262', keywords: [5096, 189411], genres: [28, 12, 53, 18], without: 35 },
  { id: 'druha-vojna', title: 'Druhá svetová vojna', text: 'Front, odboj aj obyčajní ľudia vo vojne.', cover: 'tt0120815', keywords: [1956], genres: [10752, 18, 53, 28, 36] },
  { id: 'mafia', title: 'Mafia', text: 'Ponuky, ktoré sa neodmietajú.', cover: 'tt0068646', keywords: [10391] },
  { id: 'seriovi-vrahovia', title: 'Sérioví vrahovia', text: 'Vyšetrovatelia o krok za niekým, kto neprestane sám.', cover: 'tt0114369', keywords: [10714] },
  { id: 'roboti', title: 'Roboti a umelá inteligencia', text: 'Stroje, ktoré začali myslieť.', cover: 'tt0343818', keywords: [310, 14544] },
  { id: 'dinosaury', title: 'Dinosaury', text: 'Praveké obry medzi ľuďmi aj vo vlastnom svete.', cover: 'tt0107290', keywords: [12616], genres: [12, 28, 878, 16, 10751] },
  { id: 'kuzla', title: 'Kúzla a čarodejníci', text: 'Čarovné školy, prútiky a dávne zaklínadlá.', cover: 'tt0241527', keywords: [2343, 177912], genres: [14] },
  { id: 'pirati', title: 'Piráti', text: 'Lode, poklady a kapitáni, ktorým sa nedá veriť.', cover: 'tt0325980', keywords: [12988], genres: [12, 14, 16, 10751] },
  { id: 'auta', title: 'Rýchle autá', text: 'Preteky na okruhu aj v nočných uliciach.', cover: 'tt1979320', keywords: [830, 9666, 159953, 298953] },
  { id: 'sport', title: 'Šport', text: 'Cesta na vrchol, prehry a jeden posledný zápas.', cover: 'tt0075148', keywords: [6075], genres: [18] },
  { id: 'bojove-umenia', title: 'Bojové umenia', text: 'Kung-fu, karate a súboje, pri ktorých sa nedýcha.', cover: 'tt0190332', keywords: [779], genres: [28] },
  { id: 'zombici', title: 'Zombíci', text: 'Mŕtvi vstali a živých ubúda.', cover: 'tt0816711', keywords: [12377], genres: [27, 28, 878] },
  { id: 'upiri', title: 'Upíri', text: 'Od Draculu až po lásku na celú večnosť.', cover: 'tt0110148', keywords: [3133] },
  { id: 'vazenie', title: 'Útek z väzenia', text: 'Múry, stráže a plán, na ktorý treba roky.', cover: 'tt0111161', keywords: [9777, 191047] },
  { id: 'psy', title: 'Psy', text: 'Štvornohí hrdinovia pre celú rodinu.', cover: 'tt1028532', keywords: [15162], genres: [10751] },
];
export const byId = id => id === LOCAL.id ? LOCAL : ALL.find(t => t.id === id);

/** Čo sa pridá k otázke na TMDB. */
export function query(t, sort) {
  const q = {};
  if (t.keywords) q.with_keywords = t.keywords.join('|');
  if (t.genres) q.with_genres = t.genres.join('|');
  if (t.without) q.without_genres = t.without;
  if (!t.languages) {
    // Film, ktorý skoro nikto nehodnotil, často ešte ani nevyšiel.
    q['vote_count.gte'] = { popular: 50, rating: 300, newest: 20 }[sort];
  } else {
    q.with_original_language = t.languages.join('|');
    // Hodnotí ich málo ľudí. Krátke a študentské filmy sa vynechajú podľa dĺžky.
    q['with_runtime.gte'] = 60;
    q['vote_count.gte'] = { popular: 3, rating: 30, newest: 1 }[sort];
  }
  return q;
}
/** Karty na Domov. */
export const CARDS = ALL.map(topic => ({ id: topic.cover, tmdb: null, type: 'movie', name: topic.title, original: null, year: null, poster: null, wide: null, rating: null, genres: [], overview: null, topic }));
