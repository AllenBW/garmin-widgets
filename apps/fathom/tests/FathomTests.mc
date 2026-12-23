import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// Fathom's tests: every state drawn on every look, and the face's own
// arithmetic (Water, Sets) held to the values the preview prints
// (designs/preview_fathom.py --values). The sky's own tests are Ridge's
// (apps/ridge/tests): Fathom links the same Lib modules, so it does not run
// them again.

(:test)
module FathomTest {

    const DEC15 = 1797310800;    // 39.1 N 77.6 W, 15 December 2026, 00:00 at UTC-5
    const CAPE = 1797285600;     // 33.9 S 18.4 E, 15 December 2026, 00:00 at UTC+2
    const JUN21 = 1781996400;    // Tromsø, 69.6 N 19.0 E, 21 June 2026, 00:00 at UTC+1

    function screen() as Dc {
        var settings = System.getDeviceSettings();
        return (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
                as Graphics.BufferedBitmap).getDc();
    }

    function near(a as Numeric, b as Numeric, by as Numeric) as Boolean {
        return (a - b).abs() <= by;
    }

    function joined(a as Array<Number>) as String {
        var s = "";
        for (var i = 0; i < a.size(); i++) {
            s += ((i > 0) ? "," : "") + a[i];
        }
        return s;
    }

    // One update, timed
    function timed(view as FathomView, dc as Dc) as Number {
        var started = System.getTimer();
        view.onUpdate(dc);
        return System.getTimer() - started;
    }

    // One update: every frame draws the whole face, so one settles it
    function settle(view as FathomView, dc as Dc) as Number {
        return timed(view, dc);
    }
}

