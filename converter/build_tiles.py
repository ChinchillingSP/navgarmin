"""Convierte cartas náuticas (datos abiertos noruegos en GML y/o S-57 .000)
en teselas vectoriales ligeras para la app NavGarmin de Connect IQ.

Uso:
  python build_tiles.py --bbox 10.45 59.60 10.85 59.95 \
      --gml-dir ../data/raw            (datos de fetch_open_data.py)
      [--s57 carta1.000 carta2.000]    (opcional, cartas ENC S-57)
      --app ../app                     (proyecto Connect IQ a rellenar)

Genera en el proyecto:
  resources/tiles/p*.json       paquetes de teselas (jsonData, máx. 250)
  resources/tiles/tiles.xml     declaración de recursos
  source/generated/MapData.mc   índice de teselas y parámetros del mapa

Requiere GDAL (ogr2ogr en el PATH o en C:\\Program Files\\GDAL) y shapely.
"""
import argparse

import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile

from shapely import make_valid
from shapely.geometry import (LineString, MultiLineString, Polygon, box,
                              shape)
from shapely.ops import unary_union

# ---------------------------------------------------------------------------
# Niveles de zoom.  m_px = metros por píxel en pantalla (240 px).
# tile = lado de la tesela en metros.  Las coordenadas se cuantizan a 0..4095
# dentro de cada tesela.
LEVELS = [
    # m_px, tile_m, tolerancia de simplificación (m), capas incluidas
    dict(m_px=32.0, tile=8192, tol=32.0, layers={"area", "light"}),
    dict(m_px=8.0, tile=2048, tol=8.0,
         layers={"area", "danger", "light", "mark", "buoy"}),
    dict(m_px=2.0, tile=512, tol=1.5,
         layers={"area", "contour", "danger", "light", "mark", "buoy",
                 "sounding", "structure"}),
]
# Límites superiores (m) de las bandas de profundidad que se dibujan
DEPTH_BANDS = [2, 3, 5, 10, 20]
SOUND_SPACING_PX = 28    # separación mínima entre sondas en pantalla
Q = 4096                 # unidades por lado de tesela
MAX_POLY_PTS = 60        # fillPolygon de Connect IQ admite como máximo 64
MAX_LINE_PTS = 60

# Códigos que entiende el reloj
AREA_LAND, AREA_DRY = -1, -2
LINE_COAST, LINE_CONTOUR, LINE_STRUCT = 0, 1, 2
PT_SOUND, PT_DANGER, PT_LIGHT, PT_MARK, PT_BUOY = 0, 1, 2, 3, 4
COL_OTHER, COL_RED, COL_GREEN, COL_YELLOW, COL_WHITE = 0, 1, 2, 3, 4

GDAL_DIRS = [r"C:\Program Files\GDAL"]


def gdal_env():
    env = dict(os.environ)
    for d in GDAL_DIRS:
        if os.path.isdir(d):
            env["PATH"] = d + os.pathsep + env.get("PATH", "")
            env.setdefault("GDAL_DATA", os.path.join(d, "gdal-data"))
            env.setdefault("PROJ_LIB", os.path.join(d, "projlib"))
            env.setdefault("PROJ_DATA", os.path.join(d, "projlib"))
            env.setdefault("GDAL_DRIVER_PATH", os.path.join(d, "gdalplugins"))
    return env


def ogr_to_geojson(src, dst, layer=None, extra=()):
    env = gdal_env()
    exe = shutil.which("ogr2ogr", path=env["PATH"])
    if not exe:
        sys.exit("No encuentro ogr2ogr. Instala GDAL (winget install GISInternals.GDAL).")
    cmd = [exe, "-f", "GeoJSON", "-t_srs", "EPSG:4326",
           "-lco", "RFC7946=YES", "-skipfailures", *extra, dst, src]
    if layer:
        cmd.append(layer)
    r = subprocess.run(cmd, env=env, capture_output=True, text=True,
                       encoding="utf-8", errors="replace")
    if not os.path.exists(dst):
        print(f"  aviso: {os.path.basename(src)} {layer or ''}: {r.stderr.strip()[:300]}")
        return []
    try:
        with open(dst, encoding="utf-8") as f:
            return json.load(f).get("features", [])
    except json.JSONDecodeError:
        return []  # capa vacía


