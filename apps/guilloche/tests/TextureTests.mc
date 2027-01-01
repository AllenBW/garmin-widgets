// Installed by designs/gen_texture.py from designs/texture/mc/TextureTests.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// The places of the digits, the classes' groups, the palettes' sizes, the
// looks, and the face drawn in every state.
(:test)
module TextureTest {

    // A screen-sized dc to draw into
    function screen() as Dc {
        var settings = System.getDeviceSettings();
        return (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
                as Graphics.BufferedBitmap).getDc();
    }

    // A flutter run to its end
    function settle(view as TextureView, dc as Dc) as Void {
        for (var i = 0; i < 40 && view.fluttering(); i++) {
            view.onUpdate(dc);
        }
    }

    // The settings as a new face has them: the colouring it opens in, your own look
    function fresh() as Void {
        Application.Properties.setValue(Looks.COLOUR, Face.OPENS);
        Looks.yours();
        Looks.seen();
    }

    function same(a as Array<Number>, b as Array<Number>) as Boolean {
        if (a.size() != b.size()) {
            return false;
        }
        for (var i = 0; i < a.size(); i++) {
            if (a[i] != b[i]) {
                return false;
            }
        }
        return true;
    }
}

// The digit in each place: 24 hours with a leading zero, 12 hours with an
// hour below ten alone in the middle of its row
(:test)
function testTexturePlaces(logger as Logger) as Boolean {
    Test.assertMessage(TextureTest.same(Rings.places(12, 38, false), [1, 2, 3, 8, -1] as Array<Number>), "12:38");
    Test.assertMessage(TextureTest.same(Rings.places(9, 7, false), [0, 9, 0, 7, -1] as Array<Number>), "09:07 on a 24-hour watch");
    Test.assertMessage(TextureTest.same(Rings.places(9, 7, true), [-1, -1, 0, 7, 9] as Array<Number>), "9:07 on a 12-hour watch: the hour alone");
    Test.assertMessage(TextureTest.same(Rings.places(0, 5, true), [1, 2, 0, 5, -1] as Array<Number>), "midnight is 12 on a 12-hour watch");
    Test.assertMessage(TextureTest.same(Rings.places(13, 0, true), [-1, -1, 0, 0, 1] as Array<Number>), "13:00 is 1:00");
    Test.assertMessage(TextureTest.same(Rings.places(22, 10, true), [1, 0, 1, 0, -1] as Array<Number>), "22:10 is 10:10");
    Test.assertMessage(TextureTest.same(Rings.places(23, 59, false), [2, 3, 5, 9, -1] as Array<Number>), "23:59");
    return true;
}

// The classes' groups, which whatever moves goes by: the ground's and the
// time's side by side, within the palette
(:test)
function testTextureGroups(logger as Logger) as Boolean {
    Test.assertMessage(Face.GROUPS >= 2 && Face.GROUP >= 1, "groups to turn, classes in each");
    Test.assertEqualMessage(Face.GROUND, 1, "the ground's groups follow black");
    Test.assertEqualMessage(Face.FIGURE, Face.GROUND + Face.GROUPS * Face.GROUP, "the time's follow the ground's");
    Test.assertMessage(Face.FIGURE + Face.GROUPS * Face.GROUP <= Face.CLASSES, "and all of them are classes the palettes have");
    Test.assertMessage(Face.SETTLE >= 1 && Face.GROUPS >= 2, "a flutter has groups to start one after another, and a length");
    return true;
}

