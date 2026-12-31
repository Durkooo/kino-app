# Server so súbormi obmedzenej rýchlosti: /cors/<Mb za sekundu>/film.mp4 alebo /zakazane/… (bez povolenia pre stránky).
import http.server, os, re, sys, time
F = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'kratke', 'film.mp4'); N = os.path.getsize(F)
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        _, kind, rate, *_ = self.path.split('/')
        def head(code, more=()):
            self.send_response(code)
            if kind == 'cors': self.send_header('Access-Control-Allow-Origin', '*')
            for k, v in more: self.send_header(k, v)
            self.end_headers()
        if rate == 'chyba': return head(404, [('Content-Length', '0')])
        if rate == 'stranka': head(200, [('Content-Type', 'text/html'), ('Content-Length', '6')]); return self.wfile.write(b'<html>')
        m = re.match(r'bytes=(\d+)-(\d*)', self.headers.get('Range', '')); a = int(m[1]) if m else 0; b = int(m[2] or N - 1) if m else N - 1; bps = float(rate) * 1e6 / 8
        head(206 if m else 200, [('Content-Type', 'video/mp4'), ('Accept-Ranges', 'bytes'), ('Content-Length', str(b - a + 1))] + ([('Content-Range', f'bytes {a}-{b}/{N}')] if m else []))
        step = max(4096, int(bps / 40)); t0 = time.time(); n = 0
        try:
            with open(F, 'rb') as f:
                f.seek(a)
                while n < b - a + 1:
                    d = f.read(min(step, b - a + 1 - n)); self.wfile.write(d); n += len(d); time.sleep(max(0, t0 + n / bps - time.time()))
        except OSError: pass
http.server.ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
