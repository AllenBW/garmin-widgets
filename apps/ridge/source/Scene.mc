import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Where Ridge puts things and what the hour makes of its colours, as
// arithmetic the tests can hold to the preview (designs/preview_ridge.py has
// the same names and numbers). Fractions of the screen's width unless a
// function says pixels.
module Scene {

    const HORIZON = 0.600;       // the far layer's crest: 0 degrees
    const SKY_TOP = 0.385;       // the year's highest noon: the Sun there stands clear under the time
    const HALF = 0.47;           // the sky's half width
    const TIME_Y = 0.213;        // the numerals' ink centre (0.107 to 0.319)
    const SUN_R = 0.042;
    const MOON_R = 0.056;
    const MOON_STEPS = 24;       // the Moon's limb and its terminator, each in this many steps
    const ARC = 48;              // the day's arc: this many steps, a dash on the first half of each
    const ARC_SLICE = 12;        // of them worked out an update
    const ARC_PEN = 0.0044;
    const CHEVRON = 0.022;       // half its width
    const CHEVRON_GAP = 0.082;   // from the Sun's centre to its own
    const CHEVRON_MIN = 0.040;   // never lower than this above the horizon
    const CREST_PEN = 0.0072;    // the mountain's line
    const DOT_R = 0.018;         // the wearer's height now, on the line's end
    const DOT_EDGE = 0.0066;     // the black ring round it
    const LABEL_EM = 0.064;      // a hold's look name; the readings' line (Lib.Readings): 34 px of font at 454
    const READ_EM = 0.058;       // the scene's words: the height now, the Sun's count
    const PEAK_EM = 0.050;       // the day's high point
    // Words sized for the wrist: the ems above on the fēnix 8, grown on a
    // smaller screen and for the wearer's text size (Lib.Size.grow) to no
    // more than these (the line's and the look name's, Lib.Readings.LINE_MOST)
    const READ_MOST = 0.080;     // the scene's words, each placed by its own size
    const PEAK_MOST = 0.070;
    const COUNT_MARGIN = 0.03;   // the Sun's count kept this far inside the round screen, or set at the fēnix 8's pixels
    const PEAK_INK = 0.70;       // of the crest's colour
    const ICON = 0.70;           // the count's small sun, in its em: as tall as the digits draw (Lib.Icons.sun is `s`
    const ICON_LIFT = 0.02;      // tall, its arrow's tip to its horizon's foot), and lifted to their rows (measured at 360 to 454)
    const ICON_GAP = 0.25;       // between it and the count
    const COUNT_X = 0.30;        // the Sun's count: this far from the middle, on the side of its next rising or setting
    const COUNT_Y = 0.540;
    const ROW_ALONE_Y = 0.895;   // a hold's look name: where the readings' row stands alone
    const SHIFT = 0.005;         // standby's minute shift, a step

    const AMBER = 0xFFB03C;
    const CHEVRON_INK = 0xFFC46E;
    const MOON = 0xD6DCE8;
    const MOON_RIM = 0x4A505C;
    const ARC_DONE = 0x6E5026;      // the part travelled: plain to see, under the part to come (the owner, 2026-12-01)
    const ARC_AHEAD = 0xBE8430;
    const STANDBY_INK = 0.82;    // standby: the set's time and the mountain's line, dimmed
    const STANDBY_LAND = 0.63;

    // The land's colours. By day the wearer's set: its pale colour brightened
    // for the far layer, its deep one darkened for the near end. At dawn, in
    // the golden hour, at dusk and at night the hour's own colours (each the
    // far layer, the near end, the mountain's crest) with a share of the set
    // in them. The dawn's red is the colour dictionary's, coral over ember.
    const FAR_DAY = 1.20;
    const NEAR_DAY = 0.34;
    const DEPTHS = [0.0, 0.330, 0.574, 0.794] as Array<Float>;   // each layer's way from the far colour to the near one
    const MOUNTAIN = 0.75;       // the mountain: the near colour at this share
    enum { DAY, DAWN, GOLDEN, DUSK, NIGHT }
    const HOURS = [
        [0, 0, 0],                               // day: the set's
        [0xEC8C68, 0x2C140E, 0xFFBE82],          // dawn
        [0xF6B060, 0x2C140A, 0xFFC478],          // the golden hour
        [0x6860A0, 0x0C0C20, 0xAA96E6],          // dusk
        [0x36446E, 0x080A18, 0xB0C4F4]           // night
    ] as Array<Array<Number> >;
    const SET_SHARE = 0.20;      // how much of the wearer's set stays in an hour's colours
    const SET_DIM = [1.0, 1.0, 1.0, 0.70, 0.45] as Array<Float>;   // that share's brightness, by hour
    const NO_MOON = 0.70;        // the far layer on a night with no Moon up
    const WARM_FROM = 12.0;      // the Sun's altitude at each turn: the day's colours above this,
    const WARM_FULL = 6.0;       // the dawn's or the golden hour's from here
    const WARM_TO = -1.0;        // to here,
    const DUSK_FULL = -4.0;      // dusk's here,
    const NIGHT_FULL = -8.0;     // the night's from here

