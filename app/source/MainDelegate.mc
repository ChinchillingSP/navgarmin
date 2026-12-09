import Toybox.Lang;
import Toybox.WatchUi;

// Botones del Forerunner 945:
//   ARRIBA (izquierda, centro)  cambiar de pantalla; en modo zoom: ACERCAR (+)
//   ABAJO  (izquierda, abajo)   cambiar de pantalla; en modo zoom: ALEJAR (-)
//   START                       carta: entrar/salir del modo zoom
//                               velocidad y viaje: grabar actividad / parar
//                               reloj: iniciar cuenta atrás / sincronizar
//   mantener ARRIBA             menú
//   ATRÁS                       salir del zoom, reiniciar la cuenta atrás,
//                               parar la grabación o salir de la app
class MainDelegate extends WatchUi.BehaviorDelegate {
    hidden var _view as MainView;

    function initialize(view as MainView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    // ABAJO
    function onNextPage() as Boolean {
        if (_view.zoomMode) {
            if (getApp().model.zoomOut()) { getApp().startRender(); }
        } else {
            _view.page = (_view.page + 1) % _view.PAGES;
        }
        WatchUi.requestUpdate();
        return true;
    }

    // ARRIBA
    function onPreviousPage() as Boolean {
        if (_view.zoomMode) {
            if (getApp().model.zoomIn()) { getApp().startRender(); }
        } else {
            _view.page = (_view.page + _view.PAGES - 1) % _view.PAGES;
        }
        WatchUi.requestUpdate();
        return true;
    }

    function onSelect() as Boolean {
        var app = getApp();
        if (_view.page == 0) {
            _view.zoomMode = !_view.zoomMode;
        } else if (_view.page == 3) {
            app.countdownStart();
        } else {
            app.toggleRecording();
        }
        WatchUi.requestUpdate();
        return true;
    }

    function onBack() as Boolean {
        var app = getApp();
        if (_view.zoomMode) {
            _view.zoomMode = false;
            WatchUi.requestUpdate();
            return true;
        }
        if (_view.page == 3 && app.countdown.running) {
            app.countdownReset();
            return true;
        }
        if (app.recorder.hasSession()) {
            RecMenu.show();      // guardar / descartar / seguir antes de salir
            return true;
        }
        return false;   // sale de la app
    }

    function onMenu() as Boolean {
        Menus.showMain(_view);
        return true;
    }
}
