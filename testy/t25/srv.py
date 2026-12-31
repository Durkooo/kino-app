import hashlib, subprocess, sys, os
# Umelý Webshare (/api, /vip, /free) a TMDB z t22 (/3).
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../t22/srv.py')).read().split('class Srv')[0])
F.update({161: ("Ocean's Eleven", 'Dannyho parťáci', 'Dannyho jedenástka', 2001, 12000, 117), 298: ("Ocean's Thirteen", 'Dannyho parťáci 3', 'Dannyho trinástka', 2007, 9000, 122)})
TT['tt0240772'] = 161
SALT = 'aB3xY9zQ'; PW = 'Tajné & heslo?=+#% 123'
def crypt(pw, salt): return subprocess.run(['openssl', 'passwd', '-1', '-salt', salt, '-stdin'], input=pw.encode() + b'\n', capture_output=True).stdout.decode().strip()
KEY = hashlib.sha1(crypt(PW, SALT).encode()).hexdigest()
W = []; INFO = {}
def w(name, mb, minutes=None, res=None, audio=None, pw=0):
    i = f'id{len(W):05d}x'; W.append((i, name, int(mb * 1e6) + len(W), pw)); INFO[i] = (minutes, res, audio)
w('Matrix (1999) CZ dabing 1080p.mkv', 4200, 136, '1920x800', ['CZE']); w('Matrix 1999.mkv', 2700, 136, '1920x800', ['CZE']); w('The.Matrix.1999.mkv', 3300, 136, '1280x534', ['ENG'])
w('Matrix.1999.BluRay.mkv', 5300, 136, '1920x1080', ['CZE', 'ENG', 'SLO']); w('Matrix 1999 HQ.mkv', 5400, 136, '1920x1080', ['', 'ENG']); w('Matrix 1999 rip.avi', 1500, 136, '720x304', ['GER'])
w('Matrix.mkv', 2000, 45, '1920x1080', ['CZE']); w('Matrix 1999 bez udajov.mkv', 2100); w('Matrix 1999 na heslo CZ.mkv', 2200, pw=1); w('Matrix 1999 CZ zvuk.mka', 300); W.append(('id00010x', 'Matrix 1999 CZ prazdny.mkv', 0, 0)); INFO['id00010x'] = (None, None, None)
w('Matrix 1999 &amp; bonus CZ 1080p.mkv', 4800, 140); w('Matrix Reloaded 2003 CZ 1080p.mkv', 4000, 138, '1920x800', ['CZE']); w('Matrix (1999) CZ 4K 2160p.mkv', 25000)
w("Dannyho+Partaci+-+Ocean's+Thirteen+CZ-SK-EN+1080p.mkv", 8200); w('Dannyho partaci 3 CZ 1080p.mkv', 8000); w('Oceans Eleven (2001).mkv', 9300, 117, '1920x800', ['CZE']); w("Ocean's Eleven 2001 CZ 1080p.mkv", 4300)
w('Přátelé S02E05 FHD 1080p CZ.mkv', 659); w('Friends.S02E05.mkv', 300, 23, '1280x720', ['SLK']); w('Přátelé S02E06 CZ 1080p.mkv', 650)
for k in range(40): w(f'Sám doma 1990 verzia {k}.mkv', 1000 + 400 * (k % 20), 103, '1920x1080', ['CZE'] if k % 2 else ['ENG'])
def esc(s): return s if '&' in s else s.replace("'", '&#039;')
class HW(H):
    def xml(self, body, status='OK', code=200): self.out(None, code, raw=f'<?xml version="1.0" encoding="UTF-8"?>\n<response><status>{status}</status>{body}<app_version>30</app_version></response>'.encode(), headers=[('Content-Type', 'text/xml; charset=UTF-8')])
    def no(self, code, text='x'): self.xml(f'<code>{code}</code><message>{text}</message>', 'FATAL')
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); q = dict(urllib.parse.parse_qsl(u.query, keep_blank_values=True))
        if u.path == '/crypt': return self.out(crypt(q['pw'], q['salt']))
        if u.path == '/key': return self.out(KEY)
        if u.path.startswith(('/vip/', '/free/')):
            rng = self.headers.get('Range') or '-'; LOG.append(f"video {u.path} {rng} {self.headers.get('Cookie') or '-'}")
            k = S.get('file', 'ok')
            if k != 'ok': return self.out({}, int(k))
            a = int(re.match(r'bytes=(\d+)-$', rng)[1]); return self.out(None, 206, raw=b'\x1a\x45\xdf\xa3' * 100, headers=[('Content-Type', 'application/octet-stream'), ('Content-Range', f'bytes {a}-{a + 399}/900000000')])
        return super().do_GET()
    def do_POST(self):
        raw = self.rfile.read(int(self.headers['Content-Length'])).decode(); q = dict(urllib.parse.parse_qsl(raw, keep_blank_values=True, strict_parsing=True)); f = self.path.strip('/').split('/')[1]
        assert self.path == f'/api/{f}/' and self.headers['Content-Type'].startswith('application/x-www-form-urlencoded') and '+' not in raw, raw
        assert PW not in q.values(), 'heslo sa neposiela'
        LOG.append(' '.join([f] + {'salt': ['username_or_email'], 'login': ['username_or_email'], 'user_data': ['wst'], 'search': ['what'], 'file_info': ['ident'], 'file_link': ['ident', 'wst']}[f][0:0] + [q[k] for k in {'salt': ['username_or_email'], 'login': ['username_or_email'], 'user_data': ['wst'], 'search': ['what'], 'file_info': ['ident'], 'file_link': ['ident', 'wst']}[f]]))
        if S.get('busy') == f and (S.get('times') != '1' or sum(l.startswith(f) for l in LOG) < 2): return self.xml('<error>Too many requests</error>', 'ERROR')
        if S.get(f) == '500': return self.xml('', 'OK', 500)
        if S.get(f) == 'html': return self.out(None, raw=b'<html>udrzba</html>', headers=[('Content-Type', 'text/html')])
        if S.get(f): return self.no(S[f])
        if f == 'salt': return self.xml(f'<salt>{SALT}</salt>') if q['username_or_email'] in ('vip', 'bez', 'konci') else self.no('SALT_FATAL_1', 'User not found.')
        if f == 'login':
            u = q['username_or_email']
            if q['password'] != KEY or q['digest'] != hashlib.md5(f'{u}:Webshare:{KEY}'.encode()).hexdigest() or q['keep_logged_in'] != '1': return self.no('LOGIN_FATAL_1', 'Invalid credentials.')
            S['n'] = str(int(S.get('n', 0)) + 1); return self.xml(f"<token>{u}-{S['n']}</token>")
        if f == 'user_data':
            u = q['wst'].split('-')[0]; return self.xml(f"<id>1</id><username>{u}</username><email>x</email><vip>{0 if u == 'bez' else 1}</vip><vip_days>{ {'vip': 120, 'bez': 0, 'konci': 0}[u]}</vip_days><vip_until>x</vip_until>")
        if f == 'search':
            assert q['category'] == 'video' and int(q['limit']) >= 100 and q['offset'] == '0'
            words = fold(q['what']).split(); hit = sorted((x for x in W if any(k in fold(x[1]).replace("'", '') for k in words)), key=lambda x: -sum(k in fold(x[1]).replace("'", '') for k in words))[:int(q['limit'])]
            return self.xml(f'<total>{len(hit)}</total>' + ''.join(f'<file><ident>{i}</ident><name>{esc(n)}</name><type>mkv</type><img>https://x/a.jpg</img><size>{s}</size><queued>0</queued><positive_votes>1</positive_votes><negative_votes>0</negative_votes><password>{p}</password></file>' for i, n, s, p in hit))
        if f == 'file_info':
            time.sleep(float(S.get('wait') or 0)); m, r, a = INFO[q['ident']]; b = '<name>x</name><size>1</size>'
            if m: b += f'<length>{int(m * 60)}</length>'
            if r: b += '<width>%s</width><height>%s</height><video><stream><width>1</width></stream></video>' % tuple(r.split('x'))
            if a: b += '<audio>' + ''.join(f'<stream><format>AC3</format><language>{l}</language></stream>' for l in a) + '</audio><subtitles><stream><language>SLO</language></stream></subtitles>'
            return self.xml(b)
        if f == 'file_link':
            assert re.fullmatch(r'[0-9a-f-]{36}', q['device_uuid']) and q['force_https'] == '1' and q['download_type'] == 'video_stream'; S.setdefault('dev', q['device_uuid']); assert S['dev'] == q['device_uuid']
            good = q['wst'].startswith('vip-') and S.get('slow') != 'always' and int(q['wst'].split('-')[1]) >= int(S.get('from', 0))
            return self.xml(f"<link>http://127.0.0.1:{sys.argv[1]}/{'vip' if good else 'free'}/{q['ident']}?a=1&amp;b=2</link>")
class Srv(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True; allow_reuse_address = True
Srv(('127.0.0.1', int(sys.argv[1])), HW).serve_forever()
