import Toybox.Lang;
import Toybox.Math;

// Barco simulado que navega de Oslo a Drøbak.  Sirve para probar la app en
// el simulador sin GPS.  Se activa desde el menú ("Modo demo") o compilando
// con demo.jungle, que lo deja activo por defecto.
module Demo {
    (:demo) const DEFAULT_ON = true;
    (:nodemo) const DEFAULT_ON = false;

    // [lat, lon] aproximados por el canal del fiordo
    const ROUTE = [
        [59.9055d, 10.7300d],   // Pipervika / Aker Brygge
        [59.8990d, 10.7180d],   // Dyna
        [59.8890d, 10.6930d],
        [59.8720d, 10.6740d],   // Nesoddtangen
        [59.8450d, 10.6300d],
        [59.8100d, 10.5900d],
        [59.7700d, 10.5800d],   // Steilene
        [59.7250d, 10.5900d],
        [59.6900d, 10.6050d],
        [59.6640d, 10.6200d]    // Drøbak
    ];
    const SPEED = 2.7f;  // m/s, unos 5,2 nudos

    class Boat {
        hidden var _seg as Number = 0;
        hidden var _t as Float = 0.0f;   // metros recorridos en el tramo actual

        function initialize() {}

        // Avanza `dtSec` segundos y entrega la posición al modelo
        function step(model as Model, dtSec as Float) as Void {
            var adv = SPEED * dtSec;
            var p0 = ROUTE[_seg] as Array<Double>;
            var p1 = ROUTE[_seg + 1] as Array<Double>;
            var len = segLen(p0, p1);
            _t += adv;
            while (_t > len) {
                _t -= len;
                _seg++;
                if (_seg >= ROUTE.size() - 1) { _seg = 0; _t = 0.0f; }
                p0 = ROUTE[_seg] as Array<Double>;
                p1 = ROUTE[_seg + 1] as Array<Double>;
                len = segLen(p0, p1);
            }
            var f = (_t / len).toDouble();
            var lat = p0[0] + (p1[0] - p0[0]) * f;
            var lon = p0[1] + (p1[1] - p0[1]) * f;
            var dx = ((p1[1] - p0[1]) * MapData.KX).toFloat();
            var dy = ((p1[0] - p0[0]) * MapData.KY).toFloat();
            var hd = Math.atan2(dx, dy).toFloat();
            // pequeña variación de velocidad para que las cifras cambien
            var sp = SPEED + 0.3f * Math.sin(_t / 40.0f).toFloat();
            model.setPosition(lat, lon, sp, hd, true);
        }

        hidden function segLen(p0 as Array<Double>, p1 as Array<Double>) as Float {
            var dx = ((p1[1] - p0[1]) * MapData.KX).toFloat();
            var dy = ((p1[0] - p0[0]) * MapData.KY).toFloat();
            return Math.sqrt(dx * dx + dy * dy).toFloat();
        }
    }
}
