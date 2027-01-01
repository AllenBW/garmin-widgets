import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// Run No Evil tests for Clack: scripts/test.sh clack [device].

// Arrays compare by reference, so the leaves' digits are compared as one string
(:test)
module ClackTesting {
    function joined(a as Array<String>) as String {
        var s = "";
        for (var i = 0; i < a.size(); i++) {
            s += a[i];
        }
        return s;
    }

    // A screen-sized canvas, and a still view laid out on it
    function screen() as Graphics.Dc {
        var settings = System.getDeviceSettings();
        var bitmap = Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get();
        return (bitmap as Graphics.BufferedBitmap).getDc();
    }

    function view(dc as Graphics.Dc) as ClackView {
        var view = new ClackView();
        view.setStill();
        view.onLayout(dc);
        return view;
    }

    // The caption on leaf i's lower flap, "-" for none
    function cap(view as ClackView, i as Number) as String {
        var text = view.captionOf(i);
        return (text != null) ? text : "-";
    }

    function joinedNumbers(a as Array<Number>) as String {
        var s = "";
        for (var i = 0; i < a.size(); i++) {
            s += ((i > 0) ? " " : "") + a[i];
        }
        return s;
    }
}

// The roll's arithmetic: digits, steps on a wake, the push and the drop
(:test)
function testRollArithmetic(logger as Logger) as Boolean {
    Test.assertEqualMessage(ClackTesting.joined(Roll.digits(21 * 60 + 5, true)), "2105", "21:05");
    Test.assertEqualMessage(ClackTesting.joined(Roll.digits(0, true)), "0000", "midnight");
    Test.assertEqualMessage(ClackTesting.joined(Roll.digits(9 * 60 + 5, false)), "905", "9:05, a blank hour tens leaf");
    Test.assertEqualMessage(ClackTesting.joined(Roll.digits(12 * 60 + 59, false)), "1259", "12:59 PM");
    Test.assertEqualMessage(ClackTesting.joined(Roll.digits(13 * 60, false)), "100", "1:00 PM");
    Test.assertEqualMessage(Roll.flag(12 * 60 + 59, false), "PM", "noon on is PM");
    Test.assertEqualMessage(Roll.flag(5, false), "AM", "after midnight is AM");
    Test.assertEqualMessage(Roll.flag(5, true), "", "no flag in 24-hour mode");

    Test.assertEqualMessage(Roll.steps(100, 100).size(), 0, "nothing passed");
    Test.assertEqualMessage(ClackTesting.joinedNumbers(Roll.steps(100, 101)), "101", "one minute");
    Test.assertEqualMessage(ClackTesting.joinedNumbers(Roll.steps(478, 481)), "479 480 481", "three missed minutes, each rolled");
    Test.assertEqualMessage(Roll.steps(100, 104).size(), 4, "four is the most");
    Test.assertEqualMessage(ClackTesting.joinedNumbers(Roll.steps(100, 105)), "105", "five missed: straight to now");
    Test.assertEqualMessage(ClackTesting.joinedNumbers(Roll.steps(1439, 1)), "0 1", "across midnight");
    Test.assertEqualMessage(ClackTesting.joinedNumbers(Roll.steps(1439, 300)), "300", "a long sleep across midnight");
    Test.assertEqualMessage(ClackTesting.joinedNumbers(Roll.steps(1140, 480)), "480", "last lit at 19:00, woken at 8:00");
    Test.assertEqualMessage(ClackTesting.joinedNumbers(Roll.steps(480, 420)), "420", "the clock an hour back");
    Test.assertEqualMessage(Roll.steps(481, 480).size(), 0, "a step armed ahead of the clock");
    Test.assertEqualMessage(Roll.steps(0, 1439).size(), 0, "and one armed ahead of midnight");

    Test.assertEqualMessage(Roll.pushFrames(1.0), 20, "a one-second push is twenty frames");
    Test.assertEqualMessage(Roll.pushFrames(0.01), 1, "one frame at least");
    var table = Drops.TABLES[0];
    var p = Roll.profile(0.5, table);
    Test.assertEqualMessage(p.size(), 10 + table.size() - 1, "the push's frames then the drop's");
    Test.assertMessage(p[0] > 0.0 && p[0] < table[0], "the push starts small");
    Test.assertMessage((p[9] - table[0]).abs() < 0.01, "and ends at the release angle");
    for (var i = 1; i < 10; i++) {
        Test.assertMessage(p[i] > p[i - 1], "the push only rises");
    }
    Test.assertMessage((p[p.size() - 1] - 180.0).abs() < 0.01, "every drop ends flat");
    for (var n = 0; n < Drops.COUNT; n++) {
        var t = Drops.TABLES[n];
        Test.assertMessage(t[0] >= 12.0 && t[0] <= 30.0, "release between 12 and 30 degrees");
        Test.assertMessage(t.size() >= 6 && t.size() <= 40, "a drop of six to forty frames");
        Test.assertMessage((t[t.size() - 1] - 180.0).abs() < 0.01, "at rest at 180");
    }
    for (var k = 0; k < 20; k++) {
        var v = Roll.between(0.6, 1.4);
        Test.assertMessage(v >= 0.6 && v <= 1.4, "a push in range");
        Test.assertMessage(Roll.table().size() > 0, "a table every time");
    }
    return true;
}

