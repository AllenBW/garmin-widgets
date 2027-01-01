// Installed by designs/gen_garden.py from designs/garden/mc/GardenTests.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// Lib.Garden's arithmetic against designs/gen_garden_plants.py's, the
// settings' two ways in, and the face drawn in every state.
module GardenTest {

    // A screen-sized dc to draw into
    function screen() as Dc {
        var settings = System.getDeviceSettings();
        return (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
                as Graphics.BufferedBitmap).getDc();
    }

    // The settings put back as they were
    function restore() as Void {
        Application.Storage.deleteValue(Lib.Look.KEY);
        Application.Storage.deleteValue(Lib.Look.SEEN);
        Application.Storage.deleteValue(Lib.Garden.TAKE);
        Application.Storage.deleteValue(Lib.Garden.ED_SEEN);
        Application.Storage.deleteValue(Lib.Garden.PH_SEEN);
        Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);
        Application.Properties.setValue(Lib.Garden.KEY, 0);
        Application.Properties.setValue(Lib.Garden.TIME_KEY, 0);
        Application.Properties.setValue(Lib.Garden.GROWS_KEY, 0);
        Application.Properties.setValue(Lib.Garden.TARGET_KEY, 0);
    }
}

// The picture for the day's steps: gen_garden_plants.stage's own values
(:test)
function testGardenStages(logger as Logger) as Boolean {
    var steps = [0, 1999, 2000, 5000, 9999, 10000, 11666, 11667, 13400, 15000, 30000] as Array<Number>;
    var stages = [0, 0, 1, 2, 4, 5, 5, 6, 7, 8, 8] as Array<Number>;
    for (var i = 0; i < steps.size(); i++) {
        Test.assertEqualMessage(Lib.Garden.stage(steps[i], 10000), stages[i], "the stage at " + steps[i] + " steps");
    }
    Test.assertEqualMessage(Lib.Garden.stage(5000, 0), 0, "no goal: the first picture");
    Test.assertEqualMessage(Lib.Garden.stage(-3, 10000), 0, "no steps: the first picture");
    Test.assertEqualMessage(Lib.Garden.stage(2000000, 7500), 8, "a great many steps: the last, with no overflow");
    Test.assertEqualMessage(Lib.Garden.resting(3), 3, "standby outlines a growing plant as it is");
    Test.assertEqualMessage(Lib.Garden.resting(8), 5, "and a flowering one as grown");
    return true;
}

