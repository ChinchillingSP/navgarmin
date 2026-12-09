import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

class NavApp extends Application.AppBase {
    var model as Model;
    var renderer as MapRenderer;
    var alarm as ShallowAlarm;
    var countdown as Countdown;
    var recorder as Recorder;
    var depth as Number or Null = null;      // banda bajo el barco
    var flashText as String or Null = null;  // aviso breve en pantalla
    hidden var _flashUntil as Number = 0;
    hidden var _depthX as Float = 1.0e9f;
    hidden var _depthY as Float = 1.0e9f;
    hidden var _tick as Timer.Timer;
    hidden var _work as Timer.Timer;
    hidden var _fine as Timer.Timer;         // 250 ms, solo con la cuenta atrás en marcha
    hidden var _fineOn as Boolean = false;
    hidden var _demoBoat as Demo.Boat or Null = null;
    hidden var _gpsOn as Boolean = false;
    var scripted as Boolean = false;         // la prueba mueve el barco a mano

    function initialize() {
        AppBase.initialize();
        model = new Model();
        renderer = new MapRenderer();
        alarm = new ShallowAlarm();
        countdown = new Countdown();
        recorder = new Recorder();
        _tick = new Timer.Timer();
        _work = new Timer.Timer();
        _fine = new Timer.Timer();
    }

    function onStart(state as Dictionary?) as Void {
        applyDemo();
        Sensor.setEnabledSensors([Sensor.SENSOR_HEARTRATE]);
        Sensor.enableSensorEvents(method(:onSensor));
        _tick.start(method(:onTick), 1000, true);
    }

    function onStop(state as Dictionary?) as Void {
        _tick.stop();
        _work.stop();
        _fine.stop();
        // si se sale con una grabación abierta, se guarda para no perderla
        if (recorder.hasSession()) { recorder.save(); }
        if (_gpsOn) {
            Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
        }
        Sensor.enableSensorEvents(null);
        model.save();
    }

    // Activa el GPS real o el barco de demostración según el ajuste
    function applyDemo() as Void {
        if (model.demo) {
            if (_gpsOn) {
                Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
                _gpsOn = false;
            }
            if (_demoBoat == null) { _demoBoat = new Demo.Boat(); }
            (_demoBoat as Demo.Boat).step(model, 0.0f);
        } else {
            _demoBoat = null;
            if (!_gpsOn) {
                Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
                _gpsOn = true;
            }
        }
    }

    function onPosition(info as Position.Info) as Void {
        model.onPosition(info);
    }

    function onSensor(info as Sensor.Info) as Void {
        var hr = info.heartRate;
        model.heartRate = (hr != null && hr > 0) ? hr : null;
    }

    function onTick() as Void {
        testCycle();
        if (_demoBoat != null && !scripted) { (_demoBoat as Demo.Boat).step(model, 1.0f); }
        if (model.hasFix) {
            var dx = model.x - _depthX;
            var dy = model.y - _depthY;
            if (dx * dx + dy * dy > 25.0f) {
                depth = renderer.depthAt(model.x, model.y);
                _depthX = model.x;
                _depthY = model.y;
            }
            if (model.shallowAlarm) {
                alarm.update(model, renderer);
            } else {
                alarm.reset();
            }
            if (renderer.needsRender(model)) { startRender(); }
        }
        if (flashText != null && System.getTimer() > _flashUntil) { flashText = null; }
        WatchUi.requestUpdate();
    }

    // Empieza a dibujar la carta ya, abandonando el dibujo en curso si lo hay
    // (se usa al cambiar el zoom, para no esperar al siguiente tic ni a que
    // termine un dibujo que ya no sirve).
    function startRender() as Void {
        if (!model.hasFix) { return; }
        _work.stop();
        if (renderer.busy) { renderer.cancel(); }
        renderer.start(model);
        _work.start(method(:onWork), 50, true);
    }

    // Trabajo de dibujo de la carta, en tramos cortos
    function onWork() as Void {
        if (renderer.step()) {
            _work.stop();
            WatchUi.requestUpdate();
        }
    }

    function forceRedraw() as Void {
        model.settingsChanged();
        _depthX = 1.0e9f;
    }

    // ---- cuenta atrás ----
    // START en la pantalla de la cuenta: arranca o sincroniza
    function countdownStart() as Void {
        if (countdown.running) {
            countdown.sync();
        } else {
            countdown.start();
            startFine();
        }
        WatchUi.requestUpdate();
    }

    function countdownReset() as Void {
        countdown.reset();
        _fine.stop();
        _fineOn = false;
        WatchUi.requestUpdate();
    }

