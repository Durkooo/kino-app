#!/bin/bash
D=$(dirname $(readlink -f $0)); cd $D; export NO_PROXY=127.0.0.1 no_proxy=127.0.0.1
python3 t14/tmdb.py 18751 > /dev/null 2>&1 & S=$!; sleep 0.4
SED='s#https://api.themoviedb.org/3/#http://127.0.0.1:18751/3/#;s/UserDefaults\.standard/TestDefaults.current/g' RUNARG=18751 LIMIT=60 ./bt.sh t14 $(cat all.txt) > log/t14.log 2>&1; echo "exit $?" >> log/t14.log
kill $S; grep -cE "^ok" log/t14.log; grep -vE "^ok" log/t14.log | head -${1:-40}
