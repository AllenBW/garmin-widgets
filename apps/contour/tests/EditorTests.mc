import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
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
    var dc = ContourTest.screen();
    var w = dc.getWidth();
    var view = new ContourView();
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
    var view = new ContourView();
    view.onLayout(ContourTest.screen());
    var delegate = new ContourDelegate(view);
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

// The editor's three readings, set and read as its page of readings has
// them, and the face's settings as it comes
(:test)
module EditorTest {

    const KEY = "RdTold";            // the face's name in Storage for what it told the editor (Extras.tell)
    const SAMPLES = [["1240", "FT", null, null, 0], ["72", "", 0.32, null, 0], ["16:48", "", 0.62, null, -1]];

    // The face at 10:37 on the sample day, awake, laid out
    function view(dc as Dc) as ContourView {
        var v = new ContourView();
        v.onLayout(dc);
        v.setAwake(true);
        ContourTest.at(v, 10, 37);
        return v;
    }

    // An event of the editor's, naming the configuration the tests have named where they have
    function event(type as WatchUi.WatchFaceConfigType) as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean} {
        var options = {:type => type, :committed => true} as Dictionary;
        var id = Lib.Picks.named;
        if (id != null) {
            options[:configId] = id;
        }
        return options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    }

    // The settings as the face comes: the look, the colours and the readings, and nothing recorded of either side
    function clean() as Void {
        var keys = [Lib.Look.KEY, Lib.Look.SEEN, Lib.Picks.ED_SEEN, Lib.Picks.PH_SEEN, Lib.Picks.TAKE,
                    Theme.ED_SEEN, Theme.PH_SEEN, Theme.TAKE] as Array<String>;
        for (var i = 0; i < keys.size(); i++) {
            Application.Storage.deleteValue(keys[i]);
        }
        Application.Properties.setValue("Look", 0);
        Application.Properties.setValue(Theme.KEY, 4);
        Application.Properties.setValue(Theme.TIME_KEY, 0);
        for (var n = 0; n < 3; n++) {
            Application.Properties.setValue("Reading" + (n + 1), ReadingChoices.DEFAULTS[n]);
        }
    }

    // As the phone app does: write the property, then onSettingsChanged
    function phone(key as String, value as Number) as Void {
        Application.Properties.setValue(key, value);
        Application.getApp().onSettingsChanged();
    }

    // What the editor's three slots hold, as the face reads them: in the
    // configuration named, else the one in use
    function held() as Array<Number>? {
        return Lib.Editor.held(Lib.Picks.named, Lib.Picks.COUNT);
    }

    // Set to these types (-1: the place empty), in that configuration;
    // false where the watch's editor can't be set so
    function set(types as Array<Number>) as Boolean {
        var id = Lib.Picks.named;
        var config = (id != null) ? WatchFaceConfig.getSettings(id) : null;
        if (config == null) {
            id = null;
            config = WatchFaceConfig.getSettings(null);
        }
        var refs = (config != null) ? config.complicationSettings : null;
        if (config == null || refs == null || refs.size() < Lib.Picks.COUNT) {
            return false;
        }
        for (var i = 0; i < refs.size(); i++) {
            var slot = refs[i].uniqueIdentifier;
            if (slot != null && slot >= 1 && slot <= Lib.Picks.COUNT) {
                var t = types[slot - 1];
                refs[i].complicationId = (t < 0) ? null : new Complications.Id(t as Complications.Type);
            }
        }
        WatchFaceConfig.setSettings(id, config);
        return same(held(), types);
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

    // Every place the battery, as the watch has an editor's slots that were
    // never set there, whatever the face shows
    function batteries() as Array<Number> {
        var b = Complications.COMPLICATION_TYPE_BATTERY as Number;
        return [b, b, b] as Array<Number>;
    }

    // What the face shows in its three places, as types (-1: nothing)
    function shown() as Array<Number> {
        var out = [] as Array<Number>;
        for (var n = 0; n < Lib.Picks.COUNT; n++) {
            var id = Lib.Readings.ids[n];
            out.add((id != null) ? (id.getType() as Number) : -1);
        }
        return out;
    }

    // How many places are the editor's
    function takes() as Number {
        var take = Lib.Picks.takes();
        var count = 0;
        for (var n = 0; n < take.size(); n++) {
            count += (take[n] != null) ? 1 : 0;
        }
        return count;
    }

    // The record of what the editor's slots were last seen to hold
    function seen() as Array<Number>? {
        return Application.Storage.getValue(Lib.Picks.ED_SEEN) as Array<Number>?;
    }

    // The editor every place the battery and the face as it comes, seen
    // once (both sides recorded, nothing told yet), in the configuration
    // `id` (null: the one in use): what the editor's slots were, to put
    // back, or null where they can't be set here
    function begin(id as WatchFaceConfig.Id?) as Array<Number>? {
        clean();
        Lib.Editor.forget(KEY);
        Lib.Editor.begun(null);
        Lib.Picks.named = id;
        var was = (Application has :WatchFaceConfig) ? held() : null;
        if (was == null || !set(batteries())) {
            Lib.Picks.named = null;
            return null;
        }
        Extras.reload();
        Extras.untold = true;
        return was;
    }

    // As a test found things
    function put(was as Array<Number>?) as Void {
        if (was != null) {
            set(was);
        }
        Lib.Editor.forget(KEY);
        Lib.Editor.begun(null);
        Lib.Picks.named = null;
        Extras.untold = true;
        clean();
        Extras.reload();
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
    var was = EditorTest.held();                      // (the editor's start tells it the readings: put back after)
    var dc = ContourTest.screen();
    Lib.Readings.fix([15, 18, 13] as Array<Number>, EditorTest.SAMPLES as Array<Lib.Slots.Reading>);
    Lib.Editor.begun(null);
    Test.assertMessage(!Lib.Editor.on, "a start with nothing said is no editor's");
    var view = EditorTest.view(dc);
    view.onUpdate(dc);
    Test.assertMessage(Lib.Readings.lefts[0] < 0 && Lib.Readings.lefts[1] < 0, "on the wrist a start's first frame leaves the readings' row for the next");
    view.onUpdate(dc);
    Test.assertMessage(Lib.Readings.lefts[0] >= 0 && Lib.Readings.lefts[1] >= 0, "which has it");
    view.release();

    Lib.Editor.begun({:launchedFromGlance => true});
    Test.assertMessage(!Lib.Editor.on, "nor is a start from somewhere else");
    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Lib.Editor.on, "the editor says so when it starts the face");
    var whole = EditorTest.view(dc);
    whole.onUpdate(dc);
    var row = Lib.Readings.lefts[0] >= 0 && Lib.Readings.lefts[1] >= 0;
    var count = Lib.Readings.forms[Lib.Readings.LINE] == Lib.Readings.OWN;
    whole.release();
    EditorTest.put(was);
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
    var ed = Theme.editor();
    if (ed[0] < 0) {
        logger.debug("no watch face editor on this watch");
        return true;
    }
    var dc = ContourTest.screen();
    var view = EditorTest.view(dc);
    var delegate = new ContourDelegate(view);
    var event = EditorTest.event(WatchUi.WATCH_FACE_CONFIG_TYPE_STYLE);
    var sets = Palettes.SETS;
    var bad = [] as Array<String>;      // read before the look is put back, asserted after (the simulator keeps the look)

    delegate.onWatchFaceConfigEdited(event);          // the editor's first, as its pages open: nothing chosen
    Lib.Look.take(Lib.Look.BRIGHT);                   // a hold: high visibility, whose colours are its own
    delegate.onWatchFaceConfigEdited(event);
    if (Lib.Look.mode() != Lib.Look.BRIGHT) {
        bad.add("an event that moves nothing leaves the look as it is");
    }
    Application.Storage.setValue(Theme.ED_SEEN, [(ed[0] + 1) % sets, ed[1]] as Array<Application.Storage.ValueType>);
    delegate.onWatchFaceConfigEdited(event);          // a set chosen in the editor
    if (Lib.Look.mode() != Lib.Look.YOURS) {
        bad.add("a set chosen with high visibility on puts the wearer's own look on");
    }
    if (Theme.chosen() != ed[0]) {
        bad.add("and the set chosen is the face's");
    }
    Lib.Look.take(Lib.Look.DAILY);                    // the day's set, whatever is chosen
    Application.Storage.setValue(Theme.ED_SEEN, [(ed[0] + 1) % sets, ed[1]] as Array<Application.Storage.ValueType>);
    delegate.onWatchFaceConfigEdited(event);
    if (Lib.Look.mode() != Lib.Look.YOURS) {
        bad.add("a set chosen with the daily look on puts the wearer's own look on");
    }
    if (ed[1] >= 0) {
        var other = [ed[0], (ed[1] + 1) % (Palettes.TIME_COLOURS.size() + 1)] as Array<Application.Storage.ValueType>;
        Lib.Look.take(Lib.Look.DAILY);                // which draws the time in the colour chosen
        Application.Storage.setValue(Theme.ED_SEEN, other);
        delegate.onWatchFaceConfigEdited(event);      // a time colour chosen in the editor
        if (Lib.Look.mode() != Lib.Look.DAILY) {
            bad.add("a time colour chosen with the daily look on leaves it on: it draws it");
        }
        Lib.Look.take(Lib.Look.LOW);                  // low light: the time is its own
        Application.Storage.setValue(Theme.ED_SEEN, other);
        delegate.onWatchFaceConfigEdited(event);
        if (Lib.Look.mode() != Lib.Look.YOURS) {
            bad.add("a time colour chosen with low light on puts the wearer's own look on");
        }
        if (Theme.timeChosen() != ed[1]) {
            bad.add("and the time colour chosen is the face's");
        }
    } else {
        logger.debug("the editor has no time colour here");
    }
    logger.debug("the editor here says style " + ed[0] + ", time colour " + ed[1]);
    view.release();
    EditorTest.put(EditorTest.held());
    Test.assertMessage(Lib.Look.mode() == Lib.Look.YOURS, "the look put back to your set");
    Test.assertMessage(bad.size() == 0, "failed: " + bad.toString());
    return true;
}

