import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// The settings, as they behave (review 1's settings QA of the Neon Pro
// faces, designs/pro/review1/*-SettingsQaTests.mc, for Ridge Pro's three
// readings): each colour set, each look, each reading and None set as the
// phone app (Application.Properties) or the watch's menu (Lib.WatchMenu)
// sets them, the editor's choices slot by slot (Picks), then the view
// reloads and draws.
(:test)
module SettingsQa {
    const TYPES = [-1, 18, 2, 1, 23, 22, 38, 8, 3, 4, 5, 15, 35, 36, 13, 17, 21, 24, 25, 42, 16, 12] as Array<Number>;
    const DEFAULTS = [15, 18, 13] as Array<Number>;

    // As the phone app does: write the property, then onSettingsChanged
    // (RidgeProApp's: Ridge's look and colours, then the readings slot by slot)
    function phone(key as String, value as Number) as Void {
        Application.Properties.setValue(key, value);
        Sets.changedOnPhone();
        Extras.phoneChanged();
    }

    // As the editor does when left: a slot's complication types now (-1
    // empty), then onWatchFaceConfigEdited (RidgeProDelegate's)
    function editor(now as Array<Number>) as Void {
        Sets.changedInEditor();
        Lib.Picks.edited(now);
        Extras.reload();
    }

    function clean() as Void {
        Application.Storage.deleteValue(Lib.Look.KEY);
        Application.Storage.deleteValue(Lib.Look.SEEN);
        Application.Storage.deleteValue(Sets.SOURCE);
        Application.Storage.deleteValue(Lib.Picks.ED_SEEN);
        Application.Storage.deleteValue(Lib.Picks.PH_SEEN);
        Application.Storage.deleteValue(Lib.Picks.TAKE);
        Application.Properties.setValue("Look", 0);
        Application.Properties.setValue("Colours", 0);
        Application.Properties.setValue("TimeColour", 0);
        for (var n = 0; n < 3; n++) {
            Application.Properties.setValue("Reading" + (n + 1), DEFAULTS[n]);
        }
    }

    function type(id as Complications.Id?) as Number {
        return (id != null) ? id.getType() as Number : -1;
    }

    // The face at 10:37 on the sample day, awake, settled
    function view(dc as Dc) as RidgeView {
        Extras.reload();                               // the readings as chosen, not an earlier test's fixed ones
        var v = RidgeProTest.view(dc);
        RidgeProTest.at(v, dc, true);
        return v;
    }
}

// Every colour set from the phone: the property is what is drawn
(:test)
function testQaColours(logger as Logger) as Boolean {
    SettingsQa.clean();
    var dc = RidgeTest.screen();
    var view = SettingsQa.view(dc);
    var sets = Sets.all();
    for (var s = 0; s < sets.size(); s++) {
        SettingsQa.phone("Colours", s);
        Test.assertEqualMessage(Sets.chosen(sets.size()), s, "set " + s);
        view.reloadSettings();
        RidgeTest.settle(view, dc);
        Test.assertEqualMessage(view.colours[Sets.TIME], sets[s][Sets.TIME], "set " + s + " drawn");
    }
    SettingsQa.phone("Colours", sets.size());
    Test.assertEqualMessage(Sets.chosen(sets.size()), 0, "out of range is the first set");
    view.release();
    SettingsQa.clean();
    return true;
}

