#!/bin/bash
D=$(dirname $(readlink -f $0)); cd $D; export NO_PROXY=127.0.0.1 no_proxy=127.0.0.1
python3 t11/srv.py 18741 > /dev/null 2>&1 & S=$!; sleep 0.4
SED='s/UserDefaults\.standard/TestDefaults.current/g' RUNARG=18741 LIMIT=70 ./bt.sh t11 $(cat all.txt) FrameRate DubbingWatch SearchHistory Search > log/t11.log 2>&1; echo "exit $?" >> log/t11.log
kill $S; grep -cE "^ok" log/t11.log; grep -vE "^ok" log/t11.log | head -${1:-40}
