import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Test;
import Toybox.WatchUi;

// The readings can be changed in the watch face editor: it is given a mark
// for each of the three (Lib.Mark), the reading's room, where a tap picks
// that reading. Before, nothing on the face was marked while a reading was
// being changed.

// Every reading has a room for the editor's mark: on the screen, of a size
// to see, a tap in its middle picking that reading, apart from the others',
// and its outline drawn without a fault
(:test)
function testEditorMarksEveryReading(logger as Logger) as Boolean {
    var dc = FathomTest.screen();
    var w = dc.getWidth();
    var view = new FathomView();
    view.onLayout(dc);
    var rooms = [] as Array<Array<Number> >;
    for (var slot = 1; slot <= Lib.Readings.SLOTS; slot++) {
        var b = Lib.Readings.room(slot);
        Test.assertMessage(b[2] > w / 8 && b[3] >= w / 20, "reading " + slot + " has a mark of a size to see: " + b);
        Test.assertMessage(b[0] >= 0 && b[1] >= 0 && b[0] + b[2] <= w && b[1] + b[3] <= w, "on the screen: " + b);
        var hit = Lib.Readings.slotAt(b[0] + b[2] / 2, b[1] + b[3] / 2);
        Test.assertMessage(hit != null && hit == slot, "a tap in the mark picks reading " + slot + ": " + hit);
        (new Lib.Mark.Outline(b)).draw(dc);
        rooms.add(b);
    }
    for (var i = 0; i < rooms.size(); i++) {
        for (var j = i + 1; j < rooms.size(); j++) {
            var a = rooms[i];
            var b = rooms[j];
            var apart = a[0] + a[2] <= b[0] || b[0] + b[2] <= a[0] || a[1] + a[3] <= b[1] || b[1] + b[3] <= a[1];
            Test.assertMessage(apart, "the marks of readings " + (i + 1) + " and " + (j + 1) + " are apart");
        }
    }
    view.release();
    return true;
}

// What the delegate hands the editor: something for each of the three, and
// nothing for a reading the face has not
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
    var view = new FathomView();
    view.onLayout(FathomTest.screen());
    var delegate = new FathomDelegate(view);
    var given = 0;
    for (var i = 0; i < refs.size(); i++) {
        var slot = refs[i].uniqueIdentifier;
        var mark = delegate.getComplicationDrawable(refs[i]);
        if (slot != null && slot >= 1 && slot <= Lib.Readings.SLOTS) {
            Test.assertMessage(mark != null, "the editor is given a mark for reading " + slot);
            given++;
        } else {
            Test.assertMessage(mark == null, "and none for a reading the face has not");
        }
    }
    Test.assertEqualMessage(given, Lib.Readings.SLOTS, "one for each of the three");
    logger.debug("the editor was given " + given + " marks, as "
                 + ((WatchUi has :ComplicationDrawableRef) ? "a drawable with its box" : "a drawable"));
    view.release();
    return true;
}

// The face as the editor's tests have it, and its settings as it comes
(:test)
module EditorTest {

    const SAMPLES = [["1240", "FT", null, null, 0], ["72", "", 0.32, null, 0], ["16:48", "", 0.62, null, -1]];

    // The face at 10:37 on the sample day, awake, laid out
    function view(dc as Dc) as FathomView {
        var v = new FathomView();
        v.onLayout(dc);
        v.setAwake(true);
        v.setMoment(FathomTest.DEC15 + 38220, FathomTest.DEC15, -18000, 39.1, -77.6, true, true);
        return v;
    }

    function event(type as WatchUi.WatchFaceConfigType) as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean} {
        return {:type => type, :committed => true} as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    }

    // The settings as the face comes: the look, the colours and the readings, and nothing recorded of either side
    function clean() as Void {
        var keys = [Lib.Look.KEY, Lib.Look.SEEN, Lib.Picks.ED_SEEN, Lib.Picks.PH_SEEN, Lib.Picks.TAKE,
                    Sets.ED_SEEN, Sets.PH_SEEN, Sets.TAKE] as Array<String>;
        for (var i = 0; i < keys.size(); i++) {
            Application.Storage.deleteValue(keys[i]);
        }
        Application.Properties.setValue("Look", 0);
        Application.Properties.setValue(Sets.KEY, 0);
        Application.Properties.setValue(Sets.TIME_KEY, 0);
        for (var n = 0; n < 3; n++) {
            Application.Properties.setValue("Reading" + (n + 1), ReadingChoices.DEFAULTS[n]);
        }
    }
}

