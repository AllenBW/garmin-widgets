import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// Contour's tests: every mode drawn, every colour set and look drawn, every
// layer there at this width, and the arithmetic (Spot, Theme, Palettes).

(:test)
module ContourTest {
    function screen() as Dc {
        var settings = System.getDeviceSettings();
        return (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
                as Graphics.BufferedBitmap).getDc();
    }

    // The sample day and place (designs/terrain/sky.py prints the Sun's and
    // the Moon's places for it): Tuesday 15 December 2026, 39.1 N 77.6 W
    const DEC15 = 1797310800;
    const LAT = 39.1;
    const LON = -77.6;

    function at(view as ContourView, hour as Number, minute as Number) as Void {
        view.setMoment(DEC15 + hour * 3600 + minute * 60, DEC15, hour, minute, LAT, LON, true);
    }

    // Whether two colours are within one level of each other in every
    // channel (the watch's floats against the generator's doubles)
    function near(a as Number, b as Number) as Boolean {
        for (var shift = 16; shift >= 0; shift -= 8) {
            if ((((a >> shift) & 0xFF) - ((b >> shift) & 0xFF)).abs() > 1) {
                return false;
            }
        }
        return true;
    }

    // Classes 0, 6, 7, 9, 11 and 13 of an aspect (a line at its strongest
    // and its weakest, an index contour's bands) against the generator's
    function aspect(palette as Array<Number>, k as Number, want as Array<Number>) as Boolean {
        var kinds = [0, 6, 7, 9, 11, 13] as Array<Number>;
        for (var i = 0; i < kinds.size(); i++) {
            if (!near(palette[1 + k * Palettes.KINDS + kinds[i]], want[i])) {
                return false;
            }
        }
        return true;
    }
}

(:test)
function testContourDrawsEveryMode(logger as Logger) as Boolean {
    var dc = ContourTest.screen();
    var view = new ContourView();
    view.onLayout(dc);
    view.setPalette(0);

    var started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("awake, the first frame (all six parts loaded): " + (System.getTimer() - started) + " ms");
    started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("awake, the same minute: " + (System.getTimer() - started) + " ms");

    // hour, minute, (unused), (unused), 24-hour
    var cases = [[10, 37, 378, 1, 0], [21, 5, 2904, 0, 0], [21, 5, 2904, 0, 1], [20, 8, 8849, 1, 1],
                 [0, 0, 0, 0, 1], [0, 0, 12, 1, 0], [11, 11, -1, 1, 0], [23, 59, -412, 0, 1],
                 [13, 59, 100, 1, 0], [9, 30, 5000, 1, 1]] as Array<Array<Number>>;
    for (var i = 0; i < cases.size(); i++) {
        var c = cases[i];
        view.setReadings(c[0], c[1], c[4] == 1);
        view.setAwake(true);
        started = System.getTimer();
        view.onUpdate(dc);
        if (i == 1) {
            logger.debug("awake, a new hour and minute: " + (System.getTimer() - started) + " ms");
        }
        view.setAwake(false);
        started = System.getTimer();
        view.onUpdate(dc);
        if (i == 1) {
            logger.debug("standby, all six parts loaded: " + (System.getTimer() - started) + " ms");
        }
    }
    view.release();

    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    return true;
}

// Every colour set and every look's palette draws, awake and in standby,
// with the spot height and with a look's name in its place; and going back
// to Topo gives the buffers up
(:test)
function testContourDrawsEverySet(logger as Logger) as Boolean {
    var dc = ContourTest.screen();
    var view = new ContourView();
    view.onLayout(dc);
    var sets = Palettes.READING.size();
    for (var set = 0; set < sets; set++) {
        view.setPalette(set);
        view.setReadings(10, 37, false);
        view.setAwake(true);
        var started = System.getTimer();
        view.onUpdate(dc);
        var first = System.getTimer() - started;
        started = System.getTimer();
        view.onUpdate(dc);
        var again = System.getTimer() - started;
        view.setTitle((set < Palettes.SETS) ? Palettes.NAMES[set] : "HI-VIS ORANGE");
        view.onUpdate(dc);
        view.setTitle(null);
        view.setReadings(9, 5, false);   // an hour alone: no tens strip
        view.onUpdate(dc);
        view.setAwake(false);
        started = System.getTimer();
        view.onUpdate(dc);
        var standby = System.getTimer() - started;
        view.setReadings(23, 59, true);
        view.onUpdate(dc);
        logger.debug("set " + set + ": awake " + first + " ms the first frame, " + again + " ms the next; standby " + standby + " ms");
    }
    view.setPalette(0);
    view.setAwake(true);
    view.onUpdate(dc);
    view.release();
    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    return true;
}

