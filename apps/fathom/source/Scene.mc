import Toybox.Graphics;
import Toybox.Lang;

// Where Fathom puts things, as arithmetic the tests can hold to the preview
// (designs/preview_fathom.py has the same names and numbers). The colours of
// the Sun's light, the chevron, the afterglow and the label are Ridge's, so
// the faces are plainly one series. Fractions of the screen's width unless a
// function says pixels.
module Scene {

    const SURFACE = 0.215;       // the surface's mean line: where the shafts begin
    const STEP_FLOOR = 0.72;     // the water's last step's top (gen_terrain.FATHOM_STEP_FLOOR)
    const WATER_LIGHT = 0x147896;   // the water under the surface: the set's surface colour this share of the way to it
    const WATER_SHARE = 0.35;
    const WATER_DEEP = 0x00060E;    // and at the floor
    const LIGHT_IN_WATER = 0.8;  // the light's share added to the water it falls through
    const CREST_W = 0.030;       // a crest's highlight: half its width and height
    const CREST_H = 0.004;
    const TIME_Y = 0.455;        // the numerals' ink centre, in the middle of the water
    const EDGE = 0.0066;         // the black edge round them
    // the surface's and the floor's pens are the generator's (gen_terrain.FATHOM_PENS: their shapes are data)
    const CHEVRON = 0.022;       // half its width
    const CHEVRON_Y = 0.170;     // its centre: above the surface, over the glint
    const BAND = 0.45;           // the light goes BAND_LEVELS' count of these, times its reach, deep
    // (BAND_LEVELS: the brightness of eight such bands, e^-(j + 0.5) * BAND); the bands drawn end
    // where the steps of water do, this many a step, each as bright as the light at its middle
    const STEP_BANDS = [2, 2, 1, 1] as Array<Number>;
    const BAND_LEVELS = [0.7985, 0.5092, 0.3247, 0.2070, 0.1320, 0.0842, 0.0537, 0.0342] as Array<Float>;
    const ROW_Y = 0.855;         // the readings' row and line (Lib.Readings' own, before its layout)
    const LABEL_Y = 0.880;
    const LABEL_EM = 0.064;      // a hold's look name; the readings' line: 34 px of font at 454
    const READ_EM = 0.058;       // the Sun's count
    // Words sized for the wrist: the ems above on the fēnix 8, grown on a
    // smaller screen and for the wearer's text size (Lib.Size.grow) to no
    // more than this (the line's and the look name's, Lib.Readings.LINE_MOST)
    const READ_MOST = 0.080;
    const COUNT_MARGIN = 0.02;   // the count kept this far inside the round screen at its top: at the fēnix 8's
                                 // pixels if grown it would not be, and moved in if even then it would not be
    const COUNT_Y = 0.170;       // its centre line: the chevron's, over the surface
    const COUNT_X = 0.190;       // its middle: this far from the screen's, on the side of the Sun's next rising or setting
    const COUNT_CLEAR = 0.030;   // and this clear of the chevron, or it stands on the other side
    const ICON = 0.70;           // the count's small sun, in its em: as tall as the digits draw (Lib.Icons.sun is `s`
    const ICON_LIFT = 0.02;      // tall, its arrow's tip to its horizon's foot), and lifted to their rows (measured at 360 to 454)
    const ICON_GAP = 0.25;       // between it and the count
    const SHIFT = 0.005;         // standby's minute shift, a step

    const AMBER = 0xFFB03C;
    const CHEVRON_INK = 0xFFC46E;
    const GLOW = 0xFF6028;       // the afterglow: a glint where the Sun went down
    const GLINT_GLOW = 0.75;     // at its brightest, of that colour: Ridge's afterglow at its peak
    const STANDBY_INK = 0.82;    // standby: the set's time, near line and surface, dimmed
    const STANDBY_LAND = 0.63;
    const STANDBY_SURFACE = 0.45;

    // Amber by day, to orange under 12 degrees and red-orange on the horizon
    function sunColour(alt as Float) as Number {
        if (alt > Lib.SunPath.LOW_SUN) {
            return AMBER;
        }
        var up = (alt > 0.0) ? alt : 0.0;
        return 0xFF0028 | ((96 + 80 * up / Lib.SunPath.LOW_SUN).toNumber() << 8);
    }

    // How strong the afterglow is with the Sun at alt: all of it on the
    // horizon, none at the end of civil twilight
    function glow(alt as Float) as Float {
        var g = 1.0 - (alt - Lib.Solar.RISE_SET) / (Lib.SunPath.TWILIGHT - Lib.Solar.RISE_SET);
        return ((g < 0.0) ? 0.0 : ((g > 1.0) ? 1.0 : g)).toFloat();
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
