import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.Application.Storage;
import Toybox.System;

// Escalas de pantalla disponibles (metros por píxel)
const ZOOMS = [1.0f, 2.0f, 4.0f, 8.0f, 16.0f, 32.0f, 64.0f];

// Estado de la app: posición, estadísticas del recorrido y ajustes.
class Model {
    // --- posición (metros en la proyección local de MapData) ---
    var hasFix as Boolean = false;
    var x as Float = 0.0f;
    var y as Float = 0.0f;
    var speed as Float = 0.0f;      // m/s
    var course as Float = 0.0f;     // rad, 0 = norte, sentido horario
    var heartRate as Number or Null = null;

    // --- recorrido ---
    var dist as Float = 0.0f;       // m
    var elapsedMs as Number = 0;    // tiempo desde el último reinicio
    var movingMs as Number = 0;     // tiempo en movimiento
    var maxSpeed as Float = 0.0f;   // m/s (suavizada)
    hidden var _smooth as Float = 0.0f;
    hidden var _lastMs as Number or Null = null;
    hidden var _lastX as Float or Null = null;
    hidden var _lastY as Float or Null = null;

    // --- estela (buffer circular) ---
    const TRACK_MAX = 300;
    var trackX as Array<Float>;
    var trackY as Array<Float>;
    var trackN as Number = 0;       // puntos guardados
    var trackHead as Number = 0;    // siguiente posición a escribir

    // --- ajustes (se guardan en Storage) ---
    var draft as Float = 0.9f;
    var zoomIdx as Number = 2;
    var autoZoom as Boolean = false;
    var courseUp as Boolean = false;
    var speedKmh as Boolean = false;
    var distKm as Boolean = false;
    var showContours as Boolean = true;
    var showSoundings as Boolean = true;
    var showAids as Boolean = true;
    var showDangers as Boolean = true;
    var demo as Boolean = false;
    var shallowAlarm as Boolean = true;    // alarma de poco calado

    // Se incrementa cuando cambia algo que obliga a redibujar la carta
    var mapVersion as Number = 0;

    function initialize() {
        trackX = new Array<Float>[TRACK_MAX];
        trackY = new Array<Float>[TRACK_MAX];
        load();
    }

    // ------------------------------------------------------------------
    function load() as Void {
        var v = Storage.getValue("draft");
        if (v != null) { draft = (v as Float); }
        v = Storage.getValue("zoom");
        if (v != null) { zoomIdx = (v as Number); }
        autoZoom = getBool("autoZoom", autoZoom);
        courseUp = getBool("courseUp", courseUp);
        speedKmh = getBool("speedKmh", speedKmh);
        distKm = getBool("distKm", distKm);
        showContours = getBool("contours", showContours);
        showSoundings = getBool("soundings", showSoundings);
        showAids = getBool("aids", showAids);
        showDangers = getBool("dangers", showDangers);
        demo = getBool("demo", Demo.DEFAULT_ON);
        shallowAlarm = getBool("alarm", shallowAlarm);
        if (zoomIdx < 0 || zoomIdx >= ZOOMS.size()) { zoomIdx = 2; }
    }

    hidden function getBool(key as String, def as Boolean) as Boolean {
        var v = Storage.getValue(key);
        return (v == null) ? def : (v as Boolean);
    }

    function save() as Void {
        Storage.setValue("draft", draft);
        Storage.setValue("zoom", zoomIdx);
        Storage.setValue("autoZoom", autoZoom);
        Storage.setValue("courseUp", courseUp);
        Storage.setValue("speedKmh", speedKmh);
        Storage.setValue("distKm", distKm);
        Storage.setValue("contours", showContours);
        Storage.setValue("soundings", showSoundings);
        Storage.setValue("aids", showAids);
        Storage.setValue("dangers", showDangers);
        Storage.setValue("demo", demo);
        Storage.setValue("alarm", shallowAlarm);
    }

    function settingsChanged() as Void {
        mapVersion++;
        save();
    }

