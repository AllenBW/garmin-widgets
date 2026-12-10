import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Where Map puts things, as arithmetic the tests can hold to the preview
// (designs/preview_map.py has the same names and numbers). Fractions of the
// screen's width unless a function says pixels. North is up and the bezel is
// the horizon: the Sun stands at its true bearing in a band at the rim, on
// the bezel when it is on the horizon and BAND further in at the year's
// highest noon here.
module Scene {

    const RIM = 0.476;           // the band's outer edge: the horizon
    const BAND = 0.078;          // how far in the year's highest noon stands
    const SUN_R = 0.019;
    const SUN_EDGE = 0.008;      // the black round the Sun, so it reads over the land
    const MOON_R = 0.019;
    const MOON_EDGE = 0.008;
    const MOON_STEPS = 12;       // the Moon's limb and its terminator, each in this many steps
    const CHEVRON = 0.014;       // half its width
    const CHEVRON_TURN = 7.5;    // degrees of bearing behind the Sun on its way round
    const CHEVRON_ENDS = 0.009;  // its ends and its tip, above and below its middle
    const CHEVRON_TIP = 0.011;
    const LABEL_EM = 0.064;      // 34 px of font at 454, near the watch's own smallest (37)
    const SHIFT = 0.005;         // standby's minute shift, a step

    const AMBER = 0xFFB03C;
    const CHEVRON_INK = 0xFFC46E;
    const MOON = 0xD6DCE8;
    const MOON_RIM = 0x4A505C;
    const RING = 0xBE8430;       // standby: a hairline ring where the Sun is
    const STANDBY_INK = 0.82;    // standby: the set's time, dimmed

    // How far from the middle the Sun (or the Moon) stands at alt degrees:
    // on the bezel at the horizon, BAND in at the highest the Sun stands here
    function bandR(alt as Float, lat as Float) as Float {
        var up = alt / Lib.SunPath.top(lat);
        up = (up < 0.0) ? 0.0 : ((up > 1.0) ? 1.0 : up);
        return (RIM - up * BAND).toFloat();
    }

    // A bearing at r from the middle, north up
    function onMapX(r as Float, az as Float) as Float {
        return (0.5 + r * Math.sin(Math.toRadians(az))).toFloat();
    }

    function onMapY(r as Float, az as Float) as Float {
        return (0.5 - r * Math.cos(Math.toRadians(az))).toFloat();
    }

    // The chevron's bearing: CHEVRON_TURN behind the Sun, which is at az now
    // and at `later` in two minutes
    function chevronAz(az as Float, later as Float) as Float {
        var turn = Lib.Solar.norm360(later - az + 180.0) - 180.0;
        return (turn >= 0.0) ? az - CHEVRON_TURN : az + CHEVRON_TURN;
    }

    // Amber by day, to orange under 12 degrees and red-orange on the horizon
    function sunColour(alt as Float) as Number {
        if (alt > Lib.SunPath.LOW_SUN) {
            return AMBER;
        }
        var up = (alt > 0.0) ? alt : 0.0;
        return 0xFF0028 | ((96 + 80 * up / Lib.SunPath.LOW_SUN).toNumber() << 8);
    }

    // The Moon's lit part round (cx, cy), r in radius, in pixels: the limb,
    // then the terminator back, turned so the limb points `tilt` degrees
    // clockwise of straight up. Null when it is too thin to draw.
    // (Ridge's Scene.moon, with fewer steps for a smaller Moon.)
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

    // The Sun's label as a count (the default, the owner 2026-11-26: "the
    // sunset time requires users to do the math"): how long until its next
    // rising or setting, `secs` from now, in whole minutes rounded down so it
    // never says 0M early ("6H 11M", "42M"), NOW in the last. The label is
    // only the number: a rising or setting sun (Lib.Icons.sun) beside it says
    // which, never the words (the owner, 2026-11-29)
    function countdown(secs as Number) as String {
        return (secs < 60) ? "NOW" : span(secs);
    }

    // The sun icon beside the label: its size, a share of the label's em,
    // the digits' cap height (Lib.Icons.sun is `s` tall, its arrow's tip to its
    // horizon's foot; the capitals are 0.73 em), and the gap between them.
    // designs/gen_terrain.py's MAP_EMS cuts the land's break to these
    const SUN_ICON = 0.75;
    const SUN_LIFT = 0.14;       // the capitals' middle above the label's: its words are centred on their line, not their capitals
    const SUN_GAP = 0.016;

    // A span in hours and minutes, rounded down: "6H 11M", "1H 0M", "42M"
    function span(secs as Number) as String {
        var m = secs / 60;
        return (m >= 60) ? (m / 60) + "H " + (m % 60) + "M" : m + "M";
    }
}
