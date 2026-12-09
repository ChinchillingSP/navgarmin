import Toybox.Lang;
import Toybox.Graphics;
import Toybox.Math;
import Toybox.Application;
import Toybox.WatchUi;

// Colores (todos están en la paleta del bitmap)
const C_DEEP = 0x000055;      // > 20 m (fondo)
const C_D20 = 0x005555;       // 10-20 m
const C_D10 = 0x0055AA;       // 5-10 m
const C_D5 = 0x55AAFF;        // 3-5 m
const C_SHALLOW = 0xFFAA00;   // somero, más que el calado
const C_DRAFT = 0xFF5500;     // banda que contiene el calado del barco
const C_DANGER = 0xAA0000;    // siempre menos agua que el calado
const C_LAND = 0x555500;
const C_DRY = 0x55AA55;
const C_LINE = 0xAAAAAA;
const C_WHITE = 0xFFFFFF;
const C_MAGENTA = 0xFF00FF;
const C_YELLOW = 0xFFFF00;
const C_RED = 0xFF0000;
const C_GREEN = 0x00FF00;
const C_BLACK = 0x000000;

const PALETTE = [C_DEEP, C_D20, C_D10, C_D5, C_SHALLOW, C_DRAFT, C_DANGER, C_LAND,
                 C_DRY, C_LINE, C_WHITE, C_MAGENTA, C_YELLOW, C_RED, C_GREEN, C_BLACK];

const BANDS = [0, 20, 30, 50, 100, 200];   // decímetros, límites de las bandas

// Dibuja la carta en un bitmap fuera de pantalla, poco a poco (para no
// superar el límite de ejecución del reloj) y con doble buffer.
class MapRenderer {
    const B = 300;           // lado del bitmap: pantalla 240 + margen para desplazarse
    const BUDGET = 1800;     // vértices por tramo de trabajo

    // bitmap visible y sus parámetros
    var front as Graphics.BufferedBitmap or Null = null;
    var fx as Float = 0.0f;
    var fy as Float = 0.0f;
    var fmpx as Float = 0.0f;
    var fang as Float = 0.0f;
    var fVersion as Number = -1;
    var soundings as Array = [];     // [x, y, texto] en coordenadas del bitmap
    hidden var _jsound as Array = [];

    hidden var _back as Graphics.BufferedBitmap or Null = null;

    // trabajo en curso
    var busy as Boolean = false;
    hidden var _jx as Float = 0.0f;
    hidden var _jy as Float = 0.0f;
    hidden var _jmpx as Float = 1.0f;
    hidden var _jang as Float = 0.0f;
    hidden var _jz as Number = 0;
    hidden var _jVersion as Number = 0;
    hidden var _jtiles as Array = [];
    hidden var _ti as Number = 0;       // tesela actual
    hidden var _stage as Number = 0;    // 0 = áreas, 1 = líneas
    hidden var _idx as Number = 0;      // elemento dentro de la tesela
    hidden var _data as Dictionary or Null = null;
    hidden var _pts as Array = [];      // símbolos a dibujar al final [sx, sy, tipo, valor]
    hidden var _cos as Float = 1.0f;
    hidden var _sin as Float = 0.0f;
    // transformación de la tesela actual: s = o + q * m
    hidden var _ox as Float = 0.0f;
    hidden var _oy as Float = 0.0f;
    hidden var _ax as Float = 0.0f;
    hidden var _bx as Float = 0.0f;
    hidden var _ay as Float = 0.0f;
    hidden var _by as Float = 0.0f;

    // opciones copiadas del modelo al empezar
    hidden var _draftDm as Number = 9;
    hidden var _contours as Boolean = true;
    hidden var _soundings as Boolean = true;
    hidden var _aids as Boolean = true;
    hidden var _dangers as Boolean = true;

    // caché pequeña de teselas: clave -> datos
    hidden var _cacheKeys as Array = [];
    hidden var _cacheVals as Array = [];
    const CACHE_MAX = 6;     // menos lecturas de JSON al cambiar el zoom

    // índices de teselas por nivel (se cargan bajo demanda)
    hidden var _index as Array = [null, null, null];

    function initialize() {
        front = new Graphics.BufferedBitmap({:width => B, :height => B, :palette => PALETTE});
        _back = new Graphics.BufferedBitmap({:width => B, :height => B, :palette => PALETTE});
    }

    static function levelFor(mpx as Float) as Number {
        if (mpx >= 32.0f) { return 0; }
        if (mpx >= 8.0f) { return 1; }
        return 2;
    }

    // ¿Hace falta volver a dibujar la carta?
    function needsRender(m as Model) as Boolean {
        if (busy) { return false; }
        if (fVersion != m.mapVersion || fmpx != m.mpx()) { return true; }
        var ang = m.courseUp ? m.course : 0.0f;
        if (angDiff(ang, fang) > 0.26f) { return true; }   // ~15 grados
        var dx = (m.x - fx) / fmpx;
        var dy = (m.y - fy) / fmpx;
        return dx * dx + dy * dy > 28.0f * 28.0f;
    }

