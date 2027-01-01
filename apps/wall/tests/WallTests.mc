import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;
import Toybox.WatchUi;

// Run No Evil tests for Wall: scripts/test.sh wall [device]. Lib.Numbers is
// tested with Blocks.

// Update until the wall is all drawn, as the frames would
function wallFill(view as WallView, dc as Dc) as Void {
    for (var i = 0; i < 10 && !view.built(); i++) {
        view.onUpdate(dc);
    }
    view.onUpdate(dc);
}

(:test)
function testWallDrawsEveryMode(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
              as Graphics.BufferedBitmap).getDc();

    var view = new WallView();
    view.onLayout(dc);

    // Whatever the simulator provides
    var started = System.getTimer();
    wallFill(view, dc);
    logger.debug("awake, the wall filling: " + (System.getTimer() - started) + " ms");
    Test.assertMessage(view.built(), "the wall fills within ten frames");

    // Nothing yet, the samples, and the widest of everything
    view.setValues(["1/1", "00", "00", "--:--", "--:--", "--", "--", "--", "--", "--", "--", "--", "--"] as Array<String>);
    wallFill(view, dc);
    view.setValues(["10/31", "21", "05", "07:12", "10:07", "28°", "41", "24", "58", "11382", "47", "1240", "6"] as Array<String>);
    wallFill(view, dc);
    view.setValues(["11/11", "11", "11", "17:01", "11:11", "-12°", "-4", "-19", "148", "21114", "100", "11240", "31"] as Array<String>);
    wallFill(view, dc);
    started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("awake, from the bitmaps: " + (System.getTimer() - started) + " ms");

    // Standby
    view.setAwake(false);
    started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("standby: " + (System.getTimer() - started) + " ms");
    view.setAwake(true);
    view.onUpdate(dc);

    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    return true;
}

// A start: the time alone first, the wall behind it two frames on, and the
// time drawn just twice. A wake within the minute draws nothing again.
(:test)
function testWallLights(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
              as Graphics.BufferedBitmap).getDc();
    var view = new WallView();
    view.onLayout(dc);
    var minute = Time.now().value() / 60;
    view.onUpdate(dc);
    Test.assertEqualMessage(view.composed, 1, "the first frame draws the time");
    Test.assertMessage(!view.built() && !view.settled(), "and not the wall");
    wallFill(view, dc);
    Test.assertMessage(view.built() && view.settled(), "the wall, whole");
    var composed = view.composed;
    view.onUpdate(dc);
    Test.assertEqualMessage(view.composed, composed, "a settled frame draws nothing again");
    view.onEnterSleep();
    view.onUpdate(dc);
    view.onExitSleep();
    view.onUpdate(dc);
    Test.assertMessage(view.settled(), "settled again in the wake's first frame");
    if (Time.now().value() / 60 == minute) {    // (the minute didn't turn while the test ran)
        Test.assertEqualMessage(composed, 1 + 1, "the time drawn twice on a start");
        Test.assertEqualMessage(view.composed, composed, "a wake within the minute draws the time again nowhere");
    }
    return true;
}

// The band's readings open their widgets; everywhere else the looks
(:test)
function testWallTargets(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    var view = new WallView();
    view.onLayout(dc);
    view.setValues(["10/31", "14", "38", "19:22", "4:44", "46°", "52", "38", "72", "6214", "82", "1240", "12"] as Array<String>);
    view.onUpdate(dc);
    view.onUpdate(dc);           // the band comes the frame after the time
    Test.assertMessage(view.targetAt((w * 0.5).toNumber(), (w * 0.25).toNumber()) == null, "the time is no target");
    Test.assertMessage(view.targetAt((w * 0.10).toNumber(), (w * 0.5).toNumber()) == Complications.COMPLICATION_TYPE_CALENDAR_EVENTS, "the date");
    Test.assertMessage(view.targetAt((w * 0.92).toNumber(), (w * 0.5).toNumber()) == Complications.COMPLICATION_TYPE_HEART_RATE, "heart rate");
    return true;
}

// Every look draws, awake and in standby, the look's name for a moment
(:test)
function testWallLooks(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
              as Graphics.BufferedBitmap).getDc();
    var view = new WallView();
    view.onLayout(dc);
    var look = WallHelp.look();
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.LOW);
    for (var m = 0; m < Lib.Look.MODES; m++) {
        Test.assertEqualMessage(Lib.Look.next(), Lib.Look.ORDER[(Lib.Look.ORDER.indexOf(Lib.Look.LOW) + m + 1) % Lib.Look.MODES], "the next look");
        view.reloadSettings();
        wallFill(view, dc);
        view.setAwake(false);
        view.onUpdate(dc);
        view.setAwake(true);
    }
    WallHelp.restore(look, source);
    return true;
}

