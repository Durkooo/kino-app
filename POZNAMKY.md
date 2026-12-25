# Kino – poznámky na pokračovanie

Vetva `pomocne` nie je appka. Sú v nej poznámky, testy a rozpracovaný kód, aby sa dalo pokračovať aj po vyčerpaní
limitu alebo v novom kontajneri. Appka je vo vetve `main`, push na `main` spustí build v Xcode Cloud (iOS aj tvOS)
a ten ide do TestFlightu. Text `[ci skip]` v správe commitu build nespustí.

## Ako pokračovať

1. `git clone` repozitára (vetva `main`) do `/home/user/kino-app`.
2. Rozpracované zmeny: `git fetch origin pomocne && git show origin/pomocne:rozpracovane.patch | git apply`
   (platí pre commit zapísaný v `rozpracovane.zaklad`; prázdny súbor = nič nie je rozpracované).
3. Testy: skopírovať `testy` do `<pracovný priečinok>/tc`, spustiť `./priprava.sh` (stiahne prekladač Swiftu),
   potom `./all.sh` (všetko, asi 40 s). `./check.sh` = typová kontrola iOS aj tvOS proti vlastným náhradám SwiftUI,
   `./bt.sh <test> <zdroje…>` = jeden test. Skutočný Xcode ani zariadenia tu nie sú.
4. Priebežné uloženie: `uloz.sh "čo sa zmenilo"`.
5. Stav buildu: `gh api repos/Durkooo/kino-app/commits/<sha>/check-runs`. Nový push zruší bežiaci build.

## Pravidlá

- Odpovedať po slovensky, stručne. Texty v appke bez rodu („Pretože ste pozerali“).
- Bez pull requestov, priamo na `main`. Výsledok buildu overiť vždy sám, nepýtať sa naň.
- Do repozitára (je verejný) nikdy kľúče, tokeny, adresy addonov s osobnými parametrami ani odkazy na videá.
- Robiť len to, čo bolo odsúhlasené; ďalšie nápady najprv ponúknuť.

## Schválené a rozpracované

Zadanie: vylepšiť triedenie zdrojov (pri „Toy Story 5“ boli hore súbory s Toy Story 3 a 2) a nasadiť všetkých desať návrhov.
Najprv build A (triedenie + návrh 3), potom build B (zvyšok). 

### Build A: triedenie zdrojov + návrh 3 – HOTOVÉ, nahraté ako commit `df3f984`

Skontrolovať oba archívy (`build.sh <sha>`). Ako to funguje:
- `TitleMatch.swift` porovná názov súboru s titulom: správny / možno iný / iný (testy `t16`, `t17`).
- `TitleFacts.swift` zistí z TMDB ostatné diely série a podobne nazvané filmy, výsledok drží `LocalTitles.matcher(for:credential:)`.
- `AddonStore.ranked(for:patience:onPartial:)` vracia `RankedStreams` (`items`, `unsure`, `others`, `hiddenSD`, `pool(for:)`).
- `VideoQuality.estimate` odhaduje kvalitu („asi HD“). Strážca dabingu ráta len správne súbory, kľúč `dubbing.v2`.

### Build B: ostatné návrhy (rozhodnuté riešenie)

1. [ ] **Katalógy.** `AddonStore.homeRows`: všetky katalógy (nie prvých 8), najviac 4 naraz, riadky pribúdajú postupne v poradí, načítať až
   po otvorení „Katalógy addonov“. Riadok ukáže prvých 30 titulov, názov je tlačidlo a na konci je karta „Celý zoznam“. Nový
   `CatalogListView` (mriežka, ďalšia strana `skip` = počet prijatých, koniec keď nič nové). Sosáč má 100 titulov na stranu.
   Názov „CZ - (Original) - CZ - (2026)“ zobraziť čisto (`SourceBridge.parse`), rok ako popis.
2. [ ] **Prepojenie na IMDb.** Nový `TitleLinks` (vlastné ID addonu → IMDb ID, súbor v Caches): TMDB hľadanie podľa názvov a roka + `external_ids`.
   `DetailView` pri ID bez `tt` najprv prepojí a potom používa IMDb ID všade; bez prepojenia funguje ako doteraz. `LibraryStore.adopt`
   prenesie pozíciu a záznam v zozname zo starého ID (časť seriálu → `tt…:S:E`). `SourceBridge` pozná pôvodné ID, takže ho nemusí hľadať.
4. [ ] **Seriál na správnej časti.** Bez posúvania stránky: zoznam časti sa začína tou, kde sa skončilo, nad ňou „Predchádzajúce časti (n)“.
5. [ ] **Dabing pri návrhoch.** Len filmy, len práve zobrazené (`onAppear`/`onDisappear`), po jednom, najviac 40 na spustenie, súbor v Caches;
   ukázať len „po česky“ / „po slovensky“.
6. [ ] **Značky na plagátoch.** `PosterView`: vľavo hore fajka (pozretý film) a záložka (v zozname), vpravo dole hodnotenie. Stav dáva
   `TitleIndex` z `LibraryStore` podľa IMDb ID, inak podľa názvov a roka (TMDB tituly IMDb ID nemajú).
7. [ ] **Uloženie podržaním.** `contextMenu` na všetkých plagátoch; TMDB tituly cez `WatchlistManager.toggle(tmdb:isMovie:)`.
8. [ ] **Pokračovanie ako prvé.** `recommendations(for:)` doplní neskoršie, už vydané diely kolekcie (`isSequel`, najviac 3), popis „pokračovanie“;
   nový názov súboru s pamäťou, aby sa návrhy načítali odznova.
9. [ ] **Môj zoznam sa čistí sám.** Film zmizne, keď je dopozeraný neskôr, než bol pridaný (pri zázname, štarte aj po synchronizácii).
10. [ ] **„Stále pozeráte?“** `PlayerRouter` ráta automaticky spustené časti od posledného dotyku; po tretej sa na konci spýta
   („Pokračovať“ / „Zavrieť“). Karta s odpočtom vtedy nesľubuje spustenie.

Potom celé testy, commit, push, kontrola buildu, krátka správa po slovensky (čo pribudlo a čo treba vyskúšať na zariadení).

## Čo už appka vie (nenavrhovať znova)

Jeden prehrávač (VLC), náhradné zdroje, automatické české titulky, nahrávky z kina na konci, len Full HD/HD do 20 GB,
strážca dabingu, kalendár seriálov, časovač vypnutia, stav addonov, naposledy hľadané, herci a režiséri, záložka Návrhy
(posledných 10 filmov), odstránenie z rozpozeraných, snímková frekvencia na Apple TV, zlučovanie zoznamov cez iCloud.
