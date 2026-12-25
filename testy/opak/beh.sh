#!/bin/bash
# opak/beh.sh <test> <port> – už skompilovaná skúška s vlastným serverom a vyrovnávacím priečinkom
D=/tmp/claude-0/s/774781586305/scratchpad/tc; T=$1; P=$2; cd $D
export XDG_CACHE_HOME=$D/opak/c$P NO_PROXY=127.0.0.1 no_proxy=127.0.0.1; rm -rf $XDG_CACHE_HOME; mkdir -p $XDG_CACHE_HOME
python3 ${SRV:-t18/srv.py} $P > /dev/null 2>&1 & S=$!; sleep 0.4
s=$(date +%s.%N)
LD_LIBRARY_PATH=$D/../swiftimg/root/usr/lib/swift/linux timeout ${LIMIT:-25} opak/run$P $P > opak/$P.log 2>&1; e=$?
printf "%s %s: exit %s, %.1f s, ok %s, zle %s\n" $T $P $e $(echo "$(date +%s.%N) - $s" | bc) $(grep -c '^ok' opak/$P.log) $(grep -c '^FAIL' opak/$P.log)
[ $e = 0 ] || { grep -E "^FAIL|Fatal|rror" opak/$P.log | cut -c1-200; tail -1 opak/$P.log | cut -c1-120; }
kill $S