// Every style, awake by day and under the lamp, mid-flip, and in standby
(:test)
function testClackDrawsEveryMode(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();

    var view = new ClackView();
    view.setStill();
    view.onLayout(dc);
    view.onUpdate(dc);                            // whatever the simulator's clock says

    for (var style = 0; style < Layout.STYLES; style++) {
        Application.Properties.setValue("Style", style);
        ClackSettings.changedOnPhone();
        view.reloadSettings();
        var started = System.getTimer();
        view.setState(21, 5, true, true);
        view.onUpdate(dc);
        logger.debug("style " + style + " night, first frame: " + (System.getTimer() - started) + " ms");
        view.setState(14, 38, false, true);
        started = System.getTimer();
        view.onUpdate(dc);
        logger.debug("style " + style + " day: " + (System.getTimer() - started) + " ms");
        view.setState(12, 59, true, false);       // 12-hour, the widest, the flag
        view.onUpdate(dc);
        view.setState(9, 5, false, false);        // a blank hour tens leaf
        view.onUpdate(dc);
        // the units leaf through its fall, the tens leaf and an hour leaf with it
        view.setState(21, 8, true, true);
        var angles = [5, 30, 60, 89, 90, 91, 120, 160, 179] as Array<Number>;
        for (var a = 0; a < angles.size(); a++) {
            view.setFlip(3, "9", angles[a]);
            view.setFlip(2, "1", 180 - angles[a]);
            view.setFlip(1, "2", angles[a]);
            started = System.getTimer();
            view.onUpdate(dc);
            if (a == 2) {
                logger.debug("style " + style + " mid-flip frame: " + (System.getTimer() - started) + " ms");
            }
        }
        // standby, day and night
        view.setState(8, 8, false, true);
        view.setAwake(false);
        started = System.getTimer();
        view.onUpdate(dc);
        logger.debug("style " + style + " standby: " + (System.getTimer() - started) + " ms");
        view.setState(8, 8, true, true);
        view.onUpdate(dc);
        view.setState(12, 59, false, false);
        view.onUpdate(dc);
        view.setAwake(true);
        view.release();
    }
    Application.Properties.setValue("Style", 1);
    Application.Storage.deleteValue(Lib.Whose.SOURCE);

    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    return true;
}

// A wake: the leaves roll through the missed minutes and show now
(:test)
function testClackRollsOnWake(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    var view = new ClackView();
    view.setStill();
    view.onLayout(dc);
    view.setState(7, 58, true, true);
    // an ordinary day of its own: on the 1st of January the leaves roll to the
    // year at midnight (testMidnightTrigger), and run on that day this test
    // read "2027" where it asks for 00:00 (2027-01-01)
    view.setClock(2026, 6, 15, 7, 58);
    view.onUpdate(dc);
    var frames = view.rollTo(8 * 60 + 1);
    logger.debug("07:58 to 08:01 in " + frames + " frames");
    Test.assertMessage(frames > 20 && frames < 400, "three minutes rolled in a few seconds of frames");
    Test.assertEqualMessage(ClackTesting.joined(view.shows()), "0801", "the leaves show 08:01");
    view.onUpdate(dc);
    frames = view.rollTo(23 * 60 + 59);
    Test.assertEqualMessage(ClackTesting.joined(view.shows()), "2359", "a long sleep: straight to 23:59");
    frames = view.rollTo(0);
    Test.assertEqualMessage(ClackTesting.joined(view.shows()), "0000", "midnight: all four leaves");
    Test.assertMessage(frames > 10, "and they fell, a beat apart");
    view.setState(12, 59, false, false);
    view.rollTo(13 * 60);
    Test.assertEqualMessage(ClackTesting.joined(view.shows()), "100", "1:00 PM: the hour tens leaf to a blank");
    view.onUpdate(dc);
    view.release();
    return true;
}

// A start lights at once: its first frame draws the
// leaves flat, each frame after makes one half, then the lamp's pool goes
// in over a few frames
(:test)
function testClackLightsFirst(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
              as Graphics.BufferedBitmap).getDc();
    var view = new ClackView();
    view.setStill();
    view.setGradual();
    view.onLayout(dc);
    view.setState(21, 5, true, true);
    var started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("first frame, flat: " + (System.getTimer() - started) + " ms");
    Test.assertEqualMessage(view.halvesMade(), 0, "the first frame makes no half");
    Test.assertMessage(!view.lit(), "and the face is not yet lit through");
    for (var n = 1; n <= 8; n++) {
        view.onUpdate(dc);
        Test.assertEqualMessage(view.halvesMade(), n, "one half a frame");
    }
    var frames = 0;
    while (!view.lit() && frames < 10) {
        view.onUpdate(dc);
        frames++;
    }
    logger.debug("the lamp's pool in " + frames + " frames");
    Test.assertMessage(view.lit() && frames >= 2 && frames <= 5, "the lamp's pool over a few frames");
    // by day the face is lit once the halves are made; a flip makes the rest at once
    view.setState(14, 38, false, true);
    view.onUpdate(dc);
    Test.assertEqualMessage(view.halvesMade(), 1, "remade a half a frame");
    view.setFlip(3, "9", 30);
    Test.assertEqualMessage(view.halvesMade(), 8, "a flip makes every half first");
    view.onUpdate(dc);
    Test.assertMessage(view.lit(), "lit by day with the halves made");
    view.release();
    return true;
}

// The helpers of the looks' and colours' tests
(:test)
module ClackHelp {

