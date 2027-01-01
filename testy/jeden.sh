#!/bin/bash
# jeden.sh <test> – spustí jednu skúšku s jej serverom a úpravami; výpis do log/<test>.log
D=$(dirname $(readlink -f $0)); cd $D; mkdir -p log; export NO_PROXY=127.0.0.1 no_proxy=127.0.0.1
A="$(cat all.txt)"; T=$1; X=""; S=""; TD='s/UserDefaults\.standard/TestDefaults.current/g'; TM='s#https://api.themoviedb.org/3/#http://127.0.0.1:PORT/3/#;'; export SED= RUNARG= LIMIT=
TC="s#https://v3-cinemeta.strem.io/#http://127.0.0.1:PORT/cin/#;"
export XDG_CACHE_HOME=$D/$T/cache; [ $T = kontrola ] || { rm -rf $D/$T/cache; mkdir -p $D/$T/cache; }
case $T in
  t3) V=srv.py; P=18731; X="Subtitles Failover AddonHealth";; t4) X="Subtitles Failover AddonHealth";; t5) V=srv2.py; P=18732; X="Subtitles Failover AddonHealth";;
  t9) SED=$TD;; t11) V=t11/srv.py; P=18741; X="FrameRate SearchHistory"; SED=$TD; LIMIT=70;;
  t14) V=t14/tmdb.py; P=18751; SED="$TM$TD";; t17) V=t17/tmdb.py; P=18761; SED="$TM$TD";;
  kontrola) ./check.sh > log/check.log 2>&1; exit;;
  *) [ -f $T/env.sh ] && . $T/env.sh;;
esac
SED=${SED//PORT/$P}
if [ -n "$V" ]; then python3 $V $P > /dev/null 2>&1 & S=$!; sleep 0.4; RUNARG=$P; fi
./bt.sh $T $A $X > log/$T.log 2>&1; echo "exit $?" >> log/$T.log
[ -n "$S" ] && kill $S
