import Foundation
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0, all = 0
// Každý film: názvy, rok; + správne súbory, ? neisté, - iné filmy
struct Case { let title: KnownTitle; var others: [KnownTitle] = []; var series: (Int, Int)? = nil; let right: [String]; var unsure: [String] = []; var other: [String] = [] }
func T(_ n: [String], _ y: Int?, _ parts: [(String, Int, Int)] = [], votes: Int = 5000) -> KnownTitle {
  KnownTitle(names: n, years: Set([y].compactMap { $0 }), votes: votes, parts: parts.map { KnownTitle.Part(name: TitleName($0.0)!.full, number: $0.1, count: $0.2) }) }
func run(_ name: String, _ c: Case) {
  let m = TitleMatcher(wanted: c.title, others: c.others, isSeries: c.series != nil, season: c.series?.0, episode: c.series?.1)
  for (want, list) in [(TitleMatch.right, c.right), (.unsure, c.unsure), (.other, c.other)] { for f in list {
    all += 1; let g = m.judge(f); if g != want { bad += 1; print("FAIL [\(name)] \(f) → \(g), cakane \(want)") } } }
}
let toy5 = ["Toy Story 5", "Toy Story 5: Príbeh hračiek", "Toy Story 5: Příběh hraček"]
let toyBad = ["Toy Story 3 SK(1).avi", "Toy Story Prehistorický SK CZ.mkv", "Toy.Story.That.Time.Forgot.WEBRip.SK.mkv.mkv", "Toy Story 2 Příběh hraček [CZ EN 1080p].mkv", "Toy.Story.II.3D.SBS.1080p.CZ.mkv",
  "Toy Story 1995 CZ dabing.avi", "Toy Story CZ.mkv", "Toy Story - Pribeh hraciek SK dabing.avi", "toy story 4 2019 1080p cz.mkv", "Toy.Story.4.2019.1080p.BluRay.x264.CZ.EN.mkv", "Toy Story 1-3 kolekce CZ.rar",
  "Toy Story IV CZ dabing.mkv", "Toy Story 3 - Pribeh hracek (2010) CZ 1080p.mkv", "05 Toy Story 3 CZ.avi", "Toy Story of Terror 2013 CZ.mkv", "Toy Story Toons S01E02.mkv", "Toy Story 5 trailer CZ.mp4", "ToyStory3CZ.avi", "Toy_Story_2_CZ_dabing.avi",
  "Toy Story.avi", "Toy Story Pribeh hracek 3 CZ dabing 5.1.mkv", "Toy Story: Příběh hraček 2 CZ.avi", "Príbeh hračiek 3 SK.avi"]
let toyOK = ["Toy.Story.5.2026.1080p.WEB-DL.DDP5.1.Atmos.H.264-FLUX.mkv", "Toy Story 5 CZ dabing.mkv", "Toy Story 5 (2026) SK 1080p.mkv", "Toy Story 5 Pribeh hraciek SK dabing 1080p.mkv", "Toy Story 5: Příběh hraček 2026 CZ dabing.mkv",
  "toy story 5 cz.avi", "ToyStory5CZ.avi", "Toy.Story.V.2026.CZ.mkv", "Toy Story 5 KINO CZ.mkv", "CZ Toy Story 5 2026.mkv", "[CZ] Toy Story 5 [1080p].mkv", "Toy Story 5 2026CZ 1080p.mkv", "Toy.Story.5.3D.HSBS.CZ.mkv", "Pixar - Toy Story 5 CZ.mkv",
  "Toy Story 05 CZ.mkv", "Toy Story 2026 CZ 1080p.mkv", "Toy Story 5 (1).mkv", "Toy Story Pribeh hracek 5 CZ.mkv", "Příběh hraček 5 CZ dabing.mkv", "Toy Story 5 animovany rodinny CZ dabing.mkv", "Toy.Story.5.2025.WEBRip.CZ.mkv", "Toy+Story+5+CZ.mkv", "Toy%20Story%205%20CZ.mkv",
  "Toy Story 5 TS CZ.avi", "Toy Story 5 HDCAM.mkv", "Toy Story 5 1.8 GB CZ.mkv", "Toy Story 5 - novy film 2026 CZ dab.mkv"]
