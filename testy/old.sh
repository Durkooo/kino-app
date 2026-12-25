#!/bin/bash
# staršie skúšky (t3 náhrada zdroja, t4 zvuk a ľudia, t5 kalendár, časovač, stav addonov) s aktuálnymi zdrojmi
D=$(dirname $(readlink -f $0)); cd $D; mkdir -p log; export NO_PROXY=127.0.0.1 no_proxy=127.0.0.1
A="$(cat all.txt) Subtitles Failover AddonHealth"
one() { # test server port
  if [ -n "$2" ]; then python3 $2 $3 > /dev/null 2>&1 & S=$!; sleep 0.4; fi
  RUNARG=$3 ./bt.sh $1 $A > log/$1.log 2>&1; echo "exit $?" >> log/$1.log
  [ -n "$S" ] && kill $S
}
one t3 $1 18731 & one t4 & one t5 $2 18732 & 
wait %1 %2 %3
for t in t3 t4 t5; do echo "== $t: $(grep -c '^ok' log/$t.log) ok"; grep -E "FAIL|error|CHYBY|VSETKO|exit [^0]" log/$t.log | head -8; done