// The generated tables: every digit lights something in each block, within
// the grid, and its edge is part of what it lights
(:test)
function testWallNumerals(logger as Logger) as Boolean {
    for (var b = 0; b < 2; b++) {
        Test.assertEqualMessage(Numerals.LIT[b].size(), 10, "ten digits");
        for (var d = 0; d < 10; d++) {
            var lit = Numerals.LIT[b][d];
            var edge = Numerals.EDGE[b][d];
            Test.assertEqualMessage(lit.size(), Numerals.COUNT[b], "a row per grid row");
            var cells = 0;
            for (var r = 0; r < lit.size(); r++) {
                Test.assertEqualMessage(edge[r] & lit[r], edge[r], "the edge is lit");
                Test.assertMessage(lit[r] < (1 << LIT_RUN), "a run of lit cells fits the strip");
                for (var bits = lit[r]; bits != 0; bits = bits >> 1) {
                    cells += bits & 1;
                }
            }
            Test.assertMessage(cells > 10, "digit " + d + " lights cells");
        }
    }
    return true;
}

// Your look in every set of the families' colours and every colour for the
// time, awake and in standby; the defaults are the face's own colours
(:test)
function testWallColors(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
              as Graphics.BufferedBitmap).getDc();
    var c = Lib.Numbers.yours(0, Lib.Config.DATA[0]);
    var own = Lib.Numbers.colors(Lib.Look.YOURS);
    Test.assertMessage(c.neutral == own.neutral && c.sun == own.sun && c.weather == own.weather && c.body == own.body
                       && c.second == own.second && c.third == own.third && !c.fluorescent, "the defaults are the face's own");
    Test.assertEqualMessage(Lib.Numbers.yours(99, 0x123456).sun, own.sun, "a set out of range is Classic");

    var look = WallHelp.look();
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    var view = new WallView();
    view.onLayout(dc);
    for (var p = 0; p < Lib.Numbers.PALETTES.size(); p++) {
        for (var d = 0; d < Lib.Config.DATA.size(); d++) {
            if (d != p % Lib.Config.DATA.size() && p > 0) {
                continue;                          // every set once, and every colour for the time with Classic
            }
            Application.Properties.setValue("Style", p);
            Application.Properties.setValue("DataColor", d);
            Lib.Config.changedOnPhone();
            view.reloadSettings();
            wallFill(view, dc);
            view.setAwake(false);
            view.onUpdate(dc);
            view.setAwake(true);
            var s = Lib.Config.read(Lib.Numbers.PALETTES.size(), [] as Array<Complications.Type>);
            Test.assertMessage(s[0] == p && s[2] == Lib.Config.DATA[d], "the phone's colours are read");
            var drawn = Lib.Numbers.yours(s[0], s[2]);
            Test.assertMessage(drawn.sun == Lib.Numbers.PALETTES[p][0] && drawn.neutral == Lib.Config.DATA[d], "and drawn");
        }
    }
    Application.Properties.setValue("Style", 0);
    Application.Properties.setValue("DataColor", 0);
    WallHelp.restore(look, source);
    return true;
}

// A change in the phone app (or the watch's settings menu) and one in the
// watch face editor each take, the later winning
(:test)
function testWallPhoneAndEditor(logger as Logger) as Boolean {
    var look = WallHelp.look();
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    Application.Properties.setValue("Style", 3);
    Application.Properties.setValue("DataColor", 2);
    Lib.Config.changedOnPhone();
    var s = Lib.Config.read(Lib.Numbers.PALETTES.size(), [] as Array<Complications.Type>);
    Test.assertMessage(s[0] == 3 && s[2] == Lib.Config.DATA[2], "the phone changed last: Orchard and Sand");
    Lib.Whose.handOver();
    s = Lib.Config.read(Lib.Numbers.PALETTES.size(), [] as Array<Complications.Type>);
    Test.assertMessage(s[0] >= 0 && s[0] < Lib.Numbers.PALETTES.size(), "then the editor: one of the sets");
    Test.assertMessage(Lib.Config.DATA.indexOf(s[2]) >= 0, "and one of the time's colours");
    if (Application has :WatchFaceConfig && WatchFaceConfig.getSettings(null) != null) {
        Test.assertEqualMessage(s[0], (WatchFaceConfig.getSettings(null) as WatchFaceConfig.Settings).styleId, "the editor's set");
    }
    Application.Properties.setValue("Style", 2);
    Application.Properties.setValue("DataColor", 1);
    Lib.Config.changedOnPhone();
    s = Lib.Config.read(Lib.Numbers.PALETTES.size(), [] as Array<Complications.Type>);
    Test.assertMessage(s[0] == 2 && s[2] == Lib.Config.DATA[1], "and the phone again");
    Application.Properties.setValue("Style", 0);
    Application.Properties.setValue("DataColor", 0);
    WallHelp.restore(look, source);
    return true;
}

