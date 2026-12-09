import Toybox.Lang;
import Toybox.WatchUi;

// Menús de configuración (Menu2, Connect IQ 3.0+)
module Menus {
    function onOff(b as Boolean) as String {
        return b ? "Sí" : "No";
    }

    function showMain(view as MainView) as Void {
        var m = getApp().model;
        var menu = new WatchUi.Menu2({:title => Tx.s(Rez.Strings.Menu)});
        var rec = getApp().recorder.hasSession();
        menu.addItem(new WatchUi.MenuItem(rec ? Tx.s(Rez.Strings.RecStop) : Tx.s(Rez.Strings.RecStart),
                                          rec ? Tx.s(Rez.Strings.RecStopSub) : Tx.s(Rez.Strings.RecStartSub), :record, null));
        menu.addItem(new WatchUi.ToggleMenuItem(Tx.s(Rez.Strings.Alarm), Tx.s(Rez.Strings.AlarmSub), :alarm,
                                                m.shallowAlarm, null));
        menu.addItem(new WatchUi.MenuItem(Tx.s(Rez.Strings.Zoom), ZOOMS[m.zoomIdx].toNumber().toString() + " m/px", :zoom, null));
        menu.addItem(new WatchUi.ToggleMenuItem(Tx.s(Rez.Strings.AutoZoom), null, :autoZoom, m.autoZoom, null));
        menu.addItem(new WatchUi.MenuItem(Tx.s(Rez.Strings.Layers), null, :layers, null));
        menu.addItem(new WatchUi.MenuItem(Tx.s(Rez.Strings.Draft), Fmt.dec1(m.draft) + " m", :draft, null));
        menu.addItem(new WatchUi.ToggleMenuItem(Tx.s(Rez.Strings.CourseUp), null, :courseUp, m.courseUp, null));
        menu.addItem(new WatchUi.MenuItem(Tx.s(Rez.Strings.Units), null, :units, null));
        menu.addItem(new WatchUi.MenuItem(Tx.s(Rez.Strings.ResetTrip), null, :reset, null));
        menu.addItem(new WatchUi.ToggleMenuItem(Tx.s(Rez.Strings.Demo), Tx.s(Rez.Strings.DemoSub), :demo, m.demo, null));
        WatchUi.pushView(menu, new MainMenuDelegate(view), WatchUi.SLIDE_UP);
    }

    class MainMenuDelegate extends WatchUi.Menu2InputDelegate {
        hidden var _view as MainView;

        function initialize(view as MainView) {
            Menu2InputDelegate.initialize();
            _view = view;
        }

        function onSelect(item as WatchUi.MenuItem) as Void {
            var app = getApp();
            var m = app.model;
            var id = item.getId();
            if (id == :record) {
                WatchUi.popView(WatchUi.SLIDE_DOWN);
                app.toggleRecording();
            } else if (id == :alarm) {
                m.shallowAlarm = (item as WatchUi.ToggleMenuItem).isEnabled();
                m.save();
            } else if (id == :zoom) {
                WatchUi.popView(WatchUi.SLIDE_DOWN);
                _view.page = 0;
                _view.zoomMode = true;
            } else if (id == :autoZoom) {
                m.autoZoom = (item as WatchUi.ToggleMenuItem).isEnabled();
                m.save();
            } else if (id == :courseUp) {
                m.courseUp = (item as WatchUi.ToggleMenuItem).isEnabled();
                app.forceRedraw();
            } else if (id == :demo) {
                m.demo = (item as WatchUi.ToggleMenuItem).isEnabled();
                m.save();
                m.resetCounters();
                app.applyDemo();
                app.forceRedraw();
            } else if (id == :layers) {
                showLayers();
            } else if (id == :units) {
                showUnits();
            } else if (id == :draft) {
                var v = new DraftView();
                WatchUi.pushView(v, new DraftDelegate(v, item), WatchUi.SLIDE_LEFT);
            } else if (id == :reset) {
                WatchUi.pushView(new WatchUi.Confirmation(Tx.s(Rez.Strings.ResetQ)),
                                 new ResetDelegate(), WatchUi.SLIDE_LEFT);
            }
        }
    }

    function showLayers() as Void {
        var m = getApp().model;
        var menu = new WatchUi.Menu2({:title => Tx.s(Rez.Strings.Layers)});
        menu.addItem(new WatchUi.ToggleMenuItem(Tx.s(Rez.Strings.Contours), null, :contours, m.showContours, null));
        menu.addItem(new WatchUi.ToggleMenuItem(Tx.s(Rez.Strings.Soundings), null, :soundings, m.showSoundings, null));
        menu.addItem(new WatchUi.ToggleMenuItem(Tx.s(Rez.Strings.Aids), null, :aids, m.showAids, null));
        menu.addItem(new WatchUi.ToggleMenuItem(Tx.s(Rez.Strings.Dangers), null, :dangers, m.showDangers, null));
        WatchUi.pushView(menu, new ToggleDelegate(), WatchUi.SLIDE_LEFT);
    }

    function showUnits() as Void {
        var m = getApp().model;
        var menu = new WatchUi.Menu2({:title => Tx.s(Rez.Strings.Units)});
        menu.addItem(new WatchUi.ToggleMenuItem(Tx.s(Rez.Strings.Speed), {:enabled => "km/h", :disabled => Tx.s(Rez.Strings.KnotsLower)},
                                                :speedKmh, m.speedKmh, null));
        menu.addItem(new WatchUi.ToggleMenuItem(Tx.s(Rez.Strings.Distance), {:enabled => "km", :disabled => Tx.s(Rez.Strings.Miles)},
                                                :distKm, m.distKm, null));
        WatchUi.pushView(menu, new ToggleDelegate(), WatchUi.SLIDE_LEFT);
    }

    // Interruptores de los submenús Capas y Unidades
    class ToggleDelegate extends WatchUi.Menu2InputDelegate {
        function initialize() {
            Menu2InputDelegate.initialize();
        }

        function onSelect(item as WatchUi.MenuItem) as Void {
            var app = getApp();
            var m = app.model;
            var on = (item as WatchUi.ToggleMenuItem).isEnabled();
            var id = item.getId();
            if (id == :contours) { m.showContours = on; }
            else if (id == :soundings) { m.showSoundings = on; }
            else if (id == :aids) { m.showAids = on; }
            else if (id == :dangers) { m.showDangers = on; }
            else if (id == :speedKmh) { m.speedKmh = on; }
            else if (id == :distKm) { m.distKm = on; }
            app.forceRedraw();
        }
    }

    class ResetDelegate extends WatchUi.ConfirmationDelegate {
        function initialize() {
            ConfirmationDelegate.initialize();
        }

        function onResponse(response) as Boolean {
            if (response == WatchUi.CONFIRM_YES) {
                getApp().model.resetCounters();
            }
            return true;
        }
    }
}
