import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Test;

// Ridge Pro's own tests, run beside all of Ridge's (monkey.jungle compiles
// ../ridge/tests too): the three readings drawn in every state and look,
// the bottom line left to Ridge for the Sun, the widest values fitting at
// this watch's width on both lines, None drawing nothing, the editor's
// empty slots before it is used, standby without readings, the twelve
// colour sets.

(:test)
module RidgeProTest {

    const SUN = 13;        // Complications.COMPLICATION_TYPE_SUNRISE: the bottom line's default
    const STEPS = 2;

    function reading(value as String, unit as String) as Lib.Slots.Reading {
        return [value, unit, null, null, 0] as Lib.Slots.Reading;
    }

    // The sample readings for three slots
    function three(a as Lib.Slots.Reading, b as Lib.Slots.Reading, c as Lib.Slots.Reading) as Array<Lib.Slots.Reading> {
        return [a, b, c] as Array<Lib.Slots.Reading>;
    }

    function samples() as Array<Lib.Slots.Reading> {
        return three(reading("1240", "FT"), reading("72", ""), reading("8412", ""));
    }

    // The face laid out at this watch's size, the sample day's climb on it
    function view(dc as Dc) as RidgeView {
        var v = new RidgeView();
        v.onLayout(dc);
        v.setClimb(RidgeTest.times(17), RidgeTest.metres(RidgeTest.CLIMB));
        return v;
    }

    // 10:37 on the sample day, awake or in standby
    function at(v as RidgeView, dc as Dc, awake as Boolean) as Void {
        v.setAwake(awake);
        v.setMoment(RidgeTest.DEC15 + 38220, RidgeTest.DEC15, RidgeTest.ZONE, RidgeTest.LAT, RidgeTest.LON, true, true);
        RidgeTest.settle(v, dc);
    }

    // A reading drawn whole: at its full size on the fēnix 8 and wider
    // screens; on a smaller one, where words grow (Lib.Size) and are then
    // fitted to their room, at a smaller size too
    function whole(form as Number, w as Number) as Boolean {
        return form == Lib.Readings.FULL || (w < 454 && form == Lib.Readings.SMALL);
    }

    // A reading that keeps its word, as the widest do on the fēnix 8, and on
    // every screen: one too wide for its room even at the fēnix 8's pixels
    // takes the sizes it had before words were sized for the wrist, where it
    // kept its word, so a word that showed then is never dropped now
    function kept(form as Number, w as Number) as Boolean {
        return form == Lib.Readings.FULL || form == Lib.Readings.SMALL;
    }

    // The em a set-out reading is in, px
    function emOf(i as Number) as Float {
        var p = Lib.Readings._placed[i];
        return (p != null) ? (p as Array)[13] as Float : 0.0;
    }

    // The larger em of the row's two as set out
    function rowEm() as Float {
        var a = emOf(0);
        var b = emOf(1);
        return (a > b) ? a : b;
    }

    // Half the screen's chord at y px, the circle's edge from the middle
    function half(w as Number, y as Float) as Float {
        var r = w / 2.0;
        var d = y - r;
        return Math.sqrt(r * r - d * d).toFloat();
    }
}

