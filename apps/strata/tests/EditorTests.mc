import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// The readings can be changed in the watch face editor: it is given a mark
// for each (Lib.Mark), the reading's room on the face, where a tap picks
// that reading. Before, nothing on the face was marked while a reading was
// being changed.

(:test)
module EditorTest {
    // The face drawn awake until every reading is on it
    function drawn() as [StrataView, Dc] {
        var settings = System.getDeviceSettings();
        var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
        var view = new StrataView();
        view.onLayout(dc);
        for (var f = 0; f < 12; f++) {
            view.onUpdate(dc);
        }
        return [view, dc];
    }

    // The editor's readings set to these types (-1: the place empty), in the
    // configuration in use; false where the watch's editor can't be set so
    function set(types as Array<Number>) as Boolean {
        var config = WatchFaceConfig.getSettings(null);
        var refs = (config != null) ? config.complicationSettings : null;
        if (config == null || refs == null || refs.size() < types.size()) {
            return false;
        }
        for (var i = 0; i < refs.size(); i++) {
            var slot = refs[i].uniqueIdentifier;
            if (slot != null && slot >= 1 && slot <= types.size()) {
                var t = types[slot - 1];
                refs[i].complicationId = (t < 0) ? null : new Complications.Id(t as Complications.Type);
            }
        }
        WatchFaceConfig.setSettings(null, config);
        return same(Lib.Editor.held(null, types.size()), types);
    }

    // The same in the configuration named; in the one in use where none is
    // named or the watch has none by that name, as the face itself reads it
    function setIn(named as WatchFaceConfig.Id?, types as Array<Number>) as Boolean {
        var config = (named != null) ? WatchFaceConfig.getSettings(named) : null;
        if (config == null) {
            named = null;
            config = WatchFaceConfig.getSettings(null);
        }
        var refs = (config != null) ? config.complicationSettings : null;
        if (config == null || refs == null || refs.size() < types.size()) {
            return false;
        }
        for (var i = 0; i < refs.size(); i++) {
            var slot = refs[i].uniqueIdentifier;
            if (slot != null && slot >= 1 && slot <= types.size()) {
                var t = types[slot - 1];
                refs[i].complicationId = (t < 0) ? null : new Complications.Id(t as Complications.Type);
            }
        }
        WatchFaceConfig.setSettings(named, config);
        return same(Lib.Editor.held(named, types.size()), types);
    }

    function same(a as Array<Number>?, b as Array<Number>) as Boolean {
        if (a == null || a.size() != b.size()) {
            return false;
        }
        for (var n = 0; n < b.size(); n++) {
            if (a[n] != b[n]) {
                return false;
            }
        }
        return true;
    }

    // Whose each reading is, as the record stands: "P" the phone's, "E" the editor's
    function hands() as String {
        var out = "";
        for (var n = 1; n <= 4; n++) {
            out += Lib.Whose.phones("Slot" + n) ? "P" : "E";
        }
        return out;
    }

    // The editor's last word for each reading as the record has it (-1: none):
    // what the face last saw the editor hold there
    function words() as Array<Number> {
        var out = [] as Array<Number>;
        var kept = Application.Storage.getValue(Lib.Whose.SOURCE);
        for (var n = 1; n <= 4; n++) {
            var row = (kept instanceof Dictionary) ? (kept as Dictionary)["Slot" + n] : null;
            var word = (row instanceof Array && row.size() > 1) ? row[1] : null;
            out.add((word instanceof Number) ? word : -1);
        }
        return out;
    }

    // The phone's list of readings, as it is or as `to` has it
    function list(to as Array?) as Array {
        var was = [];
        for (var n = 1; n <= 4; n++) {
            was.add(Application.Properties.getValue("Slot" + n));
            if (to != null) {
                Application.Properties.setValue("Slot" + n, to[n - 1] as Number);
            }
        }
        return was;
    }

    // As a test of the telling found things: the editor's readings, the
    // phone's list, no record of whose is whose, the next start to tell
    function put(editor as Array<Number>?, phone as Array) as Void {
        if (editor != null) {
            set(editor);
        }
        list(phone);
        strataClean();
        Lib.Editor.forget("Told");
        Lib.Whose.untold = true;
        Lib.Whose.named = null;
        (Application.getApp() as StrataApp).onStart(null);
    }
}

