import json, re, sys, unicodedata, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
def get(u):
    for _ in range(3):
        try: return json.load(urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0"}), timeout=20))
        except Exception as e: err = e
    return {"metas": [], "err": str(err)}
def norm(s): return "".join(c for c in unicodedata.normalize("NFD", s.lower().replace("&", "and")) if c.isalnum())
def search(q): return get(f"https://v3-cinemeta.strem.io/catalog/movie/top/search={urllib.parse.quote(q)}.json").get("metas", [])
def year(m):
    r = re.match(r"\d{4}", str(m.get("releaseInfo") or "")); return int(r[0]) if r else 0
def find(a):
    sk, en, y = a
    found = []
    for q in (en, sk):
        ms = search(q)
        exact = [m for m in ms if norm(m["name"]) == norm(en) and abs(year(m) - y) <= 1]
        if exact: return ("OK", sorted(exact, key=lambda m: abs(year(m) - y))[0])
        found += [m for m in ms if abs(year(m) - y) <= 1]
    return ("??", found[:3])
films = []
for f in sys.argv[1:]:
    for l in open(f, encoding="utf-8"):
        l = l.strip()
        if l and l[0] not in "#@": s, e, y = l.split("|"); films.append((s, e, int(y)))
films = list(dict.fromkeys(films))
ids = {}
with ThreadPoolExecutor(12) as p:
    for a, (st, m) in zip(films, p.map(find, films)):
        if st == "OK": ids["|".join(map(str, a[1:]))] = [m["id"], m["name"], year(m)]
        else: print("??", a, "→", [(x["id"], x["name"], x.get("releaseInfo")) for x in m])
json.dump(ids, open("ids.json", "w"), ensure_ascii=False, indent=0)
print(len(films), "filmov,", len(ids), "najdenych")
