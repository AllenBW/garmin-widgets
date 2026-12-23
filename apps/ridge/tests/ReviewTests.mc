import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// Review 1's lessons for Ridge Pro (designs/pro/REVIEW-1.md;
// designs/ridgepro/DESIGN.md, "Review 1's lessons"), each held by a test.
// Fix 1, the source slot by slot, is SettingsQaTests.mc's.

// Fix 2: the readings are read at most once a minute while awake, at once
// after a settings change, never in standby, and not for another app's
// reading coming in; each update in between draws them as they were set out
(:test)
function testRidgeProReadsOnceAMinute(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    Lib.Readings.fix([15, 18, RidgeProTest.STEPS] as Array<Number>, RidgeProTest.samples());
    RidgeProTest.at(view, dc, true);
    var reads = Lib.Readings.reads();
    var started = System.getTimer();
    for (var i = 0; i < 20; i++) {
        view.onUpdate(dc);                             // the second ticks, the spread work asks again
    }
    var took = System.getTimer() - started;
    Test.assertEqualMessage(Lib.Readings.reads(), reads, "not again in the same minute");
    var w = dc.getWidth();
    Test.assertMessage(RidgeProTest.whole(Lib.Readings.forms[0], w) && RidgeProTest.whole(Lib.Readings.forms[1], w) && RidgeProTest.whole(Lib.Readings.forms[2], w),
                       "still drawn every update");
    Lib.Readings.changed(new Complications.Id(Complications.COMPLICATION_TYPE_HEART_RATE));
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Readings.reads(), reads, "nor when another reading comes in");
    // the next minute
    view.setMoment(RidgeTest.DEC15 + 38280, RidgeTest.DEC15, RidgeTest.ZONE, RidgeTest.LAT, RidgeTest.LON, true, true);
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Readings.reads(), reads + 1, "read once in the next minute");
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Readings.reads(), reads + 1, "and only once");
    // standby, minutes on: nothing read
    view.setAwake(false);
    view.setMoment(RidgeTest.DEC15 + 38400, RidgeTest.DEC15, RidgeTest.ZONE, RidgeTest.LAT, RidgeTest.LON, true, true);
    RidgeTest.settle(view, dc);
    view.setMoment(RidgeTest.DEC15 + 38460, RidgeTest.DEC15, RidgeTest.ZONE, RidgeTest.LAT, RidgeTest.LON, true, true);
    RidgeTest.settle(view, dc);
    Test.assertEqualMessage(Lib.Readings.reads(), reads + 1, "nothing read in standby");
    view.setAwake(true);
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Readings.reads(), reads + 2, "read on waking in a new minute");
    // a settings change: read at the next update, in the same minute
    Lib.Readings.fix([15, 18, RidgeProTest.STEPS] as Array<Number>, RidgeProTest.three(RidgeProTest.reading("1310", "FT"),
               RidgeProTest.reading("88", ""), RidgeProTest.reading("9001", "")));
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Readings.reads(), reads + 3, "a settings change reads at once");
    logger.debug("20 updates in one minute, the readings read once: " + took + " ms in all");
    view.release();
    return true;
}

// Fix 2: a reading read the same keeps its set-out; one read different is
// set out again, and its neighbour in the row with it (what is drawn is what was read)
(:test)
function testRidgeProSetOutWhenChanged(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    Lib.Readings.fix([15, 18, RidgeProTest.STEPS] as Array<Number>, RidgeProTest.samples());
    RidgeProTest.at(view, dc, true);
    var middle = Lib.Readings._placed[1];
    var line = Lib.Readings._placed[2];
    // the same readings as the watch would give them a minute on, the left one longer
    Lib.Readings._fixed = RidgeProTest.three(RidgeProTest.reading("11240", "FT"), RidgeProTest.reading("72", ""), RidgeProTest.reading("8412", ""));
    view.setMoment(RidgeTest.DEC15 + 38280, RidgeTest.DEC15, RidgeTest.ZONE, RidgeTest.LAT, RidgeTest.LON, true, true);
    view.onUpdate(dc);
    Test.assertMessage(((Lib.Readings._placed[0] as Array)[2] as String).equals("11,240"), "the left set out again: 11,240 FT");
    // the row's two are centred as a pair, so the right one moves over; the line under them stays
    var right = Lib.Readings._placed[1] as Array;
    Test.assertMessage(right != middle && ((right[2] as String).equals("72")), "the right set out again beside it");
    Test.assertMessage(Lib.Readings._placed[2] == line, "the bottom line as it was");
    view.release();
    return true;
}

// Fix 5: a space between a word and its value, and sunrise and sunset told
// apart wherever the Sun is a reading: by a small rising or setting sun
// before the value, never a word (the owner, 2026-11-29); the bottom line's
// default is Ridge's own line
(:test)
function testRidgeProLettering(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    var w = dc.getWidth();
    var rise = ["12:48", "", null, null, 1] as Lib.Slots.Reading;
    var set = ["16:48", "", null, null, -1] as Lib.Slots.Reading;
    Test.assertMessage((Lib.Readings.words(Lib.Slots.SUN, rise)[0] as String).equals("") && (Lib.Readings.words(Lib.Slots.SUN, rise)[1] as String).equals("12:48"),
                       "a sunrise: no word, the value");
    Test.assertMessage((Lib.Readings.words(Lib.Slots.SUN, set)[0] as String).equals(""), "a sunset: no word");
    Test.assertMessage((Lib.Readings.GAP * Lib.Readings.EM_SMALL * w).toNumber() >= 1, "a space between word and value at the smaller size");
    // the Sun in both places in the row: its icon (rising in slot 0, setting
    // in slot 1) before the value, with a space
    Lib.Readings.fix([13, 14, 2] as Array<Number>, RidgeProTest.three(rise, set, RidgeProTest.reading("11873", "")));
    RidgeProTest.at(view, dc, true);
    for (var k = 0; k < 2; k++) {
        Test.assertMessage(Lib.Readings.forms[k] == Lib.Readings.FULL || Lib.Readings.forms[k] == Lib.Readings.SMALL, "the Sun's value whole in slot " + k);
        var p = Lib.Readings._placed[k] as Array;
        // the way it points is the face's own reckoning once it has the Sun
        // (Ridge's sunReading), the reading's own before
        var sun = view.sun;
        var rises = (sun != null && sun.next != null) ? sun.nextIsRise : (k == 0);
        Test.assertMessage((p[9] as Float) >= 0.0 && (p[10] as Boolean) == rises, "the Sun's icon, " + (rises ? "rising" : "setting") + ", slot " + k);
        Test.assertMessage((p[6] as Number) - (p[4] as Number) - (p[12] as Number) >= 1, "a space after the icon, slot " + k);
    }
    logger.debug(w + " px: (sun) 12:48 " + Lib.Readings.lefts[0] + ".." + Lib.Readings.rights[0] + " (form " + Lib.Readings.forms[0] + "), (sun) 16:48 "
                 + Lib.Readings.lefts[1] + ".." + Lib.Readings.rights[1] + " (form " + Lib.Readings.forms[1] + ")");
    Lib.Readings.fix([2, 15, 13] as Array<Number>, RidgeProTest.three(RidgeProTest.reading("11873", ""), RidgeProTest.reading("1240", "FT"), rise));
    RidgeProTest.at(view, dc, true);
    Test.assertEqualMessage(Lib.Readings.forms[Lib.Readings.LINE], Lib.Readings.OWN, "the Sun on the bottom line is Ridge's own line");
    view.release();
    return true;
}
