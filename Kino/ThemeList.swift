/// Tematické výbery: „@id|skupina|názov|poznámka“ a pod tým filmy v poradí, v akom majú byť.
/// IMDb ID sú overené v Cinemete podľa názvu a roka.
enum ThemeList {
    static let text = """
    @vianoce|Vianoce|Vianočné filmy|
    tt0099785|Sám doma|1990
    tt0104431|Sám doma 2: Stratený v New Yorku|1992
    tt0314331|Láska nebeská|2003
    tt0319343|Elf|2003
    tt0457939|Prázdniny|2006
    tt0338348|Polárny expres|2004
    tt0170016|Grinch|2000
    tt2709692|Grinch (animovaný)|2018
    tt4729430|Klaus|2019
    tt0097958|Vianočné prázdniny|1989
    tt0095016|Smrtonosná pasca|1988
    tt0087363|Gremlini|1984
    tt0099487|Strihoruký Edward|1990
    tt0107688|Predvianočná nočná mora|1993
    tt0038650|Život je krásny|1946
    tt1067106|Vianočná koleda|2009
    tt0111070|Santa Claus|1994
    tt1430607|Veľká vianočná jazda|2011
    tt1446192|Legendárna parta|2012
    tt2294629|Ľadové kráľovstvo|2013
    tt2990140|Vianočné kroniky|2018
    tt0110527|Zázrak na 34. ulici|1994
    tt0114924|Kým si spal|1995
    tt0369436|Štvoro Vianoc|2008
    tt0116705|Rolničky, kam sa pozrieš|1996
    tt0218967|Rodinný typ|2000
    tt10187208|Chlapec menom Vianoce|2021
    tt0388419|Vianoce naruby|2004
    tt10999120|Spirited|2022
    tt14948432|Red One|2024
    tt12003946|Violent Night|2022
    @rozpravky|Vianoce|Slovenské a české rozprávky|
    tt0070832|Tři oříšky pro Popelku|1973
    tt0089800|Perinbaba|1985
    tt0058374|Mrazík|1965
    tt0171765|Soľ nad zlato|1983
    tt0087731|S čerty nejsou žerty|1985
    tt0152073|Princezna se zlatou hvězdou|1959
    tt0191383|Pyšná princezna|1952
    tt0184316|Byl jednou jeden král|1955
    tt0232750|Šíleně smutná princezna|1968
    tt0176048|Princ a Večernice|1979
    tt0227684|Třetí princ|1983
    tt0226232|O princezně Jasněnce a létajícím ševci|1987
    tt0087580|Kráľ Drozdia brada|1984
    tt0099175|Sedem jednou ranou|1989
    tt0107672|Nesmrtelná teta|1993
    tt0493107|Anděl Páně|2005
    tt4901798|Anděl Páně 2|2016
    tt0119568|Lotrando a Zubejda|1997
    tt0113453|Jak si zasloužit princeznu|1995
    @oscar|Oscary|Oscar za najlepší film|
    tt30144839|Jedna bitka za druhou|2025
    tt28607951|Anora|2024
    tt15398776|Oppenheimer|2023
    tt6710474|Všetko, všade, naraz|2022
    tt10366460|V rytme srdca|2021
    tt9770150|Krajina nomádov|2020
    tt6751668|Parazit|2019
    tt6966692|Zelená kniha|2018
    tt5580390|Podoba vody|2017
    tt4975722|Moonlight|2016
    tt1895587|Spotlight|2015
    tt2562232|Birdman|2014
    tt2024544|12 rokov otrokom|2013
    tt1024648|Argo|2012
    tt1655442|Umelec|2011
    tt1504320|Kráľova reč|2010
    tt0887912|Smrť čaká všade|2008
    tt1010048|Milionár z chatrče|2008
    tt0477348|Táto krajina nie je pre starých|2007
    tt0407887|Skrytá identita|2006
    tt0375679|Crash|2004
    tt0405159|Million Dollar Baby|2004
    tt0167260|Pán prsteňov: Návrat kráľa|2003
    tt0299658|Chicago|2002
    tt0268978|Čistá duša|2001
    tt0172495|Gladiátor|2000
    tt0169547|Americká krása|1999
    tt0138097|Zamilovaný Shakespeare|1998
    tt0120338|Titanic|1997
    tt0116209|Anglický pacient|1996
    tt0112573|Statočné srdce|1995
    tt0109830|Forrest Gump|1994
    tt0108052|Schindlerov zoznam|1993
    tt0105695|Nezmieriteľní|1992
    tt0102926|Mlčanie jahniat|1991
    tt0099348|Tanec s vlkmi|1990
    tt0097239|Slečna Daisy a jej šofér|1989
    tt0095953|Rain Man|1988
    tt0093389|Posledný cisár|1987
    tt0091763|Čata|1986
    tt0089755|Spomienky na Afriku|1985
    tt0086879|Amadeus|1984
    tt0086425|Cena za nežnosť|1983
    tt0083987|Gándhí|1982
    tt0082158|Ohnivé vozy|1981
    tt0081283|Obyčajní ľudia|1980
    tt0079417|Kramerová verzus Kramer|1979
    tt0077416|Lovec jeleňov|1978
    tt0075686|Annie Hallová|1977
    tt0075148|Rocky|1976
    tt0073486|Prelet nad kukučím hniezdom|1975
    tt0071562|Krstný otec II|1974
    tt0070735|Podraz|1973
    tt0068646|Krstný otec|1972
    @oscar-animovany|Oscary|Oscar za najlepší animovaný film|
    tt14205554|KPop Demon Hunters|2025
    tt4772188|Flow|2024
    tt6587046|Chlapec a volavka|2023
    tt1488589|Pinocchio Guillerma del Tora|2022
    tt2953050|Encanto|2021
    tt2948372|Duša|2020
    tt1979376|Toy Story 4|2019
    tt4633694|Spider-Man: Paralelné svety|2018
    tt2380307|Coco|2017
    tt2948356|Zootropolis|2016
    tt2096673|V hlave|2015
    tt2245084|Veľká šestka|2014
    tt2294629|Ľadové kráľovstvo|2013
    tt1217209|Odvážna|2012
    tt1192628|Rango|2011
    tt0435761|Toy Story 3|2010
    tt1049413|Hore|2009
    tt0910970|WALL·E|2008
    tt0382932|Ratatouille|2007
    tt0366548|Happy Feet|2006
    tt0312004|Wallace a Gromit: Prekliatie králikolaka|2005
    tt0317705|Úžasňákovci|2004
    tt0266543|Hľadá sa Nemo|2003
    tt0245429|Cesta do fantázie|2001
    tt0126029|Shrek|2001
    @hviezdne-vojny|Filmové série|Star Wars|podľa premiéry
    tt0076759|Hviezdne vojny: Epizóda IV|1977
    tt0080684|Hviezdne vojny: Epizóda V|1980
    tt0086190|Hviezdne vojny: Epizóda VI|1983
    tt0120915|Hviezdne vojny: Epizóda I|1999
    tt0121765|Hviezdne vojny: Epizóda II|2002
    tt0121766|Hviezdne vojny: Epizóda III|2005
    tt2488496|Star Wars: Sila sa prebúdza|2015
    tt3748528|Rogue One: Star Wars príbeh|2016
    tt2527336|Star Wars: Poslední Jediovia|2017
    tt3778644|Solo: Star Wars príbeh|2018
    tt2527338|Star Wars: Vzostup Skywalkera|2019
    tt30825738|Star Wars: Mandalorian a Grogu|2026
    @hviezdne-vojny-dej|Filmové série|Star Wars|podľa deja
    tt0120915|Hviezdne vojny: Epizóda I|1999
    tt0121765|Hviezdne vojny: Epizóda II|2002
    tt0121766|Hviezdne vojny: Epizóda III|2005
    tt3778644|Solo: Star Wars príbeh|2018
    tt3748528|Rogue One: Star Wars príbeh|2016
    tt0076759|Hviezdne vojny: Epizóda IV|1977
    tt0080684|Hviezdne vojny: Epizóda V|1980
    tt0086190|Hviezdne vojny: Epizóda VI|1983
    tt30825738|Star Wars: Mandalorian a Grogu|2026
    tt2488496|Star Wars: Sila sa prebúdza|2015
    tt2527336|Star Wars: Poslední Jediovia|2017
    tt2527338|Star Wars: Vzostup Skywalkera|2019
    @stredozem|Filmové série|Pán prsteňov a Hobit|
    tt0120737|Pán prsteňov: Spoločenstvo prsteňa|2001
    tt0167261|Pán prsteňov: Dve veže|2002
    tt0167260|Pán prsteňov: Návrat kráľa|2003
    tt0903624|Hobit: Neočakávaná cesta|2012
    tt1170358|Hobit: Smaugova pustatina|2013
    tt2310332|Hobit: Bitka piatich armád|2014
    @harry-potter|Filmové série|Harry Potter|
    tt0241527|Harry Potter a Kameň mudrcov|2001
    tt0295297|Harry Potter a Tajomná komnata|2002
    tt0304141|Harry Potter a väzeň z Azkabanu|2004
    tt0330373|Harry Potter a Ohnivá čaša|2005
    tt0373889|Harry Potter a Fénixov rád|2007
    tt0417741|Harry Potter a Polovičný princ|2009
    tt0926084|Harry Potter a Dary smrti – 1. časť|2010
    tt1201607|Harry Potter a Dary smrti – 2. časť|2011
    @marvel|Filmové série|Marvel|podľa premiéry
    tt0371746|Iron Man|2008
    tt0800080|Neuveriteľný Hulk|2008
    tt1228705|Iron Man 2|2010
    tt0800369|Thor|2011
    tt0458339|Captain America: Prvý Avenger|2011
    tt0848228|Avengers: Pomstitelia|2012
    tt1300854|Iron Man 3|2013
    tt1981115|Thor: Temný svet|2013
    tt1843866|Captain America: Zimný vojak|2014
    tt2015381|Strážcovia Galaxie|2014
    tt2395427|Avengers: Vek Ultrona|2015
    tt0478970|Ant-Man|2015
    tt3498820|Captain America: Občianska vojna|2016
    tt1211837|Doctor Strange|2016
    tt3896198|Strážcovia Galaxie 2|2017
    tt2250912|Spider-Man: Návrat domov|2017
    tt3501632|Thor: Ragnarok|2017
    tt1825683|Black Panther|2018
    tt4154756|Avengers: Nekonečná vojna|2018
    tt5095030|Ant-Man a Wasp|2018
    tt4154664|Captain Marvel|2019
    tt4154796|Avengers: Endgame|2019
    tt6320628|Spider-Man: Ďaleko od domova|2019
    tt3480822|Black Widow|2021
    tt9376612|Shang-Chi a legenda o desiatich prsteňoch|2021
    tt9032400|Eternals|2021
    tt10872600|Spider-Man: Bez domova|2021
    tt9419884|Doctor Strange v mnohovesmíre šialenstva|2022
    tt10648342|Thor: Láska a hrom|2022
    tt9114286|Black Panther: Navždy Wakanda|2022
    tt10954600|Ant-Man a Wasp: Quantumania|2023
    tt6791350|Strážcovia Galaxie 3|2023
    tt10676048|Marvels|2023
    tt6263850|Deadpool a Wolverine|2024
    tt14513804|Captain America: Nový svet|2025
    tt20969586|Thunderbolts*|2025
    tt10676052|Fantastická štvorka: Prvé kroky|2025
    tt22084616|Spider-Man: Brand New Day|2026
    tt21357150|Avengers: Doomsday|2026
    @bond|Filmové série|James Bond|
    tt0055928|Dr. No|1962
    tt0057076|Srdečné pozdravy z Ruska|1963
    tt0058150|Goldfinger|1964
    tt0059800|Thunderball|1965
    tt0062512|Žiješ len dvakrát|1967
    tt0064757|V tajnej službe Jej Veličenstva|1969
    tt0066995|Diamanty sú večné|1971
    tt0070328|Žiť a nechať zomrieť|1973
    tt0071807|Muž so zlatou zbraňou|1974
    tt0076752|Špión, ktorý ma miloval|1977
    tt0079574|Moonraker|1979
    tt0082398|Len pre tvoje oči|1981
    tt0086034|Octopussy|1983
    tt0090264|Vyhliadka na smrť|1985
    tt0093428|Dych života|1987
    tt0097742|Povolenie zabíjať|1989
    tt0113189|Zlaté oko|1995
    tt0120347|Zajtrajšok nikdy neumiera|1997
    tt0143145|Jeden svet nestačí|1999
    tt0246460|Dnes neumieraj|2002
    tt0381061|Casino Royale|2006
    tt0830515|Quantum of Solace|2008
    tt1074638|Skyfall|2012
    tt2379713|Spectre|2015
    tt2382320|Nie je čas zomrieť|2021
    @duna|Filmové série|Duna|
    tt1160419|Duna|2021
    tt15239678|Duna: Časť druhá|2024
    tt31378509|Duna: Časť tretia|2026
    @avatar|Filmové série|Avatar|
    tt0499549|Avatar|2009
    tt1630029|Avatar: Cesta vody|2022
    tt1757678|Avatar: Oheň a popol|2025
    @matrix|Filmové série|Matrix|
    tt0133093|Matrix|1999
    tt0234215|Matrix Reloaded|2003
    tt0242653|Matrix Revolutions|2003
    tt10838180|Matrix Resurrections|2021
    @pirati|Filmové série|Piráti Karibiku|
    tt0325980|Piráti Karibiku: Prekliatie Čiernej perly|2003
    tt0383574|Piráti Karibiku: Truhlica mŕtveho muža|2006
    tt0449088|Piráti Karibiku: Na konci sveta|2007
    tt1298650|Piráti Karibiku: V neznámych vodách|2011
    tt1790809|Piráti Karibiku: Salazarova pomsta|2017
    @indiana|Filmové série|Indiana Jones|
    tt0082971|Indiana Jones a dobyvatelia stratenej archy|1981
    tt0087469|Indiana Jones a Chrám skazy|1984
    tt0097576|Indiana Jones a posledná krížová výprava|1989
    tt0367882|Indiana Jones a Kráľovstvo krištáľovej lebky|2008
    tt1462764|Indiana Jones a Nástroj osudu|2023
    @jursky-park|Filmové série|Jurský park|
    tt0107290|Jurský park|1993
    tt0119567|Stratený svet: Jurský park|1997
    tt0163025|Jurský park III|2001
    tt0369610|Jurský svet|2015
    tt4881806|Jurský svet: Zánik ríše|2018
    tt8041270|Jurský svet: Nadvláda|2022
    tt31036941|Jurský svet: Znovuzrodenie|2025
    @navrat|Filmové série|Návrat do budúcnosti|
    tt0088763|Návrat do budúcnosti|1985
    tt0096874|Návrat do budúcnosti II|1989
    tt0099088|Návrat do budúcnosti III|1990
    @krstny-otec|Filmové série|Krstný otec|
    tt0068646|Krstný otec|1972
    tt0071562|Krstný otec II|1974
    tt0099674|Krstný otec III|1990
    @terminator|Filmové série|Terminátor|
    tt0088247|Terminátor|1984
    tt0103064|Terminátor 2: Deň zúčtovania|1991
    tt0181852|Terminátor 3: Vzbura strojov|2003
    tt0438488|Terminátor: Spasenie|2009
    tt1340138|Terminátor: Genisys|2015
    tt6450804|Terminátor: Temný osud|2019
    @votrelec|Filmové série|Votrelec|
    tt0078748|Votrelec|1979
    tt0090605|Votrelci|1986
    tt0103644|Votrelec 3|1992
    tt0118583|Votrelec: Vzkriesenie|1997
    tt1446714|Prometheus|2012
    tt2316204|Votrelec: Covenant|2017
    tt18412256|Votrelec: Romulus|2024
    @predator|Filmové série|Predátor|
    tt0093773|Predátor|1987
    tt0100403|Predátor 2|1990
    tt1424381|Predátori|2010
    tt3829266|Predátor: Evolúcia|2018
    tt11866324|Korisť|2022
    tt36463894|Predator: Killer of Killers|2025
    tt31227572|Predátor: Nebezpečné územie|2025
    @temny-rytier|Filmové série|Temný rytier|
    tt0372784|Batman začína|2005
    tt0468569|Temný rytier|2008
    tt1345836|Návrat Temného rytiera|2012
    @misia|Filmové série|Mission: Impossible|
    tt0117060|Mission: Impossible|1996
    tt0120755|Mission: Impossible II|2000
    tt0317919|Mission: Impossible III|2006
    tt1229238|Mission: Impossible – Ghost Protocol|2011
    tt2381249|Mission: Impossible – Národ grázlov|2015
    tt4912910|Mission: Impossible – Fallout|2018
    tt9603212|Mission: Impossible – Odplata|2023
    tt9603208|Mission: Impossible – Posledné zúčtovanie|2025
    @rychlo|Filmové série|Rýchlo a zbesilo|
    tt0232500|Rýchlo a zbesilo|2001
    tt0322259|Rýchlo a zbesilo 2|2003
    tt0463985|Rýchlo a zbesilo: Tokijská jazda|2006
    tt1013752|Rýchlo a zbesilo 4|2009
    tt1596343|Rýchlo a zbesilo 5|2011
    tt1905041|Rýchlo a zbesilo 6|2013
    tt2820852|Rýchlo a zbesilo 7|2015
    tt4630562|Rýchlo a zbesilo 8|2017
    tt6806448|Rýchlo a zbesilo: Hobbs a Shaw|2019
    tt5433138|Rýchlo a zbesilo 9|2021
    tt5433140|Rýchlo a zbesilo 10|2023
    @john-wick|Filmové série|John Wick|
    tt2911666|John Wick|2014
    tt4425200|John Wick 2|2017
    tt6146586|John Wick 3|2019
    tt10366206|John Wick 4|2023
    tt7181546|Ballerina|2025
    @bourne|Filmové série|Jason Bourne|
    tt0258463|Agent bez minulosti|2002
    tt0372183|Bournov mýtus|2004
    tt0440963|Bournovo ultimátum|2007
    tt1194173|Bournov odkaz|2012
    tt4196776|Jason Bourne|2016
    @smrtonosna-pasca|Filmové série|Smrtonosná pasca|
    tt0095016|Smrtonosná pasca|1988
    tt0099423|Smrtonosná pasca 2|1990
    tt0112864|Smrtonosná pasca 3|1995
    tt0337978|Smrtonosná pasca 4.0|2007
    tt1606378|Smrtonosná pasca: Opäť v akcii|2013
    @smrtonosna-zbran|Filmové série|Smrtonosná zbraň|
    tt0093409|Smrtonosná zbraň|1987
    tt0097733|Smrtonosná zbraň 2|1989
    tt0104714|Smrtonosná zbraň 3|1992
    tt0122151|Smrtonosná zbraň 4|1998
    @rocky|Filmové série|Rocky a Creed|
    tt0075148|Rocky|1976
    tt0079817|Rocky II|1979
    tt0084602|Rocky III|1982
    tt0089927|Rocky IV|1985
    tt0100507|Rocky V|1990
    tt0479143|Rocky Balboa|2006
    tt3076658|Creed|2015
    tt6343314|Creed II|2018
    tt11145118|Creed III|2023
    @rambo|Filmové série|Rambo|
    tt0083944|Rambo: Prvá krv|1982
    tt0089880|Rambo II|1985
    tt0095956|Rambo III|1988
    tt0462499|Rambo: Do pekla a späť|2008
    tt1206885|Rambo: Posledná krv|2019
    @sialeny-max|Filmové série|Šialený Max|
    tt0079501|Šialený Max|1979
    tt0082694|Šialený Max 2|1981
    tt0089530|Šialený Max 3|1985
    tt1392190|Šialený Max: Zbesilá cesta|2015
    tt12037194|Furiosa: Sága Šialeného Maxa|2024
    @opice|Filmové série|Planéta opíc|
    tt1318514|Zrodenie Planéty opíc|2011
    tt2103281|Úsvit planéty opíc|2014
    tt3450958|Vojna o planétu opíc|2017
    tt11389872|Kráľovstvo planéty opíc|2024
    @hry-o-zivot|Filmové série|Hry o život|
    tt1392170|Hry o život|2012
    tt1951264|Hry o život: Skúška ohňom|2013
    tt1951265|Hry o život: Drozdajka – 1. časť|2014
    tt1951266|Hry o život: Drozdajka – 2. časť|2015
    tt10545296|Hry o život: Balada o vtákoch a hadoch|2023
    tt32558705|Hunger Games: Sunrise on the Reaping|2026
    @muzi-v-ciernom|Filmové série|Muži v čiernom|
    tt0119654|Muži v čiernom|1997
    tt0120912|Muži v čiernom 2|2002
    tt1409024|Muži v čiernom 3|2012
    tt2283336|Muži v čiernom: Globálna hrozba|2019
    @danny|Filmové série|Dannyho parťáci|
    tt0240772|Dannyho jedenástka|2001
    tt0349903|Dannyho dvanástka|2004
    tt0496806|Dannyho trinástka|2007
    tt5164214|Debbie a jej parťáčky|2018
    @equalizer|Filmové série|Equalizer|
    tt0455944|Equalizer|2014
    tt3766354|Equalizer 2|2018
    tt17024450|Equalizer 3|2023
    @vreskot|Filmové série|Vreskot|
    tt0117571|Vreskot|1996
    tt0120082|Vreskot 2|1997
    tt0134084|Vreskot 3|2000
    tt1262416|Vreskot 4|2011
    tt11245972|Vreskot (2022)|2022
    tt17663992|Vreskot VI|2023
    tt27047903|Vreskot 7|2026
    @demoni|Filmové série|V zajatí démonov|
    tt1457767|V zajatí démonov|2013
    tt3065204|V zajatí démonov 2|2016
    tt7069210|V zajatí démonov 3|2021
    tt22898462|V zajatí démonov 4|2025
    @sam-doma|Filmové série|Sám doma|
    tt0099785|Sám doma|1990
    tt0104431|Sám doma 2: Stratený v New Yorku|1992
    @toy-story|Filmové série|Toy Story|
    tt0114709|Toy Story|1995
    tt0120363|Toy Story 2|1999
    tt0435761|Toy Story 3|2010
    tt1979376|Toy Story 4|2019
    tt29355505|Toy Story 5|2026
    @shrek|Filmové série|Shrek a Kocúr v čižmách|
    tt0126029|Shrek|2001
    tt0298148|Shrek 2|2004
    tt0413267|Shrek Tretí|2007
    tt0892791|Shrek: Zvonec a koniec|2010
    tt0448694|Kocúr v čižmách|2011
    tt3915174|Kocúr v čižmách: Posledné želanie|2022
    @doba-ladova|Filmové série|Doba ľadová|
    tt0268380|Doba ľadová|2002
    tt0438097|Doba ľadová 2: Obleva|2006
    tt1080016|Doba ľadová 3: Úsvit dinosaurov|2009
    tt1667889|Doba ľadová 4: Zem v pohybe|2012
    tt3416828|Doba ľadová 5|2016
    @drak|Filmové série|Ako si vycvičiť draka|
    tt0892769|Ako si vycvičiť draka|2010
    tt1646971|Ako si vycvičiť draka 2|2014
    tt2386490|Ako si vycvičiť draka 3|2019
    tt26743210|Ako si vycvičiť draka (hraný)|2025
    @mimoni|Filmové série|Ja, zloduch a Mimoni|
    tt1323594|Ja, zloduch|2010
    tt1690953|Ja, zloduch 2|2013
    tt2293640|Mimoni|2015
    tt3469046|Ja, zloduch 3|2017
    tt5113044|Mimoni 2: Zloduch prichádza|2022
    tt7510222|Ja, zloduch 4|2024
    tt32890033|Minions & Monsters|2026
    @panda|Filmové série|Kung Fu Panda|
    tt0441773|Kung Fu Panda|2008
    tt1302011|Kung Fu Panda 2|2011
    tt2267968|Kung Fu Panda 3|2016
    tt21692408|Kung Fu Panda 4|2024
    @madagaskar|Filmové série|Madagaskar|
    tt0351283|Madagaskar|2005
    tt0479952|Madagaskar 2|2008
    tt1277953|Madagaskar 3|2012
    tt1911658|Tučniaky z Madagaskaru|2014
    @basnici|Filmové série|Básnici|
    tt0082576|Jak svět přichází o básníky|1982
    tt0087495|Jak básníci přicházejí o iluze|1985
    tt0093291|Jak básníkům chutná život|1988
    tt0138558|Konec básníků v Čechách|1993
    tt0399216|Jak básníci neztrácejí naději|2004
    tt5033722|Jak básníci čekají na zázrak|2016
    @seno|Filmové série|Slunce, seno|
    tt0195274|Slunce, seno, jahody|1984
    tt0246934|Slunce, seno a pár facek|1989
    tt0168176|Slunce, seno, erotika|1991
    """
}
