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
    function drawn() as [InscriptionView, Dc] {
        var settings = System.getDeviceSettings();
        var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
        var view = new InscriptionView();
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
    function hands(count as Number) as String {
        var out = "";
        for (var n = 1; n <= count; n++) {
            out += Lib.Whose.phones("Reading" + n) ? "P" : "E";
        }
        return out;
    }

    // The editor's last word for each reading as the record has it (-1: none):
    // what the face last saw the editor hold there
    function words(count as Number) as Array<Number> {
        var out = [] as Array<Number>;
        var kept = Application.Storage.getValue(Lib.Whose.SOURCE);
        for (var n = 1; n <= count; n++) {
            var row = (kept instanceof Dictionary) ? (kept as Dictionary)["Reading" + n] : null;
            var word = (row instanceof Array && row.size() > 1) ? row[1] : null;
            out.add((word instanceof Number) ? word : -1);
        }
        return out;
    }

    // The phone's list of readings, as it is or as `to` has it
    function list(to as Array?, count as Number) as Array {
        var was = [];
        for (var n = 1; n <= count; n++) {
            was.add(Application.Properties.getValue("Reading" + n));
            if (to != null) {
                Application.Properties.setValue("Reading" + n, to[n - 1] as Number);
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
        list(phone, phone.size());
        Application.Storage.deleteValue(Lib.Whose.SOURCE);
        Lib.Editor.forget("Told");
        Lib.Whose.untold = true;
        Lib.Whose.named = null;
        (Application.getApp() as InscriptionApp).onStart(null);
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
    for (var slot = 1; slot <= 5; slot++) {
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
    Test.assertMessage(view.slotRoom(0) == null && view.slotRoom(5 + 1) == null, "no room for a reading the face has not");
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
    var delegate = new InscriptionDelegate(view);
    var given = 0;
    for (var i = 0; i < refs.size(); i++) {
        var slot = refs[i].uniqueIdentifier;
        var mark = delegate.getComplicationDrawable(refs[i]);
        if (slot != null && slot >= 1 && slot <= 5) {
            Test.assertMessage(mark != null, "the editor is given a mark for reading " + slot);
            given++;
        } else {
            Test.assertMessage(mark == null, "and none for a reading the face has not");
        }
    }
    Test.assertEqualMessage(given, 5, "one for each reading");
    logger.debug("the editor was given " + given + " marks, as "
                 + ((WatchUi has :ComplicationDrawableRef) ? "a drawable with its box" : "a drawable"));
    Lib.Editor.woke();                                // a mark asked for says the editor has the face: the wrist again
    return true;
}

// In the watch's own face editor a frame comes only when the wearer does
// something there, and one the face asks for does not (a fēnix 8,
// 2026-12-31): the editor's first frame is the face whole, the legend round
// the rim to its last character, and a typeface or a colour chosen is whole
// in the one frame that follows. On the wrist a start is as it was, the
// time alone first and the legend set over the frames after. The face knows
// the editor from the start it makes and from what it asks of the delegate,
// until the next wake
(:test)
function testEditorFrameIsWhole(logger as Logger) as Boolean {
    var slots = Lib.Editor.held(null, 5);                  // the editor's event has it told: put back as found
    var list = EditorTest.list(null, 5);
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    Lib.Editor.woke();
    var view = new InscriptionView();
    view.onLayout(dc);
    view.onUpdate(dc);
    Test.assertMessage(!view.legendShown(), "on the wrist a start's first frame is the time alone");
    Test.assertMessage(view.slotRoom(1) == null, "no reading on it yet");
    var frames = 1;
    for (; frames < SETTLE && !view.legendShown(); frames++) {
        view.onUpdate(dc);
    }
    Test.assertMessage(view.legendShown(), "and the legend is whole some frames after");
    logger.debug("on the wrist a start is whole in " + frames + " frames");
    view = null;

    Lib.Editor.begun(null);
    Test.assertMessage(!Lib.Editor.on, "a start with nothing said is no editor's");
    Lib.Editor.begun({:launchedFromGlance => true});
    Test.assertMessage(!Lib.Editor.on, "nor one from somewhere else");
    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Lib.Editor.on, "the editor says so when it starts the face");
    var whole = new InscriptionView();
    whole.onLayout(dc);
    whole.onUpdate(dc);
    Test.assertMessage(whole.legendShown(), "in the editor the first frame has the legend whole");
    for (var slot = 1; slot <= 5; slot++) {
        Test.assertMessage(whole.slotRoom(slot) != null, "and reading " + slot + " on it");
    }
    Application.Properties.setValue("Style", 2);      // another typeface, as the editor's event has the face read it
    whole.reloadSettings();
    whole.onUpdate(dc);
    Test.assertMessage(whole.legendShown(), "a typeface chosen: whole in the one frame after");
    Application.Properties.setValue("DataColor", 3);
    whole.reloadSettings();
    whole.onUpdate(dc);
    Test.assertMessage(whole.legendShown(), "a colour chosen: whole in the one frame after");

    // a face the editor did not start learns of it from the first thing asked
    Lib.Editor.woke();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    Application.Properties.setValue("DataColor", 0);
    whole.reloadSettings();
    whole.onUpdate(dc);
    logger.debug("on the wrist a colour chosen is " + (whole.legendShown() ? "whole in one frame (no room for the kept legend)" : "set over the frames after"));
    var delegate = new InscriptionDelegate(whole);
    delegate.onWatchFaceConfigEdited({:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false}
                                     as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean});
    Test.assertMessage(Lib.Editor.on, "the editor's event says the editor has the face");
    whole.onUpdate(dc);
    Test.assertMessage(whole.legendShown(), "and the next frame is the face whole");
    whole.onExitSleep();
    Test.assertMessage(!Lib.Editor.on, "until the next wake");

    Application.Properties.setValue("Style", 0);
    Application.Storage.deleteValue(Lib.Whose.SOURCE);
    EditorTest.put(slots, list);
    return true;
}

// A typeface or a colour chosen in the editor shows as it is chosen (a
// fēnix 8, 2026-12-31: "When I click to choose the color, I expect to see
// how the color has changed"). They are the wearer's own look's: high
// visibility, low light and the day's persona draw their own in their
// place, so with one of those on, the wearer's own look goes on when the
// editor moves a typeface or a colour. An event that moves none leaves the
// look as it is, the editor's first, sent as its pages open, too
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
    var slots = Lib.Editor.held(null, 5);                  // the event has the editor told: put back as found
    var list = EditorTest.list(null, 5);
    var style = config.styleId;
    var data = config.complicationColor;
    var colour = (data != null) ? data.color : null;
    var made = EditorTest.drawn();
    var view = made[0];
    var dc = made[1];
    var delegate = new InscriptionDelegate(view);
    var event = {:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false}
                as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    var defaults = [Complications.COMPLICATION_TYPE_CURRENT_WEATHER] as Array<Complications.Type>;

    Lib.Look.take(Lib.Look.BRIGHT);                   // a hold: high visibility, in its own typeface and colours
    view.reloadSettings();
    delegate.onWatchFaceConfigEdited(event);          // the editor's first, a style's even: nothing moved
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "the editor's first event leaves the look as it is");
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "and so does the next that moves nothing");

    var want = (style != null && style == 1) ? 2 : 1;
    config.styleId = want;
    WatchFaceConfig.setSettings(null, config);
    var now = WatchFaceConfig.getSettings(null);
    if (now == null || now.styleId != want) {
        logger.debug("the editor's settings can't be set here");
    } else {
        delegate.onWatchFaceConfigEdited(event);      // another typeface, chosen in the editor
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a typeface chosen in the editor: the wearer's own look is on, so it shows");
        Test.assertEqualMessage(Lib.Config.read(4, defaults)[0], want, "and the typeface is the face's");
        view.onUpdate(dc);
        Test.assertMessage(view.legendShown(), "whole in the one frame the editor gives");

        Lib.Look.take(Lib.Look.DAILY);                // the day's persona, and a data colour
        view.reloadSettings();
        delegate.onWatchFaceConfigEdited(event);
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.DAILY, "nothing moved since: the look picked after stays");
        var ice = (colour != null && colour == 0xCFE6FF) ? 0xE6CFA0 : 0xCFE6FF;
        var picked = now.complicationColor;
        if (picked == null) {
            picked = new WatchFaceConfig.Color();
        }
        picked.color = ice;
        now.complicationColor = picked;
        WatchFaceConfig.setSettings(null, now);
        delegate.onWatchFaceConfigEdited(event);
        Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a colour chosen in the editor: the wearer's own look again");
        Test.assertEqualMessage(Lib.Config.read(4, defaults)[2], ice, "in that colour");
        view.onUpdate(dc);
        Test.assertMessage(view.legendShown(), "whole in its one frame too");
        logger.debug("a typeface and a colour chosen in the editor with another look on: each shown in the wearer's own look");
    }

    // as it was found
    now = WatchFaceConfig.getSettings(null);
    if (now != null) {
        now.styleId = style;
        var back = now.complicationColor;
        if (back != null && data != null) {
            back.color = colour;
            now.complicationColor = back;
        } else {
            now.complicationColor = data;
        }
        WatchFaceConfig.setSettings(null, now);
    }
    Lib.Editor.woke();
    Application.Storage.deleteValue(Lib.Look.KEY);
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Properties.setValue("Look", Lib.Look.YOURS);
    EditorTest.put(slots, list);
    return true;
}

