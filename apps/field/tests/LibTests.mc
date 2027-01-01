import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;
import Toybox.Time.Gregorian;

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

// The sun as a face shows it, how long until it: hours and minutes, each
// named, minutes alone under an hour, across midnight too, and never none at
// all; and none longer than the six characters a face keeps room for
(:test)
function testSunLeft(logger as Logger) as Boolean {
    var set = 19 * 3600 + 22 * 60;
    Test.assertEqualMessage(Lib.Sun.left(set, 14 * 3600 + 38 * 60), "4h44m", "a sunset this evening");
    Test.assertEqualMessage(Lib.Sun.left(set, 18 * 3600 + 17 * 60), "1h05m", "its minutes two digits");
    Test.assertEqualMessage(Lib.Sun.left(set, 18 * 3600 + 22 * 60), "1h00m", "an hour");
    Test.assertEqualMessage(Lib.Sun.left(set, 18 * 3600 + 23 * 60), "59m", "less");
    Test.assertEqualMessage(Lib.Sun.left(set, set - 60), "1m", "the last minute");
    Test.assertEqualMessage(Lib.Sun.left(set, set - 1), "1m", "a part of a minute");
    Test.assertEqualMessage(Lib.Sun.left(7 * 3600 + 12 * 60, 21 * 3600 + 5 * 60), "10h07m", "tomorrow's sunrise");
    Test.assertEqualMessage(Lib.Sun.left(set, set), "24h00m", "a whole day, the most it says");
    Test.assertEqualMessage(Lib.Sun.left(set, set).length(), 6, "and the longest: six characters");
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

// Words grow on a smaller screen, never below the fēnix 8's pixels, and fit
// the round screen's width (Lib.Size; Lib.Fmt.wordFont and wordFloor)
(:test)
function testFmtWordSizes(logger as Logger) as Boolean {
    Test.assertMessage(((Lib.Size.screenGrow(454)) - 1.0).abs() < 0.0005, "the fēnix 8 is the measure");
    Test.assertMessage(((Lib.Size.screenGrow(466)) - 1.0).abs() < 0.0005, "a larger screen does not shrink");
    Test.assertMessage(((Lib.Size.screenGrow(390)) - 1.35).abs() < 0.0005, "the Venu 4 41 mm at the cap");
    Test.assertMessage(((Lib.Size.screenGrow(360)) - 1.35).abs() < 0.0005, "the Forerunner 265S at the cap");
    var g416 = Lib.Size.screenGrow(416);
    Test.assertMessage(g416 > 1.18 && g416 < 1.2, "the 416 px watches 19 %");
    // at the default text size, never smaller in pixels than on the fēnix 8,
    // unless its room is smaller still
    var sizes = [416, 390, 360] as Array<Number>;
    for (var i = 0; i < sizes.size(); i++) {
        var h = sizes[i];
        Test.assertMessage(Lib.Size.wordSize(h, 0.036, 0.06, Lib.Size.screenGrow(h)) >= Lib.Size.floorSize(h, 0.036),
            "a word on " + h + " px is no smaller than on the fēnix 8");
        Test.assertEqualMessage(Lib.Size.floorSize(h, 0.036), (454 * 0.036).toNumber(), "the floor is the fēnix 8's pixels");
    }
    Test.assertEqualMessage(Lib.Size.floorSize(466, 0.036), (466 * 0.036).toNumber(), "a larger screen's own fraction");
    Test.assertEqualMessage(Lib.Size.wordSize(390, 0.036, 0.045, 1.35), (390 * 0.045).toNumber(), "held to its room");
    Test.assertEqualMessage(Lib.Size.wordSize(454, 0.036, 0.05, 1.0), (454 * 0.036).toNumber(), "unchanged on 454 px");
    Test.assertEqualMessage(Lib.Size.chord(454, 454, 227, 0.0), 454, "the middle is the whole width");
    Test.assertEqualMessage(Lib.Size.chord(454, 454, 0, 0.0), 0, "the top has no room");
    Test.assertEqualMessage(Lib.Size.chord(454, 454, -5, 0.0), 0, "above the screen has none");
    Test.assertEqualMessage(Lib.Size.chord(454, 454, 227, 0.6), 0, "margins wider than the screen leave none");
    Test.assertMessage(Lib.Size.chord(390, 390, 60, 0.05) < Lib.Size.chord(390, 390, 120, 0.05), "narrower nearer the rim");
    // grow() on this watch: its screen's growth (an AMOLED one) times the
    // wearer's text size, both as Lib.Device keeps them
    var s = System.getDeviceSettings();
    var h = s.screenHeight;
    var want = (Lib.Device.flag(Lib.Device.BURN_IN) ? Lib.Size.screenGrow(h) : 1.0) * Lib.Device.scaleOf(s);
    Test.assertMessage(((Lib.Size.grow(h)) - want).abs() < 0.0005, "grow() is the screen's growth times the text size");
    Test.assertMessage(Lib.Device.flag(Lib.Device.BURN_IN), "the check watches are AMOLED");
    // the fonts themselves, by their heights
    var f = "RobotoCondensedBold";
    var plain = Graphics.getFontHeight(Lib.Fmt.vectorFont(f, (h * 0.036).toNumber(), Graphics.FONT_XTINY));
    var word = Graphics.getFontHeight(Lib.Fmt.wordFont(f, h, 0.036, 0.06, Graphics.FONT_XTINY));
    var least = Graphics.getFontHeight(Lib.Fmt.wordFloor(f, h, 0.036, 0.06, Graphics.FONT_XTINY));
    var standby = Graphics.getFontHeight(Lib.Fmt.standbyFont(f, h, 0.036, Graphics.FONT_XTINY));
    Test.assertMessage(least <= word, "the floor is never more than the word");
    Test.assertEqualMessage(standby, plain, "standby keeps the plain fraction");
    var scale = Lib.Device.textScale();
    logger.debug("text scale " + scale + ", grow " + Lib.Size.grow(h) + " on " + h + " px");
    if (h < 454 && scale >= 1.0) {
        Test.assertMessage(least > plain && word >= least, "on a smaller screen: past the fraction, at least the fēnix 8's pixels");
    } else if (h == 454 && (scale - 1.0).abs() < 0.005) {
        Test.assertMessage(word == plain && least == plain, "the fēnix 8 unchanged at the default text size");
    }
    // a wearer who chose smaller text (kept as 80 hundredths): the floor
    // follows the word down rather than pushing a larger font last
    Application.Storage.setValue(Lib.Device.QUICK, [s.is24Hour, false, true, true, true, 80] as Array<Application.Storage.ValueType>);
    Lib.Device._held = null;
    Lib.Device._kept = null;
    Lib.Device._keptSince = -1;
    Test.assertMessage((Lib.Device.textScale() - 0.8).abs() < 0.005, "the kept text size is read");
    var smallWord = Graphics.getFontHeight(Lib.Fmt.wordFont(f, h, 0.036, 0.06, Graphics.FONT_XTINY));
    var smallLeast = Graphics.getFontHeight(Lib.Fmt.wordFloor(f, h, 0.036, 0.06, Graphics.FONT_XTINY));
    Test.assertMessage(smallLeast <= smallWord, "smaller text: the floor no more than the word");
    // a room smaller than the floor: the floor gives way to it as well
    var roomWord = Graphics.getFontHeight(Lib.Fmt.wordFont(f, h, 0.036, 0.03, Graphics.FONT_XTINY));
    var roomLeast = Graphics.getFontHeight(Lib.Fmt.wordFloor(f, h, 0.036, 0.03, Graphics.FONT_XTINY));
    Test.assertMessage(roomLeast <= roomWord, "a small room: the floor no more than the word");
    Application.Storage.deleteValue(Lib.Device.QUICK);
    Lib.Device._held = null;
    Lib.Device._kept = null;
    Lib.Device._keptSince = -1;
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

// Asleep (the display in low power) and in a wake's first WAKE ms, the
// settings held answer however old; a frame after the wake's first asks
// afresh, and with nothing held the watch is always asked
(:test)
function testDeviceAsksLateOnWaking(logger as Logger) as Boolean {
    Lib.Device._woke = null;
    Lib.Device.settings();
    var asked = Lib.Device.asked;
    var low = Lib.Device.lowPower();
    logger.debug("the display in low power: " + low);
    Lib.Device._at = System.getTimer() - 60000;          // as after a minute asleep
    Lib.Device.woke();
    Lib.Device.settings();
    Lib.Device.settings();
    Test.assertEqualMessage(Lib.Device.asked, asked, "the frame that lights a wake asks the watch nothing");
    Test.assertMessage(Lib.Device.resting(System.getTimer()), "the settings held answer");
    Lib.Device._woke = System.getTimer() - Lib.Device.WAKE - 1;
    Lib.Device.settings();
    Test.assertEqualMessage(Lib.Device.asked, low ? asked : asked + 1, "a frame after it asks afresh, awake");
    asked = Lib.Device.asked;
    Lib.Device.settings();
    Test.assertEqualMessage(Lib.Device.asked, asked, "and then holds them KEEP ms");
    Lib.Device.woke();
    Lib.Device.forget();
    Lib.Device.settings();
    Test.assertEqualMessage(Lib.Device.asked, asked + 1, "nothing held: asked, even waking");
    Lib.Device._woke = System.getTimer() + 10000;        // a timer that went back: no wake
    Test.assertEqualMessage(Lib.Device.resting(System.getTimer()), low, "a wake still to come is none");
    Lib.Device._woke = null;
    Test.assertEqualMessage(Lib.Device.resting(System.getTimer()), low, "nor is none at all");
    return true;
}

// A look chosen in the watch's own menu is taken as a hold takes it: the
// phone's setting moved to it, so choosing there the look it moved away
// from is a change the face takes up
(:test)
function testLookChosenOnTheWatch(logger as Logger) as Boolean {
    var look = Application.Storage.getValue(Lib.Look.KEY);
    var phone = Application.Properties.getValue(Lib.Look.KEY);
    var seen = Application.Storage.getValue(Lib.Look.SEEN);
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    Application.Storage.setValue(Lib.Look.SEEN, Lib.Look.YOURS);
    var entry = ["LOOK", null, ["YOURS", "HI-VIS", "LOW"] as Array<String>,
                 [Lib.Look.YOURS, Lib.Look.BRIGHT, Lib.Look.LOW] as Array<Number>] as Lib.WatchMenu.Entry;
    var held = Lib.Look.changedAt;
    Lib.WatchMenu.choose(entry, 2);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "the look chosen is on");
    Test.assertEqualMessage(Lib.WatchMenu.current(entry), 2, "and the menu says so");
    Test.assertEqualMessage(Application.Properties.getValue(Lib.Look.KEY), Lib.Look.LOW, "the phone's setting moved to it");
    Test.assertEqualMessage(Application.Storage.getValue(Lib.Look.SEEN) as Number, Lib.Look.LOW, "and taken as seen");
    Test.assertMessage(Lib.Look.changedAt == held, "the menu shows no name over the face");
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);    // the phone chooses the old look again
    Lib.Config.changedOnPhone();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "the old look chosen on the phone is on");
    if (look instanceof Number) {
        Application.Storage.setValue(Lib.Look.KEY, look as Number);
    } else {
        Application.Storage.deleteValue(Lib.Look.KEY);
    }
    Application.Properties.setValue(Lib.Look.KEY, (phone instanceof Number) ? phone as Number : Lib.Look.YOURS);
    if (seen instanceof Number) {
        Application.Storage.setValue(Lib.Look.SEEN, seen as Number);
    } else {
        Application.Storage.deleteValue(Lib.Look.SEEN);
    }
    if (source instanceof String) {
        Application.Storage.setValue(Lib.Whose.SOURCE, source as String);
    } else {
        Application.Storage.deleteValue(Lib.Whose.SOURCE);
    }
    return true;
}

