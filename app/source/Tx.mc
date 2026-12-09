import Toybox.Lang;
import Toybox.WatchUi;

// Textos de la interfaz.  Están en resources/strings (inglés, por defecto) y
// resources-spa/strings (español); el reloj elige según su idioma.  Se cargan
// una vez y se guardan, porque muchos se dibujan en cada fotograma.
module Tx {
    var _cache as Dictionary = {};

    function s(id as ResourceId) as String {
        var v = _cache[id];
        if (v == null) {
            v = WatchUi.loadResource(id) as String;
            _cache[id] = v;
        }
        return v as String;
    }
}