// Lib.WatchMenu: the settings on the watch are the phone app's list, the
// look first, and a choice there writes the same property, winning over the
// editor; the muted weeks a switch
(:test)
function testWallWatchMenu(logger as Logger) as Boolean {
    var entries = Choices.entries();
    Test.assertEqualMessage(entries.size(), 4, "the look, the colours, the time's colour and the muted weeks");
    Test.assertMessage(entries[0][1] == null, "the look first");
    for (var i = 0; i < entries.size(); i++) {
        Test.assertEqualMessage(entries[i][2].size(), entries[i][3].size(), "a label for every choice");
    }
    Test.assertEqualMessage(entries[1][3].size(), Lib.Numbers.PALETTES.size(), "every set offered");
    Test.assertEqualMessage(entries[2][3].size(), Lib.Config.DATA.size(), "every colour for the time");
    var look = WallHelp.look();
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    Lib.WatchMenu.choose(entries[1], 4);
    Test.assertEqualMessage(Lib.WatchMenu.current(entries[1]), 4, "the choice is where the setting stands");
    Test.assertMessage(Lib.Whose.phones(entries[1][1] as String), "a choice on the watch wins over the editor");
    Test.assertEqualMessage(Lib.Config.read(Lib.Numbers.PALETTES.size(), [] as Array<Complications.Type>)[0], 4, "and is the set drawn");
    var muted = entries[3];
    Lib.WatchMenu.choose(muted, 1);
    Test.assertEqualMessage(Application.Properties.getValue("MutedWeeks"), false, "the switch off");
    Test.assertEqualMessage(Lib.WatchMenu.label(muted), muted[2][1], "and shown off");
    Lib.WatchMenu.choose(muted, 0);
    Test.assertEqualMessage(Lib.WatchMenu.current(muted), 0, "and on again");
    Lib.WatchMenu.choose(entries[0], 4);              // the fifth look in the order: low light
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "the look chosen as a hold chooses it");
    Test.assertEqualMessage(Application.Properties.getValue(Lib.Look.KEY), Lib.Look.LOW, "and the phone's setting with it");
    Test.assertMessage(Lib.Look.LOW.equals(Application.Storage.getValue(Lib.Look.SEEN)), "taken as seen");
    Application.Properties.setValue("Style", 0);
    WallHelp.restore(look, source);
    return true;
}

// Put the look and the settings' source back as they were
(:test)
module WallHelp {

    // The look as it stands: the one on, the phone's setting and the one
    // last taken up, all three of which a hold or the menu moves
    function look() as Array {
        return [Application.Storage.getValue(Lib.Look.KEY), Application.Properties.getValue(Lib.Look.KEY),
                Application.Storage.getValue(Lib.Look.SEEN)] as Array;
    }

    function restore(look as Array, source as Application.Storage.ValueType) as Void {
        var on = look[0];
        if (on instanceof Number) {
            Application.Storage.setValue(Lib.Look.KEY, on);
        } else {
            Application.Storage.deleteValue(Lib.Look.KEY);
        }
        var phone = look[1];
        if (phone instanceof Number) {
            Application.Properties.setValue(Lib.Look.KEY, phone);
        }
        var seen = look[2];
        if (seen instanceof Number) {
            Application.Storage.setValue(Lib.Look.SEEN, seen);
        } else {
            Application.Storage.deleteValue(Lib.Look.SEEN);
        }
        if (source instanceof String) {
            Application.Storage.setValue(Lib.Whose.SOURCE, source);
        } else {
            Application.Storage.deleteValue(Lib.Whose.SOURCE);
        }
    }
}

