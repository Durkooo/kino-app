V=t22/srv.py; P=18811; X="SourceSearch"
SED="$TM$TD;s/^import Combine\$//;s#https://fastshare.cz/api/#http://127.0.0.1:$P/api/#;s#URL\(string: f\.url\)#URL(string: f.url.replacingOccurrences(of: \"https://data3.fastshare.cloud\", with: \"http://127.0.0.1:$P\"))#;s#\.domain: \"\.\" \+ site#.domain: \"127.0.0.1\"#;s#, \.secure: \"TRUE\"##"
