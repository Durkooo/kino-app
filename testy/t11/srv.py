import http.server, json, re, socketserver, sys, time, urllib.parse, threading
# Dva umelé addony: ws (Webshare, pozná IMDb ID) a sos (Sosáč, len hľadanie podľa názvu).
S = {}          # stav: kľúč → hodnota
LOG = []
FILMS = {'tt0133093': ('The Matrix', 1999)}
for i in range(1, 30): FILMS['tt%07d' % i] = ('Film %d' % i, 2000 + i % 20)
def ws(i):
    n, y = FILMS[i]; f = n.replace(' ', '.')
    def s(t, gb=4.2): return {'name': 'Webshare ✅ · 1080p', 'description': f'{f}.{y}.{t}.mkv\n👍 3 👎 0\n💾 {gb} GB\nLikely title match', 'url': f'http://x/{urllib.parse.quote(t)}', 'behaviorHints': {'filename': f'{f}.{y}.{t}.mkv', 'videoSize': int(gb * 1e9)}}
    if i == 'tt0133093': return [s('1080p.CZ.dabing'), s('1080p.CZ.x264')]
    out = [s('1080p.EN'), s('1080p.EN.cz.titulky')]
    if S.get('dub-ws-' + i): out += [s('1080p.CZ.dabing', 3.1)]
    # dabing má len iný film s podobným názvom
    if S.get('other-ws-' + i): f = 'Film.3'; y = 2003; out += [s('1080p.SK.dabing', 3.1), s('720p.SK.dabing', 2.1)]
    return out
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, o, code=200):
        b = json.dumps(o).encode(); self.send_response(code); self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        p = urllib.parse.unquote(self.path)
        if p.startswith('/set?'):
            for k, v in urllib.parse.parse_qsl(p[5:]): S[k] = v if v != '0' else ''
            return self.out({})
        if p == '/log':
            l = list(LOG); LOG.clear(); return self.out(l)
        LOG.append(p)
        a = p.split('/')[1]
        time.sleep(float(S.get('slow') or 0))
        if S.get('down-' + a): return self.out({'err': 1}, 500)
        m = re.search(r'/stream/movie/(.+)\.json$', p)
        if a == 'ws' and m:
            i = m[1]
            if S.get('err-' + i): return self.out({'err': 1}, 500)
            if S.get('nomatrix-ws') and i == 'tt0133093': return self.out({'streams': []})
            return self.out({'streams': ws(i) if i in FILMS else []})
        if a == 'sos':
            m2 = re.search(r'/catalog/movie/[^/]+/search=(.+)\.json$', p)
            if m2:
                q = m2[1].lower()
                return self.out({'metas': [{'id': 'sos:' + i, 'type': 'movie', 'name': f'{n} - ({y})'} for i, (n, y) in FILMS.items() if q in n.lower()]})
            if m:
                i = m[1].replace('sos:', '')
                if S.get('err-sos-' + i): return self.out({'err': 1}, 500)
                dub = i == 'tt0133093' or S.get('dub-sos-' + i)
                return self.out({'streams': [{'title': ('CZ' if dub else 'EN') + ' - HD - subtitles : CZ', 'url': 'http://x/s'}]})
        self.out({'err': 'cesta'}, 404)
class T(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True; allow_reuse_address = True
T(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