run("Toy Story 5", Case(title: T(toy5, 2026), others: [T(["Toy Story", "Toy Story: Příběh hraček", "Toy Story: Príbeh hračiek"], 1995)], right: toyOK, unsure: ["TS5 cz dabing.mkv", "Toy Story 5 2019 CZ.mkv", "Hracky 5 CZ.avi"], other: toyBad))
run("Toy Story 5 bez TMDB", Case(title: T(["Toy Story 5"], 2026), right: toyOK.filter { !$0.hasPrefix("Příběh") }, other: toyBad.filter { !$0.hasPrefix("Príbeh") }))
run("Toy Story", Case(title: T(["Toy Story", "Toy Story: Príbeh hračiek", "Toy Story: Příběh hraček"], 1995),
  right: ["Toy Story CZ.mkv", "Toy Story 1 CZ dabing.avi", "Toy.Story.1995.1080p.BluRay.CZ.mkv", "Toy Story Pribeh hracek CZ dabing.avi", "Toy Story: Příběh hraček (1995) CZ 720p.mkv", "Toy Story I CZ.avi", "Toy Story 5.1 CZ.avi", "Toy Story CZ dabing 5.1.mkv"],
  unsure: ["Toy.Story.That.Time.Forgot.WEBRip.SK.mkv", "Toy Story Prehistorický SK CZ.mkv"], other: ["Toy Story 3 SK(1).avi", "Toy Story 2 Příběh hraček [CZ EN 1080p].mkv", "Toy.Story.II.3D.SBS.1080p.CZ.mkv", "Toy Story 5 CZ.mkv", "Toy Story Pribeh hracek 2 CZ.avi", "Toy Story 4 2019.mkv", "Toy Story 2010 CZ.mkv"]))

// Avatar: bez čísla v názve, poradie pozná len TMDB
let av2 = ["Avatar: The Way of Water", "Avatar: Cesta vody"], avParts = [("Avatar", 2, 3)]
let avs = [T(["Avatar"], 2009, votes: 30000), T(["Avatar: Fire and Ash", "Avatar: Oheň a popel", "Avatar: Oheň a popol"], 2025), T(["Avatar: The Last Airbender"], 2005)]
run("Avatar 2", Case(title: T(av2, 2022, avParts), others: avs, right: ["Avatar 2 CZ dabing 1080p.mkv", "Avatar.The.Way.of.Water.2022.1080p.WEB-DL.mkv", "Avatar 2 Cesta vody CZ.mkv", "Avatar Cesta vody SK.mkv", "Avatar 2 2022 CZ dabing.mkv", "Avatar 2022 CZ.mkv", "Avatar 2 Neznamy podnazov CZ.mkv", "Avatar - The Way of Water (2022) EN.mkv"],
  other: ["Avatar CZ dabing.avi", "Avatar 2009 1080p CZ.mkv", "Avatar 3 CZ.mkv", "Avatar Fire and Ash 2025.mkv", "Avatar Ohen a popel CZ.mkv", "Avatar The Last Airbender S01E02 CZ.mkv", "Avatar 1 CZ.mkv"]))
run("Avatar 2 bez TMDB", Case(title: T(["Avatar: The Way of Water"], 2022), right: ["Avatar.The.Way.of.Water.2022.1080p.WEB-DL.mkv", "Avatar 2 The Way of Water CZ.mkv", "Avatar 2 2022 CZ dabing.mkv", "Avatar Cesta vody 2022 CZ.mkv"],
  unsure: ["Avatar 2 CZ dabing 1080p.mkv", "Avatar CZ dabing.avi", "Avatar 2 Cesta vody CZ.mkv"], other: ["Avatar 2009 1080p CZ.mkv", "Avatar 2025 CZ.mkv"]))
run("Avatar", Case(title: T(["Avatar"], 2009, [("Avatar", 1, 3)], votes: 30000), others: [T(av2, 2022)] + avs.dropFirst(), right: ["Avatar CZ dabing.avi", "Avatar 2009 Extended CZ 1080p.mkv", "Avatar 1 CZ.mkv", "Avatar prodlouzena verze CZ.mkv", "Avatar 3D CZ.mkv"],
  unsure: ["Avatar neznamo co CZ.avi"], other: ["Avatar 2 CZ.mkv", "Avatar Cesta vody CZ.mkv", "Avatar.The.Way.of.Water.EN.mkv", "Avatar 3 Ohen a popel CZ.mkv"]))