// The editor's page of readings names the reading in each place (a fēnix 8,
// 2026-12-31: "as I choose different complications, it should show which one
// is present. It always says "battery""). As on the watch: every slot of the
// editor's the battery, the face showing the phone's list. A start of the
// face's own writes nothing; the face tells the editor what it shows when it
// first dims, and no reading changes hands by it: what the editor then
// holds is noted as what the face last saw of it, so an event of the
// editor's that moves nothing takes none of the places the telling wrote; a
// reading then chosen in the editor is that one place's; one moved on the
// phone is told in its turn, and that one place is not taken at the
// editor's next event either; and a start the editor began tells it at once
(:test)
function testEditorIsToldWhatIsShown(logger as Logger) as Boolean {
    var app = Application.getApp() as InscriptionApp;
    if (!(Application has :WatchFaceConfig)) {
        var plain = new InscriptionView();
        Lib.Whose.untold = true;
        plain.onEnterSleep();                         // nothing to tell, and nothing goes wrong
        Test.assertMessage(!Lib.Whose.untold, "a watch with no editor is not asked again");
        Lib.Whose.untold = true;
        logger.debug("no watch face editor here");
        return true;
    }
    var battery = Complications.COMPLICATION_TYPE_BATTERY as Number;
    var calories = Complications.COMPLICATION_TYPE_CALORIES as Number;
    var floors = Complications.COMPLICATION_TYPE_FLOORS_CLIMBED as Number;
    var was = Lib.Editor.held(null, 5);
    var list = EditorTest.list(null, 5);
    if (was == null || !EditorTest.set([battery, battery, battery, battery, battery])) {
        logger.debug("the editor's readings can't be set here: " + was);
        return true;
    }
    Lib.Editor.forget("Told");
    Application.Storage.setValue(Lib.Whose.SOURCE, Lib.Whose.PHONE);   // the phone's list was the last used
    Lib.Whose.untold = true;
    app.onStart(null);
    var made = app.getInitialView() as Array;         // a start of the face's own
    var view = made[0] as InscriptionView;
    var delegate = made[1] as InscriptionDelegate;
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    view.onLayout(dc);
    view.onUpdate(dc);
    var shown = view.shows();
    Test.assertMessage(shown.indexOf(battery) < 0, "the face shows the phone's list, not the editor's battery: " + shown);
    Test.assertEqualMessage(EditorTest.hands(5), "PPPPP", "each reading the phone's");
    Test.assertMessage(EditorTest.same(Lib.Editor.held(null, 5), [battery, battery, battery, battery, battery]) && Lib.Whose.untold,
                       "a start of the face's own leaves the editor for later");

    view.onEnterSleep();                              // the first time it dims since its start
    Test.assertMessage(!Lib.Whose.untold, "the editor is told as the face first dims");
    var now = Lib.Editor.held(null, 5) as Array<Number>;
    Test.assertMessage(EditorTest.same(now, shown), "the editor names the reading in each place: " + now + " for " + shown);
    Test.assertMessage(EditorTest.same(EditorTest.words(5), now), "what the editor holds is what the face last saw of it: " + EditorTest.words(5));
    view.reloadSettings();
    Test.assertMessage(EditorTest.same(view.shows(), shown), "the face shows what it did");

    var event = {:type => WatchUi.WATCH_FACE_CONFIG_TYPE_COMPLICATION, :committed => true}
                as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    delegate.onWatchFaceConfigEdited(event);          // an event of the editor's with nothing moved
    Test.assertEqualMessage(EditorTest.hands(5), "PPPPP", "the places the telling wrote are not taken for choices at the editor's next event, which moves nothing");
    Test.assertMessage(EditorTest.same(EditorTest.words(5), now), "and what the face saw of the editor stands: " + EditorTest.words(5));
    Test.assertMessage(EditorTest.same(view.shows(), shown), "and the face shows what it did");

    Test.assertMessage(EditorTest.set([now[0], calories, now[2], now[3], now[4]]), "the editor has the choice");
    delegate.onWatchFaceConfigEdited(event);          // the second reading, chosen in the editor
    Test.assertMessage(EditorTest.same(view.shows(), [shown[0], calories, shown[2], shown[3], shown[4]]),
                       "a reading chosen in the editor is shown, the others as they were: " + view.shows());
    Test.assertEqualMessage(EditorTest.hands(5), "PEPPP", "only that place is the editor's");

    Application.Properties.setValue("Reading3", floors);   // the third, moved in the phone app
    app.onSettingsChanged();
    now = Lib.Editor.held(null, 5) as Array<Number>;
    Test.assertMessage(EditorTest.same(view.shows(), [shown[0], calories, floors, shown[3], shown[4]]), "the face shows the reading the phone chose: " + view.shows());
    Test.assertMessage(EditorTest.same(now, [shown[0], calories, floors, shown[3], shown[4]]), "the editor names it, and keeps the one chosen there: " + now);
    // the telling wrote one place, which is what a choice made in the editor looks like: at the
    // editor's next event, with nothing moved there, that place must not be taken for one (it is
    // when the telling doesn't note what the editor then holds)
    Test.assertMessage(EditorTest.same(EditorTest.words(5), now), "what the editor holds after the telling is what the face last saw of it: " + EditorTest.words(5));
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(EditorTest.hands(5), "PEPPP", "the one place the telling wrote is not taken for a choice at the editor's next event");
    Test.assertMessage(EditorTest.same(Lib.Editor.held(null, 5), EditorTest.words(5)), "and what the face saw of the editor is what it holds: " + EditorTest.words(5));
    Test.assertMessage(EditorTest.same(view.shows(), [shown[0], calories, floors, shown[3], shown[4]]), "and the face shows what it did");

    Test.assertMessage(EditorTest.set([battery, calories, battery, battery, battery]), "the editor's slots as a watch has them unset");
    Lib.Whose.untold = true;
    app.onStart({:launchedFromWatchFaceSettingsEditor => false});
    app.getInitialView();                             // a start of the face's own: nothing is written in it
    Test.assertMessage(EditorTest.same(Lib.Editor.held(null, 5), [battery, calories, battery, battery, battery]) && Lib.Whose.untold,
                       "the face's own start leaves the editor for later");
    app.onStart({:launchedFromWatchFaceSettingsEditor => true});
    made = app.getInitialView() as Array;             // the editor's
    now = Lib.Editor.held(null, 5) as Array<Number>;
    Test.assertMessage(EditorTest.same(now, [shown[0], calories, floors, shown[3], shown[4]]), "the editor's own start tells it at once: " + now);
    Test.assertMessage(EditorTest.same((made[0] as InscriptionView).shows(), now), "what the face shows");
    Test.assertMessage(!Lib.Whose.untold, "and it is told");
    Test.assertMessage(EditorTest.same(EditorTest.words(5), now), "what it holds then is what the face last saw of it: " + EditorTest.words(5));
    (made[1] as InscriptionDelegate).onWatchFaceConfigEdited(event);   // the editor's first event, nothing moved
    Test.assertEqualMessage(EditorTest.hands(5), "PEPPP", "and its first event takes nothing");
    logger.debug("the editor was told " + shown + " over five batteries, then " + now + "; whose each is: " + EditorTest.hands(5));
    EditorTest.put(was, list);
    logger.debug("the editor's readings as found: " + EditorTest.same(Lib.Editor.held(null, 5), was));
    return true;
}

