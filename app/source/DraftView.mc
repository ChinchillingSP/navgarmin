import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Ajuste del calado del barco: ARRIBA/ABAJO ±0,1 m, START acepta, ATRÁS cancela
class DraftView extends WatchUi.View {
    var value as Float;

    function initialize() {
        View.initialize();
        value = getApp().model.draft;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var cx = dc.getWidth() / 2;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 26, Graphics.FONT_XTINY, Tx.s(Rez.Strings.DraftTitle), Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(0x55AAFF, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[cx, 56], [cx - 10, 72], [cx + 10, 72]]);
        dc.fillPolygon([[cx, 184], [cx - 10, 168], [cx + 10, 168]]);
        dc.setColor(0x005555, 0x005555);
        dc.fillRectangle(cx - 70, 88, 140, 66);
        dc.setColor(0x55AAFF, Graphics.COLOR_TRANSPARENT);
        dc.drawRectangle(cx - 70, 88, 140, 66);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 92, Graphics.FONT_NUMBER_MEDIUM, Fmt.dec1(value) + " m",
                    Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 196, Graphics.FONT_XTINY, Tx.s(Rez.Strings.StartAccept), Graphics.TEXT_JUSTIFY_CENTER);
    }
}

class DraftDelegate extends WatchUi.BehaviorDelegate {
    hidden var _view as DraftView;
    hidden var _item as WatchUi.MenuItem;

    function initialize(view as DraftView, item as WatchUi.MenuItem) {
        BehaviorDelegate.initialize();
        _view = view;
        _item = item;
    }

    function onPreviousPage() as Boolean {
        if (_view.value < 5.0f) { _view.value += 0.1f; }
        WatchUi.requestUpdate();
        return true;
    }

    function onNextPage() as Boolean {
        if (_view.value > 0.15f) { _view.value -= 0.1f; }
        WatchUi.requestUpdate();
        return true;
    }

    function onSelect() as Boolean {
        var app = getApp();
        app.model.draft = ((_view.value * 10.0f + 0.5f).toNumber()) / 10.0f;
        app.forceRedraw();
        _item.setSubLabel(Fmt.dec1(app.model.draft) + " m");
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }
}
