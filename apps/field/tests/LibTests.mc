import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;

// Run No Evil tests for the Lib barrel: scripts/test.sh field [device].
// Everything annotated (:test) is left out of normal builds.

(:test)
function testSunDialDegrees(logger as Logger) as Boolean {
    // Noon at the top (0), midnight at the bottom (180), 6:00 on the left
    Test.assertEqualMessage(Lib.Sun.dialDegrees(0), 180.0, "midnight");
    Test.assertEqualMessage(Lib.Sun.dialDegrees(12 * 3600), 0.0, "noon");
    Test.assertEqualMessage(Lib.Sun.dialDegrees(6 * 3600), 270.0, "06:00");
    Test.assertEqualMessage(Lib.Sun.dialDegrees(18 * 3600), 90.0, "18:00");
    var late = Lib.Sun.dialDegrees(23 * 3600 + 59 * 60);
    Test.assertMessage(late >= 0.0 && late < 360.0, "always 0..360");
    return true;
}

(:test)
function testSunNext(logger as Logger) as Boolean {
    var clock = System.getClockTime();
    var now = clock.hour * 3600 + clock.min * 60;
    // Make sunrise an hour ago and sunset an hour ahead, clamped to the day
    var rise = (now > 3600) ? now - 3600 : 0;
    var set = (now < 86400 - 3600) ? now + 3600 : 86399;
    if (rise < now && now < set) {
        var next = Lib.Sun.next([rise, set]);
        Test.assertMessage(next != null && !next[0] && next[1] == set, "daytime: next is sunset");
    }
    var before = Lib.Sun.next([set, 86399]);        // "sunrise" still ahead
    Test.assertMessage(before != null && before[0] && before[1] == set, "before sunrise: next is sunrise");
    if (now > 1) {
        var after = Lib.Sun.next([0, 1]);            // both passed: tomorrow's sunrise
        Test.assertMessage(after != null && after[0] && after[1] == 0, "after sunset: sunrise again");
    }
    Test.assertMessage(Lib.Sun.next([null, null]) == null, "no data: null");
    var onlySet = Lib.Sun.next([null, set]);
    Test.assertMessage(onlySet != null && !onlySet[0], "sunset only");
    return true;
}

// Every new and full moon of 2026, as the US Naval Observatory's almanac has
// them (aa.usno.navy.mil/api/moon/phases/year?year=2026, UTC to the minute),
// the four eclipses among them (the annular of 17 February, the total lunar
// of 3 March, the total solar of 12 August, the partial lunar of 28 August):
// each within a quarter of an hour (designs/terrain/sky.py's lib_moon_phase
// is at most 7.5 minutes out). Counting mean months was up to 22 hours out.
(:test)
function testMoonPhaseAlmanac(logger as Logger) as Boolean {
    var moons = [[1767434580, 0.5], [1768765920, 0.0], [1769983740, 0.5], [1771329660, 0.0], [1772537880, 0.5],
                 [1773883380, 0.0], [1775095920, 0.5], [1776426720, 0.0], [1777656180, 0.5], [1778961660, 0.0],
                 [1780217100, 0.5], [1781492040, 0.0], [1782777360, 0.5], [1784022180, 0.0], [1785335760, 0.5],
                 [1786556220, 0.0], [1787890680, 0.5], [1789097220, 0.0], [1790441340, 0.5], [1791647400, 0.0],
                 [1792987920, 0.5], [1794207720, 0.0], [1795531980, 0.5], [1796777520, 0.0], [1798075680, 0.5]];
    var worst = 0.0;
    for (var i = 0; i < moons.size(); i++) {
        var d = Lib.Moon.phaseAt(moons[i][0] as Number) - (moons[i][1] as Float) + 0.5;
        var minutes = ((d - Math.floor(d).toFloat() - 0.5) * 29.530589 * 1440.0).abs();
        Test.assertMessage(minutes < 15.0, moons[i][0] + " is " + minutes.format("%.1f") + " min off");
        worst = (minutes > worst) ? minutes : worst;
    }
    logger.debug("2026's new and full moons: at most " + worst.format("%.1f") + " min off");
    return true;
}

// The share lit at five moments of 2026 against JPL Horizons' geocentric
// illuminated fraction (ssd.jpl.nasa.gov/api/horizons.api, the Moon, 301,
// from the Earth's centre, quantity 10): within half a percentage point
(:test)
function testMoonLit(logger as Logger) as Boolean {
    var when = [[1769104800, 15.64, "22 Jan 18:00"], [1773057600, 67.73, "9 Mar 12:00"],
                [1784527200, 38.00, "20 Jul 06:00"], [1790899200, 67.67, "2 Oct 00:00"],
                [1796240280, 33.75, "2 Dec 19:38"]];
    for (var i = 0; i < when.size(); i++) {
        var lit = 100.0 * Lib.Moon.illumination(Lib.Moon.phaseAt(when[i][0] as Number));
        logger.debug(when[i][2] + ": " + lit.format("%.2f") + " % lit, Horizons " + when[i][1]);
        Test.assertMessage((lit - (when[i][1] as Float)).abs() < 0.5, when[i][2] + ": " + lit.format("%.2f") + " % lit");
    }
    // and their names (the mean month called 2 October waning gibbous)
    Test.assertEqualMessage(Lib.Moon.name(Lib.Moon.phaseAt(1769104800)), "Waxing crescent", "22 January");
    Test.assertEqualMessage(Lib.Moon.name(Lib.Moon.phaseAt(1784527200)), "First quarter", "20 July");
    Test.assertEqualMessage(Lib.Moon.name(Lib.Moon.phaseAt(1790899200)), "Last quarter", "2 October");
    return true;
}

