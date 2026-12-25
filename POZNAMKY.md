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
Najprv build A (triedenie + návrh 3), potom build B (zvyšok). Na `main` je zatiaľ posledný commit `4130d64`.

### Build A: triedenie zdrojov + návrh 3

HOTOVÉ (v `rozpracovane.patch`):
- `Kino/TitleMatch.swift`: porovnanie názvu súboru s titulom, výsledok správny / možno iný / iný. Test `t16` (457 súborov) prechádza.
- `Kino/TitleFacts.swift`: ostatné diely série a podobne nazvané filmy z TMDB (`TitleRelatives`, `TitleMatcher.init(target…)`,
  `TMDBClient.relatives`, `TMDBClient.series`). `LocalTitles`: detail s prekladmi a ďalšími názvami naraz, `matcher(for:credential:)`.
- `VideoQuality.estimate` (odhad kvality), zlepené „1080pHEVC“; `RankedStream.isEstimate`, `.match`.
- `RankedStreams.build(from:for:)`: `items` (správne), `unsure`, `others`, `pool(for:)`, výber zdroja bez iných filmov.
- `AddonStore.ranked(for:patience:onPartial:)` nahradilo `streams(for:…)`, triedi mimo hlavného vlákna a čaká aj na TMDB (max 8 s).

ZOSTÁVA:
- [ ] `Stores.swift`: zmazať nepoužívané `streams(type:id:)`.
- [ ] `StreamsView.swift`: použiť `addons.ranked`, časť „Možno iný film“ / „Možno iný seriál“, tlačidlo „Zobraziť iné filmy (n)“,
  hlásenie keď sú len iné filmy („Tento film zatiaľ v addonoch nie je…“), `pool(for: item.match)`.
- [ ] `PlayerRouter.swift`: `sourceFailed`, `retry`, `findSource` na `addons.ranked` a `pool(for: match)` (súčasný zdroj má `session.match`).
- [ ] `DubbingWatch.swift`: `Dubbing.language(in:for:)` s porovnávačom, nový kľúč `dubbing.v2` (z v1 prevziať len záznamy s `found == nil`,
  lebo súbory s Toy Story 3 označili Toy Story 5 za nadabovaný); v1 v iCloude nechať, používa ho staršia verzia.
- [ ] Testy: `t3` volá staré `streams(for:)` → `ranked(for:)`; nový test `TitleFacts` proti umelému TMDB (`t14/tmdb.py` doplniť o detail
  s `append_to_response=translations,alternative_titles`, `collection/{id}`, `search`), test odhadu kvality a zoradenia; potom `all.sh`.
- [ ] Commit, push na `main`, počkať na oba archívy.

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
