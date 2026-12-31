#!/bin/bash
# bt.sh <priecinok testu> [zdroje…] – skopíruje zdroje z repa, skompiluje a spustí test. SED = doplnkové úpravy zdrojov.
set -e
D=$(dirname $(readlink -f $0)); T=$D/$1; shift; SW=$D/../swiftimg/root/usr/bin/swiftc
cd $T; mkdir -p src; rm -f src/*.swift
for f in "$@"; do sed -E -e 's/^import Foundation$/import Foundation\nimport FoundationNetworking/' -e 's/^import CryptoKit$//' -e 's/([sS]ession(\.shared)?)\.data\((from|for):/\1.dataL(\3:/g' -e "${SED:-s/^$//}" /home/user/kino-app/Kino/$f.swift > src/$f.swift; done
[ -f append_Stores.swift ] && cat append_Stores.swift >> src/Stores.swift
[ -f extras.swift ] && cp extras.swift src/Extras.swift || cp $D/stubs/Extras.swift src/Extras.swift
[ -f Combine.swift ] && [ $T != $D/t5 ] && cp Combine.swift src/ || cp $D/t5/Combine.swift src/Combine.swift
cp $D/stubs/Siet.swift src/Siet.swift; cp main.swift src/main.swift
$SW -swift-version 5 -suppress-warnings -o run src/*.swift
[ -n "$NORUN" ] || LD_LIBRARY_PATH=$D/../swiftimg/root/usr/lib/swift/linux timeout ${LIMIT:-60} ./run $RUNARG