    // The highest the Moon stands in the sky's frame: the Moon is larger
    // than the Sun, so its top keeps no higher than the Sun's at the
    // year's highest noon, under the time
    function moonTop() as Float {
        return 1.0 - (MOON_R - SUN_R) / (HORIZON - SKY_TOP);
    }

    // The sky's frame (Lib.SunNow.x and .y) to the screen
    function placeX(x as Float) as Float {
        return 0.5 + x * HALF;
    }

    function placeY(y as Float) as Float {
        return HORIZON - y * (HORIZON - SKY_TOP);
    }

    // Amber by day, to orange under 12 degrees and red-orange on the horizon
    function sunColour(alt as Float) as Number {
        if (alt > Lib.SunPath.LOW_SUN) {
            return AMBER;
        }
        var up = (alt > 0.0) ? alt : 0.0;
        return 0xFF0028 | ((96 + 80 * up / Lib.SunPath.LOW_SUN).toNumber() << 8);
    }

    // The chevron's centre for a Sun at x: behind it on its way, and
    // inside the bezel
    function chevronX(x as Float, climbing as Boolean) as Float {
        var side = (((x > 0.5) == climbing) || x > 0.80) ? x - CHEVRON_GAP : x + CHEVRON_GAP;
        return (side < 0.10) ? x + CHEVRON_GAP : side;
    }

    // v held to 0..1, in quarters: the land is painted in new colours only
    // a few times a dawn, not each minute
    function quarters(v as Float) as Float {
        var c = (v < 0.0) ? 0.0 : ((v > 1.0) ? 1.0 : v);
        return (Math.floor(c * 4.0 + 0.5) / 4.0).toFloat();
    }

    // Which hours' colours the land is in, the Sun at alt (null: no place
    // known): [from, to, how far]. Day above WARM_FROM; warm (the dawn's
    // while the Sun climbs, the golden hour's while it sinks) from
    // WARM_FULL down to WARM_TO; dusk at DUSK_FULL; night from NIGHT_FULL.
    function hour(alt as Float?, climbing as Boolean) as [Number, Number, Float] {
        var warm = climbing ? DAWN : GOLDEN;
        if (alt == null || alt >= WARM_FROM) {
            return [DAY, DAY, 0.0];
        }
        if (alt >= WARM_FULL) {
            return [DAY, warm, quarters((WARM_FROM - alt) / (WARM_FROM - WARM_FULL))];
        }
        if (alt >= WARM_TO) {
            return [warm, warm, 0.0];
        }
        if (alt >= DUSK_FULL) {
            return [warm, DUSK, quarters((WARM_TO - alt) / (WARM_TO - DUSK_FULL))];
        }
        if (alt > NIGHT_FULL) {
            return [DUSK, NIGHT, quarters((DUSK_FULL - alt) / (DUSK_FULL - NIGHT_FULL))];
        }
        return [NIGHT, NIGHT, 0.0];
    }

    // A colour at `f` of its brightness, never past white
    function scale(color as Number, f as Float) as Number {
        var r = (((color >> 16) & 0xFF) * f).toNumber();
        var g = (((color >> 8) & 0xFF) * f).toNumber();
        var b = ((color & 0xFF) * f).toNumber();
        return (((r > 255) ? 255 : r) << 16) | (((g > 255) ? 255 : g) << 8) | ((b > 255) ? 255 : b);
    }

