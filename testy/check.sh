#!/bin/bash
# typová kontrola oboch platforiem naraz
D=$(dirname $(readlink -f $0)); cd $D; mkdir -p log
./run.sh IOS > log/IOS.log 2>&1 & ./run.sh TVOS > log/TVOS.log 2>&1 & wait
for p in IOS TVOS; do echo "== $p"; grep -vE "^\s*$" log/$p.log | tail -${1:-30}; done
