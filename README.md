# NavGarmin – a nautical chart on your Forerunner 945

A free Connect IQ watch app for the **Garmin Forerunner 945 / 945 LTE**. It shows a
vector nautical chart of the **Oslofjord (Oslo → Drøbak)** with your GPS position,
speed, course, the charted depth under you, your track and trip counters. It also has
a shallow-water alarm and a 5-minute race-start countdown, and it records your sail
to Garmin Connect.

> ⚠️ **Not a navigation aid.** The chart is built from open data and simplified to fit
> on a watch. Always carry official charts and use proper navigation equipment.
>
> Not affiliated with or endorsed by Garmin. Forerunner is a trademark of Garmin Ltd.

## Install

1. Download **`NavGarmin.prg`** from the
   [latest release](https://github.com/ChinchillingSP/navgarmin/releases/latest).
2. Connect the watch to a computer with its USB cable.
   - **Windows:** it appears as the device **Forerunner 945** (not as a drive letter).
   - **Mac:** install [Android File Transfer](https://www.android.com/filetransfer/)
     or [OpenMTP](https://openmtp.ganeshrvel.com/) to see the watch's files.
3. Copy `NavGarmin.prg` into **`GARMIN\Apps`** on the watch. A newer version replaces
   the old one.
4. Eject and disconnect the watch. **NavGarmin** now appears in the watch's app list.

Windows shows files on the watch as 0 bytes, so you cannot check the copy that way.
If the app shows an error icon when you open it, copy it again.

The app follows the watch language: **Norwegian (Bokmål)** if the watch is set to
Norwegian, Spanish if it is set to Spanish, and English otherwise. Appen er på norsk
når klokka er satt til norsk.

## Using it

**Pages** (switch with UP and DOWN):

1. **Chart:** boat, track, scale bar, charted depth at your position, and speed.
2. **Speed:** large speed, course, heart rate and time of day.
3. **Trip:** distance, elapsed time, average speed and maximum speed.
4. **Clock:** time with seconds and a 5-minute race-start countdown.

**Buttons:**

| Button | Where | Action |
|---|---|---|
| UP | any page | Previous page. In zoom mode: **zoom in (+)** |
| DOWN | any page | Next page. In zoom mode: **zoom out (−)** |
| START | Chart | Enter or leave zoom mode (1 to 64 m per pixel, 7 levels) |
| START | Speed, Trip | Start recording. While recording: Save / Resume / Discard |
| START | Clock | Start the countdown. While running: sync to the nearest minute |
| BACK | any page | Leave zoom mode. On Clock with the countdown running: reset to 5:00. While recording: Save / Resume / Discard. Otherwise: exit |
| Hold UP | any page | Menu |

**Shallow alarm** (on by default; turn it off in the menu):

- It watches the edge of the charted areas under 3 m, including land and drying areas.
- Within 20 m of that edge, the watch vibrates and a red ring shows "SHOAL N m".
- If you keep heading towards it (within 60°, faster than 0.3 m/s), it vibrates
  again every 5 s. Over the shoal it shows "ON SHOAL".
- Where the chart has no depth data, there is no alarm.

**Race-start countdown:** long vibrations at 4:00, 3:00, 2:00 and 1:00, a short one
each second over the last 10 s, and a double long one at 0:00. After the start it
counts up ("+0:12"). It keeps running on any page.

**Recording to Garmin Connect:** press START on the Speed or Trip page (or use
*Record activity* in the menu). "● REC" appears at the top. When you finish, press
START or BACK and choose **Save**. After the watch syncs, the sail appears in Garmin
Connect as a **Sailing** activity, with map, distance, time, speeds and heart rate.

**Menu:** record activity, shallow alarm, zoom, auto zoom, chart layers (depth
contours, soundings, lights and buoys, dangers), boat draft (shallower water than
your draft gets its own colour), course up / north up, units (knots or km/h,
nautical miles or km), reset trip, demo mode.

The **depth** shown is the charted depth band at your position (`<2`, `2–3` … `>20`
m, "land" or "dries"). It is not an echo sounder reading.

**Demo mode** (in the menu) moves a simulated boat from Oslo to Drøbak, so you can try
the chart and the alarm without leaving the dock. Recording is disabled in demo mode.

## Build from source (Windows)

Tools, once:

```powershell
winget install -e --id GISInternals.GDAL
```
```powershell
winget install -e --id EclipseAdoptium.Temurin.21.JDK
```

- Python 3.10 or newer.
- The **Connect IQ SDK Manager** from
  [developer.garmin.com/connect-iq/sdk](https://developer.garmin.com/connect-iq/sdk/).
  Sign in, install the latest SDK and the **Forerunner 945** device.

Create your own developer key. The `openssl` that comes with Git for Windows works.
Keep this key private: it signs your builds.

```powershell
mkdir keys; openssl genrsa -out keys\developer_key.pem 4096; openssl pkcs8 -topk8 -inform PEM -outform DER -in keys\developer_key.pem -out keys\developer_key.der -nocrypt
```

Build from the repository root:

| Command | Result |
|---|---|
| `.\build.ps1` | `app\bin\NavGarmin.prg`: the version for the watch, with real GPS |
| `.\build.ps1 -Demo` | Starts with the simulated boat |
| add `-Run` | Opens it in the Connect IQ simulator |

The simulator remembers settings between runs. If you left *Demo mode* on, turn it
off in the menu.

## Use a different chart

The chart is not hard-coded: it is generated by the scripts in `converter/` and
compiled into the app. To replace the Oslofjord with another area:

### 1. Set up Python

Create the environment in a **short path**. With long paths, shapely cannot load its
DLLs.

```powershell
python -m venv C:\venv\navgarmin
```
```powershell
C:\venv\navgarmin\Scripts\pip install shapely pillow
```

### 2. Choose the area

Write it as a bounding box in WGS84 degrees: `lon_min lat_min lon_max lat_max`. You
can read the coordinates from any web map.

Keep it about the size of the Oslofjord one (`10.45 59.60 10.85 59.95`, roughly
22 × 39 km). That area gives 239 tile packs of up to 24 KB, 5.3 MB of tiles and a
4.1 MB app. Connect IQ allows only about 250 packs, so for a larger area the converter
makes each pack bigger (it prints "demasiados paquetes … subo el tamaño"). Bigger
packs need more of the watch's 1.25 MB of app memory. Watch the memory counter at the bottom of
the simulator window while you zoom around (Oslofjord: about 310 of 1275 kB). If it
gets close to the limit or the app crashes, make the box smaller.

### 3. Get the chart data

**In Norway**, download the same open data used for Oslo (about 165 MB for the
Oslofjord). From `converter\`:

```powershell
C:\venv\navgarmin\Scripts\python fetch_open_data.py --bbox 10.45 59.60 10.85 59.95 --out ..\data\raw
```

**Outside Norway**, use official electronic chart cells in **S-57** format (`.000`
files). Some hydrographic offices publish them for free; others sell them. You are
responsible for using data whose licence allows it. The converter reads these S-57
layers: DEPARE/DRGARE, LNDARE, DEPCNT, COALNE, SLCONS, SOUNDG, UWTROC/OBSTRN/WRECKS,
LIGHTS, BOY\* and BCN\*.

### 4. Generate the tiles

From `converter\`, with Norwegian open data:

```powershell
C:\venv\navgarmin\Scripts\python build_tiles.py --bbox 10.45 59.60 10.85 59.95 --gml-dir ..\data\raw --app ..\app
```

Or with S-57 cells (several files allowed; they can be combined with `--gml-dir`):

```powershell
C:\venv\navgarmin\Scripts\python build_tiles.py --bbox <lon_min> <lat_min> <lon_max> <lat_max> --s57 C:\charts\CELL1.000 C:\charts\CELL2.000 --app ..\app
```

This replaces `app/resources/tiles/` and `app/source/generated/MapData.mc`. Do not
edit those by hand.

Check the result as PNG images before building:

```powershell
C:\venv\navgarmin\Scripts\python preview.py ..\app\resources\tiles ..\data\preview 1 2
```

### 5. Adjust the app

- **Demo route:** edit `ROUTE` in `app/source/Demo.mc` with a few `[lat, lon]` points
  on water in your area. Otherwise the demo boat sails outside the chart.
- **Credits:** update the data sources and licences in this README and in `LICENSE`.
- **Keep both charts on the watch (optional):** each app is identified by the `id` in
  `app/manifest.xml`. With the same id, the new app replaces NavGarmin. To install
  both, give the new one its own id and name:

  ```powershell
  [guid]::NewGuid().ToString("N")
  ```

  Put that value as `id` in `app/manifest.xml` and change `AppName` in
  `app/resources/strings/strings.xml`, `app/resources-spa/strings/strings.xml` and
  `app/resources-nob/strings/strings.xml`.

### 6. Build and install

Run `.\build.ps1` and copy `app\bin\NavGarmin.prg` to the watch as in **Install**.
Try `.\build.ps1 -Demo -Run` first to see the new chart in the simulator.

## How the chart fits on a watch

- Three detail levels, used according to the zoom: 32, 8 and 2 m per pixel.
- At the most detailed level, lines are simplified with a 1.5 m tolerance.
- Depths are drawn as bands: under 2, 2–3, 3–5, 5–10, 10–20 and over 20 m.
- The chart is drawn in steps every 50 ms into a 300 × 300 px buffer, so the watch
  stays responsive. The app uses about 230–310 KB of the 1.25 MB available.

## Credits and licence

- Depths, contours, soundings, shoals, rocks and coastline: **Kartverket**,
  *Sjøkart – Dybdedata*, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- Lights, beacons and buoys: **Kystverket**, *Navigasjonsinstallasjoner*,
  [NLOD 2.0](https://data.norge.no/nlod/en/2.0).
- Source code: MIT, see [LICENSE](LICENSE).
