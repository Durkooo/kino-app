#!/bin/bash
# Uloží poznámky, testy a rozpracovaný kód do vetvy „pomocne“. Appku (main) nemení a build nespúšťa.
set -e
S=$(dirname $(readlink -f $0)); P=$S/pomocne; R=/home/user/kino-app
rm -rf $P/testy; mkdir -p $P/testy
(cd $S/tc && find . -type f \( -name '*.swift' -o -name '*.py' -o -name '*.sh' -o -name '*.txt' \) \
  -not -path './out/*' -not -path './webrules/*' -not -path './log/*' -not -path '*/src/*' -not -regex '\./\(t\|t2\|t7\|t8\|t10\|t12\|t13\|t15\)/.*' \
  -not -regex '\./t[0-9]+/\(AddonClient\|AddonHealth\|Failover\|Language\|Models\|NewEpisodes\|People\|Recommendations\|Similar\|SleepTimer\|SourceBridge\|Stores\|Subtitles\|TMDB\|VideoQuality\)\.swift' \
  -print0 | tar cf - --null -T -) | tar xf - -C $P/testy
cp $S/uloz.sh $S/priprava.sh $P/testy/
# Skúšky Kina pre projektor (vetva web): bez videí, obrázkov a stiahnutých balíkov.
mkdir -p $P/testy/projektor/webrules
cp $S/webtest/{vsetko.sh,zaklad.js,makety.js,srv.py,srv_rychlost.py,zapecat.py,mriezka.py,ikona.js,navod.js,nazivo.js,aktualizacia.js,uloz_pad.js,plynulost.js,titulky.mjs,cisla.mjs,import.mjs,zive_webshare.mjs,zive_sosac.mjs,logika_starostlivost.mjs,logika_temy.mjs,zive_vybery.js,zive_temy.js,spusti.sh} $S/webtest/beh_*.js $P/testy/projektor/
mkdir -p $P/testy/projektor/lg; cp $S/lg/odlozene/* $P/testy/projektor/lg/
mkdir -p $P/testy/vybery $P/testy/projektor/zvuk; cp $S/vybery/*.py $S/vybery/*.txt $P/testy/vybery/; cp $S/webtest/zvuk/meraj.js $P/testy/projektor/zvuk/
cp $S/tc/webrules/{main.swift,porovnaj.mjs,priprav.py} $P/testy/projektor/webrules/
cp $S/pozn.md $P/POZNAMKY.md
cd $R; git add -A -N; git diff --binary HEAD > $P/rozpracovane.patch; git rev-parse HEAD > $P/rozpracovane.zaklad; git reset -q
cd $P
if grep -rnEi "api_key=[0-9a-f]{8}|userId=[0-9A-Za-z]{4}|pass=[0-9A-Za-z]{4}|wst=[0-9A-Za-z]{4}|[^0-9a-f][0-9a-f]{32}[^0-9a-f]|@gmail|eyJhbG" --exclude-dir=.git . | grep -vE "uloz.sh" | head -5 | grep .; then echo "POZOR: možný kľúč, nenahrávam"; exit 1; fi
git add -A
git diff --cached --quiet && { echo "bez zmeny"; exit 0; }
git commit -q -F - <<MSG
${1:-Priebežné uloženie} [ci skip]

Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_014PipKKmPg5P7ATXj3rUxiS
MSG
git push -q -u origin pomocne 2>&1 | tail -2; git log --oneline -1; wc -c rozpracovane.patch