    static function angDiff(a as Float, b as Float) as Float {
        var d = (a - b).abs();
        while (d > Math.PI) { d = (2 * Math.PI - d).abs(); }
        return d.toFloat();
    }

    // Abandona el dibujo en curso (el bitmap visible no cambia)
    function cancel() as Void {
        busy = false;
        _data = null;
        _pts = [];
        _jtiles = [];
        _jsound = [];
    }

    function start(m as Model) as Void {
        _jx = m.x;
        _jy = m.y;
        _jmpx = m.mpx();
        _jang = m.courseUp ? m.course : 0.0f;
        _jz = levelFor(_jmpx);
        _jVersion = m.mapVersion;
        _draftDm = (m.draft * 10.0f + 0.5f).toNumber();
        _contours = m.showContours;
        _soundings = m.showSoundings;
        _aids = m.showAids;
        _dangers = m.showDangers;
        _cos = Math.cos(_jang).toFloat();
        _sin = Math.sin(_jang).toFloat();
        _jtiles = tilesAround(_jz, _jx, _jy, (B / 2) * _jmpx * 1.42f);
        _ti = 0;
        _stage = 0;
        _idx = 0;
        _data = null;
        _pts = [];
        var dc = (_back as Graphics.BufferedBitmap).getDc();
        dc.setColor(C_DEEP, C_DEEP);
        dc.clear();
        busy = true;
    }

    // Lista de teselas [z, x, y, recurso] que cubren un círculo de radio r
    hidden function tilesAround(z as Number, cx as Float, cy as Float, r as Float) as Array {
        var t = MapData.LEVEL_TILE[z] as Float;
        var nx = MapData.LEVEL_NX[z] as Number;
        var ny = MapData.LEVEL_NY[z] as Number;
        var x0 = clamp(((cx - r - MapData.XMIN) / t).toNumber(), 0, nx - 1);
        var x1 = clamp(((cx + r - MapData.XMIN) / t).toNumber(), 0, nx - 1);
        var y0 = clamp(((MapData.YMAX - (cy + r)) / t).toNumber(), 0, ny - 1);
        var y1 = clamp(((MapData.YMAX - (cy - r)) / t).toNumber(), 0, ny - 1);
        if (cx + r < MapData.XMIN || cx - r > MapData.XMAX ||
            cy + r < MapData.YMIN || cy - r > MapData.YMAX) {
            return [];
        }
        var idx = indexFor(z);
        var out = [];
        for (var ty = y0; ty <= y1; ty++) {
            for (var tx = x0; tx <= x1; tx++) {
                var code = idx[ty * nx + tx] as Number;
                if (code != 0) { out.add([z, tx, ty, code]); }
            }
        }
        return out;
    }

    // Código de la tesela (0 sin datos, -1 tierra, n paquete) o null si está fuera
    function codeAt(z as Number, tx as Number, ty as Number) as Number or Null {
        var nx = MapData.LEVEL_NX[z] as Number;
        var ny = MapData.LEVEL_NY[z] as Number;
        if (tx < 0 || ty < 0 || tx >= nx || ty >= ny) { return null; }
        return indexFor(z)[ty * nx + tx] as Number;
    }

    hidden function indexFor(z as Number) as Array<Number> {
        if (_index[z] == null) {
            _index[z] = MapData.tiles(z);   // unos pocos KB por nivel
        }
        return _index[z] as Array<Number>;
    }

    static function clamp(v as Number, lo as Number, hi as Number) as Number {
        return v < lo ? lo : (v > hi ? hi : v);
    }

    // Tesela entera de tierra (no se guarda en los datos)
    const LAND_TILE = {"a" => [[-1, 0, 16773120, 16777215, 4095]], "l" => [], "p" => []};

    // code: -1 tierra, n > 0 = paquete n - 1
    function loadTile(z as Number, tx as Number, ty as Number, code as Number) as Dictionary {
        if (code < 0) { return LAND_TILE; }
        var pack = null;
        for (var i = 0; i < _cacheKeys.size(); i++) {
            if (_cacheKeys[i] == code) { pack = _cacheVals[i]; }
        }
        if (pack == null) {
            if (_cacheKeys.size() >= CACHE_MAX) {
                _cacheKeys = _cacheKeys.slice(1, null);
                _cacheVals = _cacheVals.slice(1, null);
            }
            if (_packs == null) { _packs = MapData.packs(); }
            pack = Application.loadResource((_packs as Array)[code - 1]);
            _cacheKeys.add(code);
            _cacheVals.add(pack);
        }
        var nx = MapData.LEVEL_NX[z] as Number;
        return (pack as Dictionary)[(z * 100000 + ty * nx + tx).toString()] as Dictionary;
    }

