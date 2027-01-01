// Installed by designs/gen_opus.py from designs/opus/mc/LateTests.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// A wake that finds a new minute: its first frame is lit from what the bitmap has, and the new digits come after it
(:test)
class LateView extends RoomsView {
    var loads as Number = 0;                 // the pictures and palettes loaded,
    var hid as Number = 0;                   // the frames with an old digit hidden,
    var strokesOf as Number = 0;             // and the digits drawn as lines
    var lit as Boolean = false;              // standby on a lit screen

    function initialize() {
        RoomsView.initialize();
    }

    protected function colours(id as ResourceId) as Array<Number> {
        loads++;
        return RoomsView.colours(id);
    }

    protected function picture(id as ResourceId) as BitmapResource? {
        loads++;
        return RoomsView.picture(id);
    }

    protected function pictured(id as ResourceId) as BitmapResource? {
        loads++;
        return RoomsView.pictured(id);
    }

    protected function without(dc as Dc, map as Graphics.BufferedBitmap) as Void {
        hid++;
        RoomsView.without(dc, map);
    }

    protected function strokes(dc as Dc, p as Number, dx as Number, dy as Number) as Void {
        strokesOf++;
        RoomsView.strokes(dc, p, dx, dy);
    }

    protected function hurried() as Boolean {
        return _dozed && lit;
    }

    function count() as Void {
        loads = 0;
        hid = 0;
        strokesOf = 0;
    }
}

(:test)
module LateTest {

    function settled(hour as Number, minute as Number, twelve as Boolean, dc as Dc) as LateView {
        Application.Properties.setValue(TextureView.MOTION, 1);
        var view = new LateView();
        view.onLayout(dc);
        view.setAwake(true);
        view.show(hour, minute, twelve, 1);
        for (var i = 0; i < 40; i++) {
            view.onUpdate(dc);
        }
        return view;
    }

    // Asleep, a new minute there, and awake again: the frame that lights the face
    function woken(view as LateView, hour as Number, minute as Number, twelve as Boolean, dc as Dc) as Void {
        view.onEnterSleep();
        view.onUpdate(dc);
        view.show(hour, minute, twelve, 1);
        view.onExitSleep();
        view.count();
        view.onUpdate(dc);
    }

    // How many frames on it is behind the time
    function frames(view as LateView, dc as Dc) as Number {
        var n = 0;
        while (view.behindTime() && n < 9) {
            view.onUpdate(dc);
            n++;
        }
        return n;
    }

    function right(view as LateView, hour as Number, minute as Number, twelve as Boolean) as Boolean {
        var want = Rings.places(hour, minute, twelve);
        for (var p = 0; p < 5; p++) {
            if (view.holds(p) != want[p]) {
                return false;
            }
        }
        return !view.plain();
    }
}

(:test)
function testWakeBehindTheTime(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = LateTest.settled(12, 38, false, dc);
    Test.assertMessage(LateTest.right(view, 12, 38, false) && !view.behindTime(), "at rest it has the time");
    LateTest.woken(view, 12, 38, false, dc);
    Test.assertMessage(!view.behindTime(), "the same minute: nothing is behind");
    LateTest.woken(view, 12, 39, false, dc);
    Test.assertMessage(view.behindTime(), "a new one: the first frame is lit without its picture");
    Test.assertEqualMessage(view.holds(3), 8, "the bitmap has the old digit yet");
    Test.assertEqualMessage(view.loads, 0, "nothing is loaded in it");
    Test.assertEqualMessage(view.hid, 1, "the old digit is hidden");
    Test.assertEqualMessage(view.strokesOf, 1, "and the new one is lines");
    Test.assertEqualMessage(LateTest.frames(view, dc), 1, "and one frame on it has the new");
    Test.assertMessage(LateTest.right(view, 12, 39, false), "12:39");
    Test.assertMessage(view.loads >= 1 && view.strokesOf == 1, "its picture then, and no lines");
    LateTest.woken(view, 12, 50, false, dc);
    Test.assertEqualMessage(view.strokesOf, 2, "two in lines");
    view.onUpdate(dc);
    Test.assertMessage(view.behindTime() && view.holds(3) == 0 && view.holds(2) == 3, "two digits: one a frame, the last first");
    Test.assertEqualMessage(LateTest.frames(view, dc), 1, "then the other");
    Test.assertMessage(LateTest.right(view, 12, 50, false), "12:50");
    LateTest.woken(view, 20, 46, false, dc);
    Test.assertEqualMessage(LateTest.frames(view, dc), 4, "all four");
    Test.assertMessage(LateTest.right(view, 20, 46, false), "20:46");
    TextureTest.fresh();
    return true;
}

