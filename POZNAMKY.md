# Kino – poznámky na pokračovanie

Vetva `pomocne` nie je appka. Sú v nej poznámky, testy a rozpracovaný kód, aby sa dalo pokračovať aj po vyčerpaní
limitu alebo v novom kontajneri. Appka je vo vetve `main`, push na `main` spustí build v Xcode Cloud (iOS aj tvOS)
a ten ide do TestFlightu. Text `[ci skip]` v správe commitu build nespustí.


## Aktualizácia v projektore (1. 1. 2027, „Neda sa mi aktualizovat v projektore“)
- Nainštalovaný balík je `79f9689`. Zo servera sa v skúške aktualizuje (aj po natvrdo vypnutom zariadení: `uloz_pad.js`), na projektore príčinu nepoznáme:
  buď sa Kino naozaj nezavrelo, alebo zlyháva sťahovanie či spustenie. Starý `start.js` chyby nikde neukáže a na diaľku sa zmeniť nedá.
- `web` `9cf9c44`: Nastavenia → **Aktualizovať Kino** (`zdroj/update.js`: nájde, stiahne, zapne, inak napíše dôvod; funguje aj v starom balíku, keď sa raz aktualizuje),
  číslo verzie ako dátum, oznam o stiahnutej verzii, `start.js` si zapíše posledný výsledok (`kino-stav`, je v Správe o chybe), vie aj bez `crypto.subtle` (dĺžky `jb`, `cb` vo `verzia.json`),
  stiahnutú verziu otvorí po návrate na Domov už po 30 s. Skúška `beh_verzia.js`.
- Používateľ dostal postup: najprv úplne zavrieť, potom nová inštalácia `kino.wgt` z Macu. Potom poslal fotku výberu „Oscar za najlepší film“ v projektore (je až od `560e4cf`) → **aktualizácia prešla**, ktorou cestou, nevieme.

## Plagáty vo výberoch v projektore (1. 1. 2027, „Nenacitalo mi plagaty filmov“)
- Výbery mali plagát len z `images.metahub.space`. Odtiaľto odpovedá, v projektore ostali karty prázdne bez názvu, teda obrázok neohlásil ani chybu: server mlčal. Prečo (sieť, DNS, operátor), nevieme.
- Web: vo výberoch ide prvý plagát z TMDB (`posterOf` v `tmdb.js`, pamätá sa), metahub je náhrada. `picture` v `ui.js` čaká na server najviac 6 s, potom skúsi ďalší zdroj, naostatok ukáže názov;
  server, ktorý mlčal, ide do konca spustenia ako posledný. Platí pre všetky plagáty. Skúška `beh_plagaty.js`.
- iPhone a Apple TV (`Themes.swift`, `PosterView`) berú výbery tiež len z metahub a náhradu nemajú. Nemenené, používateľ dostal otázku, či sa mu tam plagáty ukazujú.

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


## Plynulosť na projektore (1. 1. 2027, „Na projektore to seka“)
- `web` `05c2657` (plagáty `b3df760`), na stránke, samoaktualizácia z balíka v projektore overená.
- Používateľ potvrdil: seká sa **pohyb v appke**, nie film. Plagáty sa už ukazujú. Druhé kolo zrýchlenia (všetko len pri `body.light`):
  posun pásov a mriežok robí prehliadač (`scrollTo smooth`, pri držaní rovno na miesto), karty sa zväčšia bez prechodu, pás Domova má vlastnú vrstvu (`will-change`),
  karty pribúdajú po dvoch medzi snímkami (`feeder`, `shelfOf`), susedný riadok, údaje a veľký obrázok počkajú na pokoj (`calm`), výber po zmenách sa zisťuje raz za snímku.
- Kino si na projektore meria plynulosť (`pace` v `ui.js`) a ukáže ju v Nastavenia → Správa o chybe (riadok „Plynulosť“). Keď sa bude sekať ďalej, **pýtať fotku tejto správy**, skutočné čísla z projektora zatiaľ nemáme.
- Druhé kolo je `web` `cde8e5e`, na stránke.
- Druhé kolo, snímky nad 50 ms: doprava 0/327, nadol 1/115, nahor 1/113, držanie 0/84, späť 1/83; práca na stlačenie pri držaní 142 → 76 ms.
- `body.light` (Tizen, webOS, `app.js`): bez prelínania veľkého obrázka, bez masky riadkov a bez prechodu tieňa, vzdialené riadky Domova sa nekreslia, pri rýchlom prechádzaní sa hneď mení len text a veľký obrázok
  aj údaje prídu po 0,32 s pokoja. Všade: veľký obrázok sa rozbalí vopred (`decode`), poradie výberu sa počíta pri snímke, pamäte (`Cache`) sa zapisujú až po 3 s pokoja a pri zatvorení.
- Meranie `plynulost.js` (6× spomalený procesor, skutočné JPEG z `jpg/`, na snímky nad 50 ms): doprava 11/174 → 0/335, držanie šípky 11/38 → 1/79, nadol 13/75 → 3/121. Skúška správania `beh_svetle.js`.
- Ak sa seká film: Problém → Nájsť menší súbor, Nastavenia → Zmerať rýchlosť; pokojný zvuk v noci ide cez Web Audio a môže slabému projektoru škodiť (neoverené).
- **Prvé skutočné čísla z projektora** (fotka správy, verzia 18:21): Domov 76× 4 % pomalých, najdlhšia 503 ms; film 82× 3 %, 834 ms; hľadanie 20× 4 %, 371 ms; osoba 19× 9 %, 322 ms; nastavenia 7 %, 70 ms. Spomalenie 8× v Chromiu tomu zodpovedá (film 907 ms).
- Príčina: po odpovedi z Webshare sa stovky názvov porovnávali naraz. Tretie kolo (`web` `92a6b31`): `calm.js` (`each` = práca po 8 ms, `later` = karty medzi snímkami, `timed` = meno práce), `titleOf` a `fitOf` v `match.js` si pamätajú rozobraté názvy, `fillSlots` pre časti seriálu, zápis `Cache` až v pokoji. Film 907 → 76 ms, seriál 220 → 101 ms.
- Správa o chybe má nový riadok **Najdlhšie práce** (obrazovka, názov práce, ms; „iné“ = nepomenovaná). Merá sa skriptom `webtest/zaseknutia.js 8 '' <domov|osoba|seriál>`.