// The daily look's day is the date where the wearer is: Monday 9 November
// 2026 is day 20766 (from which the muted weeks run) at half past midnight
// and half past eleven, east of UTC as west, whether the zone's offset
// counts summer time or not
(:test)
function testLookTodayIsTheLocalDate(logger as Logger) as Boolean {
    // [the zone's offset, UTC seconds, the wall clock's seconds since midnight]
    var at = [[3600, 1794180600, 1800], [3600, 1794263400, 84600], [-21600, 1794205800, 1800],
              [-21600, 1794288600, 84600], [50400, 1794133800, 1800], [-36000, 1794303000, 84600],
              [0, 1794182400, 0], [0, 1794268799, 86399], [19800, 1794164400, 1800]] as Array<Array<Number>>;
    for (var i = 0; i < at.size(); i++) {
        var a = at[i];
        Test.assertEqualMessage(Lib.Look.dayAt(a[1], a[2], a[0]), 20766, "Monday at " + a[2] + " s, UTC " + a[0] / 3600.0);
        Test.assertEqualMessage(Lib.Look.dayAt(a[1], a[2], a[0] - 3600), 20766, "summer time left out of the offset");
    }
    Test.assertEqualMessage(Lib.Look.dayAt(1794180600, 1800, 3600) - (1794180600 - 1800) / 86400, 1,
                            "local midnight in UTC seconds is the day before, east of UTC");
    var info = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
    var date = Gregorian.moment({:year => info.year, :month => info.month as Number, :day => info.day,
                                 :hour => 0, :minute => 0, :second => 0});
    Test.assertEqualMessage(Lib.Look.today(), date.value() / 86400, "today is the watch's own date");
    return true;
}

