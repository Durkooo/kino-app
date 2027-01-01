V=t26/srv.py; P=18851; X="SourceSearch ProjectorLink Failover"
SED="$TM$TD;s/^import Combine\$//;s#https://kodi-api\.sosac\.to/#http://127.0.0.1:$P/s/#;s#https://www\.streamuj\.tv/#http://127.0.0.1:$P/j/#;s#host == \"streamuj\.tv\"#host == \"127.0.0.1\"#;/static func secure/,/^    }/s#\"https://\" \+#\"http://\" +#;s#https://v3-cinemeta\.strem\.io#http://127.0.0.1:$P/none#"
