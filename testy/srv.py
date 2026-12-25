import http.server,time,json,sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s):
        if s.path.startswith('/slow'): time.sleep(3)
        b=json.dumps({"streams":[{"title":"SK 1080p","url":"http://x/a"}]}).encode()
        try: s.send_response(200); s.send_header('Content-Length',str(len(b))); s.end_headers(); s.wfile.write(b)
        except Exception: pass
    def log_message(s,*a): pass
http.server.ThreadingHTTPServer(('127.0.0.1',int(sys.argv[1])),H).serve_forever()