// The Sun's next event where it sets after midnight, far north in June
// (Reykjavik, 20 June: up at 2:55, down at 0:03): whichever of the two comes
// first round the clock, all day long
(:test)
function testSunSetsAfterMidnight(logger as Logger) as Boolean {
    var rise = 2 * 3600 + 55 * 60;
    var set = 3 * 60;
    var times = [rise, set] as [Number?, Number?];
    var noon = Lib.Sun.after(times, 12 * 3600) as [Boolean, Number];
    Test.assertMessage(!noon[0] && noon[1] == set, "at noon, the sunset at 0:03");
    Test.assertEqualMessage(Lib.Sun.until(set, 12 * 3600), 12 * 3600 + 180, "twelve hours and three minutes off");
    var late = Lib.Sun.after(times, 60) as [Boolean, Number];
    Test.assertMessage(!late[0], "at 0:01 still the sunset");
    var dark = Lib.Sun.after(times, 3600) as [Boolean, Number];
    Test.assertMessage(dark[0] && dark[1] == rise, "at 1:00 the sunrise");
    var plain = [6 * 3600, 18 * 3600] as [Number?, Number?];
    Test.assertMessage((Lib.Sun.after(plain, 5 * 3600) as [Boolean, Number])[0], "an ordinary day: before sunrise");
    Test.assertMessage(!(Lib.Sun.after(plain, 6 * 3600) as [Boolean, Number])[0], "the sunset from sunrise on");
    Test.assertMessage((Lib.Sun.after(plain, 18 * 3600) as [Boolean, Number])[0], "and the sunrise from sunset on");
    return true;
}