# ---------------------------------------------------------------------------
# Normalización: cada fuente -> lista de (capa, geometría lon/lat, valor)

def num(v, default=None):
    try:
        return float(v)
    except (TypeError, ValueError):
        return default


def colour_word(word):
    w = (word or "").lower()
    if w.startswith("rød") or w.startswith("rod") or w == "red":
        return COL_RED
    if w.startswith("grønn") or w.startswith("gron") or w == "green":
        return COL_GREEN
    if w.startswith("gul") or w == "yellow":
        return COL_YELLOW
    if w.startswith("hvit") or w == "white":
        return COL_WHITE
    return COL_OTHER


def light_colour(karakter):
    """'Oc (3) WRG 10s' -> blanco si hay varios colores (luz de sectores)."""
    toks = re.findall(r"\b([WRGY]{1,4})\b", karakter or "")
    if not toks:
        return COL_WHITE
    t = toks[0]
    if len(t) > 1:
        return COL_WHITE
    return {"W": COL_WHITE, "R": COL_RED, "G": COL_GREEN, "Y": COL_YELLOW}[t]


def load_open_data(gml_dir, tmp):
    out = []

    def read(name):
        src = os.path.join(gml_dir, name)
        if not os.path.exists(src):
            print(f"  (falta {name}, se omite)")
            return []
        dst = os.path.join(tmp, re.sub(r"\W", "_", name) + ".geojson")
        feats = ogr_to_geojson(src, dst)
        print(f"  {name}: {len(feats)} objetos")
        return feats

    for f in read("dybde_Dybdeareal.gml"):
        out.append(("area", f["geometry"], num(f["properties"].get("minimumsdybde"), 0.0)))
    for f in read("dybde_Landareal.gml"):
        out.append(("area", f["geometry"], AREA_LAND))
    for f in read("dybde_Tørrfall.gml"):
        out.append(("area", f["geometry"], AREA_DRY))
    for f in read("dybde_Dybdekurve.gml"):
        out.append(("contour", f["geometry"], num(f["properties"].get("dybde"), 0.0)))
    for f in read("dybde_Kystkontur.gml"):
        out.append(("coast", f["geometry"], 0))
    for name in ("dybde_KaiBrygge.gml", "dybde_Molo.gml", "dybde_Pir.gml"):
        for f in read(name):
            out.append(("structure", f["geometry"], 0))
    for f in read("dybde_Dybdepunkt.gml"):
        out.append(("sounding", f["geometry"], num(f["properties"].get("dybde"))))
    for f in read("dybde_Grunne.gml"):
        out.append(("danger", f["geometry"], num(f["properties"].get("dybde"))))
    for f in read("dybde_Skjær.gml"):
        out.append(("danger", f["geometry"], None))
    for f in read("kyst_Lys.gml"):
        out.append(("light", f["geometry"], light_colour(f["properties"].get("karakter"))))
    for f in read("kyst_Fast_sjømerke.gml"):
        out.append(("mark", f["geometry"], colour_word(f["properties"].get("farge_1"))))
    for f in read("kyst_Flytende_merke.gml"):
        out.append(("buoy", f["geometry"], colour_word(f["properties"].get("farge_1"))))
    return out


S57_COLOUR = {1: COL_WHITE, 3: COL_RED, 4: COL_GREEN, 6: COL_YELLOW}


def s57_colour(v):
    if isinstance(v, list) and v:
        v = v[0]
    if isinstance(v, str):
        m = re.findall(r"\d+", v)
        v = int(m[-1]) if m else None
    return S57_COLOUR.get(v, COL_OTHER)