// Every state on every look: day, low Sun, the afterglow, night with the
// Moon up and down, no location, the midnight Sun, the southern
// hemisphere, and standby of day, night and nowhere known
(:test)
function testFathomDrawsEveryState(logger as Logger) as Boolean {
    var dc = FathomTest.screen();
    var view = new FathomView();
    view.onLayout(dc);
    var d = FathomTest.DEC15;
    var j = FathomTest.JUN21;
    var c = FathomTest.CAPE;
    // now, the day's start, zone, latitude, longitude, located, awake
    var states = [
        [d + 38220, d, -18000, 39.1, -77.6, 1, 1],     // 10:37, the sample
        [d + 56400, d, -18000, 39.1, -77.6, 1, 1],     // 15:40, the Sun low
        [d + 61500, d, -18000, 39.1, -77.6, 1, 1],     // 17:05, the afterglow
        [d + 75900, d, -18000, 39.1, -77.6, 1, 1],     // 21:05, the Moon up
        [d + 10800, d, -18000, 39.1, -77.6, 1, 1],     // 03:00, the Moon down
        [d + 38220, d, -18000, 39.1, -77.6, 0, 1],     // no location
        [j + 83400, j, 3600, 69.6, 19.0, 1, 1],        // Tromsø, 23:10 in June: the midnight Sun
        [c + 38220, c, 7200, -33.9, 18.4, 1, 1],       // Cape Town 10:37: facing north
        [d + 38220, d, -18000, 39.1, -77.6, 1, 0],     // standby by day
        [d + 75900, d, -18000, 39.1, -77.6, 1, 0],     // standby at night
        [d + 38220, d, -18000, 39.1, -77.6, 0, 0]      // standby, no location
    ] as Array<Array<Numeric> >;
    // look, set, day, the time's colour (0 the set's own)
    var looks = [[Lib.Look.YOURS, 0, 0, 0], [Lib.Look.YOURS, 1, 0, 0], [Lib.Look.YOURS, 2, 0, 0], [Lib.Look.YOURS, 3, 0, 0],
                 [Lib.Look.BRIGHT, 0, 0, 0], [Lib.Look.BRIGHT_BLUE, 0, 0, 0], [Lib.Look.BRIGHT_GREEN, 0, 0, 0], [Lib.Look.LOW, 0, 0, 0],
                 [Lib.Look.DAILY, 0, 0, 0], [Lib.Look.DAILY, 0, 1, 0], [Lib.Look.DAILY, 0, 2, 0], [Lib.Look.DAILY, 0, 3, 0],
                 [Lib.Look.YOURS, 0, 0, 1], [Lib.Look.YOURS, 2, 0, 4], [Lib.Look.DAILY, 0, 1, 8], [Lib.Look.BRIGHT, 0, 0, 3]] as Array<Array<Number> >;
    var w = view.w;
    var worst = 0;
    for (var l = 0; l < looks.size(); l++) {
        view.setLook(looks[l][0], looks[l][1], looks[l][2], looks[l][3]);
        for (var i = 0; i < states.size(); i++) {
            var s = states[i];
            view.setAwake(s[6] == 1);
            view.setMoment(s[0] as Number, s[1] as Number, s[2] as Number, (s[3] as Float).toFloat(), (s[4] as Float).toFloat(), s[5] == 1, l % 2 == 0);
            var paints = view.paints();
            var took = FathomTest.settle(view, dc);
            worst = (took > worst) ? took : worst;
            if (s[6] == 1) {                   // standby works nothing out: the sky stays as the last awake frame left it
                Test.assertMessage((view.sun != null) == (s[5] == 1), "state " + i + ": a Sun only where the place is known");
            } else {
                Test.assertMessage(view.paints() == paints, "state " + i + ": no light worked out in standby");
            }
            Test.assertMessage(view.standby == (s[6] == 0), "state " + i + ": standby");
            if (l == 0) {
                var light = view.light();
                var moon = view.moon;
                if (i == 0) {
                    Test.assertMessage(light[0] == 1 && light[1] == 0xFFB03C, "10:37: amber shafts");
                    Test.assertMessage(light[2] == (0.4463 * w + 0.5).toNumber() || light[2] == (0.4463 * w - 0.5).toNumber(), "10:37: in left of the middle, " + light[2]);
                    Test.assertMessage(light[3] == 20 && light[4] == 33, "10:37: 20 degrees to the right, 0.33 deep: " + FathomTest.joined(light));
                } else if (i == 1) {
                    Test.assertMessage(light[0] == 1 && light[1] != 0xFFB03C && light[3] < 0, "15:40: orange, leaning left");
                } else if (i == 2) {
                    Test.assertMessage(light[0] == 0 && light[5] != 0, "17:05: no shafts, the afterglow's glint");
                } else if (i == 3) {
                    Test.assertMessage(moon != null && FathomTest.near(moon.alt, 20.13, 0.3), "21:05: the Moon 20 up");
                    Test.assertMessage(light[0] == 1 && light[1] == 0x303745 && light[3] == -41 && light[4] == 29, "and its light, from the right: " + FathomTest.joined(light));
                } else if (i == 4) {
                    Test.assertMessage(moon != null && moon.alt < 0.0 && light[0] == 0 && light[5] == 0, "03:00: the Moon is down, dark water");
                } else if (i == 5) {
                    Test.assertMessage(light[0] == 0 && light[5] == 0, "nowhere known: no light");
                } else if (i == 6) {
                    var sun = view.sun;
                    Test.assertMessage(sun != null && sun.next == null && light[0] == 1, "the midnight Sun: shafts, no label");
                } else if (i == 7) {
                    var sun = view.sun;
                    Test.assertMessage(sun != null && sun.north && light[0] == 1 && light[2] > w / 2 && light[3] == -21 && light[4] == 58,
                                       "Cape Town faces north: in right of the middle, leaning left: " + FathomTest.joined(light));
                }
            }
        }
        view.release();
    }
    logger.debug("the slowest update of " + (looks.size() * states.size()) + " states: " + worst + " ms");

    // the updates by kind, on a fresh view: the painting one, a still one,
    // the next minute with the light a step on or not, standby
    view = new FathomView();
    view.onLayout(dc);
    view.setLook(Lib.Look.YOURS, 0, 0, 0);
    view.setAwake(true);
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, true, true);
    var first = FathomTest.timed(view, dc);
    Test.assertMessage(view.paints() == 1 && !view.turningOn() && view.sun != null && view.light()[0] == 1,
                       "a start's first frame is the whole face, the light worked out");
    logger.debug("START: the first frame, the whole face " + first + " ms");
    logger.debug("nothing new: " + FathomTest.timed(view, dc) + " ms");
    Test.assertMessage(view.paints() == 1, "the light worked out once a minute");
    // a wake: standby, then awake; the whole face on the first frame
    view.setAwake(false);
    view.onUpdate(dc);
    view.setMoment(d + 38220 + 30, d, -18000, 39.1, -77.6, true, true);
    view.onExitSleep();
    first = FathomTest.timed(view, dc);
    Test.assertMessage(!view.turningOn() && view.light()[0] == 1, "a wake: the whole face at once, the light with it");
    logger.debug("WAKE: the first frame " + first + " ms");
    var painted = 0;
    for (var m = 1; m <= 10; m++) {
        view.setMoment(d + 38220 + 60 * m, d, -18000, 39.1, -77.6, true, true);
        var before = view.paints();
        var took = FathomTest.settle(view, dc);
        if (view.paints() > before) {
            painted += 1;
        }
        logger.debug("10:" + (37 + m) + ", " + ((view.paints() > before) ? "the light moved" : "the same light") + ": " + took + " ms");
    }
    logger.debug("the light moved in " + painted + " of 10 minutes");
    Test.assertMessage(painted >= 1 && painted <= 10, "the scene moves with the light");
    view.setMoment(d + 75900, d, -18000, 39.1, -77.6, true, true);
    logger.debug("21:05, the Moon worked out: " + FathomTest.timed(view, dc) + " ms");
    view.setAwake(false);
    logger.debug("standby: " + FathomTest.timed(view, dc) + " ms");
    view.release();
    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    return true;
}

