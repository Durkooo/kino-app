import http.server, json, re, socketserver, sys, threading, time, urllib.parse
# Umelý svet: /3 = TMDB, /sos = Sosáč (vlastné ID), /cine = Cinemeta, /ws = Webshare (pozná IMDb ID).
S = {}; LOG = []; L = threading.Lock(); NOW = [0, 0]   # práve bežiace otázky na katalógy, najviac naraz
def movie(i, cs, orig, date, votes=500, imdb=None, run=100, coll=None, rating=7.4, poster=True):
    return dict(id=i, cs=cs, orig=orig, date=date, votes=votes, imdb=imdb, run=run, coll=coll, rating=rating, poster=poster)
M = {m['id']: m for m in [
    movie(155, 'Temný rytíř', 'The Dark Knight', '2008-07-16', 30000, 'tt0468569', 152, rating=8.5),
    movie(7001, 'Pomsta', 'Revenge', '2026-02-01', 5, 'tt9000001', 90),
    movie(7002, 'Pomsta', 'Pomsta', '2026-03-01', 8, 'tt9000002', 130),
    movie(7004, 'Kolja', 'Kolja', '1996-05-15', 40, 'tt0116790', 105),
    movie(7005, 'Bez IMDb', 'No Imdb', '2020-01-01', 400, None, 90),
    movie(862, 'Toy Story: Příběh hraček', 'Toy Story', '1995-11-22', 18000, 'tt0114709', 81, 10194),
    movie(863, 'Toy Story 2', 'Toy Story 2', '1999-11-24', 14000, 'tt0120363', 92, 10194),
    movie(10193, 'Toy Story 3', 'Toy Story 3', '2010-06-16', 14000, 'tt0435761', 103, 10194),
    movie(301528, 'Toy Story 4', 'Toy Story 4', '2019-06-19', 9000, 'tt1979376', 100, 10194),
    movie(1084244, 'Toy Story 5', 'Toy Story 5', '2026-06-17', 900, 'tt29355505', 102, 10194),
    movie(99001, 'Toy Story 6', 'Toy Story 6', '2099-06-17', 0, 'tt9900001', 0, 10194),
    movie(99002, 'Toy Story bez plagátu', 'Toy Story X', '2012-06-17', 60, 'tt9900002', 0, 10194, poster=False),
    movie(99003, 'Toy Story bez dátumu', 'Toy Story Y', '', 60, 'tt9900003', 0, 10194),
    movie(500, 'Osamelý', 'Lonely', '2015-01-01', 900, 'tt0500000', 100, 404),
    movie(501, 'Chybná séria', 'Broken', '2015-01-01', 900, 'tt0500001', 100, 503),
] + [movie(600 + k, f'Podobný {k}', f'Similar {k}', '2014-01-01', 500 if k else 3, f'tt06000{k:02d}', 100) for k in range(12)]}
TV = {1416: dict(id=1416, cs='Chirurgové', orig="Grey's Anatomy", date='2005-03-27', votes=9000, imdb='tt0413573', rating=8.2, poster=True),
      1500: dict(id=1500, cs='Bez častí', orig='No Episodes', date='2020-01-01', votes=300, imdb='tt9100000', rating=7, poster=True)}
def item(m, tv=False):
    return {'id': m['id'], 'name' if tv else 'title': m['cs'], 'original_name' if tv else 'original_title': m['orig'], 'original_language': 'en',
            'first_air_date' if tv else 'release_date': m['date'], 'poster_path': '/p%d.jpg' % m['id'] if m['poster'] else None, 'genre_ids': [16],
            'vote_average': m['rating'], 'vote_count': m['votes']}
SOS = {'sosac2_1:movies': ('Temný rytíř - (The Dark Knight) - CZ - (2008)', '152 min', '90'), 'sosac2_2:movies': ('Pomsta - CZ - (2026)', '131 min', ''),
       'sosac2_3:movies': ('Pomsta - CZ - (2026)', '45 min', '7'), 'sosac2_4:movies': ('Kolja - CZ - (1997)', '105 min', '88'),
       'sosac2_5:movies': ('Neznámy film - CZ - (2024)', '80 min', '60'), 'sosac2_6:movies': ('Bez IMDb - (No Imdb) - CZ - (2020)', '90 min', '50')}