// What the garden grows with: steps against the watch's goal or the
// wearer's, floors and active minutes against the watch's, or the hours
(:test)
function testGardenGrowsWith(logger as Logger) as Boolean {
    var p = Lib.Garden.measure(Lib.Garden.STEPS, 0, 8412, 10000, 12, 10, 25, 150, 600);
    Test.assertEqualMessage(p[0], 8412, "steps");
    Test.assertEqualMessage(p[1], 10000, "against the watch's goal");
    Test.assertEqualMessage(Lib.Garden.measure(Lib.Garden.STEPS, 7500, 8412, 10000, 12, 10, 25, 150, 600)[1], 7500, "or the goal chosen");
    Test.assertEqualMessage(Lib.Garden.measure(Lib.Garden.STEPS, 0, null, null, null, null, null, null, 600)[1], 0, "no goal at all: nothing to grow to");
    p = Lib.Garden.measure(Lib.Garden.FLOORS, 7500, 8412, 10000, 12, 10, 25, 150, 600);
    Test.assertEqualMessage(p[0], 12, "floors climbed");
    Test.assertEqualMessage(p[1], 10, "against the watch's floors goal");
    p = Lib.Garden.measure(Lib.Garden.FLOORS, 0, 8412, 10000, null, null, 25, 150, 600);
    Test.assertEqualMessage(p[1], 10000, "a watch with no floors grows with steps");
    p = Lib.Garden.measure(Lib.Garden.MINUTES, 0, 8412, 10000, 12, 10, 25, 150, 600);
    Test.assertEqualMessage(p[0], 25, "today's active minutes");
    Test.assertEqualMessage(p[1], 22, "against a seventh of the week's goal, rounded up");
    Test.assertEqualMessage(Lib.Garden.measure(Lib.Garden.MINUTES, 0, 8412, 10000, 12, 10, null, 0, 600)[0], 8412, "no minutes goal: steps");
    p = Lib.Garden.measure(Lib.Garden.HOURS, 0, 0, 0, null, null, null, null, 5 * 60);
    Test.assertEqualMessage(Lib.Garden.stage(p[0], p[1]), 0, "the hours: seedlings before 6:00");
    p = Lib.Garden.measure(Lib.Garden.HOURS, 0, 0, 0, null, null, null, null, 11 * 60);
    Test.assertEqualMessage(Lib.Garden.stage(p[0], p[1]), 2, "half grown at 11:00");
    p = Lib.Garden.measure(Lib.Garden.HOURS, 0, 0, 0, null, null, null, null, 16 * 60);
    Test.assertEqualMessage(Lib.Garden.stage(p[0], p[1]), 5, "grown at 16:00");
    p = Lib.Garden.measure(Lib.Garden.HOURS, 0, 0, 0, null, null, null, null, 16 * 60 + 59);
    Test.assertEqualMessage(Lib.Garden.stage(p[0], p[1]), 5, "in bud until 17:00");
    p = Lib.Garden.measure(Lib.Garden.HOURS, 0, 0, 0, null, null, null, null, 17 * 60);
    Test.assertEqualMessage(Lib.Garden.stage(p[0], p[1]), 6, "the first flowers at 17:00");
    p = Lib.Garden.measure(Lib.Garden.HOURS, 0, 0, 0, null, null, null, null, 18 * 60);
    Test.assertEqualMessage(Lib.Garden.stage(p[0], p[1]), 7, "full flower at 18:00");
    p = Lib.Garden.measure(Lib.Garden.HOURS, 0, 0, 0, null, null, null, null, 18 * 60 + 59);
    Test.assertEqualMessage(Lib.Garden.stage(p[0], p[1]), 7, "and until 19:00");
    // the last stage an hour before a clock face's evening (Bed.EVENING), so its visitors are seen by day
    p = Lib.Garden.measure(Lib.Garden.HOURS, 0, 0, 0, null, null, null, null, 19 * 60);
    Test.assertEqualMessage(Lib.Garden.stage(p[0], p[1]), 8, "the visitors at 19:00");
    p = Lib.Garden.measure(Lib.Garden.HOURS, 0, 0, 0, null, null, null, null, 21 * 60);
    Test.assertEqualMessage(Lib.Garden.stage(p[0], p[1]), 8, "and still at 21:00");
    return true;
}

// Six of a region's plants a day, turned over by one each day
(:test)
function testGardenLineup(logger as Logger) as Boolean {
    var line = Lib.Garden.lineup(7, 0);
    Test.assertEqualMessage(line.size(), 6, "six are out");
    Test.assertEqualMessage(line[0], 0, "the first day begins the list");
    Test.assertEqualMessage(line[5], 5, "and rests the seventh");
    line = Lib.Garden.lineup(7, 3);
    Test.assertEqualMessage(line[0], 3, "day 3 begins at the fourth");
    Test.assertEqualMessage(line[5], 1, "and wraps round");
    line = Lib.Garden.lineup(6, 8);
    Test.assertEqualMessage(line[0], 2, "six plants: all out, turned");
    Test.assertEqualMessage(line[5], 1, "to the last");
    Test.assertEqualMessage(Lib.Garden.lineup(7, -1)[0], 6, "a day before the first counts back");
    Test.assertEqualMessage(Lib.Garden.lineup(0, 4).size(), 0, "no plants, none out");
    return true;
}

// The time's colour: the wearer's, and what each look makes of it
(:test)
function testGardenColours(logger as Logger) as Boolean {
    Test.assertEqualMessage(Lib.Garden.timeIndex(0xE6CFA0), 2, "an editor colour is its place in the list");
    Test.assertEqualMessage(Lib.Garden.timeIndex(0x123456), 0, "any other is the first");
    Test.assertEqualMessage(Lib.Garden.ink(Lib.Look.YOURS, 3, 0), 0xCFE6FF, "your colour");
    Test.assertEqualMessage(Lib.Garden.ink(Lib.Look.YOURS, 9, 0), 0xF2ECE2, "a colour out of range is the first");
    Test.assertEqualMessage(Lib.Garden.ink(Lib.Look.BRIGHT_BLUE, 3, 0), Lib.Look.WHITE, "high visibility: white");
    Test.assertEqualMessage(Lib.Garden.dateInk(Lib.Look.BRIGHT_BLUE, 3, 0), Lib.Look.ARC, "its date in the look's colour");
    Test.assertEqualMessage(Lib.Garden.ink(Lib.Look.LOW, 3, 0), Lib.Look.CREAM, "low light: cream");
    Test.assertEqualMessage(Lib.Garden.ink(Lib.Look.DAILY, 3, 7), 0xE6CFA0, "the daily look: the next colour each day");
    Test.assertEqualMessage(Lib.Garden.scale(0xFF8040, 0.5), 0x7F4020, "a colour at half");
    return true;
}