// Every look from the phone, then a hold, then the phone again
(:test)
function testQaLooks(logger as Logger) as Boolean {
    SettingsQa.clean();
    var dc = RidgeTest.screen();
    var view = SettingsQa.view(dc);
    // Every check is read before the look is put back to your set (clean),
    // and asserted after: the simulator keeps the Look between runs, so a
    // failure here must not leave the next run, or the next capture, in
    // another look
    var bad = [] as Array<String>;
    for (var i = 0; i < Lib.Look.ORDER.size(); i++) {
        var m = Lib.Look.ORDER[i];
        SettingsQa.phone("Look", m);
        if (Lib.Look.mode() != m) {
            bad.add("the phone's look " + m);
        }
        view.reloadSettings();
        RidgeTest.settle(view, dc);
    }
    // a hold steps on; another phone setting leaves the held look be
    SettingsQa.phone("Look", Lib.Look.DAILY);
    var held = Lib.Look.next();
    if (held != Lib.Look.YOURS) {
        bad.add("after daily comes yours");
    }
    SettingsQa.phone("Colours", 7);
    if (Lib.Look.mode() != held) {
        bad.add("a colour change keeps the held look");
    }
    SettingsQa.phone("Reading1", 2);
    if (Lib.Look.mode() != held) {
        bad.add("and a reading change");
    }
    view.release();
    SettingsQa.clean();
    Test.assertMessage(Lib.Look.mode() == Lib.Look.YOURS, "the look put back to your set");
    Test.assertMessage(bad.size() == 0, "failed: " + bad.toString());
    return true;
}

// The phone's Look picked again after a hold: what the phone shows is what
// the face becomes (Lib.Look's fix, review 1, 2026-11-27)
(:test)
function testQaLookRepick(logger as Logger) as Boolean {
    SettingsQa.clean();
    SettingsQa.phone("Look", Lib.Look.DAILY);
    Lib.Look.next();                                   // held to YOURS
    SettingsQa.phone("Look", Lib.Look.DAILY);          // the owner saves Daily again
    logger.debug("look after re-picking Daily on the phone: " + Lib.Look.mode());
    var ok = Lib.Look.mode() == Lib.Look.DAILY;
    SettingsQa.clean();
    Test.assertMessage(ok, "re-picking a look on the phone after a hold takes");
    return true;
}

// Every reading in every slot, and None, from the phone; drawn
(:test)
function testQaReadings(logger as Logger) as Boolean {
    SettingsQa.clean();
    var dc = RidgeTest.screen();
    var view = SettingsQa.view(dc);
    var types = SettingsQa.TYPES;
    for (var k = 0; k < types.size(); k++) {
        for (var n = 0; n < 3; n++) {
            SettingsQa.phone("Reading" + (n + 1), types[(k + n) % types.size()]);
        }
        var ids = Lib.Picks.chosen(ReadingChoices.DEFAULTS);
        for (var n = 0; n < 3; n++) {
            var t = types[(k + n) % types.size()];
            Test.assertEqualMessage(SettingsQa.type(ids[n]), t, "type " + t + " slot " + n);
            Test.assertEqualMessage(SettingsQa.type(Lib.Readings.ids[n]), t, "the face's slot " + n);
        }
        view.invalidate();
        RidgeTest.settle(view, dc);
        for (var n = 0; n < 2; n++) {
            var t = types[(k + n) % types.size()];
            Test.assertMessage((t < 0) == (Lib.Readings.forms[n] == Lib.Readings.NONE), "slot " + n + " drawn when chosen, type " + t);
        }
    }
    // all three None: nothing of the Pro's, and the face still draws
    for (var n = 0; n < 3; n++) {
        SettingsQa.phone("Reading" + (n + 1), -1);
    }
    RidgeTest.settle(view, dc);
    for (var n = 0; n < 3; n++) {
        Test.assertMessage(Lib.Readings.ids[n] == null && Lib.Readings.forms[n] == Lib.Readings.NONE, "all None, slot " + n);
    }
    // unset (0) is the slot's default
    SettingsQa.phone("Reading1", 0);
    Test.assertEqualMessage(SettingsQa.type(Lib.Picks.chosen(ReadingChoices.DEFAULTS)[0]), ReadingChoices.DEFAULTS[0], "0 is the default");
    view.release();
    SettingsQa.clean();
    return true;
}

