import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

// Alarma de poco calado.
//
// La "isobata de 3 m" es el borde de la unión de las áreas de menos de 3 m,
// menos de 2 m, zonas que secan y tierra de las teselas de detalle (nivel 2).
// Los polígonos están troceados (por tesela y en trozos de <= 60 puntos); la
// distancia a la unión es la mínima a cada trozo (0 si el punto está dentro de
// alguno), así que los cortes internos no dan bordes falsos.  Donde no hay
// datos de profundidad no hay alarma.
class ShallowAlarm {
    const RADIUS = 20.0f;      // m: distancia de aviso
    const REARM = 25.0f;       // m: se rearma al alejarse más que esto
    const REPEAT_MS = 5000;    // aviso repetido cada 5 s
    const TOWARD_COS = 0.5f;   // rumbo a menos de 60 grados del bajo = "hacia"
    const MIN_SPEED = 0.3f;    // m/s: parado o a la deriva lenta no cuenta

    var active as Boolean = false;     // hay bajo a menos de RADIUS
    var dist as Float = 0.0f;          // m al bajo más cercano (si active)
    var inside as Boolean = false;     // el barco está sobre < 3 m
    var toward as Boolean = false;     // rumbo hacia el bajo

    hidden var _armed as Boolean = true;
    hidden var _lastBuzz as Number = 0;
    // búsqueda: mejor distancia (m) y punto más cercano (proyección local)
    hidden var _best as Float or Null = null;
    hidden var _nx as Float = 0.0f;
    hidden var _ny as Float = 0.0f;
    // cajas envolventes de los trozos someros por tesela: clave -> [[x0,y0,x1,y1,i], ...]
    hidden var _boxKeys as Array = [];
    hidden var _boxVals as Array = [];

    function initialize() {}

    function reset() as Void {
        active = false;
        inside = false;
        toward = false;
        _armed = true;
    }

    // Se llama una vez por segundo con posición válida
    function update(m as Model, r as MapRenderer) as Void {
        var d = nearest(m.x, m.y, r);
        if (d == null || d > REARM) {
            reset();
            return;
        }
        dist = d as Float;
        if (dist > RADIUS) {
            active = false;
            inside = false;
            toward = false;
            return;
        }
        active = true;
        inside = dist <= 0.0f;
        toward = inside || headingToward(m);
        var now = System.getTimer();
        if (_armed) {
            // primera vez dentro del radio: un aviso siempre
            _armed = false;
            fire(now);
        } else if (toward && now - _lastBuzz >= REPEAT_MS - 300) {
            // (margen: el tic de 1 s no es exacto y 5 tics pueden durar 4,99 s)
            fire(now);
        }
    }

    hidden function fire(now as Number) as Void {
        _lastBuzz = now;
        System.println("ALARMA dist=" + dist.format("%.1f") + " dentro=" + inside +
                       " hacia=" + toward);
        Vibe.buzz(Vibe.ALARM);
    }

    // ¿El rumbo apunta al punto somero más cercano?
    hidden function headingToward(m as Model) as Boolean {
        if (m.speed < MIN_SPEED) { return false; }
        var dx = _nx - m.x;
        var dy = _ny - m.y;
        var len = Math.sqrt(dx * dx + dy * dy);
        if (len < 0.01) { return true; }
        // rumbo: 0 = norte, sentido horario -> vector (sin, cos)
        var c = (Math.sin(m.course) * dx + Math.cos(m.course) * dy) / len;
        return c > TOWARD_COS;
    }

    // Distancia (m) a la zona somera más cercana a menos de REARM, o null
    function nearest(x as Float, y as Float, r as MapRenderer) as Float or Null {
        _best = null;
        var z = 2;
        var t = MapData.LEVEL_TILE[z] as Float;
        var R = REARM;
        var tx0 = ((x - R - MapData.XMIN) / t).toNumber();
        var tx1 = ((x + R - MapData.XMIN) / t).toNumber();
        var ty0 = ((MapData.YMAX - (y + R)) / t).toNumber();
        var ty1 = ((MapData.YMAX - (y - R)) / t).toNumber();
        for (var ty = ty0; ty <= ty1; ty++) {
            for (var tx = tx0; tx <= tx1; tx++) {
                var code = r.codeAt(z, tx, ty);
                if (code == null || code == 0) { continue; }   // fuera o sin datos
                searchTile(x, y, z, tx, ty, code as Number, r);
                if (_best != null && _best <= 0.0f) { return 0.0f; }
            }
        }
        if (_best != null && _best > R) { return null; }
        return _best;
    }