// Every colouring's palettes, and every look's, are the size of the pictures' own
(:test)
function testTexturePalettes(logger as Logger) as Boolean {
    var canon = WatchUi.loadResource(Face.canon()) as Array<Number>;
    Test.assertEqualMessage(canon.size(), Face.CLASSES, "the pictures' own colours");
    for (var i = 0; i < canon.size(); i++) {
        for (var j = 0; j < i; j++) {
            if (canon[i] == canon[j]) {
                Test.assertMessage(false, "two classes share a colour of the pictures' own: " + i + " and " + j);
            }
        }
        if (i > 40) {
            i += 6;              // every seventh after the first: the whole is checked where it is made
        }
    }
    for (var look = 0; look < Face.PALETTES; look++) {
        var rest = WatchUi.loadResource(Face.rest(look)) as Array<Number>;
        Test.assertEqualMessage(rest.size(), Face.CLASSES, "colouring " + look + " at rest");
        Test.assertEqualMessage(rest[0], 0, "black is black in colouring " + look);
        var lifts = WatchUi.loadResource(Face.lifts(look)) as Array<Array<Number> >;
        if (Face.DEPTHS > 0) {
            lifts.addAll(WatchUi.loadResource(Face.lifts(look + Face.PALETTES)) as Array<Array<Number> >);
        }
        Test.assertEqualMessage(lifts.size(), Face.LIFTS, "colouring " + look + "'s flutter palettes");
        for (var i = 0; i < lifts.size(); i++) {
            Test.assertEqualMessage(lifts[i].size(), Face.CLASSES, "colouring " + look + ", flutter palette " + i);
        }
    }
    return true;
}

// The face drawn in every state: each colouring, an hour alone, standby, a
// flutter from its start to its end
(:test)
function testTextureDrawsEveryMode(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = new TextureView();
    view.onLayout(dc);
    view.setAwake(true);
    TextureTest.fresh();
    for (var look = 0; look < Face.PALETTES; look++) {
        view.show(12, 38, false, look);
        view.onUpdate(dc);
    }
    Test.assertMessage(!view.plain(), "the pictures go into the bitmap class for class: they are in the palettes' own colours");
    view.show(9, 7, true, 0);
    view.onUpdate(dc);
    view.show(20, 59, false, 0);
    view.onUpdate(dc);
    view.show(0, 0, false, 0);
    view.onUpdate(dc);
    view.setAwake(false);
    view.show(12, 38, false, 0);
    view.onUpdate(dc);
    view.show(9, 7, true, 0);
    view.onUpdate(dc);
    view.setAwake(true);
    view.show(12, 38, false, 0);
    view.onUpdate(dc);
    var w = dc.getWidth();
    view.press((0.70 * w).toNumber(), (0.73 * w).toNumber());
    Test.assertEqualMessage(view.look(), (Face.OPENS + 1) % Face.LOOKS, "a hold is the next colouring");
    Test.assertMessage(view.naming() != null, "and its name is shown");
    var moments = [0, 50, 200, 450, 800, 1200, 1700, 2400, 6000] as Array<Number>;
    for (var i = 0; i < moments.size(); i++) {
        if (view.fluttering()) {
            view.flutterAt(moments[i]);
        }
        view.onUpdate(dc);
    }
    TextureTest.settle(view, dc);
    Test.assertMessage(!view.fluttering(), "the flutter ends");
    // a flutter left to itself: every group blended a little further each frame, and over when its time is
    view.press((0.30 * w).toNumber(), (0.20 * w).toNumber());
    var frames = 0;
    while (view.fluttering() && frames < 60) {
        view.onUpdate(dc);
        frames++;
    }
    Test.assertMessage(!view.fluttering(), "and so it ends too");
    Test.assertMessage(frames >= view.flutterLasts() / 100 && frames <= view.flutterLasts() / 100 + 2, "in its own time: " + frames + " updates");
    view.press(1, 1);
    Test.assertEqualMessage(view.look(), (Face.OPENS + 3) % Face.LOOKS, "each hold a step");
    view.flutterAt(300);
    view.onUpdate(dc);
    view.show(12, 39, false, (view.look() + 1) % Face.LOOKS);
    Test.assertMessage(!view.fluttering(), "a colouring chosen elsewhere ends a flutter");
    view.onUpdate(dc);
    TextureTest.fresh();
    return true;
}