CINE = {'tt0413573': {'id': 'tt0413573', 'type': 'series', 'name': "Grey's Anatomy", 'releaseInfo': '2005-', 'videos': [{'id': f'tt0413573:{s}:{e}', 'season': s, 'episode': e, 'released': '2006-01-01T00:00:00Z'} for s in (1, 2, 23) for e in range(1, 11)]},
        'tt9100000': {'id': 'tt9100000', 'type': 'series', 'name': 'No Episodes', 'videos': []},
        'tt0468569': {'id': 'tt0468569', 'type': 'movie', 'name': 'The Dark Knight', 'releaseInfo': '2008', 'imdbRating': '9.0'}}
CATS = [{'type': 'movie', 'id': f'c{i}', 'name': f'Katalóg {i}', 'extra': [{'name': 'skip'}]} for i in range(20)]
def metas(cat, skip):
    if cat == 'c3': return []                                       # prázdny (podľa používateľa)
    if cat == 'nopages': skip = 0                                   # katalóg bez strán pošle vždy to isté
    if cat == 'episodes':                                           # každá časť zvlášť, seriály sa opakujú
        return [{'id': f'sosac2_{skip + k}:episodes', 'type': 'series', 'name': f'Seriál {0 if skip in (100, 200) else (skip + k) // 10} - (Show) - CZ - (2005)'} for k in range(100)] if skip < 400 else []
    if skip >= 250: return []
    n = 97 if skip == 100 else 100 if skip == 0 else 50             # v strede chýbajú tri tituly
    return [{'id': f'sosac2_{cat}{skip + k}:movies', 'type': 'movie', 'name': f'Film {skip + k} - CZ - (2020)', 'imdbRating': '75'} for k in range(n)]
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, o, code=200):
        b = json.dumps(o).encode(); self.send_response(code); self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); q = dict(urllib.parse.parse_qsl(u.query)); p = urllib.parse.unquote(u.path)
        if p == '/set': S.update(q); return self.out({})
        if p == '/log': l = list(LOG); LOG.clear(); return self.out(l)
        if p == '/most': m = NOW[1]; NOW[1] = 0; return self.out(m)
        if p.startswith('/3/discover/'): LOG.append(f"{p}|{q.get('with_watch_providers', '-')}|{q.get('with_genres', '-')}"); return self.discover(p, q)
        LOG.append(p + ('?' + q['query'] + '|' + (q.get('year') or q.get('first_air_date_year') or '-') if 'query' in q else ''))
        a = p.split('/')[1]
        if S.get('down-' + a) == '1': return self.out({}, 503)
        if a == '3': return self.tmdb(p, q)
        if a == 'sos': return self.sosac(p)
        if a == 'cine':
            m = re.match(r'/cine/meta/(movie|series)/(tt\d+)\.json$', p)
            return self.out({'meta': CINE[m[2]]}) if m and m[2] in CINE else self.out({}, 404)
        if a == 'ws':
            m = re.match(r'/ws/stream/movie/(tt\d+)\.json$', p); i = m[1] if m else ''
            if S.get('err-' + i): return self.out({}, 500)
            if S.get('none-' + i): return self.out({'streams': []})
            n = next((x for x in M.values() if x['imdb'] == i), None)
            if not n: return self.out({'streams': []})
            f = f"{n['orig'].replace(' ', '.')}.{n['date'][:4]}"
            tag = '1080p.CZ.dabing' if S.get('cz-' + i) else '1080p.SK.dabing' if S.get('sk-' + i) else '1080p.EN'
            return self.out({'streams': [{'name': 'Webshare · 1080p', 'description': f'{f}.{tag}.mkv\n💾 4.2 GB', 'url': 'http://x/1', 'behaviorHints': {'filename': f'{f}.{tag}.mkv', 'videoSize': 4200000000}}]})
        self.out({}, 404)
    def sosac(self, p):
        if p == '/sos/manifest.json':
            return self.out({'id': 'sos', 'name': 'Sosáč', 'types': ['movie', 'series'], 'resources': [{'name': 'catalog', 'types': ['movie', 'series'], 'idPrefixes': ['sosac2_']}, 'meta', 'stream'],
                             'catalogs': CATS + [{'type': 'movie', 'id': 'hladaj', 'name': 'Hľadanie', 'extra': [{'name': 'search', 'isRequired': True}]}]})
        m = re.match(r'/sos/catalog/(movie|series)/([^/]+?)(?:/skip=(\d+))?\.json$', p)
        if m:
            with L: NOW[0] += 1; NOW[1] = max(NOW)
            time.sleep(0.03)
            with L: NOW[0] -= 1
            if S.get('bad') == m[2] + '|' + (m[3] or '0'): return self.out({}, 500)
            return self.out({'metas': metas(m[2], int(m[3] or 0))})
        m = re.match(r'/sos/catalog/movie/hladaj/search=(.+)\.json$', p)
        if m: return self.out({'metas': [{'id': i, 'type': 'movie', 'name': n} for i, (n, _, _) in SOS.items() if m[1].lower() in n.lower()]})
        m = re.match(r'/sos/meta/(movie|series)/(.+)\.json$', p)
        if m:
            if m[2] in SOS: n, r, im = SOS[m[2]]; return self.out({'meta': {'id': m[2], 'type': 'movie', 'name': n, 'runtime': r, 'imdbRating': im}})
            if m[2] == 'sosac2_161554:episodes': return self.out({'meta': {'id': m[2], 'type': 'series', 'name': "Chirurgové - (Grey's Anatomy) - CZ - (2005) - 23x5", 'videos': []}})
            if m[2] == 'sosac2_13:serials': return self.out({'meta': {'id': m[2], 'type': 'series', 'name': "Chirurgové - (Grey's Anatomy) - CZ - (2005)", 'videos': [{'id': f'sosac2_141:{s}:{e}', 'season': s, 'episode': e} for s in (1, 2) for e in range(1, 6)]}})
            if m[2] == 'sosac2_14:serials': return self.out({'meta': {'id': m[2], 'type': 'series', 'name': 'Bez častí - (No Episodes) - CZ - (2020)', 'videos': []}})
            return self.out({}, 404)
        m = re.match(r'/sos/stream/(movie|series)/(.+)\.json$', p)
        if m: return self.out({'streams': [{'title': 'CZ - HD', 'url': 'http://x/' + str(k)} for k in range(0 if m[2].startswith('tt') else 2)]})
        self.out({}, 404)
    def discover(self, p, q):
        if S.get('bad') == 'discover': return self.out({}, 500)
        tv = p.endswith('/tv'); n = int(q.get('with_watch_providers', '0'))
        return self.out({'page': 1, 'total_pages': 1, 'results': [{**item(M[862], tv), 'id': 900000 + n * 100 + (50 if tv else 0) + k} for k in range(15)]})
    def tmdb(self, p, q):
        m = re.match(r'/3/search/(movie|tv)$', p)
        if m:
            tv = m[1] == 'tv'; y = q.get('first_air_date_year' if tv else 'year'); t = q['query'].lower()
            r = [x for x in (TV if tv else M).values() if t in (x['cs'] + '|' + x['orig']).lower() and (not y or x['date'][:4] == y)]
            return self.out({'page': 1, 'total_pages': 1, 'results': [item(x, tv) for x in r]})
        m = re.match(r'/3/find/(tt\d+)$', p)
        if m:
            return self.out({'movie_results': [item(x) for x in M.values() if x['imdb'] == m[1]], 'tv_results': [item(x, True) for x in TV.values() if x['imdb'] == m[1]]})
        m = re.match(r'/3/(movie|tv)/(\d+)/external_ids$', p)
        if m: x = (TV if m[1] == 'tv' else M).get(int(m[2])); return self.out({'imdb_id': x['imdb']}) if x else self.out({}, 404)
        m = re.match(r'/3/collection/(\d+)$', p)
        if m:
            if m[1] == '404': return self.out({}, 404)
            if m[1] == '503': return self.out({}, 503)
            return self.out({'id': int(m[1]), 'name': 'Séria', 'parts': [item(x) for x in sorted(M.values(), key=lambda x: -x['id']) if x['coll'] == int(m[1])]})
        m = re.match(r'/3/(movie|tv)/(\d+)$', p)
        if m:
            x = (TV if m[1] == 'tv' else M).get(int(m[2]))
            if not x: return self.out({}, 404)
            d = {**item(x, m[1] == 'tv'), 'imdb_id': x['imdb'], 'runtime': x.get('run'), 'genres': [{'id': 16, 'name': 'Animovaný'}]}
            if x.get('coll'): d['belongs_to_collection'] = {'id': x['coll'], 'name': 'Séria'}
            sim = [item(M[600 + k]) for k in range(12)] + [item(M[862]), item(M[1084244])]
            d['recommendations'] = {'results': sim[:8] + sim[12:]}; d['similar'] = {'results': sim[4:]}
            d['translations'] = {'translations': []}; d['alternative_titles'] = {'titles': []}
            return self.out(d)
        self.out({'page': 1, 'total_pages': 1, 'results': []})
class T(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True; allow_reuse_address = True; request_queue_size = 64
T(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