// The phone's settings (and the menu's, which writes the same properties)
// are taken up, and the menu offers a label for every choice
(:test)
function testGardenSettings(logger as Logger) as Boolean {
    GardenTest.restore();
    Application.Properties.setValue(Lib.Garden.KEY, 1);
    Application.Properties.setValue(Lib.Garden.TIME_KEY, 4);
    Lib.Garden.changedOnPhone();
    var chosen = Lib.Garden.chosen(Plants.REGIONS);
    Test.assertEqualMessage(chosen[0], 1, "the region chosen on the phone");
    Test.assertEqualMessage(chosen[1], 4, "the time's colour chosen on the phone");
    Application.Properties.setValue(Lib.Garden.KEY, 7);
    Lib.Garden.changedOnPhone();
    Test.assertEqualMessage(Lib.Garden.chosen(Plants.REGIONS)[0], 0, "a region the face has not is its first");
    var view = new GardenView();
    var entries = Choices.entries();
    Test.assertEqualMessage(entries.size(), 5, "the look, the region, the time's colour, what it grows with and the steps' goal");
    Test.assertEqualMessage(entries[3][2].size(), Lib.Garden.SOURCES, "every source in the menu");
    Application.Properties.setValue(Lib.Garden.GROWS_KEY, Lib.Garden.HOURS);
    Application.Properties.setValue(Lib.Garden.TARGET_KEY, 7500);
    var grows = Lib.Garden.grows();
    Test.assertEqualMessage(grows[0], Lib.Garden.HOURS, "what it grows with, as chosen");
    Test.assertEqualMessage(grows[1], 7500, "the steps' goal, as chosen");
    Application.Properties.setValue(Lib.Garden.GROWS_KEY, 9);
    Test.assertEqualMessage(Lib.Garden.grows()[0], Lib.Garden.STEPS, "a source the face has not is the steps");
    for (var i = 0; i < entries.size(); i++) {
        Test.assertEqualMessage(entries[i][2].size(), entries[i][3].size(), "a label for every choice");
    }
    Test.assertEqualMessage(entries[1][2].size(), view.bed().choices(), "every region in the menu");
    Test.assertEqualMessage(entries[2][2].size(), Lib.Garden.TIME.size(), "every time colour in the menu");
    Test.assertEqualMessage(Choices.DAILY.size(), Lib.Garden.TIME.size(), "a name for each day's colour");
    GardenTest.restore();
    return true;
}

// A garden that can say whether its pictures and its tables agree
(:test)
class CellsPlot extends Plot {

    function initialize() {
        Plot.initialize();
    }

    // "" when every plant's stages and outlines fill their sheets exactly
    // (the cells of a row end at the sheet's edge and the tallest is its
    // height) and every visitor lies in the region's picture; else what
    // is wrong
    function wrong(region as Number) as String {
        _region = region;
        var at = places();
        _p = null;
        _o = null;
        for (var plant = 0; plant < Plants.COUNT[region]; plant++) {
            var bad = sheets(cells(), Plants.pictures(region, plant), plant * Plants.SIZES, Plants.SIZES, Plants.SHEETS, Lib.Garden.STAGES);
            if (bad.length() == 0 && !at.hasKey("keep")) {       // (the Wreath's outlines are two rows a sheet: its own to check)
                bad = sheets(lines(), Plants.outlines(region, plant), plant * Plants.SIZES, Plants.SIZES, Plants.LINES, Lib.Garden.GROWTH);
            }
            if (bad.length() > 0) {
                return "plant " + plant + ", " + bad;
            }
        }
        _p = null;
        _o = null;
        var all = picture(Plants.visitors(region));
        if (all == null) {
            return "the visitors' picture did not load";
        }
        var v = WatchUi.loadResource(Plants.company(region)) as Array<Array<Array<Number> > >;
        for (var plant = 0; plant < v.size(); plant++) {
            for (var z = 0; z < v[plant].size(); z++) {
                var who = v[plant][z];
                for (var i = 0; i + 7 < who.size(); i += 8) {
                    if (who[i + 4] + who[i + 6] > all.getWidth() || who[i + 5] + who[i + 7] > all.getHeight()) {
                        return "a visitor of plant " + plant + " past the region's picture";
                    }
                }
            }
        }
        return "";
    }