// A minute while the face is looked at: the digits that changed come down
// their boxes and are there at the end; a place filled or emptied is
// drawn at once
(:test)
function testTextureDigitsComeDown(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = new TextureView();
    view.onLayout(dc);
    view.setAwake(true);
    TextureTest.fresh();
    view.show(12, 38, false, 0);
    view.onUpdate(dc);
    Test.assertMessage(view.owing(), "a start's first frame is the time's patches alone: the ground is owed");
    view.onUpdate(dc);
    Test.assertMessage(!view.owing(), "and the frame after has it");
    view.setMoving(true);
    view.show(12, 39, false, 0);
    view.onUpdate(dc);
    Test.assertMessage(view.comingDown(), "a changed digit turns");
    for (var i = 0; i < 6; i++) {
        view.onUpdate(dc);
    }
    Test.assertMessage(!view.comingDown(), "and is there after its time");
    view.show(12, 59, false, 0);
    view.onUpdate(dc);
    for (var i = 0; i < 6; i++) {
        view.onUpdate(dc);
    }
    view.show(13, 0, false, 0);
    view.onUpdate(dc);
    Test.assertMessage(view.comingDown(), "four digits at once");
    view.press(10, 10);
    Test.assertMessage(!view.comingDown(), "a hold ends it: the flutter has the frame");
    view.flutterAt(6000);
    view.onUpdate(dc);
    view.show(9, 59, true, view.look());
    view.onUpdate(dc);
    Test.assertMessage(!view.comingDown(), "a place emptied is drawn at once");
    for (var i = 0; i < 6; i++) {
        view.onUpdate(dc);
    }
    view.show(10, 0, true, view.look());
    view.onUpdate(dc);
    Test.assertMessage(!view.comingDown(), "and a place filled");
    view.onUpdate(dc);
    TextureTest.fresh();
    return true;
}

// The motion at a wake, on a face that has one: it starts and ends in the
// face at rest, comes once the time is lit, and a hold or a sleep ends it
(:test)
function testTextureWake(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = new TextureView();
    view.onLayout(dc);
    view.setAwake(true);
    TextureTest.fresh();
    view.show(12, 38, false, 0);
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(!view.stirring(), "a start has no motion of its own");
    view.stirs();
    view.onUpdate(dc);
    if (Face.WAKE == 0) {
        Test.assertMessage(!view.stirring(), "a face with none has none");
        TextureTest.fresh();
        return true;
    }
    Test.assertMessage(view.stirring(), "a wake's motion, once the time is there");
    var frames = 0;
    while (view.stirring() && frames < 200) {
        view.onUpdate(dc);
        frames++;
    }
    Test.assertEqualMessage(frames, (Face.WAKE + 99) / 100, "in its own time");
    view.onUpdate(dc);
    Test.assertMessage(!view.stirring(), "and once a wake");
    view.stirs();
    view.onUpdate(dc);
    view.onUpdate(dc);
    view.show(12, 39, false, 0);
    view.onUpdate(dc);
    Test.assertMessage(view.stirring() && !view.comingDown(), "a minute meanwhile: its digits at once, and the motion runs on");
    view.press(10, 10);
    Test.assertMessage(!view.stirring() && view.fluttering(), "a hold ends it");
    TextureTest.settle(view, dc);
    view.stirs();
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(view.stirring(), "again, after the flutter");
    view.onEnterSleep();
    Test.assertMessage(!view.stirring(), "a sleep ends it");
    view.onUpdate(dc);
    Test.assertMessage(!view.stirring(), "and standby has none");
    TextureTest.fresh();
    return true;
}

