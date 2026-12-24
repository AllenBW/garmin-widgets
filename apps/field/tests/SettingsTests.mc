import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// The settings on the watch and the phone (Choices, generated with the
// phone list): every look in every accent draws, awake and always-on; the
// watch's menu (Lib.WatchMenu) is the phone's list and writes its
// properties, a switch included; the phone and the watch face editor each
// take, whichever was changed last winning.

function fieldClean() as Void {
    Application.Properties.setValue("AccentColor", 0xFFB020);
    Application.Properties.setValue("Ring", 3);
    Application.Properties.setValue("Signals", true);
    Application.Properties.setValue("Look", Lib.Look.YOURS);
    Application.Storage.deleteValue(Lib.Look.KEY);
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Storage.deleteValue(Lib.Whose.SOURCE);
}

(:test)
function testFieldEveryLookAndAccent(logger as Logger) as Boolean {
    fieldClean();
    var w = System.getDeviceSettings().screenWidth;
    var h = System.getDeviceSettings().screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    var view = new FieldView();
    view.onLayout(dc);
    view.onUpdate(dc);
    Test.assertMessage(view.chosen()[0] == 0xFFB020 && view.chosen()[1] == 3, "the defaults: amber, the daylight ring");
    var entries = Choices.entries();
    var accents = entries[1][3] as Array<Number>;
    Lib.Config.changedOnPhone();
    for (var c = 0; c < accents.size(); c++) {
        Application.Properties.setValue("AccentColor", accents[c]);
        for (var m = 0; m < Lib.Look.MODES; m++) {
            Application.Storage.setValue(Lib.Look.KEY, Lib.Look.ORDER[m]);
            view.reloadSettings();
            view.onUpdate(dc);
            view.onEnterSleep();
            view.onUpdate(dc);
            view.onExitSleep();
        }
        Lib.Look.take(Lib.Look.YOURS);
        view.reloadSettings();
        Test.assertEqualMessage(view.chosen()[0], accents[c], "accent " + c);
    }
    fieldClean();
    return true;
}

(:test)
function testFieldMenuAndEditor(logger as Logger) as Boolean {
    fieldClean();
    var entries = Choices.entries();
    Test.assertEqualMessage(entries.size(), 8, "look, accent, ring, three slots, alerts, footer");
    for (var i = 0; i < Lib.Look.MODES; i++) {
        Test.assertEqualMessage(entries[0][3][i], Lib.Look.ORDER[i], "the menu's looks in the hold's order");
    }
    for (var n = 0; n < entries.size(); n++) {
        Test.assertEqualMessage(entries[n][2].size(), entries[n][3].size(), "labels and values " + n);
    }
    Test.assertEqualMessage(Lib.WatchMenu.current(entries[1]), 0, "amber shown");
    Test.assertEqualMessage(Lib.WatchMenu.current(entries[2]), 0, "the daylight ring shown first");
    Test.assertEqualMessage(Lib.WatchMenu.current(entries[4]), 1, "the middle slot: steps");
    Test.assertEqualMessage(Lib.WatchMenu.current(entries[6]), 0, "the alerts on");
    Lib.WatchMenu.choose(entries[6], 1);            // a switch: the alerts off
    Test.assertEqualMessage(Application.Properties.getValue("Signals"), false, "the menu writes a switch");
    Test.assertEqualMessage(Lib.WatchMenu.current(entries[6]), 1, "and shows it off");
    Application.Properties.setValue("Signals", true);

    var editor = (Application has :WatchFaceConfig) && WatchFaceConfig.getSettings(null) != null;
    var view = new FieldView();
    Lib.WatchMenu.choose(entries[2], 2);            // the menu: the battery ring, as the phone would
    Test.assertEqualMessage(Application.Properties.getValue("Ring"), 1, "the menu writes the phone's property");
    Lib.WatchMenu.choose(entries[1], 1);            // and cyan
    view.reloadSettings();
    Test.assertMessage(view.chosen()[0] == 0x3EC6E0 && view.chosen()[1] == 1, "the phone's, changed last");
    Lib.Whose.handOver();                  // as the delegate's onWatchFaceConfigEdited
    view.reloadSettings();
    if (editor) {
        Test.assertMessage(view.chosen()[0] == 0xFFB020 && view.chosen()[1] == 3, "the editor's (its defaults in the simulator), changed since");
    } else {
        Test.assertMessage(view.chosen()[0] == 0x3EC6E0 && view.chosen()[1] == 1, "no editor: the phone's");
    }
    Lib.WatchMenu.choose(entries[2], 2);            // picked where the list stood all along: the phone's all the same
    Lib.WatchMenu.choose(entries[1], 1);
    view.reloadSettings();
    Test.assertMessage(view.chosen()[0] == 0x3EC6E0 && view.chosen()[1] == 1, "the phone's again");
    logger.debug(editor ? "the editor's defaults read" : "no watch face editor on this watch");
    fieldClean();
    return true;
}

