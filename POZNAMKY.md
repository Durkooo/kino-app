# Kino – poznámky na pokračovanie

Vetva `pomocne` nie je appka. Sú v nej poznámky, testy a rozpracovaný kód, aby sa dalo pokračovať aj po vyčerpaní
limitu alebo v novom kontajneri. Appka je vo vetve `main`, push na `main` spustí build v Xcode Cloud (iOS aj tvOS)
a ten ide do TestFlightu. Text `[ci skip]` v správe commitu build nespustí.

## Ako pokračovať

1. `git clone` repozitára (vetva `main`) do `/home/user/kino-app`.
2. Rozpracované zmeny: `git fetch origin pomocne && git show origin/pomocne:rozpracovane.patch | git apply`
   (platí pre commit zapísaný v `rozpracovane.zaklad`; prázdny súbor = nič nie je rozpracované).
3. Testy: skopírovať `testy` do `<pracovný priečinok>/tc`, spustiť `./priprava.sh` (stiahne prekladač Swiftu),
   potom `./all.sh` (všetko, asi minútu). `./check.sh` = typová kontrola iOS aj tvOS proti vlastným náhradám SwiftUI,
   `./bt.sh <test> <zdroje…>` = jeden test. Skutočný Xcode ani zariadenia tu nie sú.
4. Priebežné uloženie: `uloz.sh "čo sa zmenilo"`.
5. Stav buildu: `gh api repos/Durkooo/kino-app/commits/<sha>/check-runs`. Nový push zruší bežiaci build.

## Pravidlá

- Odpovedať po slovensky, stručne. Texty v appke bez rodu („Pretože ste pozerali“).
- Bez pull requestov, priamo na `main`. Výsledok buildu overiť vždy sám, nepýtať sa naň.
- Do repozitára (je verejný) nikdy kľúče, tokeny, adresy addonov s osobnými parametrami ani odkazy na videá.
- Robiť len to, čo bolo odsúhlasené; ďalšie nápady najprv ponúknuť.

## Stav: Javisko je v appke (build D, commit `233cbdc`)

Používateľ návrh 1 Javisko schválil slovami „Nasad to“ (Apple TV aj iPhone, v podobe z plátna: Domov, žánre, filmy v žánri, detail).
Výsledok buildu je nižšie v „Predchádzajúce buildy“. Rozpracované nie je nič.

Otázka používateľa (25. 12. 2026): dať appku aj na Android a Tizen (má projektor Samsung Freestyle 2). Odpoveď: ide to len ako nové samostatné
appky; bez výslovného súhlasu nezačínať.

### Ako funguje Javisko (build D)

**Údaje**

- `Stage.swift`: `StageTitle` (titul), `StageInfo` (rok, dĺžka, žánre, hodnotenie, popis, obrázky), `StageItem` (karta alebo strana na Domove),
  `StagePages` (poradie strán na iPhone), `StageTint` (tmavá farba z obrázka), `RankedStream.headline` („Slovenský dabing · Full HD · 4,2 GB“).
- `StageStore.swift`: podrobnosti titulov, týždeň v `stage.json` (Caches), najviac 400. `Pictures.swift`: `PictureStore` (pamäť, disk, internet).
- `Genres.swift`: pevný zoznam žánrov TMDB so slovenskými názvami, `counterpart` ich mení pri prepnutí Filmy / Seriály.
- `GenrePictures.swift`: obrázky na dlaždice žánrov (iPhone), týždeň v `genre-pictures.json`.
- `SourceSearch.swift`: jedno hľadanie zdrojov pre detail aj prehrávač, 10 minút sa použije znova.
- `DiscoverModel`: `genre` (vždy jeden), `provider`, `browsing` (všetky filmy alebo seriály bez žánru, len iPhone), `isList` = namiesto Domova je zoznam,
  `popular` (strany na iPhone), `fillsHome` (iPhone = false: po zavretí zoznamu nič nesťahuje).

**Apple TV** (`TVMenu.swift`, `TVHome.swift`)

- Ponuka piatich ikon vpravo hore je vlastná, po otvorení detailu zmizne. Späť: zruší žáner aj platformu (naspäť na Domov) → ponuka → von z appky.
- Domov: platformy, žánre, veľký obrázok titulu, na ktorom je výber, dole riadky (pokračovať, nové časti, dabing, objavovanie, katalógy).
- **Pohyb výberu riadi systém**, appka ho nikdy nepresúva pri každom kroku. `RowSnap` a `HeroSnap` len určia, kde sa posúvanie zastaví;
  `ScrollSpot.settle` dorovná miesto, len keď sa systém nepohol alebo zastavil inde. Posúvať naraz aj programovo trhá.
  V `RowSnap` rozhoduje stred riadka, nie smer: podľa smeru by riadky preskakovali aj pri pohybe do strán.
