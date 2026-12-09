import Toybox.ActivityRecording;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Grabación de la salida como actividad FIT de vela.  Al guardarla, el reloj
// la sincroniza con Garmin Connect como cualquier otra actividad (distancia,
// velocidad, tiempo, mapa y pulso los calcula Garmin a partir del GPS).
class Recorder {
    hidden var _session as ActivityRecording.Session or Null = null;

    function initialize() {}

    function isRecording() as Boolean {
        return _session != null && (_session as ActivityRecording.Session).isRecording();
    }

    function hasSession() as Boolean {
        return _session != null;
    }

    // Devuelve un texto de error o null si ha empezado a grabar
    function start(demo as Boolean) as String or Null {
        if (demo) { return Tx.s(Rez.Strings.NoGpsDemo); }
        if (!(Toybox has :ActivityRecording)) { return Tx.s(Rez.Strings.NotAvailable); }
        if (_session == null) {
            _session = ActivityRecording.createSession({
                :name => Tx.s(Rez.Strings.ActivityName),
                :sport => ActivityRecording.SPORT_SAILING,
                :subSport => ActivityRecording.SUB_SPORT_GENERIC
            });
        }
        (_session as ActivityRecording.Session).start();
        System.println("REC inicio");
        return null;
    }

    // Detiene la grabación sin cerrar la sesión (para "Seguir")
    function pause() as Void {
        if (isRecording()) { (_session as ActivityRecording.Session).stop(); }
    }

    function resume() as Void {
        if (_session != null && !isRecording()) { (_session as ActivityRecording.Session).start(); }
    }

    function save() as Void {
        if (_session == null) { return; }
        var s = _session as ActivityRecording.Session;
        if (s.isRecording()) { s.stop(); }
        var ok = s.save();
        System.println("REC guardada=" + ok);
        _session = null;
    }

    function discard() as Void {
        if (_session == null) { return; }
        var s = _session as ActivityRecording.Session;
        if (s.isRecording()) { s.stop(); }
        s.discard();
        System.println("REC descartada");
        _session = null;
    }
}

// Menú al parar: Guardar / Descartar / Seguir
module RecMenu {
    function show() as Void {
        var r = getApp().recorder;
        r.pause();
        var menu = new WatchUi.Menu2({:title => Tx.s(Rez.Strings.Activity)});
        menu.addItem(new WatchUi.MenuItem(Tx.s(Rez.Strings.Save), Tx.s(Rez.Strings.ToConnect), :save, null));
        menu.addItem(new WatchUi.MenuItem(Tx.s(Rez.Strings.Resume), null, :resume, null));
        menu.addItem(new WatchUi.MenuItem(Tx.s(Rez.Strings.Discard), null, :discard, null));
        WatchUi.pushView(menu, new RecMenuDelegate(), WatchUi.SLIDE_UP);
    }

    class RecMenuDelegate extends WatchUi.Menu2InputDelegate {
        function initialize() {
            Menu2InputDelegate.initialize();
        }

        function onSelect(item as WatchUi.MenuItem) as Void {
            var r = getApp().recorder;
            var id = item.getId();
            if (id == :save) {
                r.save();
                getApp().flash(Tx.s(Rez.Strings.Saved));
            } else if (id == :discard) {
                r.discard();
                getApp().flash(Tx.s(Rez.Strings.Discarded));
            } else {
                r.resume();
            }
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }

        // ATRÁS en el menú = seguir grabando
        function onBack() as Void {
            getApp().recorder.resume();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }
}
