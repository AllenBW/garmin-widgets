// Installed by designs/gen_classic.py from designs/classic/parts/Well.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;

// The small seconds: a dial of its own sunk into the big one below the
// centre, with a hand that turns once a minute, under both the others. For
// a face with `well` in the generator's table (Face.WELL: how far below the
// centre, its radius, its hand's reach, the foot of its scale and its top, and
// how many degrees either side of six a hand lies over it).
module Well {

    const HIGH = 0.0070;                       // its hand over its floor: under the hour hand

    // The well itself in lines, over what runs under it: a ring, and a mark each five seconds
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        var y = c + Face.WELL[0] * w;
        Light.ink(dc, paper.ground);
        dc.fillCircle(c, y, Face.WELL[1] * w);
        dc.setColor(paper.ink, Graphics.COLOR_TRANSPARENT);
        if (dc has :setStroke) {
            dc.setStroke(Light.full(paper.ink));
        }
        dc.setPenWidth(2);
        dc.drawCircle(c, y, Face.WELL[1] * w);
        dc.setPenWidth((0.0044 * w < 1.0) ? 1 : 0.0044 * w);
        for (var i = 0; i < 12; i++) {
            var u = Geo.along(i * 30.0);
            dc.drawLine(c + Face.WELL[3] * w * u[0], y + Face.WELL[3] * w * u[1], c + Face.WELL[4] * w * u[0], y + Face.WELL[4] * w * u[1]);
        }
        dc.setPenWidth(1);
    }

    // Whether a hand at `deg` comes over it
    function under(deg as Float) as Boolean {
        return deg > 180.0 - Face.WELL[5] && deg < 180.0 + Face.WELL[5];
    }

    // Its hand, with the shadow it throws on its own floor
    function hand(dc as Dc, c as Float, w as Float, deg as Float, paper as Paper) as Void {
        var y = c + Face.WELL[0] * w;
        var u = Geo.along(deg);
        var tip = Face.WELL[2];
        var fine = 0.75 / w;                   // half the tip: a pixel and a half across, as the big one's
        if (paper.depth) {
            Light.line(dc, c + Light.SX * HIGH * w, y + Light.SY * HIGH * w, u, -0.26 * tip * w, tip * w, 0.0022 * w, 50);
        }
        Light.ink(dc, paper.second);
        dc.fillPolygon(Geo.turned([-0.28 * tip, 0.0050, 0.0, 0.0034, tip, fine] as Array<Float>, u, c, y, w, 0.0));
        dc.fillCircle(c, y, 0.0105 * w);
        Light.ink(dc, Light.mix(paper.second, 0xFFFFFF, 0.35));
        dc.fillCircle(c - 0.0026 * w, y - 0.0030 * w, 0.0036 * w);
    }
}
