// Installed by designs/gen_classic.py from designs/classic/parts/Turned.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

// The hands as pictures, each baked upright (designs/classic/bake/water.py)
// and turned to where it points with a smooth filter: their edges, their
// round ends and their shadows are as fine as the dial's own.
//
// A hand's body has its frame in the steel's middle tone. How bright the
// frame's two sides are goes by where the hand points, so they are a white
// mask of the right one, laid on in that side's tone (Light.facet), and
// again turned over for the left one.
//
// Until they are in, in the looks, and where the pool has no room for them,
// the hands are the same shapes filled flat (flat), and the second hand is
// Seconds' own.
module Turned {

    enum { HOUR_SHADE, HOUR, HOUR_SIDE, MINUTE_SHADE, MINUTE, MINUTE_SIDE, SECOND, PIN, COUNT }

    // From the pin to a picture's lower edge, in widths, up to a whole pixel of the picture's; the pin is half way
    // across, but in the masks, which have the right side alone. The shadows, soft as they are, are half the size
    const FOOT = 0.026;
    const TAIL = 0.115;                        // the second hand's
    const PIN_FOOT = 0.044;
    const STEM = 0.0060;                       // a hand's stem, to each side,
    const FRAME = 0.0068;                      // and the steel round its light, where it is flat
    const BAR = [0.262, 0.296, 0.0088] as Array<Float>;        // the second hand's own bar, for its shadow: from, to, to each side
    const APART = 60.0;                        // degrees: further from each other no shadow of one falls on the other

    var _held as Array<BitmapType> = [] as Array<BitmapType>;
    var _by as Graphics.AffineTransform? = null;
    var _at as Array<Number> = [0, 0, 0] as Array<Number>;     // where the pin's picture goes, and the second hand's foot: asked every frame

    // The next two of them, loaded and drawn once where nobody sees it
    // (`once`), beside a strip of the dial's picture
    function next(finish as Number, once as Dc?) as Void {
        if (!(Graphics has :AffineTransform)) {
            return;
        }
        if (_by == null) {
            _by = new Graphics.AffineTransform();
        }
        for (var n = 0; n < 2 && _held.size() < COUNT; n++) {
            var it = null as Object?;
            try {
                var got = WatchUi.loadResource(Face.picture(finish, _held.size())) as Object?;
                it = (got instanceof Graphics.ResourceReference) ? got.get() as Object? : got;
            } catch (e) {
                it = null;
            }
            if (it == null) {
                return;                         // no room: the hands stay shapes
            }
            if (once != null) {
                once.drawBitmap(0, 0, it as BitmapType);
            }
            _held.add(it as BitmapType);
        }
    }

    function letGo() as Void {
        _held = [] as Array<BitmapType>;
    }

    // Picture `i` with its pin at (x, y), turned to `deg`; in a tone, or as it is (-1); `over`: its left side to the right
    function lay(dc as Dc, i as Number, deg as Float, x as Float, y as Float, foot as Number, tone as Number, over as Boolean) as Void {
        var by = _by;
        if (by == null) {
            return;
        }
        var it = _held[i];
        var ix = x.toNumber();
        var iy = y.toNumber();
        by.setToTranslation(x - ix, y - iy);
        by.rotate(Math.toRadians(deg).toFloat());
        if (over) {
            by.scale(-1.0, 1.0);
        }
        if (i == HOUR_SHADE || i == MINUTE_SHADE) {
            by.scale(2.0, 2.0);
        }
        by.translate((i == HOUR_SIDE || i == MINUTE_SIDE) ? -1.0 : -it.getWidth() / 2.0, (foot - it.getHeight()).toFloat());
        if (tone < 0) {
            dc.drawBitmap2(ix, iy, it, {:transform => by, :filterMode => Graphics.FILTER_MODE_BILINEAR});
        } else {
            dc.drawBitmap2(ix, iy, it, {:transform => by, :filterMode => Graphics.FILTER_MODE_BILINEAR, :tintColor => tone});
        }
    }

    // Both hands' shadows on the dial
    function shades(dc as Dc, c as Float, w as Float, degs as [Float, Float]) as Boolean {
        if (_held.size() < COUNT) {
            return false;
        }
        var foot = Math.ceil(FOOT * w / 2.0).toNumber();
        lay(dc, HOUR_SHADE, degs[0], c + Light.SX * Light.HOUR * w, c + Light.SY * Light.HOUR * w, foot, -1, false);
        lay(dc, MINUTE_SHADE, degs[1], c + Light.SX * Light.MINUTE * w, c + Light.SY * Light.MINUTE * w, foot, -1, false);
        return true;
    }

