import http.server,time,json,sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s):
        n=s.path.split('/')[1]; c=200; b=json.dumps({"streams":[{"title":"SK 1080p","url":"http://x/a"}]*3,"metas":[],"id":n,"name":n,"resources":[]}).encode()
        if n=='forb': c=403
        if n=='down': c=502
        if n=='html': b=b'<html>'
        if n=='empty': b=b'{"streams":[]}'
        if n=='strm500' and '/stream/' in s.path: c=500
        try: s.send_response(c); s.send_header('Content-Length',str(len(b))); s.end_headers(); s.wfile.write(b)
        except Exception: pass
    def log_message(s,*a): pass
http.server.ThreadingHTTPServer(('127.0.0.1',int(sys.argv[1])),H).serve_forever()