// Every state of Ridge's on every look and every one of the twelve sets,
// twice: the bottom line as Ridge's label (the default), then as a reading.
// Drawn awake; nothing of the Pro's in standby.
(:test)
function testRidgeProDrawsReadingsInEveryState(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    var d = RidgeTest.DEC15;
    var j = RidgeTest.JUN21;
    var states = [
        [d + 38220, d, -18000, 39.1, -77.6, 1, 1],     // 10:37, the sample
        [d + 56400, d, -18000, 39.1, -77.6, 1, 1],     // 15:40, the Sun low
        [d + 61500, d, -18000, 39.1, -77.6, 1, 1],     // 17:05, the afterglow
        [d + 75900, d, -18000, 39.1, -77.6, 1, 1],     // 21:05, the Moon up
        [d + 10800, d, -18000, 39.1, -77.6, 1, 1],     // 03:00, the Moon down
        [d + 38220, d, -18000, 39.1, -77.6, 0, 1],     // no location
        [j + 83400, j, 3600, 69.6, 19.0, 1, 1],        // the midnight Sun: no label
        [d + 38220, d, -18000, 39.1, -77.6, 1, 0],     // standby by day
        [d + 75900, d, -18000, 39.1, -77.6, 1, 0]      // standby at night
    ] as Array<Array<Numeric> >;
    var looks = [[Lib.Look.BRIGHT, 0], [Lib.Look.BRIGHT_BLUE, 0], [Lib.Look.BRIGHT_GREEN, 0], [Lib.Look.LOW, 0], [Lib.Look.DAILY, 0]] as Array<Array<Number> >;
    for (var set = 0; set < 12; set++) {
        looks.add([Lib.Look.YOURS, set] as Array<Number>);
    }
    var w = dc.getWidth();
    for (var pass = 0; pass < 2; pass++) {
        var line = (pass == 0) ? RidgeProTest.SUN : RidgeProTest.STEPS;
        Lib.Readings.fix([15, 18, line] as Array<Number>, RidgeProTest.samples());
        for (var l = 0; l < looks.size(); l++) {
            view.setLook(looks[l][0], looks[l][1], l);
            for (var i = 0; i < states.size(); i++) {
                var s = states[i];
                var awake = s[6] == 1;
                view.setAwake(awake);
                view.setMoment(s[0] as Number, s[1] as Number, s[2] as Number, (s[3] as Float).toFloat(), (s[4] as Float).toFloat(), s[5] == 1, l % 2 == 0);
                RidgeTest.settle(view, dc);
                var where = "pass " + pass + " look " + l + " state " + i;
                for (var k = 0; k < 2; k++) {
                    if (awake) {
                        Test.assertMessage(RidgeProTest.whole(Lib.Readings.forms[k], w), where + ": reading " + k + " drawn whole");
                        Test.assertMessage(Lib.Readings.lefts[k] > 0 && Lib.Readings.rights[k] < w, where + ": reading " + k + " on the screen");
                    } else {
                        Test.assertMessage(Lib.Readings.forms[k] == Lib.Readings.NONE && Lib.Readings.lefts[k] == -1, where + ": no readings in standby");
                    }
                }
                var sun = view.sun;
                var label = sun != null && sun.next != null;   // Ridge has a label to show
                var bottom = Lib.Readings.forms[Lib.Readings.LINE];
                if (!awake) {
                    Test.assertMessage(bottom == Lib.Readings.NONE, where + ": no bottom line in standby");
                } else if (pass == 0) {
                    Test.assertMessage(bottom == (label ? Lib.Readings.OWN : Lib.Readings.NONE), where + ": the Sun's line is Ridge's own label");
                } else {
                    Test.assertMessage(RidgeProTest.whole(bottom, w) && Lib.Readings.lefts[Lib.Readings.LINE] > 0, where + ": the bottom line's reading drawn");
                }
            }
        }
    }
    view.release();
    Test.assertMessage(RidgeTest.near(Lib.Readings._rowNow, Lib.Readings.ROW_Y * w, 1), "a reading on the line: the row at its upper place");
    return true;
}

// The default bottom line is Ridge's label, drawn by Ridge's own code: the
// hook leaves it to Ridge for the Sun and for a hold's look name, and takes
// the line only for another reading or None
(:test)
function testRidgeProDefaultLineIsRidges(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    RidgeProTest.at(view, dc, true);
    Lib.Readings.fix([15, 18, RidgeProTest.SUN] as Array<Number>, RidgeProTest.samples());
    Test.assertMessage(!Extras.label(dc, view), "the Sun: Ridge draws its label");
    Lib.Readings.fix([15, 18, 14] as Array<Number>, RidgeProTest.samples());    // the sunset complication: the Sun too
    Test.assertMessage(!Extras.label(dc, view), "sunset is the Sun's line too");
    Lib.Readings.fix([15, 18, RidgeProTest.STEPS] as Array<Number>, RidgeProTest.samples());
    Test.assertMessage(Extras.label(dc, view), "another reading: the Pro draws the line");
    Lib.Readings.fix([15, 18, -1] as Array<Number>, RidgeProTest.samples());
    Test.assertMessage(Extras.label(dc, view) && Lib.Readings.forms[Lib.Readings.LINE] == Lib.Readings.NONE, "None: the line left empty");
    Test.assertMessage(ReadingChoices.DEFAULTS[2] == RidgeProTest.SUN, "the default is the sunrise and sunset");
    view.release();
    return true;
}

