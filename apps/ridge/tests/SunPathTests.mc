import Toybox.Lang;
import Toybox.Test;

// Run No Evil tests for Lib.SunPath (Ridge is the first face to link
// :sunpath). Every reference value is printed by
// designs/terrain/sky.py, the same arithmetic in Python, whose Sun agrees
// with the sketches' independent one to a tenth of a degree.

(:test)
module SunPathCheck {

    const DEC15 = 1797310800;    // 39.1 N 77.6 W, 15 December 2026, 00:00 at UTC-5
    const LAT = 39.1;
    const LON = -77.6;

    function near(a as Float, b as Float, by as Float) as Boolean {
        return (a - b).abs() < by;
    }

    function at(h as Number, m as Number) as Lib.SunNow {
        return Lib.SunPath.at(LAT, LON, DEC15 + h * 3600 + m * 60, DEC15);
    }
}

// The sample moment and the frame it is drawn in
(:test)
function testSunPathSample(logger as Logger) as Boolean {
    var s = SunPathCheck.at(10, 37);
    logger.debug("10:37 alt " + s.alt + " az " + s.az + " x " + s.x + " y " + s.y);
    Test.assertMessage(SunPathCheck.near(s.alt, 24.26, 0.2) && SunPathCheck.near(s.az, 157.67, 0.2), "10:37: 24.3 up at 158");
    Test.assertMessage(SunPathCheck.near(Lib.SunPath.top(39.1), 74.34, 0.01), "the top of the sky at 39.1 N is 74.3");
    Test.assertMessage(SunPathCheck.near(Lib.SunPath.span(39.1), 124.84, 0.05), "the sky is 124.8 either side of south");
    Test.assertMessage(SunPathCheck.near(s.x, -0.179, 0.005) && SunPathCheck.near(s.y, 0.326, 0.005), "left of noon, a third of the way up");
    Test.assertMessage(!s.north && s.climbing && s.phase == Lib.SunPath.DAY, "facing south, climbing, day");
    var next = s.next;
    Test.assertMessage(!s.nextIsRise && next != null && (next - 1797371325).abs() < 90, "sets 16:48");
    return true;
}

// Rise, climb, noon, sink, set, twilight, night through a December day
(:test)
function testSunPathDay(logger as Logger) as Boolean {
    var s = SunPathCheck.at(0, 30);
    var next = s.next;
    Test.assertMessage(s.phase == Lib.SunPath.NIGHT && s.nextIsRise && next != null && (next - 1797337346).abs() < 90, "00:30: night, rises 07:22");
    s = SunPathCheck.at(7, 25);
    Test.assertMessage(s.phase == Lib.SunPath.LOW && s.climbing && SunPathCheck.near(s.alt, -0.40, 0.2) && !s.nextIsRise, "07:25: the limb is up, climbing, next is the sunset");
    Test.assertMessage(SunPathCheck.near(s.x, -0.479, 0.005) && s.y.abs() < 0.01, "it rises on the left, on the horizon");
    s = SunPathCheck.at(12, 0);
    Test.assertMessage(s.phase == Lib.SunPath.DAY && SunPathCheck.near(s.alt, 27.60, 0.2) && SunPathCheck.near(s.y, 0.371, 0.005), "12:00: December's noon is 37 % of the sky");
    s = SunPathCheck.at(15, 20);
    Test.assertMessage(s.phase == Lib.SunPath.DAY && !s.climbing && SunPathCheck.near(s.x, 0.360, 0.005), "15:20: sinking on the right");
    s = SunPathCheck.at(16, 40);
    Test.assertMessage(s.phase == Lib.SunPath.LOW && !s.climbing && !s.nextIsRise, "16:40: low, and still to set");
    s = SunPathCheck.at(17, 5);
    next = s.next;
    Test.assertMessage(s.phase == Lib.SunPath.GLOW && SunPathCheck.near(s.alt, -3.60, 0.2), "17:05: the afterglow");
    Test.assertMessage(s.nextIsRise && next != null && (next - 1797423786).abs() < 90, "then tomorrow's sunrise, 07:23");
    s = SunPathCheck.at(21, 5);
    Test.assertMessage(s.phase == Lib.SunPath.NIGHT && s.nextIsRise, "21:05: night");
    return true;
}

