// Installed by designs/gen_classic.py from designs/classic/mc/Track.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;

// A minute track, for the frames that draw their dial (Dial.plain): a line at
// each minute and another at each hour, a quarter at a time, for the other
// three are the same sums turned
module Track {

    // From, to and how wide: the minutes', then the hours' (a width of 0: none)
    function minutes(dc as Dc, c as Float, w as Float, color as Number, from as Float, to as Float, wide as Float,
                     hourFrom as Float, hourTo as Float, hourWide as Float) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (dc has :setStroke) {
            dc.setStroke(Light.full(color));
        }
        for (var i = 0; i < 15; i++) {
            var hour = i % 5 == 0;
            var pen = (hour ? hourWide : wide) * w;
            if (pen <= 0.0) {
                continue;
            }
            dc.setPenWidth((pen < 1.0) ? 1 : pen);
            var u = Geo.along(i * 6.0);
            var a = (hour ? hourFrom : from) * w;
            var b = (hour ? hourTo : to) * w;
            var ax = a * u[0];
            var ay = a * u[1];
            var bx = b * u[0];
            var by = b * u[1];
            dc.drawLine(c + ax, c + ay, c + bx, c + by);
            dc.drawLine(c - ay, c + ax, c - by, c + bx);
            dc.drawLine(c - ax, c - ay, c - bx, c - by);
            dc.drawLine(c + ay, c - ax, c + by, c - bx);
        }
        dc.setPenWidth(1);
    }
}