// A start after the phone app changed something while the face was not
// running (Connect IQ calls onSettingsChanged only while it runs): the look
// chosen there is on, though a hold had chosen another
(:test)
function testLookChosenOnThePhoneWhileAway(logger as Logger) as Boolean {
    fieldClean();
    Lib.Look.take(Lib.Look.LOW);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "the hold's look");
    Application.Properties.setValue("Look", Lib.Look.BRIGHT);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "the phone's, chosen since");
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "and it stays");
    var next = Lib.Look.next();
    Test.assertEqualMessage(Lib.Look.mode(), next, "a hold after it wins again");
    // a hold kept by a version that did not write the phone's setting (before 2026-11-27) is no change there
    fieldClean();
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.LOW);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "an old hold stands");
    Application.Properties.setValue("Look", Lib.Look.BRIGHT_BLUE);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT_BLUE, "until the phone changes it");
    fieldClean();
    return true;
}

// The same of a colour, after the watch face editor was used: the phone's
// new colour is on at the next start, and only it: the ring, which the
// phone's list has as another, stays the editor's
(:test)
function testColourChosenOnThePhoneWhileAway(logger as Logger) as Boolean {
    fieldClean();
    if (!(Application has :WatchFaceConfig) || WatchFaceConfig.getSettings(null) == null) {
        return true;                                // no editor: the phone's list is all there is
    }
    Application.Properties.setValue("Ring", 1);
    Lib.Whose.handOver();
    var view = new FieldView();
    Test.assertMessage(view.chosen()[0] == 0xFFB020 && view.chosen()[1] == 3, "the editor's (its defaults in the simulator)");
    Application.Properties.setValue("AccentColor", 0x3EC6E0);
    view = new FieldView();
    Test.assertEqualMessage(view.chosen()[0] as Number, 0x3EC6E0, "the colour the phone changed is on at the start");
    Test.assertEqualMessage(view.chosen()[1] as Number, 3, "the ring stays the editor's");
    view = new FieldView();
    Test.assertMessage(view.chosen()[0] == 0x3EC6E0 && view.chosen()[1] == 3, "and at the one after");
    fieldClean();
    return true;
}

// One setting picked in the watch's own menu takes that setting from the
// watch face editor and no other: a look none, and a colour picked again
// where the phone's list already stands is a pick all the same
(:test)
function testMenuLeavesTheEditorsOthers(logger as Logger) as Boolean {
    fieldClean();
    if (!(Application has :WatchFaceConfig) || WatchFaceConfig.getSettings(null) == null) {
        return true;
    }
    var entries = Choices.entries();
    Application.Properties.setValue("Ring", 1);
    Application.Properties.setValue("AccentColor", 0x46D18A);
    Lib.Whose.handOver();
    var view = new FieldView();
    Lib.WatchMenu.choose(entries[0], 1);            // a look
    Lib.WatchMenu.choose(entries[0], 0);            // and your own again
    view.reloadSettings();
    Test.assertMessage(view.chosen()[0] == 0xFFB020 && view.chosen()[1] == 3, "a look picked: the colour and the ring stay the editor's");
    Lib.WatchMenu.choose(entries[1], 2);            // green, which the phone's list stood at all along
    view.reloadSettings();
    Test.assertEqualMessage(view.chosen()[0] as Number, 0x46D18A, "a colour picked is on");
    Test.assertEqualMessage(view.chosen()[1] as Number, 3, "and the ring stays the editor's");
    fieldClean();
    return true;
}

// An edit in the watch face editor takes the setting it moved and no other:
// the colour chosen on the phone stays the phone's when the ring is changed
// there, or when the editor is only opened and closed
(:test)
function testEditorTakesOnlyWhatItMoved(logger as Logger) as Boolean {
    fieldClean();
    var was = (Application has :WatchFaceConfig) ? WatchFaceConfig.getSettings(null) : null;
    if (was == null) {
        return true;
    }
    var style = was.styleId;
    var view = new FieldView();
    Test.assertMessage(view.chosen()[0] == 0xFFB020 && view.chosen()[1] == 3, "the defaults");
    fieldClean();
    Application.Properties.setValue("Ring", 0);                      // the phone, before the face has looked once: the first choice, and not what it comes as
    Test.assertEqualMessage(new FieldView().chosen()[1] as Number, 0, "the phone's ring is on");
    fieldClean();
    view = new FieldView();
    Application.Properties.setValue("AccentColor", 0x3EC6E0);        // the phone, the face not running
    view = new FieldView();
    Test.assertEqualMessage(view.chosen()[0] as Number, 0x3EC6E0, "the phone's colour is on");
    Lib.Config.changedInEditor();                                    // opened and closed: nothing moved
    view.reloadSettings();
    Test.assertEqualMessage(view.chosen()[0] as Number, 0x3EC6E0, "the editor closed: the phone's still");
    was.styleId = 1;
    WatchFaceConfig.setSettings(null, was);
    var now = WatchFaceConfig.getSettings(null);
    var took = now != null && now.styleId == 1;
    logger.debug("the editor's style set by the test: " + took);
    if (took) {
        Lib.Config.changedInEditor();
        view.reloadSettings();
        Test.assertMessage(view.chosen()[1] != 3, "the ring is the editor's new one");
        Test.assertEqualMessage(view.chosen()[0] as Number, 0x3EC6E0, "and the colour the phone's still");
        view = new FieldView();
        Test.assertMessage(view.chosen()[1] != 3 && view.chosen()[0] == 0x3EC6E0, "at the next start too");
    }
    was.styleId = style;
    WatchFaceConfig.setSettings(null, was);
    fieldClean();
    return true;
}
