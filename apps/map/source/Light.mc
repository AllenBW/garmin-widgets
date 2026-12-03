import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// What lights the land, and the colour each of the land picture's classes
// (Land) is in that light: Tanaka's illuminated contours. A slope facing
// the light is bright and its index contour heavier; one facing away is
// dim. The light is the Sun while it is above -6 degrees, amber by day and
// orange when low; then the Moon, blue-grey and as strong as it is lit;
// then nothing, and the land is its dim self in the set's ink. The lit side
// takes the light's colour, the side in shade keeps the set's; under the
// Moon the whole land takes its blue-grey cast, more the fuller it is.
// designs/preview_map.py does the same arithmetic.
module Light {

    const AMBIENT = 0.40;        // the land unlit: this much of the set's ink
    const GAIN = 0.60;           // the light on a slope facing it square
    const SHADE = -0.55;         // and how far a slope facing away darkens
    const KICK = 0.12;           // more for the slopes within 53 degrees of it
    const KICK_AT = 0.6;
    const FLOOR = 0.10;          // never darker than this
    const FINE_DIM = 0.42;       // the fine contours, against the index ones
    const CORE = 0.85;           // an index contour's half width unlit, px
    const BOLD = 0.75;           // and its extra half width facing the light
    const LIGHT = 0.85;          // the land's light, of the Sun's own colour
    const MOONLIGHT = 0x96ACD6;
    const STANDBY_LINE = 0.60;   // standby's one contour: the set's ink at this
    const CAST = 0.5;            // under the Moon the ink is this much its colour, and all of it at full

    // [bearing, strength 0 to 1, colour, cast] of what lights the land, or
    // null; cast is how far the land's ink turns to the light's colour
    function of(sun as Lib.SunNow?, moon as Lib.MoonNow?) as Array? {
        if (sun == null) {
            return null;
        }
        if (sun.alt > Lib.SunPath.TWILIGHT) {
            var k = (sun.alt - Lib.SunPath.TWILIGHT) / (Lib.SunPath.LOW_SUN - Lib.SunPath.TWILIGHT);
            k = (k < 0.0) ? 0.0 : ((k > 1.0) ? 1.0 : k);
            return [sun.az, (0.25 + 0.75 * k).toFloat(), scale(Scene.sunColour(sun.alt), LIGHT), 0.0];
        }
        if (moon != null && moon.alt > 0.0) {
            return [moon.az, (0.15 + 0.45 * moon.lit).toFloat(), scale(MOONLIGHT, LIGHT), (CAST + (1.0 - CAST) * moon.lit).toFloat()];
        }
        return null;
    }

    // A colour at `f` of its brightness
    function scale(color as Number, f as Float) as Number {
        var r = (((color >> 16) & 0xFF) * f).toNumber();
        var g = (((color >> 8) & 0xFF) * f).toNumber();
        var b = ((color & 0xFF) * f).toNumber();
        r = (r > 255) ? 255 : r;
        g = (g > 255) ? 255 : g;
        b = (b > 255) ? 255 : b;
        return (r << 16) | (g << 8) | b;
    }

    // Every class's colour in this light (`lit` from Light.of, or null for
    // the land unlit), the set's ink in shade, into `out` (Land.COLOURS
    // long). Sixteen cosines, then three multiplies a class.
    function palette(out as Array<Number>, lit as Array?, ink as Number) as Void {
        var bearing = 0.0;
        var s = 0.0;
        var col = 0;
        if (lit != null) {
            bearing = lit[0] as Float;
            s = lit[1] as Float;
            col = lit[2] as Number;
            if (lit.size() > 3 && (lit[3] as Float) > 0.0) {
                ink = mix(ink, MOONLIGHT, lit[3] as Float);
            }
        }
        var ir = (ink >> 16) & 0xFF;
        var ig = (ink >> 8) & 0xFF;
        var ib = ink & 0xFF;
        var lr = (col >> 16) & 0xFF;
        var lg = (col >> 8) & 0xFF;
        var lb = col & 0xFF;
        out[0] = 0;
        var j = 1;
        for (var k = 0; k < Land.ASPECTS; k++) {
            var fac = Math.cos(Math.toRadians(k * 22.5 - bearing)).toFloat();
            var d = s * (GAIN * ((fac < SHADE) ? SHADE : fac) + ((fac > KICK_AT) ? KICK : 0.0));
            var base = AMBIENT + ((d < 0.0) ? d : 0.0);
            base = (base < FLOOR) ? FLOOR : base;
            var up = (d > 0.0) ? d : 0.0;
            var r = ir * base + lr * up;
            var g = ig * base + lg * up;
            var b = ib * base + lb * up;
            r = (r > 255.0) ? 255.0 : r;
            g = (g > 255.0) ? 255.0 : g;
            b = (b > 255.0) ? 255.0 : b;
            for (var lv = 1; lv <= Land.LEVELS; lv++) {
                var v = FINE_DIM * lv / Land.LEVELS;
                out[j] = ((r * v).toNumber() << 16) | ((g * v).toNumber() << 8) | (b * v).toNumber();
                j++;
            }
            var core = (r.toNumber() << 16) | (g.toNumber() << 8) | b.toNumber();
            out[j] = core;                                        // under 0.4 px from the middle: the line itself
            out[Land.STANDBY + k] = core;
            j++;
            // the bands further out, lit by how wide the line is in this light
            var half = CORE + BOLD * s * ((fac < 0.0) ? 0.0 : fac) + 0.5;
            for (var q = 1; q < Land.BANDS; q++) {
                var v = half - 0.3 - 0.2 * q;
                if (v <= 0.0) {
                    out[j] = 0;
                } else if (v >= 1.0) {
                    out[j] = core;
                } else {
                    out[j] = ((r * v).toNumber() << 16) | ((g * v).toNumber() << 8) | (b * v).toNumber();
                }
                j++;
            }
        }
    }

    // From a to b by f
    function mix(a as Number, b as Number, f as Float) as Number {
        var g = 1.0 - f;
        return ((((a >> 16) & 0xFF) * g + ((b >> 16) & 0xFF) * f).toNumber() << 16)
               | ((((a >> 8) & 0xFF) * g + ((b >> 8) & 0xFF) * f).toNumber() << 8)
               | ((a & 0xFF) * g + (b & 0xFF) * f).toNumber();
    }

    // Standby: black, but for one index contour in the set's ink, dimmed
    function standby(out as Array<Number>, ink as Number) as Void {
        for (var i = 0; i < Land.STANDBY; i++) {
            out[i] = 0;
        }
        var line = scale(ink, STANDBY_LINE);
        for (var k = 0; k < Land.ASPECTS; k++) {
            out[Land.STANDBY + k] = line;
        }
    }

    // The picture's own colour for class i: distinct on a 16-bit screen, so
    // the picture lands colour for colour in a bitmap of these (Relief's
    // fallback; designs/gen_terrain.py, map_canon)
    function canon(i as Number) as Number {
        if (i == 0) {
            return 0;
        }
        return (((i % 8) * 32 + 16) << 16) | ((((i / 8) % 8) * 32 + 16) << 8) | ((i / 64) * 64 + 32);
    }
}