// The editor's page of readings names the reading in each place. As on the
// watch: every slot of the editor's the battery, the face showing the
// phone's list. The face tells the editor what it shows when it first
// sleeps, and not in its first frames. What the telling wrote is what a
// choice made in the editor looks like, so at the editor's next event, with
// nothing moved there, no place may be taken for one: after a telling of
// every place, and after one of a single place, the reading the phone
// moved. A reading chosen in the editor between the two is that one
// place's, and stays it
(:test)
function testEditorIsToldWhatIsShown(logger as Logger) as Boolean {
    var was = EditorTest.begin(null);
    if (was == null) {
        logger.debug("the editor's readings can't be set here");
        return true;
    }
    var battery = Complications.COMPLICATION_TYPE_BATTERY as Number;
    var calories = Complications.COMPLICATION_TYPE_CALORIES as Number;
    var floors = Complications.COMPLICATION_TYPE_FLOORS_CLIMBED as Number;
    var dc = ContourTest.screen();
    var view = EditorTest.view(dc);
    var delegate = new ContourDelegate(view);
    var event = EditorTest.event(WatchUi.WATCH_FACE_CONFIG_TYPE_COMPLICATION);
    var shown = EditorTest.shown();
    Test.assertMessage(shown[0] >= 0 && shown[0] != battery, "the face shows the phone's list, not the editor's battery: " + shown);
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(Extras.untold && EditorTest.same(EditorTest.held(), EditorTest.batteries()),
                       "a start of the face's own tells nothing in its frames");
    view.onEnterSleep();                              // the first time it sleeps since its start
    Test.assertMessage(!Extras.untold, "the editor is told as the face first sleeps");
    var now = EditorTest.held() as Array<Number>;
    var empty = 0;
    for (var n = 0; n < Lib.Picks.COUNT; n++) {
        if (shown[n] >= 0) {
            Test.assertEqualMessage(now[n], shown[n], "the editor names the reading in place " + (n + 1) + ": " + now);
        } else {
            empty += (now[n] < 0) ? 1 : 0;
        }
    }
    Test.assertMessage(EditorTest.same(EditorTest.seen(), now), "what the editor holds is what was last seen of it");

    delegate.onWatchFaceConfigEdited(event);          // an event of the editor's with nothing moved there
    Test.assertEqualMessage(EditorTest.takes(), 0, "the places the telling wrote are not taken for choices at the editor's next event");
    Test.assertMessage(EditorTest.same(EditorTest.shown(), shown), "and the face shows what it did");

    var pick = now.slice(0, null) as Array<Number>;
    pick[1] = calories;                               // the second reading, chosen in the editor
    Test.assertMessage(EditorTest.set(pick), "the editor has the choice");
    delegate.onWatchFaceConfigEdited(event);
    var after = EditorTest.shown();
    for (var n = 0; n < Lib.Picks.COUNT; n++) {
        Test.assertEqualMessage(after[n], (n == 1) ? calories : shown[n], "a reading chosen in the editor is shown, the other two as they were: " + (n + 1));
    }
    Test.assertEqualMessage(EditorTest.takes(), 1, "only that place is the editor's");
    Test.assertMessage(EditorTest.same(EditorTest.held(), pick), "and the editor holds what it did: nothing to tell it");

    EditorTest.phone("Reading3", floors);             // the third, moved in the phone app: the face tells that one place
    now = EditorTest.held() as Array<Number>;
    Test.assertEqualMessage(EditorTest.shown()[2], floors, "the phone's choice is shown");
    Test.assertEqualMessage(now[2], floors, "and the editor names it");
    Test.assertEqualMessage(now[1], calories, "and keeps the one chosen there");
    Test.assertEqualMessage(EditorTest.shown()[1], calories, "which the face still shows");
    Test.assertMessage(EditorTest.same(EditorTest.seen(), now), "what the editor holds after the telling is what was last seen of it");
    delegate.onWatchFaceConfigEdited(event);          // the editor's next event, nothing moved there
    Test.assertEqualMessage(EditorTest.takes(), 1, "the one place the telling wrote is not taken for a choice at the editor's next event");
    Test.assertEqualMessage(EditorTest.shown()[2], floors, "and the face shows the phone's reading there still");
    Test.assertMessage(EditorTest.same(EditorTest.seen(), EditorTest.held() as Array<Number>), "the record of what the editor holds is what it holds");
    logger.debug("the editor was told " + shown + " over three batteries and has " + now + "; empty places it kept empty: " + empty);
    view.release();
    EditorTest.put(was);
    return true;
}

