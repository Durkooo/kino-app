import http.server, json, re, socketserver, sys, threading, time, unicodedata, urllib.parse
# Umelý FastShare (/api, /download.php) a TMDB (/3). Názvy súborov sú vymyslené podľa skutočných.
S = {}; LOG = []
F = {603: ('The Matrix', 'Matrix', 'Matrix', 1999, 26000, 136), 604: ('The Matrix Reloaded', 'Matrix Reloaded', 'Matrix Reloaded', 2003, 11000, 138),
     346364: ('It', 'To', 'To', 2017, 20000, 135), 911430: ('F1', 'F1', 'F1', 2025, 3000, 156), 438631: ('Dune', 'Duna', 'Duna', 2021, 13000, 155), 841: ('Dune', 'Duna', 'Duna', 1984, 3000, 137),
     771: ('Home Alone', 'Sám doma', 'Sám doma', 1990, 11000, 103)}
TV = {1668: ('Friends', 'Přátelé', 'Priatelia', 1994, 8000, 0)}
TT = {'tt0133093': 603, 'tt1396484': 346364, 'tt16311594': 911430, 'tt1160419': 438631, 'tt0099785': 771}
TTV = {'tt0108778': 1668}
def item(i, lang, tv=False):
    o, cs, sk, y, v, r = (TV if tv else F)[i]; t = {'cs': cs, 'sk': sk}.get(lang) or o
    return {'id': i, 'name' if tv else 'title': t, 'original_name' if tv else 'original_title': o, 'original_language': 'en',
            'first_air_date' if tv else 'release_date': f'{y}-06-01', 'vote_count': v, 'poster_path': '/p.jpg', 'overview': 'x'}
