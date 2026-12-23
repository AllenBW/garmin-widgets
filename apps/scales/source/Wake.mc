// Installed by designs/gen_texture.py from designs/texture/mc/Wake.mc; change it there, never in an app.
import Toybox.Lang;
import Toybox.Math;

// The motion as you raise your wrist, for the faces that have one
// (Face.WAKE): Sequins' light goes once round and each sequin flashes as it
// comes to it (STEADY); Weave's folds go one fold across the cloth and the numerals' edges
// sway with them. (The owner, of the study's clips, 2026-12-22: "the number
// don't follow the rustle enough, also it goes too fast"; then of two slower
// speeds, "5.6 seconds".)
//
// It is the palette and nothing else, as the flutter is. A group of the
// face's classes (Face.GROUPS) is where a pixel lies on a circle: the bearing
// a sequin takes its light from, or how far across a fold a thread is. So
// each group in the colours of the group so far before it is the same picture
// with the light, or the folds, moved on, and once round is the face at rest
// again: it ends as it began, with nothing to put back.
//
// A numeral's edge sways though its pixels stay (Face.EDGES): a pixel near an
// edge has a class that says where it lies across a fold and how far the
// cloth must be carried to bring the edge past it, and the palette gives it
// the ground's colour or the time's, or some of each as the edge goes over.
//
// Scales' is a band of light instead (Face.BAND, band): its groups are how far
// down the fish a scale lies, the light at rest stays where it is, and the
// band goes over it, so the time is never dimmer than at rest.
//
// designs/gen_texture.py's wake_palette and edged are the same sums in Python:
// what the design is judged by. Apart from any drawing, so the tests can feed it.
module Wake {

    const TURN = 6.2831853;
    const PHASES = 15;                   // the edges' own phases, finer than the groups
    const LEVEL = 2;                     // an edge is lit as between this level and the next, 96 of 128 of the way
    const REACH = 64;                    // the least and the most an edge must be carried, in 256ths of the sway: this and three of it

    const WIDE = 0.08;                   // a band's half width, of the circle

    // How far round it is `x` of the way through (0 to 1): from nothing to
    // nothing, so no start or stop is seen in it
    function far(x as Float) as Float {
        if (Face.STEADY == 1) {
            return steady(x);
        }
        return (0.55 * (x - Math.sin(TURN * x) / TURN) + 0.45 * x * x * (3.0 - 2.0 * x)).toFloat();
    }

    // The same for a light that gathers its speed, goes at one speed and loses
    // it (Sequins, as in the owner's video: smooth, with no start or stop to
    // be felt). The speed is a smooth step up over the first UP of it and down
    // over the last DOWN, so this is that step's sum
    const UP = 0.18;
    const DOWN = 0.26;

    function steady(x as Float) as Float {
        var v = 1.0 / (1.0 - (UP + DOWN) / 2);
        if (x < UP) {
            var u = x / UP;
            return (v * UP * u * u * u * (1.0 - u / 2)).toFloat();
        }
        if (x > 1.0 - DOWN) {
            var u = (1.0 - x) / DOWN;
            return (1.0 - v * DOWN * u * u * u * (1.0 - u / 2)).toFloat();
        }
        return (v * (x - UP / 2)).toFloat();
    }

    function smooth(a as Float, b as Float, x as Float) as Float {
        var t = (x - a) / (b - a);
        if (t <= 0.0) {
            return 0.0;
        }
        return (t >= 1.0) ? 1.0 : t * t * (3.0 - 2.0 * t);
    }

    // How strongly the cloth is stirred: up over the first third, and settled by the end
    function swell(x as Float) as Float {
        return smooth(0.0, 0.30, x) * (1.0 - smooth(0.66, 1.0, x));
    }

    // `n` colours of `a` from `i` blended with as many from `j`, `k` of 128 of
    // the way, into `to` from `at` (two channels at a time: 128 keeps the
    // products within a Number)
    function mix(to as Array<Number>, at as Number, a as Array<Number>, i as Number, j as Number, n as Number, k as Number) as Void {
        var u = 128 - k;
        for (var c = 0; c < n; c++) {
            var x = a[i + c];
            var y = a[j + c];
            to[at + c] = ((((x & 0xFF00FF) * u + (y & 0xFF00FF) * k) >> 7) & 0xFF00FF) | ((((x & 0x00FF00) * u + (y & 0x00FF00) * k) >> 7) & 0x00FF00);
        }
    }

