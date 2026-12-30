// Installed by designs/gen_classic.py from designs/classic/faces/cufflink/Dial.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Cufflink's dial: a 12 and a 6 cut from metal, a baton at every other hour
// (Batons), over a fine minute track.
module Dial {

    const HOUR = [0.342, 0.434, 0.00825] as Array<Float>;
    const AT = 0.366;                          // the two numerals' middles
    var _font as FontType? = null;

    function load() as Void {
        _font = WatchUi.loadResource(Rez.Fonts.Numerals) as FontType;
    }

    // The whole dial in lines, on its own colour
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        Track.minutes(dc, c, w, paper.ink, 0.452, 0.471, 0.0028, 0.448, 0.471, 0.0056);
        for (var i = 1; i < 12; i++) {
            if (i != 6) {
                Batons.one(dc, c, w, i * 30.0, 0.0, HOUR, paper.marks);
            }
        }
        numerals(dc, c, c, w, Light.tone(0.62, paper.marks));
    }

    function numerals(dc as Dc, x as Float, y as Float, w as Float, color as Number) as Void {
        var font = Lib.Pool.font(_font);
        if (font == null) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y - AT * w, font, "12", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(x, y + AT * w, font, "6", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // The batons the minute hand's shadow reaches; over a numeral it lies as on the dial
    function raised(dc as Dc, c as Float, w as Float, deg as Float, minute as [Float, Float], paper as Paper) as Void {
        var first = (deg / 30.0).toNumber();
        for (var k = first; k <= first + 1; k++) {
            if (k % 6 != 0 && Batons.near(deg, k)) {
                Batons.shaded(dc, c, w, k * 30.0, 0.0, HOUR, paper.marks, minute);
            }
        }
    }

    // Standby: the numerals and a thin line at the other hours
    function standby(dc as Dc, x as Float, y as Float, w as Float, paper as Paper) as Void {
        var color = Light.mix(0x000000, paper.line, 0.62);
        Light.ink(dc, color);
        for (var i = 1; i < 12; i++) {
            if (i != 6) {
                Batons.thin(dc, x, y, w, i * 30.0, 0.0, HOUR);
            }
        }
        numerals(dc, x, y, w, color);
    }
}
