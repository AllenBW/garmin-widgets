import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;
import Toybox.WatchUi;

// Ridge's tests: every state drawn on every look, and the face's own
// arithmetic (Climb, Scene, Sets) held to the values the preview prints
// (designs/preview_ridge.py --values).

(:test)
module RidgeTest {

    const DEC15 = 1797310800;    // 39.1 N 77.6 W, 15 December 2026, 00:00 at UTC-5
    const LAT = 39.1;
    const LON = -77.6;
    const ZONE = -18000;
    const JUN21 = 1781996400;    // Tromsø, 69.6 N 19.0 E, 21 June 2026, 00:00 at UTC+1
    // the height you have been today, in feet: home, a morning on the hill, home
    const CLIMB = [1180, 1182, 1180, 1185, 1183, 1190, 1240, 1330, 1420, 1396, 1310, 1262, 1240, 1236, 1241, 1239, 1240] as Array<Number>;
    const FLAT = [22, 23, 22, 22, 24, 23, 22, 23, 25, 24, 23, 22, 22, 23, 22, 22, 23] as Array<Number>;

    function screen() as Dc {
        var settings = System.getDeviceSettings();
        return (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
                as Graphics.BufferedBitmap).getDc();
    }

    function near(a as Numeric, b as Numeric, by as Numeric) as Boolean {
        return (a - b).abs() <= by;
    }

    function times(n as Number) as Array<Number> {
        var out = [] as Array<Number>;
        for (var i = 0; i < n; i++) {
            out.add(i * 600);
        }
        return out;
    }

    function metres(feet as Array<Number>) as Array<Float> {
        var out = [] as Array<Float>;
        for (var i = 0; i < feet.size(); i++) {
            out.add(feet[i] / 3.28084);
        }
        return out;
    }

    // A trace read to its end, `budget` samples a step: its controls
    function controls(feet as Array<Number>, budget as Number) as Array<Float> {
        var trace = new Climb.Trace(null, times(feet.size()), metres(feet));
        for (var i = 0; i < 100 && !trace.step(budget); i++) {
        }
        return trace.controls;
    }

    // Update until nothing is left spread over later updates: the slowest update's ms
    function settle(view as RidgeView, dc as Dc) as Number {
        var worst = 0;
        for (var i = 0; i < 40; i++) {
            var started = System.getTimer();
            view.onUpdate(dc);
            var took = System.getTimer() - started;
            worst = (took > worst) ? took : worst;
            if (!view.busy()) {
                break;
            }
        }
        return worst;
    }
}

// Every state on every look: day, low Sun, the afterglow, night with the
// Moon up and down, no location, the midnight Sun, and standby of day and
// night
(:test)
function testRidgeDrawsEveryState(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = new RidgeView();
    view.onLayout(dc);
    var d = RidgeTest.DEC15;
    var j = RidgeTest.JUN21;
    // now, the day's start, zone, latitude, longitude, located, awake
    var states = [
        [d + 38220, d, -18000, 39.1, -77.6, 1, 1],     // 10:37, the sample
        [d + 56400, d, -18000, 39.1, -77.6, 1, 1],     // 15:40, the Sun low
        [d + 61500, d, -18000, 39.1, -77.6, 1, 1],     // 17:05, the afterglow
        [d + 75900, d, -18000, 39.1, -77.6, 1, 1],     // 21:05, the Moon up
        [d + 10800, d, -18000, 39.1, -77.6, 1, 1],     // 03:00, the Moon down
        [d + 38220, d, -18000, 39.1, -77.6, 0, 1],     // no location
        [j + 83400, j, 3600, 69.6, 19.0, 1, 1],        // Tromsø, 23:10 in June: the midnight Sun
        [d + 38220, d, -18000, 39.1, -77.6, 1, 0],     // standby by day
        [d + 75900, d, -18000, 39.1, -77.6, 1, 0],     // standby at night
        [d + 38220, d, -18000, 39.1, -77.6, 0, 0]      // standby, no location
    ] as Array<Array<Numeric> >;
    // look, set, day
    var looks = [[Lib.Look.YOURS, 0, 0], [Lib.Look.YOURS, 1, 0], [Lib.Look.YOURS, 2, 0], [Lib.Look.YOURS, 3, 0],
                 [Lib.Look.BRIGHT, 0, 0], [Lib.Look.BRIGHT_BLUE, 0, 0], [Lib.Look.BRIGHT_GREEN, 0, 0], [Lib.Look.LOW, 0, 0],
                 [Lib.Look.DAILY, 0, 0], [Lib.Look.DAILY, 0, 1], [Lib.Look.DAILY, 0, 2], [Lib.Look.DAILY, 0, 3]] as Array<Array<Number> >;
    view.setClimb(RidgeTest.times(17), RidgeTest.metres(RidgeTest.CLIMB));
    var worst = 0;
    for (var l = 0; l < looks.size(); l++) {
        view.setLook(looks[l][0], looks[l][1], looks[l][2]);
        for (var i = 0; i < states.size(); i++) {
            var s = states[i];
            view.setAwake(s[6] == 1);
            view.setMoment(s[0] as Number, s[1] as Number, s[2] as Number, (s[3] as Float).toFloat(), (s[4] as Float).toFloat(), s[5] == 1, l % 2 == 0);
            var took = RidgeTest.settle(view, dc);
            worst = (took > worst) ? took : worst;
            Test.assertMessage(!view.busy(), "state " + i + " settles");
            Test.assertMessage((view.sun != null) == (s[5] == 1), "state " + i + ": a Sun only where the place is known");
            Test.assertMessage(view.standby == (s[6] == 0), "state " + i + ": standby");
            if (l == 0) {
                var sun = view.sun;
                var moon = view.moon;
                if (i == 0) {
                    Test.assertMessage(view.arcPoints() == Scene.ARC + 1, "the day's arc is whole");
                    Test.assertMessage(view.hour == 10 && view.minute == 37, "10:37");
                } else if (i == 2) {
                    Test.assertMessage(sun != null && sun.phase == Lib.SunPath.GLOW, "17:05 is the afterglow");
                } else if (i == 3) {
                    Test.assertMessage(moon != null && RidgeTest.near(moon.alt, 20.13, 0.3) && RidgeTest.near(moon.phase, 0.2132, 0.003)
                                       && RidgeTest.near(moon.tilt, 156.5, 1.5), "21:05: the Moon 20 up, a fifth of the way round, its limb down and right");
                } else if (i == 4) {
                    Test.assertMessage(moon != null && moon.alt < 0.0, "03:00: the Moon is down");
                } else if (i == 6) {
                    Test.assertMessage(sun != null && sun.next == null && sun.alt > 0.0, "the midnight Sun is up and has no next event");
                    Test.assertMessage(view.arcPoints() == Scene.ARC + 1, "and its arc is the whole day");
                } else if (i == 8) {
                    Test.assertMessage(moon == null, "no Moon is worked out in standby");
                }
            }
        }
        view.release();
    }
    logger.debug("the slowest update of " + (looks.size() * states.size()) + " states: " + worst + " ms");

    // the updates by kind, on a fresh view
    view = new RidgeView();
    view.onLayout(dc);
    view.setLook(Lib.Look.YOURS, 0, 0);
    view.setAwake(true);
    view.setClimb(RidgeTest.times(17), RidgeTest.metres(RidgeTest.CLIMB));
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, true, true);
    // a start: the time alone, then the sky, the climb, the arc, and the
    // scene a stage a frame into the second bitmap
    var updates = 0;
    var costs = "";
    do {
        var started = System.getTimer();
        view.onUpdate(dc);
        costs += (System.getTimer() - started) + " ";
        updates++;
    } while ((view.busy() || view.settling()) && updates < 60);
    logger.debug("a start, update by update (ms): " + costs);
    Test.assertMessage(!view.busy(), updates + " updates make everything");
    view.setMoment(d + 38280, d, -18000, 39.1, -77.6, true, true);
    var started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("a new minute (the sky, the scene painted): " + (System.getTimer() - started) + " ms");
    view.setAwake(false);
    started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("standby: " + (System.getTimer() - started) + " ms");
    view.release();
    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    return true;
}