// The water's arithmetic: the angle it bends the light to, how far a shaft
// leans, how deep the light reaches, where it comes in
(:test)
function testFathomWater(logger as Logger) as Boolean {
    Test.assertMessage(FathomTest.near(Water.bend(0.0), 48.607, 0.002), "on the horizon: 48.6 degrees, the most there is");
    Test.assertMessage(FathomTest.near(Water.bend(-3.0), 48.607, 0.002), "never more");
    Test.assertMessage(FathomTest.near(Water.bend(10.0), 47.628, 0.002), "10 degrees up");
    Test.assertMessage(FathomTest.near(Water.bend(24.3), 43.135, 0.002), "the sample's 24.3");
    Test.assertMessage(FathomTest.near(Water.bend(45.0), 32.037, 0.002), "45");
    Test.assertMessage(FathomTest.near(Water.bend(70.0), 14.867, 0.002), "70");
    Test.assertMessage(FathomTest.near(Water.bend(90.0), 0.0, 0.002), "overhead: straight down");
    Test.assertMessage(FathomTest.near(Water.lean(0.0, -90.0), 1.1345, 0.0005), "light from the left on the horizon: down and to the right");
    Test.assertMessage(FathomTest.near(Water.lean(45.0, 90.0), -0.6258, 0.0005), "from the right at 45: to the left");
    Test.assertMessage(FathomTest.near(Water.lean(24.26, -22.33), 0.3562, 0.002), "the sample: 0.356 across for each down");
    Test.assertMessage(FathomTest.near(Water.lean(30.0, 0.0), 0.0, 0.0001), "light from straight ahead: straight down the screen");
    Test.assertMessage(Water.degrees(0.3562) == 20 && Water.degrees(-0.8832) == -41 && Water.degrees(0.0) == 0, "in whole degrees");
    Test.assertMessage(FathomTest.near(Water.reach(0.0), 0.10, 0.0001) && FathomTest.near(Water.reach(-4.0), 0.10, 0.0001), "low light: 0.10 deep");
    Test.assertMessage(FathomTest.near(Water.reach(24.3), 0.3263, 0.0005) && FathomTest.near(Water.reach(90.0), 0.65, 0.0001), "high light: deeper");
    Test.assertMessage(FathomTest.near(Water.entry(-0.1789), 0.4463, 0.0002) && FathomTest.near(Water.entry(-3.0), 0.2, 0.00001) && FathomTest.near(Water.entry(2.0), 0.8, 0.00001),
                       "where it comes in, held to the frame");

    // the light: the Sun, nothing in the afterglow, the Moon, then dark
    var d = FathomTest.DEC15;
    var s = Lib.SunPath.at(39.1, -77.6, d + 38220, d);
    var l = Water.light(s, null, 39.1);
    Test.assertMessage(l != null && (l[0] as Number) == 0xFFB03C && FathomTest.near(l[1] as Float, 1.0, 0.0001) && !(l[5] as Boolean), "10:37: the Sun, amber, full");
    if (l != null) {
        Test.assertMessage(FathomTest.near(l[3] as Float, -0.1789, 0.002) && FathomTest.near(l[4] as Float, -22.33, 0.1), "from the left of the way it faces");
    }
    Test.assertMessage(Water.light(Lib.SunPath.at(39.1, -77.6, d + 61500, d), null, 39.1) == null, "17:05: the Sun is down");
    var night = Lib.SunPath.at(39.1, -77.6, d + 75900, d);
    var m = Lib.MoonPath.at(39.1, -77.6, d + 75900);
    var ml = Water.light(night, m, 39.1);
    Test.assertMessage(ml != null && (ml[0] as Number) == Water.MOONLIGHT && FathomTest.near(ml[1] as Float, 0.3235, 0.003) && (ml[5] as Boolean),
                       "21:05: the Moon's blue-grey, as strong as it is lit");
    if (ml != null) {
        Test.assertMessage(FathomTest.near(ml[3] as Float, 0.5037, 0.005) && Sets.scale(Water.MOONLIGHT, ml[1] as Float) == 0x303745, "from the right");
    }
    Test.assertMessage(Water.light(Lib.SunPath.at(39.1, -77.6, d + 10800, d), Lib.MoonPath.at(39.1, -77.6, d + 10800), 39.1) == null, "03:00: dark");

    // the hemispheres: the light comes in on the side the Sun is on, and
    // leans away from it
    var c = FathomTest.CAPE;
    var cape = Water.light(Lib.SunPath.at(-33.9, 18.4, c + 38220, c), null, -33.9);
    Test.assertMessage(cape != null, "Cape Town at 10:37 is lit");
    if (l != null && cape != null) {
        Test.assertMessage(Water.entry(l[3] as Float) < 0.5 && Water.lean(l[2] as Float, l[4] as Float) > 0.0, "Virginia's morning: in on the left, leaning right");
        Test.assertMessage(Water.entry(cape[3] as Float) > 0.5 && Water.lean(cape[2] as Float, cape[4] as Float) < 0.0
                           && FathomTest.near(cape[3] as Float, 0.6268, 0.003) && FathomTest.near(cape[2] as Float, 60.82, 0.2),
                           "Cape Town's morning, facing north: in on the right, leaning left");
    }
    return true;
}

