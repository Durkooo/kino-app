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

## Stav: ROZPRACOVANÉ – Javisko sa nasadzuje do appky

Používateľ návrh 1 Javisko schválil slovami „Nasad to“ (Apple TV aj iPhone, presne v podobe z plátna: Domov, žánre, filmy v žánri, detail).
Nič, čo appka vie, nesmie zmizať. Dohodnutá stavba:

- **Údaje:** `Stage.swift` (typy, farba podľa obrázka, zoznam strán, text zdroja), rozšírený `LocalTitle` (pozadie, obrázok na výšku bez textu,
  hodnotenie, dĺžka, žánre, pôvodný jazyk), pevný zoznam žánrov so slovenskými názvami (`Genres`).
- **Apple TV:** namiesto systémovej lišty vlastná ponuka piatich ikon vpravo hore (stále na jednom mieste, zmizne po otvorení detailu).
  Domov = platformy, pod nimi žánre, veľký obrázok titulu s fokusom, dole riadky kariet na šírku (pokračovať, nové časti, dabing, objavovanie, katalógy).
  Po výbere platformy alebo žánru = triedenie, Filmy/Seriály a rad plagátov. Žáner sa vyberá stlačením, nie samotným prechodom.
  Tlačidlo Menu: zrušiť žáner → až potom von z appky; z ostatných záložiek na Domov.
- **iPhone:** zvislé listovanie veľkými obrázkami, platformy, Filmy / Seriály / Žánre / Katalógy, dlaždice žánrov, vlastná spodná ponuka.
- **Detail:** Pokračovať od… (hneď hrá), Od začiatku, Zdroje, Do zoznamu, zlatý riadok s najlepším zdrojom, podobné filmy.
- Celá appka je tmavá, poďakovanie TMDB je v Nastaveniach.

Otázka používateľa (25. 12. 2026): dať appku aj na Android a Tizen (má projektor Samsung Freestyle 2). Odpoveď: ide to len ako nové samostatné
appky; bez výslovného súhlasu nezačínať.

### Predchádzajúce buildy

- **Build A** `df3f984`: triedenie zdrojov a odhad kvality. Oba archívy (iOS, tvOS) úspešné.
- **Build B** `5ffbf3f`: ostatných deväť návrhov. Oba archívy úspešné, bez chýb a varovaní.
- **Build C** `15f92dd`: platformy úplne hore na Domove a medzi nimi prvá dlaždica „Všetky“. Oba archívy úspešné.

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

### Platformy na Domove (build C)

- Poradie na Domove: platformy → pokračovať v pozeraní, nové časti, dabing → Filmy / Seriály / Katalógy addonov → žánre → výsledky.
- Po výbere platformy sa rozpozerané, nové časti, dabing aj „Katalógy addonov“ skryjú, aby boli jej tituly hneď pod dlaždicami.
  „Všetky“ alebo druhé ťuknutie na vybranú platformu ich vráti. Bez TMDB kľúča dlaždice nie sú a nič sa neskrýva (`HomeView.platform`).
- `DiscoverModel.setType` platformu nechá, zruší len žáner. `setProvider` s tou istou hodnotou načíta znova iba vtedy, keď je zoznam prázdny.
- `refreshesEpisodes()` je preto na celom Domove, nie v riadku „Nové časti“. Zoznam šiestich platforiem je pevný (Rakuten a Canal+ sú na želanie preč).

### Sosáč – overené správanie (adresa bez osobného ID: `https://stremio.sosac.tv/cs`)

- 20 katalógov na Domov (9 filmových, 11 seriálových); „Historie“, „Rozkoukané“ a „Vaše oblíbené“ sú podľa používateľa.
- Strana má mať 100 titulov, v skutočnosti 96 až 100 aj uprostred; `skip` musí byť násobok 100.
- `imdbRating` je v percentách („90“ = 9,0), `runtime` je „97 min“. Názov: „Temný rytíř - (The Dark Knight) - CZ - (2008)“.
- ID: `sosac2_…:movies`, `sosac2_…:serials` (časti `sosac2_141:1:1`), katalógy epizód majú záznam na každú časť `sosac2_…:episodes`,
  ich `meta` sa volá „… - (2005) - 23x5“ a nemá `videos`. Streamy dáva len podľa vlastných ID, na `tt…` vráti prázdno.

### Skúšky

`all.sh` spustí všetko (štyri naraz, asi minúta). `t18` = katalógy, prepojenie, presun histórie, samočistenie; `t19` = značky, ukladanie,
ďalší diel, dabing, „Stále pozeráte?“, platformy; obe používajú umelý svet `t18/srv.py`. `opak/beh.sh <test> <port>` opakuje už skompilovanú skúšku
(do kópie programu `opak/run<port>` sa `sed`om vpíše iný, rovnako dlhý port).
Na Linuxe `URLSessionTask.cancel()` vie uviaznuť, keď otázka práve dobieha (chyba tamojšej knižnice, nie appky); preto `stubs/Siet.swift`.

## Čo už appka vie (nenavrhovať znova)

Jeden prehrávač (VLC), náhradné zdroje, automatické české titulky, nahrávky z kina na konci, len Full HD/HD do 20 GB,
strážca dabingu, kalendár seriálov, časovač vypnutia, stav addonov, naposledy hľadané, herci a režiséri, záložka Návrhy
(posledných 10 filmov), odstránenie z rozpozeraných, snímková frekvencia na Apple TV, zlučovanie zoznamov cez iCloud
a všetko z buildov A a B vyššie.

Už ponúknuté, nevybraté (nepredstavovať ako nové): prehrať jedným ťuknutím z detailu, označiť ako pozreté, plagáty do pamäte, preskočenie
úvodu, šetrenie dát mimo Wi-Fi, sťahovanie, ovládanie zo zamknutej obrazovky a slúchadiel, triedenie Môjho zoznamu, gestá na iPhone,
rýchlosť prehrávania, detský režim, upozornenie na novú časť, pustenie na TV z iPhonu, hlasnejší zvuk, prehľad histórie, zapamätaný jazyk
seriálu, ďalšie filtre na Domove, náhodný výber, ukážka, páči/nepáči sa, vlastné zoznamy, profily, vlastné pravidlá zdrojov, farba titulkov,
Siri a skratky, widget a Top Shelf, pauza pri hovore, väčšia vyrovnávacia pamäť, priblíženie na celú obrazovku iPhonu.