    // The palette `t` ms into the motion, from the one at rest, into `to`
    // (its other classes, a Pro's dimmed ground, are left as they are)
    function frame(to as Array<Number>, rest as Array<Number>, t as Number) as Void {
        var g = Face.GROUPS;
        var n = Face.GROUP;
        var x = t.toFloat() / Face.WAKE;
        if (Face.BAND >= 0) {
            band(to, rest, x);
            return;
        }
        var on = far(x);
        var strong = swell(x);
        var up = Face.SWELL * strong / 1000.0;
        for (var p = 0; p < g; p++) {
            var at = p.toFloat() / g - on;
            var k = ((at + up * Math.sin(TURN * at) + 2.0) * g * 128 + 0.5).toNumber();
            var i = (k >> 7) % g;
            var j = (i + 1) % g;
            k = k & 127;
            mix(to, Face.GROUND + p * n, rest, Face.GROUND + i * n, Face.GROUND + j * n, n, k);
            mix(to, Face.FIGURE + p * n, rest, Face.FIGURE + i * n, Face.FIGURE + j * n, n, k);
        }
        if (Face.EDGES > 0) {
            var carried = new [PHASES] as Array<Number>;
            for (var q = 0; q < PHASES; q++) {
                var at = (q + 0.5) / PHASES - on;
                at += up * Math.sin(TURN * (at - 0.5 / g));
                carried[q] = (256 * strong * Math.sin(TURN * at + 0.3) + 256.5).toNumber() - 256;
            }
            edges(to, carried);
        }
    }

    // The palette `x` of the way through a band's going over (0 to 1): each group
    // as far toward the brightest one's colours as the band is strong there
    function band(to as Array<Number>, rest as Array<Number>, x as Float) as Void {
        var g = Face.GROUPS;
        var n = Face.GROUP;
        var on = 0.76 + 1.18 * (0.65 * x + 0.35 * x * x * (3.0 - 2.0 * x));      // from past the top edge to past the foot
        var strong = smooth(0.0, 0.16, x) * (1.0 - smooth(0.80, 1.0, x));
        for (var p = 0; p < g; p++) {
            var d = (p + 0.5) / g - on + 2.5;            // round the circle, the nearer way: never less than 0 here
            d = (d - d.toNumber() - 0.5) / WIDE;
            var k = strong * Math.pow(Math.E, -d * d);
            mix(to, Face.GROUND + p * n, rest, Face.GROUND + p * n, Face.GROUND + Face.BAND * n, n, (k * 92 + 0.5).toNumber());
            mix(to, Face.FIGURE + p * n, rest, Face.FIGURE + p * n, Face.FIGURE + Face.BAND * n, n, (k * 109 + 0.5).toNumber());
        }
    }

    // The numerals' edges' colours, from the groups' as they are in `to`:
    // each edge phase carried so far, in 256ths of the sway either way (null:
    // the numerals as they stand). The classes: outside a numeral at rest,
    // then inside; of each, the side that comes in as the cloth is carried
    // forward, then the side that goes; of each, two reaches; of each, PHASES.
    function edges(to as Array<Number>, carried as Array<Number>?) as Void {
        if (Face.EDGES == 0) {
            return;
        }
        var g = Face.GROUPS;
        var n = Face.GROUP;
        // each zone's colour at an edge: by group, then by the edges' own phases (the ground's, then the time's)
        var mid = new [2 * g] as Array<Number>;
        for (var p = 0; p < 2 * g; p++) {
            mix(mid, p, to, Face.GROUND + p * n + LEVEL, Face.GROUND + p * n + LEVEL + 1, 1, 96);
        }
        var fine = new [2 * PHASES] as Array<Number>;
        for (var q = 0; q < PHASES; q++) {
            var x = (2 * q + 1) * 64 * g / PHASES - 64 + g * 128;
            var i = (x >> 7) % g;
            var j = (i + 1) % g;
            mix(fine, q, mid, i, j, 1, x & 127);
            mix(fine, PHASES + q, mid, g + i, g + j, 1, x & 127);
        }
        var at = Face.FIGURE + g * n;
        for (var lot = 0; lot < 8; lot++) {
            var inside = lot >> 2;
            var goes = (lot >> 1) & 1;
            var reach = REACH * (2 * ((lot & 1) + ((goes == inside) ? 2 : 0)) - 3);      // -3, -1, 1 or 3 of it
            for (var q = 0; q < PHASES; q++) {
                var d = (carried != null) ? carried[q] : 0;
                var k = 64 + ((goes == 1) ? reach - d : d - reach);
                if (k <= 0) {
                    to[at] = fine[q];
                } else if (k >= 128) {
                    to[at] = fine[PHASES + q];
                } else {
                    mix(to, at, fine, q, PHASES + q, 1, k);
                }
                at++;
            }
        }
    }
}