- Riadky sú obyčajný `VStack` (v `LazyVStack` by výber riadok, ktorý ešte nevznikol, preskočil), vzdialenejšie než dva sú prázdne miesto.
- Po spustení má byť výber na prvej karte: žiadosť sa opakuje (150, 250, 400, 600 ms), jedna by sa mohla stratiť.
- Lišty (platformy, žánre, ponuka): keď sa na ne príde zvonka, výber skočí na zvolené tlačidlo.
- **Podržanie** (`HoldMenu.swift`): `HoldButton` a `TitleButton`. Na iPhone `contextMenu`, na telke otázka (`confirmationDialog`), lebo systémová ponuka
  sa na vlastných kartách nemusí ukázať. `RemoteHold` je jeden systémový `UILongPressGestureRecognizer` v okne; po pustení príde ešte obyčajné
  stlačenie a to sa vynechá (`isHeld`).

**iPhone** (`PhoneHome.swift`)

- Zvislé listovanie stranami s jedným titulom, hore platformy a Filmy / Seriály / Žánre / Katalógy. Spodná lišta je systémová (na iOS 26 sklenená),
  v detaile zmizne. Žánre sú dlaždice s obrázkom, po výbere veľký prvý film, triedenie a plagáty.

**Detail** (`DetailView.swift`)

- „Prehrať“ a klik na časť pustia rovno najlepší zdroj, zoznam je pod „Zdroje“ (pri časti: podržať → „Vybrať zdroj“). „Od začiatku“ len pri rozpozeranom.
- Zdroj sa hľadá vopred a jeho popis je na obrazovke; po návrate z prehrávača ostáva, kým sa neoverí znova.
- Celá appka je tmavá (`UIUserInterfaceStyle`), poďakovanie TMDB je v Nastaveniach.

Odtiaľto sa nedá overiť: skutočný vzhľad, pohyb výberu a podržanie na Apple TV, listovanie na iPhone.

### Predchádzajúce buildy

- **Build A** `df3f984`: triedenie zdrojov a odhad kvality. Oba archívy (iOS, tvOS) úspešné.
- **Build B** `5ffbf3f`: ostatných deväť návrhov. Oba archívy úspešné, bez chýb a varovaní.
- **Build C** `15f92dd`: platformy úplne hore na Domove a medzi nimi prvá dlaždica „Všetky“. Oba archívy úspešné.
- **Build D** `233cbdc`: Javisko na Apple TV aj iPhone. Oba archívy úspešné, bez chýb a varovaní. Na zariadeniach zatiaľ nevyskúšané.

### Grafické návrhy vzhľadu

Na žiadosť vzniklo päť návrhov vzhľadu, každý má Domov a detail pre Apple TV aj iPhone. Sú na súkromnom plátne
„Kino – 5 nových návrhov vzhľadu“ (medzi artefaktmi účtu; ďalšie zmeny robiť na ňom, nezakladať nové plátno):
1 Javisko, 2 Kanály, 3 Titulky, 4 Nástenka, 5 Regál. Filmy v nich sú vymyslené. **Vybrané je číslo 1, Javisko.**

Pre Javisko je hotové aj triedenie podľa žánrov (vlastný riadok na plátne):

- Apple TV (podľa označeného miesta na obrázku): žánre sú stále v jednom vodorovnom riadku hneď pod platformami, na Domove aj pri filmoch;
  tlačidlo „Žánre“ ani zoznam vľavo už nie sú. Prvé je „Všetky žánre“ (= bežný Domov s rozpozeranými). Po výbere žánru je na pozadí jeho prvý
  film, pod ním „Populárne / Najlepšie hodnotené / Najnovšie“, prepínač Filmy / Seriály a plagáty. Riadok sa posúva za vybraným žánrom.
  Biela = kde je práve zameranie, polopriehľadná = čo je zvolené.
  Žánre majú presne taký vzhľad ako platformy (na želanie): obyčajný text rovnakej veľkosti, bez tmavého pásu, zvolený v rovnakej bubline.
  Riadok ide až po okraj obrazovky; vrch obrázka je stmavený, aby bol text čitateľný aj na svetlom pozadí.
- iPhone: pod platformami „Filmy“, „Seriály“, „Žánre“ → mriežka obrázkových dlaždíc → veľký prvý film žánru, triedenie a plagáty v troch stĺpcoch.
- Pri filme v zozname žánru je vždy napísaný aj zvolený žáner.

Na zariadení sa odtiaľto nedá overiť: vzhľad, fokus a dlhé podržanie na Apple TV, skutočné odpovede TMDB a Webshare.

### Ako funguje triedenie zdrojov (build A)