FILES = []
def f(name, mb, minutes, res='1080p', **k):
    n = len(FILES) + 1; s = int(minutes * 60)
    d = {'id': str(3600000 + n), 'position': str(n), 'filename': name, 'url': f'https://fastshare.cloud/{3600000 + n}/x', 'data': {'unit': 'B', 'value': str(int(mb * 1e6) + n)},
         'download_url': f'https://data3.fastshare.cloud/download.php?id={3600000 + n}&s=x', 'resolution': res, 'uploaded_date': '2026-01-01',
         'duration_f': '%02d:%02d:%02d' % (s // 3600, s // 60 % 60, s % 60), 'duration': {'unit': 's', 'value': str(s)}, 'thumbnail': ''}
    d.update(k); FILES.append(d)
f('Matrix (1999) CZ dabing 1080p.mkv', 4200, 136); f('Matrix 1999 CZ dabing.mkv', 900, 136); f('The Matrix 1999 1080p EN.mkv', 9000, 136); f('Matrix 1999 SK dabing.avi', 1500, 131, '720p')
f('Matrix (1999) CZ 4K.mkv', 22000, 136, '3840x1600'); f('Matrix Reloaded 2003 CZ.mkv', 4000, 138); f('Matrix 1999 cd1 CZ.avi', 700, 68, '480p')
f('Matrix &#39;99 &amp; bonus 1999 CZ.mkv', 5100, 140); f('Matrix 1999 dokument.mkv', 700, 45)
f('To (2017) CZ dabing.mkv', 4000, 135); f('It.2017.1080p.CZ.mkv', 8000, 135); f('Spolu to dáme (2017) CZ dabing.mkv', 3000, 107); f('Všechno je to o penězích (2017) CZ.mp4', 1500, 90)
f('To.mkv', 5000, 135.5); f('Jumanji - Vítejte v džungli! (2017) CZ to je.mkv', 5000, 119)
f('F1 (2025) CZ.mkv', 8000, 155); f('F1 2025 - VC Nizozemsko.mkv', 5000, 131); f('F1 2025 Monaco - kvalifikacia.mkv', 5000, 94); f('F1.mkv', 3000, 155)
f('Duna SK dabing.mkv', 3400, 155); f('Duna (1984) CZ.mkv', 3000, 137); f('Duna 2021 CZ.mkv', 3600, 155); f('Duna.mkv', 3000, 137)
f('Přátelé S02E05 CZ dabing 1080p.mkv', 350, 23); f('Friends.S02E05.1080p.mkv', 600, 23); f('LEGO Friends S02E05 CZ dabing.mp4', 170, 11); f('Your Friends and Neighbors S02E05 CZ titulky.mp4', 540, 45); f('Přátelé S02E06 CZ.mkv', 350, 23); f('Přátelé 2. série 5. díl.avi', 200, 23, '480p')
for k in range(30): f(f'Sám doma 1990 CZ dabing kópia {k}.mkv', 3000 if k < 20 else 1000 * (k - 18), 103)
f('Sám doma 1990 SK dabing.mkv', 3000, 103)
def fold(s): return ''.join(c for c in unicodedata.normalize('NFD', s.lower()) if not unicodedata.combining(c))
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, o, code=200, raw=None, headers=()):
        b = raw if raw is not None else json.dumps(o).encode(); self.send_response(code)
        for k, v in headers: self.send_header(k, v)
        if raw is None: self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); q = dict(urllib.parse.parse_qsl(u.query, keep_blank_values=True)); p = u.path; lang = q.get('language', 'en-US')[:2]
        if p == '/set': S.clear(); S.update(q); return self.out({})
        if p == '/log': l = list(LOG); LOG.clear(); return self.out(l)
        if p == '/api/api_kodi.php': return self.api(u.query, q)
        if p == '/download.php': return self.file(q)
        m = re.match(r'/3/find/(tt\d+)', p)
        if S.get('tmdb') == '500': return self.out({}, 500)
        if m: return self.out({'movie_results': [item(TT[m[1]], lang)] if m[1] in TT else [], 'tv_results': [item(TTV[m[1]], lang, True)] if m[1] in TTV else []})
        m = re.match(r'/3/(movie|tv)/(\d+)$', p)
        if m:
            i = int(m[2]); tv = m[1] == 'tv'; o, cs, sk, y, v, r = (TV if tv else F)[i]; k = 'name' if tv else 'title'; d = item(i, 'en', tv); d['runtime'] = r
            d['translations'] = {'translations': [{'iso_3166_1': c, 'iso_639_1': l, 'data': {k: '' if t == o else t}} for c, l, t in [('CZ', 'cs', cs), ('SK', 'sk', sk), ('US', 'en', o)]]}
            return self.out(d)
        m = re.match(r'/3/search/(movie|tv)$', p)
        if m:
            tv = m[1] == 'tv'; w = fold(q['query']); return self.out({'results': [item(i, lang, tv) for i, x in (TV if tv else F).items() if any(w in fold(n) for n in x[:3])]})
        self.out({}, 404)
    def api(self, raw, q):
        if q.get('process') == 'login':
            LOG.append('login ' + q.get('login', '')); time.sleep(float(S.get('slow') or 0))
            if S.get('login'): return self.out({}, int(S['login']))
            if not q.get('password'): return self.out({'response': 'MISSING'}, 400)
            if q['password'] != 'tajné & heslo?=+#%': return self.out({'response': 'INVALID_LOGIN'}, 401)
            user = {'neobmedzene': ('True', '0'), 'cislo': (1, 0), 'pravda': (True, None), 'kredit': ('False', '4500'), 'maly': ('False', '900'), 'prazdny': ('False', '0'), 'neznamy': (None, None)}[q['login']]
            return self.out({'user': {'hash': S.get('hash', 'abc123'), 'unlimited': user[0], 'data': {'unit': 'MB', 'value': user[1]}}})
        t = q.get('term', ''); LOG.append(t)
        assert q['pagination'] == '200' and q['adult'] == 'false' and '+' not in raw, raw
        if S.get('search') == '500' or S.get('search') == t: return self.out({}, 500)
        words = [w for w in fold(t).split() if len(w) > 1]; year = [w for w in words if re.fullmatch(r'(19|20)\d\d', w)]
        hit = [x for x in FILES if any(w in fold(x['filename']).replace('.', ' ') for w in words if w not in year) and all(y in x['filename'] for y in year)]
        b = json.dumps({'search': {'total': str(len(hit)), 'total_pages': '1', 'file': hit}}, ensure_ascii=False).encode()
        # poškodený znak v názve, tak ako v skutočných odpovediach
        self.out(None, raw=b.replace('bonus'.encode(), b'bo\xed\xa0\xbdnus'), headers=[('Content-Type', 'application/json')])
    def file(self, q):
        rng = self.headers.get('Range') or '-'; cookie = self.headers.get('Cookie') or '-'; LOG.append(f"file {q['id']} {rng} {cookie}")
        k = S.get('file', 'ok'); k = 'ok' if k == '404-1' and any(l.startswith('file ') and l.split()[1] != q['id'] for l in LOG) else k
        if cookie != 'FASTSHARE=' + S.get('hash', 'abc123'): return self.out({}, 403)
        if k in ('403', '404', '503', '500'): return self.out({}, int(k))
        if k == '404-1': return self.out({}, 404)
        if k == 'html': return self.out(None, raw=b'<html>dosiel kredit</html>', headers=[('Content-Type', 'text/html')])
        if k == 'empty': return self.out(None, raw=b'')
        a = int(re.match(r'bytes=(\d+)-$', rng)[1])
        if k == 'norange': return self.out(None, raw=b'\x1a\x45\xdf\xa3' * 100, headers=[('Content-Type', 'video/x-matroska')])
        self.out(None, 206, raw=b'\x1a\x45\xdf\xa3' * 100, headers=[('Content-Type', 'application/octet-stream'), ('Content-Range', f'bytes {a}-{a + 399}/900000000')])
class Srv(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True; allow_reuse_address = True
Srv(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