## Zámena seriálov (Bluey × Blue Planet II)

- Webshare hľadá voľne: na „Bluey S00E05“ vráti ako prvé „Blue Planet II S00E05“. Keď má titul v TMDB krátky názov („Blue“), súbor bol „neistý“ a pri seriáloch sa neistý púšťal sám.
- Oprava vo webe (`92a6b31`) aj v appke (`main` `23caea6`): iné číslo za názvom pri označenej časti = iný seriál (`FIT.conflict`); neistý súbor z vstavaného zdroja (hľadá podľa slov) sa nikdy nepustí sám (`isOwn`, v Swifte `isFoundByWords`), v zozname ostane. Z addonu áno, ten hľadá podľa čísla titulu.
- Bez označenia časti je číslo jej poradím („Planet Earth 03“), to ostáva neisté. Skúšky: `webtest/logika_serialy.mjs`, `tc/t31` (skutočné odpovede v `serialy.json`).

## Stav: témy, slovenské a české filmy, vek a IMDb – „Nasad 26,27,28,29“ (1. 1. 2027)

Hotové na iPhone, Apple TV aj na webe (projektor, LG). Commity: `main` `d57cf11` (oba buildy prešli), `web` `dd4156e` (na stránke, samoaktualizácia z `560e4cf` overená).

- **26 Filmy podľa témy** (`Topics.swift`, `TopicsView.swift`, web `topics.js`): 24 tém cez kľúčové slová TMDB (`with_keywords`, „|“ = stačí jedno), pri niektorých aj žáner,
  aby v zozname neboli filmy, kde je téma len na okraj. Čísla slov sú overené na stránkach TMDB (`files.tmdb.org` je odtiaľto zakázaný). Zoznam do webu prepisuje skript z `Topics.swift`, zhodu stráži `logika_temy.mjs`.
  Najmenej hlasov: 50 populárne, 300 najlepšie, 20 najnovšie. Karta má obrázok jedného filmu z `images.metahub.space`.
- **27 Slovenské a české filmy** (`FilmTopic.local`): pôvodný jazyk `sk|cs`, bez dokumentov, aspoň 60 minút, najmenej 3/30/1 hlasov. Na Apple TV a webe vlastný riadok na Domove, na iPhone tlačidlo hore.
  Zoradenie si pamätá zariadenie (`topic.sort.sk-cz`, web `localSort`), v celom zozname aj „Najprv slovenské“.
- **28 Od koľkých rokov** (`AgeLimit.swift`, web `age.js`): `release_dates` / `content_ratings` z TMDB v poradí SK, CZ, DE, AT, HU, NL, FR, GB, US. Americké PG neznamená vek, preto sa neukáže nič.
- **29 IMDb** (`Cinemeta.rating`, web `tmdb.loadRating`): film `meta/movie/<tt>.json`, seriál `catalog/series/last-videos/lastVideosIds=<tt>.json` (celý seriál by bol veľký). Pýta sa až po údajoch z TMDB, obrázok naň nečaká.
  Hodnotenie z addonu s IMDb ID je hodnotenie IMDb, nie naše (`StageInfo.imdbRating`); Sosáč má vlastné. Staršie uložené údaje (`StageStore.version`) sa samy obnovia.
- Skúšky: `t30`, v `all.txt` pribudli `Topics AgeLimit`; web `beh_temy.js kurzor|sipky`, `logika_temy.mjs`, `zive_temy.js` (skutočná stránka, umelé len TMDB). Spolu 29 prechodov.
- Neoverené: TMDB sa odtiaľto naostro pýtať nedá (chýba kľúč), zoznamy tém boli skúšané na verejnej sade 5 000 filmov. Na skutočných zariadeniach sa neskúšalo nič.

## Stav: osem vylepšení „Nasad 3,5,6,8,11,13,14,18“ (1. 1. 2027)

Hotové na iPhone, Apple TV aj projektore. Commity: `main` `c0bf568` (oba buildy prešli), `web` `560e4cf` (na stránke, samoaktualizácia z `01911ab` overená).

- **3 Ďalší diel filmu** (`FilmSequel.swift`, `SequelOffer`, web `tmdb.sequel`): podľa filmovej série TMDB, najbližší neskorší diel, ktorý vyšiel a nebol pozretý;
  ponúkne sa len so zdrojom, karta v závere a otázka na konci. Sám sa nespustí.
- **5 Skryť pozreté**: prepínač v Nastaveniach (zoznamy na Domove), prenáša sa aj do projektora (`hideWatched`). V hľadaní, v Mojom zozname a vo výberoch filmy ostanú.
  Web: `tmdb.identify()` doplní k histórii TMDB ID, bez neho by sa prenesené filmy na plagátoch nespoznali.