- `TitleMatch.swift` porovná názov súboru s titulom: správny / možno iný / iný (testy `t16`, `t17`).
- `TitleFacts.swift` zistí z TMDB ostatné diely série a podobne nazvané filmy, výsledok drží `LocalTitles.matcher(for:credential:)`.
- `AddonStore.ranked(for:patience:onPartial:)` vracia `RankedStreams` (`items`, `unsure`, `others`, `hiddenSD`, `pool(for:)`).
- `VideoQuality.estimate` odhaduje kvalitu („asi HD“). Strážca dabingu ráta len správne súbory, kľúč `dubbing.v2`.

### Ako funguje build B

- **Katalógy** (`Catalogs.swift`, `CatalogViews.swift`): `CatalogRowsModel` načíta všetky katalógy, najviac 4 naraz, až po otvorení
  „Katalógy addonov“, obnoví po 3 hodinách; po chybe ostane starý riadok. `CatalogListModel` stránkuje celý zoznam.
- **Prepojenie na IMDb** (`TitleLinks.swift`, súbor `links.json` v Caches): vlastné ID addonu → IMDb ID podľa názvov, roka a dĺžky.
  Seriál sa prepojí, len keď k nemu Cinemeta má zoznam častí a addon odpovedal na údaje (inak by sa z jednej časti stal celý seriál).
  `LibraryStore.adopt` presunie históriu aj miesto v zozname; starý záznam ostane ako „náhrobok“ (`moved`), aby ho nevrátilo druhé
  zariadenie. `SourceBridge.resolve` známe vlastné ID použije rovno, bez hľadania.
- **Značky a ukladanie** (`PosterTitle.swift`, `Watchlist.swift`, `TitleCard` v `Components.swift`): `TitleIndex` = čo je pozreté a uložené,
  `TitleIDs` = TMDB ID → IMDb ID (súbor `title-ids.json`), `WatchlistManager.set(_:saved:…)` a `identify` (na pozadí 5 s po štarte).
- **Návrhy**: ďalšie diely prvé (`sequels(of:)`, najviac 3, len už vydané), dabing pod plagátom (`DubbingHints.swift`, len viditeľné filmy,
  po jednom, najviac 40 na otvorenie, `dubbing-hints.json`). Pamäť návrhov je `recommendations-2.json`.
- **Seriál na správnej časti**: `DetailView(item:part:)`, `Episodes.split`, „Predchádzajúce časti (n)“.
- **„Stále pozeráte?“**: `StillWatching.swift` + `PlayerRouter.askScreen`. **Môj zoznam sa čistí sám**: `LibraryStore.removeWatched`.

### Platformy na Domove (build C; vzhľad nahradilo Javisko)

- Poradie na Domove: platformy → pokračovať v pozeraní, nové časti, dabing → Filmy / Seriály / Katalógy addonov → žánre → výsledky.
- Po výbere platformy sa rozpozerané, nové časti, dabing aj „Katalógy addonov“ skryjú, aby boli jej tituly hneď pod dlaždicami.
  „Všetky“ alebo druhé ťuknutie na vybranú platformu ich vráti. Bez TMDB kľúča dlaždice nie sú a nič sa neskrýva (`HomeView.platform`).
- `DiscoverModel.setType` platformu nechá, zruší len žáner. `setProvider` s tou istou hodnotou načíta znova iba vtedy, keď je zoznam prázdny.
- `refreshesEpisodes()` a `refreshesDubbing()` sú na celom Domove. Zoznam šiestich platforiem je pevný (Rakuten a Canal+ sú na želanie preč).

### Sosáč – overené správanie (adresa bez osobného ID: `https://stremio.sosac.tv/cs`)

- 20 katalógov na Domov (9 filmových, 11 seriálových); „Historie“, „Rozkoukané“ a „Vaše oblíbené“ sú podľa používateľa.
- Strana má mať 100 titulov, v skutočnosti 96 až 100 aj uprostred; `skip` musí byť násobok 100.
- `imdbRating` je v percentách („90“ = 9,0), `runtime` je „97 min“. Názov: „Temný rytíř - (The Dark Knight) - CZ - (2008)“.
- ID: `sosac2_…:movies`, `sosac2_…:serials` (časti `sosac2_141:1:1`), katalógy epizód majú záznam na každú časť `sosac2_…:episodes`,
  ich `meta` sa volá „… - (2005) - 23x5“ a nemá `videos`. Streamy dáva len podľa vlastných ID, na `tt…` vráti prázdno.

### FastShare – prieskum (nič nie je v appke, čaká sa na súhlas)

Otázka používateľa (26. 12. 2026): „Vieme spravit addon s fastshare?“ Odpoveď: áno, odporúčané je zabudovať ho priamo do Kina.
Bez výslovného súhlasu nezačínať. Stránky `fastshare.*` sú z cloudu blokované, preto je všetko nižšie len z verejných projektov, naživo neoverené.

