// Installed by designs/gen_classic.py from designs/classic/mc/Light.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// The light. It comes from one place, up and to the left, over every dial and
// hand of the series (the dials' pictures are lit by the same numbers:
// designs/classic/bake/eng.py). Every part has a height over the dial, and
// from that everything follows: which part covers which, where its shadow
// falls, and how soft it is.
module Light {

    // The heights, in fractions of the width: the dial is 0
    const HOUR = 0.0125;
    const MINUTE = 0.0165;
    const SECOND = 0.0205;

    const CORE = 0.8;                          // px a metal's core lies inside its edge (Hands.hand, a dial's batons)

    // Where a shadow falls, for each unit of height: down and to the right
    const SX = 0.85645;
    const SY = 0.95118;

    // How bright a metal face mirrors the light, 0 to 1, as it stands on a
    // hand pointing at `deg`: the right-hand face, and the left-hand one is
    // the right-hand one of a hand pointing the other way
    function facet(table as Array<Number>, deg as Float, right as Boolean) as Float {
        var n = table.size();
        return table[((deg + (right ? 360.0 : 540.0)) * n / 360.0 + 0.5).toNumber() % n] / 1000.0;     // a turn on: never below 0
    }

    // A metal at brightness `v`, 0 to 1: its colours from its dark to its
    // flash, in order (Face, each paper's metals)
    function tone(v as Float, metal as Array<Number>) as Number {
        var last = metal.size() - 1;
        var i = (v * last + 0.5).toNumber();
        return metal[(i < 0) ? 0 : ((i > last) ? last : i)];
    }

    // From one colour to another by f, 0 to 1
    function mix(a as Number, b as Number, f as Float) as Number {
        var r = (a >> 16) & 0xFF;
        var g = (a >> 8) & 0xFF;
        var l = a & 0xFF;
        r += ((((b >> 16) & 0xFF) - r) * f).toNumber();
        g += ((((b >> 8) & 0xFF) - g) * f).toNumber();
        l += (((b & 0xFF) - l) * f).toNumber();
        return (r << 16) | (g << 8) | l;
    }

    // Whether the watch has translucent fills: not the Forerunner 165, 165
    // Music and 70. Asked once
    var _fills as Boolean? = null;
    const OPAQUE = -16777216;                          // 0xFF000000: all of a colour

    function fills(dc as Dc) as Boolean {
        var f = _fills;
        if (f == null) {
            f = dc has :setFill;
            _fills = f;
        }
        return f;
    }

    // A colour with all of its alpha, for setFill and setStroke. White's would
    // be -1, which is COLOR_TRANSPARENT and draws nothing (Turning's first
    // run, 2026-12-22): it is a step off white
    function full(color as Number) as Number {
        return (color == 0xFFFFFF) ? -2 : (color | OPAQUE);
    }

    // The next fills in an opaque colour. Once a translucent one has been
    // set (veil), it takes precedence over setColor for every fill after it
    function ink(dc as Dc, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (fills(dc)) {
            dc.setFill(full(color));
        }
    }

    // The next fills in black, `alpha` of 255; false where the watch can't
    function veil(dc as Dc, alpha as Number) as Boolean {
        if (!fills(dc)) {
            return false;
        }
        dc.setFill(alpha << 24);
        return true;
    }

    // The shadow of a hand `high` over what it falls on, soft at its edge:
    // three shapes one in the other on the dial, 39 % dark where all lie. On
    // another hand or a marker (`on`, its edges: Geo.edges) it is cut to it,
    // and two are enough there: the shadow is nearer, so harder
    function cast(dc as Dc, o as Array<Float>, u as [Float, Float], cx as Float, cy as Float, w as Float, high as Float, on as Array<Float>?) as Void {
        high *= Face.LIFT;
        var x = cx + SX * high * w;
        var y = cy + SY * high * w;
        var soft = (high * 0.36 + 0.0004) * w;             // the blur at its edge, more with height
        if (!veil(dc, (on == null) ? Face.SHADE : 56)) {
            return;
        }
        if (on == null) {
            var by = 2.0 / (Face.SOFT - 1);
            for (var i = 0; i < Face.SOFT; i++) {
                dc.fillPolygon(Geo.turned(o, u, x, y, w, soft * (1.0 - i * by)));
            }
            return;
        }
        if (on.size() > 24) {                              // a curved hand has many edges: once, at both's strength
            dc.setFill(100 << 24);
        }
        for (var i = (on.size() > 24) ? 0.0 : 0.6; i > -1.0; i -= 1.2) {
            var p = Geo.clip(Geo.turned(o, u, x, y, w, soft * i), on);
            if (p.size() > 2) {
                dc.fillPolygon(p);
            }
        }
    }

    // A line of shadow from `from` to `to` pixels out along `u` from (x, y),
    // `half` pixels to each side of it, its edge soft
    function line(dc as Dc, x as Float, y as Float, u as [Float, Float], from as Float, to as Float, half as Float, dark as Number) as Void {
        if (!veil(dc, dark)) {
            return;
        }
        var ux = u[0];
        var uy = u[1];
        var ax = x + from * ux;
        var ay = y + from * uy;
        var bx = x + to * ux;
        var by = y + to * uy;
        for (var h = half + 0.8; h > 0.0; h -= 1.5) {
            var hx = uy * h;
            var hy = ux * h;
            dc.fillPolygon([[ax + hx, ay - hy], [bx + hx, by - hy], [bx - hx, by + hy], [ax - hx, ay + hy]] as Array<Graphics.Point2D>);
        }
    }
}
