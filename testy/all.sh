#!/bin/bash
# všetky skúšky; naraz najviac 3 kompilácie
D=$(dirname $(readlink -f $0)); cd $D; mkdir -p log
A="$(cat all.txt)"
j1(){ ./old.sh srv.py srv2.py > log/old.log 2>&1; }
j2(){ ./bt.sh t6 $A > log/t6.log 2>&1; echo "exit $?" >> log/t6.log; SED='s/UserDefaults\.standard/TestDefaults.current/g' ./bt.sh t9 $A > log/t9.log 2>&1; echo "exit $?" >> log/t9.log; }
j3(){ ./t11.sh > log/t11s.log 2>&1; ./check.sh > log/check.log 2>&1; }
j4(){ sleep 1; ./t14.sh > log/t14s.log 2>&1; }
j1 & j2 & j3 & j4 & wait
cat log/old.log; for t in t6 t9; do echo "== $t: $(grep -c '^ok' log/$t.log) ok"; grep -E "FAIL|error:|CHYBY|VSETKO|exit [^0]" log/$t.log | head; done; echo "== t11"; cat log/t11s.log; echo "== t14"; cat log/t14s.log; cat log/check.log
