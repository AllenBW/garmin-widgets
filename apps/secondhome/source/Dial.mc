// Installed by designs/gen_classic.py from designs/classic/faces/secondhome/Dial.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Travel's dial: at each hour a polished marker that narrows toward the
// middle, two at twelve, with a bead at its head in the minute track; and
// inside them a ring of 24 hours, its night half dark, for the hand of a
// second time zone (Zone).
module Dial {

    const FOOT = 0.345;                                        // a marker: from, to, and half its width at each end
    const HEAD = 0.437;
    const NARROW = 0.0049;
    const WIDE = 0.0098;
    const OFF = 0.0118;                                        // twelve's two stand this far to a side,
    const TWIN = 0.9;                                          // and are this much as wide
    const BEAD = 0.4615;                                       // the beads' ring, and how big one is
    const ROUND = 0.0072;
    const IN = 0.250;                                          // the ring
    const OUT = 0.322;
    const AT = 0.286;                                          // its numerals' middles
    var _font as FontType? = null;

    function load() as Void {
        _font = WatchUi.loadResource(Rez.Fonts.Numerals) as FontType;
    }

    // The whole dial in lines, on its own colour
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        Track.minutes(dc, c, w, paper.ink, 0.454, 0.469, 0.0032, 0.0, 0.0, 0.0);
        for (var i = 0; i < 12; i++) {
            var deg = i * 30.0;
            var u = Geo.along(deg);
            if (i == 0) {
                marker(dc, c - OFF * w, c, w, deg, u, TWIN, paper.marks);
                marker(dc, c + OFF * w, c, w, deg, u, TWIN, paper.marks);
            } else {
                marker(dc, c, c, w, deg, u, 1.0, paper.marks);
            }
            var x = c + BEAD * w * u[0];
            var y = c + BEAD * w * u[1];
            Light.ink(dc, Light.tone(0.45, paper.marks));
            dc.fillCircle(x, y, ROUND * w);
            Light.ink(dc, Light.tone(0.80, paper.marks));
            dc.fillCircle(x - 0.0014 * w, y - 0.0016 * w, ROUND * 0.5 * w);
        }
        ring(dc, c, c, w, paper.ink, Looks.figures(paper), 1);
    }

    // One marker, pointing at `deg` (`u`) from (x, y): the two sides of its
    // roof and the slope at its head, side by side, so no edge is filled twice
    function marker(dc as Dc, x as Float, y as Float, w as Float, deg as Float, u as [Float, Float], wide as Float, metal as Array<Number>) as Void {
        var ux = u[0] * w;
        var uy = u[1] * w;
        var n = NARROW * wide;
        var h = WIDE * wide;
        var fx = x + FOOT * ux;
        var fy = y + FOOT * uy;
        var tx = x + HEAD * ux;
        var ty = y + HEAD * uy;
        var peak = [tx - h * ux, ty - h * uy] as Graphics.Point2D;
        var foot = [fx, fy] as Graphics.Point2D;
        var left = [tx + h * uy, ty - h * ux] as Graphics.Point2D;
        var right = [tx - h * uy, ty + h * ux] as Graphics.Point2D;
        Light.ink(dc, Light.tone(Light.facet(Face.ROOF, deg, false) * 1.25 + 0.05, metal));
        dc.fillPolygon([foot, [fx + n * uy, fy - n * ux], left, peak] as Array<Graphics.Point2D>);
        Light.ink(dc, Light.tone(Light.facet(Face.ROOF, deg, true) * 1.25 + 0.05, metal));
        dc.fillPolygon([foot, peak, right, [fx - n * uy, fy + n * ux]] as Array<Graphics.Point2D>);
        Light.ink(dc, Light.tone(Light.facet(Face.ROOF, deg - 90.0, true) * 1.25 + 0.05, metal));
        dc.fillPolygon([left, right, peak] as Array<Graphics.Point2D>);
    }

    // The ring, its four numerals, and a mark each two hours between them
    function ring(dc as Dc, x as Float, y as Float, w as Float, line as Number, figure as Number, pen as Number) as Void {
        dc.setColor(line, Graphics.COLOR_TRANSPARENT);
        if (dc has :setStroke) {
            dc.setStroke(Light.full(line));
        }
        dc.setPenWidth(pen);
        dc.drawCircle(x, y, IN * w);
        dc.drawCircle(x, y, OUT * w);
        dc.setPenWidth(2);
        for (var i = 1; i < 12; i++) {
            if (i % 3 != 0) {
                var u = Geo.along(i * 30.0);
                dc.drawLine(x + 0.2716 * w * u[0], y + 0.2716 * w * u[1], x + 0.3004 * w * u[0], y + 0.3004 * w * u[1]);
            }
        }
        dc.setPenWidth(1);
        var font = Lib.Pool.font(_font);
        if (font == null) {
            return;
        }
        dc.setColor(figure, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 4; i++) {
            var u = Geo.along(i * 90.0);
            dc.drawText(x + AT * w * u[0], y + AT * w * u[1], font, (i == 0) ? "24" : (i * 6).toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Nothing here stands up out of the minute hand's shadow: it falls over
    // the picture's markers as over the dial, for they are too low to tell
    function raised(dc as Dc, c as Float, w as Float, deg as Float, minute as [Float, Float], paper as Paper) as Void {
    }

    // Standby: a thin wedge at each hour, two at twelve, and the ring
    function standby(dc as Dc, x as Float, y as Float, w as Float, paper as Paper) as Void {
        Light.ink(dc, Light.mix(0x000000, paper.line, 0.62));
        for (var i = 0; i < 12; i++) {
            var u = Geo.along(i * 30.0);
            if (i == 0) {
                thin(dc, x - OFF * w, y, w, u);
                thin(dc, x + OFF * w, y, w, u);
            } else {
                thin(dc, x, y, w, u);
            }
        }
        ring(dc, x, y, w, Light.mix(0x000000, paper.line, 0.40), Light.mix(0x000000, paper.line, 0.70), 1);
    }

    function thin(dc as Dc, x as Float, y as Float, w as Float, u as [Float, Float]) as Void {
        dc.fillPolygon(Geo.turned([FOOT, 0.0012, HEAD, 0.0040] as Array<Float>, u, x, y, w, 0.0));
    }
}