// Every reading has a room for the editor's mark: of a size to see, its
// middle on the screen, a tap there picking that reading, and its outline
// drawn without a fault; and none for a reading the face has not
(:test)
function testEditorMarksEveryReading(logger as Logger) as Boolean {
    var made = EditorTest.drawn();
    var view = made[0];
    var dc = made[1];
    var w = dc.getWidth();
    for (var slot = 1; slot <= 4; slot++) {
        var b = view.slotRoom(slot);
        Test.assertMessage(b != null, "reading " + slot + " has a room");
        if (b != null) {
            Test.assertMessage(b[2] >= w / 12 && b[3] >= w / 20, "of a size to see: " + b);
            var x = b[0] + b[2] / 2;
            var y = b[1] + b[3] / 2;
            Test.assertMessage(x > 0 && x < w && y > 0 && y < w, "on the screen: " + b);
            var hit = view.slotAt(x, y);
            Test.assertMessage(hit != null && hit == slot, "a tap in the mark picks reading " + slot + ": " + hit);
            (new Lib.Mark.Outline(b)).draw(dc);
        }
    }
    Test.assertMessage(view.slotRoom(0) == null && view.slotRoom(4 + 1) == null, "no room for a reading the face has not");
    return true;
}

// What the delegate hands the editor: something for each reading, and
// nothing for one the face has not
(:test)
function testEditorIsGivenTheMarks(logger as Logger) as Boolean {
    if (!(Application has :WatchFaceConfig)) {
        logger.debug("no watch face editor here");
        return true;
    }
    var config = WatchFaceConfig.getSettings(null);
    var refs = (config != null) ? config.complicationSettings : null;
    if (refs == null || refs.size() == 0) {
        logger.debug("the editor has no readings here");
        return true;
    }
    var view = EditorTest.drawn()[0];
    var delegate = new StrataDelegate(view);
    var given = 0;
    for (var i = 0; i < refs.size(); i++) {
        var slot = refs[i].uniqueIdentifier;
        var mark = delegate.getComplicationDrawable(refs[i]);
        if (slot != null && slot >= 1 && slot <= 4) {
            Test.assertMessage(mark != null, "the editor is given a mark for reading " + slot);
            given++;
        } else {
            Test.assertMessage(mark == null, "and none for a reading the face has not");
        }
    }
    Test.assertEqualMessage(given, 4, "one for each reading");
    logger.debug("the editor was given " + given + " marks, as "
                 + ((WatchUi has :ComplicationDrawableRef) ? "a drawable with its box" : "a drawable"));
    Lib.Editor.woke();                                // a mark asked for says the editor has the face: the wrist again
    return true;
}

// In the watch's own face editor a frame comes only when the wearer does
// something there, and one the face asks for does not (a fēnix 8,
// 2026-12-31): the editor's first frame is the face whole, every layer of
// the field under the time and the readings, and a colour chosen is whole
// in the one frame that follows. On the wrist a start is as it was, the
// time alone first and the layers some a frame after, and so is a colour
// chosen. The face knows the editor from the start it makes and from what
// it asks of the delegate, until the next wake
(:test)
function testEditorFrameIsWhole(logger as Logger) as Boolean {
    strataClean();
    var slots = Lib.Editor.held(null, 4);                  // the editor's event has it told: put back as found
    var list = EditorTest.list(null);
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    Lib.Editor.woke();
    var view = new StrataView();
    view.onLayout(dc);
    view.onUpdate(dc);
    Test.assertMessage(!view.fieldReady(), "on the wrist a start's first frame is the time alone");
    Test.assertMessage(view.targetAt((w * 0.57).toNumber(), (h * 0.69).toNumber()) == null, "no reading on it yet");
    view.onUpdate(dc);
    Test.assertMessage(!view.fieldReady(), "and the layers come some a frame after");
    view = null;                                      // its bitmap back to the pool before the next is made

    Lib.Editor.begun(null);
    Test.assertMessage(!Lib.Editor.on, "a start with nothing said is no editor's");
    Lib.Editor.begun({:launchedFromGlance => true});
    Test.assertMessage(!Lib.Editor.on, "nor one from somewhere else");
    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Lib.Editor.on, "the editor says so when it starts the face");
    var whole = new StrataView();
    whole.onLayout(dc);
    var started = System.getTimer();
    whole.onUpdate(dc);
    logger.debug("the editor's first frame, every layer in it: " + (System.getTimer() - started) + " ms");
    Test.assertMessage(whole.fieldReady(), "in the editor the first frame has every layer");
    var heart = whole.targetAt((w * 0.57).toNumber(), (h * 0.69).toNumber());
    Test.assertMessage(heart != null && heart == Complications.COMPLICATION_TYPE_HEART_RATE, "and the readings");
    Application.Properties.setValue("Strata", 1);     // Clay, as the editor's event has the face read it
    whole.reloadSettings();
    whole.onUpdate(dc);
    Test.assertEqualMessage(whole.chosen()[0], 1, "another strata chosen");
    Test.assertMessage(whole.fieldReady(), "every layer in its colour in the one frame after");

    // a wake is the wrist again: a colour chosen fills a batch a frame, as it did
    whole.onExitSleep();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    Application.Properties.setValue("Strata", 2);
    whole.reloadSettings();
    whole.onUpdate(dc);
    Test.assertMessage(!whole.fieldReady(), "on the wrist a colour chosen comes some layers a frame");

    // a face the editor did not start learns of it from the first thing asked
    var delegate = new StrataDelegate(whole);
    delegate.onWatchFaceConfigEdited({:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false}
                                     as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean});
    Test.assertMessage(Lib.Editor.on, "the editor's event says the editor has the face");
    whole.onUpdate(dc);
    Test.assertMessage(whole.fieldReady(), "and the next frame is the face whole");
    Lib.Editor.woke();
    EditorTest.put(slots, list);
    return true;
}

