#!/bin/bash
# pod záťažou nájde zaseknutý beh a vypíše zásobníky vlákien
D=/tmp/claude-0/s/774781586305/scratchpad/tc; cd $D
for i in 1 2 3; do timeout 22 sh -c 'while :; do :; done' & done
for p in $(seq 18791 18802); do LIMIT=40 opak/beh.sh t19 $p > /dev/null 2>&1 & done
sleep 22
for pid in $(pgrep -f 'opak/run187|opak/run188' | head -40); do
  c=$(tr '\0' ' ' < /proc/$pid/cmdline); case "$c" in opak/run*) ;; *) continue;; esac
  echo "PID $pid $c cpu=$(ps -o time= -p $pid) vlakien=$(ls /proc/$pid/task | wc -l)"; echo $pid >> opak/pids
done
