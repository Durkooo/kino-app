import http.server, json, re, socketserver, sys, time, urllib.parse
# Umelé addony s rôzne rýchlymi súbormi. Rýchlosť je v Mb/s v adrese súboru.
P = sys.argv[1]; LOG = []
B = f'http://127.0.0.1:{P}'
S = {'rychly': [('Matrix 1999 CZ dabing 1080p.mkv', 8.4, '40')], 'pomaly': [('Matrix.1999.SK.dabing.1080p.mkv', 6.0, '4'), ('Matrix 1999 CZ 720p.mkv', 2.0, '4')],
     'pokazeny': [('Matrix 1999 CZ dabing 1080p.mkv', 5.0, 'stranka'), ('The Matrix 1999 CZ 1080p.mkv', 4.0, 'chyba'), ('Matrix (1999) CZ dabing.mkv', 3.0, '20')],
     'mrtvy': [('Matrix 1999 CZ dabing 1080p.mkv', 5.0, 'chyba')], 'prazdny': [], 'zoznam': [('Matrix 1999 CZ dabing 1080p.mkv', 5.0, 'x.m3u8')]}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, o, code=200, kind='application/json'):
        b = json.dumps(o).encode(); self.send_response(code); self.send_header('Content-Type', kind); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        p = urllib.parse.urlparse(self.path).path.split('/')
        if p[1] == 'log': l = list(LOG); LOG.clear(); return self.out(l)
        if p[1] == 'file':
            LOG.append(p[2]); k = p[2]
            if k == 'chyba': return self.out({}, 404)
            if k == 'stranka': return self.out('kredit', 200, 'text/html')
            rate = float(k) * 1e6 / 8; self.send_response(200); self.send_header('Content-Type', 'video/x-matroska'); self.send_header('Content-Length', str(4_000_000_000)); self.end_headers()
            # Prvý kúsok ide rýchlo ako pri skutočných serveroch, potom obmedzenou rýchlosťou.
            try:
                self.wfile.write(b'\0' * 100_000); t0 = time.time(); n = 0; step = int(rate / 40)
                while time.time() - t0 < 15:
                    self.wfile.write(b'\0' * step); n += step
                    time.sleep(max(0, t0 + n / rate - time.time()))
            except OSError: pass
            return
        if p[1] in S:
            if p[2] == 'manifest.json': return self.out({'id': p[1], 'version': '1', 'name': p[1].capitalize(), 'resources': ['stream'], 'types': ['movie'], 'catalogs': []})
            if p[2] == 'stream': return self.out({'streams': [{'name': p[1], 'title': f'{t}\n{str(g).replace(".", ",")} GB', 'url': f'{B}/file/{k}', 'behaviorHints': {'filename': t}} for t, g, k in S[p[1]]]})
        self.out({}, 404)
class Srv(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True; allow_reuse_address = True
Srv(('127.0.0.1', int(P)), H).serve_forever()