// Spider-Man: „Spider-Man 3“ je iný film než tretí diel novej série
let nwh = ["Spider-Man: No Way Home", "Spider-Man: Bez domova"]
let spid = [T(["Spider-Man"], 2002, votes: 18000), T(["Spider-Man 2"], 2004), T(["Spider-Man 3"], 2007), T(["Spider-Man: Homecoming"], 2017), T(["Spider-Man: Far from Home", "Spider-Man: Daleko od domova", "Spider-Man: Ďaleko od domova"], 2019), T(["The Amazing Spider-Man"], 2012)]
run("No Way Home", Case(title: T(nwh, 2021, [("Spider-Man", 3, 4)]), others: spid, right: ["Spiderman Bez domova CZ dabing.mkv", "Spider-Man.No.Way.Home.2021.1080p.mkv", "Spider Man 3 Bez domova 2021 CZ.mkv", "Spider-Man No Way Home EXTENDED 1080p.mkv"],
  other: ["Spiderman 3 CZ.avi", "Spider-Man Homecoming CZ.mkv", "Spider-Man Daleko od domova CZ.mkv", "Spiderman CZ.avi", "Spider-Man.2002.CZ.mkv", "Amazing Spider-Man CZ.avi", "Spider-Man 2 CZ.avi"]))

// Duna: rovnomenný starší film, časť druhá
let d84 = T(["Dune", "Duna"], 1984, votes: 3000), d21 = T(["Dune", "Dune: Part One", "Duna"], 2021, votes: 13000)
run("Duna 2", Case(title: T(["Dune: Part Two", "Duna: Část druhá", "Duna: Časť druhá"], 2024, [("Dune", 2, 3)]), others: [d84, d21], right: ["Duna 2 CZ dabing.mkv", "Duna Cast druha 2024 CZ.mkv", "Dune.Part.Two.2024.1080p.mkv", "Duna: Část 2 CZ.mkv", "Duna II CZ.mkv", "Dune 2 EN.mkv", "Duna.Druha.cast.CZ.mkv", "Duna 2024 CZ.mkv"],
  other: ["Duna CZ dabing.mkv", "Duna 2021 CZ.mkv", "Duna 1984 CZ.avi", "Dune Part One 2021.mkv", "Duna 1 CZ.mkv"]))
run("Duna 2021", Case(title: d21, others: [d84], right: ["Duna 2021 CZ.mkv", "Dune.2021.1080p.mkv", "Dune Part One 1080p.mkv", "Duna 1 CZ.mkv"], unsure: ["Duna CZ dabing.mkv"], other: ["Duna 2 CZ.mkv", "Duna 1984 CZ.avi", "Duna Cast druha CZ.mkv"]))
run("Duna 1984", Case(title: d84, others: [d21], right: ["Duna 1984 CZ.avi", "Duna CZ dabing.avi"], other: ["Duna 2021 CZ.mkv", "Duna 2 CZ.mkv"]))

// Matrix
run("Matrix", Case(title: T(["The Matrix", "Matrix"], 1999), right: ["Matrix 1999 CZ.mkv", "The.Matrix.1999.1080p.BluRay.x264.mkv", "matrix cz dabing.avi", "Matrix 1 CZ.avi", "Matrix (1999) Keanu Reeves CZ.avi", "Matrix.Remastered.1999.CZ.mkv", "MATRIX CZ DABING TOP KVALITA.avi", "Matrix, The (1999).mkv"],
  unsure: ["Matrix Reloaded CZ.avi", "Matrix Revolutions CZ.avi", "Matrix Keanu Reeves CZ.avi", "Animatrix Matrix CZ.avi"], other: ["Matrix 2 Reloaded CZ.avi", "Matrix 3 CZ.avi", "Matrix Reloaded 2003 CZ.mkv", "Matrix 4 Resurrections.mkv", "The.Matrix.Resurrections.2021.mkv", "Matrix soundtrack.rar"]))
