import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

// Run No Evil tests for Lib.MoonPath (Ridge is the first face to link
// :moonpath). The phases' times are the almanac's for December 2026 (UTC);
// the places' values are printed by designs/terrain/sky.py.

(:test)
module MoonPathCheck {

    // how far a phase is from the one wanted, in hours of the month
    function hoursOff(phase as Float, want as Float) as Float {
        var d = phase - want + 0.5;
        d = d - Math.floor(d).toFloat() - 0.5;
        return (d * 29.53 * 24.0).abs();
    }

    // MoonPath.at as it was before 2026-12-10: the Moon worked out for its
    // place, again for its phase, and the Sun again for the limb's lean
    function before(lat as Float, lon as Float, unix as Number) as Lib.MoonNow {
        var n = new Lib.MoonNow();
        var m = Lib.Sky.moon(unix);
        var p = Lib.Sky.altAz(m[0], m[1], lat, Lib.Sky.lst(unix, lon));
        n.alt = p[0] - Lib.MoonPath.PARALLAX * Lib.Sky.cosDeg(p[0]).toFloat();
        n.az = p[1];
        n.phase = Lib.MoonPath.phase(unix);
        n.lit = ((1.0 - Math.cos(2.0 * Math.PI * n.phase)) / 2.0).toFloat();
        var sun = Lib.Solar.altAz(lat, lon, unix);
        var a1 = Math.toRadians(n.alt);
        var a2 = Math.toRadians(sun[0]);
        var dz = Math.toRadians(sun[1] - n.az);
        n.tilt = Math.toDegrees(Math.atan2(Math.cos(a2) * Math.sin(dz),
            Math.sin(a2) * Math.cos(a1) - Math.cos(a2) * Math.sin(a1) * Math.cos(dz))).toFloat();
        return n;
    }
}

// The four phases of December 2026, each within an hour of the almanac
(:test)
function testMoonPathPhases(logger as Logger) as Boolean {
    var moons = [[1796777520, 0.0, "new, 9th 00:52"], [1797486180, 0.25, "first quarter, 17th 05:43"],
                 [1798075680, 0.5, "full, 24th 01:28"], [1798657140, 0.75, "last quarter, 30th 18:59"]];
    for (var i = 0; i < moons.size(); i++) {
        var phase = Lib.MoonPath.phase(moons[i][0] as Number);
        var off = MoonPathCheck.hoursOff(phase, moons[i][1] as Float);
        logger.debug(moons[i][2] + ": " + phase + ", " + off.format("%.2f") + " h off");
        Test.assertMessage(off < 1.0, moons[i][2] + " is " + off.format("%.2f") + " h off");
    }
    return true;
}

// Where it stands, how much is lit and which way the limb leans
(:test)
function testMoonPathPlaces(logger as Logger) as Boolean {
    // 39.1 N 77.6 W, 15 December 2026, 21:05 at UTC-5: a fat crescent in the west-south-west
    var m = Lib.MoonPath.at(39.1, -77.6, 1797386700);
    logger.debug("alt " + m.alt + " az " + m.az + " phase " + m.phase + " lit " + m.lit + " tilt " + m.tilt);
    Test.assertMessage((m.alt - 20.13).abs() < 0.3 && (m.az - 242.88).abs() < 0.3, "20 up at 243");
    Test.assertMessage((m.phase - 0.2132).abs() < 0.002 && (m.lit - 0.385).abs() < 0.01, "waxing, 39 % lit");
    Test.assertMessage((m.tilt - 156.5).abs() < 1.0, "the limb points down and to the right, after the Sun");
    // Cape Town, 20 December, 21:00 at UTC+2: gibbous in the north, lit from the left
    m = Lib.MoonPath.at(-33.9, 18.4, 1797793200);
    Test.assertMessage((m.alt - 34.37).abs() < 0.3 && (m.az - 7.33).abs() < 0.3 && (m.lit - 0.849).abs() < 0.01, "34 up in the north, 85 % lit");
    Test.assertMessage((m.tilt + 71.1).abs() < 1.0, "the limb points left: " + m.tilt);
    // 39.1 N, 27 December, 22:30: waning, rising in the east
    m = Lib.MoonPath.at(39.1, -77.6, 1798428600);
    Test.assertMessage(m.phase > 0.5 && (m.lit - 0.774).abs() < 0.01 && (m.alt - 10.28).abs() < 0.3 && (m.az - 86.94).abs() < 0.3, "waning, 77 % lit, low in the east");
    Test.assertMessage((m.tilt + 163.7).abs() < 1.0, "the limb points down and to the left: " + m.tilt);
    return true;
}

// MoonPath.seen (the Moon worked out once, the Sun taken from
// Lib.SunPath.at) gives what MoonPath.at gave when it worked the Moon out
// twice and the Sun again, to the bit: the old working is kept above, and
// both are compared every 97 minutes across five weeks at four places
(:test)
function testMoonPathSeenAsBefore(logger as Logger) as Boolean {
    var places = [[39.1, -77.6], [-33.9, 18.4], [69.6, 18.9], [1.3, 103.8]];
    var bad = 0;
    var n = 0;
    for (var k = 0; k < places.size(); k++) {
        var lat = (places[k][0] as Float).toFloat();
        var lon = (places[k][1] as Float).toFloat();
        for (var t = 1796083200; t < 1796083200 + 35 * 86400; t += 97 * 60) {
            var s = Lib.SunPath.at(lat, lon, t, t - (t % 86400));
            var now = Lib.MoonPath.seen(lat, lon, t, s.alt, s.az);
            var was = MoonPathCheck.before(lat, lon, t);
            n++;
            if (now.alt != was.alt || now.az != was.az || now.phase != was.phase || now.lit != was.lit || now.tilt != was.tilt) {
                bad++;
                logger.debug("differs at " + t + " (" + lat + ", " + lon + "): tilt " + now.tilt + " against " + was.tilt);
            }
        }
    }
    Lib.SunPath._day = -1;
    logger.debug(n + " moments compared");
    Test.assertMessage(bad == 0, bad + " of " + n + " moments differ");
    return true;
}