// The day's climb: the samples read off as controls, however few a step,
// and the near ridge laid from them
(:test)
function testRidgeClimb(logger as Logger) as Boolean {
    var c = RidgeTest.controls(RidgeTest.CLIMB, 1000);
    Test.assertMessage(c.size() == Climb.CONTROLS, "thirty-seven controls");
    logger.debug("controls " + c[0] + " " + c[12] + " " + c[24] + " " + c[36]);
    Test.assertMessage(RidgeTest.near(c[0], 359.66, 0.02) && RidgeTest.near(c[12], 367.79, 0.02) && RidgeTest.near(c[24], 389.53, 0.02)
                       && RidgeTest.near(c[36], 377.95, 0.02), "the controls are the preview's");
    var slow = RidgeTest.controls(RidgeTest.CLIMB, 1);
    var same = slow.size() == c.size();
    for (var i = 0; same && i < c.size(); i++) {
        same = slow[i] == c[i];
    }
    Test.assertMessage(same, "a sample a step reads the same controls");
    var trace = new Climb.Trace(null, RidgeTest.times(17), RidgeTest.metres(RidgeTest.CLIMB));
    Test.assertMessage(!trace.step(3) && trace.any(), "three samples a step is not done at once");

    var n = Climb.near(c);
    logger.debug("near " + n[0] + " " + n[24] + " " + n[48] + " " + n[72] + " " + n[96]);
    Test.assertMessage(n.size() == Land.POINTS, "a height a point");
    Test.assertMessage(RidgeTest.near(n[0], 7881, 1) && RidgeTest.near(n[24], 8034, 1) && RidgeTest.near(n[48], 6644, 1)
                       && RidgeTest.near(n[72], 7532, 1) && RidgeTest.near(n[96], 7617, 1), "the mountain is the preview's");
    var least = 0;
    for (var i = 1; i < n.size(); i++) {
        least = (n[i] < n[least]) ? i : least;
    }
    Test.assertMessage(least == 49 && RidgeTest.near(n[least], 6613, 1), "its summit is just right of the middle");
    // the climb lies inside the bezel, held level past its ends
    Test.assertMessage(Land.ROLL[0] - n[0] == Land.ROLL[Land.NEAR_FROM] - n[Land.NEAR_FROM]
                       && Land.ROLL[96] - n[96] == Land.ROLL[Land.NEAR_TO] - n[Land.NEAR_TO], "level past either end");
    Test.assertMessage(Land.NEAR_TO - Land.NEAR_FROM == 2 * (Climb.CONTROLS - 2), "two points a control from end to end");

    // flat ground: 3 ft of relief is drawn as 3 of 150
    var flat = Climb.near(RidgeTest.controls(RidgeTest.FLAT, 1000));
    var most = 0;
    for (var i = 0; i < flat.size(); i++) {
        var up = Land.ROLL[i] - flat[i];
        Test.assertMessage(up >= 0, "never under the roll");
        most = (up > most) ? up : most;
    }
    Test.assertMessage(most <= 31 && most >= 25, "22 to 25 ft rises " + most + " of 1500");

    // no history, one sample, samples all at one moment: the roll alone
    var none = Climb.near(null);
    Test.assertMessage(none.size() == Land.POINTS && none[0] == Land.ROLL[0] && none[48] == Land.ROLL[48] && none[96] == Land.ROLL[96], "no history is the roll");
    Test.assertMessage(none[0] == 7884 && none[48] == 8104 && none[96] == 7991, "and the roll is the preview's");
    trace = new Climb.Trace(null, [100] as Array<Number>, [300.0] as Array<Float>);
    Test.assertMessage(trace.step(10) && !trace.any(), "one sample is no history");
    trace = new Climb.Trace(null, [100, 100, 100] as Array<Number>, [300.0, 310.0, 320.0] as Array<Float>);
    Test.assertMessage(trace.step(10) && !trace.any(), "nor are samples at one moment");
    trace = new Climb.Trace(null, null, null);
    Test.assertMessage(trace.step(10) && !trace.any(), "nor is nothing");
    // a tall day keeps to the ridge's height
    var tall = Climb.near(RidgeTest.controls([0, 3000, 9000, 3000, 0] as Array<Number>, 1000));
    for (var i = 0; i < tall.size(); i++) {
        Test.assertMessage(Land.ROLL[i] - tall[i] <= Climb.RISE, "no higher than the whole climb");
    }

    // the land: four layers of scenery as the generator made them for this
    // width (gen_terrain.ridge_shapes), the far one's crest the horizon
    var shapes = WatchUi.loadResource(Rez.JsonData.Shapes) as Dictionary;
    var layers = shapes["layers"] as Array<Array<Array<Number> > >;
    var w = System.getDeviceSettings().screenWidth;
    var top = w;
    for (var i = 0; i < Land.LAYER_POINTS; i++) {
        top = (layers[0][i][1] < top) ? layers[0][i][1] : top;
    }
    Test.assertMessage((top - Scene.HORIZON * w).abs() <= 1.0, "the far layer's crest is the horizon: " + top);
    Test.assertMessage(layers.size() == Scene.DEPTHS.size() && layers[3].size() == Land.LAYER_POINTS + 2
                       && Land.LAYER_POINTS + 2 <= 64 && Land.ROLL.size() == Land.POINTS, "a layer is one polygon (64 points at most)");
    var xs = shapes["xs"] as Array<Number>;
    Test.assertMessage(xs.size() == Land.POINTS && xs[0] == 0 && xs[Land.POINTS - 1] == w - 1, "the mountain's places edge to edge");
    Test.assertMessage(Land.STARS.size() == 22 * 4, "22 stars");
    for (var i = 0; i < Land.STARS.size(); i += 4) {
        Test.assertMessage(Land.STARS[i + 1] > 3250 && Land.STARS[i + 1] < 5900, "a star is under the time and over the land");
    }
    return true;
}

// Where things go: the sky's frame on the screen, the Sun's colour, the
// chevron, the afterglow, the Moon's shape, the clock
(:test)
function testRidgeScene(logger as Logger) as Boolean {
    var s = Lib.SunPath.at(RidgeTest.LAT, RidgeTest.LON, RidgeTest.DEC15 + 38220, RidgeTest.DEC15);
    var x = Scene.placeX(s.x);
    var y = Scene.placeY(s.y);
    logger.debug("10:37 the Sun at " + x + ", " + y);
    Test.assertMessage(RidgeTest.near(x, 0.4159, 0.002) && RidgeTest.near(y, 0.5298, 0.002), "10:37: left of the middle, a third of the way up the sky");
    Test.assertMessage(RidgeTest.near(Scene.chevronX(x, s.climbing), 0.4979, 0.002), "the chevron trails it, on its right");
    Test.assertMessage(Scene.sunColour(s.alt) == 0xFFB03C, "amber by day");
    s = Lib.SunPath.at(RidgeTest.LAT, RidgeTest.LON, RidgeTest.DEC15 + 56400, RidgeTest.DEC15);
    x = Scene.placeX(s.x);
    Test.assertMessage(RidgeTest.near(x, 0.6831, 0.002) && RidgeTest.near(Scene.placeY(s.y), 0.5710, 0.002), "15:40: low on the right");
    Test.assertMessage(RidgeTest.near(Scene.chevronX(x, s.climbing), 0.7651, 0.002), "the chevron on its right, sinking");
    var c = Scene.sunColour(s.alt);
    Test.assertMessage((c & 0xFF00FF) == 0xFF0028 && RidgeTest.near((c >> 8) & 0xFF, 0xA2, 2), "going orange at 10 degrees");
    Test.assertMessage(Scene.sunColour(-0.5) == 0xFF6028 && Scene.sunColour(0.0) == 0xFF6028 && Scene.sunColour(6.0) == 0xFF8828
                       && Scene.sunColour(12.0) == 0xFFB028 && Scene.sunColour(12.1) == 0xFFB03C, "red-orange on the horizon, amber over 12");
    // the chevron keeps inside the bezel
    Test.assertMessage(RidgeTest.near(Scene.chevronX(0.05, true), 0.132, 0.001) && RidgeTest.near(Scene.chevronX(0.95, true), 0.868, 0.001)
                       && RidgeTest.near(Scene.chevronX(0.95, false), 0.868, 0.001), "the chevron stays on the screen");
    Test.assertMessage(RidgeTest.near(Scene.placeX(0.0), 0.5, 0.0001) && RidgeTest.near(Scene.placeY(0.0), Scene.HORIZON, 0.0001)
                       && RidgeTest.near(Scene.placeY(1.0), Scene.SKY_TOP, 0.0001), "the frame: the horizon and the top of the sky");
    // the sky never touches the time: the Sun at the year's highest noon
    // stands clear under the numerals' ink (0.107 to 0.319), and the Moon
    Test.assertMessage(Scene.SKY_TOP - Scene.SUN_R > 0.319 + 0.015, "the Sun at its highest is under the time");
    Test.assertMessage(RidgeTest.near(Scene.placeY(Scene.moonTop()) - Scene.MOON_R, Scene.SKY_TOP - Scene.SUN_R, 0.0001),
                       "the Moon at its highest no higher than the Sun at its");
    Test.assertMessage(Scene.blend(0x44607E, 0xFF8C78, 0.55) == 0xAB787B && Scene.blend(0x123456, 0xFFFFFF, 0.0) == 0x123456
                       && Scene.blend(0x123456, 0xFFFFFF, 1.0) == 0xFFFFFF, "a colour part of the way to another");
    Test.assertMessage(Scene.scale(0xFF6028, 0.5) == 0x7F3014 && Scene.scale(0x808080, 4.0) == 0xFFFFFF, "a colour dimmed, and never past white");

    // the Moon: first quarter with its limb up is the upper half
    var m = Scene.moon(0.0, 0.0, 100.0, 0.25, 0.0);
    Test.assertMessage(m != null && m.size() == 2 * (Scene.MOON_STEPS + 1), "fifty points");
    if (m != null) {
        Test.assertMessage(RidgeTest.near(m[12][0], 0.0, 0.1) && RidgeTest.near(m[12][1], -100.0, 0.1), "the limb's middle is straight up");
        Test.assertMessage(RidgeTest.near(m[37][0], 0.0, 0.1) && RidgeTest.near(m[37][1], 0.0, 0.1), "the terminator runs through the centre");
    }
    m = Scene.moon(0.0, 0.0, 100.0, 0.10, 90.0);
    if (m != null) {
        Test.assertMessage(RidgeTest.near(m[12][0], 100.0, 0.1) && RidgeTest.near(m[12][1], 0.0, 0.1), "a crescent with its limb to the right");
        Test.assertMessage(RidgeTest.near(m[37][0], 80.9, 0.1) && RidgeTest.near(m[37][1], 0.0, 0.1), "and its terminator near the limb");
        Test.assertMessage(RidgeTest.near(m[0][1], -100.0, 0.1) && RidgeTest.near(m[24][1], 100.0, 0.1) && RidgeTest.near(m[49][1], -100.0, 0.1), "horn to horn and back");
    }
    Test.assertMessage(Scene.moon(0.0, 0.0, 100.0, 0.01, 0.0) == null && Scene.moon(0.0, 0.0, 100.0, 0.99, 0.0) == null, "a new Moon is only its rim");
    Test.assertMessage(Scene.moon(0.0, 0.0, 100.0, 0.5, 0.0) != null, "a full one is all lit");

    Test.assertMessage(Scene.clock(38220, true).equals("10:37") && Scene.clock(38220, false).equals("10:37"), "10:37");
    Test.assertMessage(Scene.clock(57900, true).equals("16:05") && Scene.clock(57900, false).equals("4:05"), "16:05 is 4:05 on a 12-hour watch");
    Test.assertMessage(Scene.clock(300, true).equals("00:05") && Scene.clock(300, false).equals("12:05"), "00:05 is 12:05");
    Test.assertMessage(Scene.clock(1797371325 - 18000, true).equals("16:48") && Scene.clock(-600, true).equals("23:50"), "a Unix time and a zone");
    return true;
}