    // A look or a colour drawn every way: by day, under the lamp, mid-flip,
    // the 12-hour flag, and in standby by day and night
    function states(view as ClackView, dc as Dc) as Void {
        view.setState(21, 5, true, true);
        view.onUpdate(dc);
        view.setState(14, 38, false, true);
        view.onUpdate(dc);
        view.setFlip(3, "9", 60);
        view.setFlip(1, "5", 120);
        view.onUpdate(dc);
        view.setState(12, 59, true, false);
        view.onUpdate(dc);
        view.setState(8, 8, false, true);
        view.setAwake(false);
        view.onUpdate(dc);
        view.setState(8, 8, true, true);
        view.onUpdate(dc);
        view.setAwake(true);
        view.release();
    }

    function restore(look as Application.Storage.ValueType, source as Application.Storage.ValueType) as Void {
        Application.Properties.setValue("Style", 1);
        Application.Properties.setValue("Accent", 0);
        Application.Properties.setValue("DataColor", 0);
        Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);   // a hold moves the phone's setting too
        Application.Storage.deleteValue(Lib.Look.SEEN);
        Lib.Look.changedAt = null;
        if (look instanceof Number) {
            Application.Storage.setValue(Lib.Look.KEY, look);
        } else {
            Application.Storage.deleteValue(Lib.Look.KEY);
        }
        if (source instanceof String) {
            Application.Storage.setValue(Lib.Whose.SOURCE, source);
        } else {
            Application.Storage.deleteValue(Lib.Whose.SOURCE);
        }
    }

    function joined(s as [Number, Number, Number]) as String {
        return s[0] + " " + s[1] + " " + s[2];
    }
}

// Every look in the original and a zoomed view, and every plastic and ink;
// the defaults are the face as it was (DAY and NIGHT)
(:test)
function testClackLooksAndColors(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
              as Graphics.BufferedBitmap).getDc();
    var look = Application.Storage.getValue(Lib.Look.KEY);
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    Application.Properties.setValue("Accent", 0);
    Application.Properties.setValue("DataColor", 0);
    ClackSettings.changedOnPhone();
    var view = new ClackView();
    view.setStill();
    view.onLayout(dc);
    view.setState(14, 38, false, true);
    var c = view.colors();
    Test.assertEqualMessage(ClackTesting.joinedNumbers(c),
                            ClackTesting.joinedNumbers([0x2C2C2C, 0x1A1A1A, 0x0E0E0E, 0x202020, 0x4E4E4E, 0x3C3C3C, 0x787878, 0x282828,
                                                        0xE8E8E8, 0xE8E8E8, 0xAAAAAA, 0xE8E8E8, 0x808080] as Array<Number>),
                            "by day, black leaves and white digits as they were");
    view.setState(21, 5, true, true);
    c = view.colors();
    Test.assertEqualMessage(ClackTesting.joinedNumbers(c),
                            ClackTesting.joinedNumbers([0x1A0F07, 0x0E0804, 0x060302, 0x120A05, 0x78461C, 0x3C240E, 0xAA6E32, 0x2C1A0A,
                                                        0x966030, 0xFFDAA0, 0xD69654, 0x966030, 0x966836] as Array<Number>),
                            "and under the lamp");

    var styles = [0, 1] as Array<Number>;
    for (var v = 0; v < styles.size(); v++) {
        Application.Properties.setValue("Style", styles[v]);
        for (var m = 0; m < Lib.Look.MODES; m++) {
            Application.Storage.setValue(Lib.Look.KEY, m);
            ClackSettings.changedOnPhone();
            view.reloadSettings();
            ClackHelp.states(view, dc);
        }
    }
    // high visibility: the hours fluorescent, the minutes white, no lamp after sunset
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.BRIGHT_GREEN);
    view.reloadSettings();
    view.setState(21, 5, true, true);
    c = view.colors();
    Test.assertMessage(c[11] == Lib.Look.VOLT && c[8] == 0xFFFFFF && c[0] == 0x2C2C2C, "high visibility: green hours, white minutes, no lamp");
    // low light: the lamp on by day
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.LOW);
    view.reloadSettings();
    view.setState(14, 38, false, true);
    Test.assertEqualMessage(view.colors()[0], 0x1A0F07, "low light: the lamp on all day");
    // every plastic and ink
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    for (var k = 0; k < Choices.LEAVES.size(); k++) {
        Application.Properties.setValue("Accent", k);
        Application.Properties.setValue("DataColor", k % Choices.DIGITS.size());
        ClackSettings.changedOnPhone();
        view.reloadSettings();
        view.setState(14, 38, false, true);
        c = view.colors();
        Test.assertEqualMessage(c[0], (Choices.LEAVES[k] >> 1) & 0x7F7F7F, "the plastic, at its own shade");
        Test.assertEqualMessage(c[8], Choices.DIGITS[k % Choices.DIGITS.size()], "the ink");
        ClackHelp.states(view, dc);
    }
    Test.assertEqualMessage(Choices.PERSONAS.size(), Choices.NAMES.size(), "a name for every persona");
    ClackHelp.restore(look, source);
    return true;
}