run("Matrix Reloaded", Case(title: T(["The Matrix Reloaded", "Matrix Reloaded"], 2003, [("Matrix", 2, 4)]), others: [T(["The Matrix", "Matrix"], 1999, votes: 26000), T(["The Matrix Revolutions", "Matrix Revolutions"], 2003)],
  right: ["Matrix 2 Reloaded CZ.avi", "Matrix Reloaded 2003 CZ.mkv", "Matrix 2 CZ.avi", "Matrix II Reloaded.mkv"], other: ["Matrix CZ.avi", "Matrix Revolutions 2003 CZ.avi", "Matrix 3 Revolutions CZ.avi", "Matrix 1999 CZ.mkv"]))

// Hvezdné vojny
run("Star Wars IV", Case(title: T(["Star Wars: Episode IV - A New Hope", "Star Wars", "Star Wars: Epizoda IV – Nová naděje", "Hviezdne vojny: Epizóda IV - Nová nádej"], 1977),
  right: ["Star Wars 4 Nova nadeje CZ.avi", "Star.Wars.Episode.IV.A.New.Hope.1977.1080p.mkv", "Star Wars Epizoda 4 CZ.avi", "Star Wars CZ.avi", "Hviezdne vojny 4 SK.avi", "Star Wars IV Nova nadeje CZ.mkv", "Star Wars Nová naděje CZ.mkv"],
  unsure: ["Hvezdne valky 4 Nova nadeje CZ.avi"], other: ["Star Wars 5 Imperium vraci uder CZ.avi", "Star Wars Epizoda I Skryta hrozba CZ.avi", "Star Wars Episode V 1980.mkv", "Star Wars Rebels S01E02.mkv"]))

// Harry Potter: bez dvojbodky, poradie z TMDB
let hp = [T(["Harry Potter and the Chamber of Secrets", "Harry Potter a Tajemná komnata", "Harry Potter a Tajomná komnata"], 2002), T(["Harry Potter and the Deathly Hallows: Part 2", "Harry Potter a Relikvie smrti – část 2", "Harry Potter a Dary smrti – 2. časť"], 2011)]
run("Avengers 4", Case(title: T(["Avengers: Endgame"], 2019), right: ["Avengers 4 Endgame CZ.mkv", "Avengers Endgame 2019.mkv", "Avengers.Endgame.CZ.mkv", "AvengersEndgame2019CZ.mkv", "Avengers 2019 CZ.mkv"], unsure: ["Avengers CZ.mkv", "Avengers 4 CZ.mkv", "Avengers Infinity War 2018 CZ.mkv"], other: ["Avengers 2012 CZ.mkv"]))
run("Avengers 4 + TMDB", Case(title: T(["Avengers: Endgame"], 2019, [("Avengers", 4, 4)]), others: [T(["The Avengers", "Avengers"], 2012, votes: 30000), T(["Avengers: Infinity War"], 2018)], right: ["Avengers 4 CZ.mkv", "Avengers 4 Endgame CZ.mkv"], other: ["Avengers CZ.mkv", "Avengers Infinity War 2018 CZ.mkv", "Avengers 3 Infinity War CZ.mkv", "Avengers 2 Age of Ultron CZ.mkv"]))
run("Harry Potter 1", Case(title: T(["Harry Potter and the Philosopher's Stone", "Harry Potter a Kámen mudrců", "Harry Potter a Kameň mudrcov"], 2001, [("Harry Potter", 1, 8)]), others: hp,
  right: ["Harry Potter 1 Kamen mudrcu CZ.avi", "Harry Potter a Kamen mudrcu (2001) CZ 1080p.mkv", "Harry Potter Kamen mudrcu CZ.avi", "Harry Potter 1 CZ.avi", "Harry.Potter.and.the.Philosophers.Stone.2001.mkv", "Harry Potter Kameň mudrcov SK.avi", "Harry Potter CZ.avi"],
  unsure: ["Harry Potter a Fenixuv rad CZ.avi"], other: ["Harry Potter 2 Tajemna komnata CZ.avi", "Harry Potter a Tajemna komnata CZ.avi", "Harry Potter 7 CZ.avi", "Harry Potter a Relikvie smrti 2 cast CZ.avi"]))