// The setting that has the motion off: no motion at a wake, one under way
// ended when it is chosen, and the motion back when it is on again
(:test)
function testTextureWakeSetting(logger as Logger) as Boolean {
    if (Face.WAKE == 0) {
        return true;
    }
    var dc = TextureTest.screen();
    var view = new TextureView();
    view.onLayout(dc);
    view.setAwake(true);
    TextureTest.fresh();
    view.show(12, 38, false, view.look());
    Application.Properties.setValue(TextureView.MOTION, 0);
    for (var i = 0; i < 2; i++) {            // the first asks the setting, the second goes by what it said
        view.stirs();
        view.onUpdate(dc);
        view.onUpdate(dc);
        view.onUpdate(dc);
        Test.assertMessage(!view.stirring(), "off: a wake has no motion");
    }
    Application.Properties.setValue(TextureView.MOTION, 1);
    view.changedOnPhone();
    view.stirs();
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(view.stirring(), "on again");
    Application.Properties.setValue(TextureView.MOTION, 0);
    view.changedOnPhone();
    Test.assertMessage(!view.stirring(), "turned off in the middle of one: it ends");
    view.onUpdate(dc);
    Test.assertMessage(!view.stirring(), "and stays ended");
    view.press(10, 10);
    Test.assertMessage(view.fluttering(), "a hold still flutters");
    TextureTest.settle(view, dc);
    Application.Properties.setValue(TextureView.MOTION, 1);
    TextureTest.fresh();
    return true;
}

// The pins going in and out, on the face whose changes are that: out at both
// ends and home in the middle, the digits changed while they are home, and
// with the setting off both changes there at once
(:test)
function testTextureSink(logger as Logger) as Boolean {
    Test.assertMessage(Sink.depth(0) == 0 && Sink.depth(Sink.LASTS) == 0, "out at both ends");
    Test.assertEqualMessage(Sink.LASTS, Sink.DOWN + Sink.HOME + Sink.UP, "the three parts are the whole");
    var before = 0;
    for (var t = 0; t <= Sink.DOWN; t += 50) {
        var d = Sink.depth(t);
        Test.assertMessage(d >= before && d <= 1024, "only down, then home: " + t);
        before = d;
    }
    Test.assertEqualMessage(Sink.depth(Sink.DOWN), 1024, "home");
    for (var t = Sink.DOWN + Sink.HOME; t <= Sink.LASTS; t += 50) {
        var d = Sink.depth(t);
        Test.assertMessage(d <= before && d >= 0, "then only out: " + t);
        before = d;
    }
    Test.assertMessage(Sink.again(0) == 0 && Sink.again(Sink.DOWN + 10) >= Sink.DOWN - 20, "a change begun in another sets out from where the pins are");
    if (Face.DEPTHS == 0) {
        return true;
    }
    Test.assertEqualMessage(Face.LIFTS, Face.DEPTHS, "a palette for every depth");
    var dc = TextureTest.screen();
    var view = new TextureView();
    view.onLayout(dc);
    view.setAwake(true);
    TextureTest.fresh();
    view.show(12, 38, false, view.look());
    view.onUpdate(dc);
    view.onUpdate(dc);
    // a second hold before the first is over goes on from it
    view.press(10, 10);
    view.flutterAt(700);
    view.onUpdate(dc);
    view.press(10, 10);
    Test.assertMessage(view.fluttering() && view.look() == (Face.OPENS + 2) % Face.LOOKS, "two holds, two colourings on");
    TextureTest.settle(view, dc);
    Test.assertMessage(!view.fluttering(), "and it ends");
    Application.Properties.setValue(TextureView.MOTION, 0);
    view.changedOnPhone();
    view.press(10, 10);
    Test.assertMessage(!view.fluttering() && view.look() == (Face.OPENS + 3) % Face.LOOKS, "off: a hold's colouring is there at once");
    view.onUpdate(dc);
    Application.Properties.setValue(TextureView.MOTION, 1);
    TextureTest.fresh();
    return true;
}