// The colour sets and what each look makes of them
(:test)
function testRidgeSets(logger as Logger) as Boolean {
    var sets = Sets.all();
    var names = Sets.names();
    Test.assertMessage(sets.size() == 4 + Extras.looks().size() && names.size() == sets.size(), "four sets of the face's own");
    Test.assertMessage(names[0].equals("SLATE") && names[3].equals("GLACIER"), "named");
    for (var i = 0; i < sets.size(); i++) {
        Test.assertMessage(sets[i].size() == 4, "the ridges' lines from far to near, and the time");
        var yours = Sets.colours(Lib.Look.YOURS, i, 0, sets);
        Test.assertMessage(yours[Sets.DEEP] == sets[i][0] && yours[Sets.TIME] == sets[i][3], "your look is the set chosen");
        Test.assertMessage(Sets.colours(Lib.Look.DAILY, 0, i, sets)[Sets.CREST] == sets[i][2], "a new set each day");
    }
    Test.assertMessage(Sets.colours(Lib.Look.DAILY, 0, sets.size(), sets)[Sets.CREST] == sets[0][2], "and round again");
    Test.assertMessage(Sets.colours(Lib.Look.YOURS, 99, 0, sets)[Sets.TIME] == sets[0][3], "a set that isn't there is the first");
    var bright = Sets.colours(Lib.Look.BRIGHT, 0, 0, sets);
    Test.assertMessage(bright[Sets.TIME] == 0xFFFFFF && bright[Sets.CREST] == 0xFFFFFF && bright[Sets.DEEP] == 0x562406
                       && bright[Sets.PALE] == 0xB74C0D, "high visibility: white over orange");
    Test.assertMessage(Sets.colours(Lib.Look.BRIGHT_BLUE, 0, 0, sets)[Sets.PALE] == Sets.scale(Lib.Look.ARC, 0.72)
                       && Sets.colours(Lib.Look.BRIGHT_GREEN, 0, 0, sets)[Sets.PALE] == Sets.scale(Lib.Look.VOLT, 0.72), "or blue, or green");
    var low = Sets.colours(Lib.Look.LOW, 0, 0, sets);
    Test.assertMessage(low[Sets.TIME] == Lib.Look.CREAM && low[Sets.CREST] == Sets.scale(Lib.Look.CREAM, 0.90) && low[Sets.DEEP] == 0x3D240E
                       && low[Sets.PALE] == 0x7F4D1E, "low light: warm cream");
    Test.assertMessage(Sets.scale(0xFF6028, 0.5) == 0x7F3014 && Sets.scale(0x808080, 4.0) == 0xFFFFFF, "the sets' own dimming too");
    return true;
}

// Turning on (designs/terrain/STARTUP.md): a start shows the time on its
// first frame and paints the scene from the next; a wake shows the last
// scene at once and paints the new one the frame after. The first frame's
// ms and the frames and ms until settled, with and without a place.
(:test)
function testRidgeTurningOn(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var d = RidgeTest.DEC15;
    for (var located = 1; located >= 0; located--) {
        var view = new RidgeView();
        view.onLayout(dc);
        view.setLook(Lib.Look.YOURS, 0, 0);
        view.setClimb(RidgeTest.times(17), RidgeTest.metres(RidgeTest.CLIMB));
        view.setAwake(true);
        view.setMoment(d + 38220, d, -18000, 39.1, -77.6, located == 1, true);
        var where = (located == 1) ? "at 39.1 N" : "nowhere known";
        for (var pass = 0; pass < 2; pass++) {
            var started = System.getTimer();
            view.onUpdate(dc);
            var first = System.getTimer() - started;
            var frames = 1;
            while (view.settling() && frames < 40) {
                view.onUpdate(dc);
                frames++;
            }
            var all = System.getTimer() - started;
            logger.debug(((pass == 0) ? "a start, " : "a wake five minutes on, ") + where + ": the first frame " + first
                         + " ms; settled in " + frames + " frames, " + all + " ms");
            Test.assertMessage(!view.settling(), "it settles");
            Test.assertMessage(!view.busy(), "nothing is left to do once settled");
            if (pass == 0) {
                view.setAwake(false);
                view.onUpdate(dc);
                view.setMoment(d + 38520, d, -18000, 39.1, -77.6, located == 1, true);
                view.onUpdate(dc);
                view.onExitSleep();
            }
        }
        view.release();
    }
    return true;
}

