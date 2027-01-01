import json, sys, datetime
from concurrent.futures import ThreadPoolExecutor
import importlib.util
spec = importlib.util.spec_from_file_location("n", "/dev/null")
import urllib.request, urllib.error
ids = json.load(open("ids.json"))
def get(u, head=False):
    for _ in range(3):
        try:
            r = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0"}, method="HEAD" if head else "GET"), timeout=20)
            return r.status if head else json.load(r)
        except urllib.error.HTTPError as e:
            return e.code if head else {}
        except Exception as e: err = e
    return {} if not head else 0
def one(a):
    k, (i, n, y) = a
    m = (get(f"https://v3-cinemeta.strem.io/meta/movie/{i}.json") or {}).get("meta") or {}
    p = get(f"https://images.metahub.space/poster/medium/{i}/img", True)
    return k, i, m, p
out = {}
with ThreadPoolExecutor(16) as ex:
    for k, i, m, p in ex.map(one, ids.items()):
        out[k] = {"id": i, "name": m.get("name"), "released": (m.get("released") or "")[:10], "runtime": m.get("runtime"), "rating": m.get("imdbRating"), "poster": p, "dir": m.get("director"), "country": m.get("country"), "cast": (m.get("cast") or [])[:2]}
json.dump(out, open("meta.json", "w"), ensure_ascii=False, indent=0)
today = datetime.date.today().isoformat()
for k, v in out.items():
    bad = []
    if v["poster"] != 200: bad.append(f"plagat {v['poster']}")
    if not v["released"] or v["released"] > today: bad.append("nevysiel? " + v["released"])
    if not v["rating"] or float(v["rating"]) < 5: bad.append(f"hodnotenie {v['rating']}")
    if not v["runtime"] or int("".join(c for c in v["runtime"] if c.isdigit()) or 0) < 60: bad.append(f"dlzka {v['runtime']}")
    if bad: print(k, v["id"], "; ".join(bad), v["dir"], v["country"])