// Every look draws after a hold, its name shown for a moment, awake and in
// standby, and the wearer's own set is the one the Theme setting names
(:test)
function testContourLooks(logger as Logger) as Boolean {
    var dc = ContourTest.screen();
    var view = new ContourView();
    view.onLayout(dc);
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.LOW);
    for (var m = 0; m < Lib.Look.MODES; m++) {
        Test.assertEqualMessage(Lib.Look.next(), Lib.Look.ORDER[(Lib.Look.ORDER.indexOf(Lib.Look.LOW) + m + 1) % Lib.Look.MODES], "the next look");
        view.reloadSettings();
        view.onUpdate(dc);      // titled: the hold was just now
        view.setAwake(false);
        view.onUpdate(dc);
        view.setAwake(true);
    }
    Application.Storage.deleteValue(Lib.Look.KEY);

    // the phone's (and the watch menu's) choice, once the phone was changed last
    var source = Application.Storage.getValue(Theme.SOURCE);
    Application.Storage.deleteValue(Theme.ED_SEEN);
    Application.Storage.deleteValue(Theme.PH_SEEN);
    Application.Storage.deleteValue(Theme.TAKE);
    Application.Storage.setValue(Theme.SOURCE, "phone");
    Theme.changedOnPhone();
    for (var set = Palettes.SETS - 1; set >= 0; set--) {     // each one a change, as the phone makes it
        Application.Properties.setValue(Theme.KEY, set);
        Theme.changedOnPhone();
        Test.assertEqualMessage(Theme.chosen(), set, "the Theme setting's set");
        view.reloadSettings();
        view.onUpdate(dc);
    }
    Application.Properties.setValue(Theme.KEY, 99);
    Theme.changedOnPhone();
    Test.assertEqualMessage(Theme.chosen(), 0, "Topo for a number that is no set");
    Application.Properties.setValue(Theme.KEY, 0);
    Application.Storage.deleteValue(Theme.ED_SEEN);
    Application.Storage.deleteValue(Theme.PH_SEEN);
    Application.Storage.deleteValue(Theme.TAKE);
    if (source == null) {
        Application.Storage.deleteValue(Theme.SOURCE);
    } else {
        Application.Storage.setValue(Theme.SOURCE, source as String);
    }
    view.release();
    return true;
}

