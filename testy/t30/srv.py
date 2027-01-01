import http.server, json, re, socketserver, sys, time, urllib.parse
# Umelé TMDB a Cinemeta: témy, slovenské a české filmy, vek a hodnotenie z IMDb.
LOG = []; S = {}
def film(i, **k): return {'id': i, 'title': f'Film {i}', 'original_title': f'Movie {i}', 'poster_path': f'/p{i}.jpg', 'vote_average': 7, 'vote_count': 100, **k}
def dates(*c): return {'results': [{'iso_3166_1': k, 'release_dates': [{'certification': x, 'type': t} for x, t in v]} for k, v in c]}
FILMS = {1: film(1, external_ids={'imdb_id': 'tt0000001'}, runtime=100, release_dates=dates(('US', [('R', 3)]), ('DE', [('16', 3)]), ('CZ', [('', 3), ('15', 4)]))),
         2: film(2, external_ids={'imdb_id': 'tt0000002'}, release_dates=dates(('US', [('PG', 3)]))),
         3: film(3, external_ids={'imdb_id': None}, release_dates={'results': [None, {'iso_3166_1': 'SK'}, {'x': 1}]}), 4: film(4, external_ids={'imdb_id': 'tt0000004'}, release_dates='zle')}
TV = {9: {'id': 9, 'name': 'Seriál', 'original_name': 'Show', 'poster_path': '/s.jpg', 'vote_average': 8, 'vote_count': 99, 'number_of_seasons': 2, 'external_ids': {'imdb_id': 'tt0000009'}, 'content_ratings': {'results': [{'iso_3166_1': 'US', 'rating': 'TV-MA'}, {'iso_3166_1': 'GB', 'rating': '15'}]}}}
RATED = {'tt0000001': '8.6', 'tt0000002': None, 'tt0000009': '9.1'}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, o, code=200):
        b = json.dumps(o).encode(); self.send_response(code); self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); q = dict(urllib.parse.parse_qsl(u.query)); p = u.path
        if p == '/set': S.clear(); S.update(q); return self.out({})
        if p == '/log': l = list(LOG); LOG.clear(); return self.out(l)
        if p == '/3/discover/movie':
            n = int(q.pop('page')); q.pop('api_key', 0); assert q.pop('language') == 'sk-SK' and q.pop('include_adult') == 'false'
            LOG.append(f'{n}|' + '&'.join(f'{k}={v}' for k, v in sorted(q.items())))
            few = q.get('with_original_language') == 'sk'
            return self.out({'page': n, 'total_pages': 1 if few else 3, 'results': [film((n - 1) * 20 + k + (1000 if few else 0)) for k in range(4 if few else 20)]})
        LOG.append(p)
        if S.get('down') and p.startswith('/cin'): return self.out({}, 503)
        m = re.match(r'/3/(movie|tv)/(\d+)$', p)
        if m:
            want = 'content_ratings' if m[1] == 'tv' else 'release_dates'; assert q['append_to_response'].split(',')[-1] == want
            f = (TV if m[1] == 'tv' else FILMS).get(int(m[2])); return self.out(f or {}, 200 if f else 404)
        m = re.match(r'/cin/meta/movie/(tt\d+)\.json$', p)
        if m: return self.out({'meta': {'id': m[1], 'type': 'movie', 'name': 'X', 'imdbRating': RATED.get(m[1])}} if m[1] in RATED else {})
        m = re.match(r'/cin/catalog/series/last-videos/lastVideosIds=(tt\d+)\.json$', p)
        if m: return self.out({'metasDetailed': [{'id': m[1], 'type': 'series', 'name': 'X', 'imdbRating': RATED.get(m[1])}]})
        self.out({}, 404)
class Srv(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True; allow_reuse_address = True
Srv(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