- **6 Stihnem do…** (`TimeLimit.swift`, web `care.js` `timeChoices|finishable`): TMDB `with_runtime`, rozpozerané filmy so stihnuteľným zvyškom sú prvé. Len filmy.
- **8 Výbery** (`Themes.swift`, `ThemeList.swift`, web `themes.js`, `themelist.js`): zoznam je v kóde, robí ho `vybery/vyrob.py` zo `zoznam.txt` a `serie.txt` (Swift aj web naraz).
  Štyri filmy sa nedali skontrolovať (presmerovanie na nepovolený server): tt0099175, tt0113453, tt0082576, tt0399216. Oscary 2026 doplnené z PBS a Rotten Tomatoes.
- **11 Späť na 1:12:30** (`JumpBack.swift`, web `jump.js`): skok aspoň 60 s, ponuka 2 minúty, séria skokov do 20 s sa vracia na miesto pred prvým.
- **13 Poloha titulkov** (`SubtitleOverlay`, web `--subs`): titulky z internetu kreslí Kino, dajú sa dať aj do čierneho pásu. Vložené titulky posúva VLC `--sub-margin`
  len v obraze a treba reštart prehrávača na tom istom mieste.
- **14 Pokojný zvuk** (`NightSound.swift`, web `night.js`): verejné rozhranie libvlc 3 kompresor nemá, ide ekvalizér (stred predzosilnenia 12 dB) a meranie hlasitosti po 0,4 s,
  preto prvý okamih výbuchu (do 0,4 s) ostane hlasný. Projektor: WebAudio kompresor (−30 dB, koleno 10, pomer 8, zisk 0,62; `zvuk/meraj.js`: výbuch −10 až −13 dB, reč 0 dB).
  Funguje len so zdrojom, ktorého server povolí čítanie (CORS; `canRead`), inak Kino povie, že sa nedá. FastShare CORS nemá, ostatné sa odtiaľto overiť nedali.
  Keď je zvuk po zapojení 12 s úplne tichý, Kino sa samo vráti k obyčajnému. Zapojený zvuk sa od videa odpojiť nedá, preto `renewVideo()`.
- **18 Preklepy** (`Spelling.swift`, web `spelling.js`): keď TMDB presný názov nemá, kandidáti z Cinemety (preklepy zvláda) a zo skrátených slov, podobnosť od 0,7.
- Skúšky: `t29`, v `all.txt` `Themes ThemeList TimeLimit`; projektor `beh_novinky.js domov|sipky|hladanie|hrac|diel|zvuk|nemy`, `zive_vybery.js` (skutočná stránka). Spolu 28 prechodov.
- Neoverené na zariadeniach: skutočný zvuk v noci, `--sub-margin`, či Tizen pustí zvuk videa do WebAudio.

## Televízor LG: používa sa cez web, balík sa zatiaľ nerobí (1. 1. 2027)

Používateľ má aj LG 43UR78006LK a Kino na ňom používa v prehliadači televízora. Na otázku o appke odpovedal: „Balik pre lg zatial nerob pouzivam to cez web“.
Nerobiť bez nového súhlasu. Rozrobené a neodskúšané je odložené v `testy/projektor/lg/`: `balik-lg.patch` (platí pre vetvu `web` v commite `560e4cf`, odvtedy sa web zmenil) a `beh_lg.js`.
Keby sa k tomu vrátilo: balík `.ipk` vznikal a nástroj LG ho prečítal; inštalácia cez Developer Mode (bezplatný účet LG, 1000 hodín, dá sa predlžovať,
po vypršaní appky zmiznú) a Dev Manager pre Mac (`webosbrew/dev-manager-desktop`). Zmeny webu teda skúšať aj s ovládačom LG: kurzor, Späť 461, kód 1536/1537.

## Stav: šesť vylepšení prehrávania a Domova (1. 1. 2027)

Používateľ vybral „Nasad 1,2,3,5,6,9“. Hotové na iPhone, Apple TV aj projektore.

- Commity: `main` `166af71` (oba buildy prešli), `web` `01911ab` (na stránke, samoaktualizácia z `57228a7` overená).
- **Film sa seká** (`Stutter.swift`, web `care.js`): tri zastavenia aspoň 1,5 s alebo spolu 12 s za päť minút, prvé 3 s po spustení a skoku sa nerátajú.
  Vo VLC stojí čas prehrávača aj vtedy, keď obraz ide zo zásoby, preto zastavenie platí len so správou o dopĺňaní zásoby alebo od 6 s.
  Na webe je tou správou `readyState < 3`. Menší súbor: rovnaký jazyk, najviac 0,8 veľkosti, bez veľkosti (Sosáč) nižšia kvalita.
  Po prepnutí ide ďalšia časť seriálu tiež z menšieho.
- **Nahlásené súbory** (`FileReports.swift`, web `reports`): kľúč `<videoId>#<FNV-1a 64 v base36 z identity>`, dôvody `title|sound|subtitles`, iCloud.
  `RankedStream.identity` a web `identityOf` musia ostať rovnaké; `logika_starostlivost.mjs` porovnáva kľúč vypočítaný Swiftom. „Iný film“ vráti
  pozíciu pred otvorením. „Zlé titulky“ pri titulkoch z internetu súbor nenahlásia, skúsia ďalšie.
- **Správa o chybe** (`ErrorReport.swift`, `ReportView.swift`, web obrazovka `report`): posledných 6 filmov, 40 riadkov na film, bez hesiel a adries.
  Z Apple TV ide na iPhone cez iCloud, projektor ju ukáže na obrazovke na odfotenie. Keď používateľ správu pošle, začať ňou.