(:test)
function testMoonPhase(logger as Logger) as Boolean {
    var today = Lib.Moon.phase();
    Test.assertMessage(today >= 0.0 && today < 1.0, "phase in 0..1");
    logger.debug("phase now " + today + ", lit " + Lib.Moon.illumination(today));

    Test.assertMessage(Lib.Moon.illumination(0.0) < 0.001, "new: dark");
    Test.assertMessage((Lib.Moon.illumination(0.5) - 1.0).abs() < 0.001, "full: lit");
    Test.assertMessage((Lib.Moon.illumination(0.25) - 0.5).abs() < 0.001, "quarter: half");

    Test.assertEqualMessage(Lib.Moon.name(0.0), "New moon", "new");
    Test.assertEqualMessage(Lib.Moon.name(0.97), "New moon", "almost new again");
    Test.assertEqualMessage(Lib.Moon.name(0.1), "Waxing crescent", "waxing crescent");
    Test.assertEqualMessage(Lib.Moon.name(0.24), "First quarter", "first quarter");
    Test.assertEqualMessage(Lib.Moon.name(0.35), "Waxing gibbous", "waxing gibbous");
    Test.assertEqualMessage(Lib.Moon.name(0.5), "Full moon", "full");
    Test.assertEqualMessage(Lib.Moon.name(0.65), "Waning gibbous", "waning gibbous");
    Test.assertEqualMessage(Lib.Moon.name(0.76), "Last quarter", "last quarter");
    Test.assertEqualMessage(Lib.Moon.name(0.9), "Waning crescent", "waning crescent");
    return true;
}

(:test)
function testArcs(logger as Logger) as Boolean {
    // Clockwise from 12 -> counter-clockwise from 3
    Test.assertEqualMessage(Lib.Arcs.toDc(0), 90, "12 o'clock");
    Test.assertEqualMessage(Lib.Arcs.toDc(90), 0, "3 o'clock");
    Test.assertEqualMessage(Lib.Arcs.toDc(180), 270, "6 o'clock");
    Test.assertEqualMessage(Lib.Arcs.toDc(270), 180, "9 o'clock");
    Test.assertEqualMessage(Lib.Arcs.toDc(450), 0, "wraps");
    Test.assertEqualMessage(Lib.Arcs.toDc(-90), 180, "negative wraps");

    var top = Lib.Arcs.point(100, 100, 50, 0);
    Test.assertMessage((top[0] - 100.0).abs() < 0.01 && (top[1] - 50.0).abs() < 0.01, "point at 12: " + top);
    var right = Lib.Arcs.point(100, 100, 50, 90);
    Test.assertMessage((right[0] - 150.0).abs() < 0.01 && (right[1] - 100.0).abs() < 0.01, "point at 3: " + right);
    var bottom = Lib.Arcs.point(100, 100, 50, 180);
    Test.assertMessage((bottom[0] - 100.0).abs() < 0.01 && (bottom[1] - 150.0).abs() < 0.01, "point at 6: " + bottom);
    return true;
}

(:test)
function testAodOffsets(logger as Logger) as Boolean {
    var step = 12;
    Test.assertMessage(Lib.Aod.offset(12, step)[0] == 0 && Lib.Aod.offset(12, step)[1] == 0, "minute 12 is the centre");
    // 25 distinct cells, every one within ±2 steps
    var seen = {} as Dictionary<Number, Boolean>;
    for (var m = 0; m < 60; m++) {
        var off = Lib.Aod.offset(m, step);
        Test.assertMessage(off[0].abs() <= 2 * step && off[1].abs() <= 2 * step, "offset in range at minute " + m);
        Test.assertMessage(off[0] % step == 0 && off[1] % step == 0, "whole steps");
        seen.put((off[0] / step + 2) * 5 + (off[1] / step + 2), true);
    }
    Test.assertEqualMessage(seen.size(), 25, "all 25 cells visited in an hour");
    for (var m = 0; m < 60; m++) {
        var a = Lib.Aod.offset(m, step);
        var b = Lib.Aod.offset(m + 1, step);
        Test.assertMessage(a[0] != b[0] && a[1] != b[1], "both axes move at minute " + m);
    }

    Test.assertEqualMessage(Lib.Aod.dim(0xFFB020), 0x3F2C08, "quarter brightness");
    Test.assertEqualMessage(Lib.Aod.dim(0xFFFFFF), 0x3F3F3F, "white dims to 25 %");
    Test.assertEqualMessage(Lib.Aod.dim(0x000000), 0, "black stays black");
    Test.assertMessage(Lib.Aod.required(), "fenix 8 screens need burn-in protection");
    return true;
}