// The widest readings fit at this width: in their room, inside the round
// screen at their line, apart from each other, their words kept
(:test)
function testRidgeProWidestReadingsFit(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    var w = dc.getWidth();
    // [left, right, the bottom line]: types and readings
    var sets = [
        [15, 18, 2, RidgeProTest.three(RidgeProTest.reading("29032", "FT"), RidgeProTest.reading("148", ""), RidgeProTest.reading("11873", ""))],
        [2, 15, 15, RidgeProTest.three(RidgeProTest.reading("11873", ""), RidgeProTest.reading("8848", "M"), RidgeProTest.reading("29032", "FT"))],
        [16, 1, 12, RidgeProTest.three(RidgeProTest.reading("30.04", "INHG"), RidgeProTest.reading("100", "%"), RidgeProTest.reading("14:30", ""))],
        [13, 3, 16, RidgeProTest.three(["16:48", "", null, null, -1] as Lib.Slots.Reading, RidgeProTest.reading("3846", ""), RidgeProTest.reading("1013", "HPA"))],
        [23, 22, 4, RidgeProTest.three(RidgeProTest.reading("100", ""), RidgeProTest.reading("100", ""), RidgeProTest.reading("142", ""))]
    ] as Array<Array>;
    for (var p = 0; p < sets.size(); p++) {
        var t = sets[p];
        Lib.Readings.fix([t[0], t[1], t[2]] as Array<Number>, t[3] as Array<Lib.Slots.Reading>);
        view.invalidate();
        RidgeProTest.at(view, dc, true);
        // half the capitals' height at the size each line is set in (grown
        // on a smaller screen, or as it was before where it is too wide)
        var rowEdge = RidgeProTest.rowEm() * 0.73 / 2.0;
        var lineEdge = RidgeProTest.emOf(Lib.Readings.LINE) * 0.73 / 2.0;
        var reach = RidgeProTest.half(w, Lib.Readings._rowNow + rowEdge);
        var lineReach = RidgeProTest.half(w, (Lib.Readings.LINE_Y * w) + lineEdge);
        logger.debug(w + " px, set " + p + ": " + Lib.Readings.lefts[0] + ".." + Lib.Readings.rights[0] + " and " + Lib.Readings.lefts[1] + ".." + Lib.Readings.rights[1]
                     + " in " + (w / 2 - reach).toNumber() + ".." + (w / 2 + reach).toNumber() + "; line " + Lib.Readings.lefts[2] + ".." + Lib.Readings.rights[2]
                     + " in " + (w / 2 - lineReach).toNumber() + ".." + (w / 2 + lineReach).toNumber()
                     + " (forms " + Lib.Readings.forms[0] + ", " + Lib.Readings.forms[1] + ", " + Lib.Readings.forms[2] + ")");
        for (var k = 0; k < 3; k++) {
            Test.assertMessage(RidgeProTest.kept(Lib.Readings.forms[k], w), "set " + p + ": reading " + k + " keeps its word");
        }
        for (var k = 0; k < 2; k++) {
            Test.assertMessage(Lib.Readings.rights[k] - Lib.Readings.lefts[k] <= Lib.Readings.ROOM * w + 1, "set " + p + ": reading " + k + " in its room");
        }
        // The row's ends inside the bezel at the capitals' foot. As laid out
        // for the fēnix 8 nothing holds the pair but each reading's own room
        // (two that filled theirs would be wider than the screen there), and
        // these sets stand a hundredth of the width inside it, as they always
        // have. Grown, the pair is held to the round screen at its foot
        // (across): Lib.Size.chord there less LINE_MARGIN a side, in whole
        // pixels as chord takes them, the foot and the margin each rounded
        // down (248 px on 390, where the figures unrounded come to 245),
        // and its left end is set on a whole pixel. So a grown pair is
        // within a pixel of that room about the middle, and a pixel or more
        // inside the bezel itself, but a hundredth of the width is no rule
        // of its fit: on 390 px "100 BODY" and "100 STRESS", 247 px in that
        // 248, stand 3 and 4 px inside the bezel, where a hundredth is 3.9.
        var across = Lib.Readings.across(Lib.Readings._rowNow, RidgeProTest.rowEm());
        var held = across < 2.0 * w;
        var inside = held ? 1.0 : 0.01 * w;
        Test.assertMessage(Lib.Readings.lefts[0] >= w / 2 - reach + inside, "set " + p + ": the left one inside the bezel");
        Test.assertMessage(Lib.Readings.rights[1] <= w / 2 + reach - inside, "set " + p + ": the right one inside the bezel");
        if (held) {
            Test.assertMessage(Lib.Readings.lefts[0] >= w / 2.0 - across / 2.0 - 1 && Lib.Readings.rights[1] <= w / 2.0 + across / 2.0 + 1,
                               "set " + p + ": the pair in the round screen's room at its foot, about the middle");
        }
        Test.assertMessage(Lib.Readings.lefts[1] - Lib.Readings.rights[0] >= 0.03 * w, "set " + p + ": apart");
        Test.assertMessage(Lib.Readings.lefts[2] >= w / 2 - lineReach + 0.01 * w && Lib.Readings.rights[2] <= w / 2 + lineReach - 0.01 * w,
                           "set " + p + ": the bottom line inside the bezel");
    }
    // the brief's widest set at the readings' own sizes
    Lib.Readings.fix([15, 18, 2] as Array<Number>, RidgeProTest.three(RidgeProTest.reading("29032", "FT"), RidgeProTest.reading("148", ""), RidgeProTest.reading("11873", "")));
    view.invalidate();
    RidgeProTest.at(view, dc, true);
    Test.assertMessage(RidgeProTest.whole(Lib.Readings.forms[0], w) && RidgeProTest.whole(Lib.Readings.forms[1], w) && RidgeProTest.whole(Lib.Readings.forms[2], w),
                       "29,032 FT and 148 BPM, and 11,873 STEPS on the bottom line, whole");
    Test.assertMessage((Lib.Readings.words(Lib.Slots.ALTITUDE, RidgeProTest.reading("29032", "FT"))[0] as String).equals("29,032"), "thousands marked");
    Test.assertMessage((Lib.Readings.words(Lib.Slots.HEART, RidgeProTest.reading("148", ""))[1] as String).equals("BPM"), "a heart rate's word");
    Test.assertMessage((Lib.Readings.words(Lib.Slots.SUN, ["16:48", "", null, null, -1] as Lib.Slots.Reading)[0] as String).equals(""), "the Sun: no word, its icon");
    Test.assertMessage((Lib.Readings.words(Lib.Slots.CALENDAR, RidgeProTest.reading("14:30", ""))[0] as String).equals("NEXT"), "the calendar's word first");
    Test.assertMessage(Lib.Readings.group("30.04").equals("30.04") && Lib.Readings.group("999").equals("999") && Lib.Readings.group("--").equals("--"), "only whole thousands grouped");
    view.release();
    return true;
}

