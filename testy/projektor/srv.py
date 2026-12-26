# Malý server s podporou Range (ako GitHub Pages). Použitie: srv.py <priečinok> <port> [priečinok_videí]
import http.server, os, re, sys
K, P, VID = sys.argv[1], int(sys.argv[2]), (sys.argv[3] if len(sys.argv) > 3 else None)
T = {".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8", ".svg": "image/svg+xml", ".json": "application/json", ".html": "text/html; charset=utf-8", ".mp4": "video/mp4", ".mkv": "video/x-matroska", ".avi": "video/x-msvideo"}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        c = self.path.split("?")[0].lstrip("/") or "index.html"
        f = os.path.join(VID, os.path.basename(c)) if VID and c.startswith("video/") else os.path.join(K, c)
        if c.startswith('skuska/'): f = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'kratke', os.path.basename(c))
        if not os.path.isfile(f): return self.send_error(404)
        d = open(f, "rb").read(); n = len(d); m = re.match(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        a, b = (int(m[1]), int(m[2] or n - 1)) if m else (0, n - 1); b = min(b, n - 1)
        self.send_response(206 if m else 200)
        t = "video/webm" if VID and c.startswith("video/") else T.get(os.path.splitext(c)[1], "application/octet-stream")
        self.send_header("Content-Type", t); self.send_header("Accept-Ranges", "bytes"); self.send_header("Content-Length", str(b - a + 1))
        if m: self.send_header("Content-Range", f"bytes {a}-{b}/{n}")
        self.end_headers()
        try: self.wfile.write(d[a:b + 1])
        except (BrokenPipeError, ConnectionResetError): pass
http.server.ThreadingHTTPServer(("127.0.0.1", P), H).serve_forever()