// The motion's palettes: at rest at both ends, black still black, and the
// numerals' edges as the generator made them (Wake.edges, gen_texture.edged)
(:test)
function testTextureWakePalettes(logger as Logger) as Boolean {
    Test.assertMessage(Wake.far(0.0) == 0.0 && (Wake.far(1.0) - 1.0).abs() < 0.0001, "once round, no more and no less");
    Test.assertMessage(Wake.swell(0.0) == 0.0 && Wake.swell(1.0) == 0.0 && Wake.swell(0.5) == 1.0, "stirred and settled");
    var before = 0.0;
    for (var i = 1; i <= 20; i++) {
        var on = Wake.far(i / 20.0);
        Test.assertMessage(on > before, "never back");
        before = on;
    }
    if (Face.WAKE == 0) {
        return true;
    }
    for (var look = 0; look < Face.PALETTES; look += 3) {
        var rest = WatchUi.loadResource(Face.rest(look)) as Array<Number>;
        var work = rest.slice(0, null);
        Wake.edges(work, null);
        Test.assertMessage(TextureTest.same(work, rest), "the edges as they are at rest, palette " + look);
        Wake.frame(work, rest, 0);
        Test.assertMessage(TextureTest.same(work, rest), "it starts in the face at rest, palette " + look);
        Wake.frame(work, rest, Face.WAKE / 2);
        Test.assertMessage(!TextureTest.same(work, rest) && work[0] == 0, "and moves, palette " + look);
        Test.assertEqualMessage(work.size(), Face.CLASSES, "in the same classes");
    }
    return true;
}

// Which palette the face wears: the look, the colouring, the day; a hold's
// round through all of them; and a choice made on the phone or in the
// editor
(:test)
function testTextureLooks(logger as Logger) as Boolean {
    var n = Face.LOOKS;
    Test.assertEqualMessage(Face.PALETTES, n + 4, "the colourings, then four looks");
    Test.assertEqualMessage(Looks.index(Lib.Look.YOURS, 2 % n, 100), 2 % n, "your settings: the colouring");
    Test.assertEqualMessage(Looks.index(Lib.Look.BRIGHT, 2 % n, 100), n, "high visibility, orange");
    Test.assertEqualMessage(Looks.index(Lib.Look.BRIGHT_BLUE, 2 % n, 100), n + 1, "blue");
    Test.assertEqualMessage(Looks.index(Lib.Look.BRIGHT_GREEN, 2 % n, 100), n + 2, "green");
    Test.assertEqualMessage(Looks.index(Lib.Look.LOW, 2 % n, 100), n + 3, "low light");
    Test.assertEqualMessage(Looks.index(Lib.Look.DAILY, 2 % n, 101), 101 % n, "a colouring a day");
    Test.assertMessage(n < 2 || Looks.index(Lib.Look.DAILY, 0, 102) != Looks.index(Lib.Look.DAILY, 0, 101), "and the next the day after");
    var mode = Lib.Look.YOURS as Number;
    var colour = Face.OPENS;
    var met = 0;
    for (var i = 0; i < n + 5; i++) {
        var to = Looks.after(mode, colour);
        Test.assertMessage(i == n + 4 || to[0] != mode || to[1] != colour, "a hold always moves");
        if (i < n - 1) {
            Test.assertMessage(to[0] == Lib.Look.YOURS && to[1] != Face.OPENS, "the colourings first, every one, before any look: hold " + i);
            met |= 1 << to[1];
        }
        mode = to[0];
        colour = to[1];
        Test.assertMessage(Looks.index(mode, colour, 100) < Face.PALETTES, "to a palette the face has");
    }
    Test.assertEqualMessage(met | (1 << Face.OPENS), (1 << n) - 1, "a hold's round meets every colouring");
    Test.assertMessage(mode == Lib.Look.YOURS && colour == Face.OPENS, "a hold's round: every colouring, every look, and the colouring the face opens in again");
    // as the watch keeps them
    TextureTest.fresh();
    Application.Properties.setValue(Looks.COLOUR, Face.OPENS);
    Looks.seen();
    for (var i = 1; i < n; i++) {
        Looks.held();
        Test.assertEqualMessage(Looks.palette(), (Face.OPENS + i) % n, "a hold: the next colouring");
    }
    Looks.held();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "after the last colouring, high visibility");
    Test.assertEqualMessage(Looks.palette(), n, "its palette");
    var other = (Looks.colour() + 2) % n;        // another colouring than the one the holds left
    Application.Properties.setValue(Looks.COLOUR, other);
    Looks.changedOnPhone();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a colouring chosen on the phone while a look is on: your settings again");
    Test.assertEqualMessage(Looks.palette(), other, "in that colouring");
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.LOW);
    Looks.changedOnPhone();
    Test.assertEqualMessage(Looks.palette(), n + 3, "a look chosen on the phone");
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.DAILY);
    Application.Properties.setValue(Looks.COLOUR, (Looks.colour() + 1) % n);
    Looks.changedOnPhone();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.DAILY, "a look and a colouring chosen together: the look");
    Application.Storage.deleteValue(Looks.STYLE_SEEN);
    Looks.edited(Face.OPENS);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.DAILY, "the style the editor comes with is only recorded");
    Looks.edited(null);
    var style = (Face.OPENS + 1) % n;
    Looks.edited(style);
    Test.assertMessage(Lib.Look.mode() == Lib.Look.YOURS && Looks.palette() == style, "a style chosen in the editor: that colouring, in your settings");
    Looks.edited(style);
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.BRIGHT_GREEN);
    Looks.changedOnPhone();
    Test.assertEqualMessage(Looks.palette(), n + 2, "and the phone's look after it wins");
    TextureTest.fresh();
    Application.Storage.deleteValue(Looks.STYLE_SEEN);
    return true;
}