// The hour's colours (designs/preview_ridge.py --values prints these for
// Slate): the set by day, the dawn's while the Sun climbs low and the
// golden hour's while it sinks, dusk, night with the Moon and without;
// high visibility keeps its own at every hour
(:test)
function testRidgeHours(logger as Logger) as Boolean {
    var h = Scene.hour(24.3, true);
    Test.assertMessage(h[0] == Scene.DAY && h[1] == Scene.DAY, "24 degrees: day");
    h = Scene.hour(9.0, true);
    Test.assertMessage(h[0] == Scene.DAY && h[1] == Scene.DAWN && h[2] == 0.5, "9 climbing: half way to the dawn's");
    h = Scene.hour(9.0, false);
    Test.assertMessage(h[1] == Scene.GOLDEN, "9 sinking: to the golden hour's");
    h = Scene.hour(3.0, true);
    Test.assertMessage(h[0] == Scene.DAWN && h[1] == Scene.DAWN, "3 climbing: the dawn");
    h = Scene.hour(-2.5, false);
    Test.assertMessage(h[0] == Scene.GOLDEN && h[1] == Scene.DUSK && h[2] == 0.5, "2.5 under: half way to dusk");
    h = Scene.hour(-6.0, false);
    Test.assertMessage(h[0] == Scene.DUSK && h[1] == Scene.NIGHT && h[2] == 0.5, "6 under: half way to night");
    h = Scene.hour(-20.0, false);
    Test.assertMessage(h[0] == Scene.NIGHT && h[1] == Scene.NIGHT, "night");
    h = Scene.hour(null, false);
    Test.assertMessage(h[0] == Scene.DAY && h[1] == Scene.DAY, "no place known: day");
    Test.assertMessage(Scene.quarters(0.37) == 0.25 && Scene.quarters(0.38) == 0.5 && Scene.quarters(-1.0) == 0.0 && Scene.quarters(3.0) == 1.0, "in quarters");

    var s = Land.SETS[0];
    Test.assertMessage(s[0] == 0x2C4C7C && s[1] == 0x7D98B0 && s[2] == 0xFFE2B4, "Slate");
    // alt (100: none), climbing, the Moon up, then the four layers, the mountain, the crest
    var want = [
        [24.3, 1, 0, 0x96B6D3, 0x69829B, 0x485C72, 0x2A394D, 0x0A121F, 0xFFE2B4],     // day
        [9.0, 1, 0, 0xB9A5A8, 0x85767B, 0x5E5359, 0x3B343B, 0x131117, 0xFFD4A0],      // turning to the dawn's
        [3.0, 1, 0, 0xDB947D, 0x9F6A5A, 0x734B41, 0x4B2F2A, 0x1C0F0F, 0xFFC58C],      // dawn: coral over ember
        [5.6, 0, 0, 0xE3B177, 0xA57E55, 0x77573C, 0x4D3525, 0x1C0F0C, 0xFFCA84],      // the golden hour
        [-2.5, 0, 0, 0xA68C8A, 0x776364, 0x554549, 0x362A2F, 0x120C12, 0xD6B1AB],     // turning to dusk
        [-4.0, 0, 0, 0x68669D, 0x494973, 0x333355, 0x1E1F39, 0x080917, 0xAC98D1],     // dusk
        [-6.0, 0, 1, 0x515784, 0x3A3E61, 0x282C48, 0x191B31, 0x070914, 0xA8A5D2],     // turning to night
        [-20.0, 0, 1, 0x39476B, 0x29334F, 0x1D243B, 0x121728, 0x060711, 0xA4B1D3],    // night under the Moon
        [-20.0, 0, 0, 0x27314A, 0x1D2439, 0x151B2D, 0x0E1222, 0x060711, 0xA4B1D3],    // night, no Moon
        [100.0, 0, 0, 0x96B6D3, 0x69829B, 0x485C72, 0x2A394D, 0x0A121F, 0xFFE2B4]     // no place known: the day's
    ] as Array<Array<Numeric> >;
    for (var i = 0; i < want.size(); i++) {
        var row = want[i];
        var alt = (row[0] > 90.0) ? null : (row[0] as Float).toFloat();
        var got = Scene.landColours(s[0], s[1], s[2], alt, row[1] == 1, row[2] == 1, true);
        var said = "";
        var same = got.size() == 6;
        for (var k = 0; k < 6 && same; k++) {
            same = got[k] == row[k + 3];
            said += got[k].format("%06X") + " ";
        }
        Test.assertMessage(same, "the land at " + row[0] + ": " + said);
    }
    // high visibility keeps its colours at dawn; another set's dawn keeps a fifth of the set
    var bright = Sets.colours(Lib.Look.BRIGHT, 0, 0, Sets.all());
    var kept = Scene.landColours(bright[Sets.DEEP], bright[Sets.PALE], bright[Sets.CREST], 3.0, true, false, false);
    Test.assertMessage(kept[0] == 0xDB5B0F && kept[3] == 0x441C05 && kept[4] == 0x150901 && kept[5] == 0xFFFFFF, "high visibility at dawn is itself");
    var sand = Sets.all()[4];
    var dawn = Scene.landColours(sand[0], sand[1], sand[2], 3.0, true, false, true);
    Test.assertMessage(dawn[0] == 0xE88964 && dawn[4] == 0x1E0E09 && dawn[5] == 0xFDC492, "Sandstone's dawn: " + dawn[0].format("%06X"));
    return true;
}

// The words in the scene (designs/preview_ridge.py): your height over the
// dot, the day's high point on the mountain, the Sun's count beside its arc
// on the side of its next rising or setting, and what moves them
(:test)
function testRidgeWords(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var w = dc.getWidth();
    var view = new RidgeView();
    view.onLayout(dc);
    view.setLook(Lib.Look.YOURS, 0, 0);
    view.setClimb(RidgeTest.times(17), RidgeTest.metres(RidgeTest.CLIMB));
    view.setFeet(true);
    view.setAwake(true);
    var d = RidgeTest.DEC15;
    Lib.Readings.fix([18, 8, 13] as Array<Number>,
                     [["72", "", 0.32, null, 0], ["46°", "", 0.55, null, 0], ["16:48", "", 0.62, null, -1]] as Array<Lib.Slots.Reading>);
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, true, true);
    RidgeTest.settle(view, dc);
    var here = view.here();
    var peak = view.peak();
    var count = view.count();
    Test.assertMessage(here != null && "1,240 FT".equals(here[0] as String), "your height now");
    Test.assertMessage(peak != null && "1,420".equals(peak[0] as String), "the day's high point");
    Test.assertMessage(count != null && "6H 11M".equals(count[0] as String) && !(count[1] as Boolean), "the count to sunset");
    if (here != null && count != null && peak != null) {
        var hb = here[3] as Array<Float>;
        var cb = count[4] as Array<Float>;
        logger.debug("10:37: height " + hb.toString() + ", count " + cb.toString() + ", the high point at " + (peak[1] as Number) + ", " + (peak[2] as Numeric)
                     + " in " + (peak[4] as Float) + " px");
        Test.assertMessage(hb[1] > Scene.HORIZON * w && hb[2] < w, "your height stays in the land and on the screen");
        Test.assertMessage(cb[0] > w / 2 && cb[2] < w && cb[3] < Scene.HORIZON * w, "it sets on the right, facing south: the count in the sky there");
        Test.assertMessage((peak[2] as Numeric) > 0.65 * w && (peak[2] as Numeric) < Lib.Readings.ROW_Y * w, "the high point on the mountain, above the readings");
    }
    Test.assertMessage(Lib.Readings.forms[0] == Lib.Readings.FULL && Lib.Readings.forms[1] == Lib.Readings.FULL
                       && Lib.Readings.forms[Lib.Readings.LINE] == Lib.Readings.OWN, "the row of two, and the third Ridge's own");
    Test.assertMessage(Lib.Readings.rights[0] < Lib.Readings.lefts[1] && Lib.Readings.lefts[0] > 0 && Lib.Readings.rights[1] < w, "side by side");
    if (count != null) {
        var cb = count[4] as Array<Float>;
        Test.assertMessage(Lib.Readings.slotAt(((cb[0] + cb[2]) / 2).toNumber(), ((cb[1] + cb[3]) / 2).toNumber()) == 3, "a tap on the count selects the third reading");
    }
    Test.assertMessage(Lib.Readings.slotAt(Lib.Readings.lefts[0] + 2, (Lib.Readings.ROW_ALONE_Y * w).toNumber()) == 1
                       && Lib.Readings.slotAt(Lib.Readings.rights[1] - 2, (Lib.Readings.ROW_ALONE_Y * w).toNumber()) == 2, "and on each of the row's");
    var land = view.land();
    Test.assertMessage(land[0] == 0x96B6D3 && land[5] == 0xFFE2B4, "10:37: the day's colours");

    // 16:10: the Sun low on the right, where the count would stand: the count on the left
    view.setMoment(d + 58200, d, -18000, 39.1, -77.6, true, true);
    RidgeTest.settle(view, dc);
    count = view.count();
    Test.assertMessage(count != null && "38M".equals(count[0] as String) && ((count[4] as Array<Float>)[2] < w / 2), "16:10: the count moves aside");
    Test.assertMessage(view.land()[0] == 0xE3B177, "and the land is golden: " + view.land()[0].format("%06X"));

    // 21:05: night, the count to sunrise on the left; the clock time the other way to say it
    view.setMoment(d + 75900, d, -18000, 39.1, -77.6, true, true);
    RidgeTest.settle(view, dc);
    count = view.count();
    Test.assertMessage(count != null && "10H 18M".equals(count[0] as String) && (count[1] as Boolean) && ((count[4] as Array<Float>)[2] < w / 2), "21:05: it rises on the left");
    view.setClockLabel(true);
    view.onUpdate(dc);
    count = view.count();
    Test.assertMessage(count != null && "07:23".equals(count[0] as String), "its time on the clock");
    view.setClockLabel(false);

    // metres; a climb that ends on its high point: no high point named, and
    // your height on the mountain's flank, under the horizon
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, true, true);
    view.setFeet(false);
    RidgeTest.settle(view, dc);
    here = view.here();
    Test.assertMessage(here != null && "378 M".equals(here[0] as String), "in metres");
    view.setFeet(true);
    var up = [] as Array<Number>;
    for (var i = 0; i < 17; i++) {
        up.add(1180 + 45 * i);
    }
    view.setClimb(RidgeTest.times(17), RidgeTest.metres(up));
    RidgeTest.settle(view, dc);
    here = view.here();
    Test.assertMessage(view.peak() == null, "you stand on the day's high point: it is not named twice");
    Test.assertMessage(here != null && "1,900 FT".equals(here[0] as String) && ((here[3] as Array<Float>)[1] > Scene.HORIZON * w),
                       "your height on the mountain's flank, under the horizon");
    count = view.count();
    Test.assertMessage(count != null && ((count[4] as Array<Float>)[0] > w / 2), "and the count stays where the Sun sets");

    // no history: no height, no high point; no place: no count
    view.setClimb(null, null);
    RidgeTest.settle(view, dc);
    Test.assertMessage(view.here() == null && view.peak() == null && view.count() != null, "no elevation history: the Sun's count alone");
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, false, true);
    RidgeTest.settle(view, dc);
    Test.assertMessage(view.count() == null && Lib.Readings.forms[Lib.Readings.LINE] == Lib.Readings.NONE, "nowhere known: no count");

    // a third reading other than the Sun: the line under the row, the row higher, no count
    Lib.Readings.fix([18, 8, 2] as Array<Number>,
                     [["72", "", 0.32, null, 0], ["46°", "", 0.55, null, 0], ["8412", "", 0.84, null, 0]] as Array<Lib.Slots.Reading>);
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, true, true);
    view.invalidate();
    RidgeTest.settle(view, dc);
    view.onUpdate(dc);
    Test.assertMessage(view.count() == null && Lib.Readings.forms[Lib.Readings.LINE] == Lib.Readings.FULL, "steps on the line: no count by the arc");
    Test.assertMessage(Lib.Readings.slotAt(w / 2, (Lib.Readings.LINE_Y * w).toNumber()) == 3
                       && Lib.Readings.slotAt(Lib.Readings.lefts[0] + 2, (Lib.Readings.ROW_Y * w).toNumber()) == 1, "the row at its upper place");
    Extras.reload();
    view.release();
    return true;
}

