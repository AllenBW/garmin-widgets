// Installed by designs/gen_opus.py from designs/opus/mc/RoomsTests.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Lang;
import Toybox.Test;
import Toybox.WatchUi;

// The rooms that switch from one digit to the next are the ones that differ, and only those
(:test)
function testRoomsSwitch(logger as Logger) as Boolean {
    for (var a = 0; a < 10; a++) {
        for (var b = 0; b < 10; b++) {
            var lit = RoomsView.BITS[a].toCharArray();
            var some = RoomsView.switches(a, b);
            var offs = true;
            for (var i = 0; i < some.size(); i++) {
                var on = lit[some[i]] == '1';
                Test.assertMessage(offs || !on, "the lights go off before any goes on");
                offs = on;
                lit[some[i]] = on ? '0' : '1';
            }
            var want = RoomsView.BITS[b].toCharArray();
            for (var i = 0; i < 15; i++) {
                Test.assertMessage(lit[i] == want[i], a + " to " + b + ": window " + i);
            }
            Test.assertMessage((a == b) == (some.size() == 0), "no switch for no change, and one at least for any");
        }
    }
    return true;
}

// The rooms that move: every one's strip loads and is a pane's size, they move for a while and stop, and a hold in the
// middle of it leaves the next colouring's bitmap as it should be
(:test)
function testRoomsMove(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var w = dc.getWidth();
    for (var n = 0; n < Face.MOVING.size(); n++) {
        var strip = WatchUi.loadResource(Face.moments(n)) as BitmapResource;
        Test.assertMessage(strip.getWidth() > w / 16 && strip.getWidth() < RoomsView.CELL_X * w, "a pane wide: " + n);
        Test.assertMessage(strip.getHeight() % RoomsView.MOMENTS == 0 && strip.getHeight() / RoomsView.MOMENTS < RoomsView.CELL_Y * w, "and its moments a pane high: " + n);
    }
    Application.Properties.setValue(TextureView.MOTION, 1);
    var view = new RoomsView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, 1);
    for (var i = 0; i < 8; i++) {
        view.onUpdate(dc);                   // all of it drawn, whatever is laid over it too
    }
    Test.assertEqualMessage(view.lights(), 0, "nothing before a wake");
    view.stirRooms();
    var n = 0;
    do {
        view.onUpdate(dc);
        n++;
    } while (view.living() && n < 300);
    logger.debug("rooms that move at 12:38: " + view.lights() + ", " + n + " frames");
    Test.assertMessage(view.lights() > 5, "some of the lit rooms move: " + view.lights());
    Test.assertMessage(n > 20 && n < 300, "and stop: " + n);
    view.stirRooms();
    for (var i = 0; i < 6; i++) {
        view.onUpdate(dc);
    }
    Test.assertMessage(view.living(), "again");
    view.press(10, 10);
    view.onUpdate(dc);
    TextureTest.fresh();
    return !view.plain();
}

// The rooms that move are those lit now, also after a change that draws the ground again: 9:59 to 10:00 and 12:59 to 1:00
// on a 12-hour watch. One left over from the time before would light a window of another digit.
(:test)
function testRoomsOfThisTime(logger as Logger) as Boolean {
    Application.Properties.setValue(TextureView.MOTION, 1);
    var dc = TextureTest.screen();
    var view = new RoomsView();
    view.onLayout(dc);
    view.setAwake(true);
    var times = [[9, 59], [10, 0], [12, 59], [1, 0], [1, 1]] as Array<Array<Number> >;
    for (var i = 0; i < times.size(); i++) {
        view.show(times[i][0], times[i][1], true, 1);
        view.stirRooms();
        for (var n = 0; n < 45; n++) {
            view.onUpdate(dc);
        }
        var moving = view.stirred();
        Test.assertMessage(moving.size() > 0, "some move at " + times[i]);
        for (var n = 0; n < Face.MOVING.size(); n++) {
            Test.assertMessage(view.litAt(Face.MOVING[n] % 16, Face.MOVING[n] / 16) == (moving.indexOf(n) >= 0), "the lit ones, at " + times[i] + ": " + n);
        }
    }
    TextureTest.fresh();
    return !view.plain();
}