run("Harry Potter 7.2", Case(title: T(["Harry Potter and the Deathly Hallows: Part 2", "Harry Potter a Relikvie smrti – část 2", "Harry Potter a Dary smrti – 2. časť"], 2011, [("Harry Potter", 8, 8)]),
  right: ["Harry Potter 7 Relikvie smrti 2 cast CZ.avi", "Harry Potter a Relikvie smrti 2 CZ.mkv", "Harry Potter 8 CZ.avi", "Harry Potter Dary smrti 2. časť SK.avi", "Harry.Potter.and.the.Deathly.Hallows.Part.2.2011.mkv", "Harry Potter a Relikvie smrti Cast druha.avi"],
  other: ["Harry Potter 7 Relikvie smrti CZ.avi", "Harry Potter 7 Relikvie smrti 1 cast CZ.avi", "Harry Potter a Relikvie smrti 1 CZ.mkv", "Harry Potter a Relikvie smrti CZ.avi", "Harry Potter 3 CZ.avi"]))

// Iné zápisy čísel a názvov
run("Shrek 3", Case(title: T(["Shrek the Third", "Shrek Třetí", "Shrek Tretí"], 2007, [("Shrek", 3, 5)]), others: [T(["Shrek"], 2001, votes: 17000), T(["Shrek Forever After", "Shrek: Zvonec a konec"], 2010)], right: ["Shrek 3 CZ.avi", "Shrek Treti CZ dabing.avi", "Shrek.the.Third.2007.mkv", "Shrek III.avi"], other: ["Shrek CZ.avi", "Shrek 2 CZ.avi", "Shrek 4 Zvonec a konec CZ.avi", "Shrek Zvonec a konec CZ.avi"]))
run("Dannyho parťáci", Case(title: T(["Ocean's Eleven", "Dannyho parťáci"], 2001), right: ["Oceans 11 CZ.avi", "Oceans.Eleven.2001.1080p.mkv", "Dannyho partaci CZ.avi", "Dannyho partaci 1 CZ.avi", "Ocean's Eleven CZ.avi"], other: ["Dannyho partaci 2 CZ.avi", "Oceans Twelve CZ.avi", "Oceans 13 CZ.avi"]))
run("12 opíc", Case(title: T(["Twelve Monkeys", "12 Monkeys", "12 opic", "12 opíc"], 1995), right: ["12 opic CZ.avi", "12.Monkeys.1995.1080p.mkv", "Twelve Monkeys 1995.mkv", "Dvanact opic CZ.avi"], other: ["12 opic 1962 CZ.avi", "12 Monkeys S01E01.mkv"]))
run("Mamma Mia 2", Case(title: T(["Mamma Mia! Here We Go Again"], 2018, [("Mamma Mia!", 2, 2)]), others: [T(["Mamma Mia!"], 2008, votes: 7000)], right: ["Mamma Mia 2 CZ.mkv", "Mamma Mia Here We Go Again 2018 CZ.mkv", "Mamma mia Here we go again SK.avi"], other: ["Mamma Mia CZ.avi", "Mamma Mia 2008 CZ.mkv"]))
run("Rocky V", Case(title: T(["Rocky V"], 1990), right: ["Rocky V CZ.avi", "Rocky 5 CZ.avi", "Rocky.V.1990.1080p.mkv"], other: ["Rocky IV CZ.avi", "Rocky CZ.avi", "Rocky 2 CZ.avi", "Rocky III 1982.mkv"]))
run("V hlave 2", Case(title: T(["Inside Out 2", "V hlavě 2", "V hlave 2"], 2024), right: ["V hlave 2 CZ.mkv", "V.hlave.2.2024.CZ.mkv", "Inside.Out.2.2024.1080p.mkv", "V hlave II SK.mkv"], other: ["V hlave CZ.mkv", "Inside.Out.2015.1080p.mkv", "V hlave 2015 CZ.mkv"]))
run("Blade Runner 2049", Case(title: T(["Blade Runner 2049"], 2017), right: ["Blade Runner 2049 CZ.mkv", "Blade.Runner.2049.2017.1080p.mkv", "Blade Runner 2017 CZ.mkv"], unsure: ["Blade Runner CZ.avi"], other: ["Blade Runner 1982 CZ.avi"]))
run("Blade Runner", Case(title: T(["Blade Runner"], 1982), right: ["Blade Runner CZ.avi", "Blade Runner 1982 Final Cut CZ.mkv"], other: ["Blade Runner 2049 CZ.mkv", "Blade.Runner.2049.2017.1080p.mkv"]))
run("2012", Case(title: T(["2012"], 2009), right: ["2012 CZ.avi", "2012 (2009) CZ 1080p.mkv", "2012.2009.1080p.BluRay.mkv"], unsure: ["2012 Doomsday CZ.avi", "2012 Doomsday 2008 CZ.avi"], other: ["2012 1999 CZ.avi"]))
run("300", Case(title: T(["300", "300: Bitva u Thermopyl"], 2006), right: ["300 CZ.avi", "300.2006.1080p.mkv", "300 Bitva u Thermopyl CZ.mkv"], unsure: ["300 Vzestup rise CZ.mkv"], other: ["300 Rise of an Empire 2014.mkv"]))
run("To", Case(title: T(["It", "To"], 2017), right: ["To CZ.mkv", "IT 2017 1080p.mkv", "It.2017.CZ.mkv"], other: ["To Kapitola 2 CZ.mkv", "It Chapter Two 2019.mkv", "To 2 CZ.mkv"]))
run("To 2", Case(title: T(["It Chapter Two", "To Kapitola 2", "To: Kapitola druhá"], 2019), right: ["To 2 CZ.mkv", "It.Chapter.Two.2019.1080p.mkv", "To Kapitola druha CZ.mkv", "IT 2 2019.mkv", "To - Kapitola 2 CZ.mkv"], other: ["To CZ.mkv", "It 2017 1080p.mkv", "IT 1990 CZ.avi"]))
run("Star Trek 2009", Case(title: T(["Star Trek"], 2009), right: ["Star Trek 2009 CZ.mkv", "Star Trek CZ.avi"], unsure: ["Star Trek Nemesis CZ.avi"], other: ["Star Trek 2 Khanuv hnev CZ.avi", "Star Trek Discovery S01E01 CZ.mkv", "Star Trek 1979 CZ.avi"]))
run("Vetřelec", Case(title: T(["Alien", "Vetřelec", "Votrelec"], 1979), others: [T(["Aliens", "Vetřelci", "Votrelci"], 1986), T(["Alien: Covenant", "Vetřelec: Covenant", "Votrelec: Covenant"], 2017), T(["Alien Resurrection", "Vetřelec: Vzkříšení"], 1997)],
  right: ["Vetrelec CZ.avi", "Alien - Vetrelec CZ.avi", "Vetrelec 1979 Directors Cut CZ.mkv", "Alien.1979.1080p.mkv", "Vetřelec 1 CZ.avi"], unsure: ["Vetrelec Romulus CZ.mkv"], other: ["Vetrelec 3 CZ.avi", "Vetrelci CZ.avi", "Vetrelec Vzkriseni CZ.avi", "Alien Covenant CZ.mkv", "Aliens 1986.mkv", "Vetrelec vs Predator 2004 CZ.avi"]))