def load_s57(path, tmp):
    out = []
    opts = ["-oo", "SPLIT_MULTIPOINT=ON", "-oo", "ADD_SOUNDG_DEPTH=ON",
            "-oo", "LIST_AS_STRING=OFF"]

    def read(layer):
        dst = os.path.join(tmp, f"{os.path.basename(path)}_{layer}.geojson")
        return ogr_to_geojson(path, dst, layer, opts)

    for layer in ("DEPARE", "DRGARE"):
        for f in read(layer):
            out.append(("area", f["geometry"], num(f["properties"].get("DRVAL1"), 0.0)))
    for f in read("LNDARE"):
        out.append(("area", f["geometry"], AREA_LAND))
    for f in read("DEPCNT"):
        out.append(("contour", f["geometry"], num(f["properties"].get("VALDCO"), 0.0)))
    for f in read("COALNE"):
        out.append(("coast", f["geometry"], 0))
    for f in read("SLCONS"):
        out.append(("structure", f["geometry"], 0))
    for f in read("SOUNDG"):
        out.append(("sounding", f["geometry"], num(f["properties"].get("DEPTH"))))
    for layer in ("UWTROC", "OBSTRN", "WRECKS"):
        for f in read(layer):
            out.append(("danger", f["geometry"], num(f["properties"].get("VALSOU"))))
    for f in read("LIGHTS"):
        cols = f["properties"].get("COLOUR")
        c = COL_WHITE if isinstance(cols, list) and len(cols) > 1 else s57_colour(cols)
        out.append(("light", f["geometry"], c))
    for layer in ("BOYLAT", "BOYCAR", "BOYSPP", "BOYISD", "BOYSAW"):
        for f in read(layer):
            out.append(("buoy", f["geometry"], s57_colour(f["properties"].get("COLOUR"))))
    for layer in ("BCNLAT", "BCNCAR", "BCNSPP", "BCNISD"):
        for f in read(layer):
            out.append(("mark", f["geometry"], s57_colour(f["properties"].get("COLOUR"))))
    print(f"  {os.path.basename(path)}: {len(out)} objetos")
    return out


# ---------------------------------------------------------------------------
# Proyección local (equirectangular centrada en la zona).  El reloj usa la
# misma fórmula, así que ambos lados coinciden exactamente.

class Proj:
    def __init__(self, lon0, lat0):
        self.lon0, self.lat0 = lon0, lat0
        self.kx = 111320.0 * math.cos(math.radians(lat0))
        self.ky = 110574.0

    def fwd(self, lon, lat):
        return (lon - self.lon0) * self.kx, (lat - self.lat0) * self.ky


def project_geom(g, proj):
    gj = g
    def tx(coords):
        if isinstance(coords[0], (int, float)):
            x, y = proj.fwd(coords[0], coords[1])
            return [x, y]
        return [tx(c) for c in coords]
    return shape({"type": gj["type"], "coordinates": tx(gj["coordinates"])})


def as_polys(g):
    if g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g]
    if hasattr(g, "geoms"):
        return [p for sub in g.geoms for p in as_polys(sub)]
    return []


def as_lines(g):
    if g.is_empty:
        return []
    if g.geom_type == "LineString":
        return [g]
    if g.geom_type == "LinearRing":
        return [LineString(g.coords)]
    if g.geom_type == "Polygon":
        return [LineString(g.exterior.coords)] + [LineString(r.coords) for r in g.interiors]
    if hasattr(g, "geoms"):
        return [l for sub in g.geoms for l in as_lines(sub)]
    return []


def split_poly(p, ov=0.0, depth=0):
    """Parte un polígono en trozos sin agujeros y con pocos vértices.
    Los trozos se solapan `ov` metros para que no queden rendijas entre ellos."""
    if p.is_empty or p.area < 1.0:
        return []
    n = len(p.exterior.coords) - 1
    if not p.interiors and n <= MAX_POLY_PTS:
        return [p]
    if depth > 14:
        s = p.simplify(max(1.0, math.sqrt(p.area) / 20))
        return [Polygon(s.exterior)] if s.geom_type == "Polygon" else []
    x0, y0, x1, y1 = p.bounds
    if x1 - x0 >= y1 - y0:
        xm = (x0 + x1) / 2
        halves = [box(x0, y0, xm + ov, y1), box(xm - ov, y0, x1, y1)]
    else:
        ym = (y0 + y1) / 2
        halves = [box(x0, y0, x1, ym + ov), box(x0, ym - ov, x1, y1)]
    out = []
    for h in halves:
        part = p.intersection(h)
        for q in as_polys(part):
            out.extend(split_poly(q, ov, depth + 1))
    return out


def quantize(coords, tx0, ty1, tile):
    pts, last = [], None
    s = (Q - 1) / tile
    for x, y in coords:
        qx = min(Q - 1, max(0, int(round((x - tx0) * s))))
        qy = min(Q - 1, max(0, int(round((ty1 - y) * s))))
        v = qx * Q + qy
        if v != last:
            pts.append(v)
            last = v
    return pts


