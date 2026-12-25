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

### Build B: ostatné návrhy

1. [ ] Všetky katalógy addonu (dnes `homeRows()` berie prvých 8, Sosáč ich má 20), načítať s obmedzením súbežnosti. Klik na názov
   katalógu otvorí celý zoznam (mriežka, ďalšia strana `skip` = počet načítaných, koniec keď nič nové nepribudne). Sosáč má 100 titulov
   na stranu a `skip=100` funguje aj tam, kde ho manifest neuvádza; `skip=20` vráti to isté čo bez neho.
2. [ ] Titul s vlastným ID addonu (Sosáč `sosac2_…:movies`, názov „CZ - (Original) - CZ - (2026)“) prepojiť cez hľadanie na TMDB
   (`tmdbID(of:)` v `Recommendations.swift`) a `external_ids` na IMDb ID; detail potom funguje s ním. Prevziať pozíciu a záznam v zozname
   uložené pod starým ID, prepojenia si pamätať. Zdroj zo Sosáča nájde `SourceBridge`.
4. [ ] Detail seriálu: `ScrollViewReader` na `resumeEpisode`, na Apple TV aj predvolený fokus.
5. [ ] Pri návrhoch „po česky“ / „po slovensky“: len zobrazené, po jednom, limit na jedno spustenie, pamäť v súbore v Caches, `Dubbing.language`.
6. [ ] Značky v `PosterView`: fajka pozreté, záložka uložené, hodnotenie. `RecommendedTitle` potrebuje hodnotenie (zmena formátu pamäte).
7. [ ] Podržanie plagátu: pridať do Môjho zoznamu / odstrániť, na všetkých plagátoch; TMDB tituly cez `WatchlistManager`.
8. [ ] V návrhoch ako prvé ďalšie nepozreté pokračovanie z kolekcie TMDB, popis „pokračovanie“.
9. [ ] V `LibraryStore.record` pri prechode na „dopozerané“ odstrániť film (nie seriál) z Môjho zoznamu.
10. [ ] `PlayerRouter`: po troch automatických prechodoch bez dotyku zastaviť a spýtať sa „Stále pozeráte?“; každý dotyk počítadlo nuluje.

Potom celé testy, commit, push, kontrola buildu, krátka správa po slovensky (čo pribudlo a čo treba vyskúšať na zariadení).

## Čo už appka vie (nenavrhovať znova)

Jeden prehrávač (VLC), náhradné zdroje, automatické české titulky, nahrávky z kina na konci, len Full HD/HD do 20 GB,
strážca dabingu, kalendár seriálov, časovač vypnutia, stav addonov, naposledy hľadané, herci a režiséri, záložka Návrhy
(posledných 10 filmov), odstránenie z rozpozeraných, snímková frekvencia na Apple TV, zlučovanie zoznamov cez iCloud.