// The watch's own menu: its lists match the phone's and a choice writes the property
(:test)
function testQaMenu(logger as Logger) as Boolean {
    SettingsQa.clean();
    var entries = Choices.entries();
    entries.addAll(ReadingChoices.entries());             // as RidgeProApp.getSettingsView
    Test.assertEqualMessage(entries.size(), 8, "look, colours, the Sun's label, the time's colour, three readings, steps or distance");
    Test.assertEqualMessage(entries[0][3].size(), Lib.Look.MODES, "every look");
    Test.assertEqualMessage(entries[1][3].size(), 12, "every set");
    for (var i = 0; i < entries.size(); i++) {
        Test.assertEqualMessage(entries[i][2].size(), entries[i][3].size(), "labels and values " + i);
    }
    for (var n = 4; n < 7; n++) {
        Test.assertEqualMessage(entries[n][3][0], -1, "None first");
        Test.assertEqualMessage(Lib.WatchMenu.label(entries[n]), entries[n][2][entries[n][3].indexOf(Application.Properties.getValue(entries[n][1] as String))], "the default shown");
    }
    Lib.WatchMenu.choose(entries[5], 0);              // Reading2: None
    Test.assertEqualMessage(Application.Properties.getValue("Reading2"), -1, "the menu writes None");
    Test.assertMessage(Lib.Picks.chosen(ReadingChoices.DEFAULTS)[1] == null, "and the slot is empty");
    Lib.WatchMenu.choose(entries[0], 4);              // the fifth look in the list
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.ORDER[4], "the menu's look is on");
    SettingsQa.clean();
    return true;
}

// The editor used for a colour (or left with a cancel) as the simulator's
// editor gives it: no reading emptied (review 1, bug 1)
(:test)
function testQaEditorSource(logger as Logger) as Boolean {
    SettingsQa.clean();
    if (!(Application has :WatchFaceConfig)) {
        logger.debug("no watch face editor here");
        return true;
    }
    Lib.Picks.start();                    // the face has run once
    Sets.changedInEditor();           // and the editor is used, as onWatchFaceConfigEdited does
    Extras.editorEdited();
    var ids = Lib.Picks.chosen(ReadingChoices.DEFAULTS);
    var empty = 0;
    for (var n = 0; n < ids.size(); n++) {
        if (ids[n] == null || Lib.Readings.ids[n] == null) {
            empty++;
        }
    }
    var cfg = Application.WatchFaceConfig.getSettings(null);
    var refs = (cfg != null) ? cfg.complicationSettings : null;
    logger.debug("editor refs: " + ((refs != null) ? refs.size() : -1) + ", empty slots with the editor last: " + empty);
    SettingsQa.clean();
    Test.assertEqualMessage(empty, 0, "an editor used only for a colour must not empty the readings");
    return true;
}