// The palettes: every set has Topo's number of colours in the same places
// (black first), awake and standby, a reading colour, an accent and, for
// the sets to choose from, a name; and each look draws the set it should
(:test)
function testContourPalettes(logger as Logger) as Boolean {
    var sets = Palettes.READING.size();
    Test.assertEqual(Palettes.ACCENT.size(), sets);
    Test.assertEqual(Palettes.NAMES.size(), Palettes.SETS);
    Test.assertEqual(sets, Palettes.SETS + 4);
    Test.assertEqual(Palettes.SETS, 5);
    Test.assertEqualMessage(Palettes.LIT, 4, "Sunlit after Rock");
    for (var set = 0; set < sets; set++) {
        var awake = Palettes.awake(set);
        var standby = Palettes.standby(set);
        Test.assertEqual(awake.size(), 16);
        Test.assertEqual(standby.size(), 8);
        Test.assertEqual(awake[0], 0);
        Test.assertEqual(standby[0], 0);
        Test.assertEqualMessage(awake[8], Palettes.ACCENT[set], "the triangle is the index contours' ink");
        // every ink is one the screen shows: nothing falls to black
        for (var i = 1; i < 16; i++) {
            Test.assertMessage(awake[i] != 0, "set " + set + " awake " + i);
        }
        for (var i = 1; i < 8; i++) {
            Test.assertMessage(standby[i] != 0, "set " + set + " standby " + i);
        }
    }
    // Topo's own colours, as the bitmaps have them (gen_contour's GREY, ACCENT, WHITE)
    Test.assertEqual(Palettes.awake(0)[1], 0x6E6C66);
    Test.assertEqual(Palettes.awake(0)[8], 0xCC8042);
    Test.assertEqual(Palettes.awake(0)[12], 0xF0E6D2);
    Test.assertEqual(Palettes.READING[0], 0x8C8C88);
    // a buffer's palette must tell its colours apart: Topo's are all different
    for (var i = 0; i < 16; i++) {
        for (var j = i + 1; j < 16; j++) {
            Test.assertMessage(Palettes.awake(0)[i] != Palettes.awake(0)[j], "Topo's awake colours " + i + " and " + j);
        }
    }
    for (var i = 0; i < 8; i++) {
        for (var j = i + 1; j < 8; j++) {
            Test.assertMessage(Palettes.standby(0)[i] != Palettes.standby(0)[j], "Topo's standby colours " + i + " and " + j);
        }
    }

    // the classes (designs/gen_contour.py): the pictures' own colours are a
    // class each, on a 16-bit screen too, and black is black
    var canon = Palettes.canon();
    Test.assertEqual(Palettes.COLOURS, 1 + Palettes.ASPECTS * Palettes.KINDS + Palettes.OUTLINE.size());
    Test.assertEqual(canon.size(), Palettes.COLOURS);
    Test.assertEqual(canon[0], 0);
    var seen = {} as Dictionary<Number, Boolean>;
    for (var i = 0; i < canon.size(); i++) {
        var c = canon[i];
        var code = (((c >> 16) & 0xFF) >> 3) << 11 | (((c >> 8) & 0xFF) >> 2) << 5 | ((c & 0xFF) >> 3);
        Test.assertMessage(!seen.hasKey(code), "class " + i + " has a colour of its own in 16 bits");
        seen.put(code, true);
    }
    // a set in the classes' places: every aspect the same, an index contour
    // its own width whatever the band (the generator's spread)
    var topo = Palettes.spread(Palettes.awake(0), 1.0);
    var glacier = Palettes.spread(Palettes.awake(1), 360 / 454.0);
    Test.assertEqual(topo.size(), Palettes.COLOURS);
    for (var k = 0; k < Palettes.ASPECTS; k += 5) {
        Test.assertMessage(ContourTest.aspect(topo, k, [0x6E6C66, 0x10100F, 0xCC8042, 0x664021, 0, 0] as Array<Number>), "Topo, aspect " + k);
        Test.assertMessage(ContourTest.aspect(glacier, k, [0x626C74, 0x0F1011, 0x4D97C9, 0x2B5470, 0x091117, 0] as Array<Number>), "Glacier at 360 px, aspect " + k);
    }
    Test.assertEqualMessage(topo[Palettes.DIGITS_AT], 0xF0E6D2, "the digits after the aspects");
    Test.assertEqual(topo[Palettes.COLOURS - 1], Palettes.awake(0)[15]);

    Test.assertEqual(Theme.palette(Lib.Look.YOURS, 2, 100), 2);
    Test.assertEqual(Theme.palette(Lib.Look.BRIGHT, 2, 100), 5);
    Test.assertEqual(Theme.palette(Lib.Look.BRIGHT_BLUE, 2, 100), 6);
    Test.assertEqual(Theme.palette(Lib.Look.BRIGHT_GREEN, 2, 100), 7);
    Test.assertEqual(Theme.palette(Lib.Look.LOW, 2, 100), 8);
    Test.assertEqual(Theme.palette(Lib.Look.DAILY, 2, 100), 0);
    Test.assertEqual(Theme.palette(Lib.Look.DAILY, 2, 101), 1);
    Test.assertEqual(Theme.palette(Lib.Look.DAILY, 2, 104), 4);
    Test.assertEqual(Theme.palette(Lib.Look.DAILY, 2, 105), 0);
    return true;
}

