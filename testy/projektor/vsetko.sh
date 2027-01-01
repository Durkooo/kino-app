#!/bin/bash
# Všetky prechody naraz (najviac 4 naraz, počítač má 4 jadrá). Použitie: vsetko.sh [názvy]
cd "$(dirname "$0")"; export NODE_PATH=$(npm root -g)
[ -f srv.pid ] && kill -0 "$(cat srv.pid)" 2>/dev/null || { python3 srv.py ../web 8123 > srv.log 2>&1 & echo $! > srv.pid; sleep 0.5; }
all=("beh_balik.js" "beh_verzia.js" "beh_plagaty.js" "beh_svetle.js" "beh_prenos.js stranka" "beh_prenos.js appka" "beh_kurzor.js 1920x1080" "beh_kurzor.js 960x480" "beh_sipky.js" "beh_prehravac.js film" "beh_prehravac.js nahrada" "beh_prehravac.js serial" "beh_prehravac.js odpocet" "beh_rychlost.js" "beh_webshare.js hrac" "beh_webshare.js chyby" "beh_webshare.js sam" "beh_sosac.js hrac" "beh_sosac.js chyby" "beh_sosac.js sam" "beh_problemy.js sekanie" "beh_problemy.js nahlasenie" "beh_problemy.js domov" "beh_novinky.js domov" "beh_novinky.js sipky" "beh_novinky.js hladanie" "beh_novinky.js hrac" "beh_novinky.js diel" "beh_novinky.js zvuk" "beh_novinky.js nemy" "beh_temy.js kurzor" "beh_temy.js sipky")
for a in "${all[@]}"; do [ $# -eq 0 ] || [[ " $* " == *" ${a#beh_} "* || "$a" == *"$1"* ]] && echo "$a"; done | xargs -P 4 -I{} sh -c 'timeout 75 node {} 2>&1'
[ $# -eq 0 ] && { node logika_starostlivost.mjs; node logika_temy.mjs; node logika_serialy.mjs; }