    // ------------------------------------------------------------------
    // Posición GPS real
    function onPosition(info as Position.Info) as Void {
        if (info.position == null || info.accuracy == null) { return; }
        if (info.accuracy < Position.QUALITY_POOR) { return; }
        var deg = info.position.toDegrees();
        var sp = (info.speed != null) ? (info.speed as Float) : 0.0f;
        var hd = (info.heading != null) ? (info.heading as Float) : course;
        setPosition(deg[0].toDouble(), deg[1].toDouble(), sp, hd,
                    info.accuracy >= Position.QUALITY_USABLE);
    }

    // lat/lon en grados; speed m/s; heading rad
    function setPosition(lat as Double, lon as Double, sp as Float, hd as Float,
                         goodForStats as Boolean) as Void {
        x = ((lon - MapData.LON0) * MapData.KX).toFloat();
        y = ((lat - MapData.LAT0) * MapData.KY).toFloat();
        speed = sp;
        if (sp > 0.3f) { course = hd; }   // con el barco parado el rumbo GPS no es fiable
        hasFix = true;
        if (goodForStats) { updateStats(); }
        addTrackPoint();
        if (autoZoom) { applyAutoZoom(); }
    }

    hidden function updateStats() as Void {
        var now = System.getTimer();
        if (_lastMs != null) {
            var dt = now - (_lastMs as Number);
            if (dt > 0 && dt < 10000) {
                elapsedMs += dt;
                if (speed > 0.25f && _lastX != null) {
                    var dx = x - (_lastX as Float);
                    var dy = y - (_lastY as Float);
                    var d = Math.sqrt(dx * dx + dy * dy).toFloat();
                    if (d < 100.0f) {          // descarta saltos del GPS
                        dist += d;
                        movingMs += dt;
                    }
                }
            }
        }
        _smooth = 0.7f * _smooth + 0.3f * speed;
        if (_smooth > maxSpeed) { maxSpeed = _smooth; }
        _lastMs = now;
        _lastX = x;
        _lastY = y;
    }

    hidden function addTrackPoint() as Void {
        if (trackN > 0) {
            var i = (trackHead + TRACK_MAX - 1) % TRACK_MAX;
            var dx = x - trackX[i];
            var dy = y - trackY[i];
            if (dx * dx + dy * dy < 15.0f * 15.0f) { return; }
        }
        trackX[trackHead] = x;
        trackY[trackHead] = y;
        trackHead = (trackHead + 1) % TRACK_MAX;
        if (trackN < TRACK_MAX) { trackN++; }
    }

    function resetCounters() as Void {
        dist = 0.0f;
        elapsedMs = 0;
        movingMs = 0;
        maxSpeed = 0.0f;
        _smooth = 0.0f;
        _lastMs = null;
        _lastX = null;
        _lastY = null;
        trackN = 0;
        trackHead = 0;
    }

    function avgSpeed() as Float {
        return movingMs > 0 ? dist / (movingMs / 1000.0f) : 0.0f;
    }

    // ------------------------------------------------------------------
    function mpx() as Float {
        return ZOOMS[zoomIdx] as Float;
    }

    hidden function applyAutoZoom() as Void {
        var kn = speed * 1.943844f;
        var z;
        if (kn < 1.0f) { z = 1; }
        else if (kn < 3.0f) { z = 2; }
        else if (kn < 7.0f) { z = 3; }
        else if (kn < 15.0f) { z = 4; }
        else { z = 5; }
        if (z != zoomIdx) { zoomIdx = z; }
    }

    // Acercar: menos metros por píxel.  No se escribe en Storage aquí (es
    // lento en el reloj): los ajustes se guardan al salir de la app.
    function zoomIn() as Boolean {
        if (zoomIdx <= 0) { return false; }
        zoomIdx--;
        autoZoom = false;
        return true;
    }

    // Alejar: más metros por píxel
    function zoomOut() as Boolean {
        if (zoomIdx >= ZOOMS.size() - 1) { return false; }
        zoomIdx++;
        autoZoom = false;
        return true;
    }
}