run("Piráti 3", Case(title: T(["Pirates of the Caribbean: At World's End", "Piráti z Karibiku: Na konci světa", "Piráti z Karibiku: Na konci sveta"], 2007, [("Piráti z Karibiku", 3, 5), ("Pirates of the Caribbean", 3, 5)]), right: ["Pirati z Karibiku 3 CZ.avi", "Pirati z Karibiku Na konci sveta CZ.avi", "Pirati z Karibiku 3 Na konci sveta CZ.avi", "Pirates.of.the.Caribbean.At.Worlds.End.2007.mkv"],
  other: ["Pirati z Karibiku CZ.avi", "Pirati z Karibiku 2 CZ.avi", "Pirati z Karibiku 5 Salazarova pomsta CZ.mkv"]))
run("Pán prsteňov 1", Case(title: T(["The Lord of the Rings: The Fellowship of the Ring", "Pán prstenů: Společenstvo Prstenu", "Pán prsteňov: Spoločenstvo Prsteňa"], 2001, [("Pán prstenů", 1, 3)]), others: [T(["The Lord of the Rings: The Two Towers", "Pán prstenů: Dvě věže", "Pán prsteňov: Dve veže"], 2002)],
  right: ["Pán prstenů - Společenstvo prstenu  - Prodloužená verze 2001 CZ dabing TOP kvalita.mkv", "Pan prstenu 1 CZ.avi", "Pan prstenu Spolecenstvo CZ.avi", "The.Lord.of.the.Rings.The.Fellowship.of.the.Ring.2001.EXTENDED.1080p.mkv", "Pan prstenu 1 Spolecenstvo prstenu CZ.avi"],
  other: ["Pan prstenu Dve veze CZ.avi", "Pan prstenu 2 Dve veze CZ.avi", "Pan prstenu 3 CZ.avi"]))