- **Koniec predplatného** (`Plans.swift`, web `planNotice`): týždeň pred koncom a týždeň po ňom, „Rozumiem“ ho schová. Na projektore ovládačom v Nastaveniach.
- **Zoznamy na Domove** (`HomeLayout.swift`, web `lists`): poradie a skryté podľa ID `<addon>/<typ>/<zoznam>`.
- **Skončí o …** (`EndTime`, web `endText`): detail aj prehrávač.
- Prenos do projektora posiela navyše `lists` a `reports` (`ProjectorLink.payload`).
- Skúšky: `t27` (umelý server na porte 18861), v `all.txt` `FileReports HomeLayout Plans`; projektor `beh_problemy.js sekanie|nahlasenie|domov`
  a `logika_starostlivost.mjs`. Spolu 21 prechodov vo `vsetko.sh`.
- Neoverené na zariadeniach: či prahy sekania sedia na skutočnom pripojení. Čo by sa malo zmeniť, povie správa o chybe („seká sa pri …“).

## Stav: Kino bez addonov, Cinemeta zabudovaná (1. 1. 2027)

Používateľ sa prihlásil do Sosáča a chce addony zmazať a skúšať („stiahni si addony vymazem ich a vyskusame to“, potom „Zabudij cinematu priamo do appky“).

- Commity: `main` `67dac09`, `web` `57228a7`.
- `Cinemeta.swift` (web: `CINEMETA` v `addons.js`): zoznamy „Populárne“ a „Odporúčané“, hľadanie, časti seriálov. Server ostáva Cinemety (`v3-cinemeta.strem.io`), len netreba jej addon.
  Kto má addon nainštalovaný, používa ten (`usesOwnCinemeta`). Predtým appka po jeho zmazaní ukázala seriály bez častí. Nové zariadenie už addon samo neinštaluje.
- Záloha namiesto „stiahnutia“: odstránený addon ostane v zariadení aj s adresou (`removedAddons.v1`, len UserDefaults, nie iCloud), Nastavenia → Addony → Odstránené → Vrátiť / Zabudnúť adresu.
  Projektor zálohu nemá, addony sa doň znova prenesú z iPhonu.
- Zoznamy Cinemety presmerúva server na `cinemeta-catalogs.strem.io`, ten v prostredí povolený nie je, preto naostro neoverené (v appke idú tou istou cestou ako cez addon).
- POZOR v skúškach: funkcia `sync()` v `main.swift` sa prekryla so systémovou `sync()` a kontroly iCloudu v `t22`, `t25`, `t26` sa potichu nespúšťali. Teraz `devices()`,
  počty kontrol 100, 87 a 97. Upozornenia iCloudu majú v skúškach `queue: nil`, inak sa beh zasekne.

## Stav: Sosáč zabudovaný v Kine (1. 1. 2027)

Schválené slovami „Ano, zabuduj aj sosac“. Addony ostávajú. Torrenty ani Bombuj schválené nie sú (boli to len otázky „Vieme…?“, odporúčanie: nerobiť).

- Commity: `main` `9e8c327` „Sosáč built into the app“ (oba archívy, iOS aj tvOS, v poriadku), `web` `ac1a90e` „Sosáč built into the projector version“.
- Účet je na **Streamuj.tv** (ten istý, ktorý chce aj addon), účet na sosac.tv Kino nepotrebuje. Ukladá sa meno a MD5 hesla, do projektora ide prenosom (`sosac: { login, key }`).
- Appka: `Sosac.swift`, `BuiltInSource.swift` rozdelený na `SourceService` a `FileService`. Projektor: `zdroj/sosac.js`, `zdroj/account.js` (prihlásenie spoločné s Webshare),
  `zdroj/builtin.js` (zoznam vstavaných zdrojov).
- Zoznam titulov `https://kodi-api.sosac.to/` bez účtu, CORS `*`: `movies|serials/simple-search?q=&pocet=100&stranka=`, `movies/<id>`, `serials/<id>`, `episodes/<id>`,
  `movies/lists/…`, `serials/lists/…`, `episodes/lists/…`. Strana má 94–100 položiek, za koncom `[]`, neexistujúci titul HTTP 404. Názvy (`n`) môžu chýbať. `l` = označenie videa na Streamuj.tv.
- Videá `https://www.streamuj.tv/json_api_player.php?action=get-video-links&d=19&link=<l>&location=1|2`, prihlásenie v tele POST. Na adrese kvality je len text s adresou MP4,
  platí pre zariadenie, ktoré si ju vypýtalo. Bez premium server dá odkazy tiež, ale len na časť filmu, a povie to iba v `errormessage`. `action=check-user` → 0 nepozná, 1 bez premium, 2 premium;
  výsledok pod 2 sa ešte overí na filme Matrix, lebo otázka vraj niekedy odmietne aj dobrý účet.
- ID titulov sú rovnaké ako v addone (`sosac2_<id>:movies` …), takže história a Môj zoznam platia pri oboch. Zoznamy na Domov dáva vstavaný Sosáč, len keď je prihlásený a addon chýba.
  Rovnaké video z addonu aj zo vstavaného zdroja („CZ - HD“) je v zozname raz, druhé čaká ako náhrada. Titulky od videa sú v rámci jazyka prvé.
- Skúšky: `t26` (umelý Sosáč a Streamuj.tv, 78 kontrol), `zivysos` naostro kódom appky (`LIMIT=100 ./bt.sh zivysos $(cat all.txt) SourceSearch ProjectorLink Failover`),
  `beh_sosac.js hrac|chyby|sam`, `zive_sosac.mjs` naostro kódom projektora, `t23` a `beh_prenos.js` prenášajú aj účet Sosáča.
- NEOVERENÉ: skutočný účet s premium a samotné prehratie (súbory sú na `sNN.streamuj.tv`, účet tu nie je a heslo sa nepýta), skutočné zariadenia.

