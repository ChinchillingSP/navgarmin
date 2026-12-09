"""Descarga datos náuticos abiertos de Noruega para una zona (BBOX) vía WFS.

Fuentes:
  - Kartverket "Sjøkart - Dybdedata"  (CC BY 4.0)
  - Kystverket "Navigasjonsinstallasjoner" (NLOD 2.0)

Uso:
  python fetch_open_data.py --bbox 10.45 59.60 10.85 59.95 --out ../data/raw
  (bbox = lon_min lat_min lon_max lat_max, WGS84)

Solo usa la librería estándar. Los ficheros GML resultantes los lee build_tiles.py.
"""
import argparse
import os
import sys
import time
import urllib.parse
import urllib.request

DYBDE_URL = "https://wfs.geonorge.no/skwms1/wfs.dybdedata"
DYBDE_NS = "xmlns(app,http://skjema.geonorge.no/SOSI/produktspesifikasjon/Dybdedata/20201001)"
DYBDE_LAYERS = [
    "Dybdeareal", "Dybdekurve", "Dybdepunkt", "Grunne", "Skjær",
    "Kystkontur", "Landareal", "KaiBrygge", "Molo", "Pir", "Tørrfall",
]

KYST_URL = ("https://maps.kystverket.cloudgis.no/enterprise/services/PROD/"
            "nfs_sistop_ekstern_prod/MapServer/WFSServer")
KYST_LAYERS = ["Lys", "Fast_sjømerke", "Flytende_merke"]


def fetch(url, params, dest, retries=3):
    full = url + "?" + urllib.parse.urlencode(params, safe=":,()")
    for attempt in range(1, retries + 1):
        try:
            req = urllib.request.Request(full, headers={"User-Agent": "navgarmin-converter/0.1"})
            with urllib.request.urlopen(req, timeout=300) as r, open(dest, "wb") as f:
                while True:
                    chunk = r.read(1 << 16)
                    if not chunk:
                        break
                    f.write(chunk)
            size = os.path.getsize(dest)
            with open(dest, "rb") as f:
                head = f.read(2000)
            if b"ExceptionReport" in head:
                raise RuntimeError("el servidor devolvió una excepción: " + head[:400].decode("utf-8", "replace"))
            return size
        except Exception as e:  # noqa: BLE001
            print(f"   intento {attempt} falló: {e}", file=sys.stderr)
            time.sleep(3 * attempt)
    raise SystemExit(f"No se pudo descargar {dest}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bbox", nargs=4, type=float, required=True,
                    metavar=("LON_MIN", "LAT_MIN", "LON_MAX", "LAT_MAX"))
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    x0, y0, x1, y1 = a.bbox
    os.makedirs(a.out, exist_ok=True)

    for layer in DYBDE_LAYERS:
        dest = os.path.join(a.out, f"dybde_{layer}.gml")
        p = {
            "service": "WFS", "version": "2.0.0", "request": "GetFeature",
            "typeNames": f"app:{layer}", "namespaces": DYBDE_NS,
            # EPSG:4258 en WFS 2.0 usa orden lat,lon
            "bbox": f"{y0},{x0},{y1},{x1},urn:ogc:def:crs:EPSG::4258",
        }
        print(f"Dybdedata {layer} ...", flush=True)
        print(f"   {fetch(DYBDE_URL, p, dest) / 1e6:.1f} MB")

    for layer in KYST_LAYERS:
        dest = os.path.join(a.out, f"kyst_{layer}.gml")
        p = {
            "service": "WFS", "version": "2.0.0", "request": "GetFeature",
            "typeNames": f"nfs_sistop_ekstern_prod:{layer}",
            "srsName": "urn:ogc:def:crs:EPSG::4326",
            "bbox": f"{y0},{x0},{y1},{x1},urn:ogc:def:crs:EPSG::4326",
        }
        print(f"Navigasjonsinstallasjon {layer} ...", flush=True)
        print(f"   {fetch(KYST_URL, p, dest) / 1e6:.1f} MB")

    print("Hecho.")


if __name__ == "__main__":
    main()