run("Dvě věže", Case(title: T(["The Lord of the Rings: The Two Towers", "Pán prstenů: Dvě věže", "Pán prsteňov: Dve veže"], 2002, [("Pán prstenů", 2, 3)]), right: ["Pan prstenu 2 Dve veze CZ.avi", "Pan prstenu Dve veze CZ.avi", "Pan prstenu 2 CZ.avi", "The.Lord.of.the.Rings.The.Two.Towers.2002.mkv"], other: ["Pan prstenu 1 CZ.avi", "Pan prstenu 3 CZ.avi", "Pan prstenu CZ.avi"]))
run("Mission Impossible 6", Case(title: T(["Mission: Impossible - Fallout"], 2018, [("Mission: Impossible", 6, 8)]), others: [T(["Mission: Impossible"], 1996), T(["Mission: Impossible - Rogue Nation"], 2015)], right: ["Mission Impossible 6 Fallout CZ.mkv", "Mission.Impossible.Fallout.2018.mkv", "Mission Impossible 6 CZ.mkv", "Mission Impossible VI CZ.mkv"], other: ["Mission Impossible CZ.avi", "Mission Impossible 5 CZ.mkv", "Mission Impossible Rogue Nation CZ.mkv"]))
run("Rýchlo a zbesilo 5", Case(title: T(["Fast Five", "Rychle a zběsile 5", "Rýchlo a zbesilo 5"], 2011), right: ["Rychle a zbesile 5 CZ.avi", "Rychle & zbesile 5 CZ.avi", "Rychle zbesile 5.avi", "Fast.Five.2011.mkv", "Rýchlo a zbesilo 5 SK.avi"], unsure: ["Rychle a zbesile 5 Rio 2001.avi"], other: ["Rychle a zbesile 6 CZ.avi", "Rychle a zbesile CZ.avi", "Rychle a zbesile Tokijska jizda CZ.avi"]))
run("Jurský svet 2", Case(title: T(["Jurassic World: Fallen Kingdom", "Jurský svět: Zánik říše", "Jurský svet: Zánik ríše"], 2018, [("Jurský svět", 2, 4)]), right: ["Jursky svet 2 CZ.mkv", "Jursky svet Zanik rise CZ.mkv", "Jursky svet 2 Zanik rise.mkv"], other: ["Jursky svet CZ.mkv", "Jursky svet 3 CZ.mkv"]))
run("Up", Case(title: T(["Up", "Vzhůru do oblak", "Hore"], 2009), right: ["Up 2009.mkv", "Vzhuru do oblak CZ.avi", "Hore SK.avi", "UP CZ.avi"], unsure: ["Step Up CZ.avi", "Up in the Air CZ.avi"], other: ["Up 1984 CZ.avi", "Step Up 2006.avi"]))
run("Sám doma 2 s podnázvom", Case(title: T(["Sám doma 2: Ztracen v New Yorku"], 1992), others: [T(["Sám doma"], 1990)], right: ["Sam doma Ztracen v New Yorku CZ.avi", "Sam doma 2 CZ.avi"], unsure: ["Ztracen v New Yorku CZ.avi"], other: ["Sam doma CZ.avi", "Sam doma 3 CZ.avi"]))
run("Sám doma 2 bez TMDB", Case(title: T(["Sám doma 2: Ztracen v New Yorku"], 1992), right: ["Sam doma Ztracen v New Yorku 1992 CZ.avi"], unsure: ["Sam doma Ztracen v New Yorku CZ.avi"], other: ["Sam doma CZ.avi"]))
run("Sám doma 2", Case(title: T(["Home Alone 2: Lost in New York", "Sám doma 2: Ztracen v New Yorku", "Sám doma 2: Stratený v New Yorku"], 1992), right: ["Sam doma 2 CZ.avi", "Sam doma 2 Ztracen v New Yorku CZ.avi", "Sam doma Ztracen v New Yorku 2.avi", "Home.Alone.2.1992.mkv", "Sam doma II.avi"], other: ["Sam doma CZ.avi", "Sam doma 1 CZ.avi", "Sam doma 3 CZ.avi"]))
run("Hunger Games 3.2", Case(title: T(["The Hunger Games: Mockingjay - Part 2", "Hunger Games: Síla vzdoru – 2. část", "Hry o život: Drozdajka – 2. časť"], 2015), right: ["Hunger Games Sila vzdoru 2 CZ.mkv", "Hunger Games 4 Sila vzdoru 2 cast.mkv", "Hunger Games Sila vzdoru 2. cast CZ.mkv", "The.Hunger.Games.Mockingjay.Part.2.2015.mkv", "Hry o zivot Drozdajka 2 SK.mkv"], unsure: ["Hunger Games 2 CZ.mkv"], other: ["Hunger Games Sila vzdoru 1 CZ.mkv", "Hunger Games Sila vzdoru CZ.mkv"]))
run("John Wick 4", Case(title: T(["John Wick: Chapter 4", "John Wick: Kapitola 4", "John Wick 4"], 2023), right: ["John Wick 4 CZ.mkv", "John.Wick.Chapter.4.2023.mkv", "John Wick Kapitola 4 CZ.mkv", "JohnWick4 cz.mkv"], other: ["John Wick CZ.mkv", "John Wick 3 Parabellum CZ.mkv", "John Wick 2014.mkv"]))
run("Piatok trinásteho 1", Case(title: T(["Friday the 13th", "Pátek třináctého"], 1980), others: [T(["Friday the 13th", "Pátek třináctého"], 2009)], right: ["Friday the 13th 1980.mkv", "Patek trinacteho CZ.avi"], other: ["Friday the 13th Part 2.mkv", "Patek trinacteho 2 CZ.avi", "Friday the 13th 2009.mkv"]))

