import http.server, json, re, socketserver, sys, time, urllib.parse
# Umelé TMDB: skutočné série filmov s českými, slovenskými a pôvodnými názvami. id: (pôvodný, cs, sk, rok, hodnotení)
S={}; LOG=[]
F={
 1:('Toy Story','Toy Story: Příběh hraček','Toy Story: Príbeh hračiek',1995,18000),2:('Toy Story 2','Toy Story 2: Příběh hraček','Toy Story 2: Príbeh hračiek',1999,14000),
 3:('Toy Story 3','Toy Story 3: Příběh hraček','Toy Story 3: Príbeh hračiek',2010,15000),4:('Toy Story 4','Toy Story 4: Příběh hraček','Toy Story 4',2019,10000),
 5:('Toy Story 5','Toy Story 5: Příběh hraček','Toy Story 5: Príbeh hračiek',2026,300),6:('Toy Story That Time Forgot','Toy Story: Prehistorické hračky','Toy Story: Prehistorické hračky',2014,500),
 7:('Toy Story of Terror!','Toy Story: Strašidelný příběh hraček',None,2013,600),
 11:('Avatar','Avatar','Avatar',2009,32000),12:('Avatar: The Way of Water','Avatar: The Way of Water','Avatar: Cesta vody',2022,12000),13:('Avatar: Fire and Ash','Avatar: Oheň a popel','Avatar: Oheň a popol',2025,2000),14:('Avatar 4',None,None,2029,0),15:('Avatar 2',None,None,2016,1),
 21:('Spider-Man','Spider-Man','Spider-Man',2002,19000),22:('Spider-Man 2','Spider-Man 2','Spider-Man 2',2004,15000),23:('Spider-Man 3','Spider-Man 3','Spider-Man 3',2007,13000),
 24:('Spider-Man: Homecoming','Spider-Man: Homecoming','Spider-Man: Návrat domov',2017,21000),25:('Spider-Man: Far From Home','Spider-Man: Daleko od domova','Spider-Man: Ďaleko od domova',2019,15000),26:('Spider-Man: No Way Home','Spider-Man: Bez domova','Spider-Man: Bez domova',2021,20000),
 31:('Jurassic Park','Jurský park','Jurský park',1993,16000),32:('The Lost World: Jurassic Park','Ztracený svět: Jurský park','Stratený svet: Jurský park',1997,8000),33:('Jurassic Park III','Jurský park 3','Jurský park 3',2001,7000),
 34:('Jurassic World','Jurský svět','Jurský svet',2015,20000),35:('Jurassic World: Fallen Kingdom','Jurský svět: Zánik říše','Jurský svet: Zánik ríše',2018,11000),36:('Jurassic World Dominion','Jurský svět: Nadvláda','Jurský svet: Nadvláda',2022,6000),37:('Jurassic World Rebirth','Jurský svět: Znovuzrození','Jurský svet: Znovuzrodenie',2025,2000),
 41:('Alien','Vetřelec','Votrelec',1979,14000),42:('Aliens','Vetřelci','Votrelci',1986,9000),43:('Alien³','Vetřelec 3','Votrelec 3',1992,5000),44:('Alien Resurrection','Vetřelec: Vzkříšení','Votrelec 4: Vzkriesenie',1997,5000),45:('Alien: Covenant','Vetřelec: Covenant','Votrelec: Covenant',2017,8000),
 51:('Dune','Duna','Duna',1984,3000),52:('Dune','Duna','Duna',2021,13000),53:('Dune: Part Two','Duna: Část druhá','Duna: Časť druhá',2024,7000),
 61:('Kolja','Kolja','Kolja',1996,200),
}
C={100:[1,2,3,4,5],110:[14,12,13,11],120:[24,25,26],130:[31,32,33,34,35,36,37],140:[41,42,43,44],150:[52,53]}
TT={'tt0000005':5,'tt0000001':1,'tt0000012':12,'tt0000026':26,'tt0000032':32,'tt0000035':35,'tt0000042':42,'tt0000053':53,'tt0000052':52,'tt0000061':61,'tt0000044':44,'tt0000011':11}
ALT={26:[('US','Spider-Man 3'),('GB','Spider-Man: Homecoming 3'),('FR','Spider-Man: Sans retour')],12:[('US','Avatar 2'),('US','Avatar'),('CZ','Avatar: Cesta vody')],35:[('US','Jurassic World 2')]}
TV={90:('The Walking Dead','Živí mrtví','Živí mŕtvi',2010,15000),91:('Fear the Walking Dead','Živí mrtví: Počátek konce','Fear the Walking Dead',2015,4000)}
TTV={'tt0000090':90}
def q0(s): return re.sub(r'[^a-z0-9 ]','',s.lower().replace('-',' '))
def item(i,lang,tv=False):
    o,cs,sk,y,v=(TV if tv else F)[i]; t={'cs':cs,'sk':sk}.get(lang) or o
    return {'id':i,('name' if tv else 'title'):t,('original_name' if tv else 'original_title'):o,'original_language':'cs' if i==61 else 'en',('first_air_date' if tv else 'release_date'):'' if y>2027 else f'{y}-06-01','vote_count':v,'poster_path':'/p.jpg','overview':'x'}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def out(self,o,code=200):
        b=json.dumps(o).encode(); self.send_response(code); self.send_header('Content-Type','application/json'); self.send_header('Content-Length',str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u=urllib.parse.urlparse(self.path); q=dict(urllib.parse.parse_qsl(u.query)); p=u.path; lang=q.get('language','en-US')[:2]
        if p=='/set': S.update(q); return self.out({})
        if p=='/log': l=list(LOG); LOG.clear(); return self.out(l)
        LOG.append(p+('?'+q['query'] if 'query' in q else '')); time.sleep(float(S.get('slow') or 0))
        if S.get('down') and re.search(S['down'],p): return self.out({'status_code':11},503)
        m=re.match(r'/3/find/(tt\d+)',p)
        if m: return self.out({'movie_results':[item(TT[m[1]],lang)] if m[1] in TT else [],'tv_results':[item(TTV[m[1]],lang,True)] if m[1] in TTV else []})
        m=re.match(r'/3/(movie|tv)/(\d+)$',p)
        if m:
            i=int(m[2]); tv=m[1]=='tv'; o,cs,sk,y,v=(TV if tv else F)[i]; k='name' if tv else 'title'
            assert q['append_to_response'].startswith('translations,alternative_titles,images,external_ids')
            col=next((c for c,l in C.items() if i in l),None) if not tv else None
            d=item(i,'en',tv); d['translations']={'translations':[{'iso_3166_1':c,'iso_639_1':l,'data':{k:'' if t is None or t==o else t,'overview':'popis '+l}} for c,l,t in [('CZ','cs',cs),('SK','sk',sk),('US','en',o)]]}
            alt=[{'iso_3166_1':c,'title':t,'type':''} for c,t in ALT.get(i,[])]; d['alternative_titles']={'results' if tv else 'titles':alt}
            if not tv: d['belongs_to_collection']={'id':col,'name':'x'} if col else None
            return self.out(d)
        m=re.match(r'/3/collection/(\d+)$',p)
        if m: return self.out({'id':int(m[1]),'name':'x','parts':[item(i,lang) for i in C[int(m[1])]]})
        m=re.match(r'/3/search/(movie|tv)$',p)
        if m:
            tv=m[1]=='tv'; w=q0(q['query']); D=TV if tv else F
            return self.out({'page':1,'total_pages':1,'results':[item(i,lang,tv) for i,x in D.items() if any(w in q0(n) for n in x[:3] if n)][:20]})
        self.out({},404)
class Srv(socketserver.ThreadingMixIn,http.server.HTTPServer): daemon_threads=True; allow_reuse_address=True
Srv(('127.0.0.1',int(sys.argv[1])),H).serve_forever()