// The source slot by slot: an editor edit takes only the slots it changed,
// a colour or a cancel none; a phone change gives back only its own
(:test)
function testQaSourceBySlot(logger as Logger) as Boolean {
    SettingsQa.clean();
    var d = SettingsQa.DEFAULTS;
    var ids = Lib.Picks.chosen(ReadingChoices.DEFAULTS);       // the first time: both recorded, nothing taken
    for (var n = 0; n < 3; n++) {
        Test.assertEqualMessage(SettingsQa.type(ids[n]), d[n], "the phone's, slot " + n);
    }
    var seen = Application.Storage.getValue(Lib.Picks.ED_SEEN) as Array<Number>;
    // the editor used for a colour: its slots as they were
    SettingsQa.editor(seen);
    for (var n = 0; n < 3; n++) {
        Test.assertEqualMessage(SettingsQa.type(Lib.Readings.ids[n]), d[n], "a colour leaves slot " + n);
    }
    // the editor puts the heart rate on the bottom line and empties the right reading
    var now = [seen[0], -1, 18] as Array<Number>;
    if (seen[1] == -1) {
        now[1] = 2;                                    // (an editor that reports every slot empty: steps there)
    }
    SettingsQa.editor(now);
    Test.assertEqualMessage(SettingsQa.type(Lib.Readings.ids[2]), 18, "the editor's heart rate on the bottom line");
    Test.assertEqualMessage(SettingsQa.type(Lib.Readings.ids[1]), now[1], "the editor's choice on the right");
    Test.assertEqualMessage(SettingsQa.type(Lib.Readings.ids[0]), d[0], "the left still the phone's");
    var dc = RidgeTest.screen();
    var view = SettingsQa.view(dc);
    Test.assertEqualMessage(Lib.Readings.forms[Lib.Readings.LINE], Lib.Readings.FULL, "the bottom line drawn as the editor's reading");
    // a cancel: nothing more taken, nothing given back
    SettingsQa.editor(now);
    Test.assertEqualMessage(SettingsQa.type(Lib.Readings.ids[2]), 18, "still the editor's");
    // the phone changes another slot: the editor's two stay
    SettingsQa.phone("Reading1", 5);
    Test.assertEqualMessage(SettingsQa.type(Lib.Readings.ids[0]), 5, "the phone's new left reading");
    Test.assertEqualMessage(SettingsQa.type(Lib.Readings.ids[2]), 18, "the bottom line still the editor's");
    Test.assertEqualMessage(SettingsQa.type(Lib.Readings.ids[1]), now[1], "the right still the editor's");
    // the phone changes the bottom line: the phone's again, the right still the editor's
    SettingsQa.phone("Reading3", -1);
    Test.assertMessage(Lib.Readings.ids[2] == null, "the bottom line the phone's None");
    Test.assertEqualMessage(SettingsQa.type(Lib.Readings.ids[1]), now[1], "the right still the editor's");
    Test.assertMessage(Lib.Picks.takes()[2] == null && Lib.Picks.takes()[1] != null, "the bottom line given back, the right kept");
    // the editor's None in a slot: empty, and drawn as nothing
    SettingsQa.editor([seen[0], -1, -1] as Array<Number>);
    if (now[1] != -1) {
        Test.assertMessage(Lib.Readings.ids[1] == null, "the editor's None on the right");
    }
    RidgeTest.settle(view, dc);
    Test.assertEqualMessage(Lib.Readings.forms[1], Lib.Readings.NONE, "nothing drawn there");
    view.release();
    SettingsQa.clean();
    return true;
}

// The first time, with no record: both sides recorded as they stand,
// nothing taken, the phone's choices (a None among them) shown
(:test)
function testQaFirstTime(logger as Logger) as Boolean {
    SettingsQa.clean();
    Application.Properties.setValue("Reading2", -1);
    Test.assertMessage(Application.Storage.getValue(Lib.Picks.ED_SEEN) == null, "no record");
    var dc = RidgeTest.screen();
    var view = SettingsQa.view(dc);                    // the layout reloads the readings
    Test.assertMessage(Application.Storage.getValue(Lib.Picks.ED_SEEN) != null && Application.Storage.getValue(Lib.Picks.PH_SEEN) != null, "both recorded");
    var take = Application.Storage.getValue(Lib.Picks.TAKE);
    Test.assertMessage(take instanceof Array && take.size() == 3 && take[0] == null && take[1] == null && take[2] == null,
                       "nothing taken, and written so (a start then reads it alone)");
    Test.assertMessage(SettingsQa.type(Lib.Readings.ids[0]) == 15 && Lib.Readings.ids[1] == null && SettingsQa.type(Lib.Readings.ids[2]) == 13,
                       "the phone's: the elevation, None, the Sun");
    Test.assertMessage(Lib.Readings.forms[0] == Lib.Readings.FULL && Lib.Readings.forms[1] == Lib.Readings.NONE, "drawn as chosen");
    view.release();
    SettingsQa.clean();
    return true;
}