    hidden function searchTile(x as Float, y as Float, z as Number, tx as Number,
                               ty as Number, code as Number, r as MapRenderer) as Void {
        var t = MapData.LEVEL_TILE[z] as Float;
        var ox = MapData.XMIN + tx * t;     // borde oeste de la tesela
        var oy = MapData.YMAX - ty * t;     // borde norte
        var k = (MapData.Q - 1) / t;        // unidades de tesela por metro
        var qx = (x - ox) * k;
        var qy = (oy - y) * k;
        var top = (MapData.Q - 1).toFloat();
        if (code < 0) {
            // tesela entera de tierra: punto más cercano del rectángulo
            var cx = qx < 0 ? 0.0f : (qx > top ? top : qx);
            var cy = qy < 0 ? 0.0f : (qy > top ? top : qy);
            consider(qx, qy, cx, cy, ox, oy, k);
            return;
        }
        var rq = REARM * k;
        var a = r.loadTile(z, tx, ty, code)["a"] as Array;
        var boxes = boxesFor(z * 100000 + ty * 1000 + tx, a);
        for (var b = 0; b < boxes.size(); b++) {
            var bx = boxes[b] as Array;
            if (qx < (bx[0] as Number) - rq || qx > (bx[2] as Number) + rq ||
                qy < (bx[1] as Number) - rq || qy > (bx[3] as Number) + rq) { continue; }
            var item = a[bx[4] as Number] as Array;
            if (MapRenderer.inside(item, qx, qy)) {
                _best = 0.0f;
                _nx = x;
                _ny = y;
                return;
            }
            // lado más cercano del trozo
            var n = item.size() - 1;
            var v0 = item[n] as Number;
            var x0 = (v0 / 4096).toFloat();
            var y0 = (v0 % 4096).toFloat();
            for (var i = 1; i <= n; i++) {
                var v = item[i] as Number;
                var x1 = (v / 4096).toFloat();
                var y1 = (v % 4096).toFloat();
                var ex = x1 - x0;
                var ey = y1 - y0;
                var l2 = ex * ex + ey * ey;
                var u = l2 > 0 ? ((qx - x0) * ex + (qy - y0) * ey) / l2 : 0.0f;
                if (u < 0) { u = 0.0f; } else if (u > 1) { u = 1.0f; }
                consider(qx, qy, x0 + u * ex, y0 + u * ey, ox, oy, k);
                x0 = x1;
                y0 = y1;
            }
        }
    }

    // Guarda (cx, cy) si está más cerca que lo mejor encontrado
    hidden function consider(qx as Float, qy as Float, cx as Float, cy as Float,
                             ox as Float, oy as Float, k as Float) as Void {
        var d = Math.sqrt((qx - cx) * (qx - cx) + (qy - cy) * (qy - cy)).toFloat() / k;
        if (_best == null || d < _best) {
            _best = d;
            _nx = ox + cx / k;
            _ny = oy - cy / k;
        }
    }

    // Cajas envolventes de los trozos someros (< 3 m, < 2 m, seca, tierra)
    hidden function boxesFor(key as Number, a as Array) as Array {
        for (var i = 0; i < _boxKeys.size(); i++) {
            if (_boxKeys[i] == key) { return _boxVals[i] as Array; }
        }
        var out = [];
        for (var i = 0; i < a.size(); i++) {
            var item = a[i] as Array;
            var v = item[0] as Number;
            if (v != -2 && v != -1 && v != 20 && v != 30) { continue; }
            var x0 = 4096;
            var y0 = 4096;
            var x1 = -1;
            var y1 = -1;
            for (var j = 1; j < item.size(); j++) {
                var p = item[j] as Number;
                var px = p / 4096;
                var py = p % 4096;
                if (px < x0) { x0 = px; }
                if (px > x1) { x1 = px; }
                if (py < y0) { y0 = py; }
                if (py > y1) { y1 = py; }
            }
            out.add([x0, y0, x1, y1, i]);
        }
        if (_boxKeys.size() >= 4) {
            _boxKeys = _boxKeys.slice(1, null);
            _boxVals = _boxVals.slice(1, null);
        }
        _boxKeys.add(key);
        _boxVals.add(out);
        return out;
    }
}