(:test)
function testFmt(logger as Logger) as Boolean {
    Test.assertEqualMessage(Lib.Fmt.thousands(0), "0", "zero");
    Test.assertEqualMessage(Lib.Fmt.thousands(999), "999", "no separator");
    Test.assertEqualMessage(Lib.Fmt.thousands(1000), "1,000", "one separator");
    Test.assertEqualMessage(Lib.Fmt.thousands(8412), "8,412", "steps");
    Test.assertEqualMessage(Lib.Fmt.thousands(1234567), "1,234,567", "two separators");
    Test.assertEqualMessage(Lib.Fmt.thousands(-1500), "-1,500", "negative");

    Test.assertEqualMessage(Lib.Fmt.duration(0.5), "30m", "minutes");
    Test.assertEqualMessage(Lib.Fmt.duration(14.0), "14h", "hours");
    Test.assertEqualMessage(Lib.Fmt.duration(24.0), "1d 0h", "a day");
    Test.assertEqualMessage(Lib.Fmt.duration(148.0), "6d 4h", "days and hours");

    var is24 = System.getDeviceSettings().is24Hour;
    Test.assertEqualMessage(Lib.Fmt.clock(6 * 3600 + 52 * 60), "6:52", "morning");
    Test.assertEqualMessage(Lib.Fmt.clock(17 * 3600 + 41 * 60), is24 ? "17:41" : "5:41", "evening");
    Test.assertEqualMessage(Lib.Fmt.clock(0), is24 ? "0:00" : "12:00", "midnight");
    Test.assertEqualMessage(Lib.Fmt.clock(12 * 3600 + 5 * 60), "12:05", "noon");

    Test.assertEqualMessage(Lib.Fmt.clock24(0), "00:00", "24 h midnight");
    Test.assertEqualMessage(Lib.Fmt.clock24(7 * 3600 + 5 * 60), "07:05", "24 h keeps the leading zero");
    Test.assertEqualMessage(Lib.Fmt.clock24(17 * 3600 + 41 * 60), "17:41", "24 h evening");
    Test.assertEqualMessage(Lib.Fmt.clock24(23 * 3600 + 59 * 60 + 59), "23:59", "24 h last minute");
    Test.assertEqualMessage(Lib.Fmt.clock24(-600), "23:50", "yesterday wraps");
    var now = Time.now().value();
    var midnight = now - Lib.Fmt.localSeconds(now);
    Test.assertEqualMessage(Lib.Fmt.wallSeconds(midnight + 3 * 3600 + 60, midnight) % 3600, 60, "wall seconds keep the minutes");
    Test.assertMessage(Lib.Fmt.wallSeconds(midnight + 86400 + 7200, midnight) >= 86400, "tomorrow runs past 86400");
    Test.assertEqualMessage(Lib.Fmt.clock24(86400 + 300), "00:05", "tomorrow wraps");
    Test.assertEqualMessage(Lib.Fmt.clock(-600), is24 ? "23:50" : "11:50", "clock wraps too");

    var miles = System.getDeviceSettings().distanceUnits != System.UNIT_METRIC;
    Test.assertEqualMessage(Lib.Fmt.distanceUnit(), miles ? "mi" : "km", "distance unit");
    Test.assertEqualMessage(Lib.Fmt.distanceValue(160934), miles ? "1.0" : "1.6", "a mile");
    Test.assertEqualMessage(Lib.Fmt.distance(500000), miles ? "3.1 mi" : "5.0 km", "five kilometres");

    var metric = System.getDeviceSettings().temperatureUnits == System.UNIT_METRIC;
    Test.assertEqualMessage(Lib.Fmt.temperature(18), metric ? "18°" : "64°", "temperature");
    Test.assertEqualMessage(Lib.Fmt.temperature(-3.4), metric ? "-3°" : "26°", "temperature rounds");
    Test.assertEqualMessage(Lib.Fmt.temperatureWithUnit(18), metric ? "18°C" : "64°F", "temperature with its unit");
    Test.assertEqualMessage(Lib.Fmt.temperatureUnit(), metric ? "°C" : "°F", "temperature unit");
    Test.assertEqualMessage(Lib.Fmt.compact(8412), "8412", "four digits stay whole");
    Test.assertEqualMessage(Lib.Fmt.compact(12345), "12.3k", "five digits in thousands");
    Test.assertEqualMessage(Lib.Fmt.compact(123456), "123k", "six digits in whole thousands");
    Test.assertEqualMessage(Lib.Fmt.compact(-15000), "-15.0k", "below zero too");
    Test.assertEqualMessage(Lib.Fmt.temperatureWithUnit(-40), metric ? "-40°C" : "-40°F", "minus forty is the same in both");
    return true;
}
