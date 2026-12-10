import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// What lights the Sunlit map, and the colour each of the layers' classes
// (Palettes) is in that light: Tanaka's illuminated contours. A slope facing
// the light takes its colour and its index contour is heavier; one facing
// away darkens. The light is the Sun while it is above -6 degrees, amber by
// day and orange when low; then the Moon, blue-grey and as strong as it is
// lit; then nothing, and the map is the lines' ink at AMBIENT.
// designs/gen_contour.py (light_of, lit_palette) does the same arithmetic.
module Light {

    const AMBIENT = 0.80;        // the land unlit: this much of the lines' ink
    const GAIN = 0.60;           // the light on a slope facing it square
    const SHADE = -0.55;         // a slope facing away darkens no further than this
    const KICK = 0.12;           // more for the slopes within 53 degrees of it
    const KICK_AT = 0.6;
    const DARKEN = 1.2;          // how far a slope turned away darkens, of its shade
    const FLOOR = 0.25;          // never darker than this
    const BRIGHTEN = 1.4;        // the light's colour on a slope facing it
    const FINE = 0.85;           // the lines, against the index contours
    const CORE = 0.85;           // an index contour's half width unlit, px at 454
    const BOLD = 0.60;           // and its extra half width facing the light square
    const LIGHT = 0.85;          // the land's light, of the Sun's own colour
    const AMBER = 0xFFB03C;      // the Sun by day
    const MOON = 0xD6DCE8;       // the Moon's own colour, on the rim
    const MOONLIGHT = 0x96ACD6;
    const CAST = 0.5;            // under the Moon the ink is this much its colour, and all of it at full
    const LINE_SHADES = [1.0, 0.78, 0.6, 0.45, 0.33, 0.23, 0.15] as Array<Float>;   // Palettes' seven, of the ink

    // Amber by day, to orange under 12 degrees and red-orange on the horizon
    function sunColour(alt as Float) as Number {
        if (alt > Lib.SunPath.LOW_SUN) {
            return AMBER;
        }
        var up = (alt > 0.0) ? alt : 0.0;
        return 0xFF0028 | ((96 + 80 * up / Lib.SunPath.LOW_SUN).toNumber() << 8);
    }

    // [bearing, strength 0 to 1, colour, cast, the body's own colour or -1
    // when it is under the horizon] of what lights the land, or null; cast
    // is how far the land's ink turns to the light's colour
    function of(sun as Lib.SunNow?, moon as Lib.MoonNow?) as Array? {
        if (sun == null) {
            return null;
        }
        if (sun.alt > Lib.SunPath.TWILIGHT) {
            var k = (sun.alt - Lib.SunPath.TWILIGHT) / (Lib.SunPath.LOW_SUN - Lib.SunPath.TWILIGHT);
            k = (k < 0.0) ? 0.0 : ((k > 1.0) ? 1.0 : k);
            var c = sunColour(sun.alt);
            return [sun.az, (0.25 + 0.75 * k).toFloat(), scale(c, LIGHT), 0.0, (sun.alt > Lib.Solar.RISE_SET) ? c : -1];
        }
        if (moon != null && moon.alt > 0.0) {
            return [moon.az, (0.15 + 0.45 * moon.lit).toFloat(), scale(MOONLIGHT, LIGHT), (CAST + (1.0 - CAST) * moon.lit).toFloat(), MOON];
        }
        return null;
    }

    // Whether two lights (from `of`) colour the land the same: the bearing
    // to the degree, the strength to a fiftieth
    function same(a as Array?, b as Array?) as Boolean {
        if (a == null || b == null) {
            return a == null && b == null;
        }
        return Math.round(a[0] as Float) == Math.round(b[0] as Float) && Math.round((a[1] as Float) * 50) == Math.round((b[1] as Float) * 50)
               && (a[2] as Number) == (b[2] as Number) && Math.round((a[3] as Float) * 50) == Math.round((b[3] as Float) * 50);
    }

    // A colour at `f` of its brightness
    function scale(color as Number, f as Float) as Number {
        var r = (((color >> 16) & 0xFF) * f).toNumber();
        var g = (((color >> 8) & 0xFF) * f).toNumber();
        var b = ((color & 0xFF) * f).toNumber();
        return (((r > 255) ? 255 : r) << 16) | (((g > 255) ? 255 : g) << 8) | ((b > 255) ? 255 : b);
    }