// Seriály
let sim = T(["The Simpsons", "Simpsonovi", "Simpsonovci"], 1989)
run("Simpsonovci S5E3", Case(title: KnownTitle(names: ["The Simpsons", "Simpsonovi", "Simpsonovci"], years: [1989], season: 5), series: (5, 3), right: ["Simpsonovi S05E03 CZ.avi", "Simpsonovci 5x03 SK.avi", "The.Simpsons.S05E03.Homer.Goes.to.College.mkv", "Simpsonovi 05x03 Homer jde na vysokou.avi", "Simpsonovi 5.serie 3.dil CZ.avi", "S05E03 Simpsonovi.avi", "Simpsonovi 1993 S05E03.avi", "Simpsonovi S05E03-E04.avi", "Simpsonovi S05E03-720p.mkv"],
  unsure: ["Simpsonovi CZ.avi", "Neznamy serial S05E03.avi"], other: ["Simpsonovi S05E04 CZ.avi", "Simpsonovi S04E03.avi", "Simpsonovi 5x13.avi", "Simpsonovi 1980 S05E03.avi"]))
run("Živí mŕtvi", Case(title: KnownTitle(names: ["The Walking Dead", "Živí mrtví", "Živí mŕtvi"], years: [2010], season: 1), others: [T(["Fear the Walking Dead", "Živí mrtví: Počátek konce"], 2015)], series: (1, 1), right: ["Zivi mrtvi S01E01 CZ.avi", "The.Walking.Dead.S01E01.720p.mkv", "Zivi mrtvi 1 S01E01.avi"], unsure: ["Walking Dead World Beyond S01E01.mkv"], other: ["Fear.the.Walking.Dead.S01E01.mkv", "Zivi mrtvi Pocatek konce S01E01.avi"]))
_ = sim
print("suborov: \(all)")
// rýchlosť: 200 súborov proti 40 iným filmom
let m = TitleMatcher(wanted: T(nwh, 2021, [("Spider-Man", 3, 4)]), others: (0..<40).map { i in T(["Spider-Man Film \(i)", "Spider-Man: Názov číslo \(i)", "Pavúčí muž \(i)"], 1980 + i) })
let t0 = Date(); for i in 0..<200 { _ = m.judge("Spider-Man.Neznamy.film.cislo.\(i).1080p.WEB-DL.CZ.DDP5.1.H.264-GROUP.mkv") }
print(String(format: "200 suborov × 40 inych filmov: %.0f ms", Date().timeIntervalSince(t0) * 1000))
print(bad == 0 ? "VSETKO OK" : "CHYBY: \(bad)")
