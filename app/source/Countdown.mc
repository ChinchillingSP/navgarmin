import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

// Cuenta atrás de salida (5 minutos), estilo regata.
//   start()  arranca desde 5:00
//   sync()   con la cuenta en marcha, la redondea al minuto más cercano
//   reset()  la detiene y vuelve a 5:00
// Vibra al pasar por cada minuto (4:00 ... 1:00), corto en cada uno de los
// últimos 10 s y doble largo en 0:00.  Después cuenta hacia arriba.
class Countdown {
    const TOTAL_MS = 300000;

    var running as Boolean = false;
    hidden var _endMs as Number = 0;     // System.getTimer() en el que llega a 0:00
    hidden var _prevSec as Number = 300; // segundos que quedaban en la última revisión

    function initialize() {}

    function start() as Void {
        startWith(TOTAL_MS);
    }

    // (la versión de prueba usa una cuenta más corta)
    function startWith(ms as Number) as Void {
        _endMs = System.getTimer() + ms;
        _prevSec = ms / 1000;
        running = true;
        System.println("CUENTA inicio");
    }

    // Redondea lo que queda al minuto más cercano (para cuadrar con la señal)
    function sync() as Void {
        if (!running) { return; }
        var rem = _endMs - System.getTimer();
        if (rem <= 0) { return; }
        var mins = ((rem + 30000) / 60000).toNumber();
        if (mins < 1) { return; }
        _endMs = System.getTimer() + mins * 60000;
        _prevSec = mins * 60;
        System.println("CUENTA sincronizada a " + mins + ":00");
    }

    function reset() as Void {
        running = false;
        _prevSec = TOTAL_MS / 1000;
        System.println("CUENTA reiniciada");
    }

    // Segundos que faltan (redondeo hacia arriba); negativos después de la salida
    function secondsLeft() as Number {
        if (!running) { return TOTAL_MS / 1000; }
        var rem = _endMs - System.getTimer();
        if (rem > 0) { return (rem + 999) / 1000; }
        return -((-rem) / 1000);
    }

    // Revisa si se ha pasado por algún aviso.  Devuelve true si cambió el segundo.
    function check() as Boolean {
        if (!running) { return false; }
        var cur = secondsLeft();
        if (cur >= _prevSec) { return false; }
        // como mucho se avisa del último evento si se han saltado varios segundos
        var from = _prevSec - 1;
        if (from - cur > 3) { from = cur; }
        for (var s = from; s >= cur; s--) {
            if (s == 0) {
                Vibe.buzz(Vibe.START);
            } else if (s > 0 && s <= 10) {
                Vibe.buzz(Vibe.SHORT);
            } else if (s > 0 && s % 60 == 0) {
                Vibe.buzz(Vibe.MINUTE);
            }
        }
        _prevSec = cur;
        return true;
    }

    // Texto "m:ss" (o "+m:ss" tras la salida)
    function text() as String {
        var s = secondsLeft();
        var sign = "";
        if (s < 0) {
            sign = "+";
            s = -s;
        }
        return sign + (s / 60).toString() + ":" + (s % 60).format("%02d");
    }
}