// The time's colour (the owner, 2026-11-26): every colour on every set,
// awake and in standby; over your set and the daily one, not over high
// visibility or low light; the editor's swatches
(:test)
function testRidgeTimeColours(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = new RidgeView();
    view.onLayout(dc);
    view.setClimb(RidgeTest.times(17), RidgeTest.metres(RidgeTest.CLIMB));
    view.setMoment(RidgeTest.DEC15 + 38220, RidgeTest.DEC15, -18000, 39.1, -77.6, true, true);
    var sets = Sets.all();
    for (var set = 0; set < sets.size(); set++) {
        for (var time = 0; time <= Land.TIME_COLOURS.size(); time++) {
            view.setLook(Lib.Look.YOURS, set, 0);
            view.setTimeColour(time);
            view.setAwake(true);
            RidgeTest.settle(view, dc);
            var want = (time == 0) ? sets[set][Sets.TIME] : Land.TIME_COLOURS[time - 1];
            Test.assertMessage(view.colours[Sets.TIME] == want, "set " + set + ", time colour " + time);
            Test.assertMessage(view.colours[0] == sets[set][0], "the land is the set's");
            view.setAwake(false);
            view.onUpdate(dc);
        }
        view.release();
    }
    Test.assertMessage(Land.TIME_COLOURS.size() == 8 && Land.TIME_NAMES.size() == 8, "eight colours for the time");
    var daily = Sets.withTime(Sets.colours(Lib.Look.DAILY, 0, 2, sets), Lib.Look.DAILY, 8);
    Test.assertMessage(daily[Sets.TIME] == Land.TIME_COLOURS[7] && daily[0] == sets[2][0], "the daily set: its land, the chosen time");
    Test.assertMessage(Sets.withTime(Sets.colours(Lib.Look.YOURS, 1, 0, sets), Lib.Look.YOURS, 9)[Sets.TIME] == sets[1][Sets.TIME],
                       "a colour that isn't there is the set's own");
    var looks = [Lib.Look.BRIGHT, Lib.Look.BRIGHT_BLUE, Lib.Look.BRIGHT_GREEN, Lib.Look.LOW] as Array<Number>;
    for (var i = 0; i < looks.size(); i++) {
        var own = Sets.colours(looks[i], 0, 0, sets);
        Test.assertMessage(Sets.withTime(own, looks[i], 3)[Sets.TIME] == own[Sets.TIME], "high visibility and low light keep theirs");
    }
    Test.assertMessage(Sets.timeIndex(Land.TIME_OWN) == 0 && Sets.timeIndex(Land.TIME_COLOURS[0]) == 1 && Sets.timeIndex(0x123456) == 0,
                       "the editor's swatches");
    return true;
}

// Which was changed last, setting by setting: the phone's choice of the time
// colour stands through an editor edit of the set, and the reverse
// (designs/pro/REVIEW-1.md fix 1); and the set begins with the source the
// record before the time's colour named
(:test)
function testRidgeLastChanged(logger as Logger) as Boolean {
    var keep = [Application.Properties.getValue(Sets.KEY), Application.Properties.getValue(Sets.TIME_KEY)] as Array;
    var source = Application.Storage.getValue(Sets.SOURCE);
    var clear = [Sets.ED_SEEN, Sets.PH_SEEN, Sets.TAKE] as Array<String>;
    for (var i = 0; i < clear.size(); i++) {
        Application.Storage.deleteValue(clear[i]);
    }
    Application.Storage.setValue(Sets.SOURCE, "phone");
    Application.Properties.setValue(Sets.KEY, 2);
    Application.Properties.setValue(Sets.TIME_KEY, 0);
    Test.assertMessage(Sets.chosen(4) == 2 && Sets.timeChosen() == 0, "the phone was changed last: its set, the set's own time");
    for (var i = 0; i < clear.size(); i++) {
        Application.Storage.deleteValue(clear[i]);
    }
    Application.Storage.deleteValue(Sets.SOURCE);
    Sets.prime();
    Test.assertMessage((Application.Storage.getValue(Sets.TAKE) as Array<Boolean>)[0], "no record: the editor's set, as before");
    Application.Properties.setValue(Sets.KEY, 1);
    Application.Properties.setValue(Sets.TIME_KEY, 3);
    Sets.changedOnPhone();
    Test.assertMessage(Sets.chosen(4) == 1 && Sets.timeChosen() == 3, "the phone's set and time");
    var ed = Sets.editor();
    if (ed[0] >= 0) {
        Application.Storage.setValue(Sets.ED_SEEN, [(ed[0] + 1) % 4, ed[1]] as Array<Application.Storage.ValueType>);
        Sets.changedInEditor();
        Test.assertMessage(Sets.chosen(4) == ed[0] && Sets.timeChosen() == 3, "an editor edit of the set leaves the phone's time colour");
        Application.Properties.setValue(Sets.TIME_KEY, 5);
        Sets.changedOnPhone();
        Test.assertMessage(Sets.chosen(4) == ed[0] && Sets.timeChosen() == 5, "a phone edit of the time leaves the editor's set");
        logger.debug("the editor here says style " + ed[0] + ", time colour " + ed[1]);
        if (ed[1] >= 0) {
            Application.Storage.setValue(Sets.ED_SEEN, [ed[0], (ed[1] + 1) % 9] as Array<Application.Storage.ValueType>);
            Sets.changedInEditor();
            Test.assertMessage(Sets.timeChosen() == ed[1] && Sets.chosen(4) == ed[0], "the editor's time colour");
            Application.Properties.setValue(Sets.KEY, 2);
            Sets.changedOnPhone();
            Test.assertMessage(Sets.chosen(4) == 2 && Sets.timeChosen() == ed[1], "the phone's set again, the editor's time stays");
        } else {
            Sets.changedInEditor();
            Test.assertMessage(Sets.timeChosen() == 5, "no colour from the editor: the phone's time stays");
        }
    } else {
        logger.debug("no watch face editor on this watch: the phone's alone");
    }
    Application.Properties.setValue(Sets.KEY, (keep[0] instanceof Number) ? keep[0] as Number : 0);
    Application.Properties.setValue(Sets.TIME_KEY, (keep[1] instanceof Number) ? keep[1] as Number : 0);
    for (var i = 0; i < clear.size(); i++) {
        Application.Storage.deleteValue(clear[i]);
    }
    if (source == null) {
        Application.Storage.deleteValue(Sets.SOURCE);
    } else {
        Application.Storage.setValue(Sets.SOURCE, source as String);
    }
    return true;
}

