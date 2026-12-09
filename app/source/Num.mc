import Toybox.Graphics;
import Toybox.Lang;

// Las fuentes numéricas grandes del reloj solo tienen cifras y unos pocos
// signos: no tienen coma, "<" ni ">".  Num.draw dibuja la coma decimal a
// mano y los prefijos "<" / ">" con una fuente de texto.
module Num {
    function isNumeric(s as String) as Boolean {
        var chars = s.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            var c = chars[i];
            if (!((c >= '0' && c <= '9') || c == ',' || c == ':' || c == '-')) { return false; }
        }
        return chars.size() > 0;
    }

    function draw(dc as Graphics.Dc, x as Number, y as Number, font as Graphics.FontType,
                  s as String, justify as Number) as Void {
        // prefijo "<" o ">"
        var prefix = "";
        if (s.length() > 0 && (s.substring(0, 1).equals("<") || s.substring(0, 1).equals(">"))) {
            prefix = s.substring(0, 1);
            s = s.substring(1, s.length());
        }
        if (!isNumeric(s)) {
            // texto ("tierra", "--"...): fuente normal
            dc.drawText(x, y + 4, Graphics.FONT_MEDIUM, prefix + s, justify);
            return;
        }
        var comma = s.find(",");
        var a = comma == null ? s : s.substring(0, comma);
        var b = comma == null ? "" : s.substring(comma + 1, s.length());
        var fh = dc.getFontHeight(font);
        var gap = comma == null ? 0 : (fh / 5 > 4 ? fh / 5 : 4);
        var pf = Graphics.FONT_SMALL;
        var pw = prefix.length() > 0 ? dc.getTextWidthInPixels(prefix, pf) + 1 : 0;
        var wa = dc.getTextWidthInPixels(a, font);
        var wb = b.length() > 0 ? dc.getTextWidthInPixels(b, font) : 0;
        var total = pw + wa + gap + wb;
        var x0 = x;
        if (justify == Graphics.TEXT_JUSTIFY_CENTER) { x0 = x - total / 2; }
        else if (justify == Graphics.TEXT_JUSTIFY_RIGHT) { x0 = x - total; }
        if (pw > 0) {
            dc.drawText(x0, y + fh / 2 - dc.getFontHeight(pf) / 2, pf, prefix, Graphics.TEXT_JUSTIFY_LEFT);
        }
        dc.drawText(x0 + pw, y, font, a, Graphics.TEXT_JUSTIFY_LEFT);
        if (comma != null) {
            // coma: punto + cola, a la altura de la línea base
            var base = y + Graphics.getFontAscent(font);
            var d = gap / 2 + 1;
            var cxm = x0 + pw + wa + gap / 2;
            dc.fillRectangle(cxm - d / 2, base - d, d, d);
            dc.fillPolygon([[cxm + d / 2, base - 1], [cxm + d / 2, base + d / 2],
                            [cxm - d / 2, base + d + 1]]);
            dc.drawText(x0 + pw + wa + gap, y, font, b, Graphics.TEXT_JUSTIFY_LEFT);
        }
    }
}
