// Installed by designs/gen_classic.py from designs/classic/parts/Batons.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;

// Applied markers: a polished baton with a roof along it and a slope at each
// end, standing up off the dial. For every dial that has them (`parts` in the
// generator's table). The dial's picture (designs/classic/bake) has them all;
// here they are drawn again for a start's first frame, for the looks with a
// black dial, for the one a shadow falls on, and for standby.
//
// A baton is [from, to, half as wide], in fractions of the width.
module Batons {

    const PROUD = 0.0050;                      // how high they stand

    // One pointing at `deg`, `off` to the right of its line
    function one(dc as Dc, c as Float, w as Float, deg as Float, off as Float, size as Array<Float>, metal as Array<Number>) as Void {
        var u = Geo.along(deg);
        var ux = u[0];
        var uy = u[1];
        var half = size[2] * w;
        var x = c - off * w * uy;
        var y = c + off * w * ux;
        var hx = half * uy;
        var hy = half * ux;
        var fx = x + size[0] * w * ux;
        var fy = y + size[0] * w * uy;
        var tx = x + size[1] * w * ux;
        var ty = y + size[1] * w * uy;
        // its corners, clockwise from the foot's left, and the ridge's two ends
        var p0 = [fx + hx, fy - hy] as Graphics.Point2D;
        var p1 = [tx + hx, ty - hy] as Graphics.Point2D;
        var p2 = [tx - hx, ty + hy] as Graphics.Point2D;
        var p3 = [fx - hx, fy + hy] as Graphics.Point2D;
        var a = [fx + half * ux, fy + half * uy] as Graphics.Point2D;
        var b = [tx - half * ux, ty - half * uy] as Graphics.Point2D;
        var left = Light.facet(Face.ROOF, deg, false);
        var right = Light.facet(Face.ROOF, deg, true);
        // a core first, inside its edge, so its four faces' seams show no dial and no edge is filled twice
        var k = 1.0 - Light.CORE / half;
        var kx = hx * k;
        var ky = hy * k;
        Light.ink(dc, Light.tone((left + right) / 2.0, metal));
        dc.fillPolygon([[fx + ux + kx, fy + uy - ky], [tx - ux + kx, ty - uy - ky], [tx - ux - kx, ty - uy + ky], [fx + ux - kx, fy + uy + ky]] as Array<Graphics.Point2D>);
        Light.ink(dc, Light.tone(left, metal));
        dc.fillPolygon([p0, p1, b, a] as Array<Graphics.Point2D>);
        Light.ink(dc, Light.tone(right, metal));
        dc.fillPolygon([p2, p3, a, b] as Array<Graphics.Point2D>);
        Light.ink(dc, Light.tone(Light.facet(Face.ROOF, deg - 90.0, true), metal));
        dc.fillPolygon([p1, p2, b] as Array<Graphics.Point2D>);
        Light.ink(dc, Light.tone(Light.facet(Face.ROOF, deg + 90.0, true), metal));
        dc.fillPolygon([p3, p0, a] as Array<Graphics.Point2D>);
    }

    // The minute hand's shadow on the one at `deg`: it stands up out of the
    // shadow on the dial, so it is drawn again over that, with the shadow
    // where it falls on it, nearer the hand for its height
    function shaded(dc as Dc, c as Float, w as Float, deg as Float, off as Float, size as Array<Float>, metal as Array<Number>, minute as [Float, Float]) as Void {
        one(dc, c, w, deg, off, size, metal);
        var u = Geo.along(deg);
        var on = Geo.turned([size[0], size[2], size[1], size[2]] as Array<Float>, u, c - off * w * u[1], c + off * w * u[0], w, 0.0);
        Light.cast(dc, Face.MINUTE, minute, c, c, w, Light.MINUTE - PROUD, Geo.edges(on));
    }

    // Whether the minute hand at `deg` comes near enough to hour `k`'s for its shadow to reach it
    function near(deg as Float, k as Number) as Boolean {
        var gap = deg - k * 30.0;
        return gap <= 9.0 && gap >= -9.0;
    }

    // In standby: a thin line
    function thin(dc as Dc, x as Float, y as Float, w as Float, deg as Float, off as Float, size as Array<Float>) as Void {
        var u = Geo.along(deg);
        dc.fillPolygon(Geo.turned([size[0], 0.0028, size[1], 0.0028] as Array<Float>, u, x - off * w * u[1], y + off * w * u[0], w, 0.0));
    }
}