// In the watch's own face editor a frame comes only when the wearer does
// something there, and one the face asks for does not (a fēnix 8,
// 2026-12-31): a start there is the wall whole, the time on it and the band
// in its first frame, and a colour chosen is all of it again in the one frame
// that follows. On the wrist a start is as it was, the time alone first; the
// face knows the editor from the start it makes and from what it asks of the
// delegate, until the next wake
(:test)
function testWallWholeInTheEditor(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
              as Graphics.BufferedBitmap).getDc();
    Lib.Editor.woke();
    var view = new WallView();
    view.onLayout(dc);
    view.onUpdate(dc);
    Test.assertMessage(!view.built() && !view.settled(), "on the wrist a start's first frame is the time alone");
    view = null;

    Lib.Editor.begun(null);
    Test.assertMessage(!Lib.Editor.on, "a start with nothing said is no editor's");
    Lib.Editor.begun({:launchedFromGlance => true});
    Test.assertMessage(!Lib.Editor.on, "nor one from somewhere else");
    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Lib.Editor.on, "the editor says so when it starts the face");
    Test.assertMessage(!Lib.Editor.asked(), "and what it asks after is not the first");
    var whole = new WallView();
    whole.onLayout(dc);
    whole.onUpdate(dc);
    Test.assertMessage(whole.built() && whole.settled(), "in the editor a start's first frame is the wall whole, the time on it and the band");
    Test.assertEqualMessage(whole.composed, 1, "the time drawn once");
    whole.reloadSettings();          // a colour chosen: the wall to make again in it
    Test.assertMessage(!whole.built(), "a choice: the wall is to be made again");
    whole.onUpdate(dc);
    Test.assertMessage(whole.built() && whole.settled(), "and is whole in the one frame that follows");
    var composed = whole.composed;
    whole.onUpdate(dc);
    Test.assertEqualMessage(whole.composed, composed, "the frame after draws nothing again");

    // a face the editor did not start learns of it from the first thing asked
    Lib.Editor.woke();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    var look = WallHelp.look();           // the event is taken as a change in the editor: whose the settings are, put back
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    var delegate = new WallDelegate(whole);
    delegate.onWatchFaceConfigEdited({:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false}
                                     as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean});
    Test.assertMessage(Lib.Editor.on, "the editor's event says the editor has the face");
    whole.onUpdate(dc);
    Test.assertMessage(whole.built() && whole.settled(), "and the next frame is the face whole");
    whole.onExitSleep();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    WallHelp.restore(look, source);
    return true;
}

// A palette chosen in the watch face editor shows as it is chosen: with
// another look on, where the palette and the time colour are not what is
// drawn, your look goes on. An event that moves neither leaves the look as it
// is, the editor's first, as its pages open, too
(:test)
function testWallEditorChoiceShows(logger as Logger) as Boolean {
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
    var look = WallHelp.look();
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    var style = held.styleId;
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
              as Graphics.BufferedBitmap).getDc();
    var view = new WallView();
    view.onLayout(dc);
    var delegate = new WallDelegate(view);
    Lib.Whose.handOver();
    Lib.Config.read(Lib.Numbers.PALETTES.size(), [] as Array<Complications.Type>);    // the face seen once: who has each setting is recorded
    Lib.Look.take(Lib.Look.BRIGHT);                   // a hold: high visibility, whose colours are its own
    view.reloadSettings();
    var options = {:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false};
    if (named != null) {
        options[:configId] = named;
    }
    var event = options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    delegate.onWatchFaceConfigEdited(event);          // the editor's first, a style's even: nothing moved
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "an event that moves no colour leaves the look as it is");
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "and the next the same");

    var want = (style != null && style == 4) ? 5 : 4;
    held.styleId = want;
    WatchFaceConfig.setSettings(named, held);
    var now = WatchFaceConfig.getSettings(named);
    if (now == null || now.styleId != want) {
        logger.debug("the editor's settings can't be set here");
    } else {
        delegate.onWatchFaceConfigEdited(event);      // a palette chosen in the editor, not yet kept
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a palette chosen with another look on: your look goes on");
        Test.assertEqualMessage(Lib.Config.read(Lib.Numbers.PALETTES.size(), [] as Array<Complications.Type>)[0], want,
                                "and the palette chosen is the one drawn");
        view.onUpdate(dc);
        logger.debug("a palette chosen in the editor with another look on: shown, in your look");
    }
    held.styleId = style;
    WatchFaceConfig.setSettings(named, held);
    Lib.Editor.woke();
    WallHelp.restore(look, source);
    return true;
}