// A change in the phone app (or the watch's settings menu) and one in the
// watch face editor each take, the later winning; the editor's colours are
// snapped to the lists
(:test)
function testClackPhoneAndEditor(logger as Logger) as Boolean {
    var look = Application.Storage.getValue(Lib.Look.KEY);
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    Test.assertEqualMessage(ClackSettings.nearest(0x384C80, Choices.LEAVES), 1, "the editor's navy is navy");
    Test.assertEqualMessage(ClackSettings.nearest(0xFFB431, Choices.DIGITS), 2, "and near amber is amber");
    Application.Properties.setValue("Style", 3);
    Application.Properties.setValue("Accent", 2);
    Application.Properties.setValue("DataColor", 3);
    ClackSettings.changedOnPhone();
    var s = ClackSettings.read();
    Test.assertEqualMessage(ClackHelp.joined(s), "3 2 3", "the phone changed last: Bebas, oxblood, lemon");
    Lib.Whose.handOver();
    s = ClackSettings.read();
    Test.assertMessage(s[0] >= 0 && s[0] < Layout.STYLES && s[1] >= 0 && s[1] < Choices.LEAVES.size()
                       && s[2] >= 0 && s[2] < Choices.DIGITS.size(), "then the editor: a view, a plastic and an ink");
    if (Application has :WatchFaceConfig && WatchFaceConfig.getSettings(null) != null) {
        Test.assertEqualMessage(s[0], (WatchFaceConfig.getSettings(null) as WatchFaceConfig.Settings).styleId, "the editor's view");
    }
    Application.Properties.setValue("Style", 1);
    Application.Properties.setValue("Accent", 1);
    Application.Properties.setValue("DataColor", 2);
    ClackSettings.changedOnPhone();
    Test.assertEqualMessage(ClackHelp.joined(ClackSettings.read()), "1 1 2", "and the phone again");
    ClackHelp.restore(look, source);
    return true;
}

// The hold steps to the next look, its name standing in for the date for a
// moment, in both views; Lib.WatchMenu offers the phone app's list
(:test)
function testClackHoldAndMenu(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
              as Graphics.BufferedBitmap).getDc();
    var look = Application.Storage.getValue(Lib.Look.KEY);
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    var view = new ClackView();
    view.setStill();
    view.onLayout(dc);
    for (var style = 0; style <= 1; style++) {
        Application.Properties.setValue("Style", style);
        ClackSettings.changedOnPhone();
        view.reloadSettings();
        view.setState(14, 38, false, true);
        view.onUpdate(dc);
        var before = Lib.Look.mode();
        var next = Lib.Look.next();
        view.reloadSettings();
        Test.assertEqualMessage(next, Lib.Look.ORDER[(Lib.Look.ORDER.indexOf(before) + 1) % Lib.Look.MODES], "the hold: the next look");
        Test.assertMessage(Lib.Look.shown(), "its name showing");
        view.onUpdate(dc);
        Lib.Look.changedAt = null;                 // the moment over: the date back
        view.onUpdate(dc);
    }

    var entries = Choices.entries();
    Test.assertEqualMessage(entries.size(), 5, "the look, the view, the leaves, the digits and the date");
    Test.assertMessage(entries[0][1] == null, "the look first");
    for (var i = 0; i < entries.size(); i++) {
        Test.assertEqualMessage(entries[i][2].size(), entries[i][3].size(), "a label for every choice");
    }
    Test.assertEqualMessage(entries[1][3].size(), Layout.STYLES, "every view");
    Test.assertEqualMessage(entries[2][3].size(), Choices.LEAVES.size(), "every plastic");
    Test.assertEqualMessage(entries[3][3].size(), Choices.DIGITS.size(), "every ink");
    Lib.WatchMenu.choose(entries[2], 3);
    Test.assertMessage(Lib.Whose.phones(entries[2][1] as String), "a choice on the watch wins over the editor");
    Test.assertEqualMessage(ClackSettings.read()[1], 3, "and is the plastic drawn");
    Lib.WatchMenu.choose(entries[4], 1);
    Test.assertEqualMessage(Application.Properties.getValue("Date"), false, "the date switched off");
    Lib.WatchMenu.choose(entries[4], 0);
    Lib.WatchMenu.choose(entries[0], 4);              // the fifth look in the order: low light
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "the look chosen as a hold chooses it");
    ClackHelp.restore(look, source);
    return true;
}

