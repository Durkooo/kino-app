import http.server, json, re, socketserver, sys, urllib.parse
# Umelé TMDB: zoznam podľa dĺžky filmu, séria o štyroch dieloch, hľadanie s preklepom.
LOG = []
def film(i, **k): return {'id': i, 'title': f'Film {i}', 'original_title': f'Movie {i}', 'poster_path': f'/p{i}.jpg', 'vote_average': 7, 'vote_count': 100, **k}
PARTS = [film(901, title='Prvý', original_title='First', release_date='2001-01-01'), film(903, title='Tretí', original_title='Third', release_date='2007-01-01'),
         film(902, title='Druhý', original_title='Second', release_date='2004-01-01'), film(904, title='Budúci', original_title='Future', release_date='2099-01-01')]
IMDB = {901: 'tt0000901', 902: 'tt0000902', 903: 'tt0000903', 904: 'tt0000904', 603: 'tt0133093'}
MATRIX = film(603, title='Matrix', original_title='The Matrix', release_date='1999-03-31', vote_count=25000)
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, o, code=200):
        b = json.dumps(o).encode(); self.send_response(code); self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); q = dict(urllib.parse.parse_qsl(u.query)); p = u.path
        if p == '/log': l = list(LOG); LOG.clear(); return self.out(l)
        m = re.match(r'/3/discover/(movie|tv)$', p)
        if m:
            n = int(q['page']); LOG.append(f"{m[1]}|{q.get('with_genres', '-')}|{n}|{q.get('with_runtime.gte', '-')}-{q.get('with_runtime.lte', '-')}")
            return self.out({'page': n, 'total_pages': 8, 'results': [film((n - 1) * 20 + k) for k in range(20)]})
        LOG.append(p + ('?' + q['query'] if 'query' in q else ''))
        m = re.match(r'/3/find/(tt\d+)$', p)
        if m:
            f = next((f for f in PARTS + [MATRIX] if IMDB[f['id']] == m[1]), None); return self.out({'movie_results': [f] if f else [], 'tv_results': []})
        m = re.match(r'/3/movie/(\d+)$', p)
        if m:
            f = next((f for f in PARTS + [MATRIX] if f['id'] == int(m[1])), None)
            return self.out({**f, 'belongs_to_collection': {'id': 77, 'name': 'Séria'} if f['id'] > 900 else None, 'external_ids': {'imdb_id': IMDB[f['id']]}})
        m = re.match(r'/3/movie/(\d+)/external_ids$', p)
        if m: return self.out({'imdb_id': IMDB.get(int(m[1]))})
        if p == '/3/collection/77': return self.out({'name': 'Séria', 'parts': PARTS})
        if p == '/3/search/multi':
            return self.out({'results': [dict(MATRIX, media_type='movie')] if q['query'] in ('mat', 'matrix') else [dict(film(5, title='Mätrxi krátky', vote_count=1), media_type='movie')] if q['query'] == 'matrxi' else []})
        self.out({}, 404)
class Srv(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True; allow_reuse_address = True
Srv(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