## Stav: Webshare zabudovaný v Kine (31. 12. 2026)

Schválené slovami „Zabuduj ale zatial ponechaj aj addony“ (najprv iPhone a Apple TV, potom projektor). Addony ostávajú.

- Commity: `main` „Add Webshare as a built-in source next to FastShare“, `web` „Webshare built into the projector version“.
- Appka: `BuiltInSource.swift` (spoločný základ: účet, relácia, skúška, `FileService`), `FileSearch.swift` (otázky a výber súborov), `Webshare.swift`,
  `FastShare.swift` (už len to, čím sa líši), `AccountView.swift`. Projektor: `zdroj/webshare.js`, prihlásenie príde prenosom z iPhonu (`webshare: { login, key }`).
- Rozhranie `https://webshare.cz/api/<funkcia>/`, POST formulár, odpoveď XML vždy s HTTP 200, CORS `*`. Hľadanie a `file_info` idú bez prihlásenia.
  `salt` → `login` (heslo = SHA1(MD5-crypt), `digest` = MD5(`meno:Webshare:heslo`)) → `user_data` (`vip`, `vip_days`) → `file_link`.
  Ukladá sa len odtlačok hesla, platí do zmeny hesla. Zlá relácia sa neohlási: príde pomalý odkaz na `free.*`, vtedy sa Kino raz prihlási znova.
- `file_info` prezradí skutočný jazyk, dĺžku, rozlíšenie a formát zvuku. Appka sa pýta len na nejasné súbory (najviac 24, do 4 s), projektor na prvých 24,
  lebo podľa formátu vopred vie, že DTS neprehrá.
