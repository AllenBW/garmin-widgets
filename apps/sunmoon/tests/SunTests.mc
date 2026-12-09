import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;

// Run No Evil tests for Sun & Moon: scripts/test.sh sunmoon [device].
// Reference times are from the NOAA solar calculator.

(:test)
function testSolarKnownTimes(logger as Logger) as Boolean {
    // New York, 21 June 2024 (local day starts 04:00 UTC): sunrise 05:25, sunset 20:31 EDT
    var nyc = Lib.Solar.crossings(40.7128, -74.0060, 1718942400, Lib.Solar.RISE_SET);
    var rise = nyc[0];
    var set = nyc[1];
    logger.debug("NYC rise " + rise + " set " + set);
    Test.assertMessage(rise != null && (rise - 1718961907).abs() < 180, "NYC sunrise 05:25 EDT");
    Test.assertMessage(set != null && (set - 1719016250).abs() < 180, "NYC sunset 20:31 EDT");
    var golden = Lib.Solar.crossings(40.7128, -74.0060, 1718942400, Lib.Solar.GOLDEN_HIGH);
    var gm = golden[0];
    var ge = golden[1];
    Test.assertMessage(gm != null && (gm - 1718964386).abs() < 180, "NYC sun at +6 at 06:06");
    Test.assertMessage(ge != null && (ge - 1719013771).abs() < 180, "NYC sun at +6 at 19:49");

    // London, 21 December 2024: sunrise 08:04, sunset 15:53 GMT
    var london = Lib.Solar.crossings(51.5074, -0.1278, 1734739200, Lib.Solar.RISE_SET);
    rise = london[0];
    set = london[1];
    logger.debug("London rise " + rise + " set " + set);
    Test.assertMessage(rise != null && (rise - 1734768240).abs() < 180, "London sunrise 08:04");
    Test.assertMessage(set != null && (set - 1734796419).abs() < 180, "London sunset 15:53");

    // Auckland, 31 October 2026 on daylight time (UTC+13, local day starts
    // 11:00 UTC the day before): sunrise 06:17, sunset 19:52 NZDT. Anchoring
    // on clock noon used to pick the wrong UTC day here.
    var auckland = Lib.Solar.crossings(-36.8485, 174.7633, 1793358000, Lib.Solar.RISE_SET);
    rise = auckland[0];
    set = auckland[1];
    logger.debug("Auckland rise " + rise + " set " + set);
    Test.assertMessage(rise != null && (rise - 1793380636).abs() < 180, "Auckland sunrise 06:17 NZDT");
    Test.assertMessage(set != null && (set - 1793429544).abs() < 180, "Auckland sunset 19:52 NZDT");

    // The same as seconds after midnight, and the polar cases
    var nycDay = Lib.Solar.riseSet(40.7128, -74.0060, 1718942400);
    var r0 = nycDay[0];
    var s0 = nycDay[1];
    var t0 = nycDay[2];
    Test.assertMessage(r0 != null && (r0 - (1718961907 - 1718942400)).abs() < 180, "riseSet sunrise after midnight");
    Test.assertMessage(s0 != null && (s0 - (1719016250 - 1718942400)).abs() < 180, "riseSet sunset after midnight");
    Test.assertMessage(t0 != null && t0 > 86400 && t0 < 86400 + 6 * 3600, "riseSet tomorrow's sunrise");
    var polarDay = Lib.Solar.riseSet(69.65, 18.96, 1718920800);
    Test.assertMessage(polarDay[0] == 0 && polarDay[1] == 2 * 86400, "midnight sun: light all day");
    var polarNight = Lib.Solar.riseSet(69.65, 18.96, 1734735600);
    Test.assertMessage(polarNight[0] == 0 && polarNight[1] == 0, "polar night: never light");

    // Tromso, 21 June 2024: the sun never sets
    var tromso = Lib.Solar.crossings(69.65, 18.96, 1718920800, Lib.Solar.RISE_SET);
    Test.assertMessage(tromso[0] == null && tromso[1] == null, "midnight sun");

    // Elevation: 68.9 degrees at New York's local noon, below the horizon at midnight
    var noon = Lib.Solar.elevation(40.7128, -74.0060, 1718942400 + 43200);
    Test.assertMessage((noon - 68.87).abs() < 0.5, "NYC noon elevation: " + noon);
    Test.assertMessage(Lib.Solar.elevation(40.7128, -74.0060, 1718942400) < -20.0, "NYC midnight elevation");
    return true;
}