// In the watch's own face editor a frame comes only when the wearer does
// something there, and one the face asks for does not (a fēnix 8,
// 2026-12-31). The face draws all of itself in every frame but for the
// readings' row, which a start leaves out of its first frame and draws in
// the one it asks for after. So in a start the editor began the first frame
// has the row; on the wrist a start is as it was
(:test)
function testEditorFrameIsWhole(logger as Logger) as Boolean {
    var app = Application.getApp() as FathomApp;
    var dc = FathomTest.screen();
    Lib.Readings.fix([15, 18, 13] as Array<Number>, EditorTest.SAMPLES as Array<Lib.Slots.Reading>);
    app.onStart(null);
    Test.assertMessage(!Extras.byEditor, "a start with nothing said is no editor's");
    var view = EditorTest.view(dc);
    view.onUpdate(dc);
    Test.assertMessage(Lib.Readings.lefts[0] < 0 && Lib.Readings.lefts[1] < 0, "on the wrist a start's first frame leaves the readings' row for the next");
    view.onUpdate(dc);
    Test.assertMessage(Lib.Readings.lefts[0] >= 0 && Lib.Readings.lefts[1] >= 0, "which has it");
    view.release();

    app.onStart({:launchedFromGlance => true});
    Test.assertMessage(!Extras.byEditor, "nor is a start from somewhere else");
    app.onStart({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Extras.byEditor, "the editor says so when it starts the face");
    var whole = EditorTest.view(dc);
    whole.onUpdate(dc);
    var row = Lib.Readings.lefts[0] >= 0 && Lib.Readings.lefts[1] >= 0;
    var count = Lib.Readings.forms[Lib.Readings.LINE] == Lib.Readings.OWN;
    whole.release();
    app.onStart(null);
    EditorTest.clean();
    Extras.reload();
    Test.assertMessage(row, "in the editor a start's first frame has the readings' row: nothing is left for a frame after");
    Test.assertMessage(count, "and the Sun's count");
    return true;
}

// A set or a time colour chosen in the editor shows as it is chosen: with a
// look on that draws its own in its place (the day's set; high visibility's
// and low light's colours, the time's too), the wearer's own look goes on.
// An event that moves neither leaves the look as it is, the editor's first,
// as its pages open, too; and so does a time colour chosen with the daily
// look on, which draws it. (A choice is made here as the face sees one: the
// editor saying another thing than it was last seen to say.)
(:test)
function testEditorChoiceShowsOverALook(logger as Logger) as Boolean {
    EditorTest.clean();
    var ed = Sets.editor();
    if (ed[0] < 0) {
        logger.debug("no watch face editor on this watch");
        return true;
    }
    var dc = FathomTest.screen();
    var view = EditorTest.view(dc);
    var delegate = new FathomDelegate(view);
    var event = EditorTest.event(WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE);
    var sets = Sets.all().size();
    var bad = [] as Array<String>;      // read before the look is put back, asserted after (the simulator keeps the look)

    delegate.onWatchFaceConfigEdited(event);          // the editor's first, as its pages open: nothing chosen
    Lib.Look.take(Lib.Look.BRIGHT);                   // a hold: high visibility, whose colours are its own
    delegate.onWatchFaceConfigEdited(event);
    if (Lib.Look.mode() != Lib.Look.BRIGHT) {
        bad.add("an event that moves nothing leaves the look as it is");
    }
    Application.Storage.setValue(Sets.ED_SEEN, [(ed[0] + 1) % sets, ed[1]] as Array<Application.Storage.ValueType>);
    delegate.onWatchFaceConfigEdited(event);          // a set chosen in the editor
    if (Lib.Look.mode() != Lib.Look.YOURS) {
        bad.add("a set chosen with high visibility on puts the wearer's own look on");
    }
    if (Sets.chosen(sets) != ed[0]) {
        bad.add("and the set chosen is the face's");
    }
    Lib.Look.take(Lib.Look.DAILY);                    // the day's set, whatever is chosen
    Application.Storage.setValue(Sets.ED_SEEN, [(ed[0] + 1) % sets, ed[1]] as Array<Application.Storage.ValueType>);
    delegate.onWatchFaceConfigEdited(event);
    if (Lib.Look.mode() != Lib.Look.YOURS) {
        bad.add("a set chosen with the daily look on puts the wearer's own look on");
    }
    if (ed[1] >= 0) {
        var other = [ed[0], (ed[1] + 1) % (Land.TIME_COLOURS.size() + 1)] as Array<Application.Storage.ValueType>;
        Lib.Look.take(Lib.Look.DAILY);                // which draws the time in the colour chosen
        Application.Storage.setValue(Sets.ED_SEEN, other);
        delegate.onWatchFaceConfigEdited(event);      // a time colour chosen in the editor
        if (Lib.Look.mode() != Lib.Look.DAILY) {
            bad.add("a time colour chosen with the daily look on leaves it on: it draws it");
        }
        Lib.Look.take(Lib.Look.LOW);                  // low light: the time is its own
        Application.Storage.setValue(Sets.ED_SEEN, other);
        delegate.onWatchFaceConfigEdited(event);
        if (Lib.Look.mode() != Lib.Look.YOURS) {
            bad.add("a time colour chosen with low light on puts the wearer's own look on");
        }
        if (Sets.timeChosen() != ed[1]) {
            bad.add("and the time colour chosen is the face's");
        }
    } else {
        logger.debug("the editor has no time colour here");
    }
    logger.debug("the editor here says style " + ed[0] + ", time colour " + ed[1]);
    view.release();
    EditorTest.clean();
    Extras.reload();
    Test.assertMessage(Lib.Look.mode() == Lib.Look.YOURS, "the look put back to your set");
    Test.assertMessage(bad.size() == 0, "failed: " + bad.toString());
    return true;
}
