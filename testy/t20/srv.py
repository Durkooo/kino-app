import http.server, json, re, socketserver, sys, time, urllib.parse
# Umelé TMDB pre veľký obrázok: podrobnosti filmu a seriálu s obrázkami bez nápisov.
LOG=[]; S={}
def det(tv, i):
    if i==603: return {'id':603,'title':'The Matrix','original_title':'The Matrix','original_language':'en','release_date':'1999-03-31','poster_path':'/en.jpg','backdrop_path':'/b.jpg','vote_average':8.2,'vote_count':26000,'runtime':136,'overview':'EN overview',
        'genres':[{'id':28,'name':'Action'},{'id':878,'name':'Science Fiction'}],'translations':{'translations':[{'iso_639_1':'sk','data':{'title':'Matrix','overview':'Slovenský popis'}},{'iso_639_1':'cs','data':{'title':'Matrix','overview':'Český popis'}}]},
        'images':{'backdrops':[{'file_path':'/b2.jpg','width':3840,'iso_639_1':None}],'posters':[{'file_path':'/maly.jpg','width':500,'iso_639_1':None},{'file_path':'/napis.jpg','width':2000,'iso_639_1':'en'},{'file_path':'/cisty.jpg','width':2000,'iso_639_1':None}]},'external_ids':{'imdb_id':'tt0133093'}}
    if tv and i==1399: return {'id':1399,'name':'Game of Thrones','original_name':'Game of Thrones','original_language':'en','first_air_date':'2011-04-17','poster_path':'/g.jpg','backdrop_path':None,'vote_average':8.4,'vote_count':5,'number_of_seasons':8,'episode_run_time':[],'overview':'',
        'genres':[{'id':10765,'name':'x'},{'id':18,'name':'y'}],'translations':{'translations':[{'iso_639_1':'cs','data':{'name':'Hra o trůny','overview':'Popis'}}]},'images':{'backdrops':[{'file_path':'/gb.jpg','width':1920,'iso_639_1':None}],'posters':[]},'external_ids':{'imdb_id':'tt0944947'}}
    if i==77: return {'id':77,'title':'Bez ničoho','original_title':'Bez ničoho','original_language':'sk','release_date':'','poster_path':None,'runtime':0,'vote_average':0,'vote_count':0,'images':None,'external_ids':{'imdb_id':''}}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def out(self,o,code=200):
        b=json.dumps(o).encode(); self.send_response(code); self.send_header('Content-Type','application/json'); self.send_header('Content-Length',str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u=urllib.parse.urlparse(self.path); q=dict(urllib.parse.parse_qsl(u.query)); p=u.path
        if p=='/set': S.clear(); S.update(q); return self.out({})
        if p=='/log': l=list(LOG); LOG.clear(); return self.out(l)
        if p.startswith('/cin/'): return self.out({},404)
        LOG.append(p); time.sleep(float(S.get('slow') or 0))
        if S.get('down'): return self.out({},503)
        m=re.match(r'/3/find/(tt\d+)',p)
        if m: return self.out({'movie_results':[{'id':603,'title':'Matrix','original_title':'The Matrix','original_language':'en','release_date':'1999-03-31','backdrop_path':'/f.jpg','genre_ids':[878],'vote_average':8.2,'vote_count':26000,'overview':'z hľadania'}] if m[1]=='tt0133093' else [],'tv_results':[]})
        m=re.match(r'/3/(movie|tv)/(\d+)$',p)
        if m:
            assert q['include_image_language']=='null' and q['append_to_response']=='translations,alternative_titles,images,external_ids,'+('content_ratings' if m[1]=='tv' else 'release_dates')
            d=det(m[1]=='tv',int(m[2]))
            return self.out(d) if d else self.out({},404)
        self.out({},404)
class Srv(socketserver.ThreadingMixIn,http.server.HTTPServer): daemon_threads=True; allow_reuse_address=True
Srv(('127.0.0.1',int(sys.argv[1])),H).serve_forever()