// Every moving room has a clock of its own: each goes through all of its round, one moment after another, and how far two
// are apart does not stay as it was
(:test)
function testRoomsOwnClocks(logger as Logger) as Boolean {
    Application.Properties.setValue(TextureView.MOTION, 1);
    var dc = TextureTest.screen();
    var view = new RoomsView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, 1);
    view.stirRooms();
    for (var i = 0; i < 40; i++) {
        view.onUpdate(dc);                   // every strip loaded, one a frame
    }
    var of = RoomsView.MOMENTS;
    var last = view.moments();
    var n = last.size();
    var been = new [n] as Array<Number>;
    var apart = new [n] as Array<Number>;
    for (var i = 0; i < n; i++) {
        Test.assertMessage(last[i] >= 0 && last[i] < of, "begun: " + i);
        been[i] = 1 << last[i];
        apart[i] = 0;
    }
    for (var f = 0; f < 70; f++) {
        view.onUpdate(dc);
        var now = view.moments();
        for (var i = 0; i < n; i++) {
            Test.assertMessage(now[i] == last[i] || now[i] == (last[i] + 1) % of, "one after another: " + i);
            been[i] |= 1 << now[i];
            apart[i] |= 1 << ((now[i] - now[0] + of) % of);
        }
        last = now;
    }
    var drifted = 0;
    for (var i = 0; i < n; i++) {
        Test.assertEqualMessage(been[i], (1 << of) - 1, "all of its round: " + i);
        var ways = 0;
        for (var k = 0; k < of; k++) {
            ways += (apart[i] >> k) & 1;
        }
        drifted += (ways > 2) ? 1 : 0;       // two in step are one or two moments apart, never more
    }
    logger.debug(n + " rooms, out of step with the first: " + drifted);
    Test.assertMessage(drifted * 2 > n, "most drift: " + drifted + " of " + n);
    TextureTest.fresh();
    return !view.plain();
}

// A night owl's lamp comes on once the time has long been lit, goes through its visit and goes out; the wrist going down
// puts it out at once; and with nothing to move none comes. No time lights a window of theirs.
(:test)
function testNightOwls(logger as Logger) as Boolean {
    Application.Properties.setValue(TextureView.MOTION, 1);
    var dc = TextureTest.screen();
    var view = new RoomsView();
    view.onLayout(dc);
    view.setAwake(true);
    for (var h = 0; h < 24; h++) {
        view.show(h, (h * 7) % 60, (h % 2) == 1, 1);
        view.onUpdate(dc);
        for (var n = 0; n < Face.OWLS.size(); n++) {
            Test.assertMessage(!view.litAt(Face.OWLS[n] % 16, Face.OWLS[n] / 16), "never the time's: " + n + " at " + h);
        }
    }
    for (var n = 0; n < Face.OWLS.size(); n++) {
        var strip = WatchUi.loadResource(Face.visit(n)) as BitmapResource;
        Test.assertEqualMessage(strip.getHeight() % (RoomsView.VISIT + 1), 0, "its moments and the dark: " + n);
        strip = null;
        view.stirRooms();
        view.visited(n);
        var from = -1;
        var to = -1;
        var most = -1;
        for (var f = 0; f < 118; f++) {      // 100 ms each here
            view.onUpdate(dc);
            var at = view.owlAt();
            if (at >= 0) {
                from = (from < 0) ? f : from;
                to = f;
                most = (at > most) ? at : most;
            }
        }
        logger.debug("night owl " + n + ": frames " + from + " to " + to);
        Test.assertMessage(from * 100 >= RoomsView.LATE, "not before the time is read: " + from);
        Test.assertEqualMessage(most, RoomsView.VISIT - 1, "all of its visit: " + n);
        Test.assertEqualMessage(view.owlAt(), -1, "and its lamp out again: " + n);
    }
    view.stirRooms();
    view.visited(2);
    for (var f = 0; f < 118 && view.owlAt() < 3; f++) {
        view.onUpdate(dc);
    }
    Test.assertEqualMessage(view.owlAt(), 3, "a lamp on");
    view.onEnterSleep();
    Test.assertEqualMessage(view.owlAt(), -1, "out as the wrist goes down");
    TextureTest.fresh();
    return !view.plain() && !view.owing();
}

// In the watch's own face editor nothing moves, for none of its frames would come: the rooms stand as they are, and a
// night owl's lamp is off
(:test)
function testRoomsStillInTheEditor(logger as Logger) as Boolean {
    Application.Properties.setValue(TextureView.MOTION, 1);
    var dc = TextureTest.screen();
    Lib.Editor.woke();
    var view = new RoomsView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, 1);
    for (var i = 0; i < 8; i++) {
        view.onUpdate(dc);
    }
    view.stirRooms();
    view.visited(0);
    for (var i = 0; i < 60 && view.owlAt() < 0; i++) {
        view.onUpdate(dc);
    }
    Test.assertMessage(view.living() && view.owlAt() >= 0, "on the wrist the rooms move, and a night owl has a lamp on");
    Lib.Editor.asked();
    view.onUpdate(dc);
    Test.assertMessage(!view.living() && view.owlAt() < 0, "in the editor they stand still, and its lamp is off");
    var were = view.moments();
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(TextureTest.same(were, view.moments()), "and stay so");
    Lib.Editor.woke();
    TextureTest.fresh();
    return !view.plain();
}