// Midnight's arithmetic: the count to midnight on the 31st, the new year's
// window on the 1st, how long the year holds, its digits
(:test)
function testMidnightArithmetic(logger as Logger) as Boolean {
    Test.assertEqualMessage(NewYear.caption(21 * 60 + 48, 2027), "2H12 TO 2027", "21:48: the mockup's moment");
    Test.assertEqualMessage(NewYear.caption(23 * 60 + 26, 2027), "34 MIN TO 2027", "23:26: the last hour in minutes");
    Test.assertEqualMessage(NewYear.count(23 * 60), "1H00", "23:00: an hour to go");
    Test.assertEqualMessage(NewYear.count(23 * 60 + 1), "59 MIN", "23:01");
    Test.assertEqualMessage(NewYear.count(23 * 60 + 59), "1 MIN", "23:59: one minute");
    Test.assertEqualMessage(NewYear.count(1), "23H59", "00:01 on the 31st");
    Test.assertEqualMessage(NewYear.count(0), "24H00", "00:00 on the 31st: a whole day");
    Test.assertEqualMessage(NewYear.count(12 * 60 + 5), "11H55", "12:05");
    Test.assertEqualMessage(NewYear.count(-2), "2 MIN", "a minute of the day given as negative");
    Test.assertEqualMessage(NewYear.flap(23 * 60 + 26, 2027), "34 MIN\nTO 2027", "the zoomed flap: the count over the year");

    Test.assertMessage(NewYear.due(12, 31, 0, true), "the 31st's push into midnight starts the year");
    Test.assertMessage(!NewYear.due(12, 31, 0, false), "a wake at 00:00 on the 31st does not");
    Test.assertMessage(!NewYear.due(12, 31, 23 * 60 + 59, true), "nor does 23:59");
    Test.assertMessage(NewYear.due(1, 1, 0, false), "a wake at 00:00 on the 1st");
    Test.assertMessage(NewYear.due(1, 1, 23, false), "a wake at 00:23");
    Test.assertMessage(NewYear.due(1, 1, 59, false), "a wake at 00:59, the end of the first hour");
    Test.assertMessage(!NewYear.due(1, 1, 60, false), "01:00 is too late");
    Test.assertMessage(!NewYear.due(1, 1, 23 * 60, false), "and so is the evening");
    Test.assertMessage(!NewYear.due(1, 2, 5, false), "the 2nd: nothing");
    Test.assertMessage(!NewYear.due(12, 30, 0, true), "the 30th's midnight: nothing");
    Test.assertMessage(!NewYear.due(6, 1, 0, true), "the 1st of another month: nothing");
    Test.assertMessage(NewYear.season(12, 30) && NewYear.season(12, 31) && NewYear.season(1, 1), "the 30th, 31st and 1st");
    Test.assertMessage(!NewYear.season(1, 2) && !NewYear.season(12, 29) && !NewYear.season(12, 15), "and no other day");

    Test.assertEqualMessage(NewYear.last(23, 50.0), 23, "50 s left: the year holds to the end of this minute");
    Test.assertEqualMessage(NewYear.last(23, 30.0), 23, "30 s left: still this minute");
    Test.assertEqualMessage(NewYear.last(23, 12.0), 24, "12 s left: through the next minute too");
    Test.assertEqualMessage(ClackTesting.joined(NewYear.digits(2027)), "2027", "the new year's digits");
    return true;
}

// The date line on the 31st, under the leaves and on the zoomed flaps, drawn
// in every style; the 1st's date on the flaps
(:test)
function testMidnightCaptions(logger as Logger) as Boolean {
    var dc = ClackTesting.screen();
    Application.Storage.deleteValue("Year");
    var view = ClackTesting.view(dc);
    var times = [[21, 48, "2H12 TO 2027", "2H12"], [23, 26, "34 MIN TO 2027", "34 MIN"], [23, 0, "1H00 TO 2027", "1H00"],
                 [23, 59, "1 MIN TO 2027", "1 MIN"], [0, 1, "23H59 TO 2027", "23H59"], [9, 5, "14H55 TO 2027", "14H55"]]
                as Array<Array>;
    for (var style = 0; style < Layout.STYLES; style++) {
        Application.Properties.setValue("Style", style);
        ClackSettings.changedOnPhone();
        view.reloadSettings();
        for (var k = 0; k < times.size(); k++) {
            var t = times[k];
            view.setMoment(2026, 12, 31, t[0] as Number, t[1] as Number, true, k != 5);
            Test.assertEqualMessage(view.dateLine(), t[2] as String, "the date line at " + (t[0] as Number) + ":" + (t[1] as Number));
            Test.assertEqualMessage(ClackTesting.cap(view, 2), (t[3] as String) + "\nTO 2027", "the zoomed tens leaf at " + (t[0] as Number) + ":" + (t[1] as Number));
            Test.assertEqualMessage(ClackTesting.cap(view, 3), "-", "nothing on the units leaf");
            view.onUpdate(dc);
        }
        view.setMoment(2026, 12, 31, 21, 48, false, true);
        view.setAwake(false);
        view.onUpdate(dc);                        // standby: the captions off, as always
        view.setAwake(true);
        view.setMoment(2027, 1, 1, 0, 5, true, true);
        Test.assertEqualMessage(view.dateLine(), "FRI 1", "the 1st: the date again");
        Test.assertEqualMessage(ClackTesting.cap(view, 2), "FRI 1", "on the flap too");
        Test.assertMessage(view.captionOf(3) == null, "and nothing on the units leaf");
        view.onUpdate(dc);
        view.release();
    }
    // the 30th's last minute rolls into the 31st: its leaves carry the 31st's line
    view.setMoment(2026, 12, 30, 23, 59, true, true);
    Test.assertEqualMessage(ClackTesting.cap(view, 2), "WED 30", "the 30th");
    view.targetOf(0, true);
    Test.assertEqualMessage(ClackTesting.cap(view, 2), "24H00\nTO 2027", "the leaves falling into the 31st: a whole day to go");
    Application.Properties.setValue("Style", 1);
    Application.Storage.deleteValue(Lib.Whose.SOURCE);
    Application.Storage.deleteValue("Year");
    return true;
}