// The chevron turns at solar noon (12:05:40 here), not at 12:00
(:test)
function testSunPathNoon(logger as Logger) as Boolean {
    var noon = 1797354340;
    Test.assertMessage(Lib.SunPath.at(SunPathCheck.LAT, SunPathCheck.LON, noon - 300, SunPathCheck.DEC15).climbing, "five minutes before solar noon: climbing");
    Test.assertMessage(!Lib.SunPath.at(SunPathCheck.LAT, SunPathCheck.LON, noon + 300, SunPathCheck.DEC15).climbing, "five minutes after: sinking");
    Test.assertMessage(SunPathCheck.at(12, 0).climbing, "still climbing at clock noon");
    return true;
}

// The southern hemisphere faces north: east on the right
(:test)
function testSunPathSouth(logger as Logger) as Boolean {
    var day = 1797285600;   // Cape Town, 15 December 2026, 00:00 at UTC+2
    var s = Lib.SunPath.at(-33.9, 18.4, day + 7 * 3600 + 25 * 60, day);
    logger.debug("Cape Town 07:25 az " + s.az + " x " + s.x);
    Test.assertMessage(s.north && s.climbing && SunPathCheck.near(s.az, 104.36, 0.3) && SunPathCheck.near(s.x, 0.851, 0.01), "the morning Sun is in the east, on the right");
    s = Lib.SunPath.at(-33.9, 18.4, day + 17 * 3600 + 5 * 60, day);
    Test.assertMessage(!s.climbing && SunPathCheck.near(s.x, -0.800, 0.01) && SunPathCheck.near(s.y, 0.404, 0.01), "the evening Sun on the left");
    Test.assertMessage(SunPathCheck.near(Lib.SunPath.top(-33.9), 79.54, 0.01), "the top of the sky at 33.9 S");
    return true;
}

// Inside the tropics the picture faces the Sun's noon, whichever side that is
(:test)
function testSunPathTropics(logger as Logger) as Boolean {
    var june = 1781971200;       // Singapore, 21 June 2026, 00:00 at UTC+8
    var december = 1797264000;   // 15 December 2026
    Test.assertMessage(Lib.SunPath.facesNorth(1.3, june) && !Lib.SunPath.facesNorth(1.3, december), "north in June, south in December");
    Test.assertMessage(Lib.SunPath.top(1.3) == 90.0, "the Sun can stand overhead");
    var s = Lib.SunPath.at(1.3, 103.8, june + 12 * 3600, june);
    Test.assertMessage(SunPathCheck.near(s.az, 34.82, 0.3) && SunPathCheck.near(s.x, 0.296, 0.01) && SunPathCheck.near(s.y, 0.696, 0.01), "June's late morning: north-east, right of the middle");
    s = Lib.SunPath.at(1.3, 103.8, december + 12 * 3600, december);
    Test.assertMessage(SunPathCheck.near(s.az, 150.28, 0.3) && SunPathCheck.near(s.x, -0.253, 0.01), "December's: south-east, left of the middle");
    // the Sun stays inside the frame while it is up, either way (it rises at 07:00 and sets at 19:12)
    var path = Lib.SunPath.path(1.3, 103.8, june + 27000, june + 68400, 24, true);
    Test.assertEqualMessage(path.size(), 25, "24 steps are 25 points");
    for (var i = 0; i < path.size(); i++) {
        Test.assertMessage(path[i][0].abs() <= 1.0 && path[i][1] >= 0.0 && path[i][1] <= 1.0, "point " + i + " in the frame: " + path[i]);
    }
    return true;
}

// Polar day and night: the Sun is placed, and there is no next event
(:test)
function testSunPathPolar(logger as Logger) as Boolean {
    var june = 1781996400;       // Tromso, 21 June 2026, 00:00 at UTC+1
    Test.assertMessage(Lib.SunPath.span(69.6) == 180.0, "the sky goes all the way round");
    var s = Lib.SunPath.at(69.6, 19.0, june + 1800, june);
    Test.assertMessage(s.next == null && s.phase == Lib.SunPath.LOW && SunPathCheck.near(s.alt, 3.38, 0.3) && SunPathCheck.near(s.x, -0.944, 0.01), "the midnight Sun: up, in the north, at the edge");
    var december = 1797289200;
    s = Lib.SunPath.at(69.6, 19.0, december + 12 * 3600, december);
    Test.assertMessage(s.next == null && s.phase == Lib.SunPath.GLOW && SunPathCheck.near(s.alt, -2.95, 0.3), "polar night: noon is a glow in the south");
    var march = 1773961200;
    s = Lib.SunPath.at(69.6, 19.0, march + 12 * 3600, march);
    var next = s.next;
    Test.assertMessage(!s.nextIsRise && next != null && (next - 1774026081).abs() < 90, "at the equinox it sets, 18:01");
    return true;
}