    // A colour `k` of the way to another
    function blend(c as Number, to as Number, k as Float) as Number {
        var out = 0;
        for (var shift = 16; shift >= 0; shift -= 8) {
            var a = (c >> shift) & 0xFF;
            var b = (to >> shift) & 0xFF;
            out = out | ((a + (b - a) * k + 0.5).toNumber() << shift);
        }
        return out;
    }

    // An hour's [far, near, crest] for a set whose day's are `day`
    function hourColours(h as Number, day as Array<Number>) as Array<Number> {
        if (h == DAY) {
            return day;
        }
        var out = [] as Array<Number>;
        for (var i = 0; i < 3; i++) {
            out.add(blend(HOURS[h][i], scale(day[i], SET_DIM[h]), SET_SHARE));
        }
        return out;
    }

    // What the hour makes of a set (its deep and pale colours and its
    // crest): [the four layers far to near, the mountain, its crest's line].
    // hourly false (high visibility, low light) or alt null (no place
    // known): the day's colours.
    function landColours(deep as Number, pale as Number, crest as Number, alt as Float?, climbing as Boolean,
                         moonUp as Boolean, hourly as Boolean) as Array<Number> {
        var day = [scale(pale, FAR_DAY), scale(deep, NEAR_DAY), crest] as Array<Number>;
        var at = hour(hourly ? alt : null, climbing);
        var a = hourColours(at[0], day);
        var b = hourColours(at[1], day);
        var k = at[2];
        var far = blend(a[0], b[0], k);
        var near = blend(a[1], b[1], k);
        var line = blend(a[2], b[2], k);
        if (alt != null && hourly && alt <= NIGHT_FULL && !moonUp) {
            far = scale(far, NO_MOON);
        }
        var out = [] as Array<Number>;
        for (var i = 0; i < DEPTHS.size(); i++) {
            out.add(blend(far, near, DEPTHS[i]));
        }
        out.add(scale(near, MOUNTAIN));
        out.add(line);
        return out;
    }

    // Whether two boxes [x0, y0, x1, y1] come within `pad` of each other
    function hits(a as Array<Float>, b as Array<Float>, pad as Float) as Boolean {
        return a[0] - pad < b[2] && b[0] - pad < a[2] && a[1] - pad < b[3] && b[1] - pad < a[3];
    }

    // The Moon's lit part round (cx, cy), r in radius, in pixels: the limb,
    // then the terminator back, turned so the limb points `tilt` degrees
    // clockwise of straight up. Null when it is too thin to draw.
    function moon(cx as Float, cy as Float, r as Float, phase as Float, tilt as Float) as Array<Graphics.Point2D>? {
        var c = Math.cos(2.0 * Math.PI * phase);
        if (c >= 0.98) {
            return null;
        }
        var t = Math.toRadians(tilt - 90.0);
        var ct = Math.cos(t);
        var st = Math.sin(t);
        var pts = [] as Array<Graphics.Point2D>;
        for (var i = 0; i <= MOON_STEPS; i++) {
            var a = -Math.PI / 2.0 + Math.PI * i / MOON_STEPS;
            var u = r * Math.cos(a);
            var v = r * Math.sin(a);
            pts.add([(cx + u * ct - v * st).toFloat(), (cy + u * st + v * ct).toFloat()]);
        }
        for (var i = 0; i <= MOON_STEPS; i++) {
            var dy = r - 2.0 * r * i / MOON_STEPS;
            var q = r * r - dy * dy;
            var u = c * Math.sqrt((q > 0.0) ? q : 0.0);
            pts.add([(cx + u * ct - dy * st).toFloat(), (cy + u * st + dy * ct).toFloat()]);
        }
        return pts;
    }

    // Seconds since midnight as the time reads: "10:37", or "4:05" on a
    // 12-hour watch
    function clock(seconds as Number, is24 as Boolean) as String {
        var secs = seconds % 86400;
        if (secs < 0) {
            secs += 86400;
        }
        var hour = secs / 3600;
        if (!is24) {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        return hour.format(is24 ? "%02d" : "%d") + ":" + ((secs / 60) % 60).format("%02d");
    }

    // A span in hours and minutes, rounded down: "6H 11M", "1H 0M", "42M"
    function span(secs as Number) as String {
        var m = secs / 60;
        return (m >= 60) ? (m / 60) + "H " + (m % 60) + "M" : m + "M";
    }
}