// The new year on the leaves: at midnight when awake, on the first wake in
// the first hour of the 1st when asleep, once, and then back to the time
(:test)
function testMidnightTrigger(logger as Logger) as Boolean {
    var dc = ClackTesting.screen();
    Application.Storage.deleteValue("Year");
    var view = ClackTesting.view(dc);
    // awake at midnight: the 23:59 push lands on 2027, the next minute's on the time
    view.setMoment(2026, 12, 31, 23, 59, true, true);
    Test.assertEqualMessage(ClackTesting.joined(view.targetOf(0, true)), "2027", "the push into midnight rolls to 2027");
    view.setClock(2027, 1, 1, 0, 0);
    Test.assertEqualMessage(ClackTesting.joined(view.targetOf(0, false)), "2027", "the year holds through 00:00");
    Test.assertEqualMessage(ClackTesting.joined(view.targetOf(1, true)), "0001", "and 00:01 is the time again");
    Test.assertEqualMessage(ClackTesting.joined(view.targetOf(2, false)), "0002", "once a year");
    view.release();

    // asleep at midnight: the first wake in the first hour rolls the leaves to the year, then back
    Application.Storage.deleteValue("Year");
    view = ClackTesting.view(dc);
    view.setMoment(2026, 12, 31, 22, 10, true, true);
    view.onUpdate(dc);
    view.setClock(2027, 1, 1, 0, 23);
    view.rollTo(23);
    Test.assertEqualMessage(ClackTesting.joined(view.shows()), "2027", "a wake at 00:23: the leaves show 2027");
    view.onUpdate(dc);
    view.setClock(2027, 1, 1, 0, 25);
    view.rollTo(25);
    Test.assertEqualMessage(ClackTesting.joined(view.shows()), "0025", "a minute or so later, the time");
    view.release();

    // a restarted face does not roll the year again (Storage)
    view = ClackTesting.view(dc);
    view.setMoment(2027, 1, 1, 0, 30, true, true);
    Test.assertEqualMessage(ClackTesting.joined(view.targetOf(30, false)), "0030", "rolled already: the time");
    view.release();

    // the window: the first hour of the 1st and no other
    var cases = [[2027, 1, 1, 0, 59, "2027"], [2027, 1, 1, 1, 0, "0100"], [2027, 1, 2, 0, 5, "0005"],
                 [2026, 12, 31, 0, 0, "0000"], [2026, 12, 15, 0, 0, "0000"]] as Array<Array>;
    for (var k = 0; k < cases.size(); k++) {
        var c = cases[k];
        Application.Storage.deleteValue("Year");
        view = ClackTesting.view(dc);
        view.setMoment(c[0] as Number, c[1] as Number, c[2] as Number, c[3] as Number, c[4] as Number, true, true);
        var minute = (c[3] as Number) * 60 + (c[4] as Number);
        Test.assertEqualMessage(ClackTesting.joined(view.targetOf(minute, false)), c[5] as String,
                                "a wake at " + (c[3] as Number) + ":" + (c[4] as Number) + " on " + (c[2] as Number) + "/" + (c[1] as Number));
        view.release();
    }
    Application.Storage.deleteValue("Year");
    return true;
}

// An ordinary day is unchanged: every minute of 15 December (and of the 29th
// and 2 January, either side of the new year's days) rolls to the time as
// before, the date line and the flaps carry the date as before, and the face
// draws in every style awake and in standby
(:test)
function testOrdinaryDayUnchanged(logger as Logger) as Boolean {
    var dc = ClackTesting.screen();
    Application.Storage.deleteValue("Year");
    var view = ClackTesting.view(dc);
    var days = [[2026, 12, 15, "TUE 15"], [2026, 12, 29, "TUE 29"], [2027, 1, 2, "SAT 2"]] as Array<Array>;
    for (var k = 0; k < days.size(); k++) {
        var d = days[k];
        view.setMoment(d[0] as Number, d[1] as Number, d[2] as Number, 10, 37, true, true);
        Test.assertEqualMessage(view.dateLine(), d[3] as String, "the date line, as before");
        Test.assertEqualMessage(ClackTesting.cap(view, 2), d[3] as String, "the date on the zoomed flap, as before");
        Test.assertMessage(view.captionOf(3) == null, "nothing on the units leaf");
        for (var m = 0; m < Roll.MINUTES; m++) {
            var want = ClackTesting.joined(Roll.digits(m, true));
            if (!ClackTesting.joined(view.targetOf(m, true)).equals(want) || !ClackTesting.joined(view.targetOf(m, false)).equals(want)) {
                Test.assertMessage(false, "minute " + m + " rolls to the time");
            }
        }
    }
    view.setMoment(2026, 12, 15, 0, 0, true, false);
    Test.assertEqualMessage(ClackTesting.joined(view.targetOf(0, false)), "1200", "12-hour midnight, as before");
    for (var style = 0; style < Layout.STYLES; style++) {
        Application.Properties.setValue("Style", style);
        ClackSettings.changedOnPhone();
        view.reloadSettings();
        view.setMoment(2026, 12, 15, 10, 37, true, true);
        view.onUpdate(dc);
        view.setMoment(2026, 12, 15, 14, 38, false, false);
        view.onUpdate(dc);
        view.setAwake(false);
        view.onUpdate(dc);
        view.setAwake(true);
        view.release();
    }
    Application.Properties.setValue("Style", 1);
    Application.Storage.deleteValue(Lib.Whose.SOURCE);
    Application.Storage.deleteValue("Year");
    return true;
}

