// Installed by designs/gen_classic.py from designs/classic/faces/nightlight/Dial.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Nightlight's dial: painted numerals and a triangle at twelve, over a minute
// track, all of it in a paint that glows. The picture (designs/classic/bake)
// has all of it by day; here it is drawn again for a start's first frame, for
// the looks, and, thin, for standby.
module Dial {

    const AT = 0.352;                          // the numerals' ring
    var _bold as FontType? = null;
    var _thin as FontType? = null;

    function load() as Void {
        _bold = WatchUi.loadResource(Rez.Fonts.Numerals) as FontType;
    }

    // The whole dial in lines, on its own colour
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        Track.minutes(dc, c, w, paper.ink, 0.449, 0.470, 0.0040, 0.449, 0.470, 0.0);
        painted(dc, c, c, w, _bold, paper.glow, 0.00625);
    }

    // The numerals, the triangle and the hours' bars in one colour
    function painted(dc as Dc, x as Float, y as Float, w as Float, from as FontType?, color as Number, half as Float) as Void {
        Light.ink(dc, color);
        for (var i = 0; i < 12; i++) {
            dc.fillPolygon(Geo.turned([0.440, half, 0.472, half] as Array<Float>, Geo.along(i * 30.0), x, y, w, 0.0));
        }
        dc.fillPolygon([[x, y - 0.318 * w], [x - 0.036 * w, y - 0.400 * w], [x + 0.036 * w, y - 0.400 * w]] as Array<Graphics.Point2D>);
        var font = Lib.Pool.font(from);
        if (font == null) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var i = 1; i < 12; i++) {
            var u = Geo.along(i * 30.0);
            dc.drawText(x + AT * w * u[0], y + AT * w * u[1], font, i.toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // The paint lies on the dial: a shadow falls across it as it falls on
    // the dial, so nothing stands up out of one
    function raised(dc as Dc, c as Float, w as Float, deg as Float, minute as [Float, Float], paper as Paper) as Void {
    }

    // Standby: the same paint, thin, in its own light
    function standby(dc as Dc, x as Float, y as Float, w as Float, paper as Paper) as Void {
        if (_thin == null) {
            _thin = WatchUi.loadResource(Rez.Fonts.NumeralsThin) as FontType;
        }
        painted(dc, x, y, w, _thin, Light.mix(0x000000, paper.line, 0.62), 0.0040);
    }
}
