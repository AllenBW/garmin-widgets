import Toybox.Lang;
import Toybox.Math;

module Lib {

    // The Moon at one moment, as a face draws it
    (:moonpath)
    class MoonNow {
        var alt as Float = 0.0;     // degrees above the horizon, as seen from the ground
        var az as Float = 0.0;      // degrees clockwise from true north
        var phase as Float = 0.0;   // 0 new, 0.25 first quarter, 0.5 full, 0.75 last quarter
        var lit as Float = 0.0;     // the share of the disc that is lit, 0 to 1
        var tilt as Float = 0.0;    // where the lit limb points: degrees from straight up, towards growing bearing

        function initialize() {
        }
    }

    // The Moon where it really is and as it really looks, for faces that
    // draw it in the sky: its actual phase, from how far round the sky it
    // stands from the Sun (Lib.Moon.phaseAt gets the same from a short
    // series, for faces that do not link :sky), and the lean of its
    // lit limb, which points at the Sun. Pure arithmetic on Lib.Sky and
    // Lib.Solar (link :sky and :solar too); designs/terrain/sky.py is the
    // same in Python.
    (:moonpath)
    module MoonPath {

        const PARALLAX = 0.95;      // degrees the Moon stands lower on the horizon than from the Earth's centre

        // The Moon's actual phase at a Unix time
        function phase(unix as Number) as Float {
            return phaseOf(unix, Sky.moon(unix));
        }

        // The same, the Moon's place at that time (Sky.moon) already worked out
        function phaseOf(unix as Number, m as [Float, Float]) as Float {
            var d = Sky.daysSince2000(unix);
            var ecl = 23.4393d - 3.563e-7d * d;
            // the Moon's ecliptic longitude, back from its right ascension and declination
            var lon = Math.toDegrees(Math.atan2(
                Sky.sinDeg(m[0]) * Sky.cosDeg(ecl) + Math.tan(Math.toRadians(m[1])) * Sky.sinDeg(ecl), Sky.cosDeg(m[0])));
            var s = Sky.sunEcliptic(d);
            var sun = Math.toDegrees(Math.atan2(s[1], s[0]));
            return (Sky.norm360(lon - sun) / 360.0d).toFloat();
        }

        // Everything about the Moon at a Unix time, seen from a place
        function at(lat as Float, lon as Float, unix as Number) as MoonNow {
            var sun = Solar.altAz(lat, lon, unix);
            return seen(lat, lon, unix, sun[0], sun[1]);
        }

        // The same where the Sun's altitude and bearing at that time and
        // place are already worked out (Lib.SunPath.at's alt and az, from
        // the same Solar.altAz): the Moon's place is worked out once, for its
        // position and its phase alike, and the Sun's not again. A night's
        // start paid for both twice (2026-12-10).
        function seen(lat as Float, lon as Float, unix as Number, sunAlt as Float, sunAz as Float) as MoonNow {
            var n = new MoonNow();
            var m = Sky.moon(unix);
            var p = Sky.altAz(m[0], m[1], lat, Sky.lst(unix, lon));
            n.alt = p[0] - PARALLAX * Sky.cosDeg(p[0]).toFloat();
            n.az = p[1];
            n.phase = phaseOf(unix, m);
            n.lit = ((1.0 - Math.cos(2.0 * Math.PI * n.phase)) / 2.0).toFloat();
            var sun = [sunAlt, sunAz] as [Float, Float];
            var a1 = Math.toRadians(n.alt);
            var a2 = Math.toRadians(sun[0]);
            var dz = Math.toRadians(sun[1] - n.az);
            n.tilt = Math.toDegrees(Math.atan2(Math.cos(a2) * Math.sin(dz),
                Math.sin(a2) * Math.cos(a1) - Math.cos(a2) * Math.sin(a1) * Math.cos(dz))).toFloat();
            return n;
        }
    }
}