// The Sun's label counts to the next rising or setting by default (the
// owner, 2026-11-26), in whole minutes rounded down: at the minute's
// boundaries, as the day's sunset passes, and after it to tomorrow's
// sunrise; the clock time is the other choice (designs/preview_ridge.py
// --values: sunset 16:48:45, sunrise 07:23:06 on the sample day)
(:test)
function testRidgeSunCountdown(logger as Logger) as Boolean {
    Test.assertMessage(Scene.span(22305).equals("6H 11M") && Scene.span(2520).equals("42M") && Scene.span(3600).equals("1H 0M")
                       && Scene.span(3599).equals("59M") && Scene.span(60).equals("1M"), "the count, no words");
    var dc = RidgeTest.screen();
    var view = new RidgeView();
    view.onLayout(dc);
    view.setLook(Lib.Look.YOURS, 0, 0);
    view.setAwake(true);
    var d = RidgeTest.DEC15;
    // hh:mm on the sample day (minutes past midnight), the count beside
    // the small sun, and whether that sun rises (no words: the owner,
    // 2026-11-29)
    var at = [[10 * 60 + 37, "6H 11M", false], [15 * 60 + 48, "1H 0M", false], [15 * 60 + 49, "59M", false],
              [16 * 60 + 47, "1M", false], [16 * 60 + 48, "NOW", false], [16 * 60 + 49, "14H 34M", true],
              [23 * 60 + 59, "7H 24M", true], [7 * 60 + 20, "2M", true], [7 * 60 + 21, "1M", true]] as Array<Array>;
    for (var i = 0; i < at.size(); i++) {
        var t = d + (at[i][0] as Number) * 60;
        view.setMoment(t, d, -18000, 39.1, -77.6, true, true);
        view.onUpdate(dc);
        view.onUpdate(dc);           // a start may work the sky out on its second frame (Fathom)
        var said = view.sunCount();
        var want = at[i][1] as String;
        Test.assertMessage(said != null && said.equals(want), (at[i][0] as Number).toString() + ": " + said + ", not " + want);
        var sun = view.sun;
        Test.assertMessage(sun != null && sun.nextIsRise == (at[i][2] as Boolean), (at[i][0] as Number).toString() + ": the sun's icon "
                           + ((at[i][2] as Boolean) ? "rises" : "sets"));
    }
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, true, true);
    view.setClockLabel(true);
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage("16:48".equals(view.sunCount()), "the clock time, the other choice: " + view.sunCount());
    view.setClockLabel(false);
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, false, true);
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(view.sunCount() == null, "nowhere known: no count");
    view.release();
    return true;
}

// Lib.SunPath keeps the day's rising and setting in Storage, so a start
// reads them rather than working them out again (110 ms on the fēnix 8);
// another day or place works them out anew
(:test)
function testSunPathKeepsTheDay(logger as Logger) as Boolean {
    var d = RidgeTest.DEC15;
    Application.Storage.deleteValue(Lib.SunPath.KEPT);
    Lib.SunPath._day = -1;
    var s = Lib.SunPath.at(RidgeTest.LAT, RidgeTest.LON, d + 38220, d);
    var today = Lib.SunPath.today();
    var kept = Application.Storage.getValue(Lib.SunPath.KEPT) as Array;
    Test.assertMessage(kept != null && kept.size() == 8 && (kept[7] as Boolean) == Lib.SunPath.facesNorth(RidgeTest.LAT, d) && (kept[0] as Number) == d && (kept[3] as Number?) == today[0] && (kept[4] as Number?) == today[1],
                       "worked out and kept");
    Test.assertMessage(today[0] != null && today[1] != null && s.next == today[1], "10:37: the next is today's setting");
    // a start: nothing in memory, the day read back as kept
    Application.Storage.setValue(Lib.SunPath.KEPT, [d, RidgeTest.LAT, RidgeTest.LON, 111, 222, null, false] as Array<Application.Storage.ValueType>);
    Lib.SunPath._day = -1;
    Lib.SunPath.at(RidgeTest.LAT, RidgeTest.LON, d + 38220, d);
    Test.assertMessage(Lib.SunPath.today()[0] == 111 && Lib.SunPath.today()[1] == 222, "read as kept, not worked out");
    // after sunset tomorrow's rising is worked out once and kept with the day
    Lib.SunPath._day = -1;
    Application.Storage.deleteValue(Lib.SunPath.KEPT);
    s = Lib.SunPath.at(RidgeTest.LAT, RidgeTest.LON, d + 80000, d);
    kept = Application.Storage.getValue(Lib.SunPath.KEPT) as Array;
    Test.assertMessage(s.nextIsRise && s.next != null && (kept[5] as Number?) == s.next && (kept[6] as Boolean), "tomorrow's rising kept");
    // another place: worked out anew
    Lib.SunPath.at(-33.9, 18.4, d + 38220, d);
    kept = Application.Storage.getValue(Lib.SunPath.KEPT) as Array;
    Test.assertMessage(((kept[1] as Float) + 33.9).abs() < 0.001 && (kept[3] as Number?) != today[0], "another place, another day's events");
    Application.Storage.deleteValue(Lib.SunPath.KEPT);
    Lib.SunPath._day = -1;
    return true;
}

// Lib.Device's kept flags: a start answers from them (5 ms, not the 27 to
// 33 of asking the watch) for KEEP ms, then asks; asking keeps them anew
// where they changed. Lib.Location's place as one record, the old two
// keys read until it is next saved.
(:test)
function testDeviceAndPlaceKept(logger as Logger) as Boolean {
    Application.Storage.deleteValue(Lib.Device.QUICK);
    Lib.Device._held = null;
    Lib.Device._kept = null;
    Lib.Device._keptSince = -1;
    var asked = Lib.Device.asked;
    var real = System.getDeviceSettings();
    Test.assertMessage(Lib.Device.flag(Lib.Device.IS24) == real.is24Hour && Lib.Device.asked == asked + 1, "nothing kept: asked");
    var kept = Application.Storage.getValue(Lib.Device.QUICK) as Array;
    Test.assertMessage(kept != null && kept.size() == Lib.Device.FLAGS && (kept[0] as Boolean) == real.is24Hour, "and kept");
    // a start: the kept ones answer, the watch is not asked
    Application.Storage.setValue(Lib.Device.QUICK, [!real.is24Hour, true, false, false, true, 125] as Array<Application.Storage.ValueType>);
    Lib.Device._held = null;
    Lib.Device._kept = null;
    Lib.Device._keptSince = -1;
    asked = Lib.Device.asked;
    Test.assertMessage(Lib.Device.flag(Lib.Device.IS24) == !real.is24Hour && Lib.Device.flag(Lib.Device.BURN_IN) && Lib.Device.asked == asked,
                       "a start answers as kept");
    var scale = Lib.Device.textScale();
    Test.assertMessage(scale > 1.249 && scale < 1.251 && Lib.Device.asked == asked, "the wearer's text size as kept, not asked");
    var quick = Lib.Device.quick();
    Test.assertMessage(quick != null && ((quick as Array)[1] as Boolean), "the face's two");
    // KEEP ms on: asked, and kept anew
    Lib.Device._keptSince = System.getTimer() - Lib.Device.KEEP - 1;
    Test.assertMessage(Lib.Device.flag(Lib.Device.IS24) == real.is24Hour && Lib.Device.asked == asked + 1, "then asked");
    kept = Application.Storage.getValue(Lib.Device.QUICK) as Array;
    Test.assertMessage((kept[0] as Boolean) == real.is24Hour, "and kept anew");
    Test.assertMessage(kept.size() == Lib.Device.FLAGS, "the text size kept with them");
    var keptScale = kept[kept.size() - 1];
    Test.assertMessage((keptScale instanceof Number) ? true : false, "as hundredths");
    var now = Lib.Device.textScale();
    Test.assertMessage(now > 0.0 && (now - Lib.Device.scaleOf(real)).abs() < 0.001, "asked: the watch's own text size");
    Application.Storage.deleteValue(Lib.Device.QUICK);
    Lib.Device._held = null;
    Lib.Device._kept = null;
    Lib.Device._keptSince = -1;

    // the place
    Application.Storage.deleteValue(Lib.Location.KEY);
    Application.Storage.setValue(Lib.Location.LAT_KEY, 39.1);
    Application.Storage.setValue(Lib.Location.LON_KEY, -77.6);
    Lib.Location._kept = null;                         // as a start finds it: nothing kept in this run
    var where = Lib.Location.saved();
    Test.assertMessage(where != null && (where[0] - 39.1).abs() < 0.001 && (where[1] + 77.6).abs() < 0.001, "the old two keys read");
    Lib.Location.remember([51.5, -0.1] as [Float, Float]);
    where = Lib.Location.saved();
    Test.assertMessage(where != null && (where[0] - 51.5).abs() < 0.001 && Application.Storage.getValue(Lib.Location.KEY) instanceof Array,
                       "saved as one record, and read from it");
    Application.Storage.deleteValue(Lib.Location.KEY);
    Application.Storage.deleteValue(Lib.Location.LAT_KEY);
    Application.Storage.deleteValue(Lib.Location.LON_KEY);
    Lib.Location._kept = null;
    return true;
}