(:test)
function testSolarDayOrder(logger as Logger) as Boolean {
    var d = Lib.Solar.day(51.5074, -0.1278, 1734739200);
    var order = [d.blueMorningStart, d.goldenMorningStart, d.rise, d.goldenMorningEnd,
                 d.goldenEveningStart, d.set, d.goldenEveningEnd, d.blueEveningEnd];
    for (var i = 1; i < order.size(); i++) {
        var a = order[i - 1];
        var b = order[i];
        Test.assertMessage(a != null && b != null && a < b, "event " + i + " after event " + (i - 1));
    }
    return true;
}

(:test)
function testModelWindows(logger as Logger) as Boolean {
    var lat = 51.5074;
    var lon = -0.1278;
    var day = 1734739200;   // London, 21 Dec 2024 00:00 UTC
    var morning = SunModel.statusAt(lat, lon, day + 10 * 3600);
    Test.assertMessage(morning.located, "located");
    var next = morning.nextEvent;
    var goldenAt = morning.goldenAt;
    var blueAt = morning.blueAt;
    Test.assertMessage(!morning.nextIsRise && next != null && (next - 1734796419).abs() < 180, "10:00: next is sunset");
    Test.assertMessage(!morning.goldenNow && goldenAt != null && (goldenAt - 1734792716).abs() < 180, "10:00: golden hour at 14:52");
    Test.assertMessage(!morning.blueNow && blueAt != null && (blueAt - 1734797929).abs() < 180, "10:00: blue hour at 16:19");
    logger.debug(SunText.headline(morning) + " / " + SunText.goldenLine(morning, day + 10 * 3600));

    var golden = SunModel.statusAt(lat, lon, day + 15 * 3600);
    goldenAt = golden.goldenAt;
    Test.assertMessage(golden.goldenNow && goldenAt != null && (goldenAt - 1734797929).abs() < 180, "15:00: in golden hour until 16:19");
    Test.assertMessage(SunText.goldenLine(golden, day + 15 * 3600).find("ends in") != null, "golden line says ends");

    var evening = SunModel.statusAt(lat, lon, day + 17 * 3600);
    next = evening.nextEvent;
    goldenAt = evening.goldenAt;
    blueAt = evening.blueAt;
    Test.assertMessage(evening.nextIsRise && next != null && next > day + 86400, "17:00: next is tomorrow's sunrise");
    Test.assertMessage(!evening.goldenNow && goldenAt != null && goldenAt > day + 86400, "17:00: next golden hour is tomorrow morning");
    Test.assertMessage(!evening.blueNow && blueAt != null && blueAt > day + 86400, "17:00: next blue hour is tomorrow morning");

    var none = SunModel.statusAt(69.65, 18.96, 1718920800 + 12 * 3600);   // Tromso in June
    logger.debug("Tromso: " + SunText.headline(none) + " / " + SunText.goldenLine(none, 1718920800 + 12 * 3600));
    Test.assertMessage(none.located, "located even with no sunset");
    Test.assertEqualMessage(SunText.headline(none), "No sunset today", "midnight sun");

    // Tromso at noon on 21 Dec 2024 (UTC+1): polar night, the sun at -3 degrees,
    // so golden hour all through the short day until it sinks past -4
    var dark = SunModel.statusAt(69.65, 18.96, 1734735600 + 12 * 3600);
    goldenAt = dark.goldenAt;
    logger.debug("Tromso in December: " + SunText.headline(dark) + " / " + SunText.goldenLine(dark, 1734735600 + 12 * 3600));
    Test.assertEqualMessage(SunText.headline(dark), "No sunrise today", "polar night");
    Test.assertMessage(dark.goldenNow && goldenAt != null && goldenAt > 1734735600 + 12 * 3600 && goldenAt < 1734735600 + 15 * 3600,
        "polar noon is golden until the early afternoon");
    return true;
}