// Every part of the map is there at this width, awake and standby: the
// strips fill their side of the cut, the generated rows tall, and every
// patch lies inside its half
(:test)
function testContourLayers(logger as Logger) as Boolean {
    var w = System.getDeviceSettings().screenWidth;
    var top = Layers.top(w);
    Test.assertMessage(top > 0, "a crop for " + w + " px");
    var cuts = [Layers.hourCut(w), Layers.minuteCut(w)] as Array<Number>;
    var offsets = Layers.offsets(w);
    Test.assertEqual(offsets.size(), 12);
    var height = -1;
    var count = 0;
    for (var s = 0; s < 2; s++) {
        var standby = s == 1;
        for (var part = 0; part < 2; part++) {
            var cut = cuts[part];
            Test.assertMessage(cut > 0 && cut < w / 2, "a cut inside the half");
            // the strips: [id, width]
            var strips = [] as Array<[ResourceId, Number]>;
            for (var t = 0; t < ((part == 0) ? 3 : 6); t++) {
                strips.add([(part == 0) ? Layers.hourTens(t, standby) : Layers.minuteTens(t, standby), cut]);
            }
            for (var u = 0; u < 10; u++) {
                strips.add([(part == 0) ? Layers.hourUnits(u, standby) : Layers.minuteUnits(u, standby), w / 2 - cut]);
            }
            for (var i = 0; i < strips.size(); i++) {
                var b = WatchUi.loadResource(strips[i][0]) as BitmapResource;
                Test.assertEqual(b.getWidth(), strips[i][1]);
                if (height < 0) {
                    height = b.getHeight();
                }
                Test.assertEqual(b.getHeight(), height);
                count++;
            }
            // the patches: [id, where its kind's place is in the offsets]
            var patches = [] as Array<[ResourceId, Number]>;
            if (part == 0) {
                for (var h = 0; h < 24; h++) {
                    patches.add([Layers.hourPatch(h, false, standby), s * 6]);
                }
                for (var h = 1; h < 10; h++) {
                    patches.add([Layers.hourPatch(h, true, standby), s * 6 + 2]);
                }
            } else {
                for (var m = 0; m < 60; m++) {
                    patches.add([Layers.minutePatch(m, standby), s * 6 + 4]);
                }
            }
            for (var i = 0; i < patches.size(); i++) {
                var b = WatchUi.loadResource(patches[i][0]) as BitmapResource;
                var at = patches[i][1];
                Test.assertMessage(offsets[at] >= 0 && offsets[at] + b.getWidth() <= w / 2, "a patch inside its half, across");
                Test.assertMessage(offsets[at + 1] >= 0 && offsets[at + 1] + b.getHeight() <= height, "a patch inside its half, down");
                count++;
            }
        }
    }
    Test.assertEqual(count, 244);
    Test.assertMessage(top + height <= w, "the layers fit the screen");
    logger.debug(w + " px: 244 bitmaps, rows " + top + " to " + (top + height) + ", cuts " + cuts[0] + " and " + cuts[1]);
    return true;
}

(:test)
function testContourSpot(logger as Logger) as Boolean {
    var h = Spot.hour(10, false);
    Test.assertEqual(h[0], 10);
    Test.assert(!h[1]);
    h = Spot.hour(21, false);
    Test.assertEqual(h[0], 9);
    Test.assert(h[1]);
    h = Spot.hour(0, false);
    Test.assertEqual(h[0], 12);
    Test.assert(!h[1]);
    h = Spot.hour(12, false);
    Test.assertEqual(h[0], 12);
    h = Spot.hour(13, false);
    Test.assertEqual(h[0], 1);
    Test.assert(h[1]);
    h = Spot.hour(9, true);
    Test.assertEqual(h[0], 9);
    Test.assert(!h[1]);
    h = Spot.hour(0, true);
    Test.assertEqual(h[0], 0);

    return true;
}

// Turning on (designs/terrain/STARTUP.md): the six layers loaded and, for
// a set other than Topo, the buffer drawn and given its palette, on the
// first frame of a start and of a wake. Each set's first frames' ms.
(:test)
function testContourTurningOn(logger as Logger) as Boolean {
    var dc = ContourTest.screen();
    for (var set = 0; set < Palettes.NAMES.size(); set++) {
        var view = new ContourView();
        view.onLayout(dc);
        view.setPalette(set);
        view.setReadings(10, 37, false);
        view.setAwake(true);
        var started = System.getTimer();
        view.onUpdate(dc);
        var start = System.getTimer() - started;
        Test.assertMessage(!view.settling(), "a start settles on its first frame");
        view.setAwake(false);
        view.onUpdate(dc);
        view.setReadings(10, 42, false);
        view.onUpdate(dc);
        view.onExitSleep();
        started = System.getTimer();
        view.onUpdate(dc);
        logger.debug(Palettes.NAMES[set] + ": a start's first frame " + start + " ms, a wake's five minutes on "
                     + (System.getTimer() - started) + " ms");
        Test.assertMessage(!view.settling(), "a wake settles on its first frame");
        view.release();
    }
    return true;
}

