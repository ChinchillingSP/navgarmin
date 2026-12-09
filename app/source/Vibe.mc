import Toybox.Attention;
import Toybox.Lang;
import Toybox.System;

// Vibraciones de la app.  Cada una deja una línea "VIBE ..." en el registro
// (en el simulador, que no vibra, sirve para comprobar que se disparan).
module Vibe {
    const SHORT = 0;    // corta: últimos 10 s de la cuenta atrás
    const MINUTE = 1;   // larga: cada minuto de la cuenta atrás
    const START = 2;    // doble larga: fin de la cuenta atrás
    const ALARM = 3;    // alarma de poco calado

    function buzz(kind as Number) as Void {
        System.println("VIBE " + ["corta", "minuto", "salida", "alarma"][kind]);
        if (!(Attention has :vibrate)) { return; }
        var p;
        if (kind == SHORT) {
            p = [new Attention.VibeProfile(60, 120)];
        } else if (kind == MINUTE) {
            p = [new Attention.VibeProfile(100, 600)];
        } else if (kind == START) {
            p = [new Attention.VibeProfile(100, 700), new Attention.VibeProfile(0, 250),
                 new Attention.VibeProfile(100, 700)];
        } else {
            p = [new Attention.VibeProfile(100, 350), new Attention.VibeProfile(0, 150),
                 new Attention.VibeProfile(100, 350), new Attention.VibeProfile(0, 150),
                 new Attention.VibeProfile(100, 350)];
        }
        Attention.vibrate(p);
    }
}
