# Z merania (tc/meranie/main.swift) a nahratých odpovedí vyberie filmy a názvy súborov pre porovnanie.
import json, glob, re, sys
S = "/tmp/claude-0/s/774781586305/scratchpad"; out = sys.argv[1]
seen = {}
def walk(o):
    if isinstance(o, dict):
        n = o.get("name") or o.get("filename") or o.get("file_name")
        yield o
        for v in o.values(): yield from walk(v)
    elif isinstance(o, list):
        for v in o: yield from walk(v)
keys = set()
for f in sorted(glob.glob(S + "/fslive/korpus/*.json")):
    raw = open(f, "rb").read().decode("utf-8", "replace")
    try: j = json.loads(raw)
    except Exception: continue
    for o in walk(j):
        keys |= set(o)
        n = o.get("filename") or o.get("name")
        if isinstance(n, str) and len(n) > 2: seen.setdefault(n, o)
print(sorted(keys))
json.dump(sorted(seen), open(out + "/nazvy.json", "w"), ensure_ascii=False); print(len(seen))
o = next(iter(seen.values())); print({k: (type(v).__name__) for k, v in o.items()})
