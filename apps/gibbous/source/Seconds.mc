// Installed by designs/gen_classic.py from designs/classic/mc/Seconds.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

// The second hand, the one thing drawn every frame: over both the others,
// its shadow falling further off on the dial than on a hand it passes over.
module Seconds {

    enum { SWEEP, TICK, OFF }                 // the setting's values
    const LEAP = 45;                          // ms a tick takes
    const RING = 230;                         // ms after which it has stopped trembling

    // The tail's end, its weight, the centre and the tip
    const TAIL = 0.108;

    // Where it points `ms` into the minute: always moving, or a leap at each
    // second that runs a hair past and settles
    function at(ms as Float, how as Number) as Float {
        if (how == SWEEP) {
            return ms * 0.006;
        }
        var s = Math.floor(ms / 1000.0).toFloat();
        var t = ms - s * 1000.0;
        var a = s * 6.0;
        if (t < LEAP) {
            var u = t / LEAP;
            return a - 6.0 + 6.0 * u * u * (3.0 - 2.0 * u);
        }
        if (t >= RING) {
            return a;
        }
        t = (t - LEAP) / 1000.0;
        return (a + 1.15 * Math.pow(Math.E, -t / 0.055) * Math.sin(t * 2.0 * Math.PI / 0.105)).toFloat();
    }

    // Its shadow, broken where a hand lies over the dial and fallen nearer
    // on that hand, then the hand, its cap and its pin. `hour` and `minute`
    // are those hands' edges (Geo.edges), made when they were last drawn.
    function draw(dc as Dc, c as Float, w as Float, deg as Float, hour as Array<Float>, minute as Array<Float>, paper as Paper) as Void {
        var u = Geo.along(deg);
        if (paper.depth) {
            shade(dc, c, w, u, hour, minute);
        }
        var b = Face.SECOND_W;
        var fine = b * Face.TIP;               // the tip, never under a pixel and a half across: thinner, it came and
        if (fine * w < 0.75) {                  // went as it turned (the first run's film, 2026-12-28)
            fine = 0.75 / w;
        }
        Light.ink(dc, paper.second);
        // four corners where it is one long needle: the watch cuts each corner to a whole pixel, and every one between bent it
        dc.fillPolygon(Geo.turned((Face.NEEDLE > 0.0) ? [-TAIL, b * Face.NEEDLE, Face.SECOND, fine] as Array<Float>
                                  : [-TAIL, b * 1.25, -TAIL * 0.86, b * 1.32, 0.0, b * 0.62, Face.SECOND * 0.6, b * 0.48, Face.SECOND, fine] as Array<Float>,
                                  u, c, c, w, 0.0));
        if (Face.SECOND_DOT > 0.0) {
            var dx = c + Face.SECOND_DOT * w * u[0];
            var dy = c + Face.SECOND_DOT * w * u[1];
            dc.fillCircle(dx, dy, 0.0125 * w);
            if (paper.glow >= 0) {
                Light.ink(dc, paper.glow);
                dc.fillCircle(dx, dy, 0.0092 * w);
                Light.ink(dc, paper.second);
            }
        }
        if (Face.CAP > 0.0) {
            // a cap of the hands' metal, turned: its edge dark, its top bright toward the light
            for (var i = 0; i < 5; i++) {
                Light.ink(dc, Light.tone(0.18 + 0.19 * i, paper.pin));
                dc.fillCircle(c - 0.0011 * i * w, c - 0.0012 * i * w, (Face.CAP - 0.0028 * i) * w);
            }
            return;
        }
        dc.fillCircle(c, c, 0.0138 * w);
        Light.ink(dc, Light.mix(paper.second, 0xFFFFFF, 0.30));
        dc.fillCircle(c - 0.0038 * w, c - 0.0044 * w, 0.0052 * w);
        Light.ink(dc, Light.tone(0.35, paper.pin));
        dc.fillCircle(c, c, 0.0050 * w);
        Light.ink(dc, Light.tone(0.75, paper.pin));
        dc.fillCircle(c - 0.0012 * w, c - 0.0014 * w, 0.0026 * w);
    }

    // Its shadow; what of it falls on the dial, in pixels out, is given back
    function shade(dc as Dc, c as Float, w as Float, u as [Float, Float], hour as Array<Float>, minute as Array<Float>) as Array<[Float, Float]> {
        var far = -TAIL * w;
        var tip = Face.SECOND * w;
        var half = 0.0028 * w;
        var x = c + Light.SX * Light.SECOND * Face.LIFT * w;
        var y = c + Light.SY * Light.SECOND * Face.LIFT * w;
        var parts = [[far, tip]] as Array<[Float, Float]>;
        parts = Geo.without(parts, Geo.span(hour, x, y, u, far, tip));
        parts = Geo.without(parts, Geo.span(minute, x, y, u, far, tip));
        for (var i = 0; i < parts.size(); i++) {
            Light.line(dc, x, y, u, parts[i][0], parts[i][1], half, 46);
        }
        var dial = parts;
        var h = (Light.SECOND - Light.MINUTE) * Face.LIFT;
        x = c + Light.SX * h * w;
        y = c + Light.SY * h * w;
        var over = Geo.span(minute, x, y, u, far, tip);
        if (over != null) {
            Light.line(dc, x, y, u, over[0], over[1], half * 0.8, 58);
        }
        h = (Light.SECOND - Light.HOUR) * Face.LIFT;
        x = c + Light.SX * h * w;
        y = c + Light.SY * h * w;
        var on = Geo.span(hour, x, y, u, far, tip);
        if (on != null) {
            parts = Geo.without([on] as Array<[Float, Float]>, over);
            for (var i = 0; i < parts.size(); i++) {
                Light.line(dc, x, y, u, parts[i][0], parts[i][1], half * 0.8, 58);
            }
        }
        return dial;
    }
}