    hidden var _packs as Array or Null = null;

    // Prepara la transformación tesela -> bitmap
    hidden function setupTile(z as Number, tx as Number, ty as Number) as Void {
        var t = MapData.LEVEL_TILE[z] as Float;
        var tx0 = MapData.XMIN + tx * t;
        var ty1 = MapData.YMAX - ty * t;
        var u = t / (MapData.Q - 1) / _jmpx;
        var dx0 = (tx0 - _jx) / _jmpx;
        var dy0 = -(ty1 - _jy) / _jmpx;
        var h = B / 2;
        _ox = h + dx0 * _cos + dy0 * _sin;
        _oy = h - dx0 * _sin + dy0 * _cos;
        _ax = u * _cos;
        _bx = u * _sin;
        _ay = -u * _sin;
        _by = u * _cos;
    }

    // Avanza el dibujo.  Devuelve true cuando el bitmap nuevo está listo.
    function step() as Boolean {
        if (!busy) { return true; }
        var dc = (_back as Graphics.BufferedBitmap).getDc();
        var budget = BUDGET;
        while (budget > 0) {
            if (_ti >= _jtiles.size()) {
                drawSymbols(dc);
                finish();
                return true;
            }
            var t = _jtiles[_ti] as Array;
            if (_data == null) {
                _data = loadTile(t[0], t[1], t[2], t[3]);
                setupTile(t[0], t[1], t[2]);
                collectPoints();
                budget -= 200;
                continue;
            }
            var list = (_stage == 0 ? _data["a"] : _data["l"]) as Array;
            if (_idx >= list.size()) {
                _idx = 0;
                _stage++;
                if (_stage > 1) {
                    _stage = 0;
                    _data = null;
                    _ti++;
                }
                continue;
            }
            var item = list[_idx] as Array;
            _idx++;
            if (_stage == 0) {
                budget -= drawArea(dc, item);
            } else {
                budget -= drawLine(dc, item);
            }
        }
        return false;
    }

    hidden function finish() as Void {
        var tmp = front;
        front = _back;
        _back = tmp;
        fx = _jx;
        fy = _jy;
        fmpx = _jmpx;
        fang = _jang;
        fVersion = _jVersion;
        soundings = _jsound;
        _jsound = [];
        busy = false;
        _data = null;
        _pts = [];
        _jtiles = [];
    }

    function areaColor(v as Number) as Number {
        if (v == -1) { return C_LAND; }
        if (v == -2) { return C_DRY; }
        if (v <= _draftDm) { return C_DANGER; }
        var prev = 0;
        for (var i = 1; i < BANDS.size(); i++) {
            if ((BANDS[i] as Number) == v) { prev = BANDS[i - 1] as Number; }
        }
        if (_draftDm > prev) { return C_DRAFT; }
        if (v <= 30) { return C_SHALLOW; }
        if (v <= 50) { return C_D5; }
        if (v <= 100) { return C_D10; }
        return C_D20;
    }

    hidden function drawArea(dc as Graphics.Dc, item as Array) as Number {
        var n = item.size() - 1;
        var poly = new Array<Graphics.Point2D>[n];
        for (var i = 0; i < n; i++) {
            var v = item[i + 1] as Number;
            var qx = v / 4096;
            var qy = v - qx * 4096;
            poly[i] = [_ox + qx * _ax + qy * _bx, _oy + qx * _ay + qy * _by];
        }
        var c = areaColor(item[0] as Number);
        dc.setColor(c, c);
        dc.fillPolygon(poly);
        return n + 4;
    }

    hidden function drawLine(dc as Graphics.Dc, item as Array) as Number {
        var type = item[0] as Number;
        if (type == 1 && !_contours) { return 1; }
        dc.setColor(type == 2 ? C_WHITE : C_LINE, Graphics.COLOR_TRANSPARENT);
        var n = item.size();
        var px = 0.0f;
        var py = 0.0f;
        for (var i = 2; i < n; i++) {
            var v = item[i] as Number;
            var qx = v / 4096;
            var qy = v - qx * 4096;
            var sx = _ox + qx * _ax + qy * _bx;
            var sy = _oy + qx * _ay + qy * _by;
            if (i > 2) { dc.drawLine(px, py, sx, sy); }
            px = sx;
            py = sy;
        }
        return n;
    }