- Čo nájde aj addon Webshare, je v zozname raz (rovnaký názov, veľkosť do 10 %), kópia z addonu ostáva ako náhrada (`copies`). Rozpozerané cez addon pokračuje tým istým súborom.
- Oprava názvov: číslo slovom („Ocean's Thirteen“) pri zhode s českým názvom prvého dielu znamená iný film.
- Skúšky: `t25` (umelý Webshare, 79 kontrol), `t22` a `zivyfs` prešli na nové názvy, `zivyws` hľadá naostro kódom appky, `beh_webshare.js hrac|chyby|sam`,
  `zive_webshare.mjs` naostro kódom projektora, `webrules` porovnáva aj 300 zoznamov so zdvojenými súbormi (240 160 zhodných).
- NEOVERENÉ: skutočné prihlásenie s VIP a prehratie (účet tu nie je a heslo sa nepýta). Predpoklad: VIP odkazy sú na `vip.*`, pomalé na `free.*`.
- V prostredí `kino-app` je povolený aj host `webshare.cz`; `*.wsfiles.cz` (samotné súbory) nie.

## Stav: ďalšia časť bez čakania a skúška rýchlosti (31. 12. 2026)

Schválené slovami „Nasad 6,7 ale na 6 daj pred pustenim odpocet 5 sekund s tym ze budu tlacidla pustit hned a zastavit“.

- Commity: `main` „Countdown before the next episode and a connection speed test“, `web` „Next episode without waiting and a connection speed test“.
- 31. 12. 2026 bol repozitár chvíľu presunutý do účtu `BimboDurko` a hneď sa vrátil do `Durkooo`, kód sa pri tom nezmenil. Je znova verejný a Pages
  beží z vetvy `web`. Prepnutie na súkromný Pages vypne. Návrh, ak má byť `kino-app` súkromný: verejný repozitár `Durkooo.github.io` s priečinkom
  `kino-app/` len s hotovými súbormi, adresa ostane rovnaká. Neschválené.
- 1. 1. 2027 používateľ hlási, že sa Kino v projektore neaktualizuje. Príčina nie je potvrdená (pozri „Aktualizácia v projektore“).
- Používateľ má Kino v projektore už nainštalované (balík z vetvy `web`, `79f9689`). `aktualizacia.js` overila, že sa taký balík zo skutočnej stránky
  sám aktualizuje pri druhom otvorení; na projektore to potvrdené zatiaľ nie je.
- Nahraté 31. 12. 2026: `main` `4037feb` (oba archívy, iOS aj tvOS, v poriadku), `web` `1a5b178`.
- Koniec časti → `NextCountdown.swift` (web: `countDown()` v `player.js`): 5 s, „Pustiť hneď“ / „Zastaviť“, Späť = zastaviť, na pozadí odpočet stojí.
  Kartička v závere už nesľubuje čas, len „Spustí sa po skončení tejto časti“; jej tlačidlo pustí ďalšiu bez odpočtu.
  „Stále pozeráte?“ a časovač „Po tejto časti“ majú prednosť pred odpočtom. Zdroj ďalšej sa hľadá v posledných štyroch minútach aj na projektore.
- `ConnectionSpeed.swift`, `SpeedView.swift` (web: `speed.js`, obrazovka `speed`): meria sa každý zdroj zvlášť na skúšobnom filme Matrix, 6 s alebo 60 MB.
  FastShare len s neobmedzeným účtom. Uložené v zariadení podľa druhu pripojenia (na projektore jedno), platí 30 dní, do iCloudu nejde.
- Súbor je „ťažký“, keď veľkosť > rýchlosť / 8 × dĺžka / 1,5 (film 2 h, časť 45 min, ak dĺžku nepoznáme). Poradie: jazyk, ľahké pred ťažkými,
  medzi ťažkými najmenší prvý, potom kvalita. Pri výbere podľa minulého zdroja −7 bodov: jazyk (8) váži viac, addon a kvalita menej. Ručne vybraný súbor platí.
- Projektor najprv skúsi `fetch`; keď stránka obsah čítať nesmie (CORS), meria, ako rýchlo sa plní zásoba skrytého prehrávača (treba veľkosť z addonu).
  NEOVERENÉ na skutočnom projektore, či `video.buffered` v Tizene rastie rozumne.
- Skúšky: `t24` (meranie, poradie), `beh_rychlost.js`, `beh_prehravac.js odpocet`, `webrules` porovnáva aj poradie 400 zoznamov.

## Stav: Kino pre projektor Samsung (26. 12. 2026)

Schválené používateľom: „Celé Kino na projektore“, addony raz preniesť z iPhonu, bez FastShare a bez spoločnej histórie s iCloudom. Neskôr:
„Bude sa to dať stiahnuť ako appka?“ a „Mám MacBook Air s M1“ → appka sa inštaluje z Macu. Projektor: Freestyle 2, Tizen 9.0 (Chrome 120).

- Vetva `web` = verejná stránka `https://durkooo.github.io/kino-app/` (GitHub Pages, vyrovnávacia pamäť asi 10 minút). `zdroj/` moduly,
  `zostav.sh <esbuild>` zloží `kino.js`, `verzia.json`, `kino.wgt`; nahrávať vždy spolu. `navod/` = návod pre Mac, `test/` = pôvodná skúšobná stránka.
- `kino.wgt` obsahuje `start.js`: hneď spustí poslednú stiahnutú verziu (localStorage `kino-verzia`) alebo tú z balíka, novšiu stiahne na pozadí
  (kontrola SHA-256) a použije pri ďalšom otvorení. Verzia, ktorá nič nenakreslí, sa zahodí. Balík netreba inštalovať znova, len po zmene v `appka/`.
- Appku spozná `globalThis.tizen` → `body.app` (`isApp()`): šípky od začiatku, klávesnica až po OK, pauza na pozadí, šetrič vypnutý pri filme.
- Pravidlá (jazyk, kvalita, zhoda názvu) sú prepísané zo Swiftu do `rules.js` a `match.js`. Zmena pravidiel v appke = zmeniť aj tam a spustiť
  `webrules` (Swift `main.swift` vyrobí výsledky, `porovnaj.mjs` ich porovná; naposledy 240 160 zhodných).
- iPhone (`ProjectorLink.swift`, `ProjectorView.swift`, Nastavenia → Kino na televízore): server na porte 8099, len kým je obrazovka otvorená.
  Číslo = posledné dve časti adresy (192.168.x.y → x·256+y, 172.16–31 od 1 000 000, 10.x od 100 000 000). `/?k=` stránka, `/data?k=` stav.
  Šifrovanie: P-256 ECDH, HKDF-SHA256 (info `kino-prenos-1`), AES-GCM; kontrolné číslo = SHA-256 kľúča, prvé 4 bajty mod 10 000.
- Na stránke sa prenos vracia cez `#prenos=`, v appke sa pýta priamo cez `fetch`.
- Inštalácia: SmartThings na iPhone má číselník 123 (na Freestyle ho potvrdzuje projekt freestyle-launcher), v Apps napísať 12345, Developer mode,
  Host PC IP = Mac, úplný reštart, Apps2Samsung (`-macos-arm64.dmg`, GPL, len ako nástroj). Certifikát platí asi rok.
- Skúšky: `testy/projektor` → `webtest/`, `webrules` → `tc/webrules`; `vsetko.sh` spustí štrnásť prechodov naraz (asi minútu). Treba `web/` vedľa,
  esbuild 0.25 v `webtest/stavba` a vlastné umelé videá v `webtest/kratke` (`film.mp4`, `film.mkv`, `kratky.mkv` cez ffmpeg testsrc, `chyba.mkv` = odpad).
- Skutočné služby: `nazivo.js` (stránka, addony, Domov, detail; `nahrate` = to, čo je na internete) a `titulky.mjs` (treba `NODE_USE_ENV_PROXY=1`).
  Overené 26. 12. 2026: všetky odpovedajú stránke (CORS `*`), Sosáč dá zdroj, titulky SK a CZ majú správnu diakritiku. V prostredí nie sú
  povolené `cinemeta-catalogs.strem.io` a `kodi-api.sosac.to` (plagáty), preto tu obrázky Sosáča chýbajú. S TMDB kľúčom neskúšané.
- iPhone časť: commit `8e23655`, oba archívy v poriadku.
- NEOVERENÉ na skutočnom zariadení: inštalácia balíka, prenos medzi iPhonom a projektorom, prehrávanie v appke.
- Balík je pre Tizen 8 a novší (`required_version`, esbuild `chrome108`).

## Predtým: FastShare je v appke (build E, commit `8c40353`)

Vstavaný zdroj FastShare je na výslovnú žiadosť používateľa hotový a nahraný (časť „FastShare“ nižšie). Čaká sa, či sa so skutočným účtom
naozaj prehráva a pretáča. Predtým: návrh 1 Javisko schválený slovami „Nasad to“ (build D). Výsledky buildov sú v „Buildy“.
Rozpracované nie je nič.

Otázka používateľa (26. 12. 2026): postaviť appku na Expo pre televízory Samsung. Odpoveď: dá sa, ale neodporúčam (nová appka, z kódu vo
Swifte sa nepoužije nič); bez výslovného súhlasu nezačínať. Zistené:

- Expo oficiálne: len Android TV a Apple TV (`docs.expo.dev/guides/building-for-tv`), Tizen sa tam nespomína.
- Neoficiálne `@kromatv/react-native-tizen` (alfa, prvé vydanie 4. 11. 2026): Tizen 6.0–10.0, na skutočnom televízore overené len s Tizenom 9.0;
  zostavenie overené len na Macu s čipom Apple. `expo-video` tam hrá cez prehrávač televízora; k videu prejdú len hlavičky Cookie a User-Agent
  (FastShare teda áno), titulky len zo súboru stiahnutého do zariadenia (SRT, SAMI, MicroDVD).
- Bežná cesta na Samsung je webová aplikácia (`.wgt`) s prehrávačom AVPlay; tak je spravený aj otvorený klient doplnkov StremioK.
- Formáty Samsungu: MKV a AVI áno, HEVC len v MKV/MP4/TS, zvuk AC3 a DD+ áno, DTS nie, TrueHD a FLAC v zoznamoch nie sú.
- Inštalácia: vývojársky režim a certifikát Samsung pre konkrétne zariadenie, z počítača v tej istej sieti. TestFlight ani iCloud tam nie sú.
- Doplnené po otázke „ako ju dostať do tv“ (používateľ chce priamo Kino, nie Stremio): odporúčaná cesta je webová aplikácia (`.wgt`) + AVPlay.
  Nainštaluje ju Apps2Samsung (Windows, macOS, Linux, Android; vývojársky režim, prihlásenie do účtu Samsung, certifikát si vyrobí sám,
  vlastný zdroj = repozitár na GitHube, aktualizácia jedným klikom) alebo oficiálne Tizen Studio. TizenBrew nie: nemá prehrávač televízora.
- DTS nie je konečná prekážka: StremioK ho prevádza vlastnou službou priamo v televízore (len čítať, kód nepreberať).
- Hneď a bez práce: zrkadlenie iPhonu cez AirPlay 2 (Freestyle 2 ho podľa Samsungu má). Kino nemá vlastnú obrazovku pre pripojený displej,
  takže sa zrkadlí celé; film 16:9 bude menší, lebo displej iPhonu je širší. Neskúšané. Vlastný obraz na televízore (scéna pre externý displej)
  je možné vylepšenie, vo fórach sa však uvádzajú ťažkosti a od iOS 27 zmena rozhrania.
- Pôvodne bez počítača („musí to ísť z prehliadača“), neskôr sa ukázal MacBook Air M1. Skúšobná stránka vo vetve `web`
  (`test/index.html` + šesť umelých videí), ktorá v prehliadači televízora zistí formáty, zvuk, prepnutie dabingu, titulky, ovládač, celú
  obrazovku, plynulosť a pamäť. Stránku musí zapnúť používateľ: Settings → Pages → Deploy from a branch → `web` / root (cez API to odtiaľto
  nejde, účet Vercel nie je sprístupnený). Adresa potom `https://durkooo.github.io/kino-app/`.
- Posledný riadok výsledku: `číslo:canPlayType/ms do štartu/ms pretočenia/počet zvukových stôp/chyba`.
- VÝSLEDOK (26. 12. 2026, Tizen 9.0, prehliadač Samsung 8.0 = Chrome 120): hrá MP4 H.264+AAC, MKV H.264+AC3 aj MKV HEVC 10 bit+E-AC3 vrátane
  pretáčania (štart okolo 1 s, `canPlayType` pri MKV pritom hlási „nie“, nespoliehať sa naň). Nehrá DTS a AVI (chyba 4). `audioTracks` má dĺžku 0,
  dabing sa v súbore prepnúť nedá. Text cez video vidno, celá obrazovka ide, 58 snímok/s, localStorage drží. Šípky na stránku nechodia, len kurzor.
- Webová verzia podľa výsledku: doplnky majú CORS `*` (Sosáč overený, odkazy https MP4); FastShare CORS nemá a súbory chcú cookie, z čistej
  stránky teda nepôjde. Iná možnosť: Kino na iPhone ako ovládač a zdroj pre stránku v televízore (domáca sieť, FastShare by išiel cez iPhone).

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

### Buildy

- **Build A** `df3f984`: triedenie zdrojov a odhad kvality. Oba archívy (iOS, tvOS) úspešné.
- **Build B** `5ffbf3f`: ostatných deväť návrhov. Oba archívy úspešné, bez chýb a varovaní.
- **Build C** `15f92dd`: platformy úplne hore na Domove a medzi nimi prvá dlaždica „Všetky“. Oba archívy úspešné.
- **Build D** `233cbdc`: Javisko na Apple TV aj iPhone. Oba archívy úspešné, bez chýb a varovaní. Na zariadeniach zatiaľ nevyskúšané.
- **Build E** `8c40353`: FastShare. Oba archívy úspešné. Hľadanie a odmietnutie vymysleného účtu overené naživo kódom appky (`testy/zivyfs`),
  prihlásenie skutočným účtom a prehrávanie nie.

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

### FastShare – vstavaný zdroj (build E)

Používateľ 26. 12. 2026: „Vieme spravit addon s fastshare?“ → odporúčané zabudovať priamo → „Ano, zabuduj fastshare priamo do kina“.

**Rozhranie, overené naživo** (`https://fastshare.cz/api/api_kodi.php`, GET, JSON; je to rozhranie oficiálneho doplnku do Kodi, môže sa zmeniť)

- Hľadanie bez prihlásenia: `process=search&pagination=200&term=…&adult=false` → `search.file`. Všetky hodnoty sú texty, pri jedinom výsledku
  môže prísť objekt namiesto zoznamu. 0,3 až 1,6 s. V odpovedi býva poškodené UTF-8 (číta sa zhovievavo) a v názvoch `&#39;`, `&amp;`.
- S diakritikou alebo apostrofom nenájde nič. Člen na začiatku ani pomlčka nič nemenia. Rok spresní, no niekedy výsledky celkom zruší,
  preto sa krátke názvy (1 a 2 slová) hľadajú s rokom aj bez neho, dlhšie len bez roka. Časti: `Názov S02E05`.
- `resolution` platí len v tvare `1080p` alebo `1920x800`. Dĺžka na celé hodiny znamená, že ju server nepozná.
- `download_url` je vždy `https://data<číslo>.fastshare.cloud/download.php?id=…` alebo `s<číslo>…`. Tieto servery sú z cloudu blokované,
  **skutočné prehrávanie sa preto dá overiť len v TestFlighte s účtom používateľa**.
- Prihlásenie len cez GET `process=login&login=…&password=…`: zlé údaje 401, bez hesla 400. Úspech: `user.hash`, `user.unlimited`, `user.data.value` (MB).
  Heslo je v adrese → nikde nevypisovať ani adresu, ani chybu, ktorá ju obsahuje.
- Prehrávanie: `download_url` s cookie `FASTSHARE=<hash>`. Ako sa odráta kredit pri pretáčaní, nie je nikde opísané.
- Cena: neobmedzené 149 Kč mesačne, 7 dní na skúšku; účet sa nesmie požičiavať, ďalší tester potrebuje vlastný.

**Ako to funguje v appke**

- `FastShare.swift`: `FastShare.addon` sa správa ako addon, ale medzi `AddonStore.addons` nepatrí; hľadá sa cez `AddonStore.sources`.
  `workingSources` (strážca dabingu, Návrhy) ho vynechá, keď účet nemá predplatné ani kredit, inak by „bez dabingu“ nikdy nezistil.
- `FastShareSession`: prihlásenie platí 5 minút, súbežné otázky zdieľajú jedno, odmietnuté heslo sa neskúša dookola, prázdny účet sa nepamätá.
- Účet je v `UserDefaults` a v iCloude (`fastshare.account.v1`) rovnako ako kľúč TMDB. Po odhlásení je tam záznam „-“ (`FastShare.signedOut`),
  chýbajúci záznam znamená, že sa prihlásenie ešte neodoslalo, a pošle sa znova.
- Výber: `accepts` (názov sa v súbore naozaj spomína a nie je to iný film), potom `pick` (z každého jazyka, kvality a zhody najviac 8 rôzne veľkých).
  Porovnáva sa aj dĺžka s dĺžkou filmu z TMDB: pod 0,8 a nad 1,6 násobku je to iný súbor, presná dĺžka (do 2 %) potvrdí neistý názov.
  Na 1109 súboroch mali správne 0,87 až 1,10, predĺžené verzie 1,31.
- Názvy kratšie než 4 písmená („To“, „F1“) nesmú mať v súbore žiadne cudzie slovo. Pri seriáli jedno spoločné slovo nestačí („LEGO Friends“).
- Prehrávač: pred spustením si `PlayerRouter` vypýta `FastShare.ticket`, VLC dostane cookie cez `VLCMedia.storeCookie`
  („…; domain=fastshare.cloud; path=/; secure“). Keď súbor zlyhá so starším prihlásením, skúsi sa raz znova ten istý s novým.
  Overené s VLC 3.0.20 proti vlastnému serveru: cookie ide aj po presmerovaní a pri každom pretočení, odmietnutie aj stránka HTML skončia ako chyba.
- Odtlačok súboru na hľadanie titulkov (`OSHash`) sa číta len pri neobmedzenom účte, aby sa zbytočne nemíňal kredit.
- `FastShareView` (Nastavenia → FastShare): prihlásenie sa pred uložením overí, „Vyskúšať prehrávanie“ prejde celú cestu a povie, kde to viazne.
- „SK a CZ titulky“ sú titulky v oboch jazykoch, nie slovenský dabing (`LangDetector.subtitlePhrase`); platí pre všetky addony.

**Neoverené:** prehrávanie, pretáčanie a prihlásenie so skutočným účtom, prevzatie účtu na Apple TV, míňanie kreditu.
Keď sa to používateľovi neprehrá, prvý krok je opýtať sa, čo píše „Vyskúšať prehrávanie“.

### Skúšky

`all.sh` spustí všetko (štyri naraz, asi minúta). `t18` = katalógy, prepojenie, presun histórie, samočistenie; `t19` = značky, ukladanie,
ďalší diel, dabing, „Stále pozeráte?“, platformy; obe používajú umelý svet `t18/srv.py`. `t20` = údaje Javiska (popisy, farba, strany,
prvý zdroj), `t21` = zoznamy podľa žánrov a platforiem, populárne filmy, obrázky žánrov a spoločné hľadanie zdrojov,
`t22` = FastShare (umelý server s prihlásením, hľadaním aj súbormi). `meranie` porovnáva pravidlá na skutočných odpovediach (tie v repozitári nie sú). `opak/beh.sh <test> <port>` opakuje už skompilovanú skúšku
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
Siri a skratky, widget a Top Shelf, pauza pri hovore, väčšia vyrovnávacia pamäť, priblíženie na celú obrazovku iPhonu,
záloha za Cinemetu z TMDB, pripomenutie deja, kto hrá pri pauze, „Čo povedal?“,
pokračovanie o 10 s skôr, kapitoly, kedy bude film doma, pripraviť na večer, poslať tip na film, zámok dotyku, sledovať herca či režiséra, film pre dvoch,
náhodná časť seriálu, „už v dobrej kvalite“, kde je film predplatený, sprievodca prvým spustením, čo je nové, rýchle voľby na ikone,
prenos cez QR kód (24), celý seriál dopredu (25), večerný obraz (30), dvoje titulky naraz (31), väčšie písmo (32), skok na presný čas (33). Ďalšie číslovanie od 34. Torrenty a Bombuj boli len otázky, nie súhlas.