// Grown on a smaller screen, the row's two are fitted to the round screen at
// the foot of the larger a step smaller at a time, the larger first, down to
// the sizes they had before words were sized for the wrist, where nothing but
// each one's room held them, so a word is dropped only where it was then:
// where it was too wide for its room at EM_SMALL of the screen. The Sun's
// icon is counted in its room; and with a reading on the line, the row's
// commas (0.18 em under its baseline, which is 0.3555 em under its digits'
// middle) clear the line's capitals (0.3555 em over its middle)
(:test)
function testRidgeProPairKeepsWords(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    var w = dc.getWidth();
    var clear = (Lib.Readings.LINE_Y - Lib.Readings.ROW_Y) * w - 0.5355 * Lib.Readings._tightEm - 0.3555 * view.labelEm;
    Test.assertMessage(clear >= 2.0, "the row's commas clear the line under it: " + clear + " px");
    // [left, right]: types and readings, the steps on the bottom line
    var pairs = [
        [18, 2, RidgeProTest.reading("148", ""), RidgeProTest.reading("8412", "")],
        [15, 18, RidgeProTest.reading("29032", "FT"), RidgeProTest.reading("72", "")],
        [23, 22, RidgeProTest.reading("100", ""), RidgeProTest.reading("28", "")],
        [13, 3, ["16:48", "", null, null, -1] as Lib.Slots.Reading, RidgeProTest.reading("3846", "")]
    ] as Array<Array>;
    for (var p = 0; p < pairs.size(); p++) {
        var t = pairs[p];
        Lib.Readings.fix([t[0], t[1], RidgeProTest.STEPS] as Array<Number>,
                         RidgeProTest.three(t[2] as Lib.Slots.Reading, t[3] as Lib.Slots.Reading, RidgeProTest.reading("11873", "")));
        view.invalidate();
        RidgeProTest.at(view, dc, true);
        var y = Lib.Readings._rowNow;
        var across = Lib.Readings.across(y, RidgeProTest.rowEm());
        var room = Lib.Readings.ROOM * w;
        var before = [false, false] as Array<Boolean>;   // each kept its word before: at EM_SMALL of the screen, in its room
        for (var k = 0; k < 2; k++) {
            before[k] = (Lib.Readings.place(dc, k, 0.5, y, room, room, Lib.Readings.sized(4, false), Lib.Readings.size(4, false))[1] as Number) != Lib.Readings.BARE;
        }
        logger.debug(w + " px, pair " + p + ": forms " + Lib.Readings.forms[0] + ", " + Lib.Readings.forms[1] + " at " + RidgeProTest.emOf(0) + " and "
                     + RidgeProTest.emOf(1) + " px; " + Lib.Readings.lefts[0] + ".." + Lib.Readings.rights[1] + " in " + across.toNumber()
                     + "; their words kept before: " + before[0] + " and " + before[1]);
        for (var k = 0; k < 2; k++) {
            Test.assertMessage(!before[k] || Lib.Readings.forms[k] != Lib.Readings.BARE, "pair " + p + ": reading " + k + " keeps its word, as it did");
        }
        Test.assertMessage(Lib.Readings.rights[1] - Lib.Readings.lefts[0] <= across + 1, "pair " + p + ": inside the round screen at its foot, grown");
    }
    view.release();
    return true;
}

