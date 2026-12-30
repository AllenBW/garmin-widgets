// Installed by designs/gen_classic.py from designs/classic/faces/enamel/Dial.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Enamel's dial: painted roman numerals standing on the circle, a railway
// track round them, and the seconds in a small dial at six (Well). Each
// numeral is one glyph, already turned to its place: the letters A to K for
// one to eleven, L for twelve (gen_classic.py, roman).
module Dial {

    const AT = 0.3815;                         // the numerals' ring
    const LETTERS = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L"] as Array<String>;
    var _bold as FontType? = null;
    var _thin as FontType? = null;

    function load() as Void {
        _bold = WatchUi.loadResource(Rez.Fonts.Roman) as FontType;
    }

    // The whole dial in lines, on its own colour
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        Track.minutes(dc, c, w, paper.ink, 0.453, 0.473, 0.0030, 0.453, 0.473, 0.0098);
        dc.setPenWidth(1);
        dc.drawCircle(c, c, 0.453 * w);
        dc.drawCircle(c, c, 0.473 * w);
        numerals(dc, c, c, w, _bold, Looks.figures(paper));
        Well.plain(dc, c, w, paper);
    }

    function numerals(dc as Dc, x as Float, y as Float, w as Float, from as FontType?, color as Number) as Void {
        var font = Lib.Pool.font(from);
        if (font == null) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var i = 1; i <= 12; i++) {
            if (i != 6) {
                var u = Geo.along(i * 30.0);
                dc.drawText(x + AT * w * u[0], y + AT * w * u[1], font, LETTERS[i - 1], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            }
        }
    }

    // Paint fired into the glass: nothing stands up out of a shadow
    function raised(dc as Dc, c as Float, w as Float, deg as Float, minute as [Float, Float], paper as Paper) as Void {
    }

    // Standby: the numerals, thin
    function standby(dc as Dc, x as Float, y as Float, w as Float, paper as Paper) as Void {
        if (_thin == null) {
            _thin = WatchUi.loadResource(Rez.Fonts.RomanThin) as FontType;
        }
        numerals(dc, x, y, w, _thin, Light.mix(0x000000, paper.line, 0.66));
    }
}