    // From a to b by f
    function mix(a as Number, b as Number, f as Float) as Number {
        var g = 1.0 - f;
        return ((((a >> 16) & 0xFF) * g + ((b >> 16) & 0xFF) * f).toNumber() << 16)
               | ((((a >> 8) & 0xFF) * g + ((b >> 8) & 0xFF) * f).toNumber() << 8)
               | ((a & 0xFF) * g + (b & 0xFF) * f).toNumber();
    }

    // Every class's colour in this light (`lit` from of(), or null for the
    // land unlit): the lines' ink `ink` in shade, the digits as `set` has
    // them (a set's sixteen, Palettes.awakeTime), on a screen `scale` of
    // 454 px wide. Sixteen cosines, then three multiplies a class.
    function palette(lit as Array?, ink as Number, set as Array<Number>, scale as Float) as Array<Number> {
        var out = new Array<Number>[Palettes.COLOURS];
        var bearing = 0.0;
        var s = 0.0;
        var col = 0;
        if (lit != null) {
            bearing = lit[0] as Float;
            s = lit[1] as Float;
            col = lit[2] as Number;
            if ((lit[3] as Float) > 0.0) {
                ink = mix(ink, MOONLIGHT, lit[3] as Float);
            }
        }
        var ir = (ink >> 16) & 0xFF;
        var ig = (ink >> 8) & 0xFF;
        var ib = ink & 0xFF;
        var lr = (col >> 16) & 0xFF;
        var lg = (col >> 8) & 0xFF;
        var lb = col & 0xFF;
        // every table and number the loops read in a local, and Palettes.cover
        // worked inline as it works it: a module's constant is a search on
        // the watch (78 µs a read, a local 4), and these loops make all 240
        // of a start's classes (the same numbers, to the bit)
        var lines = Palettes.LINES;
        var bands = Palettes.BANDS;
        var band = Palettes.BAND;
        var gain = GAIN;
        var shade = SHADE;
        var kick = KICK;
        var kickAt = KICK_AT;
        var ambient = AMBIENT;
        var darken = DARKEN;
        var floor = FLOOR;
        var brighten = BRIGHTEN;
        var core = CORE;
        var bold = BOLD;
        var fine = new Array<Float>[lines];
        for (var i = 0; i < lines; i++) {
            fine[i] = FINE * LINE_SHADES[i];
        }
        var aspects = Palettes.ASPECTS;
        var step = 360.0 / aspects;
        out[0] = 0;
        var j = 1;
        for (var k = 0; k < aspects; k++) {
            var fac = Math.cos(Math.toRadians(k * step - bearing)).toFloat();
            var d = s * (gain * ((fac < shade) ? shade : fac) + ((fac > kickAt) ? kick : 0.0));
            var base = ambient + ((d < 0.0) ? darken * d : 0.0);
            base = (base < floor) ? floor : base;
            var up = (d > 0.0) ? brighten * d : 0.0;
            var r = ir * base + lr * up;
            var g = ig * base + lg * up;
            var b = ib * base + lb * up;
            r = (r > 255.0) ? 255.0 : r;
            g = (g > 255.0) ? 255.0 : g;
            b = (b > 255.0) ? 255.0 : b;
            for (var i = 0; i < lines; i++) {
                var v = fine[i];
                out[j] = ((r * v).toNumber() << 16) | ((g * v).toNumber() << 8) | (b * v).toNumber();
                j++;
            }
            var half = core + bold * s * ((fac < 0.0) ? 0.0 : fac);
            for (var q = 0; q < bands; q++) {
                var v = (half - (q + 0.5) * band) * scale + 0.5;     // Palettes.cover
                v = (v < 0.0) ? 0.0 : ((v > 1.0) ? 1.0 : v);
                out[j] = (v <= 0.0) ? 0 : (((r * v).toNumber() << 16) | ((g * v).toNumber() << 8) | (b * v).toNumber());
                j++;
            }
        }
        for (var i = 0; i < Palettes.OUTLINE.size(); i++) {
            out[j + i] = set[Palettes.AWAKE_AT + i];
        }
        return out;
    }
}