// The shafts' tables are the preview's, and the colour sets and looks
(:test)
function testFathomSets(logger as Logger) as Boolean {
    Test.assertEqualMessage(FathomTest.joined(Land.SHAFT_AT), "-1994,-1781,-1188,-829,-437,-31,343,946,1259,1790,2105", "the shafts' places");
    Test.assertEqualMessage(FathomTest.joined(Land.SHAFT_WIDE), "132,145,84,186,170,196,145,153,129,109,150", "their widths");
    // the surface and the floor, as the generator made them for this width
    var shapes = WatchUi.loadResource(Rez.JsonData.Shapes) as Dictionary;
    var lines = shapes["lines"] as Array;
    var water = WatchUi.loadResource(Rez.JsonData.Water) as Dictionary;
    Test.assertMessage((water["surface"] as Array).size() == 2 && (water["under"] as Array).size() == 2
                       && (water["steps"] as Array).size() == 1 && (water["crests"] as Array).size() >= 2, "the water: the top step, the surface from below");
    Test.assertMessage((shapes["black"] as Array).size() == 2 && lines.size() == 3
                       && (shapes["xs"] as Array).size() == 49 && (shapes["near"] as Array).size() == 49, "the surface and the floor");
    var w = System.getDeviceSettings().screenWidth;
    var xs = shapes["xs"] as Array<Number>;
    Test.assertMessage(xs[0] == 0 && xs[48] == w - 1, "the floor edge to edge at this width");
    var sets = Sets.all();
    var names = Sets.names();
    Test.assertMessage(sets.size() == 4 + Extras.looks().size() && names.size() == sets.size(), "four sets of the face's own");
    Test.assertMessage(names[0].equals("SHOAL") && names[1].equals("KELP") && names[2].equals("ABYSS") && names[3].equals("CORAL"), "named");
    for (var i = 0; i < sets.size(); i++) {
        Test.assertMessage(sets[i].size() == 5, "the surface, three lines of floor, and the time");
        var yours = Sets.colours(Lib.Look.YOURS, i, 0, sets, 0);
        Test.assertMessage(yours[Sets.FAR] == sets[i][0] && yours[Sets.TIME] == sets[i][4], "your look is the set chosen");
        Test.assertMessage(Sets.colours(Lib.Look.DAILY, 0, i, sets, 0)[Sets.NEAR] == sets[i][3], "a new set each day");
    }
    Test.assertMessage(Sets.colours(Lib.Look.DAILY, 0, sets.size(), sets, 0)[Sets.NEAR] == sets[0][3], "and round again");
    Test.assertMessage(Sets.colours(Lib.Look.YOURS, 99, 0, sets, 0)[Sets.TIME] == sets[0][4], "a set that isn't there is the first");
    Test.assertMessage(Sets.colours(Lib.Look.BRIGHT, 0, 0, sets, 0)[Sets.NEAR] == 0xFFFFFF, "high visibility: white");
    Test.assertMessage(Sets.colours(Lib.Look.LOW, 0, 0, sets, 0)[Sets.TIME] == Lib.Look.CREAM, "low light: warm cream");
    // the time's own colour: over your set and the daily one, not over high visibility or low light
    Test.assertMessage(Land.TIME_COLOURS.size() == 8 && Land.TIME_NAMES.size() == 8, "eight colours for the time");
    var kelp = Sets.colours(Lib.Look.YOURS, 1, 0, sets, 3);
    Test.assertMessage(kelp[Sets.TIME] == Land.TIME_COLOURS[2] && kelp[Sets.NEAR] == sets[1][3], "Kelp with a lemon time");
    Test.assertMessage(Sets.colours(Lib.Look.DAILY, 0, 2, sets, 8)[Sets.TIME] == Land.TIME_COLOURS[7], "the daily set too");
    Test.assertMessage(Sets.colours(Lib.Look.YOURS, 1, 0, sets, 9)[Sets.TIME] == sets[1][4], "a colour that isn't there is the set's own");
    Test.assertMessage(Sets.colours(Lib.Look.BRIGHT, 0, 0, sets, 3)[Sets.TIME] == 0xFFFFFF && Sets.colours(Lib.Look.LOW, 0, 0, sets, 3)[Sets.TIME] == Lib.Look.CREAM,
                       "high visibility and low light keep theirs");
    Test.assertMessage(Sets.timeIndex(Land.TIME_OWN) == 0 && Sets.timeIndex(Land.TIME_COLOURS[0]) == 1 && Sets.timeIndex(0x123456) == 0, "the editor's swatches");
    return true;
}

