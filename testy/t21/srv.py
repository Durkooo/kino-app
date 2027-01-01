import http.server, json, re, socketserver, sys, threading, time, urllib.parse
# Umelé TMDB (zoznamy podľa žánrov a platforiem, podrobnosti) a dva addony so zdrojmi: /rychly a /pomaly.
LOG = []; S = {}; L = threading.Lock(); NOW = [0, 0]
def film(i, genre):
    return {'id': i, 'title': f'Film {i}', 'name': f'Seriál {i}', 'poster_path': f'/p{i}.jpg', 'backdrop_path': None if i % 7 == 6 else f'/b{i}.jpg', 'genre_ids': [genre], 'vote_average': 7, 'vote_count': 100}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, o, code=200):
        b = json.dumps(o).encode()
        try: self.send_response(code); self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
        except Exception: pass
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); q = dict(urllib.parse.parse_qsl(u.query)); p = u.path
        if p == '/set': S.clear(); S.update(q); return self.out({})
        if p == '/log': l = list(LOG); LOG.clear(); return self.out(l)
        if p == '/most': m = NOW[1]; NOW[1] = 0; return self.out([str(m)])
        with L: NOW[0] += 1; NOW[1] = max(NOW)
        time.sleep(float(S.get('slow') or 0.02))
        with L: NOW[0] -= 1
        m = re.match(r'/3/discover/(movie|tv)$', p)
        if m:
            g = q.get('with_genres', '-'); w = q.get('with_watch_providers', '-'); n = int(q['page']) if 'page' in q else 0
            LOG.append(f"{m[1]}|{w}|{g}|{n or '-'}|{q['sort_by']}")
            if S.get('down') or S.get('bad') == g or S.get('badpage') == str(n): return self.out({}, 503)
            if S.get('same'): return self.out({'page': 1, 'total_pages': 1, 'results': [film(k, 1 if k < 40 else int(g)) for k in range(40)]})
            base = (0 if g == '-' else int(g) * 1000) + (0 if w == '-' else int(w) * 100000) + (50000000 if m[1] == 'tv' else 0) + max(n - 1, 0) * 18
            return self.out({'page': n or 1, 'total_pages': 9, 'results': [film(base + k, 0 if g == '-' else int(g)) for k in range(20)]})
        if p.startswith('/cin/'): return self.out({}, 404)
        LOG.append(p)
        if p == '/3/movie/603': return self.out({'id': 603, 'title': 'Matrix', 'original_title': 'The Matrix', 'original_language': 'en', 'release_date': '1999-03-31', 'runtime': 136, 'external_ids': {'imdb_id': 'tt0133093'}})
        if p.startswith('/3/find/'): return self.out({'movie_results': [{'id': 603, 'title': 'Matrix', 'original_title': 'The Matrix', 'original_language': 'en', 'release_date': '1999-03-31'}], 'tv_results': []})
        m = re.match(r'/(rychly|pomaly)/stream/movie/(tt\d+)\.json$', p)
        if m:
            if m[1] == 'pomaly': time.sleep(1)
            if S.get('addon') == m[1]: return self.out({}, 503)
            t = 'CZ' if m[1] == 'rychly' else 'SK'
            return self.out({'streams': [] if m[2] == 'tt0000001' else [{'title': f'Matrix.1999.1080p.{t}.dabing.mkv', 'url': 'http://x/' + m[1], 'behaviorHints': {'filename': f'Matrix.1999.1080p.{t}.dabing.mkv'}}]})
        self.out({}, 404)
class Srv(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True; allow_reuse_address = True
Srv(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
