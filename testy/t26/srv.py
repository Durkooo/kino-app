import hashlib, sys, os
# Umelý Sosáč (/s), Streamuj.tv (/j, /v, /video, /tit) a TMDB z t22 (/3).
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../t22/srv.py')).read().split('class Srv')[0])
PW = 'Tajné & heslo?=+#% 123'; KEY = hashlib.md5(PW.encode()).hexdigest(); ROOT = f'http://127.0.0.1:{sys.argv[1]}'
def t(num, n, y, d, l, minutes, **k):
    i = num
    x = {'_id': i, 'q': 'hd', 'i': f'http://kodi-api.sosac.to/obrazky/300s/{i}.jpg', 'b': f'http://kodi-api.sosac.to/obrazky/960s/{i}.jpg', 'n': n, 'd': d, 'y': str(y), 'c': 80, 'm': 87, 'g': ['Akční'], 'p': 'Popis', 'l': l, 'dl': int(minutes * 60), 's': ['Režisér'], 'w': None}
    x.update(k); return x
M = [t(2241, {'us': ['The Matrix'], 'cs': ['Matrix']}, 1999, ['cz', 'en', 'en+cztit'], 'aaa1', 136), t(2242, {'cs': ['Matrix Reloaded'], 'us': ['The Matrix Reloaded']}, 2003, ['cz'], 'aaa2', 138), t(3, None, 2020, ['cz'], 'aaa3', 90),
     t(5, {'cs': ['Pomsta - Návrat', 'Pomsta podruhé'], 'sk': ['Odveta']}, 2026, ['cz'], 'aaa5', 100, i='http://kodi-api.sosac.to/obrazky/default.jpg'), t(6, {'cs': ['Vlak'], 'sk': ['Rýchlik'], 'en': ['The Train']}, 1964, ['en+cztit'], 'aaa6', 133), t(7, {'cs': ['Bez videa']}, 2001, [], None, 0),
     t(8, {'cs': ['Gladiátor'], 'us': ['Gladiator']}, 2000, ['sk', 'ja'], 'aaa8', 155), t(9, {'cs': ['Divné']}, 2002, ['cz'], '../x?y', 90)]
S10 = t(10, {'cs': 'Přátelé', 'us': 'Friends', 'sk': 'Priatelia'}, 1994, ['cz', 'en+cztit'], None, 23)
def ep(i, s, e, name): return {**t(i, {'cs': name, 'en': 'x'}, 1995, ['cz'], f'eee{i}', 23), 'r': '1.1.1995'}
EP = {1: {1: ep(101, 1, 1, 'Pilot'), 2: ep(102, 1, 2, 'Druhá')}, 2: {5: ep(205, 2, 5, 'Piata'), 10: ep(210, 2, 10, 'Desiata')}}
def one(i):
    for s, l in EP.items():
        for e, x in l.items():
            if x['_id'] == i: return {**x, 'n': S10['n'], 'ne': x['n'], 'id': 10, 's': s, 'ep': e, 'ie': x['i'], 'y': '1994'}
