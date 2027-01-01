import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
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
    var dc = RidgeTest.screen();
    var w = dc.getWidth();
    var view = new RidgeView();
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
    var view = new RidgeView();
    view.onLayout(RidgeTest.screen());
    var delegate = new RidgeDelegate(view);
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

// In the watch's own face editor a frame comes only when the wearer does
// something there, and one the face asks for does not (a fēnix 8,
// 2026-12-31). So the editor's first frame is the face whole: the day's
// climb read, the mountain laid of it, the day's arc made and the readings
// in their row; and so is the one frame after a choice. On the wrist a
// start is as it was, a piece of that an update and the row in the frame
// after the first. The face knows the editor from the start it makes and
// from what it asks of the delegate, until the next wake
(:test)
function testEditorFrameIsWhole(logger as Logger) as Boolean {
    var dc = RidgeTest.screen();
    var d = RidgeTest.DEC15;
    Lib.Readings.fix([15, 18, RidgeProTest.SUN] as Array<Number>, RidgeProTest.samples());

    var app = Application.getApp() as RidgeApp;
    app.onStart(null);
    Test.assertMessage(!Extras.byEditor, "a start with nothing said is no editor's");
    var view = RidgeProTest.view(dc);
    view.setMoment(d + 38220, d, RidgeTest.ZONE, RidgeTest.LAT, RidgeTest.LON, true, true);
    view.onUpdate(dc);
    Test.assertMessage(view.busy(), "on the wrist a start's first frame leaves the climb for the frames after");
    Test.assertMessage(Lib.Readings.lefts[0] < 0 && Lib.Readings.lefts[1] < 0, "and the readings' row");
    view.onUpdate(dc);
    Test.assertMessage(view.busy(), "a piece of it an update");
    Test.assertMessage(Lib.Readings.lefts[0] >= 0 && Lib.Readings.lefts[1] >= 0, "the row in the second");
    view.release();
    view = null;

    app.onStart({:launchedFromGlance => true});
    Test.assertMessage(!Extras.byEditor, "nor is a start from somewhere else");
    app.onStart({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Extras.byEditor, "the editor says so when it starts the face");
    var whole = RidgeProTest.view(dc);
    whole.setMoment(d + 38220, d, RidgeTest.ZONE, RidgeTest.LAT, RidgeTest.LON, true, true);
    whole.onUpdate(dc);
    Test.assertMessage(!whole.busy(), "in the editor a start's first frame leaves nothing for a frame after");
    Test.assertEqualMessage(whole.arcPoints(), Scene.ARC + 1, "the day's arc is whole in it");
    Test.assertMessage(whole.here() != null && whole.peak() != null, "the mountain is the day's climb, its heights on it");
    Test.assertMessage(Lib.Readings.lefts[0] >= 0 && Lib.Readings.lefts[1] >= 0, "and the readings are in their row");

    // a choice: another day's climb to read, as when the quarter of an hour turns, and a set chosen
    whole.setClimb(RidgeTest.times(17), RidgeTest.metres(RidgeTest.FLAT));
    whole.setLook(Lib.Look.YOURS, 1, 0);
    whole.setMoment(d + 38280, d, RidgeTest.ZONE, RidgeTest.LAT, RidgeTest.LON, true, true);
    whole.onUpdate(dc);
    Test.assertMessage(!whole.busy(), "and so is the one frame after a choice");
    Test.assertMessage(whole.peak() == null, "the mountain laid again in it: level ground has no high point");

    // a long day's history is read as far as a frame may go, and on at the next
    var feet = [] as Array<Number>;
    for (var i = 0; i < 1500; i++) {
        feet.add(1200 + (i % 50) * 4);
    }
    whole.setClimb(RidgeTest.times(1500), RidgeTest.metres(feet));
    whole.onUpdate(dc);
    Test.assertMessage(whole.busy(), "a history longer than a frame may read is not read in one");
    var frames = 1;
    for (; frames < 10 && whole.busy(); frames++) {
        whole.onUpdate(dc);
    }
    Test.assertMessage(!whole.busy() && frames <= 3, "but in the next two at most: " + frames);

    // a wake is the wrist again
    whole.onExitSleep();
    Test.assertMessage(!Extras.byEditor, "a wake is the wrist again");
    whole.setClimb(RidgeTest.times(17), RidgeTest.metres(RidgeTest.CLIMB));
    whole.setMoment(d + 38340, d, RidgeTest.ZONE, RidgeTest.LAT, RidgeTest.LON, true, true);
    whole.onUpdate(dc);
    Test.assertMessage(whole.busy(), "and its work is spread again");

    // a face the editor did not start learns of it from the first thing it asks
    var delegate = new RidgeDelegate(whole);
    delegate.onWatchFaceConfigEdited({:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false}
                                     as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean});
    Test.assertMessage(Extras.byEditor, "the editor's event says the editor has the face");
    whole.setLook(Lib.Look.YOURS, 0, 0);
    whole.onUpdate(dc);
    var left = whole.busy();
    whole.release();
    Application.Storage.deleteValue(Sets.TAKE);
    Application.Storage.deleteValue(Sets.ED_SEEN);
    Application.Storage.deleteValue(Sets.PH_SEEN);
    Extras.byEditor = false;
    SettingsQa.clean();
    Extras.reload();
    Test.assertMessage(!left, "and the next frame is the face whole");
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
    SettingsQa.clean();
    var clear = [Sets.ED_SEEN, Sets.PH_SEEN, Sets.TAKE] as Array<String>;
    for (var i = 0; i < clear.size(); i++) {
        Application.Storage.deleteValue(clear[i]);
    }
    var ed = Sets.editor();
    if (ed[0] < 0) {
        logger.debug("no watch face editor on this watch");
        return true;
    }
    var dc = RidgeTest.screen();
    var view = RidgeProTest.view(dc);
    var delegate = new RidgeDelegate(view);
    var sets = Sets.all();
    var event = {:type => WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE, :committed => false}
                as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    var bad = [] as Array<String>;      // read before the look is put back, asserted after (the simulator keeps the look)

    delegate.onWatchFaceConfigEdited(event);          // the editor's first, as its pages open: nothing chosen
    Lib.Look.take(Lib.Look.BRIGHT);                   // a hold: high visibility, whose colours are its own
    delegate.onWatchFaceConfigEdited(event);
    if (Lib.Look.mode() != Lib.Look.BRIGHT) {
        bad.add("an event that moves nothing leaves the look as it is");
    }
    Application.Storage.setValue(Sets.ED_SEEN, [(ed[0] + 1) % sets.size(), ed[1]] as Array<Application.Storage.ValueType>);
    delegate.onWatchFaceConfigEdited(event);          // a set chosen in the editor
    if (Lib.Look.mode() != Lib.Look.YOURS) {
        bad.add("a set chosen with high visibility on puts the wearer's own look on");
    }
    if (ed[0] < sets.size() && view.colours[Sets.DEEP] != sets[ed[0]][Sets.DEEP]) {
        bad.add("and the set chosen is the one drawn");
    }
    Lib.Look.take(Lib.Look.DAILY);                    // the day's set, whatever is chosen
    Application.Storage.setValue(Sets.ED_SEEN, [(ed[0] + 1) % sets.size(), ed[1]] as Array<Application.Storage.ValueType>);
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
        if (ed[1] >= 1 && view.colours[Sets.TIME] != Land.TIME_COLOURS[ed[1] - 1]) {
            bad.add("and the time is in the colour chosen");
        }
        Lib.Look.take(Lib.Look.LOW);                  // low light: the time is its cream
        Application.Storage.setValue(Sets.ED_SEEN, other);
        delegate.onWatchFaceConfigEdited(event);
        if (Lib.Look.mode() != Lib.Look.YOURS) {
            bad.add("a time colour chosen with low light on puts the wearer's own look on");
        }
        if (ed[1] >= 1 && view.colours[Sets.TIME] != Land.TIME_COLOURS[ed[1] - 1]) {
            bad.add("the time in that colour");
        }
    } else {
        logger.debug("the editor has no time colour here");
    }
    logger.debug("the editor here says style " + ed[0] + ", time colour " + ed[1]);
    Extras.byEditor = false;
    view.release();
    for (var i = 0; i < clear.size(); i++) {
        Application.Storage.deleteValue(clear[i]);
    }
    SettingsQa.clean();
    Extras.reload();
    Test.assertMessage(Lib.Look.mode() == Lib.Look.YOURS, "the look put back to your set");
    Test.assertMessage(bad.size() == 0, "failed: " + bad.toString());
    return true;
}