    hidden function startFine() as Void {
        if (!_fineOn) {
            _fine.start(method(:onFine), 250, true);
            _fineOn = true;
        }
    }

    function onFine() as Void {
        if (countdown.check()) { WatchUi.requestUpdate(); }
    }

    // ---- grabación ----
    // START en las pantallas de velocidad y viaje
    function toggleRecording() as Void {
        if (recorder.hasSession()) {
            RecMenu.show();
            return;
        }
        var err = recorder.start(model.demo);
        flash(err == null ? Tx.s(Rez.Strings.Recording) : err as String);
    }

    function flash(text as String) as Void {
        flashText = text;
        _flashUntil = System.getTimer() + 2500;
        WatchUi.requestUpdate();
    }

    function getInitialView() {
        var v = new MainView();
        view = v;
        return [v, new MainDelegate(v)];
    }

    var view as MainView or Null = null;
    hidden var _cycleN as Number = 0;

    // Solo en test.jungle: guion de prueba (zoom, alarma, cuenta atrás y
    // grabación) que escribe trazas "PRUEBA" en el registro del simulador.
    (:cycle)
    function testCycle() as Void {
        _cycleN++;
        if (view == null) { return; }
        var v = view as MainView;
        var d = new MainDelegate(v);
        var n = _cycleN;
        var act = "";
        if (n == 1) { model.zoomIdx = 2; model.autoZoom = false; model.shallowAlarm = true; }
        if (n == 2) { d.onSelect(); act = "START (modo zoom)"; }
        if (n == 3 || n == 4) { d.onPreviousPage(); act = "UP (+)"; }
        if (n == 6 || n == 7) { d.onNextPage(); act = "DOWN (-)"; }
        if (n == 9) { d.onBack(); act = "BACK (sale del zoom)"; }
        // alarma: 34,5 m al oeste de un bajo real, rumbo 80 hacia él a 1,5 m/s;
        // luego tangente (170), alejándose (260) y otra vez hacia él a 3 m/s
        if (n == 10) {
            scripted = true;
            model.zoomIdx = 1;
            model.x = 2216.4f;
            model.y = 12630.4f;
            model.speed = 1.5f;
            model.course = Math.toRadians(80).toFloat();
            act = "barco a 35 m del bajo, rumbo hacia";
        }
        if (n == 21) { v.zoomMode = true; act = "zoom con alarma"; }
        if (n == 24) { v.zoomMode = false; }
        if (n == 72) { v.page = 1; act = "pantalla velocidad con REC"; }
        if (n == 76) { v.page = 3; }
        if (n == 26) { model.course = Math.toRadians(170).toFloat(); act = "rumbo tangente"; }
        if (n == 36) { model.course = Math.toRadians(260).toFloat(); act = "rumbo alejandose"; }
        if (n == 46) { model.course = Math.toRadians(80).toFloat(); model.speed = 3.0f; act = "rumbo hacia, 3 m/s"; }
        if (n == 60) { model.speed = 0.0f; act = "parado"; }
        if (n == 63) { model.x = 2216.4f; model.y = 12630.4f; act = "vuelve a 35 m"; }
        // cuenta atrás corta (75 s) y grabación
        if (n == 64) { v.page = 3; countdown.startWith(75000); startFine(); act = "cuenta 1:15"; }
        if (n == 70) { var e = recorder.start(false); act = "REC start err=" + e; }
        if (n == 80) { d.onSelect(); act = "START (sincroniza)"; }
        if (n == 100) { recorder.save(); act = "REC guardar"; }
        if (n == 145) { d.onBack(); act = "BACK (reinicia cuenta)"; }
        if (scripted && n > 10) {
            var sp = model.speed;
            model.x += (Math.sin(model.course) * sp).toFloat();
            model.y += (Math.cos(model.course) * sp).toFloat();
            model.hasFix = true;
        }
        var line = "PRUEBA t=" + n + " " + act + " pag=" + v.page + " zoomModo=" + v.zoomMode +
            " pedido=" + model.mpx() + " dibujado=" + renderer.fmpx + " ocupado=" + renderer.busy;
        if (scripted) {
            line += " dist=" + (alarm.active ? alarm.dist.format("%.1f") : "-") +
                " hacia=" + alarm.toward + " cuenta=" + countdown.text() + " rec=" + recorder.isRecording();
        }
        System.println(line);
    }

    (:nocycle)
    function testCycle() as Void {}
}

function getApp() as NavApp {
    return Application.getApp() as NavApp;
}