// A colour chosen in the editor shows as it is chosen (a fēnix 8,
// 2026-12-31: "When I click to choose the color, I expect to see how the
// color has changed"). The strata and the time's colour are the wearer's
// own look's: high visibility, low light and the day's look draw their own
// in their place, so with one of those on, the wearer's own look goes on
// when the editor moves either. The time filled or in outline shows in
// every look, and leaves the look as it is; so does an event that moves
// nothing, the editor's first, sent as its pages open, too
(:test)
function testEditorChoiceShowsWhateverTheLook(logger as Logger) as Boolean {
    strataClean();
    var slots = Lib.Editor.held(null, 4);                  // the event has the editor told: put back as found
    var list = EditorTest.list(null);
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
    var soil = (accent != null) ? accent.color : null;
    var data = config.complicationColor;
    var bone = (data != null) ? data.color : null;
    var view = EditorTest.drawn()[0];
    var delegate = new StrataDelegate(view);
    var event = {:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false}
                as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};

    Lib.Look.take(Lib.Look.BRIGHT);                   // a hold: high visibility, in its own strata and time colour
    view.reloadSettings();
    delegate.onWatchFaceConfigEdited(event);          // the editor's first: nothing moved
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "the editor's first event leaves the look as it is");
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "and so does the next that moves nothing");

    var outline = (style != null && style == 1) ? 0 : 1;
    config.styleId = outline;
    WatchFaceConfig.setSettings(null, config);
    var now = WatchFaceConfig.getSettings(null);
    if (now == null || now.styleId != outline) {
        logger.debug("the editor's settings can't be set here");
    } else {
        delegate.onWatchFaceConfigEdited(event);      // the time in outline, chosen in the editor
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "the time's style shows in every look: the look stays");
        Test.assertEqualMessage(view.chosen()[2], outline, "and the time is drawn so");

        var clay = (soil != null && soil == Choices.STRATA[1]) ? 2 : 1;
        var picked = now.accentColor;
        if (picked == null) {
            picked = new WatchFaceConfig.Color();
        }
        picked.color = Choices.STRATA[clay];
        now.accentColor = picked;
        WatchFaceConfig.setSettings(null, now);
        delegate.onWatchFaceConfigEdited(event);      // another strata
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a strata chosen in the editor: the wearer's own look is on, so it shows");
        Test.assertEqualMessage(view.chosen()[0], clay, "in that strata");

        Lib.Look.take(Lib.Look.LOW);                  // low light, and the time's colour
        view.reloadSettings();
        delegate.onWatchFaceConfigEdited(event);
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "nothing moved since: the look picked after stays");
        var ochre = (bone != null && bone == Choices.TIME_COLOR[3]) ? 2 : 3;
        now = WatchFaceConfig.getSettings(null) as WatchFaceConfig.Settings;
        picked = now.complicationColor;
        if (picked == null) {
            picked = new WatchFaceConfig.Color();
        }
        picked.color = Choices.TIME_COLOR[ochre];
        now.complicationColor = picked;
        WatchFaceConfig.setSettings(null, now);
        delegate.onWatchFaceConfigEdited(event);
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a time colour chosen in the editor: the wearer's own look again");
        Test.assertEqualMessage(view.chosen()[1], ochre, "in that colour");
        logger.debug("a strata and a time colour chosen in the editor with another look on: each shown in the wearer's own look");
    }

    // as it was found
    now = WatchFaceConfig.getSettings(null);
    if (now != null) {
        now.styleId = style;
        var back = now.accentColor;
        if (back != null && accent != null) {
            back.color = soil;
            now.accentColor = back;
        } else {
            now.accentColor = accent;
        }
        back = now.complicationColor;
        if (back != null && data != null) {
            back.color = bone;
            now.complicationColor = back;
        } else {
            now.complicationColor = data;
        }
        WatchFaceConfig.setSettings(null, now);
    }
    Lib.Editor.woke();
    EditorTest.put(slots, list);
    return true;
}