(:test)
function testGlanceFmt(logger as Logger) as Boolean {
    Test.assertEqualMessage(Lib.Fmt.countdown(6 * 3600 + 48 * 60), "6h 48m", "hours and minutes");
    Test.assertEqualMessage(Lib.Fmt.countdown(45 * 60), "45m", "minutes");
    Test.assertEqualMessage(Lib.Fmt.countdown(30), "now", "now");
    Test.assertEqualMessage(Lib.Fmt.countdown(25 * 3600), "1d 1h", "days");
    Test.assertEqualMessage(Lib.Fmt.clock(6 * 3600 + 52 * 60), "6:52", "clock");
    Test.assertMessage(Lib.Fmt.localSeconds(Time.now().value()) < 86400, "local seconds");
    return true;
}

(:test)
function testGlanceAndAppDraw(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var screen = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    var glanceDc = (Graphics.createBufferedBitmap({:width => (w * 0.77).toNumber(), :height => (h * 0.29).toNumber()}).get() as Graphics.BufferedBitmap).getDc();

    var where = Lib.Location.get();
    logger.debug("location: " + where);
    var glance = new SunGlance();
    glance.onLayout(glanceDc);
    glance.onShow();
    glance.onUpdate(glanceDc);
    var view = new SunView();
    view.onLayout(screen);
    view.onShow();
    view.onUpdate(screen);

    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    return true;
}

// The Moon's actual phase (Lib.MoonPath, from where the Moon and the Sun
// are), against the year's two eclipses: full at the total lunar eclipse of
// 3 March 2026 (11:38 UTC), new at the total solar eclipse of 12 August 2026
// (17:46 UTC). Lib.Moon's mean month is 0.014 and 0.020 of a month out there.
(:test)
function testMoonPhase(logger as Logger) as Boolean {
    var full = Lib.MoonPath.phase(1772537880);
    var nu = Lib.MoonPath.phase(1786556760);
    logger.debug("full " + full + " new " + nu);
    Test.assertMessage((full - 0.5).abs() < 0.005, "full at the lunar eclipse: " + full);
    Test.assertMessage(nu < 0.005 || nu > 0.995, "new at the solar eclipse: " + nu);
    Test.assertMessage(Lib.Moon.illumination(full) > 0.999, "all lit at full");
    // 2 December 2026, 14:38 EST: a third lit (designs/terrain/sky.py: 33.6 %),
    // where the mean month said 42 %
    var lit = Lib.Moon.illumination(Lib.MoonPath.phase(1796240280));
    Test.assertMessage((lit - 0.336).abs() < 0.01, "a third lit on 2 December: " + lit);
    return true;
}

// Near the pole at the equinox the Sun circles between +2 and -2 degrees:
// golden hour (+6 to -4) all day, with no end in the two days worked out
(:test)
function testGoldenAllDay(logger as Logger) as Boolean {
    var now = 1774008000;   // 20 March 2026, 12:00 UTC
    var s = SunModel.statusAt(88.0, 0.0, now);
    logger.debug(SunText.headline(s) + " / " + SunText.goldenLine(s, now));
    Test.assertMessage(s.goldenNow && s.goldenAt == null, "golden now, with no end found");
    Test.assertEqualMessage(SunText.goldenLine(s, now), "golden hour all day", "the glance says so");
    // and where there is simply none to come: at 80 N in June the Sun stays
    // between +13 and +33 degrees
    var june = SunModel.statusAt(80.0, 18.96, 1718920800 + 12 * 3600);
    Test.assertMessage(!june.goldenNow && june.goldenAt == null, "no golden hour at 80 N in June");
    Test.assertEqualMessage(SunText.goldenLine(june, 1718920800 + 12 * 3600), "no golden hour soon", "none soon");
    return true;
}