V = {'aaa1': (['CZ', 'EN'], ['HD', 'SD'], ['CZ', 'SK']), 'aaa2': (['CZ'], ['SD'], []), 'aaa6': (['EN'], ['FHD', 'HD', 'SD'], ['CZ']), 'aaa8': (['SK', 'JA'], ['UHD', 'FHD'], ['CZ']), '6fcb548442d588f6dd73': (['CZ'], ['HD'], [])}
URLS = []
class HS(H):
    def text(self, s): self.out(None, raw=s.encode(), headers=[('Content-Type', 'text/html; charset=UTF-8')])
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); q = dict(urllib.parse.parse_qsl(u.query, keep_blank_values=True)); p = u.path
        if p == '/urls': l = list(URLS); URLS.clear(); return self.out(l)
        if p == '/key': return self.out([KEY])
        if p.startswith(('/s/', '/j/', '/v/')): URLS.append(self.path)
        if p == '/none/catalog/series/top/search=friends.json': return self.out({'metas': [{'id': 'tt0108778', 'type': 'series', 'name': 'Friends'}]})
        if p == '/none/meta/series/tt0108778.json': return self.out({'meta': {'id': 'tt0108778', 'type': 'series', 'name': 'Friends', 'videos': [{'id': f'tt0108778:1:{e}', 'season': 1, 'number': e, 'name': 'x', 'released': '2001-01-01T00:00:00.000Z'} for e in (1, 2, 3)]}})
        if p.startswith('/s/'): return self.sosac(p[3:], q)
        if p.startswith('/j/'): return self.player(q, {})
        if p.startswith('/v/'):
            _, _, place, l, lang, qual = p.split('/'); LOG.append(f'variant {place} {lang} {qual} {q.get("pass", "-")}')
            if S.get('down') == place: return self.text('' if S.get('how') != 'html' else '<html>chyba</html>')
            return self.text(f'\n{ROOT}/video/{place}/{l}-{lang}-{qual}.mp4?x=1\n')
        if p.startswith('/tit/'): return self.out(None, raw='\ufeff1\n00:00:01,000 --> 00:00:02,000\nAhoj\n'.encode())
        if p.startswith('/video/'):
            r = self.headers.get('Range') or '-'; LOG.append(f'video {p} {r}'); k = S.get('file', 'ok')
            if k != 'ok': return self.out({}, int(k))
            a = int(re.match(r'bytes=(\d+)-$', r)[1]); return self.out(None, 206, raw=b'\0\0\0 ftypisom' * 50, headers=[('Content-Type', 'video/mp4'), ('Content-Range', f'bytes {a}-{a + 599}/900000000')])
        return super().do_GET()
    def do_POST(self):
        u = urllib.parse.urlparse(self.path); URLS.append(self.path); raw = self.rfile.read(int(self.headers['Content-Length'])).decode()
        assert self.headers['Content-Type'].startswith('application/x-www-form-urlencoded') and '+' not in raw and PW not in urllib.parse.unquote(raw), raw
        self.player(dict(urllib.parse.parse_qsl(u.query)), dict(urllib.parse.parse_qsl(raw, keep_blank_values=True, strict_parsing=True)))
    def sosac(self, p, q):
        LOG.append('sosac ' + p + (' ' + q['q'] if 'q' in q else '') + (' ' + q['stranka'] if q.get('stranka', '1') != '1' else ''))
        if S.get('sosac') == '500': return self.out({}, 500)
        if S.get('sosac') == 'html': return self.out(None, raw=b'<html>')
        if p.endswith('simple-search'):
            assert q['pocet'] == '100'; w = fold(q['q']); src = M if p.startswith('movies') else [S10]
            def names(x): return [n for v in (x['n'] or {}).values() for n in (v if isinstance(v, list) else [v])]
            hit = [x for x in src if any(w in fold(n) for n in names(x))]; return self.out(hit or ({} if S.get('empty') else []))
        if p == 'movies/lists/popular':
            n = int(q['stranka']); return self.out(M + M[:1] + [t(1000 * n + k, {'cs': [f'Film {n}-{k}']}, 2000, ['cz'], f'b{k}', 90) for k in range(90 if n == 1 else 91)] if n < 3 else [])
        if p == 'episodes/lists/news-with-dubbing': return self.out([one(205), one(210)])
        m = re.match(r'(movies|serials|episodes)/(\d+)$', p); i = int(m[2]) if m else 0
        if m and m[1] == 'movies': r = next((x for x in M if x['_id'] == i), None)
        elif m and m[1] == 'serials': r = {**{str(s): {str(e): x for e, x in l.items()} for s, l in EP.items()}, '0': [ep(900, 0, 0, 'Špeciál')], 'info': {**S10, '_id': 10}} if i == 10 else None
        elif m: r = one(i)
        else: r = [] if '/lists/' in p else None
        return self.out(r) if r is not None else self.out({'code': 404, 'message': 'Not found'}, 404)
    def player(self, q, b):
        a = q.get('action'); LOG.append(f"{a} {q.get('link', '-')} {q.get('location', '-')} {b.get('login', '-')}{' v adrese' if 'login' in q else ''}"); time.sleep(float(S.get('slow') or 0))
        if S.get('player') == a: return self.out({}, 500)
        if S.get('player') == 'html': return self.out(None, raw=b'ILLEGAL REQUEST')
        if a == 'check-user':
            assert q.get('passwordinmd5') == '1' and 'login' not in q and 'password' not in q; who = b['login']; ok = b['password'] == KEY
            r = {'premium': 2, 'datum': 2, 'bez': 1, 'divny': 0}.get(who, 0) if ok else 0; now = int(time.time())
            e = {'premium': now + 100 * 86400 - 50, 'datum': time.strftime('%d.%m.%Y %H:%M', time.gmtime(now + 10 * 86400)), 'bez': now - 86400}.get(who, 0) if ok else 0
            return self.out({'version': '1.0', 'action': a, 'result': r, 'UID': 5 if r else 0, 'cookie': 0, 'expiration': e})
        assert a == 'get-video-links' and q['d'] == '19' and q['location'] in '12'; l = q['link']; who = {**b, **q}; name = who.get('login'); msg = None
        if name and S.get('blind') and 'login' not in q: name = None
        if name: msg = None if who['password'] == KEY and name in ('premium', 'datum', 'divny') else 'Nemáte platné premium. Přehraje se pouze část videa.' if who['password'] == KEY and name == 'bez' else 'Uživatel s tímto jménem a heslem na streamuj.tv neexistuje. Přehraje se pouze část videa.'
        if S.get('gone') == q['location']: return self.out({'result': 1, 'errormessage': None, 'URL': None})
        v = V.get(l) or (['CZ'], ['HD'], []) if l.startswith('eee') else V.get(l)
        if not v: return self.out({'result': 1, 'errormessage': 0, 'URL': None})
        tail = f"?pass={name}:::{who['password']}" if name else ''
        def variant(lang):
            d = {k: f"{ROOT}/v/{q['location']}/{l}/{lang}/{k}{tail}" for k in v[1]}
            if v[2] and lang != 'CZ': d['subtitles'] = {s: f'{ROOT}/tit/{l}-{s}.srt' for s in v[2]}
            return d
        self.out({'result': 1, 'errormessage': msg, 'URL': {**{x: variant(x) for x in v[0]}, 'XX': {'HD': 'https://example.com/v'}}})
class Srv(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True; allow_reuse_address = True
Srv(('127.0.0.1', int(sys.argv[1])), HS).serve_forever()