// The editor's page of readings names the reading in each place. As on the
// watch: the editor's four the readings they come with, the phone's list
// with others in the first two places, which the face shows. A start of the
// face's own writes nothing; the face tells the editor what it shows when it
// first dims, and no reading changes hands by it: what the editor then
// holds is noted as what the face last saw of it, so an event of the
// editor's that moves nothing takes none of the places the telling wrote; a
// reading then chosen in the editor is that one place's; one moved on the
// phone is told in its turn (the humidity as the editor's weather, which is
// not then taken for its chance of rain at the editor's next event); and a
// start the editor began tells it at once
(:test)
function testEditorIsToldWhatIsShown(logger as Logger) as Boolean {
    var app = Application.getApp() as StrataApp;
    if (!(Application has :WatchFaceConfig)) {
        var plain = new StrataView();
        Lib.Whose.untold = true;
        plain.onEnterSleep();                         // nothing to tell, and nothing goes wrong
        Test.assertMessage(!Lib.Whose.untold, "a watch with no editor is not asked again");
        Lib.Whose.untold = true;
        logger.debug("no watch face editor here");
        return true;
    }
    var temperature = Complications.COMPLICATION_TYPE_CURRENT_TEMPERATURE as Number;
    var weather = Complications.COMPLICATION_TYPE_CURRENT_WEATHER as Number;
    var heart = Complications.COMPLICATION_TYPE_HEART_RATE as Number;
    var steps = Complications.COMPLICATION_TYPE_STEPS as Number;
    var altitude = Complications.COMPLICATION_TYPE_ALTITUDE as Number;
    var battery = Complications.COMPLICATION_TYPE_BATTERY as Number;
    var comes = [temperature, weather, heart, steps] as Array<Number>;
    var was = Lib.Editor.held(null, 4);
    var list = EditorTest.list(null);
    strataClean();
    if (was == null || !EditorTest.set(comes)) {
        logger.debug("the editor's readings can't be set here: " + was);
        return true;
    }
    Lib.Editor.forget("Told");
    // the phone's list: the watch's battery and the temperature first, then the two it comes with
    EditorTest.list([Readings.BATTERY, Readings.TEMPERATURE, Readings.HEART, Readings.DISTANCE]);
    Lib.Whose.untold = true;
    app.onStart(null);
    var made = app.getInitialView() as Array;         // a start of the face's own
    var view = made[0] as StrataView;
    var delegate = made[1] as StrataDelegate;
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    view.onLayout(dc);
    view.onUpdate(dc);
    var shown = [Readings.BATTERY, Readings.TEMPERATURE, Readings.HEART, Readings.DISTANCE] as Array<Number>;
    Test.assertMessage(EditorTest.same(view.kinds(), shown), "the face shows the phone's list: " + view.kinds());
    Test.assertEqualMessage(EditorTest.hands(), "PPEE", "its first two the phone's, the others as the editor has them");
    Test.assertMessage(EditorTest.same(Lib.Editor.held(null, 4), comes) && Lib.Whose.untold,
                       "a start of the face's own leaves the editor for later");

    view.onEnterSleep();                              // the first time it dims since its start
    Test.assertMessage(!Lib.Whose.untold, "the editor is told as the face first dims");
    var now = Lib.Editor.held(null, 4) as Array<Number>;
    Test.assertMessage(EditorTest.same(now, [battery, temperature, heart, steps]), "the editor names the reading in each place: " + now);
    Test.assertMessage(EditorTest.same(EditorTest.words(), now), "what the editor holds is what the face last saw of it: " + EditorTest.words());
    view.reloadSettings();
    Test.assertMessage(EditorTest.same(view.kinds(), shown), "the face shows what it did");

    var event = {:type => WatchUi.WATCH_FACE_CONFIG_TYPE_COMPLICATION, :committed => true}
                as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    delegate.onWatchFaceConfigEdited(event);          // an event of the editor's with nothing moved
    Test.assertEqualMessage(EditorTest.hands(), "PPEE", "the two places the telling wrote are not taken for choices at the editor's next event, which moves nothing");
    Test.assertMessage(EditorTest.same(EditorTest.words(), now), "and what the face saw of the editor stands: " + EditorTest.words());
    Test.assertMessage(EditorTest.same(view.kinds(), shown), "and the face shows what it did");

    Test.assertMessage(EditorTest.set([battery, altitude, heart, steps]), "the editor has the choice");
    delegate.onWatchFaceConfigEdited(event);          // the second reading, chosen in the editor
    Test.assertMessage(EditorTest.same(view.kinds(), [Readings.BATTERY, Readings.ELEVATION, Readings.HEART, Readings.DISTANCE]),
                       "a reading chosen in the editor is shown, the others as they were: " + view.kinds());
    Test.assertEqualMessage(EditorTest.hands(), "PEEE", "only that place changed hands");

    Application.Properties.setValue("Slot1", Readings.HUMIDITY);   // the first, moved in the phone app
    app.onSettingsChanged();
    now = Lib.Editor.held(null, 4) as Array<Number>;
    var after = [Readings.HUMIDITY, Readings.ELEVATION, Readings.HEART, Readings.DISTANCE] as Array<Number>;
    Test.assertMessage(EditorTest.same(view.kinds(), after), "the face shows the reading the phone chose: " + view.kinds());
    Test.assertMessage(EditorTest.same(now, [weather, altitude, heart, steps]), "the editor names it as its weather, and keeps the one chosen there: " + now);
    // the telling wrote one place, which is what a choice made in the editor looks like: at the
    // editor's next event, with nothing moved there, that place must not be taken for one (it is
    // when the telling doesn't note what the editor then holds)
    Test.assertMessage(EditorTest.same(EditorTest.words(), now), "what the editor holds after the telling is what the face last saw of it: " + EditorTest.words());
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(EditorTest.hands(), "PEEE", "the one place the telling wrote is not taken for a choice at the editor's next event");
    Test.assertMessage(EditorTest.same(Lib.Editor.held(null, 4), EditorTest.words()), "and what the face saw of the editor is what it holds: " + EditorTest.words());
    Test.assertMessage(EditorTest.same(view.kinds(), after), "the humidity still, not the editor's chance of rain: " + view.kinds());

    Test.assertMessage(EditorTest.set([temperature, altitude, heart, steps]), "the editor's first slot as it comes");
    Lib.Whose.untold = true;
    app.onStart({:launchedFromWatchFaceSettingsEditor => false});
    app.getInitialView();                             // a start of the face's own: nothing is written in it
    Test.assertMessage(EditorTest.same(Lib.Editor.held(null, 4), [temperature, altitude, heart, steps]) && Lib.Whose.untold,
                       "the face's own start leaves the editor for later");
    app.onStart({:launchedFromWatchFaceSettingsEditor => true});
    made = app.getInitialView() as Array;             // the editor's
    now = Lib.Editor.held(null, 4) as Array<Number>;
    Test.assertMessage(EditorTest.same(now, [weather, altitude, heart, steps]), "the editor's own start tells it at once: " + now);
    Test.assertMessage(EditorTest.same((made[0] as StrataView).kinds(), after), "what the face shows");
    Test.assertMessage(!Lib.Whose.untold, "and it is told");
    Test.assertMessage(EditorTest.same(EditorTest.words(), now), "what it holds then is what the face last saw of it: " + EditorTest.words());
    (made[1] as StrataDelegate).onWatchFaceConfigEdited(event);   // the editor's first event, nothing moved
    Test.assertEqualMessage(EditorTest.hands(), "PEEE", "and its first event takes nothing");
    Test.assertMessage(EditorTest.same((made[0] as StrataView).kinds(), after), "the humidity there still: " + (made[0] as StrataView).kinds());
    logger.debug("the editor was told the battery and the temperature over " + comes + ", then " + now + "; whose each is: " + EditorTest.hands());
    EditorTest.put(was, list);
    logger.debug("the editor's readings as found (" + was + "): " + EditorTest.same(Lib.Editor.held(null, 4), was));
    return true;
}

