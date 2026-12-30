// Installed by designs/gen_classic.py from designs/classic/mc/Geo.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// A hand is an outline: [radius, half width, radius, half width, ...] from
// its foot to its tip, in fractions of the screen's width. Everything the
// face needs of it (the metal, its shadow, what another hand's shadow does on
// it) comes from that one outline turned to an angle.
//
// Every outline here is convex (it never narrows and widens again): that is
// what lets one hand's shadow be cut to another hand with a few sums, where
// the watch has no clipping but a rectangle. A hand that is not is drawn as
// two that are.
module Geo {

    // [the unit along the hand x, y]: 0 at twelve, clockwise
    function along(deg as Float) as [Float, Float] {
        var a = Math.toRadians(deg);
        return [Math.sin(a).toFloat(), -Math.cos(a).toFloat()];
    }

    // The outline turned to `u`, about (x, y), for a screen `w` wide, `grow`
    // pixels larger all round (smaller, below 0): its left side from foot to
    // tip, then its right side back, so clockwise on the screen
    function turned(o as Array<Float>, u as [Float, Float], x as Float, y as Float, w as Float, grow as Float) as Array<Graphics.Point2D> {
        var ux = u[0];
        var uy = u[1];
        var n = o.size();
        var out = new [n] as Array<Graphics.Point2D>;
        var last = n - 1;
        for (var i = 0; i < n; i += 2) {
            var r = o[i] * w;
            var h = o[i + 1] * w + grow;
            if (i == 0) {
                r -= grow;
            } else if (i == n - 2) {
                r += grow;
            }
            if (h < 0.35) {
                h = 0.35;
            }
            var rx = x + r * ux;
            var ry = y + r * uy;
            var hx = h * uy;
            var hy = h * ux;
            var k = i / 2;
            out[k] = [rx + hx, ry - hy];
            out[last - k] = [rx - hx, ry + hy];
        }
        return out;
    }

    // How wide an outline is to each side of its ridge at `r`
    function half(o as Array<Float>, r as Float) as Float {
        var last = o.size() - 2;
        if (r <= o[0]) {
            return o[1];
        }
        if (r >= o[last]) {
            return o[last + 1];
        }
        var i = 2;
        while (r > o[i]) {
            i += 2;
        }
        return o[i - 1] + (o[i + 1] - o[i - 1]) * (r - o[i - 2]) / (o[i] - o[i - 2]);
    }

    // One side of an outline between `from` and `to` (fractions of the
    // width), from its ridge to its edge: `which` -1 the left, 1 the right
    function side(o as Array<Float>, u as [Float, Float], x as Float, y as Float, w as Float, which as Number, from as Float, to as Float) as Array<Graphics.Point2D> {
        var ux = u[0] * w;
        var uy = u[1] * w;
        var h = half(o, from) * which;
        var out = [[x + from * ux, y + from * uy], [x + from * ux - h * uy, y + from * uy + h * ux]] as Array<Graphics.Point2D>;
        for (var i = 0; i < o.size(); i += 2) {
            var r = o[i];
            if (r > from && r < to) {
                h = o[i + 1] * which;
                out.add([x + r * ux - h * uy, y + r * uy + h * ux]);
            }
        }
        h = half(o, to) * which;
        out.add([x + to * ux - h * uy, y + to * uy + h * ux]);
        out.add([x + to * ux, y + to * uy]);
        return out;
    }

    // What of `poly` lies in the shape of these edges (Geo.edges), both
    // convex: the shape cut by an edge at a time, those it is all within
    // passed over
    function clip(poly as Array<Graphics.Point2D>, e as Array<Float>) as Array<Graphics.Point2D> {
        var out = poly;
        for (var i = 0; i < e.size(); i += 3) {
            var nx = e[i];
            var ny = e[i + 1];
            var k = e[i + 2];
            var n = out.size();
            var how = new [n] as Array<Float>;     // how far inside each corner is
            var off = false;
            for (var j = 0; j < n; j++) {
                var p = out[j];
                var d = nx * p[0] + ny * p[1] + k;
                how[j] = d.toFloat();
                if (d < 0) {
                    off = true;
                }
            }
            if (!off) {
                continue;
            }
            var from = out;
            out = [] as Array<Graphics.Point2D>;
            var last = n - 1;
            for (var j = 0; j < n; j++) {
                var was = how[last];
                var now = how[j];
                if ((now >= 0) != (was >= 0)) {
                    var a = from[last];
                    var b = from[j];
                    var f = was / (was - now);
                    out.add([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]);
                }
                if (now >= 0) {
                    out.add(from[j]);
                }
                last = j;
            }
            if (out.size() < 3) {
                break;
            }
        }
        return out;
    }

    // A convex shape's edges as [x, y, k, ...]: a point is inside where
    // x * px + y * py + k >= 0 for every one. Made once a minute, asked
    // every frame (span)
    function edges(by as Array<Graphics.Point2D>) as Array<Float> {
        var out = [] as Array<Float>;
        var n = by.size();
        for (var i = 0; i < n; i++) {
            var ax = by[i][0].toFloat();
            var ay = by[i][1].toFloat();
            var ex = by[(i + 1) % n][0].toFloat() - ax;
            var ey = by[(i + 1) % n][1].toFloat() - ay;
            out.add(-ey);
            out.add(ex);
            out.add(ey * ax - ex * ay);
        }
        return out;
    }

    // How much of a line from (x, y) along `u`, between `from` and `to`
    // pixels out, lies in the shape of these edges: [from, to], or null
    function span(e as Array<Float>, x as Float, y as Float, u as [Float, Float], from as Float, to as Float) as [Float, Float]? {
        var ux = u[0];
        var uy = u[1];
        for (var i = 0; i < e.size(); i += 3) {
            var nx = e[i];
            var ny = e[i + 1];
            var at = nx * x + ny * y + e[i + 2];       // how far inside at 0,
            var by = nx * ux + ny * uy;                    // and gained a pixel out
            if (by > 0.0001) {
                var t = -at / by;
                from = (t > from) ? t : from;
            } else if (by < -0.0001) {
                var t = -at / by;
                to = (t < to) ? t : to;
            } else if (at < 0) {
                return null;
            }
            if (from >= to) {
                return null;
            }
        }
        return [from, to];
    }

    // [from, to] less a hole in it: what is left before and after it
    function without(parts as Array<[Float, Float]>, hole as [Float, Float]?) as Array<[Float, Float]> {
        if (hole == null) {
            return parts;
        }
        var out = [] as Array<[Float, Float]>;
        for (var i = 0; i < parts.size(); i++) {
            var a = parts[i][0];
            var b = parts[i][1];
            if (hole[1] <= a || hole[0] >= b) {
                out.add(parts[i]);
                continue;
            }
            if (hole[0] > a) {
                out.add([a, hole[0]]);
            }
            if (hole[1] < b) {
                out.add([hole[1], b]);
            }
        }
        return out;
    }
}