// Each reading too wide for its room even at the fēnix 8's pixels keeps its
// word at the sizes it had before words were sized for the wrist, and is bare
// only where it was then: in less room than its word took at EM_SMALL of the
// screen. In the row and on the bottom line; on the fēnix 8 at the default
// text size those sizes are its own, so nothing there changes
(:test)
function testRidgeProWordKeptAtItsSizeBefore(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    var w = dc.getWidth();
    Lib.Readings.fix([15, 18, RidgeProTest.STEPS] as Array<Number>,
                     RidgeProTest.three(RidgeProTest.reading("29032", "FT"), RidgeProTest.reading("148", ""), RidgeProTest.reading("11873", "")));
    view.invalidate();
    RidgeProTest.at(view, dc, true);
    for (var i = 0; i < 3; i++) {
        var line = i == Lib.Readings.LINE;
        var y = line ? Lib.Readings.LINE_Y * w : Lib.Readings._rowNow;
        var font = line ? Lib.Readings._lineFont : Lib.Readings._tight;
        var em = line ? Lib.Readings._lineEm : Lib.Readings._tightEm;
        // its width with its word at EM_SMALL of the screen, as it was set then
        var then = Lib.Readings.place(dc, i, 0.5, y, 10000.0, 10000.0, Lib.Readings.sized(4, line), Lib.Readings.size(4, line))[7] as Number;
        var p = Lib.Readings.place(dc, i, 0.5, y, then.toFloat(), then.toFloat(), font, em);
        var form = p[1] as Number;
        logger.debug(w + " px, reading " + i + ": " + then + " px at EM_SMALL; in that room form " + form + " at " + (p[13] as Float) + " px");
        Test.assertMessage(form != Lib.Readings.BARE && (p[7] as Number) <= then, "reading " + i + ": its word kept in the room it took then");
        // with less room now than then (a reading held to the round screen
        // at its grown foot), its word still kept at a size it had then
        p = Lib.Readings.place(dc, i, 0.5, y, (then - 1).toFloat(), then.toFloat(), font, em);
        Test.assertMessage((p[1] as Number) != Lib.Readings.BARE && (p[7] as Number) <= then, "reading " + i + ": its word kept in the room it had then, with less now");
        if (Lib.Readings._smallEm >= Lib.Readings.size(4, line)) {   // grown, or as it was (a smaller text size makes all of them less)
            p = Lib.Readings.place(dc, i, 0.5, y, (then - 1).toFloat(), (then - 1).toFloat(), font, em);
            Test.assertMessage((p[1] as Number) == Lib.Readings.BARE, "reading " + i + ": bare in less, as then");
        }
    }
    view.release();
    return true;
}

