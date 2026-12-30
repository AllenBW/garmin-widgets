// Installed by designs/gen_classic.py from designs/classic/faces/gibbous/Dial.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;

// Gibbous's dial: a polished baton at each hour, two at twelve (Batons),
// over a minute track; two windows above the centre for the day, and a small
// night sky below it for the Moon. What is in them is Under's.
module Dial {

    const HOUR = [0.345, 0.437, 0.0066] as Array<Float>;
    const TWELVE = [0.345, 0.437, 0.0064] as Array<Float>;     // its two, each
    const OFF = 0.0096;                                        // this far to a side

    function load() as Void {
        Under.load();
    }

    // The whole dial in lines, on its own colour
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        Track.minutes(dc, c, w, paper.ink, 0.452, 0.471, 0.0030, 0.448, 0.471, 0.0060);
        Batons.one(dc, c, w, 0.0, -OFF, TWELVE, paper.marks);
        Batons.one(dc, c, w, 0.0, OFF, TWELVE, paper.marks);
        for (var i = 1; i < 12; i++) {
            Batons.one(dc, c, w, i * 30.0, 0.0, HOUR, paper.marks);
        }
        var y = c + Under.SKY * w;
        Light.ink(dc, (paper.finish < 0) ? 0x000000 : Under.NIGHT);
        dc.fillCircle(c, y, Under.ROUND * w);
        dc.setColor(paper.ink, Graphics.COLOR_TRANSPARENT);
        if (dc has :setStroke) {
            dc.setStroke(Light.full(paper.ink));
        }
        dc.setPenWidth(2);
        dc.drawCircle(c, y, Under.ROUND * w);
        for (var i = 0; i < 2; i++) {
            var at = Under.WINDOWS[i];
            dc.drawRoundedRectangle(c + (at[0] - at[1]) * w, c + (Under.DAY - Under.TALL) * w, 2 * at[1] * w, 2 * Under.TALL * w, 0.008 * w);
        }
        dc.setPenWidth(1);
    }

    // The batons the minute hand's shadow reaches
    function raised(dc as Dc, c as Float, w as Float, deg as Float, minute as [Float, Float], paper as Paper) as Void {
        var first = (deg / 30.0).toNumber();
        for (var k = first; k <= first + 1; k++) {
            if (!Batons.near(deg, k)) {
                continue;
            }
            if (k % 12 == 0) {
                Batons.shaded(dc, c, w, 0.0, -OFF, TWELVE, paper.marks, minute);
                Batons.shaded(dc, c, w, 0.0, OFF, TWELVE, paper.marks, minute);
            } else {
                Batons.shaded(dc, c, w, k * 30.0, 0.0, HOUR, paper.marks, minute);
            }
        }
    }

    // Standby: a thin line at each hour, two at twelve
    function standby(dc as Dc, x as Float, y as Float, w as Float, paper as Paper) as Void {
        Light.ink(dc, Light.mix(0x000000, paper.line, 0.62));
        Batons.thin(dc, x, y, w, 0.0, -OFF, HOUR);
        Batons.thin(dc, x, y, w, 0.0, OFF, HOUR);
        for (var i = 1; i < 12; i++) {
            Batons.thin(dc, x, y, w, i * 30.0, 0.0, HOUR);
        }
    }
}