// The countdown in its room at every size: on the zoomed leaf inside the
// leaf and the rim, both lines, and under the original view's leaves inside
// the rim, from the longest count to the last minute
(:test)
function testMidnightFits(logger as Logger) as Boolean {
    var dc = ClackTesting.screen();
    Application.Storage.deleteValue("Year");
    var view = ClackTesting.view(dc);
    var minutes = [0, 1, 9 * 60 + 5, 21 * 60 + 48, 23 * 60 + 16, 23 * 60 + 59] as Array<Number>;
    for (var style = 0; style < Layout.STYLES; style++) {
        Application.Properties.setValue("Style", style);
        ClackSettings.changedOnPhone();
        view.reloadSettings();
        for (var k = 0; k < minutes.size(); k++) {
            view.setMoment(2026, 12, 31, minutes[k] / 60, minutes[k] % 60, true, false);
            view.onUpdate(dc);
            var spare = view.countSpare(dc);
            logger.debug("style " + style + " " + view.dateLine() + ": " + spare + " px to spare");
            Test.assertMessage(spare >= 0, "style " + style + ", " + view.dateLine() + " runs " + (-spare) + " px over");
        }
        view.release();
    }
    Application.Properties.setValue("Style", 1);
    Application.Storage.deleteValue(Lib.Whose.SOURCE);
    return true;
}

// The countdown changes by a flap, never by the leaves remade under it: a
// minute of the 31st turns the tens leaf to its own digit with the next
// count on it. An ordinary midnight still remakes the leaves for its date
(:test)
function testMidnightTurnsItsLeaf(logger as Logger) as Boolean {
    var dc = ClackTesting.screen();
    Application.Storage.deleteValue("Year");
    Application.Properties.setValue("Style", 1);      // the zoomed view, whose leaves carry the line
    ClackSettings.changedOnPhone();
    var view = ClackTesting.view(dc);
    view.setMoment(2026, 12, 31, 21, 43, true, true);
    view.onUpdate(dc);
    Test.assertEqualMessage(view.halvesMade(), 8, "the leaves made");
    Test.assertEqualMessage(view.printed(2) as String, "2H17\nTO 2027", "21:43 on the leaf");
    view.setClock(2026, 12, 31, 21, 44);
    Test.assertEqualMessage(view.halvesMade(), 8, "a new count remakes nothing");
    Test.assertEqualMessage(view.printed(2) as String, "2H17\nTO 2027", "nor changes the leaf before it turns");
    view.rollTo(21 * 60 + 44);
    Test.assertEqualMessage(ClackTesting.joined(view.shows()), "2144", "21:44");
    Test.assertEqualMessage(view.printed(2) as String, "2H16\nTO 2027", "the tens leaf turned to its own 4 with the next count");
    view.setMoment(2026, 12, 15, 23, 59, true, true);
    view.onUpdate(dc);
    view.setClock(2026, 12, 16, 0, 0);
    Test.assertEqualMessage(view.halvesMade(), 0, "an ordinary midnight remakes the leaves for the date, as before");
    view.setMoment(2026, 12, 29, 23, 59, true, true);
    view.onUpdate(dc);
    view.setClock(2026, 12, 30, 0, 0);
    Test.assertEqualMessage(view.halvesMade(), 0, "and so does the one into the 30th");
    view.release();
    Application.Storage.deleteValue(Lib.Whose.SOURCE);
    Application.Storage.deleteValue("Year");
    return true;
}

// In the watch's own face editor a frame comes only when the wearer does
// something there, and one the face asks for does not (a fēnix 8,
// 2026-12-31): a start there is every half made and the lamp's pool in, in
// its first frame; a plastic, an ink or a view chosen is every half made
// again in the one frame that follows; and a minute that turned is on the
// leaves at once, nothing rolling. On the wrist a start is as it was, the
// leaves flat first; the face knows the editor from the start it makes and
// from what it asks of the delegate, until the next wake
(:test)
function testClackWholeInTheEditor(logger as Logger) as Boolean {
    var dc = ClackTesting.screen();
    var look = Application.Storage.getValue(Lib.Look.KEY);
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    // the phone's from here, whatever the watch face editor holds (the simulator keeps its last choices)
    Application.Storage.setValue(Lib.Whose.SOURCE, Lib.Whose.PHONE);
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    Application.Properties.setValue("Style", 1);
    Application.Properties.setValue("Accent", 0);
    Application.Properties.setValue("DataColor", 0);
    ClackSettings.changedOnPhone();
    Lib.Editor.woke();
    var view = new ClackView();
    view.setStill();
    view.setGradual();                     // the halves and the lamp's pool over frames, as on the watch
    view.onLayout(dc);
    view.setMoment(2026, 10, 15, 10, 5, true, true);
    view.onUpdate(dc);
    Test.assertEqualMessage(view.halvesMade(), 0, "on the wrist a start's first frame makes no half");
    Test.assertMessage(!view.lit(), "and the face is not yet lit through");
    view.release();
    view = null;

    Lib.Editor.begun(null);
    Test.assertMessage(!Lib.Editor.on, "a start with nothing said is no editor's");
    Lib.Editor.begun({:launchedFromGlance => true});
    Test.assertMessage(!Lib.Editor.on, "nor one from somewhere else");
    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Lib.Editor.on, "the editor says so when it starts the face");
    Test.assertMessage(!Lib.Editor.asked(), "and what it asks after is not the first");
    var whole = new ClackView();
    whole.setStill();
    whole.setGradual();
    whole.onLayout(dc);
    whole.setMoment(2026, 10, 15, 10, 5, true, true);
    whole.onUpdate(dc);
    Test.assertEqualMessage(whole.halvesMade(), 8, "in the editor a start's first frame makes every half");
    Test.assertMessage(whole.lit(), "and the lamp's pool: the face whole");

    Application.Properties.setValue("Accent", 2);
    Application.Properties.setValue("DataColor", 3);
    ClackSettings.changedOnPhone();
    whole.reloadSettings();                // a plastic and an ink chosen
    Test.assertEqualMessage(whole.halvesMade(), 0, "a plastic chosen: every half is to be made again");
    whole.onUpdate(dc);
    Test.assertMessage(whole.halvesMade() == 8 && whole.lit(), "and is, in the one frame that follows");
    Test.assertEqualMessage(ClackTesting.joined(whole.shows()), "1005", "the time as it was");
    Application.Properties.setValue("Style", 0);
    ClackSettings.changedOnPhone();
    whole.reloadSettings();                // another view: the leaves laid out again
    Test.assertEqualMessage(whole.halvesMade(), 0, "a view chosen: every half for its layout");
    whole.onUpdate(dc);
    Test.assertMessage(whole.halvesMade() == 8 && whole.lit(), "made in the one frame too, no frame of flat leaves");

    whole.setClock(2026, 10, 15, 10, 8);   // the clock three minutes on with the editor open
    whole.onUpdate(dc);
    Test.assertEqualMessage(ClackTesting.joined(whole.shows()), "1008", "a minute that turned is on the leaves at once");
    Test.assertMessage(whole.halvesMade() == 8 && whole.lit(), "every half made for it");
    Test.assertEqualMessage(whole.rollTo(10 * 60 + 8), 0, "and nothing rolling");
    whole.setFlip(3, "9", 60);             // a leaf caught mid-flip as the editor takes the face
    whole.onUpdate(dc);
    Test.assertEqualMessage(ClackTesting.joined(whole.shows()), "1008", "a leaf mid-flip is the time's again");
    Test.assertEqualMessage(whole.rollTo(10 * 60 + 8), 0, "with no flip left to run");

    // a face the editor did not start learns of it from the first thing asked
    Lib.Editor.woke();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    var delegate = new ClackDelegate(whole);
    delegate.onWatchFaceConfigEdited({:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false}
                                     as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean});
    Test.assertMessage(Lib.Editor.on, "the editor's event says the editor has the face");
    whole.onUpdate(dc);
    Test.assertMessage(whole.halvesMade() == 8 && whole.lit(), "and the next frame is the face whole");
    whole.onExitSleep();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    whole.release();
    ClackHelp.restore(look, source);
    return true;
}