// A watch whose editor doesn't keep what it is told is not written at every
// start: the same readings are asked once, and again when they change
(:test)
function testEditorNotToldTwice(logger as Logger) as Boolean {
    if (!(Application has :WatchFaceConfig)) {
        logger.debug("no watch face editor here");
        return true;
    }
    var battery = Complications.COMPLICATION_TYPE_BATTERY as Number;
    var calories = Complications.COMPLICATION_TYPE_CALORIES as Number;
    var was = Lib.Editor.held(null, 5);
    var list = EditorTest.list(null, 5);
    if (was == null || !EditorTest.set([battery, battery, battery, battery, battery])) {
        logger.debug("the editor's readings can't be set here: " + was);
        return true;
    }
    Application.Storage.setValue(Lib.Whose.SOURCE, Lib.Whose.PHONE);
    var view = new InscriptionView();
    var shown = view.shows();
    Application.Storage.setValue("Told0", shown as Array<Application.Storage.ValueType>);   // as a write the watch didn't keep leaves it
    view.tell();
    Test.assertMessage(EditorTest.same(Lib.Editor.held(null, 5), [battery, battery, battery, battery, battery]), "the same readings are not asked again");
    view.reloadSettings();
    Test.assertMessage(EditorTest.same(view.shows(), shown), "and the face shows what it did");
    Application.Properties.setValue("Reading1", calories);   // the readings change
    view.reloadSettings();
    view.tell();
    Test.assertMessage(EditorTest.same(Lib.Editor.held(null, 5), view.shows()), "readings that differ are asked: " + view.shows());
    Test.assertMessage(Application.Storage.getValue("Told0") == null, "kept this time: the note goes");
    Test.assertMessage(EditorTest.same(Lib.Editor.held(null, 5), EditorTest.words(5)), "what the editor holds is what the face last saw of it: " + EditorTest.words(5));
    var event = {:type => WatchUi.WATCH_FACE_CONFIG_TYPE_COMPLICATION, :committed => true}
                as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    (new InscriptionDelegate(view)).onWatchFaceConfigEdited(event);   // an event of the editor's with nothing moved
    Test.assertEqualMessage(EditorTest.hands(5), "PPPPP", "so the places the telling wrote are not taken for choices at its next event");
    EditorTest.put(was, list);
    return true;
}
