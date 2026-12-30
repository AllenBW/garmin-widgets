// Installed by designs/gen_classic.py from designs/classic/faces/drawingboard/Dial.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Drawing Board's dial: rings that part it into bands, a line across the middle one
// at the hours between, three numerals, and the seconds in a small dial at
// six (Well).
module Dial {

    const AT = 0.314;                          // the numerals' middles
    var _font as FontType? = null;

    function load() as Void {
        _font = WatchUi.loadResource(Rez.Fonts.Numerals) as FontType;
    }

    // The whole dial in lines, on its own colour
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        Track.minutes(dc, c, w, paper.ink, 0.449, 0.470, 0.0028, 0.440, 0.475, 0.0084);
        dc.setPenWidth(1);
        dc.drawCircle(c, c, 0.449 * w);
        dc.drawCircle(c, c, 0.470 * w);
        sectors(dc, c, c, w, paper.ink, 0.0022);
        numerals(dc, c, c, w, Looks.figures(paper));
        Well.plain(dc, c, w, paper);
    }

    // The two rings, and the lines between them
    function sectors(dc as Dc, x as Float, y as Float, w as Float, color as Number, half as Float) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (dc has :setStroke) {
            dc.setStroke(Light.full(color));
        }
        dc.setPenWidth(2);
        dc.drawCircle(x, y, 0.394 * w);
        dc.drawCircle(x, y, 0.234 * w);
        dc.setPenWidth(1);
        Light.ink(dc, color);
        var o = [0.234, half, 0.394, half] as Array<Float>;
        for (var i = 1; i < 12; i++) {
            if (i % 3 != 0) {
                dc.fillPolygon(Geo.turned(o, Geo.along(i * 30.0), x, y, w, 0.0));
            }
        }
    }

    function numerals(dc as Dc, x as Float, y as Float, w as Float, color as Number) as Void {
        var font = Lib.Pool.font(_font);
        if (font == null) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y - AT * w, font, "12", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(x + AT * w, y, font, "3", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(x - AT * w, y, font, "9", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Printed on the dial: nothing stands up out of a shadow
    function raised(dc as Dc, c as Float, w as Float, deg as Float, minute as [Float, Float], paper as Paper) as Void {
    }

    // Standby: the rings, their lines and the three numerals
    function standby(dc as Dc, x as Float, y as Float, w as Float, paper as Paper) as Void {
        sectors(dc, x, y, w, Light.mix(0x000000, paper.line, 0.42), 0.0018);
        numerals(dc, x, y, w, Light.mix(0x000000, paper.line, 0.70));
    }
}
