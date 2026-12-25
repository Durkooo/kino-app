#!/bin/bash
D=$(dirname $(readlink -f $0)); cd $D; export NO_PROXY=127.0.0.1 no_proxy=127.0.0.1
python3 t17/tmdb.py 18761 > /dev/null 2>&1 & S=$!; sleep 0.4
SED='s#https://api.themoviedb.org/3/#http://127.0.0.1:18761/3/#;s/UserDefaults\.standard/TestDefaults.current/g' RUNARG=18761 LIMIT=60 ./bt.sh t17 $(cat all.txt) > log/t17.log 2>&1; echo "exit $?" >> log/t17.log
kill $S; grep -cE "^ok" log/t17.log; grep -vE "^ok" log/t17.log | head -${1:-60}