// A None slot draws nothing, one reading alone stands in the middle, and
// Nones everywhere leave Ridge's empty row and no bottom line
(:test)
function testRidgeProNoneDrawsNothing(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    var w = dc.getWidth();
    Lib.Readings.fix([15, -1, -1] as Array<Number>, RidgeProTest.samples());
    RidgeProTest.at(view, dc, true);
    Test.assertMessage(Lib.Readings.forms[1] == Lib.Readings.NONE && Lib.Readings.lefts[1] == -1 && Lib.Readings.rights[1] == -1, "the None slot draws nothing");
    Test.assertMessage(Lib.Readings.forms[2] == Lib.Readings.NONE && Lib.Readings.lefts[2] == -1, "the bottom line None draws nothing");
    Test.assertMessage(Lib.Readings.forms[0] == Lib.Readings.FULL && RidgeTest.near((Lib.Readings.lefts[0] + Lib.Readings.rights[0]) / 2, w / 2, 2), "the other alone, in the middle");
    Test.assertMessage(!Extras.onHold(w * 3 / 4, Lib.Readings._rowNow.toNumber()), "a hold where the None slot would be steps the look");
    Test.assertMessage(!Extras.onHold(w / 2, (Lib.Readings.LINE_Y * w).toNumber()), "a hold on the empty bottom line steps the look");
    Lib.Readings.fix([-1, -1, -1] as Array<Number>, RidgeProTest.samples());
    RidgeProTest.at(view, dc, true);
    Test.assertMessage(Lib.Readings.forms[0] == Lib.Readings.NONE && Lib.Readings.forms[1] == Lib.Readings.NONE && Lib.Readings.forms[2] == Lib.Readings.NONE, "three Nones: nothing of the Pro's");
    Lib.Readings.fix([-1, -1, RidgeProTest.STEPS] as Array<Number>, RidgeProTest.samples());
    RidgeProTest.at(view, dc, true);
    Test.assertMessage(Lib.Readings.forms[0] == Lib.Readings.NONE && Lib.Readings.forms[2] == Lib.Readings.FULL, "the bottom line alone");
    view.release();
    return true;
}

