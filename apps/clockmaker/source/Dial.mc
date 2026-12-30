// Installed by designs/gen_classic.py from designs/classic/faces/clockmaker/Dial.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Clockmaker's dial: the minutes in fives round the edge for the one long
// hand, the hours on a dial of their own above the centre (Face.HOUR_AT), and
// the seconds on one below it (Well).
module Dial {

    const AT = 0.398;                          // the minutes' numerals' middles
    const HOURS = 0.163;                       // the hours' dial: its radius,
    const FIGURE = 0.1190;                     // its numerals' middles,
    const DOT = 0.1360;                        // and the dots' at the hours between
    var _font as FontType? = null;
    var _thin as FontType? = null;

    function load() as Void {
        _font = WatchUi.loadResource(Rez.Fonts.Numerals) as FontType;
        _thin = WatchUi.loadResource(Rez.Fonts.NumeralsThin) as FontType;
    }

    // The whole dial in lines, on its own colour
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        Track.minutes(dc, c, w, paper.ink, 0.451, 0.473, 0.0030, 0.446, 0.473, 0.0088);
        dc.drawCircle(c, c, 0.451 * w);
        dc.drawCircle(c, c, 0.473 * w);
        minutes(dc, c, c, w, _font, Looks.figures(paper));
        hours(dc, c, c, w, _font, Looks.figures(paper), paper.ink, 0.0058);
        Well.plain(dc, c, w, paper);
    }

    // 60 at the top, then 5 to 55
    function minutes(dc as Dc, x as Float, y as Float, w as Float, which as FontType?, color as Number) as Void {
        var font = Lib.Pool.font(which);
        if (font == null) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var i = 1; i <= 12; i++) {
            var u = Geo.along(i * 30.0);
            dc.drawText(x + AT * w * u[0], y + AT * w * u[1], font, (i * 5).toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // The hours' dial: a ring, its four numerals and a dot at the hours between
    function hours(dc as Dc, x as Float, y as Float, w as Float, which as FontType?, color as Number, line as Number, dot as Float) as Void {
        y += Face.HOUR_AT * w;
        dc.setColor(line, Graphics.COLOR_TRANSPARENT);
        if (dc has :setStroke) {
            dc.setStroke(Light.full(line));
        }
        dc.setPenWidth(2);
        dc.drawCircle(x, y, HOURS * w);
        dc.setPenWidth(1);
        Light.ink(dc, color);
        for (var i = 1; i < 12; i++) {
            if (i % 3 != 0) {
                var u = Geo.along(i * 30.0);
                dc.fillCircle(x + DOT * w * u[0], y + DOT * w * u[1], dot * w);
            }
        }
        var font = Lib.Pool.font(which);
        if (font == null) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var i = 3; i <= 12; i += 3) {
            var u = Geo.along(i * 30.0);
            dc.drawText(x + FIGURE * w * u[0], y + FIGURE * w * u[1], font, i.toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Printed on the dial: nothing stands up out of a shadow
    function raised(dc as Dc, c as Float, w as Float, deg as Float, minute as [Float, Float], paper as Paper) as Void {
    }

    // Standby: the numerals, thinner, and the hours' ring
    function standby(dc as Dc, x as Float, y as Float, w as Float, paper as Paper) as Void {
        minutes(dc, x, y, w, _thin, Light.mix(0x000000, paper.line, 0.62));
        hours(dc, x, y, w, _thin, Light.mix(0x000000, paper.line, 0.80), Light.mix(0x000000, paper.line, 0.42), 0.0046);
    }
}
