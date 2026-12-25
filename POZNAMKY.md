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

### Build A: triedenie zdrojov + návrh 3

- [ ] `Kino/TitleMatch.swift`: porovnanie názvu súboru s titulom. Tri výsledky: správny / možno iný / iný.
  - Rozhoduje poradové číslo dielu (aj rímske, „časť 2“, „Part Two“), rok, séria a časť, zvyšné slová.
  - Iný diel alebo iný rok = „iný“. Neznáme slová navyše = „možno iný“. Istota len pri tvrdom dôkaze, aby sa
    neskryl správny súbor.
  - TMDB doplní české, slovenské a ďalšie názvy, poradie v kolekcii („Avatar 2“ = The Way of Water) a podobne
    nazvané filmy („Spider-Man 3“ je iný film než No Way Home). Bez TMDB platia len pravidlá z názvu súboru.
  - Starší film s rovnakým názvom (remaky): súbor bez roka je len „možno iný“.
- [ ] `RankedStreams`: správne zdroje hore (SK, CZ, EN; kvalita), pod nimi časť „Možno iný film“, iné filmy skryté
  za tlačidlom „Zobraziť iné filmy (n)“. Samo sa nikdy nespustí „iný“; náhrada za nefunkčný zdroj len zo správnych.
- [ ] Strážca dabingu ráta len správne súbory; staré záznamy s nájdeným dabingom sa overia odznova.
- [ ] Návrh 3: odhad kvality pre HDTV, BluRay, BRRip, WEB-DL, AVI… bez čísla („asi HD“), zlepené „1080pHEVC“.

### Build B: ostatné návrhy

1. [ ] Všetky katalógy addonu (dnes prvých 8 z 20), klik na názov katalógu otvorí celý zoznam (stránkovanie `skip`).
2. [ ] Titul s vlastným ID addonu sa cez TMDB prepojí na IMDb ID: herci, podobné, zdroje zo všetkých addonov.
4. [ ] Detail seriálu skočí na časť, na ktorej sa skončilo (na Apple TV aj s fokusom).
5. [ ] Pri návrhoch „po česky“ / „po slovensky“, úsporné zisťovanie po jednom s pamäťou v Caches.
6. [ ] Značky na plagátoch: fajka pri pozretom, záložka pri uloženom, hodnotenie.
7. [ ] Podržanie plagátu: pridať do Môjho zoznamu alebo odstrániť.
8. [ ] Pokračovanie filmu ako prvé v návrhoch (kolekcia TMDB).
9. [ ] Dopozeraný film zmizne z Môjho zoznamu (len pri prechode na „dopozerané“).
10. [ ] „Stále pozeráte?“ po troch častiach bez dotyku.

## Čo už appka vie (nenavrhovať znova)

Jeden prehrávač (VLC), náhradné zdroje, automatické české titulky, nahrávky z kina na konci, len Full HD/HD do 20 GB,
strážca dabingu, kalendár seriálov, časovač vypnutia, stav addonov, naposledy hľadané, herci a režiséri, záložka Návrhy
(posledných 10 filmov), odstránenie z rozpozeraných, snímková frekvencia na Apple TV, zlučovanie zoznamov cez iCloud.