// Chosen on the phone while the face is not running, when Connect IQ says
// nothing: a start finds it. A colouring chosen while a look is on is seen,
// in your settings, as it is when the face runs; a look chosen is the look
(:test)
function testTextureChosenWhileAway(logger as Logger) as Boolean {
    var n = Face.LOOKS;
    TextureTest.fresh();
    Lib.Look.take(Lib.Look.LOW);
    Looks.seen();
    Looks.started();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "nothing chosen: a start changes nothing");
    var other = (Looks.colour() + 1) % n;
    Application.Properties.setValue(Looks.COLOUR, other);
    new TextureView();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a colouring chosen: your settings at the next start");
    Test.assertEqualMessage(Looks.palette(), other, "in that colouring");
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.BRIGHT);
    new TextureView();
    Test.assertEqualMessage(Looks.palette(), n, "a look chosen: that look");
    Application.Storage.deleteValue(Looks.STYLE_SEEN);
    Looks.edited((Face.OPENS + 1) % n);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "the first style ever seen, and not the one the editor comes with: chosen");
    TextureTest.fresh();
    Application.Storage.deleteValue(Looks.STYLE_SEEN);
    return true;
}

// In the watch's own face editor a frame comes only when the wearer does
// something there, and one the face asks for does not (a fēnix 8,
// 2026-12-31). So the editor's first frame is the ground and the time
// together, where on the wrist a start's first is the time alone; nothing
// moves there (a hold's colouring is on at once and its name is not left
// standing, a new minute's digits are in at once, a wake's motion is dropped);
// and a colouring chosen is whole in the one frame that follows, in the
// wearer's own look again where a hold's look would have hidden it, though the
// event the editor sends as it opens, with nothing moved, leaves that look
// alone. The face knows the editor from the start it makes and from what it
// asks of the delegate, until the next wake
(:test)
function testTextureWholeInTheEditor(logger as Logger) as Boolean {
    TextureTest.fresh();
    Application.Storage.deleteValue(Looks.STYLE_SEEN);
    try {
        Application.Properties.setValue(TextureView.MOTION, 1);
    } catch (e) {
        // a face with no motion has no setting for one
    }
    var dc = TextureTest.screen();
    var w = dc.getWidth();
    var n = Face.LOOKS;
    Lib.Editor.woke();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist: no editor");
    var view = new TextureView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, Face.OPENS);
    view.onUpdate(dc);
    Test.assertMessage(view.owing(), "on the wrist a start's first frame is the time's alone, the ground the next one's");
    view.onUpdate(dc);
    view.setMoving(true);
    view.show(12, 39, false, Face.OPENS);
    view.onUpdate(dc);
    Test.assertMessage(view.comingDown(), "and a new minute's digits come down");
    view = null;

    Lib.Editor.begun(null);
    Test.assertMessage(!Lib.Editor.on, "a start with nothing said is no editor's");
    Lib.Editor.begun({:launchedFromGlance => true});
    Test.assertMessage(!Lib.Editor.on, "nor one from somewhere else");
    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Lib.Editor.on, "the editor says so when it starts the face");
    Test.assertMessage(!Lib.Editor.asked(), "and what it asks after is not the first");
    var whole = new TextureView();
    whole.onLayout(dc);
    whole.setAwake(true);
    whole.show(12, 38, false, Face.OPENS);
    whole.onUpdate(dc);
    Test.assertMessage(!whole.plain() && !whole.owing(), "in the editor the first frame has the ground and the time");
    // nothing moves there
    whole.setMoving(true);
    whole.show(12, 39, false, Face.OPENS);
    whole.onUpdate(dc);
    Test.assertMessage(!whole.comingDown(), "a new minute's digits are in at once");
    whole.setMoving(false);
    whole.stirs();
    whole.onUpdate(dc);
    whole.onUpdate(dc);
    Test.assertMessage(!whole.stirring(), "a wake's motion is not begun");
    whole.press((0.70 * w).toNumber(), (0.73 * w).toNumber());
    whole.onUpdate(dc);
    Test.assertMessage(!whole.fluttering() && whole.look() == (Face.OPENS + 1) % n, "a hold's colouring is on at once, without the flutter");
    Test.assertMessage(whole.naming() == null, "and its name is not left standing");
    Test.assertEqualMessage(Looks.colour(), (Face.OPENS + 1) % n, "its settings are written");

    // a colouring chosen in the editor while a hold's look is on
    TextureTest.fresh();
    Lib.Look.take(Lib.Look.LOW);
    Looks.seen();
    whole.reloadSettings();
    whole.onUpdate(dc);
    Test.assertEqualMessage(whole.look(), n + 3, "low light, by a hold");
    Looks.edited(Face.OPENS);
    whole.reloadSettings();
    whole.onUpdate(dc);
    Test.assertMessage(Lib.Look.mode() == Lib.Look.LOW && whole.look() == n + 3, "the event the editor sends as it opens moves nothing: the look stays");
    var style = (Face.OPENS + 1) % n;
    Looks.edited(style);
    whole.reloadSettings();
    whole.onUpdate(dc);
    Test.assertMessage(Lib.Look.mode() == Lib.Look.YOURS && whole.look() == style, "a colouring chosen there: the wearer's own look again, which shows it");
    Test.assertMessage(!whole.owing() && !whole.fluttering() && !whole.plain(), "whole, in the one frame");

    // a face the editor did not start learns of it from the first thing the editor asks
    whole.onExitSleep();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    var delegate = new TextureDelegate(whole);
    delegate.onWatchFaceConfigEdited({:type => null, :committed => false}
                                     as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean});
    Test.assertMessage(Lib.Editor.on, "the editor's event says the editor has the face");
    whole.onUpdate(dc);
    Test.assertMessage(!whole.owing() && !whole.stirring() && !whole.plain(), "and the next frame is the face whole, a wake's or not");
    whole = null;

    // a start the editor began: a style it holds that the face has not seen is on from the first frame, as
    // at the event the editor sends at once, which may have no frame after it; a start of the face's own
    // does not ask the editor
    Lib.Editor.woke();
    TextureTest.fresh();
    Application.Storage.deleteValue(Looks.STYLE_SEEN);
    var config = (Application has :WatchFaceConfig) ? WatchFaceConfig.getSettings(null) : null;
    if (config != null) {
        var was = config.styleId;
        config.styleId = style;
        WatchFaceConfig.setSettings(null, config);
        var held = Looks.style();
        if (held != null && held == style) {
            var app = Application.getApp() as TextureApp;
            var own = app.getInitialView()[0] as TextureView;
            Test.assertEqualMessage(own.look(), Face.OPENS, "a start of the face's own does not ask the editor");
            own = null;
            Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
            var made = app.getInitialView()[0] as TextureView;
            Test.assertEqualMessage(Looks.colour(), style, "a start the editor began takes the style the editor holds");
            made.onLayout(dc);
            made.setAwake(true);
            made.onUpdate(dc);
            Test.assertMessage(made.look() == style && !made.owing() && !made.plain(), "and its first frame is the face whole in it");
        } else {
            logger.debug("the editor's style can't be set here: " + held);
        }
        config.styleId = was;
        WatchFaceConfig.setSettings(null, config);
    } else {
        logger.debug("no watch face editor here");
    }
    Lib.Editor.woke();
    TextureTest.fresh();
    Application.Storage.deleteValue(Looks.STYLE_SEEN);
    return true;
}

