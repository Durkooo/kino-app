import http.server, json, re, socketserver, sys, time, urllib.parse
# Umelé TMDB pre návrhy: find, detail s odporúčaniami, external_ids, search. Zaznamenáva otázky a vie zlyhávať.
S={}; LOG=[]
# tt → (id, názov cs, pôvodný, rok, tv?)
T={'tt%07d'%i:(1000+i,'Film %d'%i,'Movie %d'%i,2000+i%20,False) for i in range(1,31)}
T.update({'tt00000%d'%i:(3000+i,'Seriál %d'%i,'Show %d'%i,2010+i,True) for i in range(91,96)})
S2={'pomsta':[(7001,'Pomsta','Revenge',1990),(7002,'Pomsta','Vengeance',2026)],'the further':[(7003,'Další nezdary','The Further Mis-Adventures of Cliff Booth',2026)],
    'kolja':[(7004,'Kolja','Kolja',1996)],'pelíšky':[(7005,'Pelíšky','Pelíšky',1999)]}
def item(i,t,o,y,tv=False): return {'id':i,('name' if tv else 'title'):t,('original_name' if tv else 'original_title'):o,('first_air_date' if tv else 'release_date'):f'{y}-05-01','poster_path':'/p.jpg','genre_ids':[1],'vote_average':7.0,'vote_count':500}
def recs(i,tv):
    # susedné filmy majú časť návrhov spoločnú; 5000+ sú nové tituly
    base=5000+(i%100)*5
    return [item(base+k,f'Návrh {base+k}',f'Rec {base+k}',2015,tv) for k in range(12)]
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def out(self,o,code=200):
        b=json.dumps(o).encode(); self.send_response(code); self.send_header('Content-Type','application/json'); self.send_header('Content-Length',str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u=urllib.parse.urlparse(self.path); q=dict(urllib.parse.parse_qsl(u.query)); p=u.path
        if p=='/set': S.update(q); return self.out({})
        if p=='/log': l=list(LOG); LOG.clear(); return self.out(l)
        LOG.append(p+('?'+q.get('query','')+'|'+(q.get('year') or q.get('first_air_date_year') or '-') if 'query' in q else ''))
        time.sleep(float(S.get('slow') or 0))
        if S.get('down')=='1': return self.out({'status_code':11},503)
        m=re.match(r'/3/find/(tt\d+)',p)
        if m:
            if S.get('bad')==m[1]: return self.out({'status_code':25},429)
            t=T.get(m[1]); r=[item(t[0],t[1],t[2],t[3],t[4])] if t else []
            return self.out({'movie_results':[] if t and t[4] else r,'tv_results':r if t and t[4] else []})
        m=re.match(r'/3/(movie|tv)/(\d+)/external_ids',p)
        if m: return self.out({'id':int(m[2]),'imdb_id':'' if int(m[2])%10==9 else 'tt'+m[2].zfill(9)})
        m=re.match(r'/3/(movie|tv)/(\d+)$',p)
        if m:
            i=int(m[2])
            if i==1030: return self.out({'status_code':34},404)
            r=[] if i==1029 else recs(i,m[1]=='tv')
            return self.out({**item(i,'x','x',2015,m[1]=='tv'),'genres':[{'id':1,'name':'a'}],'recommendations':{'results':r[:8]},'similar':{'results':r[4:]}})
        m=re.match(r'/3/search/(movie|tv)$',p)
        if m:
            y=q.get('year') or q.get('first_air_date_year'); l=[x for k,v in S2.items() if q.get('query','').lower().startswith(k) for x in v]
            return self.out({'page':1,'total_pages':1,'results':[item(*x) for x in l if not y or str(x[3])==y]})
        self.out({},404)
class Srv(socketserver.ThreadingMixIn,http.server.HTTPServer): daemon_threads=True; allow_reuse_address=True
Srv(('127.0.0.1',int(sys.argv[1])),H).serve_forever()