// The hour alone goes to two digits and back: the ground is drawn again, in the frame after the first
(:test)
function testWakeBehindTheHour(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = LateTest.settled(9, 59, true, dc);
    LateTest.woken(view, 10, 0, true, dc);
    Test.assertMessage(view.behindTime() && view.holds(4) == 9, "the first frame is lit without the ground");
    Test.assertEqualMessage(LateTest.frames(view, dc), 1, "and one frame on it is there");
    Test.assertMessage(LateTest.right(view, 10, 0, true), "10:00");
    LateTest.woken(view, 13, 5, true, dc);
    Test.assertEqualMessage(LateTest.frames(view, dc), 1, "and back");
    Test.assertMessage(LateTest.right(view, 13, 5, true), "1:05");
    TextureTest.fresh();
    return true;
}

// Whatever comes in the middle of it, the time is whole in the end
(:test)
function testWakeBehindCutShort(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = LateTest.settled(12, 38, false, dc);
    // asleep again before the picture came, and another minute
    LateTest.woken(view, 12, 39, false, dc);
    view.onEnterSleep();
    view.onUpdate(dc);
    Test.assertMessage(!view.behindTime(), "asleep it is standby's");
    LateTest.woken(view, 12, 41, false, dc);
    Test.assertEqualMessage(LateTest.frames(view, dc), 2, "two digits behind by then");
    Test.assertMessage(LateTest.right(view, 12, 41, false), "12:41");
    // a hold in the frame between
    LateTest.woken(view, 12, 57, false, dc);
    view.press(System.getDeviceSettings().screenWidth / 2, System.getDeviceSettings().screenWidth / 2);
    view.onUpdate(dc);
    Test.assertMessage(view.fluttering(), "a hold runs");
    Test.assertMessage(!view.behindTime() && LateTest.right(view, 12, 57, false), "and has both digits at once");
    TextureTest.settle(view, dc);
    for (var i = 0; i < 90; i++) {
        view.onUpdate(dc);
    }
    Test.assertMessage(LateTest.right(view, 12, 57, false), "12:57 after it");
    // the minute turns between the first frame and the next
    LateTest.woken(view, 12, 48, false, dc);
    view.show(12, 49, false, 1);
    Test.assertMessage(LateTest.frames(view, dc) <= 2, "it catches up");
    Test.assertMessage(LateTest.right(view, 12, 49, false), "12:49");
    // and taken away in the middle of it
    LateTest.woken(view, 12, 50, false, dc);
    view.onHide();
    view.onShow();
    Test.assertMessage(LateTest.frames(view, dc) <= 2 && LateTest.right(view, 12, 50, false), "12:50");
    TextureTest.fresh();
    return true;
}

// The light changed in a sleep: the first frame is in the colours it had, and the next has the new ones
(:test)
function testWakeBehindTheLight(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = LateTest.settled(12, 38, false, dc);
    var up = Hours.rise;
    var down = Hours.set;
    view.show(12, 38, false, 0);
    for (var i = 0; i < 9; i++) {
        view.onUpdate(dc);
    }
    view.onEnterSleep();
    view.onUpdate(dc);
    var was = Hours.colouring();
    var days = [[1, 2], [1, 1438], [Hours.minute() < 1 ? 1 : Hours.minute(), 1439]] as Array<Array<Number> >;
    for (var i = 0; i < days.size() && Hours.colouring() == was; i++) {
        Hours.take(days[i][0], days[i][1]);
    }
    view.show(12, 39, false, 0);
    view.onExitSleep();
    view.count();
    view.onUpdate(dc);
    Test.assertMessage(Hours.colouring() != was, "another light");
    Test.assertMessage(view.behindTime() && view.loads == 0, "the first frame loads nothing for it");
    view.onUpdate(dc);
    Test.assertMessage(view.loads >= 2 && LateTest.right(view, 12, 39, false), "the next has the digit and the colours");
    Hours.rise = up;
    Hours.set = down;
    TextureTest.fresh();
    return true;
}

