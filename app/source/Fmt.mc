import Toybox.Lang;
import Toybox.System;
import Toybox.Math;

// Formato de cifras en español (coma decimal) y conversión de unidades.
module Fmt {
    function dec1(v as Float) as String {
        var s = v.format("%.1f");
        var i = s.find(".");
        return i == null ? s : s.substring(0, i) + "," + s.substring(i + 1, s.length());
    }

    // Sonda en decímetros -> "2,5" (hasta 10 m) o "14"
    function depthDm(dm as Number) as String {
        if (dm < 0) { return "-"; }
        if (dm < 100) { return dec1(dm / 10.0f); }
        return (dm / 10).toString();
    }

    function speed(m as Model, ms as Float) as Float {
        return m.speedKmh ? ms * 3.6f : ms * 1.943844f;
    }

    function speedUnit(m as Model) as String {
        return m.speedKmh ? "km/h" : "kn";
    }

    function distance(m as Model, meters as Float) as Float {
        return m.distKm ? meters / 1000.0f : meters / 1852.0f;
    }

    function distUnit(m as Model) as String {
        return m.distKm ? "km" : Tx.s(Rez.Strings.NmUnit);
    }

    // ms -> "1:52" (h:mm) o "12:05" (mm:ss) si dura menos de una hora
    function duration(ms as Number) as String {
        var s = ms / 1000;
        var h = s / 3600;
        var mi = (s % 3600) / 60;
        if (h > 0) { return h.toString() + ":" + mi.format("%02d"); }
        return mi.toString() + ":" + (s % 60).format("%02d");
    }

    function durationUnit(ms as Number) as String {
        return ms >= 3600000 ? "h" : "min";
    }

    function clock() as String {
        var t = System.getClockTime();
        return t.hour.format("%02d") + ":" + t.min.format("%02d");
    }

    function heading(rad as Float) as String {
        var d = Math.toDegrees(rad).toNumber();
        d = ((d % 360) + 360) % 360;
        return d.format("%03d") + "°";
    }

    // Profundidad bajo el barco a partir de la banda de la carta
    function depthBand(v as Number or Null) as String {
        if (v == null) { return "--"; }
        if (v == -1) { return Tx.s(Rez.Strings.Land); }
        if (v == -2) { return Tx.s(Rez.Strings.Dries); }
        if (v >= 999) { return ">20"; }
        return "<" + (v / 10).toString();
    }
}
