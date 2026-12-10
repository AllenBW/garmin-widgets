import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Time;

module Lib {

    // The Moon's phase, from how far round the sky it stands from the Sun:
    // the mean elongation and the largest periodic terms of the Moon's and
    // the Sun's longitudes (Meeus, Astronomical Algorithms, ch. 47 and 25).
    // No network, no location: the US Naval Observatory's new, full and
    // quarter moons of 2020 to 2035 within 9 minutes, where counting mean
    // months from one new moon was up to 23 hours out. Lib.MoonPath.phase
    // gets the same from where Lib.Sky puts the Moon and the Sun (within 11
    // minutes), for faces that link :sky anyway; designs/terrain/sky.py's
    // lib_moon_phase is this one in Python.
    (:moon)
    module Moon {

        // 0 = new, 0.25 = first quarter, 0.5 = full, 0.75 = last quarter
        function phase() as Float {
            return phaseAt(Time.now().value());
        }

        // The phase at a Unix time (seconds): fourteen sines in floats, no
        // doubles (73 µs a sum on the fēnix 8 against a float's 6). Days are
        // counted from 2026 so a float keeps them to the minute: within 2
        // minutes of the same series in doubles (designs/terrain/sky.py).
        function phaseAt(unixSeconds as Number) as Float {
            // days since 2026-01-01 00:00 UTC in Terrestrial Time (69 s ahead of the clock)
            var d = (unixSeconds - 1767225531) / 86400.0;
            var e = radians(147.308889 + 12.190749114 * d);   // the Moon's mean elongation from the Sun
            var m = radians(357.282965 + 0.985600281 * d);    // the Sun's mean anomaly
            var n = radians(6.679380 + 13.064992950 * d);     // the Moon's mean anomaly
            var f = radians(85.809209 + 13.229350450 * d);    // the Moon's argument of latitude
            var e2 = 2 * e;
            // the Moon's largest longitude terms (Meeus table 47.A, down to
            // 0.03 degrees) less the Sun's equation of centre, in degrees
            var lon = 6.288774 * Math.sin(n) + 1.274027 * Math.sin(e2 - n) + 0.658314 * Math.sin(e2)
                + 0.213618 * Math.sin(2 * n) - 2.099718 * Math.sin(m) - 0.114332 * Math.sin(2 * f)
                + 0.058793 * Math.sin(e2 - 2 * n) + 0.057066 * Math.sin(e2 - m - n)
                + 0.053322 * Math.sin(e2 + n) + 0.045758 * Math.sin(e2 - m)
                - 0.040923 * Math.sin(m - n) - 0.034720 * Math.sin(e) - 0.030383 * Math.sin(m + n)
                - 0.019993 * Math.sin(2 * m);
            var p = (e / 6.2831853 + lon / 360.0).toFloat();
            return p - Math.floor(p).toFloat();
        }

        // An angle in degrees, folded into one turn, as radians
        function radians(deg as Float) as Float {
            return (deg - 360.0 * Math.floor(deg / 360.0).toFloat()) * 0.017453293;
        }

        // Lit fraction of the disc, 0..1
        function illumination(phase as Float) as Float {
            return (1.0 - Math.cos(2.0 * Math.PI * phase).toFloat()) / 2.0;
        }

        // The phase's name: eight names, one per eighth of the cycle, each
        // centred on its principal phase (first quarter runs 0.1875..0.3125)
        function name(phase as Float) as String {
            var eighth = ((phase + 0.0625) * 8.0).toNumber() % 8;
            switch (eighth) {
                case 0: return "New moon";
                case 1: return "Waxing crescent";
                case 2: return "First quarter";
                case 3: return "Waxing gibbous";
                case 4: return "Full moon";
                case 5: return "Waning gibbous";
                case 6: return "Last quarter";
                case 7: return "Waning crescent";
            }
            return "";
        }

        // Draw the moon at (x, y) with radius r: a dim outline, and the lit
        // part filled. Lit on the right while waxing, on the left while
        // waning (northern hemisphere).
        function draw(dc as Dc, x as Number, y as Number, r as Number, phase as Float,
                      litColor as ColorType, outlineColor as ColorType) as Void {
            var c = Math.cos(2.0 * Math.PI * phase).toFloat();
            if (c < 0.98) {   // a new moon is the outline only
                fillLit(dc, x, y, r, phase, c, litColor);
            }
            dc.setPenWidth((r >= 30) ? 2 : 1);
            dc.setColor(outlineColor, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(x, y, r);
        }

        // The lit part: the bright limb, then the terminator back
        function fillLit(dc as Dc, x as Number, y as Number, r as Number, phase as Float, c as Float,
                         litColor as ColorType) as Void {
            var waxing = phase < 0.5;
            var side = waxing ? 1.0 : -1.0;
            var steps = 24;   // smooth at any size the faces draw it
            var points = [] as Array<Graphics.Point2D>;
            // Outer edge on the lit side, top to bottom
            for (var i = 0; i <= steps; i++) {
                var a = -Math.PI / 2 + Math.PI * i / steps;
                points.add([x + side * r * Math.cos(a).toFloat(), y + r * Math.sin(a).toFloat()] as Graphics.Point2D);
            }
            // Terminator, bottom back to top. c = +1 hugs the lit edge (nothing
            // lit), 0 is a straight line (half moon), -1 hugs the far edge (full).
            for (var i = 0; i <= steps; i++) {
                var dy = r - 2.0 * r * i / steps;
                var half = Math.sqrt(r * r - dy * dy).toFloat();
                points.add([x + side * c * half, y + dy] as Graphics.Point2D);
            }
            dc.setColor(litColor, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(points);
        }
    }
}