// Another app's reading is the editor's to keep: its Id there is all there
// is of it, so the telling never empties its slot, whatever the face can
// find of it at this start (its app away, or being updated), and never
// gives one. No simulator has another app's reading to choose, so this
// asks the rule the telling writes by, slot by slot
(:test)
function testEditorKeepsAnotherAppsReading(logger as Logger) as Boolean {
    if (!(Toybox has :Complications)) {
        logger.debug("no readings to follow here");
        return true;
    }
    var other = new Complications.Id(0 as Complications.Type);
    var steps = new Complications.Id(Complications.COMPLICATION_TYPE_STEPS);
    var heart = new Complications.Id(Complications.COMPLICATION_TYPE_HEART_RATE);
    Test.assertEqualMessage(other.getType() as Number, 0, "another app's reading has no type of its own");
    // the second write, the empty places
    Test.assertMessage(!Lib.Editor.gives(null, other, true), "nothing shown, another app's reading in the editor: its slot is left as it is");
    Test.assertMessage(Lib.Editor.gives(null, steps, true), "nothing shown, one of the watch's own there: emptied");
    Test.assertMessage(!Lib.Editor.gives(null, null, true), "an empty slot is empty already");
    Test.assertMessage(!Lib.Editor.gives(steps, heart, true) && !Lib.Editor.gives(steps, other, true), "the second write gives no reading");
    // the first write, the places with a reading
    Test.assertMessage(Lib.Editor.gives(steps, heart, false) && Lib.Editor.gives(steps, null, false), "a reading shown is named where the editor names another, or none");
    Test.assertMessage(Lib.Editor.gives(steps, other, false), "over another app's too, where the face shows its own");
    Test.assertMessage(!Lib.Editor.gives(steps, new Complications.Id(Complications.COMPLICATION_TYPE_STEPS), false), "not what the editor names already");
    Test.assertMessage(!Lib.Editor.gives(other, steps, false) && !Lib.Editor.gives(other, null, false), "another app's reading is never given: it is the editor's already");
    Test.assertMessage(!Lib.Editor.gives(null, steps, false) && !Lib.Editor.gives(null, other, false), "the first write empties nothing");
    return true;
}