- Adresa `https://fastshare.cz/api/api_kodi.php` (GET, odpoveď JSON), rozhranie pre doplnok do Kodi. FastShare ho môže zmeniť.
- Prihlásenie: `process=login&login=…&password=…` → `user.hash` (relácia), `user.unlimited`, `user.data.value` (kredit). Heslo je v adrese, nelogovať.
  Existujúci addon reláciu používa 55 minút, potom sa prihlási znova.
- Hľadanie ide aj bez prihlásenia: `process=search&pagination=200&term=…&adult=false` → `search.file` (zoznam, pri jednom výsledku možno objekt):
  `id`, `filename`, `download_url`, `data.value` a `data.unit` (veľkosť), `duration.value` (sekundy), `duration_f`, `resolution` (niekedy s `coded_`), `thumbnail`.
- Prehrávanie: `download_url` (server `data<číslo>.fastshare.cloud/download.php?id=…`) + `stream=1`, `session` = relácia, prípadne `filename`;
  alebo cookie `FASTSHARE`. Pretáčanie cez hlavičku `Range` tie projekty používajú.
- Účet: kredit v GB alebo neobmedzený. Kredit môže čerpať prehrávanie aj načítanie dopredu, hľadanie nie. Bez účtu len jedno sťahovanie cez formulár, občas CAPTCHA.
- Chyby: 401 a 403 = účet alebo kredit, 429 a 503 = zaneprázdnené, stránka HTML namiesto videa = kredit alebo limit.
- Návrh pre Kino: účet v Nastaveniach (iCloud ako kľúč TMDB), v `AddonStore.ranked` ďalší zdroj popri addonoch, dopyty bez diakritiky podľa slovenského,
  českého a pôvodného názvu s rokom alebo `SxxExx` (`LocalTitles`, `TitleMatch` už máme). Adresu s reláciou neukladať do histórie, pri pokračovaní ju zložiť nanovo.
- Projekty (len ako opis rozhrania, kód nekopírovať): `petomalik6-duda/fastshare-stremio-addon-v5.0-smart-ranking-engine` (addon pre Stremio, treba vlastný server,
  prihlásenie má v adrese a video ide cez server), `alluderko/fastshare-direct-test` (priečinok `v11`), `Marnyk69/FileHarmonic`, `Jirkas-prog/home-assistant-addons`.

### Skúšky

`all.sh` spustí všetko (štyri naraz, asi minúta). `t18` = katalógy, prepojenie, presun histórie, samočistenie; `t19` = značky, ukladanie,
ďalší diel, dabing, „Stále pozeráte?“, platformy; obe používajú umelý svet `t18/srv.py`. `t20` = údaje Javiska (popisy, farba, strany,
prvý zdroj), `t21` = zoznamy podľa žánrov a platforiem, populárne filmy, obrázky žánrov a spoločné hľadanie zdrojov. `opak/beh.sh <test> <port>` opakuje už skompilovanú skúšku
(do kópie programu `opak/run<port>` sa `sed`om vpíše iný, rovnako dlhý port).
Na Linuxe `URLSessionTask.cancel()` vie uviaznuť, keď otázka práve dobieha (chyba tamojšej knižnice, nie appky); preto `stubs/Siet.swift`.

## Čo už appka vie (nenavrhovať znova)

Jeden prehrávač (VLC), náhradné zdroje, automatické české titulky, nahrávky z kina na konci, len Full HD/HD do 20 GB,
strážca dabingu, kalendár seriálov, časovač vypnutia, stav addonov, naposledy hľadané, herci a režiséri, záložka Návrhy
(posledných 10 filmov), odstránenie z rozpozeraných, snímková frekvencia na Apple TV, zlučovanie zoznamov cez iCloud
a všetko z buildov A až D vyššie.

Už ponúknuté, nevybraté (nepredstavovať ako nové): označiť ako pozreté, preskočenie
úvodu, šetrenie dát mimo Wi-Fi, sťahovanie, ovládanie zo zamknutej obrazovky a slúchadiel, triedenie Môjho zoznamu, gestá na iPhone,
rýchlosť prehrávania, detský režim, upozornenie na novú časť, pustenie na TV z iPhonu, hlasnejší zvuk, prehľad histórie, zapamätaný jazyk
seriálu, ďalšie filtre na Domove, náhodný výber, ukážka, páči/nepáči sa, vlastné zoznamy, profily, vlastné pravidlá zdrojov, farba titulkov,
Siri a skratky, widget a Top Shelf, pauza pri hovore, väčšia vyrovnávacia pamäť, priblíženie na celú obrazovku iPhonu.
