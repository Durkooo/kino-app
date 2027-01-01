# Zo zoznamov a overených ID vyrobí ThemeList.swift a vybery.js.
import json, sys
ids = json.load(open("ids.json")); meta = json.load(open("meta.json"))
out, n = [], 0
for f in ("zoznam.txt", "serie.txt"):
    for l in open(f, encoding="utf-8"):
        l = l.rstrip("\n")
        if not l or l[0] == "#": continue
        if l[0] == "@":
            p = (l[1:].split("|") + [""])[:4]; out.append("@" + "|".join(p))
        else:
            s, e, y = l.split("|"); i, _, cy = ids[f"{e}|{y}"]
            assert i.startswith("tt") and "\\" not in s
            out.append(f"{i}|{s}|{cy or y}"); n += 1
text = "\n".join(out)
open(sys.argv[1], "w", encoding="utf-8").write('/// Tematické výbery: „@id|skupina|názov|poznámka“ a pod tým filmy v poradí, v akom majú byť.\n/// IMDb ID sú overené v Cinemete podľa názvu a roka.\nenum ThemeList {\n    static let text = """\n' + "\n".join("    " + x for x in text.split("\n")) + '\n    """\n}\n')
if len(sys.argv) > 2: open(sys.argv[2], "w", encoding="utf-8").write("// Tematické výbery, rovnaké ako v appke (Kino/ThemeList.swift). IMDb ID sú overené v Cinemete podľa názvu a roka.\nexport const LIST = `" + text + "`;\n")
print(len([x for x in out if x[0] == "@"]), "vyberov,", n, "filmov,", len(text), "znakov")