// A watch whose editor doesn't keep what it is told is not written at every
// start: the same three are asked once, and again when they change. And a
// face that is hidden before it has slept tells the editor then. (No
// simulator refuses a write, so the note such a write leaves is put there
// by hand.)
(:test)
function testEditorNotToldTwice(logger as Logger) as Boolean {
    var was = EditorTest.begin(null);
    if (was == null) {
        logger.debug("the editor's readings can't be set here");
        return true;
    }
    var battery = Complications.COMPLICATION_TYPE_BATTERY as Number;
    var calories = Complications.COMPLICATION_TYPE_CALORIES as Number;
    var shown = EditorTest.shown();
    var view = EditorTest.view(ContourTest.screen());
    Lib.Picks.store(EditorTest.KEY + "0", shown);     // as a write the watch didn't keep leaves it
    view.onHide();
    Test.assertMessage(!Extras.untold, "a face hidden before it has slept tells the editor then");
    var now = EditorTest.held() as Array<Number>;
    for (var n = 0; n < Lib.Picks.COUNT; n++) {
        if (shown[n] >= 0) {
            Test.assertEqualMessage(now[n], battery, "the same three are not asked again: " + (n + 1));
        }
    }
    EditorTest.phone("Reading1", calories);           // the three change
    now = EditorTest.held() as Array<Number>;
    var after = EditorTest.shown();
    Test.assertEqualMessage(after[0], calories, "the phone's choice is shown");
    for (var n = 0; n < Lib.Picks.COUNT; n++) {
        if (after[n] >= 0) {
            Test.assertEqualMessage(now[n], after[n], "three that differ are asked: " + (n + 1));
        }
    }
    Test.assertMessage(Application.Storage.getValue(EditorTest.KEY + "0") == null, "kept this time: the record goes");
    Extras.untold = false;
    EditorTest.set(EditorTest.batteries());
    view.onHide();
    view.onEnterSleep();
    Test.assertMessage(EditorTest.same(EditorTest.held(), EditorTest.batteries()), "told once a start: not at every sleep after");
    view.release();
    EditorTest.put(was);
    return true;
}