    // One plant's sheets: `sets` sets from set `set`, each firsts.size() sheets over `stages` cells
    function sheets(table as Array<Number>, ids as Array<ResourceId>, set as Number, sets as Number,
                    firsts as Array<Number>, stages as Number) as String {
        for (var z = 0; z < sets; z++) {
            var base = (set + z) * stages;
            for (var n = 0; n < firsts.size(); n++) {
                var sheet = picture(ids[z * firsts.size() + n]);
                if (sheet == null) {
                    return "set " + z + ", sheet " + n + ": the picture did not load";
                }
                var last = (n + 1 < firsts.size()) ? firsts[n + 1] : stages;
                var wide = 0;
                var tall = 0;
                for (var k = firsts[n]; k < last; k++) {
                    var c = cell(table, base + firsts[n], base + k);
                    wide = c[0] + c[1];
                    tall = (c[2] > tall) ? c[2] : tall;
                }
                if (wide != sheet.getWidth() || tall != sheet.getHeight()) {
                    return "set " + z + ", sheet " + n + ": its cells " + wide + " x " + tall + ", the picture " + sheet.getWidth() + " x " + sheet.getHeight();
                }
            }
        }
        return "";
    }
}

// Every picture is the one its table says: a plant's stages several to a sheet
(:test)
function testGardenCells(logger as Logger) as Boolean {
    var bed = new CellsPlot();
    for (var region = 0; region < Plants.REGIONS; region++) {
        var bad = bed.wrong(region);
        Test.assertMessage(bad.length() == 0, "region " + region + ": " + bad);
    }
    return true;
}

// A garden whose pictures the graphics pool has no room for
(:test)
class ShortPlot extends Plot {

    function initialize() {
        Plot.initialize();
    }

    // The pool refused a picture `ago` ms ago
    function refuse(ago as Number) as Void {
        _gap = System.getTimer() - ago;
    }

    function refused() as Boolean {
        return _gap != null;
    }
}

// Where the pool has no room for the pictures (a heavy face or an
// activity's map before this one), the garden is made and drawn without
// them, awake and in standby, by day with its visitors and by night with
// its fireflies, and a minute on it is made again with them
(:test)
function testGardenWithoutPictures(logger as Logger) as Boolean {
    GardenTest.restore();
    var dc = GardenTest.screen();
    var bed = new ShortPlot();
    bed.layout(dc);
    var nights = [false, true] as Array<Boolean>;
    for (var i = 0; i < nights.size(); i++) {
        bed.pin("WED 30", 15600, 10000, i, nights[i]);       // the last stage, with whoever visits it
        bed.refresh();
        bed.refuse(0);
        var frames = 0;
        while (bed.make() && frames < 20) {
            bed.draw(dc);
            frames++;
        }
        bed.draw(dc);
        bed.drawStandby(dc, 0, 0);
        Test.assertMessage(bed.complete() && bed.refused(), "made without its pictures, and so for a minute");
        bed.refuse(60000);
        Test.assertMessage(!bed.complete(), "a minute on, made again");
        frames = 0;
        while (bed.make() && frames < 20) {
            frames++;
        }
        Test.assertMessage(bed.complete() && !bed.refused(), "with its pictures");
        bed.draw(dc);
        bed.drawStandby(dc, 0, 0);
    }
    GardenTest.restore();
    return true;
}

// Asleep, and in the frame that lights a wake, the watch is not asked for
// its settings (after a pause the fēnix 8 takes 170 to 190 ms to answer);
// the frame after a wake's first, a second on, asks afresh
(:test)
function testGardenAsksTheWatchLate(logger as Logger) as Boolean {
    GardenTest.restore();
    var dc = GardenTest.screen();
    var view = new GardenView();
    view.onLayout(dc);
    var bed = view.bed();
    bed.pin("WED 30", 4100, 10000, 0, false);
    var frames = 0;
    do {
        view.onUpdate(dc);
        frames++;
    } while (!bed.complete() && frames < 20);
    view.onUpdate(dc);
    view.setAwake(false);
    Lib.Device._at = System.getTimer() - 60000;          // as after a minute asleep: whoever asks now is answered afresh
    var asked = Lib.Device.asked;
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Device.asked, asked, "a standby frame asks the watch nothing");
    view.onExitSleep();
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Device.asked, asked, "nor does the frame that lights a wake");
    Lib.Device._woke = System.getTimer() - Lib.Device.WAKE - 1;        // the wake's next frame, a second on
    var low = Lib.Device.lowPower();                                     // (the display in low power answers from the held ones)
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Device.asked, low ? asked : asked + 1, "the frame after it asks afresh");
    Lib.Device._woke = null;
    GardenTest.restore();
    return true;
}

