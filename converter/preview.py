"""Dibuja en PNG las teselas generadas (para revisar la conversión en el PC).

Uso:  python preview.py ../app/resources/tiles salida_dir [nivel ...]
Requiere Pillow (pip install pillow).
"""
import glob
import json
import os
import sys

from PIL import Image, ImageDraw

COL = {-1: (85, 85, 0), -2: (85, 170, 85), 20: (255, 85, 0), 30: (255, 170, 0),
       50: (85, 170, 255), 100: (0, 85, 170), 200: (0, 85, 85)}
PT = {0: (255, 255, 255), 1: (255, 0, 255), 2: (255, 255, 0), 3: (200, 200, 200), 4: (0, 255, 0)}


def main():
    d, out = sys.argv[1], sys.argv[2]
    levels = [int(z) for z in sys.argv[3:]] or [0, 1]
    packs = {}
    for f in glob.glob(os.path.join(d, "p*.json")):
        with open(f, encoding="utf-8") as fh:
            packs.update(json.load(fh))
    gen = open(os.path.join(d, "..", "..", "source", "generated", "MapData.mc"), encoding="utf-8").read()
    nxs = [int(v) for v in gen.split("LEVEL_NX = [")[1].split("]")[0].split(",")]
    nys = [int(v) for v in gen.split("LEVEL_NY = [")[1].split("]")[0].split(",")]
    os.makedirs(out, exist_ok=True)
    for z in levels:
        nx, ny = nxs[z], nys[z]
        px = max(8, min(200, 1200 // ny))
        with open(os.path.join(d, f"idx{z}.json"), encoding="utf-8") as fh:
            idx = json.load(fh)
        im = Image.new("RGB", (nx * px, ny * px), (0, 0, 85))
        dr = ImageDraw.Draw(im)
        for ty in range(ny):
            for tx in range(nx):
                c = idx[ty * nx + tx]
                if c == -1:
                    dr.rectangle([tx * px, ty * px, (tx + 1) * px, (ty + 1) * px], fill=COL[-1])
                if c <= 0:
                    continue
                t = packs[str(z * 100000 + ty * nx + tx)]

                def xy(v):
                    return tx * px + (v // 4096) * px / 4095, ty * px + (v % 4096) * px / 4095
                for a in t["a"]:
                    dr.polygon([xy(v) for v in a[1:]], fill=COL.get(a[0], (255, 0, 255)))
                for ln in t["l"]:
                    dr.line([xy(v) for v in ln[2:]], fill=(170, 170, 170))
                p = t["p"]
                for i in range(0, len(p), 3):
                    dr.point(xy(p[i + 2]), fill=PT.get(p[i], (255, 0, 0)))
        path = os.path.join(out, f"nivel{z}.png")
        im.save(path)
        print(path, im.size)


if __name__ == "__main__":
    main()
