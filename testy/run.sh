#!/bin/bash
# použitie: run.sh IOS|TVOS
set -e
P=$1; D=$(dirname $(readlink -f $0)); SW=$D/../swiftimg/root/usr/bin/swiftc; O=$D/out/$P; rm -rf $O; mkdir -p $O/src
python3 $D/gen_swiftui.py > $D/stubs/SwiftUI.gen
mk(){ $SW -swift-version 5 -suppress-warnings -D $P -emit-module -parse-as-library -module-name $1 -I $O -emit-module-path $O/$1.swiftmodule $2; }
cd $D; cp stubs/SwiftUI.gen $O/SwiftUI.swift
mk Combine stubs/Combine.swift; mk UIKit stubs/UIKit.swift; mk CoreMedia stubs/CoreMedia.swift; mk AVFoundation stubs/AVFoundation.swift; mk AVKit stubs/AVKit.swift; mk VLCKitSPM stubs/VLCKitSPM.swift; mk Network stubs/Network.swift; mk CryptoKit stubs/CryptoKit.swift; mk SwiftUI $O/SwiftUI.swift
for f in $(cd /home/user/kino-app/Kino && find . -name '*.swift'); do n=$(basename $f)
 sed -E "s/os\(tvOS\)/TVOS/g; s/os\(iOS\)/IOS/g; s/@objc //g; s/#selector\((\w+)\)/Selector(\"\1\")/g; s/ as CFDictionary/ as Any as? CFDictionary/g; s/ as NSString/ as Any as! NSString/g; s/key as String/String(describing: key)/g; s/UInt8\(AF_INET\)/UInt16(AF_INET)/; s/a\.pointee\.sa_len/16/" /home/user/kino-app/Kino/$f > $O/src/$n; done
grep -lE "^import (Foundation)$" $O/src/*.swift | xargs sed -i 's/^import Foundation$/import Foundation; import FoundationNetworking; import Combine/'
$SW -swift-version 5 -D $P -typecheck -parse-as-library -module-name Kino -I $O -Xfrontend -warn-long-expression-type-checking=1500 $O/src/*.swift stubs/Extras.swift
echo "OK $P"
