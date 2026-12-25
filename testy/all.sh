#!/bin/bash
# všetky skúšky a typová kontrola, naraz štyri; vypíše len súhrn a chyby
D=$(dirname $(readlink -f $0)); cd $D; mkdir -p log; L="kontrola t3 t4 t5 t6 t9 t11 t14 t16 t17 $(cat extra.txt 2>/dev/null)"
echo $L | tr ' ' '\n' | xargs -P 4 -I{} ./jeden.sh {}
for t in $L; do [ $t = kontrola ] && continue; echo "== $t: $(grep -c '^ok' log/$t.log) ok  $(grep -E 'VSETKO|CHYBY|exit' log/$t.log | tr '\n' ' ')"; grep -E "FAIL|error:|Fatal" log/$t.log | head -8; done; cat log/check.log