// Every region at every stage, by day and in the evening, on several days
// (so every plant has stood in every spot's size), as it is made and
// whole, awake and in standby; then every look and time colour
(:test)
function testGardenDrawsEveryMode(logger as Logger) as Boolean {
    GardenTest.restore();
    var dc = GardenTest.screen();
    var view = new GardenView();
    view.onLayout(dc);
    var bed = view.bed();
    var steps = [0, 2500, 4100, 6500, 8200, 10000, 11700, 13400, 15600] as Array<Number>;
    for (var region = 0; region < Plants.REGIONS; region++) {
        Application.Properties.setValue(Lib.Garden.KEY, region);
        Lib.Garden.changedOnPhone();
        view.reloadSettings();
        Test.assertEqualMessage(bed.region(), region, "the region chosen");
        for (var day = 0; day < Plants.COUNT[region]; day += 3) {
            for (var i = 0; i < steps.size(); i++) {
                var night = (i + day) % 2 == 1;
                bed.pin("WED 30", steps[i], 10000, day, night);
                bed.setClock("23:59");
                Test.assertEqualMessage(bed.stage(), i, "the stage");
                view.onUpdate(dc);                       // the time alone, or the garden as it stood
                var frames = 0;
                while (!bed.complete() && frames < 20) {
                    view.onUpdate(dc);                   // a part a frame
                    frames++;
                }
                Test.assertMessage(bed.complete(), "the garden is made: region " + region + ", day " + day + ", stage " + i);
                Test.assertMessage(frames <= bed.full() + 1, "in a frame a part");
                view.onUpdate(dc);
                view.setAwake(false);
                view.onUpdate(dc);
                view.setAwake(true);
            }
        }
    }
    for (var m = 0; m < Lib.Look.MODES; m++) {
        Application.Storage.setValue(Lib.Look.KEY, m);
        for (var c = 0; c < Lib.Garden.TIME.size(); c++) {
            Application.Properties.setValue(Lib.Garden.TIME_KEY, c);
            Lib.Garden.changedOnPhone();
            Application.Storage.setValue(Lib.Look.KEY, m);     // the phone's change took the look back: the hold again
            view.reloadSettings();
            view.onUpdate(dc);
            view.setAwake(false);
            view.onUpdate(dc);
            view.setAwake(true);
        }
    }
    GardenTest.restore();
    return true;
}

// In the watch's own face editor a frame comes only when the wearer does
// something there, and one the face asks for does not (a fēnix 8,
// 2026-12-31): the editor's first frame is the garden whole, and a region
// chosen there is whole in the one frame that follows. On the wrist a start
// is as it was, the time alone and then the garden a part a frame; the face
// knows the editor from the start it makes and from what it asks of the
// delegate, until the next wake
(:test)
function testGardenWholeInTheEditor(logger as Logger) as Boolean {
    GardenTest.restore();
    Lib.Editor.woke();
    var dc = GardenTest.screen();
    var view = new GardenView();
    view.onLayout(dc);
    var bed = view.bed();
    bed.pin("WED 30", 15600, 10000, 0, false);
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(!bed.complete(), "on the wrist a start is the time alone, then the garden a part a frame");

    Lib.Editor.begun(null);
    Test.assertMessage(!Lib.Editor.on, "a start with nothing said is no editor's");
    Lib.Editor.begun({:launchedFromGlance => true});
    Test.assertMessage(!Lib.Editor.on, "nor one from somewhere else");
    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    Test.assertMessage(Lib.Editor.on, "the editor says so when it starts the face");
    Test.assertMessage(!Lib.Editor.asked(), "and what it asks after is not the first");
    view = new GardenView();
    view.onLayout(dc);
    bed = view.bed();
    for (var region = 0; region < Plants.REGIONS; region++) {
        Application.Properties.setValue(Lib.Garden.KEY, region);
        Lib.Garden.changedOnPhone();
        view.reloadSettings();
        bed.pin("WED 30", 15600, 10000, region, region % 2 == 1);        // the last stage, with whoever visits it
        view.onUpdate(dc);
        Test.assertMessage(bed.complete(), "in the editor region " + region + " is whole in one frame, the first too");
    }

    // a face the editor did not start learns of it from the first thing asked
    view.onExitSleep();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    bed.pin("WED 30", 4100, 10000, 0, false);            // another stage: the garden is to be made again
    view.onUpdate(dc);
    Test.assertMessage(!bed.complete(), "where it is made a part a frame");
    var delegate = new GardenDelegate(view);
    delegate.onWatchFaceConfigEdited({:committed => false}
                                     as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean});
    Test.assertMessage(Lib.Editor.on, "the editor's event says the editor has the face");
    view.onUpdate(dc);
    Test.assertMessage(bed.complete(), "and the next frame is the garden whole");
    Lib.Editor.woke();
    Lib.Device._woke = null;             // onExitSleep told Lib.Device of a wake: none left for the tests after it
    GardenTest.restore();
    return true;
}