// The last sunrise before Tromso's polar night: after that day's sunset the
// glance says there is none tomorrow (it rose today), and on the next day
// that there is none today. The day is found with the watch's own sums, in
// the simulator's time zone, so the test holds wherever it runs.
(:test)
function testPolarBoundary(logger as Logger) as Boolean {
    var lat = 69.65;
    var lon = 18.96;
    var last = null;
    for (var d = 0; d < 20 && last == null; d++) {
        var start = SunModel.localDayStart(1794700800 + d * 86400 + 43200);   // from 15 November 2026
        var day = Lib.Solar.day(lat, lon, start);
        var next = Lib.Solar.day(lat, lon, start + 86400);
        if (day.rise != null && day.set != null && next.rise == null) {
            last = day;
        }
    }
    Test.assertMessage(last != null, "a last sunrise in late November");
    var set = (last as Lib.SunDay).set as Number;
    var after = SunModel.statusAt(lat, lon, set + 1800);
    logger.debug("after the last sunset: " + SunText.headline(after));
    Test.assertEqualMessage(SunText.headline(after), "No sunrise tomorrow", "it rose today");
    var dark = SunModel.statusAt(lat, lon, set + 86400);
    Test.assertEqualMessage(SunText.headline(dark), "No sunrise today", "the next day");
    return true;
}

// Round the end of Tromso's midnight sun a sunset can fall after midnight,
// before that day's sunrise: every three hours for three weeks, the next
// event is a sunrise exactly when the Sun is down, and it is still to come
(:test)
function testNextEventNearThePole(logger as Logger) as Boolean {
    var lat = 69.65;
    var lon = 18.96;
    for (var k = 0; k < 21 * 8; k++) {
        var now = 1783641600 + k * 3 * 3600 + 1234;   // from 10 July 2026
        var s = SunModel.statusAt(lat, lon, now);
        var el = Lib.Solar.elevation(lat, lon, now);
        var next = s.nextEvent;
        if (next != null && (el - Lib.Solar.RISE_SET).abs() > 0.3) {
            Test.assertMessage(next > now, "the next event is to come at " + now);
            Test.assertMessage(s.nextIsRise == (el < Lib.Solar.RISE_SET),
                "at " + now + " the Sun is at " + el + " and the next event is a " + (s.nextIsRise ? "sunrise" : "sunset"));
        }
    }
    return true;
}

// Whenever the Sun passes the horizon within the next hour, the glance has
// that event, of the right kind, to come: half-hourly over the nights the
// midnight sun begins at Tromso (mid May) and at McMurdo (late October),
// where a night's short dip is found by yesterday's sums and no sunrise by
// today's or tomorrow's (it said "No sunrise today" with the Sun about to rise)
(:test)
function testNoMissedEvent(logger as Logger) as Boolean {
    var places = [[69.65, 18.96, 1778803200], [-77.8, 166.7, 1792454400]] as Array<Array<Numeric>>;
    for (var p = 0; p < places.size(); p++) {
        var lat = places[p][0].toFloat();
        var lon = places[p][1].toFloat();
        for (var k = 0; k < 8 * 48; k++) {
            var now = (places[p][2] as Number) + k * 1800 + 77;
            var up = Lib.Solar.elevation(lat, lon, now) > Lib.Solar.RISE_SET;
            if ((Lib.Solar.elevation(lat, lon, now + 3600) > Lib.Solar.RISE_SET) != up) {
                var s = SunModel.statusAt(lat, lon, now);
                var next = s.nextEvent;
                Test.assertMessage(next != null && next > now && next <= now + 3660 && s.nextIsRise == !up,
                    "at " + now + " (" + lat + ") the Sun passes the horizon within the hour: " + SunText.headline(s));
            }
        }
    }
    return true;
}
