import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// In the watch's own face editor (Watch Face > Customize) the watch draws the
// face only when the wearer does something there: a frame the face asks for
// does not come (a fēnix 8, 2026-12-31). So a frame there is the face whole,
// and a tube chosen there shows as it is chosen.

(:test)
module EditorTesting {

    // The look, whose the tubes are and the phone's three, as found; then
    // all as a face new to the watch has them
    function fresh() as Array {
        var was = [Application.Storage.getValue(Lib.Look.KEY), Application.Properties.getValue(Lib.Look.KEY),
                   Application.Storage.getValue(Lib.Look.SEEN), Application.Storage.getValue(Lib.Whose.SOURCE)] as Array;
        var keys = Lib.Neon.KEYS;
        for (var k = 0; k < keys.size(); k++) {
            was.add(Application.Properties.getValue(keys[k]));
            Application.Properties.setValue(keys[k], Lib.Neon.FIRST[k]);
        }
        Application.Storage.deleteValue(Lib.Whose.SOURCE);
        Lib.Look.take(Lib.Look.YOURS);
        Lib.Look.changedAt = null;          // no look's name up from a hold in a test before
        Lib.Editor.woke();
        return was;
    }

    // And put back
    function put(was as Array) as Void {
        var keys = Lib.Neon.KEYS;
        for (var k = 0; k < keys.size(); k++) {
            var v = was[4 + k];
            if (v instanceof Number) {
                Application.Properties.setValue(keys[k], v);
            }
        }
        var source = was[3];
        if (source instanceof String) {
            Application.Storage.setValue(Lib.Whose.SOURCE, source);
        } else if (source instanceof Dictionary) {
            Application.Storage.setValue(Lib.Whose.SOURCE, source as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
        } else {
            Application.Storage.deleteValue(Lib.Whose.SOURCE);
        }
        var on = was[0];
        if (on instanceof Number) {
            Application.Storage.setValue(Lib.Look.KEY, on);
        } else {
            Application.Storage.deleteValue(Lib.Look.KEY);
        }
        var phone = was[1];
        if (phone instanceof Number) {
            Application.Properties.setValue(Lib.Look.KEY, phone);
        }
        var seen = was[2];
        if (seen instanceof Number) {
            Application.Storage.setValue(Lib.Look.SEEN, seen);
        } else {
            Application.Storage.deleteValue(Lib.Look.SEEN);
        }
        Lib.Editor.woke();
    }

    // The editor's event, as its pages send it
    function event(named as WatchFaceConfig.Id?) as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean} {
        var options = {:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false};
        if (named != null) {
            options[:configId] = named;
        }
        return options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    }
}

// A frame in the editor is the face whole: a start's first has the date with
// the numerals, and a minute that turns there is drawn as it stands, nothing
// struck. On the wrist a start is as it was, the numerals alone first, and a
// minute that turns is struck; the face knows the editor from the start it
// makes and from what it asks of the delegate, until the next wake
(:test)
function testEditorFrameIsWhole(logger as Logger) as Boolean {
    var was = EditorTesting.fresh();
    var dc = SignTesting.screen();
    var view = new SignView();
    view.onLayout(dc);
    view.setFrame(50);
    view.setMoment([10, 29, 3, 15] as Array<Number>, true);
    view.onUpdate(dc);
    Test.assertMessage(!view.whole(), "on the wrist a start's first frame is the numerals alone");
    view = null;

    Lib.Editor.begun(null);
    Test.assertMessage(!Lib.Editor.on, "a start with nothing said is no editor's");
    Lib.Editor.begun({:launchedFromGlance => true});
    Test.assertMessage(!Lib.Editor.on, "nor one from somewhere else");
    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Lib.Editor.on, "the editor says so when it starts the face");
    Test.assertMessage(!Lib.Editor.asked(), "and what it asks after is not the first");
    var edited = new SignView();
    edited.onLayout(dc);
    edited.setFrame(50);
    edited.setMoment([10, 29, 3, 15] as Array<Number>, true);
    edited.onUpdate(dc);
    Test.assertMessage(edited.whole(), "in the editor a start's first frame is the face whole, the date in it");
    Test.assertEqualMessage(edited.striking(), 0, "nothing struck");

    // a wake is the wrist again: the minute that turns is struck
    edited.setAwake(true);
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    edited.onUpdate(dc);
    edited.setMoment([10, 30, 3, 15] as Array<Number>, true);
    edited.onUpdate(dc);
    Test.assertMessage(edited.striking() > 0, "on the wrist a minute that turns is struck");

    // a face the editor did not start learns of it from the first thing asked
    var delegate = new SignDelegate(edited);
    delegate.onWatchFaceConfigEdited(EditorTesting.event(null));
    Test.assertMessage(Lib.Editor.on, "the editor's event says the editor has the face");
    Test.assertEqualMessage(edited.striking(), 0, "what was moving is settled");
    edited.setMoment([10, 41, 4, 16] as Array<Number>, true);
    edited.onUpdate(dc);
    Test.assertEqualMessage(edited.striking(), 0, "a minute that turns there is not struck");
    Test.assertMessage(edited.whole(), "the frame is the face as it stands, whole");
    EditorTesting.put(was);
    return true;
}

// A tube chosen in the editor shows as it is chosen: the tubes are drawn only
// in the face's own look, so with another look on that look goes on. Not at
// the event the editor sends as its pages open, which moves nothing
(:test)
function testEditorColourShowsAtOnce(logger as Logger) as Boolean {
    if (!(Application has :WatchFaceConfig)) {
        logger.debug("no watch face editor here");
        return true;
    }
    var ids = WatchFaceConfig.getIds();
    var named = (ids != null && ids.size() > 0) ? ids[0] : null;
    var config = WatchFaceConfig.getSettings(named);
    if (config == null) {
        logger.debug("the editor has no settings here");
        return true;
    }
    var was = EditorTesting.fresh();
    var style = config.styleId;
    var dc = SignTesting.screen();
    var view = new SignView();
    view.onLayout(dc);
    var delegate = new SignDelegate(view);
    Lib.Neon.chosen();                                // the face seen once: who has each tube is recorded
    Lib.Look.take(Lib.Look.BRIGHT);                   // a hold: high visibility, whose tubes are its own
    view.reloadSettings();
    var event = EditorTesting.event(named);
    delegate.onWatchFaceConfigEdited(event);          // the editor's first, a style's even: nothing moved
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "an event that moves no tube leaves the look as it is");
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "and the next the same");

    var want = (style != null && style == 5) ? 6 : 5;
    config.styleId = want;
    WatchFaceConfig.setSettings(named, config);
    var now = WatchFaceConfig.getSettings(named);
    if (now == null || now.styleId != want) {
        logger.debug("the editor's settings can't be set here");
    } else {
        delegate.onWatchFaceConfigEdited(event);      // the third tube, chosen in the editor, not yet kept
        Test.assertEqualMessage(Lib.Neon.chosen()[2], want, "the tube chosen in the editor is the face's");
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "and the face's own look is on, so it shows");
        Test.assertEqualMessage(Lib.Neon.colors(Lib.Look.mode())[2], Lib.Neon.TUBES[want], "in that colour");
        view.onUpdate(dc);
        Test.assertMessage(view.whole(), "in the one frame the editor gives it");
        logger.debug("a tube chosen in the editor with another look on: shown at once, in the face's own look");
    }
    config.styleId = style;
    WatchFaceConfig.setSettings(named, config);
    EditorTesting.put(was);
    return true;
}