// Which was changed last, setting by setting: the phone's choice of the time
// colour stands through an editor edit of the set, and the reverse
(:test)
function testFathomLastChanged(logger as Logger) as Boolean {
    var keep = [Application.Properties.getValue(Sets.KEY), Application.Properties.getValue(Sets.TIME_KEY)] as Array;
    Application.Storage.deleteValue(Sets.ED_SEEN);
    Application.Storage.deleteValue(Sets.PH_SEEN);
    Application.Storage.deleteValue(Sets.TAKE);
    Sets.prime();
    Application.Properties.setValue(Sets.KEY, 2);
    Application.Properties.setValue(Sets.TIME_KEY, 3);
    Sets.changedOnPhone();
    Test.assertMessage(Sets.chosen(4) == 2 && Sets.timeChosen() == 3, "the phone's set and time");
    var ed = Sets.editor();
    if (ed[0] >= 0) {
        // the editor's style changes (as if what it said before was another style)
        Application.Storage.setValue(Sets.ED_SEEN, [(ed[0] + 1) % 4, ed[1]] as Array<Application.Storage.ValueType>);
        Sets.changedInEditor();
        Test.assertMessage(Sets.chosen(4) == ed[0] && Sets.timeChosen() == 3, "an editor edit of the set leaves the phone's time colour");
        // the phone's time colour changes: the set stays the editor's
        Application.Properties.setValue(Sets.TIME_KEY, 5);
        Sets.changedOnPhone();
        Test.assertMessage(Sets.chosen(4) == ed[0] && Sets.timeChosen() == 5, "a phone edit of the time leaves the editor's set");
        logger.debug("the editor here says style " + ed[0] + ", time colour " + ed[1]);
        if (ed[1] >= 0) {
            // the editor's time colour changes; the phone's set comes back only when it is changed there
            Application.Storage.setValue(Sets.ED_SEEN, [ed[0], (ed[1] + 1) % 9] as Array<Application.Storage.ValueType>);
            Sets.changedInEditor();
            Test.assertMessage(Sets.timeChosen() == ed[1] && Sets.chosen(4) == ed[0], "the editor's time colour");
            Application.Properties.setValue(Sets.KEY, 1);
            Sets.changedOnPhone();
            Test.assertMessage(Sets.chosen(4) == 1 && Sets.timeChosen() == ed[1], "the phone's set again, the editor's time stays");
        } else {
            // an editor that reports no colour takes nothing from the phone
            Sets.changedInEditor();
            Test.assertMessage(Sets.timeChosen() == 5, "no colour from the editor: the phone's time stays");
        }
    } else {
        logger.debug("no watch face editor on this watch: the phone's alone");
    }
    Application.Properties.setValue(Sets.KEY, (keep[0] instanceof Number) ? keep[0] as Number : 0);
    Application.Properties.setValue(Sets.TIME_KEY, (keep[1] instanceof Number) ? keep[1] as Number : 0);
    Application.Storage.deleteValue(Sets.ED_SEEN);
    Application.Storage.deleteValue(Sets.PH_SEEN);
    Application.Storage.deleteValue(Sets.TAKE);
    return true;
}

