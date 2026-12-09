import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// Pantallas: 0 = carta, 1 = velocidad, 2 = recorrido, 3 = reloj y cuenta atrás
class MainView extends WatchUi.View {
    const PAGES = 4;
    const ALARM_Y = 26;    // banda de la alarma de calado
    var page as Number = 0;
    var zoomMode as Boolean = false;

    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var app = getApp();
        if (page == 0) {
            drawMap(dc, app);
        } else if (page == 1) {
            drawSpeed(dc, app.model);
        } else if (page == 2) {
            drawTrip(dc, app.model);
        } else {
            drawClock(dc, app.countdown);
        }
        if (!zoomMode) { drawPageDots(dc); }
        drawOverlays(dc, app);
    }

    // Avisos encima de cualquier pantalla: alarma de calado, grabación, mensajes
    hidden function drawOverlays(dc as Graphics.Dc, app as NavApp) as Void {
        var w = dc.getWidth();
        var cx = w / 2;
        var al = app.alarm;
        if (al.active) {
            dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(6);
            dc.drawCircle(cx, dc.getHeight() / 2, cx - 3);
            dc.setPenWidth(1);
            // a esta altura la esfera redonda ya deja sitio para el texto
            dc.fillRoundedRectangle(cx - 70, ALARM_Y, 140, 22, 6);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            var txt = al.inside ? Tx.s(Rez.Strings.OnShoal) : Tx.s(Rez.Strings.ShoalAt) + al.dist.toNumber().toString() + " m";
            dc.drawText(cx, ALARM_Y + 1, Graphics.FONT_XTINY, txt, Graphics.TEXT_JUSTIFY_CENTER);
        }
        if (app.recorder.hasSession()) {
            // arriba del todo, centrado (la esfera es estrecha ahí)
            var on = app.recorder.isRecording();
            dc.setColor(on ? Graphics.COLOR_RED : Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx - 18, 12, 4);
            dc.drawText(cx - 10, 2, Graphics.FONT_XTINY, on ? "REC" : Tx.s(Rez.Strings.Paused), Graphics.TEXT_JUSTIFY_LEFT);
        }
        if (app.flashText != null) {
            var s = app.flashText as String;
            var tw = dc.getTextWidthInPixels(s, Graphics.FONT_SMALL) + 20;
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.fillRoundedRectangle(cx - tw / 2, 98, tw, 34, 8);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawRoundedRectangle(cx - tw / 2, 98, tw, 34, 8);
            dc.drawText(cx, 102, Graphics.FONT_SMALL, s, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // Hora con segundos y cuenta atrás de salida
    hidden function drawClock(dc as Graphics.Dc, cd as Countdown) as Void {
        var cx = dc.getWidth() / 2;
        var t = System.getClockTime();
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 24, Graphics.FONT_XTINY, Tx.s(Rez.Strings.ClockTime), Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        Num.draw(dc, cx, 42, Graphics.FONT_NUMBER_MEDIUM,
                 t.hour.format("%02d") + ":" + t.min.format("%02d") + ":" + t.sec.format("%02d"),
                 Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(30, 100, 210, 100);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 104, Graphics.FONT_XTINY, Tx.s(Rez.Strings.RaceStart), Graphics.TEXT_JUSTIFY_CENTER);
        var s = cd.secondsLeft();
        var col = Graphics.COLOR_LT_GRAY;
        if (cd.running) {
            col = s <= 0 ? Graphics.COLOR_GREEN : (s <= 10 ? Graphics.COLOR_RED :
                  (s <= 60 ? Graphics.COLOR_ORANGE : Graphics.COLOR_WHITE));
        }
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        var txt = cd.text();
        if (txt.substring(0, 1).equals("+")) {
            // las fuentes numéricas no tienen "+"
            var body = txt.substring(1, txt.length());
            var bw = dc.getTextWidthInPixels(body, Graphics.FONT_NUMBER_HOT);
            dc.drawText(cx - bw / 2 - 2, 140, Graphics.FONT_MEDIUM, "+", Graphics.TEXT_JUSTIFY_RIGHT);
            Num.draw(dc, cx, 118, Graphics.FONT_NUMBER_HOT, body, Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            Num.draw(dc, cx, 118, Graphics.FONT_NUMBER_HOT, txt, Graphics.TEXT_JUSTIFY_CENTER);
        }
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 196, Graphics.FONT_XTINY,
                    cd.running ? Tx.s(Rez.Strings.CdSync) : Tx.s(Rez.Strings.CdBegin),
                    Graphics.TEXT_JUSTIFY_CENTER);
    }

    // ------------------------------------------------------------------
    hidden function drawMap(dc as Graphics.Dc, app as NavApp) as Void {
        var m = app.model;
        var r = app.renderer;
        var w = dc.getWidth();
        var cx = w / 2;
        var cy = dc.getHeight() / 2;
        if (!m.hasFix) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy - 20, Graphics.FONT_SMALL, Tx.s(Rez.Strings.Acquiring),
                        Graphics.TEXT_JUSTIFY_CENTER);
            return;
        }
        var c = 1.0f;
        var s = 0.0f;
        var ox = 0.0f;
        var oy = 0.0f;
        var mpx = m.mpx();
        if (r.front != null && r.fmpx > 0.0f) {
            mpx = r.fmpx;
            c = Math.cos(r.fang).toFloat();
            s = Math.sin(r.fang).toFloat();
            // desplazamiento del barco respecto al centro del bitmap
            var dx = (m.x - r.fx) / mpx;
            var dy = -(m.y - r.fy) / mpx;
            ox = dx * c + dy * s;
            oy = -dx * s + dy * c;
            var b = r.B / 2;
            var bx = (cx - b - ox).toNumber();
            var by = (cy - b - oy).toNumber();
            dc.drawBitmap(bx, by, r.front);
            // sondas (texto) encima del bitmap, solo con zoom cercano y sin
            // que se solapen (una por celda de 26 x 14 px)
            if (mpx <= 2.0f && m.showSoundings) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                var snd = r.soundings;
                var used = {};
                for (var i = 0; i < snd.size(); i++) {
                    var sd = snd[i] as Array;
                    var sx = bx + (sd[0] as Number);
                    var sy = by + (sd[1] as Number);
                    if (sx > 10 && sx < w - 10 && sy > 12 && sy < 160) {
                        var cell = (sx / 26) * 100 + sy / 14;
                        if (used.hasKey(cell)) { continue; }
                        used.put(cell, true);
                        dc.drawText(sx, sy - 8, Graphics.FONT_XTINY, sd[2] as String,
                                    Graphics.TEXT_JUSTIFY_CENTER);
                    }
                }
            }
        }
        // estela
        if (m.trackN > 1) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            var px = 0.0f;
            var py = 0.0f;
            for (var k = 0; k < m.trackN; k++) {
                var i = (m.trackHead - m.trackN + k + m.TRACK_MAX) % m.TRACK_MAX;
                var dx = (m.trackX[i] - m.x) / mpx;
                var dy = -(m.trackY[i] - m.y) / mpx;
                var sx = cx + dx * c + dy * s;
                var sy = cy - dx * s + dy * c;
                if (k > 0) { dc.drawLine(px, py, sx, sy); }
                px = sx;
                py = sy;
            }
        }
        // barco
        var ang = m.course - (m.courseUp ? r.fang : 0.0f);
        drawBoat(dc, cx, cy, ang);
        drawScale(dc, cx, 150, mpx);
        if (r.busy && r.front == null) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, 60, Graphics.FONT_XTINY, Tx.s(Rez.Strings.DrawingChart),
                        Graphics.TEXT_JUSTIFY_CENTER);
        }
        // banda inferior: profundidad y velocidad
        dc.setColor(0x000055, 0x000055);
        dc.fillRectangle(0, 168, w, 72);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx, 172, cx, 226);
        // rojo si la banda bajo el barco puede tener menos de calado + 1 m
        var dcol = 0xFFAA00;
        if (app.depth != null) {
            var d = app.depth as Number;
            if (d < 0 || (d < 999 && d <= (m.draft * 10.0f).toNumber() + 10)) { dcol = 0xFF0000; }
        }
        dc.setColor(dcol, Graphics.COLOR_TRANSPARENT);
        Num.draw(dc, cx - 8, 170, Graphics.FONT_NUMBER_MILD, Fmt.depthBand(app.depth),
                 Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(cx - 8, 206, Graphics.FONT_XTINY, Tx.s(Rez.Strings.DepthLabel), Graphics.TEXT_JUSTIFY_RIGHT);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        Num.draw(dc, cx + 8, 170, Graphics.FONT_NUMBER_MILD, Fmt.dec1(Fmt.speed(m, m.speed)),
                 Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + 8, 206, Graphics.FONT_XTINY, Fmt.speedUnit(m), Graphics.TEXT_JUSTIFY_LEFT);

        // norte (en rumbo arriba), en el borde de la esfera y por encima de todo
        if (m.courseUp) {
            var nx = cx + 100 * Math.sin(-r.fang);
            var ny = cy - 100 * Math.cos(-r.fang);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.fillCircle(nx, ny, 10);
            dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
            dc.drawText(nx, ny, Graphics.FONT_TINY, "N",
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        if (zoomMode) {
            // el recuadro muestra el zoom PEDIDO al momento, aunque la carta
            // nueva aún se esté dibujando (barra de progreso debajo)
            var want = m.mpx();
            var zy = app.alarm.active ? ALARM_Y + 26 : 24;   // debajo de la alarma
            dc.setColor(0x005555, 0x005555);
            dc.fillRoundedRectangle(cx - 50, zy, 100, 34, 6);
            dc.setColor(0x55AAFF, Graphics.COLOR_TRANSPARENT);
            dc.drawRoundedRectangle(cx - 50, zy, 100, 34, 6);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, zy + 2, Graphics.FONT_MEDIUM, scaleLabel(want * 40), Graphics.TEXT_JUSTIFY_CENTER);
            // nivel de zoom: un punto por nivel, el actual relleno
            for (var i = 0; i < ZOOMS.size(); i++) {
                var px = cx - 36 + i * 12;
                if (i == m.zoomIdx) { dc.fillCircle(px, zy + 40, 4); } else { dc.drawCircle(px, zy + 40, 3); }
            }
            if (r.busy || want != mpx) {
                dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, zy + 46, Graphics.FONT_XTINY, Tx.s(Rez.Strings.Drawing), Graphics.TEXT_JUSTIFY_CENTER);
            }
            // "+" junto a ARRIBA (izquierda, centro) y "-" junto a ABAJO (izquierda, abajo)
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
            dc.fillCircle(16, 120, 13);
            dc.fillCircle(40, 198, 13);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.drawText(16, 120, Graphics.FONT_MEDIUM, "+",
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.drawText(40, 198, Graphics.FONT_MEDIUM, "-",
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    hidden function drawBoat(dc as Graphics.Dc, cx as Number, cy as Number, a as Float) as Void {
        var c = Math.cos(a);
        var s = Math.sin(a);
        var pts = [[0, -12], [7, 8], [0, 4], [-7, 8]];
        var poly = [];
        for (var i = 0; i < pts.size(); i++) {
            var p = pts[i] as Array<Number>;
            poly.add([cx + p[0] * c - p[1] * s, cy + p[0] * s + p[1] * c]);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(3);
        for (var i = 0; i < 4; i++) {
            var p0 = poly[i] as Array;
            var p1 = poly[(i + 1) % 4] as Array;
            dc.drawLine(p0[0], p0[1], p1[0], p1[1]);
        }
        dc.setPenWidth(1);
        dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(poly);
    }

    hidden function drawScale(dc as Graphics.Dc, cx as Number, y as Number, mpx as Float) as Void {
        var nice = [5, 10, 20, 50, 100, 200, 500, 1000, 2000, 5000];
        var len = 5;
        for (var i = 0; i < nice.size(); i++) {
            if ((nice[i] as Number) / mpx <= 60) { len = nice[i] as Number; }
        }
        var px = (len / mpx).toNumber();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(3);
        dc.drawLine(cx - px / 2 - 15, y, cx + px / 2 - 15, y);
        dc.setPenWidth(1);
        dc.drawText(cx + px / 2 - 10, y - 9, Graphics.FONT_XTINY, scaleLabel(len.toFloat()),
                    Graphics.TEXT_JUSTIFY_LEFT);
    }

    hidden function scaleLabel(m as Float) as String {
        if (m >= 1000.0f) {
            var km = m / 1000.0f;
            return (km == km.toNumber() ? km.toNumber().toString() : Fmt.dec1(km)) + " km";
        }
        return m.toNumber().toString() + " m";
    }

    // ------------------------------------------------------------------
    hidden function drawSpeed(dc as Graphics.Dc, m as Model) as Void {
        var cx = dc.getWidth() / 2;
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 24, Graphics.FONT_XTINY, m.speedKmh ? Tx.s(Rez.Strings.Kmh) : Tx.s(Rez.Strings.Knots),
                    Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        Num.draw(dc, cx, 42, Graphics.FONT_NUMBER_THAI_HOT, Fmt.dec1(Fmt.speed(m, m.speed)),
                 Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(30, 140, 210, 140);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(75, 144, Graphics.FONT_XTINY, Tx.s(Rez.Strings.Course), Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(165, 144, Graphics.FONT_XTINY, Tx.s(Rez.Strings.Heart), Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(75, 160, Graphics.FONT_MEDIUM, Fmt.heading(m.course), Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(0xFF5555, Graphics.COLOR_TRANSPARENT);
        dc.drawText(165, 160, Graphics.FONT_MEDIUM,
                    m.heartRate == null ? "--" : (m.heartRate as Number).toString(),
                    Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 198, Graphics.FONT_SMALL, Fmt.clock(), Graphics.TEXT_JUSTIFY_CENTER);
    }

    hidden function drawTrip(dc as Graphics.Dc, m as Model) as Void {
        var cx = dc.getWidth() / 2;
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx, 30, cx, 190);
        dc.drawLine(22, 110, 218, 110);
        cell(dc, 70, 30, Tx.s(Rez.Strings.TripDist), Fmt.dec1(Fmt.distance(m, m.dist)), Fmt.distUnit(m));
        cell(dc, 170, 30, Tx.s(Rez.Strings.TripTime), Fmt.duration(m.elapsedMs), Fmt.durationUnit(m.elapsedMs));
        cell(dc, 70, 114, Tx.s(Rez.Strings.TripAvg), Fmt.dec1(Fmt.speed(m, m.avgSpeed())), Fmt.speedUnit(m));
        cell(dc, 170, 114, Tx.s(Rez.Strings.TripMax), Fmt.dec1(Fmt.speed(m, m.maxSpeed)), Fmt.speedUnit(m));
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 200, Graphics.FONT_SMALL, Fmt.clock(), Graphics.TEXT_JUSTIFY_CENTER);
    }

    hidden function cell(dc as Graphics.Dc, x as Number, y as Number, label as String,
                         value as String, unit as String) as Void {
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, Graphics.FONT_XTINY, label, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        Num.draw(dc, x, y + 16, Graphics.FONT_NUMBER_MILD, value, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y + 54, Graphics.FONT_XTINY, unit, Graphics.TEXT_JUSTIFY_CENTER);
    }

    hidden function drawPageDots(dc as Graphics.Dc) as Void {
        for (var i = 0; i < PAGES; i++) {
            var a = Math.toRadians(180 + (i - 1.5) * 9);
            var x = 120 + 112 * Math.cos(a);
            var y = 120 - 112 * Math.sin(a);
            dc.setColor(i == page ? Graphics.COLOR_WHITE : Graphics.COLOR_DK_GRAY,
                        Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x, y, i == page ? 4 : 3);
        }
    }
}