// The readings as chosen: the phone's Reading1 to Reading3 (-1 None), the
// defaults where they are unset, and the editor's slots only where it
// changed them (Picks; until it is used it reports no complication for
// every slot, which is not three Nones)
(:test)
function testRidgeProChosenReadings(logger as Logger) as Boolean {
    var before = [Application.Properties.getValue("Reading1"), Application.Properties.getValue("Reading2"),
                  Application.Properties.getValue("Reading3")] as Array;
    Application.Storage.deleteValue(Lib.Picks.ED_SEEN);
    Application.Storage.deleteValue(Lib.Picks.PH_SEEN);
    Application.Storage.deleteValue(Lib.Picks.TAKE);
    Application.Properties.setValue("Reading1", 2);
    Application.Properties.setValue("Reading2", -1);
    Application.Properties.setValue("Reading3", 23);
    var ids = Lib.Picks.chosen(ReadingChoices.DEFAULTS);
    Test.assertMessage(ids[0] != null && (ids[0] as Complications.Id).getType() == 2 && ids[1] == null
                       && ids[2] != null && (ids[2] as Complications.Id).getType() == 23, "steps, None, Body Battery");
    Application.Properties.setValue("Reading3", -1);
    Test.assertMessage(Lib.Picks.chosen(ReadingChoices.DEFAULTS)[2] == null, "the bottom line None");
    Application.Properties.setValue("Reading1", 0);
    Application.Properties.setValue("Reading2", 0);
    Application.Properties.setValue("Reading3", 0);
    ids = Lib.Picks.chosen(ReadingChoices.DEFAULTS);
    Test.assertMessage(ids[0] != null && (ids[0] as Complications.Id).getType() == 18
                       && ids[1] != null && (ids[1] as Complications.Id).getType() == 8
                       && ids[2] != null && (ids[2] as Complications.Id).getType() == RidgeProTest.SUN, "unset: the heart rate, the weather, the Sun");
    Sets.changedInEditor();
    Lib.Picks.editorEdited();
    ids = Lib.Picks.chosen(ReadingChoices.DEFAULTS);
    Test.assertMessage(ids[0] != null && ids[1] != null && ids[2] != null, "an editor never used is not three Nones");
    var menu = ReadingChoices.entries();
    Test.assertMessage(menu.size() == 4 && "Reading3".equals(menu[2][1]) && "StepsAs".equals(menu[3][1]) && (menu[0][3][0] as Number) == -1 && menu[0][2].size() == menu[0][3].size(),
                       "the menu offers the three, None first, then steps or distance");
    Application.Storage.deleteValue(Sets.SOURCE);
    Application.Storage.deleteValue(Lib.Picks.ED_SEEN);
    Application.Storage.deleteValue(Lib.Picks.PH_SEEN);
    Application.Storage.deleteValue(Lib.Picks.TAKE);
    var defaults = ReadingChoices.DEFAULTS;
    for (var i = 0; i < 3; i++) {
        Application.Properties.setValue("Reading" + (i + 1), (before[i] != null) ? before[i] as Number : defaults[i]);
    }
    return true;
}

// The twelve sets: Ridge's four, then the Pro's eight, each the land and
// the time, none the same as another
(:test)
function testRidgeProSets(logger as Logger) as Boolean {
    var sets = Sets.all();
    var names = Sets.names();
    Test.assertMessage(sets.size() == 12 && names.size() == 12 && names[4].equals("SANDSTONE") && names[11].equals("ALPENGLOW"), "twelve sets");
    for (var i = 0; i < sets.size(); i++) {
        Test.assertMessage(sets[i].size() == 4, "the ridges from far to near, and the time");
        for (var j = 0; j < i; j++) {
            Test.assertMessage(!names[i].equals(names[j]) && (sets[i][0] != sets[j][0] || sets[i][2] != sets[j][2]), "set " + i + " differs from set " + j);
        }
    }
    Test.assertMessage(Sets.colours(Lib.Look.DAILY, 0, 11, sets)[Sets.CREST] == sets[11][2], "the daily set reaches the Pro's");
    Test.assertMessage(Choices.entries()[1][2].size() == 12, "the watch's menu lists all twelve");
    return true;
}

// The editor's slot under a tap, and a hold off the readings left to Ridge
(:test)
function testRidgeProSlotsAndHold(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    var w = dc.getWidth();
    var row = Lib.Readings._rowNow.toNumber();
    var line = (Lib.Readings.LINE_Y * w).toNumber();
    Test.assertMessage(Extras.slotAt(w / 4, row) == 1 && Extras.slotAt(w * 3 / 4, row) == 2, "left is the first, right the second");
    Test.assertMessage(Extras.slotAt(w / 2, line) == 3 && Extras.slotAt(w / 3, line + 2) == 3, "the bottom line is the third");
    Test.assertMessage(Extras.slotAt(w / 2, w / 3) == null, "a tap on the time is no slot");
    Test.assertMessage(!Extras.onHold(w / 2, w / 3), "a hold on the time steps the look");
    view.release();
    return true;
}
