V=t25/srv.py; P=18841; X="SourceSearch ProjectorLink Failover"
SED="$TM$TD;s/object: kvs, queue: \.main/object: kvs, queue: nil/;s/^import Combine\$//;s#https://webshare.cz/api/#http://127.0.0.1:$P/api/#;s#https://fastshare.cz/api/#http://127.0.0.1:$P/fs/#;s#url\.host\?\.hasPrefix\(\"free\.\"\) == true#url.path.hasPrefix(\"/free/\")#"