// The Sun's label counts to the next rising or setting by default (the
// owner, 2026-11-26), in whole minutes rounded down: at the minute's
// boundaries, as the day's sunset passes, and after it to tomorrow's
// sunrise; the clock time is the other choice (designs/preview_fathom.py
// --values: sunset 16:48:45, sunrise 07:23:06 on the sample day)
(:test)
function testFathomSunCountdown(logger as Logger) as Boolean {
    Test.assertMessage(Scene.span(22305).equals("6H 11M") && Scene.span(2520).equals("42M") && Scene.span(3600).equals("1H 0M")
                       && Scene.span(3599).equals("59M") && Scene.span(60).equals("1M"), "the count, no words");
    var dc = FathomTest.screen();
    var view = new FathomView();
    view.onLayout(dc);
    view.setLook(Lib.Look.YOURS, 0, 0, 0);
    view.setAwake(true);
    var d = FathomTest.DEC15;
    // hh:mm on the sample day (minutes past midnight), the count beside
    // the small sun, and whether that sun rises (no words: the owner, 2026-11-29)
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
        Test.assertMessage(sun != null && sun.nextIsRise == (at[i][2] as Boolean), (at[i][0] as Number).toString() + ": the sun's icon");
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

// The readings (Lib.Readings, every Terrain face's): the two in the row
// drawn whole and on the screen awake, none in standby, and the third the
// face's own Sun count over the surface, or the line under the row
(:test)
function testFathomReadings(logger as Logger) as Boolean {
    var dc = FathomTest.screen();
    var view = new FathomView();
    view.onLayout(dc);
    var w = dc.getWidth();
    Lib.Readings.fix([15, 18, 13] as Array<Number>,
                     [["1240", "FT", null, null, 0], ["72", "", 0.32, null, 0], ["16:48", "", 0.62, null, -1]] as Array<Lib.Slots.Reading>);
    view.setAwake(true);
    view.setMoment(FathomTest.DEC15 + 38220, FathomTest.DEC15, -18000, 39.1, -77.6, true, true);
    view.onUpdate(dc);
    view.onUpdate(dc);                       // a start's first frame sets them out, the next draws them
    for (var k = 0; k < 2; k++) {
        // whole: at the full size on the fēnix 8; on a smaller screen,
        // where the words grow and the pair is then fitted to the round
        // screen at its foot, at the smaller size too
        var form = Lib.Readings.forms[k];
        Test.assertMessage(form == Lib.Readings.FULL || (w < 454 && form == Lib.Readings.SMALL), "reading " + k + " drawn whole");
        Test.assertMessage(Lib.Readings.lefts[k] > 0 && Lib.Readings.rights[k] < w, "reading " + k + " on the screen");
    }
    // the third is the Sun: Fathom's own, the count over the surface on the
    // side it sets (the right, facing south), and the row alone under the floor
    Test.assertMessage(Lib.Readings.forms[Lib.Readings.LINE] == Lib.Readings.OWN, "the Sun's count is the face's own");
    Test.assertMessage(Lib.Readings.lefts[Lib.Readings.LINE] > w / 2 && Lib.Readings.rights[Lib.Readings.LINE] < 0.86 * w, "over the surface, on the right");
    // grown on a smaller screen it grows up: its foot no lower than on the
    // fēnix 8, over the surface's crests
    var own = Lib.Readings._own;
    var foot = Scene.COUNT_Y * w + Lib.Ink.height(view.labelFace, Scene.READ_EM * w) / 2.0;
    Test.assertMessage(own != null && (own as Array<Number>)[3] <= foot + 1.0, "the count's foot where it stands on the fēnix 8");
    Test.assertMessage((Lib.Readings._rowNow - Lib.Readings.ROW_ALONE_Y * w).abs() < 0.5, "the row alone");
    var row = (Lib.Readings.ROW_ALONE_Y * w).toNumber();
    Test.assertMessage(Lib.Readings.slotAt(Lib.Readings.lefts[0] + 2, row) == 1 && Lib.Readings.slotAt(Lib.Readings.rights[1] - 2, row) == 2
                       && Lib.Readings.slotAt((Lib.Readings.lefts[Lib.Readings.LINE] + Lib.Readings.rights[Lib.Readings.LINE]) / 2,
                                              (Scene.COUNT_Y * w).toNumber()) == 3, "a tap on each selects its slot");
    // where the count stands: the side of the next rising or setting, the other where the chevron is
    var total = 0.20 * w;
    Test.assertMessage(((view.countLeft(total, false, false, null) + total / 2.0) / w - (0.5 + Scene.COUNT_X)).abs() < 0.002, "to sunset: on the right");
    Test.assertMessage(((view.countLeft(total, true, false, null) + total / 2.0) / w - (0.5 - Scene.COUNT_X)).abs() < 0.002, "to sunrise: on the left");
    Test.assertMessage(((view.countLeft(total, false, true, null) + total / 2.0) / w - (0.5 - Scene.COUNT_X)).abs() < 0.002, "facing north it sets on the left");
    Test.assertMessage(((view.countLeft(total, false, false, 0.70 * w) + total / 2.0) / w - (0.5 - Scene.COUNT_X)).abs() < 0.002, "the chevron stands there: the other side");
    Test.assertMessage(((view.countLeft(total, false, false, 0.50 * w) + total / 2.0) / w - (0.5 + Scene.COUNT_X)).abs() < 0.002, "the chevron clear of it: where it was");
    // a third reading other than the Sun is the line under the row
    Lib.Readings.fix([15, 18, 2] as Array<Number>,
                     [["1240", "FT", null, null, 0], ["72", "", 0.32, null, 0], ["8412", "", 0.84, null, 0]] as Array<Lib.Slots.Reading>);
    view.onUpdate(dc);
    view.onUpdate(dc);
    var line = Lib.Readings.forms[Lib.Readings.LINE];
    Test.assertMessage((line == Lib.Readings.FULL || (w < 454 && line == Lib.Readings.SMALL)) && (Lib.Readings._rowNow - Lib.Readings.ROW_Y * w).abs() < 0.5
                       && Lib.Readings.slotAt(w / 2, (Lib.Readings.LINE_Y * w).toNumber()) == 3, "steps: the line under the row");
    view.setAwake(false);
    view.onUpdate(dc);
    Test.assertMessage(Lib.Readings.forms[0] == Lib.Readings.NONE && Lib.Readings.forms[1] == Lib.Readings.NONE, "none in standby");
    Lib.Readings.reload(Lib.Picks.chosen(ReadingChoices.DEFAULTS));
    return true;
}

// A wake's first frame takes the watch's settings as held, however old,
// not asked again (170 ms and more after a pause): the face tells Lib.Device
// it woke, first thing in onExitSleep
(:test)
function testFathomWakeAsksNothing(logger as Logger) as Boolean {
    var view = new FathomView();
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
