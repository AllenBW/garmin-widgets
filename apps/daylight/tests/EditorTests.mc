import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// In the watch's own face editor (Watch Face > Customize) the watch draws
// the face only when the wearer does something there: a frame the face asks
// for does not come. On the wrist a start's first frame is the time and the
// dial from what was kept, and the place, the sun, the altitude and the
// barometer come in the frame after; in a start the editor made that frame
// after waited for the wearer's next move. There the first frame is the
// face whole.

// On the wrist a start's first frame works nothing out, as it did; in a
// start the editor made the first frame has the readings too; and a wake is
// the wrist again
(:test)
function testEditorFrameIsWhole(logger as Logger) as Boolean {
    var dc = DaylightTesting.screen();
    Lib.Editor.woke();
    var wrist = new DaylightView();
    wrist.onLayout(dc);
    wrist.onUpdate(dc);
    Test.assertEqualMessage(wrist.trendReads, 0, "on the wrist a start's first frame works nothing out");
    wrist.onUpdate(dc);
    Test.assertEqualMessage(wrist.trendReads, 1, "the frame after does");

    Lib.Editor.begun(null);
    Test.assertMessage(!Lib.Editor.on, "a start with nothing said is no editor's");
    Lib.Editor.begun({:launchedFromGlance => true});
    Test.assertMessage(!Lib.Editor.on, "nor one from somewhere else");
    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Lib.Editor.on, "the editor says so when it starts the face");
    var whole = new DaylightView();
    whole.onLayout(dc);
    var started = System.getTimer();
    whole.onUpdate(dc);
    logger.debug("the editor's first frame, the readings in it: " + (System.getTimer() - started) + " ms; location " + Lib.Location.get());
    Test.assertEqualMessage(whole.trendReads, 1, "in a start the editor made the first frame has the readings: the face whole");
    whole.onUpdate(dc);
    Test.assertEqualMessage(whole.trendReads, 1, "and the frame after reads nothing again");

    // a wake is the wrist again
    whole.onExitSleep();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    var again = new DaylightView();
    again.onLayout(dc);
    again.onUpdate(dc);
    Test.assertEqualMessage(again.trendReads, 0, "and a start there is the time first, as it was");

    Lib.Editor.woke();
    return true;
}

// A sky or a time colour chosen in the editor shows as it is chosen (a
// fēnix 8, 2026-12-31: "When I click to choose the color, I expect to see
// how the color has changed"). They are the wearer's own look's: high
// visibility, low light and the day's sky draw their own in their place, so
// with one of those on, the wearer's own look goes on when the editor moves
// the sky or the time colour. An event that moves neither leaves the look
// as it is, the editor's first, sent as its pages open, too
(:test)
function testEditorChoiceShowsWhateverTheLook(logger as Logger) as Boolean {
    if (!(Application has :WatchFaceConfig)) {
        logger.debug("no watch face editor here");
        return true;
    }
    var config = WatchFaceConfig.getSettings(null);
    if (config == null) {
        logger.debug("the editor has no settings here");
        return true;
    }
    var style = config.styleId;
    var accent = config.accentColor;
    var colour = (accent != null) ? accent.color : null;
    var look = Application.Storage.getValue(Lib.Look.KEY);
    var phone = Application.Properties.getValue(Lib.Look.KEY);
    var seen = Application.Storage.getValue(Lib.Look.SEEN);
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    var dc = DaylightTesting.screen();
    var view = new DaylightView();
    view.onLayout(dc);
    view.onUpdate(dc);
    var delegate = new DaylightDelegate(view);
    var event = {:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false}
                as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};

    Lib.Look.take(Lib.Look.BRIGHT);                   // a hold: high visibility, in its own colours
    view.reloadSettings();
    delegate.onWatchFaceConfigEdited(event);          // the editor's first: nothing moved
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "the editor's first event leaves the look as it is");
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "and so does the next that moves nothing");

    var want = (style != null && style == 2) ? 3 : 2;
    config.styleId = want;
    WatchFaceConfig.setSettings(null, config);
    var now = WatchFaceConfig.getSettings(null);
    if (now == null || now.styleId != want) {
        logger.debug("the editor's settings can't be set here");
    } else {
        delegate.onWatchFaceConfigEdited(event);      // another sky, chosen in the editor
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a sky chosen in the editor: the wearer's own look is on, so it shows");
        Test.assertEqualMessage(Skies.chosen()[0], want, "and the sky is the face's");
        view.onUpdate(dc);

        Lib.Look.take(Lib.Look.LOW);                  // low light, and a time colour
        view.reloadSettings();
        delegate.onWatchFaceConfigEdited(event);
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "nothing moved since: the look picked after stays");
        var red = (colour != null && colour == Skies.TIMES[3]) ? 2 : 3;
        var picked = now.accentColor;
        if (picked == null) {
            picked = new WatchFaceConfig.Color();
        }
        picked.color = Skies.TIMES[red];
        now.accentColor = picked;
        WatchFaceConfig.setSettings(null, now);
        delegate.onWatchFaceConfigEdited(event);
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a time colour chosen in the editor: the wearer's own look again");
        Test.assertEqualMessage(Skies.chosen()[1], red, "in that colour");
        view.onUpdate(dc);
        logger.debug("a sky and a time colour chosen in the editor with another look on: each shown in the wearer's own look");
    }

    // as it was found
    now = WatchFaceConfig.getSettings(null);
    if (now != null) {
        now.styleId = style;
        var back = now.accentColor;
        if (back != null && accent != null) {
            back.color = colour;
            now.accentColor = back;
        } else {
            now.accentColor = accent;
        }
        WatchFaceConfig.setSettings(null, now);
    }
    restoreLook(look, phone, seen);
    if (source instanceof String) {
        Application.Storage.setValue(Lib.Whose.SOURCE, source as String);
    } else {
        Application.Storage.deleteValue(Lib.Whose.SOURCE);
    }
    return true;
}