def thin_points(items, spacing):
    """Deja como mucho un punto por celda de `spacing` m: el más somero."""
    best = {}
    for g, v in items:
        k = (int(g.x // spacing), int(g.y // spacing))
        cur = best.get(k)
        vv = 1e9 if v is None else v
        if cur is None or vv < (1e9 if cur[1] is None else cur[1]):
            best[k] = (g, v)
    return list(best.values())


def dm(v):
    return -1 if v is None else int(round(v * 10))


# ---------------------------------------------------------------------------

def build(args):
    lon0 = (args.bbox[0] + args.bbox[2]) / 2
    lat0 = (args.bbox[1] + args.bbox[3]) / 2
    proj = Proj(lon0, lat0)
    xmin, ymin = proj.fwd(args.bbox[0], args.bbox[1])
    xmax, ymax = proj.fwd(args.bbox[2], args.bbox[3])
    region = box(xmin, ymin, xmax, ymax)

    tmp = tempfile.mkdtemp(prefix="navg_")
    try:
        raw = []
        if args.gml_dir:
            print("Leyendo datos abiertos ...")
            raw += load_open_data(args.gml_dir, tmp)
        for path in args.s57 or []:
            print(f"Leyendo S-57 {path} ...")
            raw += load_s57(path, tmp)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    if not raw:
        sys.exit("No hay datos de entrada.")

    print("Proyectando ...")
    feats = {k: [] for k in ("area", "coast", "contour", "structure",
                             "sounding", "danger", "light", "mark", "buoy")}
    for layer, gj, val in raw:
        if not gj:
            continue
        try:
            g = project_geom(gj, proj)
        except Exception:  # noqa: BLE001
            continue
        if not g.is_valid:
            g = make_valid(g)
        if not g.intersects(region):
            continue
        if layer in ("sounding", "danger", "light", "mark", "buoy"):
            g = g.representative_point() if g.geom_type != "Point" else g
            if g.geom_type == "Point" and not g.within(region):
                continue
        feats[layer].append((g, val))
    del raw

    # Áreas en "bandas acumuladas" (algoritmo del pintor, sin agujeros):
    #   fondo = agua profunda; encima "profundidad < 20 m", luego "< 10 m",
    #   ... "< 2 m", después zonas que secan y por último tierra.
    # Los agujeros de cada banda (fosas más profundas) quedan rellenos con el
    # color más somero: es el lado seguro.
    print("Construyendo bandas de profundidad ...")
    water, dry, land = [], [], []
    for g, v in feats["area"]:
        for p in as_polys(g.intersection(region)):
            if v == AREA_LAND:
                land.append(p)
            elif v == AREA_DRY:
                dry.append(p)
            else:
                water.append((p, v))
    areas = []
    for t in sorted(DEPTH_BANDS, reverse=True):
        sel = [p for p, v in water if v < t]
        if sel:
            areas.append((unary_union(sel), t))
    if dry:
        areas.append((unary_union(dry), AREA_DRY))
    if land:
        areas.append((unary_union(land), AREA_LAND))
    for g, v in areas:
        print(f"  banda {v}: {len(as_polys(g))} polígonos")

    land_u = unary_union(land) if land else None

    # ---- 1) Teselas en memoria -------------------------------------------
    # tiles[(z, x, y)] = dict con datos, o LAND (todo tierra).  Las que faltan
    # son agua profunda sin nada que dibujar.
    tiles, level_meta = {}, []
    for z, L in enumerate(LEVELS):
        tile, tol = L["tile"], L["tol"]
        nx = int(math.ceil((xmax - xmin) / tile))
        ny = int(math.ceil((ymax - ymin) / tile))
        level_meta.append((L["m_px"], tile, nx, ny))
        min_area = (L["m_px"] * 2.5) ** 2      # descarta manchas < ~2,5 px
        lv_areas = []
        for a, v in areas:
            # solo contornos exteriores; el orden de dibujo resuelve los huecos
            ext = [Polygon(p.exterior) for p in as_polys(a) if p.area >= min_area]
            if ext:
                g = unary_union(ext).simplify(tol, preserve_topology=False)
                lv_areas.append((g, v))
        lines = []
        if "coast" in L["layers"]:
            lines += [(g, LINE_COAST, 0) for g, _ in feats["coast"]]
        if "contour" in L["layers"]:
            lines += [(g, LINE_CONTOUR, v) for g, v in feats["contour"]]
        if "structure" in L["layers"]:
            lines += [(g, LINE_STRUCT, 0) for g, _ in feats["structure"]]
        points = []
        for name, code in (("sounding", PT_SOUND), ("danger", PT_DANGER),
                           ("light", PT_LIGHT), ("mark", PT_MARK), ("buoy", PT_BUOY)):
            if name in L["layers"]:
                src = feats[name]
                if name in ("sounding", "danger"):
                    src = thin_points(src, L["m_px"] * (SOUND_SPACING_PX if name == "sounding" else 6))
                points += [(g, code, v) for g, v in src]
        n_data = n_land = 0
        nbytes = 0
        for ty in range(ny):
            for tx in range(nx):
                tx0 = xmin + tx * tile
                ty1 = ymax - ty * tile
                tb = box(tx0, ty1 - tile, tx0 + tile, ty1)
                A, Ls, P = [], [], []
                for g, code, v in lines:
                    if not g.intersects(tb):
                        continue
                    for ln in as_lines(g.intersection(tb)):
                        ln = ln.simplify(tol)
                        c = list(ln.coords)
                        for i in range(0, len(c) - 1, MAX_LINE_PTS - 1):
                            pts = quantize(c[i:i + MAX_LINE_PTS], tx0, ty1, tile)
                            if len(pts) >= 2:
                                Ls.append([code, int(round(v))] + pts)
                for g, code, v in points:
                    if tb.contains(g):
                        P += [code, dm(v) if code <= PT_DANGER else int(v),
                              quantize([(g.x, g.y)], tx0, ty1, tile)[0]]
                if not Ls and not P and land_u is not None and land_u.contains(tb):
                    tiles[(z, tx, ty)] = LAND
                    n_land += 1
                    continue
                for g, v in lv_areas:
                    if not g.intersects(tb):
                        continue
                    for p in as_polys(g.intersection(tb)):
                        # el filtro de tamaño ya se aplicó antes de recortar:
                        # aquí no se tiran las astillas del borde de la tesela
                        # (dejarían ver una línea del color de debajo)
                        p = Polygon(p.exterior)
                        for piece in split_poly(p, L["m_px"]):
                            pts = quantize(piece.exterior.coords[:-1], tx0, ty1, tile)
                            if len(pts) >= 3:
                                A.append([dm(v) if v >= 0 else int(v)] + pts)
                if not (A or Ls or P):
                    continue
                data = {"a": A, "l": Ls, "p": P}
                tiles[(z, tx, ty)] = data
                nbytes += len(json.dumps(data, separators=(",", ":")))
                n_data += 1
        print(f"Nivel {z}: {n_data} teselas con datos + {n_land} de tierra, "
              f"{nx}x{ny} de {tile} m, {nbytes / 1024:.0f} KB")

    # ---- 2) Paquetes: Connect IQ admite como mucho 254 jsonData ----------
    packs = make_packs(tiles, level_meta)
    print(f"{len(packs)} paquetes (máx. {max(len(p[1]) for p in packs) / 1024:.0f} KB)")

    out_dir = os.path.join(args.app, "resources", "tiles")
    gen_dir = os.path.join(args.app, "source", "generated")
    if os.path.isdir(out_dir):
        shutil.rmtree(out_dir)
    os.makedirs(out_dir)
    os.makedirs(gen_dir, exist_ok=True)
    where = {}
    total = 0
    with open(os.path.join(out_dir, "tiles.xml"), "w", encoding="utf-8") as xml:
        xml.write("<resources>\n")
        for i, (keys, text) in enumerate(packs):
            with open(os.path.join(out_dir, f"p{i}.json"), "w", encoding="utf-8") as f:
                f.write(text)
            total += len(text)
            xml.write(f'  <jsonData id="P{i}" filename="p{i}.json"/>\n')
            for k in keys:
                where[k] = i
        # Índice por nivel (array y * nx + x):  0 = agua profunda sin datos,
        # -1 = todo tierra, n > 0 = tesela en el paquete n - 1.
        # Va como jsonData porque un array tan largo en código no compila.
        for z, (_, _, nx, ny) in enumerate(level_meta):
            row = []
            for ty in range(ny):
                for tx in range(nx):
                    t = tiles.get((z, tx, ty))
                    row.append(0 if t is None else (-1 if t is LAND else where[(z, tx, ty)] + 1))
            with open(os.path.join(out_dir, f"idx{z}.json"), "w", encoding="utf-8") as f:
                json.dump(row, f, separators=(",", ":"))
            xml.write(f'  <jsonData id="IDX{z}" filename="idx{z}.json"/>\n')
        xml.write("</resources>\n")

    with open(os.path.join(gen_dir, "MapData.mc"), "w", encoding="utf-8") as f:
        f.write("// Generado por converter/build_tiles.py. No editar a mano.\n")
        f.write("import Toybox.Lang;\n\nmodule MapData {\n")
        f.write(f"    const LON0 = {lon0:.6f}d;\n    const LAT0 = {lat0:.6f}d;\n")
        f.write(f"    const KX = {proj.kx:.3f}d;\n    const KY = {proj.ky:.3f}d;\n")
        f.write(f"    const XMIN = {xmin:.1f}f;\n    const YMAX = {ymax:.1f}f;\n")
        f.write(f"    const XMAX = {xmax:.1f}f;\n    const YMIN = {ymin:.1f}f;\n")
        f.write("    const Q = %d;\n" % Q)
        f.write("    const LEVEL_MPX = [%s];\n" % ", ".join(f"{m[0]}f" for m in level_meta))
        f.write("    const LEVEL_TILE = [%s];\n" % ", ".join(f"{m[1]}f" for m in level_meta))
        f.write("    const LEVEL_NX = [%s];\n" % ", ".join(str(m[2]) for m in level_meta))
        f.write("    const LEVEL_NY = [%s];\n\n" % ", ".join(str(m[3]) for m in level_meta))
        f.write("    // Recurso de cada paquete\n")
        f.write("    function packs() as Array {\n        return [\n")
        for i in range(len(packs)):
            f.write(f"            Rez.JsonData.P{i},\n")
        f.write("        ];\n    }\n\n")
        f.write("    // Índice de teselas del nivel z (ver idx*.json)\n")
        f.write("    function tiles(z as Number) as Array<Number> {\n")
        f.write("        var ids = [%s];\n" % ", ".join(f"Rez.JsonData.IDX{z}" for z in range(len(level_meta))))
        f.write("        return Toybox.Application.loadResource(ids[z]) as Array<Number>;\n")
        f.write("    }\n}\n")

    print(f"Total: {total / 1024 / 1024:.2f} MB de JSON en {len(packs)} paquetes")
    print(f"Escrito en {out_dir} y {gen_dir}")


LAND = "LAND"
MAX_PACKS = 250


def morton(x, y):
    k = 0
    for b in range(10):
        k |= ((x >> b) & 1) << (2 * b) | ((y >> b) & 1) << (2 * b + 1)
    return k


def make_packs(tiles, level_meta):
    """Agrupa teselas vecinas (orden Morton) en paquetes de tamaño limitado.
    Clave de cada tesela dentro del paquete: str(z * 100000 + y * nx + x)."""
    items = []
    for (z, x, y), d in tiles.items():
        if d is LAND:
            continue
        nx = level_meta[z][2]
        items.append(((z, morton(x, y)), (z, x, y),
                      f'"{z * 100000 + y * nx + x}":' + json.dumps(d, separators=(",", ":"))))
    items.sort()
    limit = 24 * 1024
    while True:
        packs, cur, cur_keys, size = [], [], [], 0
        for _, key, text in items:
            if cur and size + len(text) > limit:
                packs.append((cur_keys, "{" + ",".join(cur) + "}"))
                cur, cur_keys, size = [], [], 0
            cur.append(text)
            cur_keys.append(key)
            size += len(text) + 1
        if cur:
            packs.append((cur_keys, "{" + ",".join(cur) + "}"))
        if len(packs) <= MAX_PACKS:
            return packs
        limit = int(limit * 1.15)
        print(f"  demasiados paquetes ({len(packs)}), subo el tamaño a {limit // 1024} KB")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--bbox", nargs=4, type=float, required=True,
                    metavar=("LON_MIN", "LAT_MIN", "LON_MAX", "LAT_MAX"))
    ap.add_argument("--gml-dir")
    ap.add_argument("--s57", nargs="*")
    ap.add_argument("--app", required=True)
    build(ap.parse_args())