// A wake's first frame takes the watch's settings as held, however old,
// not asked again (170 ms and more after a pause): the face tells Lib.Device
// it woke, first thing in onExitSleep
(:test)
function testRidgeWakeAsksNothing(logger as Logger) as Boolean {
    var view = new RidgeView();
    Lib.Device.settings();
    Lib.Device._at = System.getTimer() - Lib.Device.KEEP - 1;   // held, but long ago
    Lib.Device._woke = null;
    var asked = Lib.Device.asked;
    view.onExitSleep();
    Lib.Device.settings();
    Test.assertMessage(Lib.Device.asked == asked, "the wake's first frame asked the watch for its settings");
    Lib.Device._woke = null;                                    // no wake left for the tests after it
    return true;
}

// Lib.Location keeps the place it last saved or read: a call that finds the
// place where it was reads no Storage (5 ms a read on the fēnix 8, once a
// minute per face, in standby too), the first in a run reads it once, and a
// move of about 5 km from the saved place is saved. Storage is changed
// behind its back here to show what was read: a read would see it.
(:test)
function testPlaceKept(logger as Logger) as Boolean {
    Application.Storage.deleteValue(Lib.Location.KEY);
    Application.Storage.deleteValue(Lib.Location.LAT_KEY);
    Application.Storage.deleteValue(Lib.Location.LON_KEY);
    Lib.Location._kept = null;
    // nothing saved: the first place is saved, and kept
    Lib.Location.remember([51.5, -0.1] as [Float, Float]);
    var record = Application.Storage.getValue(Lib.Location.KEY) as Array?;
    Test.assertMessage(record != null && ((record[0] as Float) - 51.5).abs() < 0.001, "the first place saved");
    var kept = Lib.Location._kept;
    Test.assertMessage(kept != null && (kept[0] - 51.5).abs() < 0.001 && (kept[1] + 0.1).abs() < 0.001, "and kept");
    // the same place again: Storage not read (the record taken away is not
    // seen, so nothing is written back)
    Application.Storage.deleteValue(Lib.Location.KEY);
    Lib.Location.remember([51.52, -0.11] as [Float, Float]);
    Test.assertMessage(Application.Storage.getValue(Lib.Location.KEY) == null, "the same place: no read, no write");
    var where = Lib.Location.saved();
    Test.assertMessage(where != null && (where[0] - 51.5).abs() < 0.001, "saved() answers from what is kept");
    // a drift is measured from the saved place, not the last seen
    Lib.Location.remember([51.54, -0.1] as [Float, Float]);
    Test.assertMessage(Application.Storage.getValue(Lib.Location.KEY) == null, "4 km on from the saved place: still the same");
    // moved: saved, and the new place kept
    Lib.Location.remember([48.85, 2.35] as [Float, Float]);
    record = Application.Storage.getValue(Lib.Location.KEY) as Array?;
    Test.assertMessage(record != null && ((record[0] as Float) - 48.85).abs() < 0.001 && ((record[1] as Float) - 2.35).abs() < 0.001,
                       "moved: saved");
    kept = Lib.Location._kept;
    Test.assertMessage(kept != null && (kept[0] - 48.85).abs() < 0.001, "and kept");
    // a start (nothing kept in the run): the record read once, then kept
    Application.Storage.setValue(Lib.Location.KEY, [39.1, -77.6] as Array<Application.Storage.ValueType>);
    Lib.Location._kept = null;
    Lib.Location.remember([39.12, -77.61] as [Float, Float]);
    record = Application.Storage.getValue(Lib.Location.KEY) as Array?;
    Test.assertMessage(record != null && ((record[0] as Float) - 39.1).abs() < 0.001, "a start: the saved place read, the same place not written");
    kept = Lib.Location._kept;
    Test.assertMessage(kept != null && (kept[0] - 39.1).abs() < 0.001, "the record read is kept");
    Application.Storage.deleteValue(Lib.Location.KEY);
    Lib.Location.remember([39.12, -77.61] as [Float, Float]);
    Test.assertMessage(Application.Storage.getValue(Lib.Location.KEY) == null, "and not read again");
    // saved() at a start reads the record once and keeps it too
    Application.Storage.setValue(Lib.Location.KEY, [35.7, 139.7] as Array<Application.Storage.ValueType>);
    Lib.Location._kept = null;
    where = Lib.Location.saved();
    Test.assertMessage(where != null && (where[0] - 35.7).abs() < 0.001 && Lib.Location._kept != null, "saved() at a start: read and kept");
    Application.Storage.deleteValue(Lib.Location.KEY);
    Lib.Location._kept = null;
    return true;
}

// Lib.Slots asks the activity monitor once for the slots read together
// (2.7 ms an asking on the fēnix 8, six slots on some faces): kept
// MONITOR_KEEP ms, then asked afresh; the resting rate and the heart rate
// zones kept PROFILE_EVERY ms
(:test)
function testSlotsAskOnce(logger as Logger) as Boolean {
    Lib.Slots._monitor = null;
    var first = Lib.Slots.monitor();
    var at = Lib.Slots._monitorAt;
    Test.assertMessage(Lib.Slots.monitor() == first && Lib.Slots._monitorAt == at, "read again at once: the same, not asked");
    Lib.Slots._monitorAt = System.getTimer() - Lib.Slots.MONITOR_KEEP - 1;
    Lib.Slots.monitor();
    Test.assertMessage(System.getTimer() - Lib.Slots._monitorAt <= Lib.Slots.MONITOR_KEEP, "then asked afresh");
    var steps = Lib.Slots.read(Lib.Slots.STEPS, new Complications.Id(Complications.COMPLICATION_TYPE_STEPS));
    Test.assertMessage(steps[0].length() > 0, "the steps: a value or dashes");
    // the profile: asked once, then as kept
    Lib.Slots._profileAt = null;
    Lib.Slots.heartFraction(120);
    var asked = Lib.Slots._profileAt;
    Test.assertMessage(asked != null, "the profile asked");
    Lib.Slots._resting = 60;
    Lib.Slots._most = 180;
    var f = Lib.Slots.heartFraction(120);
    Test.assertMessage(f != null && (f - 0.5).abs() < 0.001 && Lib.Slots._profileAt == asked, "then as kept, not asked");
    Lib.Slots._profileAt = null;
    Lib.Slots._monitor = null;
    return true;
}

// Wheelchair mode: the steps and their goal are zeroes and the pushes hold
// the day's count, which a Steps slot then shows. Recovery on a watch with
// no field for it (the Venu 3): the complication's minutes as hours,
// rounded up
(:test)
function testSlotsPushesAndRecovery(logger as Logger) as Boolean {
    Test.assertMessage(Lib.Slots.wheeled(0, 0, 1200, 3000), "steps and goal zeroes, pushes counted: the pushes");
    Test.assertMessage(Lib.Slots.wheeled(0, 0, 0, 3000), "the morning: no push yet, their goal set");
    Test.assertMessage(!Lib.Slots.wheeled(0, 0, 0, 0) && !Lib.Slots.wheeled(0, 0, null, null) && !Lib.Slots.wheeled(null, null, null, null),
                       "nothing counted: the steps");
    Test.assertMessage(!Lib.Slots.wheeled(4200, 7500, null, null) && !Lib.Slots.wheeled(0, 7500, 10, 3000),
                       "a step goal: the steps");
    Test.assertMessage(Lib.Slots.hoursOf(null) == null && Lib.Slots.hoursOf(0) == 0 && Lib.Slots.hoursOf(-5) == 0, "none, recovered");
    Test.assertMessage(Lib.Slots.hoursOf(1) == 1 && Lib.Slots.hoursOf(60) == 1 && Lib.Slots.hoursOf(61) == 2 && Lib.Slots.hoursOf(36 * 60) == 36,
                       "minutes to hours, rounded up");
    var r = Lib.Slots.read(Lib.Slots.RECOVERY, new Complications.Id(Complications.COMPLICATION_TYPE_RECOVERY_TIME));
    Test.assertMessage(r[0].length() > 0 && (r[0].equals("--") ? r[1].equals("") : r[1].equals("H")), "recovery: hours, or dashes");
    return true;
}