// A plastic chosen in the watch face editor shows as it is chosen: with
// another look on, where the plastic and the ink are not what is drawn, your
// look goes on. An event that moves neither leaves the look as it is, the
// editor's first, as its pages open, too
(:test)
function testClackEditorChoiceShows(logger as Logger) as Boolean {
    if (!(Application has :WatchFaceConfig)) {
        logger.debug("no watch face editor here");
        return true;
    }
    var ids = WatchFaceConfig.getIds();
    var named = (ids != null && ids.size() > 0) ? ids[0] : null;
    var held = WatchFaceConfig.getSettings(named);
    if (held == null) {
        logger.debug("the editor has no settings here");
        return true;
    }
    var look = Application.Storage.getValue(Lib.Look.KEY);
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    var accent = held.accentColor;
    var before = (accent != null) ? accent.color : null;
    var dc = ClackTesting.screen();
    var view = ClackTesting.view(dc);
    var delegate = new ClackDelegate(view);
    Lib.Whose.handOver();
    var have = ClackSettings.read()[1];               // the face seen once: who has each setting is recorded
    Lib.Look.take(Lib.Look.BRIGHT);                   // a hold: high visibility, whose colours are its own
    view.reloadSettings();
    var options = {:type => WatchUi.WATCH_FACE_CONFIG_TYPE_ACCENT_COLOR, :committed => false};
    if (named != null) {
        options[:configId] = named;
    }
    var event = options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    delegate.onWatchFaceConfigEdited(event);          // the editor's first: nothing moved
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "an event that moves no colour leaves the look as it is");
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "and the next the same");

    var want = (have == 2) ? 3 : 2;
    var set = false;
    try {
        var picked = (accent != null) ? accent : new WatchFaceConfig.Color();
        picked.color = Choices.LEAVES[want];
        held.accentColor = picked;
        WatchFaceConfig.setSettings(named, held);
        var now = WatchFaceConfig.getSettings(named);
        var kept = (now != null) ? now.accentColor : null;
        set = kept != null && kept.color == Choices.LEAVES[want];
    } catch (e) {
        set = false;
    }
    if (!set) {
        logger.debug("the editor's settings can't be set here");
    } else {
        delegate.onWatchFaceConfigEdited(event);      // a plastic chosen in the editor, not yet kept
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a plastic chosen with another look on: your look goes on");
        Test.assertEqualMessage(ClackSettings.read()[1], want, "and the plastic chosen is the face's");
        view.setState(14, 38, false, true);
        Test.assertEqualMessage(view.colors()[0], (Choices.LEAVES[want] >> 1) & 0x7F7F7F, "drawn at its own shade");
        view.onUpdate(dc);
        logger.debug("a plastic chosen in the editor with another look on: shown, in your look");
    }
    try {
        if (accent != null) {
            accent.color = before;
        }
        held.accentColor = accent;
        WatchFaceConfig.setSettings(named, held);
    } catch (e) {
        logger.debug("the editor's colour could not be put back");
    }
    Lib.Editor.woke();
    view.release();
    ClackHelp.restore(look, source);
    return true;
}
