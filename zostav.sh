#!/bin/bash
# Zloží zdroj/*.js do kino.js, dopíše číslo verzie do index.html a verzia.json a zabalí appku do kino.wgt.
# Po zmene v zdroj/ alebo style.css spustiť a nahrať všetko naraz. Použitie: zostav.sh [cesta k esbuild]
set -e
cd "$(dirname "$0")"
"${1:-esbuild}" zdroj/app.js --bundle --format=iife --target=chrome108 --charset=utf8 --minify --outfile=kino.js --log-level=warning
sum() { sha256sum "$1" | cut -d' ' -f1; }
JS=$(sum kino.js); CSS=$(sum style.css); V=$(cat kino.js style.css | sha256sum | cut -c1-8)
sed -i -E "s/(kino\.js|style\.css)\?v=[0-9a-f]+/\1?v=$V/g" index.html
if ! grep -qs "\"$JS\".*\"$CSS\"" verzia.json; then echo "{\"n\":$(date +%s),\"js\":\"$JS\",\"css\":\"$CSS\",\"jb\":$(wc -c < kino.js),\"cb\":$(wc -c < style.css)}" > verzia.json; fi
N=$(sed -E 's/.*"n":([0-9]+).*/\1/' verzia.json)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp appka/config.xml appka/index.html appka/ikona.png kino.js style.css "$T"
sed "s/PACKED = 0;/PACKED = $N;/" appka/start.js > "$T/start.js"
grep -q "PACKED = $N;" "$T/start.js"
# Rovnaký obsah dá vždy rovnaký balík.
find "$T" -exec touch -d "@$N" {} +
rm -f kino.wgt
(cd "$T" && TZ=UTC zip -q -X -9 "$OLDPWD/kino.wgt" config.xml ikona.png index.html kino.js start.js style.css)
echo "verzia $N ($V): kino.js $(wc -c < kino.js) bajtov, kino.wgt $(wc -c < kino.wgt) bajtov"
