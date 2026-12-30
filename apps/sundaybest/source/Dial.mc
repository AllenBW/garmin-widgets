// Installed by designs/gen_classic.py from designs/classic/faces/sundaybest/Dial.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;

// Sunday Best's dial: a polished baton at each hour, two at twelve, over a
// painted minute track (Batons, Track).
module Dial {

    const HOUR = [0.345, 0.437, 0.0066] as Array<Float>;
    const TWELVE = [0.345, 0.437, 0.0064] as Array<Float>;     // its two, each
    const OFF = 0.0096;                                        // this far to a side

    function load() as Void {
    }

    // The whole dial in lines, on its own colour
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        Track.minutes(dc, c, w, paper.ink, 0.452, 0.471, 0.0030, 0.448, 0.471, 0.0060);
        Batons.one(dc, c, w, 0.0, -OFF, TWELVE, paper.marks);
        Batons.one(dc, c, w, 0.0, OFF, TWELVE, paper.marks);
        for (var i = 1; i < 12; i++) {
            Batons.one(dc, c, w, i * 30.0, 0.0, HOUR, paper.marks);
        }
    }

    // The batons the minute hand's shadow reaches. The hour hand's never does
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