// A start names the configuration the face is shown with, and says when the
// editor began it: that configuration is the one read and told, and a start
// the editor began tells it at once, before its pages open. What was told
// then is not taken for choices at the event the editor sends as they open
(:test)
function testEditorStartTellsAtOnce(logger as Logger) as Boolean {
    var app = Application.getApp() as ContourApp;
    var ids = ((Application has :WatchFaceConfig) && (WatchFaceConfig has :getIds)) ? WatchFaceConfig.getIds() : null;
    var id = (ids != null && ids.size() > 0) ? ids[0] : null;
    var was = EditorTest.begin(id);
    if (was == null) {
        logger.debug("the editor's readings can't be set here");
        return true;
    }
    var dc = ContourTest.screen();
    var shown = EditorTest.shown();
    var state = {} as Dictionary;
    if (id != null) {
        state[:configId] = id;
    }
    Lib.Picks.named = null;
    app.onStart(state);                               // a start of the face's own
    Test.assertMessage(!Lib.Editor.on, "a start that does not say so is not the editor's");
    var named = Lib.Picks.named;
    Test.assertMessage((id == null) ? (named == null) : (named != null && named.equals(id)), "the configuration a start names is the one read and told");
    var own = EditorTest.view(dc);                    // nothing is written in it
    Test.assertMessage(EditorTest.same(EditorTest.held(), EditorTest.batteries()), "the face's own start leaves the editor for later");
    Test.assertMessage(Extras.untold, "still to be told");
    own.release();

    state[:launchedFromWatchFaceSettingsEditor] = true;
    app.onStart(state);                               // the editor's
    Test.assertMessage(Lib.Editor.on, "the editor says so when it starts the face");
    var view = EditorTest.view(dc);
    var now = EditorTest.held() as Array<Number>;
    for (var n = 0; n < Lib.Picks.COUNT; n++) {
        if (shown[n] >= 0) {
            Test.assertEqualMessage(now[n], shown[n], "the editor's own start tells it at once: " + (n + 1));
        }
    }
    Test.assertMessage(!Extras.untold, "and it is not told again at the first sleep");
    Test.assertMessage(EditorTest.same(EditorTest.seen(), now), "what the editor holds is what was last seen of it");
    var delegate = new ContourDelegate(view);
    delegate.onWatchFaceConfigEdited(EditorTest.event(WatchUi.WATCH_FACE_CONFIG_TYPE_COMPLICATION));   // as its pages open: nothing chosen
    Test.assertEqualMessage(EditorTest.takes(), 0, "what was told at the start is not taken for choices at the editor's first event");
    Test.assertMessage(EditorTest.same(EditorTest.shown(), shown), "and the face shows what it did");
    logger.debug("told at the editor's start: " + now + ((id != null) ? ", in the configuration the start named" : ", in the one in use: no configuration is named here"));
    view.release();
    EditorTest.put(was);
    return true;
}