// The name a hold shows, every colouring's and every look's. Where words do
// not grow (the fēnix 8 at its default text size), FONT_XTINY on one line, as
// the face has always drawn it. Where they grow, set out across the middle
// within the round screen's width there, on one line or two, in its word font
// or the fēnix 8's pixels; or where neither fits, FONT_XTINY on one line, as
// it was
(:test)
function testTextureName(logger as Logger) as Boolean {
    TextureTest.fresh();
    var dc = TextureTest.screen();
    var view = new TextureView();
    view.onLayout(dc);
    var w = dc.getWidth();
    var names = Face.names();
    var all = [] as Array<String>;
    for (var i = 0; i < names.size(); i++) {
        all.add(Looks.titleOf(Lib.Look.YOURS, i, names));
    }
    for (var i = 1; i < Lib.Look.ORDER.size(); i++) {
        all.add(Looks.titleOf(Lib.Look.ORDER[i], 0, names));
    }
    var grows = Lib.Size.grow(w) > 1.0;
    var fonts = view.nameFonts();
    Test.assertEqualMessage(fonts.size(), grows ? 3 : 1, grows ? "the word, the fēnix 8's pixels, the size it had" : "FONT_XTINY alone");
    var before = Graphics.getFontHeight(Graphics.FONT_XTINY);
    var floor = Graphics.getFontHeight(fonts[grows ? 1 : 0]);
    for (var i = 0; i < all.size(); i++) {
        var lines = view.setOut(dc, all[i]);
        var font = view.nameFont();
        var h = Graphics.getFontHeight(font);
        if (!grows) {
            Test.assertMessage(lines.size() == 1 && !(font instanceof Graphics.VectorFont) && h == before,
                               all[i] + ": FONT_XTINY on one line, as it was");
        } else if (font instanceof Graphics.VectorFont) {
            Test.assertMessage(lines.size() == 1 || lines.size() == 2, all[i] + ": one line or two");
            Test.assertMessage(h >= floor, all[i] + ": in one of its fonts, the least of them the fēnix 8's pixels");
            for (var j = 0; j < lines.size(); j++) {
                var room = Lib.Size.chord(w, w, (w - lines.size() * h) / 2, 0.0);
                Test.assertMessage(dc.getTextWidthInPixels(lines[j], font) + h / 2 <= room, all[i] + " within the screen's width");
            }
        } else {
            Test.assertMessage(h == before, all[i] + ": where no grown font fits, the size it had");
        }
        logger.debug(all[i] + ": " + lines.size() + " line(s), " + h + " px");
    }
    view.press(w / 2, w / 2);
    view.onUpdate(dc);
    Test.assertMessage(view.naming() != null, "a hold's name is drawn");
    TextureTest.fresh();
    return true;
}
