// Installed by designs/gen_classic.py from designs/classic/parts/Zone.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;

// A second time zone: a hand that goes round once a day, on a ring of 24
// hours, under both the others. It is a thin stem and an arrowhead that
// points at the ring from inside it: two outlines, for one that widens again is not convex (Geo).
// A dial's own moving part is a module Under: NoUnder where it has none.
module Under {

    const ZONE = "Zone";                       // the setting: minutes from UTC
    const HIGH = 0.0085;                       // over the dial: under the hour hand
    const STEM = [0.0, 0.0030, 0.204, 0.0030] as Array<Float>;
    const HEAD = [0.198, 0.0185, 0.254, 0.0010] as Array<Float>;

    // Nothing here changes but with the minute or a setting, and then the view
    // draws itself again anyway. Not shift(): the store takes 5 ms to ask
    function key() as Number {
        return 0;
    }

    // How many minutes the second zone is ahead of the watch's
    (:live)
    function shift() as Number {
        var zone = null;
        try {
            zone = Application.Properties.getValue(ZONE);
        } catch (e) {
            zone = null;
        }
        if (!(zone instanceof Number) || zone < -720 || zone > 840) {
            zone = 0;
        }
        return zone - System.getClockTime().timeZoneOffset / 60;
    }

    // The sample pages: six hours on
    (:sample)
    function shift() as Number {
        return 360;
    }

    // Where the hand points: midnight up, noon down
    function angle(hour as Number, minute as Number, ahead as Number) as Float {
        return ((hour * 60 + minute + ahead + 2880) % 1440) * 0.25;
    }

    function draw(dc as Dc, c as Float, w as Float, hour as Number, minute as Number, paper as Paper, pictured as Boolean) as Void {
        var u = Geo.along(angle(hour, minute, shift()));
        if (paper.depth) {
            Light.cast(dc, STEM, u, c, c, w, HIGH, null);
            Light.cast(dc, HEAD, u, c, c, w, HIGH, null);
        }
        var rim = paper.rim * w;
        if (Face.EDGE == 255 || !paper.depth || !Light.veil(dc, Face.EDGE)) {
            Light.ink(dc, paper.edge);
        }
        dc.fillPolygon(Geo.turned(HEAD, u, c, c, w, rim));
        dc.fillPolygon(Geo.turned(STEM, u, c, c, w, rim));
        var deg = angle(hour, minute, shift());
        var left = Light.facet(Face.FACET, deg, false);
        var right = Light.facet(Face.FACET, deg, true);
        Light.ink(dc, Light.tone((left + right) / 2.0, paper.hands));
        dc.fillPolygon(Geo.turned(HEAD, u, c, c, w, -Light.CORE));
        Light.ink(dc, Light.tone(((left > right) ? left : right), paper.hands));
        dc.fillPolygon(Geo.turned(STEM, u, c, c, w, 0.0));
        Light.ink(dc, Light.tone(left, paper.hands));
        dc.fillPolygon(Geo.side(HEAD, u, c, c, w, -1, HEAD[0], HEAD[2]));
        Light.ink(dc, Light.tone(right, paper.hands));
        dc.fillPolygon(Geo.side(HEAD, u, c, c, w, 1, HEAD[0], HEAD[2]));
    }

    // Standby: its arrowhead alone, on the ring
    function standby(dc as Dc, x as Float, y as Float, w as Float, hour as Number, minute as Number, paper as Paper) as Void {
        Hands.thin(dc, HEAD, Geo.along(angle(hour, minute, shift())), x, y, w, paper.line, true);
    }
}