// Standby on a screen lit already, on the way to a wake
(:test)
function testStandbyHurried(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = LateTest.settled(12, 38, false, dc);
    view.lit = true;
    view.show(12, 39, false, 1);
    view.onEnterSleep();
    view.count();
    view.onUpdate(dc);
    Test.assertMessage(view.loads > 0 && view.strokesOf == 0, "a sleep's own first frame has the pictures");
    view.show(12, 40, false, 1);
    view.count();
    view.onUpdate(dc);
    Test.assertMessage(view.loads == 0 && view.strokesOf == 2, "a lit one after it has lines for what is new");
    view.lit = false;
    view.count();
    view.onUpdate(dc);
    Test.assertMessage(view.loads == 2 && view.strokesOf == 0, "a dim one has the pictures");
    TextureTest.fresh();
    return true;
}

// A face that says whether the frame just drawn left anything for one after: of the ground, of the time, of its own
// (the branch, the sea, the rooms) or of a Pro's readings
(:test)
class WholeView extends RoomsView {
    var left as Boolean = false;

    function initialize() {
        RoomsView.initialize();
    }

    protected function also(dc as Dc, map as Graphics.BufferedBitmap, step as Number, lighting as Boolean) as Boolean {
        left = RoomsView.also(dc, map, step, lighting);
        return left;
    }

    protected function atop(dc as Dc, palette as Array<Number>, lighting as Boolean) as Boolean {
        var more = RoomsView.atop(dc, palette, lighting);
        left = left || more;
        return more;
    }

    function wants() as Boolean {
        return left || owing() || owes() || behindTime() || fluttering() || comingDown();
    }
}

// In the watch's own face editor a frame comes only when the wearer does something there, and one the face asks for
// does not. So the editor's first frame is all of the face: the ground with the time, the face's own over it and a
// Pro's readings on their shades, each of which has a frame of its own on the wrist. A colouring chosen there is whole
// in the one frame that follows, and so is a wake's new minute, which on the wrist is lines first
(:test)
function testOpusWholeInTheEditor(logger as Logger) as Boolean {
    TextureTest.fresh();
    Application.Properties.setValue(TextureView.MOTION, 1);
    var dc = TextureTest.screen();
    Lib.Editor.woke();
    var view = new WholeView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, 1);
    view.onUpdate(dc);
    Test.assertMessage(view.wants(), "on the wrist a start's first frame is the time's alone");

    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    view = new WholeView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, 1);
    view.onUpdate(dc);
    Test.assertMessage(!view.plain() && !view.wants(), "in the editor the first frame is all of it");
    for (var look = 0; look < Face.PALETTES; look++) {
        view.show(12, 38, false, look);
        view.onUpdate(dc);
        Test.assertMessage(!view.wants(), "and so is the one after a colouring or a look is chosen: " + look);
    }
    view.show(12, 38, false, 1);
    view.onUpdate(dc);
    // asleep, a new minute, a wake, and the editor asks before its frame
    view.onEnterSleep();
    view.onUpdate(dc);
    view.show(12, 49, false, 1);
    view.onExitSleep();
    Test.assertMessage(!Lib.Editor.on, "a wake is the wrist again");
    Lib.Editor.asked();
    view.onUpdate(dc);
    Test.assertMessage(!view.wants() && view.holds(2) == 4 && view.holds(3) == 9, "a wake's new minute there has its digits at once");
    Lib.Editor.woke();
    TextureTest.fresh();
    return true;
}