    // The hour hand, the minute hand's shadow where it falls on it, the
    // minute hand, and the pin
    function hands(dc as Dc, c as Float, w as Float, degs as [Float, Float], minute as [Float, Float], edges as Array<Float>, paper as Paper, pictured as Boolean) as Boolean {
        if (!pictured || _held.size() < COUNT) {
            flat(dc, Face.HOUR_GLOW, Geo.along(degs[0]), c, w, paper);
            flat(dc, Face.MINUTE_GLOW, minute, c, w, paper);
            return true;
        }
        var cap = _held[PIN];
        _at = [(c - cap.getWidth() / 2.0).toNumber(), (c + Math.ceil(PIN_FOOT * w) - cap.getHeight()).toNumber(), Math.ceil(TAIL * w).toNumber()] as Array<Number>;
        var foot = Math.ceil(FOOT * w).toNumber();
        hand(dc, HOUR, degs[0], c, foot, paper);
        if (Hands.near(degs, APART)) {
            Light.cast(dc, Face.MINUTE, minute, c, c, w, Light.MINUTE - Light.HOUR, edges);
        }
        hand(dc, MINUTE, degs[1], c, foot, paper);
        pin(dc);
        return true;
    }

    // A hand filled flat: its dark edge, its steel, and the light in it
    function flat(dc as Dc, light as Array<Float>, u as [Float, Float], c as Float, w as Float, paper as Paper) as Void {
        var stem = [0.0, STEM, light[0], STEM] as Array<Float>;
        var bar = [light[4], light[6], light[5]] as Array<Float>;           // its round ends' middles, and its half width (Dial.pill)
        Light.ink(dc, paper.edge);
        dc.fillPolygon(Geo.turned(stem, u, c, c, w, paper.rim * w));
        dc.fillPolygon(Geo.turned(Dial.pill(bar, FRAME + paper.rim), u, c, c, w, 0.0));
        Light.ink(dc, Light.tone(0.60, paper.hands));
        dc.fillPolygon(Geo.turned(stem, u, c, c, w, 0.0));
        dc.fillPolygon(Geo.turned(Dial.pill(bar, FRAME), u, c, c, w, 0.0));
        Light.ink(dc, Light.mix(paper.glow, 0x000000, 0.72));
        dc.fillPolygon(Geo.turned(Dial.pill(bar, 0.0015), u, c, c, w, 0.0));
        Light.ink(dc, paper.glow);
        dc.fillPolygon(Geo.turned(Dial.pill(bar, 0.0), u, c, c, w, 0.0));
    }

    function hand(dc as Dc, i as Number, deg as Float, c as Float, foot as Number, paper as Paper) as Void {
        lay(dc, i, deg, c, c, foot, -1, false);
        lay(dc, i + 1, deg, c, c, foot, Light.tone(Light.facet(Face.FACET, deg, true) * 1.15, paper.hands), false);
        lay(dc, i + 1, deg, c, c, foot, Light.tone(Light.facet(Face.FACET, deg, false) * 1.15, paper.hands), true);
    }

    // Over the pin, the drop: it stands still, so the light in it does
    function pin(dc as Dc) as Void {
        dc.drawBitmap(_at[0], _at[1], _held[PIN]);
    }

    function second(dc as Dc, c as Float, w as Float, deg as Float, hour as Array<Float>, minute as Array<Float>, paper as Paper) as Boolean {
        if (_held.size() < COUNT) {
            return false;
        }
        var u = Geo.along(deg);
        var dial = Seconds.shade(dc, c, w, u, hour, minute);
        var last = dial.size() - 1;
        if (last >= 0 && dial[last][0] < BAR[0] * w) {              // its bar's falls on the dial as well
            Light.line(dc, c + Light.SX * Light.SECOND * w, c + Light.SY * Light.SECOND * w, u, BAR[0] * w, BAR[1] * w, BAR[2] * w, 34);
        }
        lay(dc, SECOND, deg, c, c, _at[2], -1, false);
        pin(dc);
        return true;
    }
}