// A colour chosen in the editor shows as it is chosen (the owner, 2026-12-31:
// "When I click to choose the color, I expect to see how the color has
// changed"): with another look on, where the time is in the look's own
// colour, the wearer's own look goes on. An event that moves no colour leaves
// the look as it is: the editor's first, sent as its pages open, and a region
// chosen, which every look shows
(:test)
function testGardenEditorColourShows(logger as Logger) as Boolean {
    GardenTest.restore();
    Lib.Editor.woke();
    var dc = GardenTest.screen();
    var view = new GardenView();
    view.onLayout(dc);
    var bed = view.bed();
    var delegate = new GardenDelegate(view);
    var event = {:committed => false} as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?, :committed as Boolean};
    Lib.Look.take(Lib.Look.LOW);                         // a hold: low light, whose time is cream
    view.reloadSettings();
    // the colour moves under the editor's first event: still not taken for a choice made there
    Application.Properties.setValue(Lib.Garden.TIME_KEY, 3);
    Lib.Garden.changedOnPhone();
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(Lib.Garden.chosen(bed.choices())[1], 3, "the colour is taken up");
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "the editor's first event, sent as its pages open, leaves the look as it is");
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "and so does one that moves nothing");
    Application.Properties.setValue(Lib.Garden.KEY, 1);
    Lib.Garden.changedOnPhone();
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(bed.region(), 1, "a region chosen is taken up");
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "and leaves the look: every look shows it");
    // the time's colour as chosen moves between two of the editor's events
    Application.Properties.setValue(Lib.Garden.TIME_KEY, 2);
    Lib.Garden.changedOnPhone();
    delegate.onWatchFaceConfigEdited(event);
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a colour moved: the wearer's own look is on, so it shows");
    Test.assertEqualMessage(Lib.Garden.ink(Lib.Look.mode(), Lib.Garden.chosen(bed.choices())[1], 0), Lib.Garden.TIME[2], "in that colour");
    view.onUpdate(dc);

    // and by the editor's own settings, where they can be set
    var named = null;
    var held = null;
    if (Application has :WatchFaceConfig) {
        var ids = WatchFaceConfig.getIds();
        named = (ids != null && ids.size() > 0) ? ids[0] : null;
        held = WatchFaceConfig.getSettings(named);
    }
    if (held == null) {
        logger.debug("the editor has no settings here");
    } else {
        var accent = held.accentColor;
        var was = (accent != null) ? accent.color : null;
        var want = (was != null && Lib.Garden.timeIndex(was as Number) == 4) ? 1 : 4;
        var colour = new WatchFaceConfig.Color();
        colour.color = Lib.Garden.TIME[want];
        held.accentColor = colour;
        WatchFaceConfig.setSettings(named, held);
        var now = WatchFaceConfig.getSettings(null);
        var kept = (now != null) ? now.accentColor : null;
        if (kept == null || kept.color != Lib.Garden.TIME[want]) {
            logger.debug("the editor's settings can't be set here");
        } else {
            Lib.Look.take(Lib.Look.BRIGHT);              // high visibility: the time white
            view.reloadSettings();
            delegate.onWatchFaceConfigEdited(event);
            Test.assertEqualMessage(Lib.Garden.chosen(bed.choices())[1], want, "the colour chosen in the editor is the face's");
            Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "and the wearer's own look is on, so it shows");
            view.onUpdate(dc);
            logger.debug("a colour chosen in the editor with another look on: shown in the wearer's own look");
        }
        if (was != null) {
            colour.color = was;
            held.accentColor = colour;
        } else {
            held.accentColor = null;
        }
        WatchFaceConfig.setSettings(named, held);
    }
    Lib.Editor.woke();
    GardenTest.restore();
    return true;
}
