import Toybox.Lang;
import Toybox.Math;

// The light in the water, which the tests hold to the preview
// (designs/preview_fathom.py has the same names and numbers): what lights it,
// where it comes in, the angle the water bends it to, and how deep it reaches.
// Fractions of the screen's width; angles in degrees.
module Water {

    const INDEX = 1.333;         // water's refractive index
    const ENTRY = 0.30;          // where the light comes in: 0.5 + this much of the sky's x
    const LIGHT = 0.55;          // the shafts' light, of the light's strength
    const REACH_LEAST = 0.10;    // how deep the light reaches to 1/e: this at the horizon,
    const REACH_MORE = 0.55;     // and this much more by the sine of its height
    const MOONLIGHT = 0x96ACD6;

    // What lights the water: [colour, strength 0 to 1, altitude, x across
    // the sky (-1 the left edge, 1 the right), bearing from the way the
    // picture faces, is the Moon], or null. The Sun while it is up (amber,
    // orange under 12 degrees, its strength 0.25 at -6 degrees rising to 1 at
    // 12, as the sketch's light()); once it is down nothing (the afterglow's
    // glint is the view's); at night the Moon while it is up, blue-grey, as
    // strong as it is lit.
    function light(sun as Lib.SunNow, moon as Lib.MoonNow?, lat as Float) as Array? {
        if (sun.alt > Lib.SunPath.TWILIGHT) {
            if (sun.alt <= Lib.Solar.RISE_SET) {
                return null;
            }
            var k = (sun.alt - Lib.SunPath.TWILIGHT) / (Lib.SunPath.LOW_SUN - Lib.SunPath.TWILIGHT);
            k = (k > 1.0) ? 1.0 : k;
            return [Scene.sunColour(sun.alt), (0.25 + 0.75 * k).toFloat(), sun.alt, sun.x,
                    (sun.x * Lib.SunPath.span(lat)).toFloat(), false];
        }
        if (moon == null || moon.alt <= 0.0) {
            return null;
        }
        var x = Lib.SunPath.across(moon.az, lat, sun.north);
        return [MOONLIGHT, (0.15 + 0.45 * moon.lit).toFloat(), moon.alt, x, (x * Lib.SunPath.span(lat)).toFloat(), true];
    }

    // The light's angle from straight down under the surface: sin(it) =
    // cos(altitude) / 1.333, so never more than 48.6 degrees
    function bend(alt as Float) as Float {
        var a = (alt > 0.0) ? alt : 0.0;
        return Math.toDegrees(Math.asin(Math.cos(Math.toRadians(a)) / INDEX)).toFloat();
    }

    // How far across the screen a shaft goes for each of its depth, away
    // from the side the light is on (rel: its bearing from the way the
    // picture faces; negative is the left)
    function lean(alt as Float, rel as Float) as Float {
        return (-Math.tan(Math.toRadians(bend(alt))) * Math.sin(Math.toRadians(rel))).toFloat();
    }

    // The depth the light falls to 1/e in: the higher it stands, the deeper
    function reach(alt as Float) as Float {
        var a = (alt > 0.0) ? alt : 0.0;
        return (REACH_LEAST + REACH_MORE * Math.sin(Math.toRadians(a))).toFloat();
    }

    // Where the light comes in, across the screen
    function entry(x as Float) as Float {
        var c = (x < -1.0) ? -1.0 : ((x > 1.0) ? 1.0 : x);
        return (0.5 + c * ENTRY).toFloat();
    }

    // The lean in whole degrees from straight down, the step the scene is
    // painted again at
    function degrees(lean as Float) as Number {
        return Math.round(Math.toDegrees(Math.atan(lean))).toNumber();
    }
}