    // Guarda los símbolos de la tesela para dibujarlos encima de todo
    hidden function collectPoints() as Void {
        var p = (_data as Dictionary)["p"] as Array;
        for (var i = 0; i + 2 < p.size(); i += 3) {
            var type = p[i] as Number;
            if (type == 0 && !_soundings) { continue; }
            if (type == 1 && !_dangers) { continue; }
            if (type >= 2 && !_aids) { continue; }
            var v = p[i + 2] as Number;
            var qx = v / 4096;
            var qy = v - qx * 4096;
            var sx = _ox + qx * _ax + qy * _bx;
            var sy = _oy + qx * _ay + qy * _by;
            if (sx < -5 || sy < -5 || sx > B + 5 || sy > B + 5) { continue; }
            _pts.add([sx, sy, type, p[i + 1]]);
        }
    }

    hidden function drawSymbols(dc as Graphics.Dc) as Void {
        // primero sondas, luego peligros y balizas por encima
        for (var pass = 0; pass < 2; pass++) {
            for (var i = 0; i < _pts.size(); i++) {
                var s = _pts[i] as Array;
                var type = s[2] as Number;
                if ((pass == 0) != (type == 0)) { continue; }
                var x = (s[0] as Float).toNumber();
                var y = (s[1] as Float).toNumber();
                var v = s[3] as Number;
                if (type == 0) {
                    // el texto no se puede pintar en un bitmap con paleta:
                    // las sondas se dibujan en pantalla (MainView)
                    _jsound.add([x, y, Fmt.depthDm(v)]);
                } else if (type == 1) {
                    dc.setColor(C_MAGENTA, Graphics.COLOR_TRANSPARENT);
                    dc.drawLine(x - 3, y - 3, x + 4, y + 4);
                    dc.drawLine(x - 3, y + 3, x + 4, y - 4);
                } else if (type == 2) {
                    var c = symColor(v, C_YELLOW);
                    dc.setColor(c, Graphics.COLOR_TRANSPARENT);
                    dc.fillCircle(x, y, 3);
                    dc.drawLine(x, y, x + 5, y - 8);
                    dc.drawLine(x + 1, y, x + 6, y - 8);
                } else if (type == 3) {
                    var c = symColor(v, C_WHITE);
                    dc.setColor(c, Graphics.COLOR_TRANSPARENT);
                    dc.fillPolygon([[x, y - 5], [x - 3, y + 2], [x + 3, y + 2]]);
                } else {
                    var c = symColor(v, C_WHITE);
                    dc.setColor(C_BLACK, Graphics.COLOR_TRANSPARENT);
                    dc.fillCircle(x, y, 4);
                    dc.setColor(c, Graphics.COLOR_TRANSPARENT);
                    dc.fillCircle(x, y, 3);
                }
            }
        }
    }

    static function symColor(code as Number, def as Number) as Number {
        if (code == 1) { return C_RED; }
        if (code == 2) { return C_GREEN; }
        if (code == 3) { return C_YELLOW; }
        if (code == 4) { return C_WHITE; }
        return def;
    }

    // ------------------------------------------------------------------
    // Profundidad en un punto según las bandas de la tesela más detallada.
    // Devuelve el límite superior de la banda en dm, -1 tierra, -2 seca,
    // 999 si es más profundo que la última banda, null fuera de la carta.
    function depthAt(x as Float, y as Float) as Number or Null {
        if (x < MapData.XMIN || x > MapData.XMAX || y < MapData.YMIN || y > MapData.YMAX) {
            return null;
        }
        var z = 2;
        var t = MapData.LEVEL_TILE[z] as Float;
        var nx = MapData.LEVEL_NX[z] as Number;
        var tx = ((x - MapData.XMIN) / t).toNumber();
        var ty = ((MapData.YMAX - y) / t).toNumber();
        var code = indexFor(z)[ty * nx + tx] as Number;
        if (code == 0) { return 999; }
        if (code < 0) { return -1; }
        var d = loadTile(z, tx, ty, code);
        var k = (MapData.Q - 1) / t;
        var qx = (x - (MapData.XMIN + tx * t)) * k;
        var qy = ((MapData.YMAX - ty * t) - y) * k;
        var a = d["a"] as Array;
        // la última área dibujada es la que se ve: se busca de atrás adelante
        for (var i = a.size() - 1; i >= 0; i--) {
            var item = a[i] as Array;
            if (inside(item, qx, qy)) { return item[0] as Number; }
        }
        return 999;
    }

    static function inside(item as Array, px as Float, py as Float) as Boolean {
        var n = item.size() - 1;
        var c = false;
        var j = n - 1;
        for (var i = 0; i < n; i++) {
            var vi = item[i + 1] as Number;
            var vj = item[j + 1] as Number;
            var xi = vi / 4096;
            var yi = vi - xi * 4096;
            var xj = vj / 4096;
            var yj = vj - xj * 4096;
            if (((yi > py) != (yj > py)) &&
                (px < (xj - xi) * (py - yi) / (yj - yi + 0.0f) + xi)) {
                c = !c;
            }
            j = i;
        }
        return c;
    }
}
