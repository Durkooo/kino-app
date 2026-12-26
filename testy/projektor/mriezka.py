import sys
from PIL import Image
out, cols, files = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
im = [Image.open(f).convert("RGB") for f in files]
w = 960; im = [i.resize((w, round(i.height * w / i.width))) for i in im]
h = max(i.height for i in im); rows = (len(im) + cols - 1) // cols
g = Image.new("RGB", (cols * w + (cols - 1) * 8, rows * h + (rows - 1) * 8), "white")
for k, i in enumerate(im): g.paste(i, (k % cols * (w + 8), k // cols * (h + 8)))
g.save(out)