// Another app's reading, or a Garmin one with no kind of its own, in the
// watch's units: a value given with one of Complications' units (metres,
// metres a second, degrees Celsius, grams) converted to the settings, and
// Garmin's weekly distances (metres), race predictions (seconds) and race
// paces (metres a second) the same; a unit given as text, as it comes
(:test)
function testSlotsConverted(logger as Logger) as Boolean {
    var metric = Lib.Device.flag(Lib.Device.DISTANCE_METRIC);
    var feet = Lib.Device.flag(Lib.Device.FEET);
    var app = Complications.COMPLICATION_TYPE_INVALID;   // another app's
    var r = Lib.Slots.converted(Complications.COMPLICATION_TYPE_WEEKLY_RUN_DISTANCE, null, 23456.0);
    Test.assertMessage(r != null && r[0].equals(Lib.Fmt.distanceValue(2345600)) && r[1].equals(metric ? "KM" : "MI"), "the weekly distance: " + r);
    r = Lib.Slots.converted(Complications.COMPLICATION_TYPE_RACE_PREDICTOR_5K, null, 1534);
    Test.assertMessage(r != null && r[0].equals("25:34") && r[1].equals(""), "5K predicted: 25:34, " + r);
    r = Lib.Slots.converted(Complications.COMPLICATION_TYPE_RACE_PREDICTOR_MARATHON, null, 13512);
    Test.assertMessage(r != null && r[0].equals("3:45:12"), "the marathon: 3:45:12, " + r);
    r = Lib.Slots.converted(Complications.COMPLICATION_TYPE_RACE_PACE_PREDICTOR_5K, null, 3.3);
    Test.assertMessage(r != null && r[0].equals(metric ? "5:03" : "8:08"), "the 5K pace a kilometre or a mile: " + r);
    r = Lib.Slots.converted(Complications.COMPLICATION_TYPE_RACE_PACE_PREDICTOR_5K, null, 0.0);
    Test.assertMessage(r != null && r[0].equals("--"), "no pace: dashes");
    r = Lib.Slots.converted(app, Complications.UNIT_TEMPERATURE, 20.0);
    Test.assertMessage(r != null && r[0].equals(Lib.Fmt.temperatureValue(20.0) + "°"), "a temperature in the watch's unit: " + r);
    r = Lib.Slots.converted(app, Complications.UNIT_ELEVATION, 100.0);
    Test.assertMessage(r != null && r[0].equals(feet ? "328" : "100") && r[1].equals(feet ? "FT" : "M"), "an elevation: " + r);
    r = Lib.Slots.converted(app, Complications.UNIT_SPEED, 10.0);
    Test.assertMessage(r != null && r[0].equals(metric ? "36.0" : "22.4") && r[1].equals(metric ? "KM/H" : "MPH"), "a speed: " + r);
    r = Lib.Slots.converted(app, Complications.UNIT_DISTANCE, 1609.344);
    Test.assertMessage(r != null && r[0].equals(Lib.Fmt.distanceValue(160934)), "a distance: " + r);
    Test.assertMessage(Lib.Slots.converted(app, "mg", 5.5) == null && Lib.Slots.converted(app, null, 42) == null
                       && Lib.Slots.converted(app, Complications.UNIT_INVALID, 3) == null, "as it comes");
    Test.assertMessage(Lib.Slots.converted(Complications.COMPLICATION_TYPE_WEEKLY_RUN_DISTANCE, "km", 23.5) == null,
                       "a unit as text: the value as it is to be shown");
    Test.assertMessage(Lib.Slots.race(59).equals("0:59") && Lib.Slots.race(3600).equals("1:00:00") && Lib.Slots.race(-3).equals("0:00"),
                       "a race's time");
    return true;
}

// The phone's weather hours old: not shown as now (Lib.Slots), and its
// point gives way to a newer one (Lib.Location; Lib.Sun the same)
(:test)
function testWeatherHoursOld(logger as Logger) as Boolean {
    var now = Time.now().value();
    Test.assertMessage(!Lib.Location.stale(0, now), "observed when, not known: as it comes");
    Test.assertMessage(!Lib.Location.stale(now - 3600, now) && !Lib.Location.stale(now + 60, now), "an hour old: the weather's");
    Test.assertMessage(Lib.Location.stale(now - Lib.Location.STALE, now) && Lib.Location.stale(now - 2 * 86400, now), "hours old: stale");
    var cc = Lib.Slots.conditions();
    if (cc != null) {
        var seen = cc.observationTime;
        Test.assertMessage(seen == null || now - seen.value() < Lib.Slots.STALE, "the conditions: never hours old");
    }
    var t = Lib.Slots.temperature();
    Test.assertMessage(t[0].length() > 0, "the temperature: a value or dashes");
    var where = Lib.Location.live();
    Test.assertMessage(where == null || (where[0].abs() <= 90.0 && where[1].abs() <= 180.0), "a place, or none");
    var sun = Lib.Sun.today();
    Test.assertMessage(sun.size() == 2, "the Sun's day");
    return true;
}

// Lib.Daily's weather readings (Today's and Strata's rain, humidity, wind
// and temperature) keep the same age as Lib.Slots': none from conditions
// hours old, so none is shown beside another's dashes
(:test)
function testDailyWeatherHoursOld(logger as Logger) as Boolean {
    var now = Time.now().value();
    Test.assertMessage(!Lib.Daily.stale(now - 3600, now) && !Lib.Daily.stale(now + 60, now), "an hour old: the weather's");
    Test.assertMessage(Lib.Daily.stale(now - Lib.Daily.STALE, now) && Lib.Daily.stale(now - 2 * 86400, now), "hours old: none");
    Test.assertMessage(Lib.Daily.STALE == Lib.Slots.STALE, "the same age as the slots' temperature");
    var cc = Lib.Daily.conditions();
    if (cc != null) {
        var seen = cc.observationTime;
        Test.assertMessage(seen == null || now - seen.value() < Lib.Daily.STALE, "the conditions: never hours old");
    } else {
        Test.assertMessage(Lib.Daily.temperatureCelsius() == null && Lib.Daily.rainChance() == null && Lib.Daily.humidity() == null
                           && Lib.Daily.windSpeed() == null && Lib.Daily.wind()[0].equals("--"), "no weather, or hours old: none of it");
    }
    return true;
}

// Wheelchair mode in Lib.Daily's steps (the number faces' and Strata's): the
// pushes stand for the steps exactly where a Steps slot shows them
(:test)
function testDailyPushes(logger as Logger) as Boolean {
    var cases = [[0, 0, 1200, 3000], [0, 0, 0, 3000], [0, 0, 0, 0], [0, 0, null, null], [null, null, null, null],
                 [4200, 7500, null, null], [0, 7500, 10, 3000]] as Array<Array<Number?>>;
    for (var i = 0; i < cases.size(); i++) {
        var c = cases[i];
        Test.assertMessage(Lib.Daily.wheeled(c[0], c[1], c[2], c[3]) == Lib.Slots.wheeled(c[0], c[1], c[2], c[3]), "case " + i + ": as a Steps slot");
    }
    Test.assertMessage(Lib.Daily.wheeled(0, 0, 1200, 3000) && !Lib.Daily.wheeled(4200, 7500, null, null), "the pushes, else the steps");
    var steps = Lib.Daily.steps();
    Test.assertMessage(steps == null || steps >= 0, "a count, or none");
    return true;
}

// A day's history a sample every 200 s, with none of it for the hours the
// watch was off the wrist: as the watch hands them out, one at a time
(:test)
class GapSample {
    var when as Time.Moment;
    var data as Float?;

    function initialize(t as Number, v as Float?) {
        when = new Time.Moment(t);
        data = v;
    }
}

(:test)
class GapHistory {
    private var _i as Number = 0;
    private var _off as Number;        // the samples with no height: from here,
    private var _on as Number;         // to before here

    function initialize(off as Number, on as Number) {
        _off = off;
        _on = on;
    }

    function getOldestSampleTime() as Time.Moment {
        return new Time.Moment(100000);
    }

    function getNewestSampleTime() as Time.Moment {
        return new Time.Moment(100000 + 299 * 200);
    }

    function next() as GapSample? {
        if (_i >= 300) {
            return null;
        }
        var i = _i;
        _i++;
        return new GapSample(100000 + i * 200, (i >= _off && i < _on) ? null : 300.0 + i);
    }
}

// The climb goes on past a stretch with no heights (the watch off the
// wrist), to where you are now; it ended at the first eight samples without
(:test)
function testClimbOverAGap(logger as Logger) as Boolean {
    var gaps = [[100, 180], [0, 30], [260, 300]] as Array<Array<Number> >;
    for (var g = 0; g < gaps.size(); g++) {
        var trace = new Climb.Trace((new GapHistory(gaps[g][0], gaps[g][1]) as Object) as SensorHistory.SensorHistoryIterator, null, null);
        Test.assertMessage(trace.any(), "a history, gap " + g);
        var steps = 0;
        while (!trace.step(40) && steps < 40) {
            steps++;
        }
        Test.assertEqualMessage(trace.controls.size(), Climb.CONTROLS, "every control read, gap " + g);
        var last = trace.controls[Climb.CONTROLS - 1];
        var want = (gaps[g][1] == 300) ? 559.0 : 599.0;
        Test.assertMessage((last - want).abs() < 1.0, "it ends at the last height known: " + last);
    }
    return true;
}