// A wake's first frame takes the watch's settings as held, however old,
// not asked again (170 ms and more after a pause): the face tells Lib.Device
// it woke, first thing in onExitSleep
(:test)
function testContourWakeAsksNothing(logger as Logger) as Boolean {
    var view = new ContourView();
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

// The buffer of a set other than Topo lost (a graphics pool with no room):
// the map is drawn in Topo's colours, not tried again every frame, and is
// a minute on (designs/pro/REVIEW-1.md, fix 3)
(:test)
function testContourBitmapRetry(logger as Logger) as Boolean {
    var dc = ContourTest.screen();
    var view = new ContourView();
    view.onLayout(dc);
    view.useWay(ContourView.BUFFER);
    view.setPalette(1);
    view.setReadings(10, 37, false);
    view.setAwake(true);
    view.onUpdate(dc);
    Test.assertMessage(view.hasBitmap() && view.way() == ContourView.BUFFER, "the buffer made");
    view.dropBitmap();
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(!view.hasBitmap(), "not tried again at once");
    view.minuteOn();
    view.onUpdate(dc);
    Test.assertMessage(view.hasBitmap(), "tried again a minute on");
    view.release();
    return true;
}

// The time's colour (the owner, 2026-11-26): the digits' outline in each
// colour on every set, awake and in standby, at the outline's own
// strengths; the set's own and the looks' palettes as they were
(:test)
function testContourTimeColours(logger as Logger) as Boolean {
    var dc = ContourTest.screen();
    var view = new ContourView();
    view.onLayout(dc);
    view.setReadings(10, 37, false);
    for (var set = 0; set < Palettes.SETS; set++) {
        for (var time = 0; time <= Palettes.TIME_COLOURS.size(); time++) {
            var awake = Palettes.awakeTime(set, time);
            var plain = Palettes.awake(set);
            var standby = Palettes.standbyTime(set, time);
            Test.assertMessage(awake.size() == plain.size() && standby.size() == Palettes.standby(set).size(), "the same places");
            for (var i = 0; i < plain.size(); i++) {
                if (time == 0 || i < Palettes.AWAKE_AT) {
                    Test.assertMessage(awake[i] == plain[i], "set " + set + " time " + time + ": entry " + i + " the set's own");
                }
            }
            if (time > 0) {
                Test.assertMessage(awake[Palettes.AWAKE_AT] == Palettes.TIME_COLOURS[time - 1], "the outline in the colour");
                Test.assertMessage(standby[Palettes.STANDBY_AT] < awake[Palettes.AWAKE_AT]
                                   && standby[Palettes.STANDBY_AT + 4] == Palettes.standby(set)[Palettes.STANDBY_AT + 4],
                                   "standby's outline dimmer, its index contour the set's");
            }
            view.setPalette(set);
            view.setTimeColour(time);
            view.setAwake(true);
            view.onUpdate(dc);
            Test.assertMessage(view.way() != ContourView.PLAIN, "coloured by a palette");
            view.setAwake(false);
            view.onUpdate(dc);
        }
    }
    for (var look = Palettes.SETS; look < Palettes.SETS + 4; look++) {
        view.setPalette(look);
        view.setTimeColour(3);
        view.setAwake(true);
        view.onUpdate(dc);
    }
    Test.assertMessage(Theme.timeIndex(Palettes.TIME_OWN) == 0 && Theme.timeIndex(Palettes.TIME_COLOURS[0]) == 1, "the editor's swatches");
    view.release();
    return true;
}

// Which was changed last, setting by setting: the phone's time colour
// stands through an editor edit of the map's colours, and the reverse
// (designs/pro/REVIEW-1.md fix 1); the set begins with the source the
// record before the time's colour named
(:test)
function testContourLastChanged(logger as Logger) as Boolean {
    var keep = [Application.Properties.getValue(Theme.KEY), Application.Properties.getValue(Theme.TIME_KEY)] as Array;
    var source = Application.Storage.getValue(Theme.SOURCE);
    var clear = [Theme.ED_SEEN, Theme.PH_SEEN, Theme.TAKE] as Array<String>;
    for (var i = 0; i < clear.size(); i++) {
        Application.Storage.deleteValue(clear[i]);
    }
    Application.Storage.setValue(Theme.SOURCE, "phone");
    Application.Properties.setValue(Theme.KEY, 2);
    Application.Properties.setValue(Theme.TIME_KEY, 0);
    Test.assertMessage(Theme.chosen() == 2 && Theme.timeChosen() == 0, "the phone was changed last: its set, the set's own time");
    Application.Properties.setValue(Theme.KEY, 1);
    Application.Properties.setValue(Theme.TIME_KEY, 3);
    Theme.changedOnPhone();
    Test.assertMessage(Theme.chosen() == 1 && Theme.timeChosen() == 3, "the phone's set and time");
    var ed = Theme.editor();
    if (ed[0] >= 0) {
        Application.Storage.setValue(Theme.ED_SEEN, [(ed[0] + 1) % 4, ed[1]] as Array<Application.Storage.ValueType>);
        Theme.changedInEditor();
        Test.assertMessage(Theme.chosen() == ed[0] && Theme.timeChosen() == 3, "an editor edit of the set leaves the phone's time colour");
        Application.Properties.setValue(Theme.TIME_KEY, 5);
        Theme.changedOnPhone();
        Test.assertMessage(Theme.chosen() == ed[0] && Theme.timeChosen() == 5, "a phone edit of the time leaves the editor's set");
        logger.debug("the editor here says style " + ed[0] + ", time colour " + ed[1]);
        if (ed[1] >= 0) {
            Application.Storage.setValue(Theme.ED_SEEN, [ed[0], (ed[1] + 1) % 9] as Array<Application.Storage.ValueType>);
            Theme.changedInEditor();
            Test.assertMessage(Theme.timeChosen() == ed[1] && Theme.chosen() == ed[0], "the editor's time colour");
        }
    } else {
        logger.debug("no watch face editor on this watch: the phone's alone");
    }
    Application.Properties.setValue(Theme.KEY, (keep[0] instanceof Number) ? keep[0] as Number : 0);
    Application.Properties.setValue(Theme.TIME_KEY, (keep[1] instanceof Number) ? keep[1] as Number : 0);
    for (var i = 0; i < clear.size(); i++) {
        Application.Storage.deleteValue(clear[i]);
    }
    if (source == null) {
        Application.Storage.deleteValue(Theme.SOURCE);
    } else {
        Application.Storage.setValue(Theme.SOURCE, source as String);
    }
    return true;
}

// The readings (Lib.Readings, every Terrain face's): the two in the row
// drawn whole and on the screen awake, none in standby, and the bottom line
// the Sun drawn as a reading
(:test)
function testContourReadings(logger as Logger) as Boolean {
    var dc = ContourTest.screen();
    var view = new ContourView();
    view.onLayout(dc);
    var w = dc.getWidth();
    Lib.Readings.fix([15, 18, 13] as Array<Number>,
                     [["1240", "FT", null, null, 0], ["72", "", 0.32, null, 0], ["16:48", "", 0.62, null, -1]] as Array<Lib.Slots.Reading>);
    view.setAwake(true);
    ContourTest.at(view, 10, 37);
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
    // the third is the Sun: Contour's own, the count in the map's head, and
    // the row stands alone under the map
    Test.assertMessage("6H 11M".equals(view.sunCount()), "the count at 10:37: " + view.sunCount());
    Test.assertMessage(Lib.Readings.forms[Lib.Readings.LINE] == Lib.Readings.OWN, "the Sun's count is the face's own");
    Test.assertMessage(Lib.Readings.lefts[Lib.Readings.LINE] > w / 4 && Lib.Readings.rights[Lib.Readings.LINE] < 3 * w / 4, "in the middle of the map's head");
    Test.assertMessage((Lib.Readings._rowNow - Extras.ROW_Y * w).abs() < 0.5, "the row alone at Extras.ROW_Y");
    var row = (Extras.ROW_Y * w).toNumber();
    Test.assertMessage(Lib.Readings.slotAt(Lib.Readings.lefts[0] + 2, row) == 1 && Lib.Readings.slotAt(Lib.Readings.rights[1] - 2, row) == 2
                       && Lib.Readings.slotAt(w / 2, (0.150 * w).toNumber()) == 3, "a tap on each selects its slot");
    // nowhere known: no count, and nothing in its place
    view.setReadings(10, 37, false);
    view.onUpdate(dc);
    Test.assertMessage(view.sunCount() == null && Lib.Readings.forms[Lib.Readings.LINE] == Lib.Readings.NONE, "nowhere known: no count");
    // a third reading other than the Sun is the line under the row
    Lib.Readings.fix([15, 18, 2] as Array<Number>,
                     [["1240", "FT", null, null, 0], ["72", "", 0.32, null, 0], ["8412", "", 0.84, null, 0]] as Array<Lib.Slots.Reading>);
    ContourTest.at(view, 10, 37);
    view.onUpdate(dc);
    view.onUpdate(dc);
    var line = Lib.Readings.forms[Lib.Readings.LINE];
    Test.assertMessage((line == Lib.Readings.FULL || (w < 454 && line == Lib.Readings.SMALL)) && (Lib.Readings._rowNow - Lib.Readings.ROW_Y * w).abs() < 0.5,
                       "steps: the line under the row, the row in its place");
    Test.assertMessage(Lib.Readings.slotAt(w / 2, (Lib.Readings.LINE_Y * w).toNumber()) == 3, "a tap on the line selects the third");
    // the Sun's dot gives way to that line: on the rim due south it would lie on it, in the south-west it is clear
    var l = Lib.Readings.lefts[Lib.Readings.LINE];
    var r = Lib.Readings.rights[Lib.Readings.LINE];
    Test.assertMessage(view.bodyHits(w / 2.0, 0.974 * w, l, r) && view.bodyHits(r + 0.01 * w, 0.93 * w, l, r)
                       && !view.bodyHits(0.20 * w, 0.87 * w, l, r) && !view.bodyHits(w / 2.0, 0.026 * w, l, r), "the dot and the line");
    view.setAwake(false);
    view.onUpdate(dc);
    Test.assertMessage(Lib.Readings.forms[0] == Lib.Readings.NONE && Lib.Readings.forms[1] == Lib.Readings.NONE, "none in standby");
    Lib.Readings.reload(Lib.Picks.chosen(ReadingChoices.DEFAULTS));
    view.release();
    return true;
}

// What lights the Sunlit map (Light): the Sun at its bearing, weaker and
// redder as it sinks, then the Moon, then nothing; and the classes' colours
// in that light, held to the generator's (designs/gen_contour.py
// lit_palette; the sky's numbers are designs/terrain/sky.py's)
(:test)
function testContourLight(logger as Logger) as Boolean {
    var dc = ContourTest.screen();
    var view = new ContourView();
    view.onLayout(dc);
    view.setPalette(Palettes.LIT);
    view.setAwake(true);
    ContourTest.at(view, 10, 37);
    view.onUpdate(dc);
    var lit = view.light() as Array;
    logger.debug("10:37: " + lit);
    Test.assertMessage(((lit[0] as Float) - 157.67).abs() < 0.5 && ((lit[1] as Float) - 1.0).abs() < 0.001 && (lit[2] as Number) == 0xD89533
                       && (lit[3] as Float) == 0.0 && (lit[4] as Number) == Light.AMBER, "10:37: the Sun in the south-south-east, full, amber");
    ContourTest.at(view, 16, 10);
    view.onUpdate(dc);
    lit = view.light() as Array;
    logger.debug("16:10: " + lit);
    Test.assertMessage(((lit[0] as Float) - 233.85).abs() < 0.5 && ((lit[1] as Float) - 0.728).abs() < 0.02
                       && ContourTest.near((lit[2] as Number) & 0xFF00FF, 0xD80022) && (lit[4] as Number) == Light.sunColour(5.47),
                       "16:10: low in the south-west, weaker, orange");
    ContourTest.at(view, 17, 5);
    view.onUpdate(dc);
    lit = view.light() as Array;
    Test.assertMessage(((lit[1] as Float) - 0.35).abs() < 0.02 && (lit[4] as Number) == -1, "17:05: the afterglow lights it still, no Sun on the rim");
    ContourTest.at(view, 21, 5);
    view.onUpdate(dc);
    lit = view.light() as Array;
    logger.debug("21:05: " + lit);
    Test.assertMessage(((lit[0] as Float) - 242.88).abs() < 1.0 && ((lit[1] as Float) - 0.323).abs() < 0.02 && ((lit[3] as Float) - 0.69).abs() < 0.03
                       && (lit[4] as Number) == Light.MOON, "21:05: the Moon in the west-south-west, a third lit");
    ContourTest.at(view, 3, 0);
    view.onUpdate(dc);
    Test.assertMessage(view.light() == null && view.sunCount() != null, "03:00: the Moon down, nothing lights it; the count still");
    view.setReadings(10, 37, false);
    view.onUpdate(dc);
    Test.assertMessage(view.light() == null && view.sun == null, "nowhere known: unlit");
    Test.assertMessage(Light.same(null, null) && !Light.same(null, [1.0, 1.0, 0, 0.0, 0]) && Light.same([158.2, 0.901, 5, 0.0, 0], [157.9, 0.899, 5, 0.0, 1])
                       && !Light.same([158.2, 0.9, 5, 0.0, 0], [159.6, 0.9, 5, 0.0, 0]), "a light is the same to the degree");

    // the classes in a light: the aspect facing it, the one facing away and one across it
    var set = Palettes.awake(Palettes.LIT);
    var p = Light.palette([158.0, 1.0, 0xD89533, 0.0, 0], set[1], set, 1.0);
    Test.assertEqual(p.size(), Palettes.COLOURS);
    Test.assertMessage(ContourTest.aspect(p, 7, [0xD8C971, 0x201E10, 0xFFEC85, 0xFFEC85, 0xD2C36D, 0x524C2B] as Array<Number>)
                       && ContourTest.aspect(p, 15, [0x252523, 0x050505, 0x2C2B29, 0x201F1D, 0x090909, 0] as Array<Number>)
                       && ContourTest.aspect(p, 3, [0x4A4844, 0x0B0A0A, 0x575550, 0x3F3E3A, 0x131312, 0] as Array<Number>), "the Sun at 158 degrees");
    Test.assertMessage(p[0] == 0 && p[Palettes.DIGITS_AT] == 0xF0E6D2, "black is black and the digits the set's");
    p = Light.palette([158.0, 1.0, 0xD89533, 0.0, 0], set[1], set, 360 / 454.0);
    Test.assertMessage(ContourTest.aspect(p, 7, [0xD8C971, 0x201E10, 0xFFEC85, 0xFFEC85, 0xC1B364, 0x5C5530] as Array<Number>)
                       && ContourTest.aspect(p, 15, [0x252523, 0x050505, 0x2C2B29, 0x1E1D1B, 0x0C0C0B, 0] as Array<Number>), "the same at 360 px: the bands' cover");
    p = Light.palette([232.0, 0.6, 0xD87322, 0.0, 0], set[1], set, 1.0);
    Test.assertMessage(ContourTest.aspect(p, 7, [0x635649, 0x0E0C0A, 0x756556, 0x605346, 0x25201B, 0] as Array<Number>)
                       && ContourTest.aspect(p, 15, [0x403E3B, 0x090908, 0x4B4945, 0x363532, 0x10100F, 0] as Array<Number>), "a low Sun at 232 degrees");
    p = Light.palette([243.0, 0.33, Light.scale(Light.MOONLIGHT, Light.LIGHT), 0.7, 0], set[1], set, 1.0);
    Test.assertMessage(ContourTest.aspect(p, 7, [0x606A7D, 0x0E0F12, 0x717C93, 0x535C6D, 0x1B1E23, 0] as Array<Number>)
                       && ContourTest.aspect(p, 15, [0x5B6477, 0x0D0F11, 0x6B768C, 0x4E5665, 0x181A1F, 0] as Array<Number>), "the Moon: the ink takes its cast");
    p = Light.palette(null, set[1], set, 1.0);
    for (var k = 0; k < Palettes.ASPECTS; k += 3) {
        Test.assertMessage(ContourTest.aspect(p, k, [0x4A4945, 0x0B0B0A, 0x585651, 0x3F3E3B, 0x131312, 0] as Array<Number>), "unlit, aspect " + k);
    }
    view.release();
    return true;
}

// The three ways to colour the map (ContourView): each draws every set,
// awake and in standby, and a watch that will not do one falls to the next
(:test)
function testContourWays(logger as Logger) as Boolean {
    var dc = ContourTest.screen();
    var view = new ContourView();
    view.onLayout(dc);
    for (var way = ContourView.PICTURES; way <= ContourView.PLAIN; way++) {
        view.useWay(way);
        var started = System.getTimer();
        for (var set = 0; set < Palettes.SETS + 4; set += 2) {
            view.setPalette(set);
            view.setAwake(true);
            ContourTest.at(view, 10, 37);
            view.onUpdate(dc);
            ContourTest.at(view, 10, 38);                 // a minute on: two parts loaded
            view.onUpdate(dc);
            ContourTest.at(view, 21, 5);                  // another light
            view.onUpdate(dc);
            view.setAwake(false);
            view.onUpdate(dc);
            view.setAwake(true);
            view.onUpdate(dc);
        }
        logger.debug("way " + way + ": drawn as way " + view.way() + ", " + (System.getTimer() - started) + " ms");
        Test.assertMessage(view.way() >= way, "no way before the first one tried");
        if (way == ContourView.BUFFER) {
            Test.assertMessage(view.way() == ContourView.BUFFER && view.hasBitmap(), "the buffer");
        }
    }
    view.useWay(ContourView.PICTURES);
    view.release();
    return true;
}