// A watch may keep several versions of a face, and the one the editor has
// open need not be the one in use: the face reads, and tells, the
// configuration a start or the editor's event names, and the one in use
// where none is named
(:test)
function testEditorReadsTheConfigurationNamed(logger as Logger) as Boolean {
    var app = Application.getApp() as StrataApp;
    Lib.Whose.named = null;
    app.onStart(null);
    Test.assertMessage(Lib.Whose.named == null, "a start that names no configuration reads the one in use");
    app.onStart({:launchedFromWatchFaceSettingsEditor => false});
    Test.assertMessage(Lib.Whose.named == null, "nor does one that says only who began it");
    if (!(Application has :WatchFaceConfig)) {
        logger.debug("no watch face editor here");
        return true;
    }
    var ids = WatchFaceConfig.getIds();
    if (ids == null || ids.size() == 0) {
        logger.debug("the editor keeps no configuration by name here: " + ids);
        return true;
    }
    var id = ids[ids.size() - 1];                     // the last kept: another than the one in use, where there are several
    var altitude = Complications.COMPLICATION_TYPE_ALTITUDE as Number;
    var heart = Complications.COMPLICATION_TYPE_HEART_RATE as Number;
    var was = Lib.Editor.held(id, 4);
    var list = EditorTest.list(null);
    if (was == null) {
        logger.debug("the editor has no readings here");
        return true;
    }
    strataClean();
    Lib.Editor.forget("Told");
    app.onStart({:configId => id});
    var named = Lib.Whose.named;
    Test.assertMessage(named != null && named.equals(id), "the configuration a start names is the one read");
    Test.assertMessage(!Lib.Editor.on, "and that start was not the editor's");
    var made = app.getInitialView() as Array;
    var view = made[0] as StrataView;
    var delegate = made[1] as StrataDelegate;
    var event = {:configId => id, :type => WatchUi.WATCH_FACE_CONFIG_TYPE_COMPLICATION, :committed => true}
                as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    Lib.Whose.named = null;
    delegate.onWatchFaceConfigEdited(event);          // the editor's first event: it names the configuration, and is told what is shown
    named = Lib.Whose.named;
    Test.assertMessage(named != null && named.equals(id), "the configuration the editor's event names is the one read");
    var shown = view.kinds();
    var told = Lib.Editor.held(id, 4);
    Test.assertMessage(told != null, "the configuration named has the face's four readings");
    if (told != null) {
        for (var n = 0; n < 4; n++) {
            Test.assertEqualMessage(told[n], Readings.complication(shown[n]) as Number,
                                    "the configuration named is told what the face shows in place " + (n + 1) + ": " + told + " for " + shown);
        }
        var pick = (told[1] == altitude) ? heart : altitude;
        var want = told.slice(0, null) as Array<Number>;
        want[1] = pick;
        if (!EditorTest.setIn(id, want)) {
            logger.debug("the editor's readings can't be set here");
        } else {
            delegate.onWatchFaceConfigEdited(event);  // the second reading, chosen in that configuration
            Test.assertEqualMessage(view.kinds()[1], Readings.fromComplication(pick as Complications.Type) as Number,
                                    "a reading chosen in the configuration named is the face's: " + view.kinds());
            var after = Lib.Editor.held(id, 4);
            Test.assertMessage(after != null && after[1] == pick, "and that configuration keeps it: " + after);
            logger.debug("of " + ids.size() + " configurations kept, the one named was read and told: " + view.kinds());
        }
    }
    EditorTest.setIn(id, was);
    EditorTest.put(null, list);
    return true;
}
