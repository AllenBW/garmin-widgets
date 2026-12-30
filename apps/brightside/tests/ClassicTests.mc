// Installed by designs/gen_classic.py from designs/classic/tests/ClassicTests.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// What every classical face is held to: the geometry the shadows rest on, the
// clock between its seconds, the settings, and the face drawn in every state.
(:test)
module ClassicTest {

    function screen() as Dc {
        var settings = System.getDeviceSettings();
        return (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
                as Graphics.BufferedBitmap).getDc();
    }

    function near(a as Numeric, b as Numeric, by as Float) as Boolean {
        var d = a - b;
        return d < by && d > -by;
    }

    // As a new face has them
    function fresh() as Void {
        Application.Properties.setValue(Looks.COLOUR, 0);
        Application.Properties.setValue(Looks.SECONDS, 0);
        Lib.Look.take(Lib.Look.YOURS);
        Lib.Look.changedAt = null;
        Lib.Pool.refusedAt = null;
    }

    // A shape's area
    function area(p as Array<Graphics.Point2D>) as Float {
        var sum = 0.0;
        for (var i = 0; i < p.size(); i++) {
            var q = p[(i + 1) % p.size()];
            sum += p[i][0] * q[1] - q[0] * p[i][1];
        }
        return (((sum < 0) ? -sum : sum) / 2.0).toFloat();
    }

    // Drawn until the picture is in
    function settle(view as ClassicView, dc as Dc) as Void {
        for (var i = 0; i < 12; i++) {
            view.onUpdate(dc);
        }
    }
}

// The hands point where a watch's do, the hour hand creeping with the minutes
(:test)
function testClassicAngles(logger as Logger) as Boolean {
    var at = Hands.angles(0, 0, 0);
    Test.assertMessage(ClassicTest.near(at[0], 0.0, 0.01) && ClassicTest.near(at[1], 0.0, 0.01), "midnight: both up");
    at = Hands.angles(15, 30, 0);
    Test.assertMessage(ClassicTest.near(at[0], 105.0, 0.01) && ClassicTest.near(at[1], 180.0, 0.01), "15:30: half way from three to four");
    at = Hands.angles(23, 59, 50);
    Test.assertMessage(at[0] < 360.0 && at[0] > 359.8 && at[1] < 360.0 && at[1] > 358.9, "the last ten seconds of the day stay short of twelve");
    var u = Geo.along(90.0);
    Test.assertMessage(ClassicTest.near(u[0], 1.0, 0.001) && ClassicTest.near(u[1], 0.0, 0.001), "a quarter round is to the right");
    return true;
}

// Every hand is one Geo can cut a shadow to: it never widens again once it
// has narrowed, and it stays on the dial
(:test)
function testClassicHandsAreConvex(logger as Logger) as Boolean {
    var all = [Face.HOUR, Face.MINUTE, Face.HOUR_GLOW, Face.MINUTE_GLOW] as Array<Array<Float> >;
    for (var i = 0; i < all.size(); i++) {
        var o = all[i];
        for (var j = 4; j < o.size(); j += 2) {
            var was = (o[j - 1] - o[j - 3]) / (o[j - 2] - o[j - 4]);
            var now = (o[j + 1] - o[j - 1]) / (o[j] - o[j - 2]);
            Test.assertMessage(now <= was + 0.0001, "hand " + i + " widens again at corner " + (j / 2));
        }
        Test.assertMessage(o.size() == 0 || o[o.size() - 2] < 0.48, "hand " + i + " stays inside the rim");
    }
    return true;
}

// A shadow cut to a hand lies on that hand, all of it, and one that misses it is nothing
(:test)
function testClassicShadowKeepsToItsHand(logger as Logger) as Boolean {
    var up = Geo.along(20.0);
    var edges = Geo.edges(Geo.turned(Face.HOUR, up, 227.0, 227.0, 454.0, 0.0));
    var cut = Geo.clip(Geo.turned(Face.MINUTE, Geo.along(26.0), 231.0, 232.0, 454.0, 0.0), edges);
    Test.assertMessage(cut.size() > 2, "two hands six degrees apart: a shadow falls");
    for (var i = 0; i < cut.size(); i++) {
        for (var j = 0; j < edges.size(); j += 3) {
            var size = Math.sqrt(edges[j] * edges[j] + edges[j + 1] * edges[j + 1]);
            Test.assertMessage((edges[j] * cut[i][0] + edges[j + 1] * cut[i][1] + edges[j + 2]) / size > -0.05, "corner " + i + " lies on the hand");
        }
    }
    var far = [[10.0, 10.0], [20.0, 10.0], [20.0, 20.0]] as Array<Graphics.Point2D>;
    Test.assertMessage(Geo.clip(far, edges).size() < 3, "and off the hand nothing is drawn");
    return true;
}

// The second hand's shadow: on the dial it is broken where a hand lies over it
(:test)
function testClassicShadowBreaksAtAHand(logger as Logger) as Boolean {
    var edges = Geo.edges(Geo.turned(Face.HOUR, Geo.along(0.0), 227.0, 227.0, 454.0, 0.0));
    var on = Geo.span(edges, 227.0, 227.0, Geo.along(0.0), 0.0, 200.0);
    Test.assertMessage(on != null, "along the hour hand it lies on it");
    if (on != null) {
        Test.assertMessage(ClassicTest.near(on[1], Face.HOUR[Face.HOUR.size() - 2] * 454.0, 1.0), "as far as its tip");
        var left = Geo.without([[0.0, 200.0]] as Array<[Float, Float]>, on);
        Test.assertEqualMessage(left.size(), 1, "and on the dial past it");
        Test.assertMessage(ClassicTest.near(left[0][0], on[1], 0.01), "from the tip on");
    }
    Test.assertMessage(Geo.span(edges, 300.0, 227.0, Geo.along(0.0), 0.0, 200.0) == null, "a line beside the hand is not on it");
    var two = Geo.without([[0.0, 100.0]] as Array<[Float, Float]>, [40.0, 60.0]);
    Test.assertEqualMessage(two.size(), 2, "a hand across the middle leaves both ends");
    return true;
}

// The second hand's two motions
(:test)
function testClassicSecondHand(logger as Logger) as Boolean {
    Test.assertMessage(ClassicTest.near(Seconds.at(15500.0, Seconds.SWEEP), 93.0, 0.01), "sweeping, half way between two seconds");
    Test.assertMessage(ClassicTest.near(Seconds.at(15500.0, Seconds.TICK), 90.0, 0.01), "ticking, still on the second");
    Test.assertMessage(ClassicTest.near(Seconds.at(15000.0, Seconds.TICK), 84.0, 0.01), "a tick starts where the last one stood");
    var most = 0.0;
    for (var t = 0; t < 1000; t += 10) {
        var a = Seconds.at(15000.0 + t, Seconds.TICK);
        most = (a > most) ? a : most;
    }
    Test.assertMessage(most > 90.2 && most < 91.0, "it runs a hair past, no more: " + most);
    return true;
}

// The clock gives whole seconds: seen between two frames, the hand keeps its
// place between them, never goes back, and is never two seconds from it
(:test)
function testClassicClockBetweenSeconds(logger as Logger) as Boolean {
    var view = new ClassicView();
    var last = -1.0;
    for (var t = 0; t < 6000; t += 50) {               // the clock's seconds turn 430 ms into each of the watch's
        view.tell(500000 + t, 20 + (t + 570) / 1000);
        var ms = view.into();
        Test.assertMessage(ms >= last, "forward at " + t + ": " + ms + " after " + last);
        Test.assertMessage(ClassicTest.near(ms, 20570.0 + t, 620.0), "near the truth at " + t);
        if (t > 3000) {
            Test.assertMessage(ClassicTest.near(ms, 20570.0 + t, 80.0), "and close to it after three seconds: " + ms);
        }
        last = ms;
    }
    view.tell(560000, 20 + 570 / 1000);                // a minute on, not a frame between
    Test.assertMessage(ClassicTest.near(view.into(), 20570.0, 80.0), "kept over a minute asleep: " + view.into());
    return true;
}

// The watch's clock set back while it slept: the hand slows, and never turns back
(:test)
function testClassicClockSetBack(logger as Logger) as Boolean {
    for (var ahead = 100; ahead <= 900; ahead += 200) {
        var view = new ClassicView();
        for (var t = 0; t < 4000; t += 50) {
            view.tell(100000 + t, (10000 + t) / 1000);
        }
        var last = -1.0;
        for (var t = 0; t < 6000; t += 50) {
            view.tell(160000 + t, (10000 - ahead + t) / 1000);
            var ms = view.into();
            Test.assertMessage(ms >= last, ahead + " ms ahead, at " + t + ": " + ms + " after " + last);
            last = ms;
        }
        Test.assertMessage(ClassicTest.near(last, 15950.0 - ahead, 120.0), ahead + " ms ahead: right again after six seconds, " + last);
    }
    return true;
}

// A hand's faces are drawn in bands side by side: together they are the whole
// side, with nothing filled twice (an edge filled over itself turns to steps)
(:test)
function testClassicBandsMeet(logger as Logger) as Boolean {
    var all = [Face.HOUR, Face.MINUTE] as Array<Array<Float> >;
    for (var i = 0; i < all.size(); i++) {
        var o = all[i];
        var tip = o[o.size() - 2];
        for (var j = 0; j < o.size(); j += 2) {
            Test.assertMessage(ClassicTest.near(Geo.half(o, o[j]), o[j + 1], 0.0001), "as wide as its outline at corner " + (j / 2));
        }
        var u = Geo.along(0.0);
        var whole = ClassicTest.area(Geo.side(o, u, 0.0, 0.0, 454.0, 1, o[0], tip));
        var parts = ClassicTest.area(Geo.side(o, u, 0.0, 0.0, 454.0, 1, o[0], tip * 0.3)) + ClassicTest.area(Geo.side(o, u, 0.0, 0.0, 454.0, 1, tip * 0.3, tip * 0.6)) + ClassicTest.area(Geo.side(o, u, 0.0, 0.0, 454.0, 1, tip * 0.6, tip));
        Test.assertMessage(whole > 20.0 && ClassicTest.near(whole, parts, 0.5), "hand " + i + ": " + whole + " whole, " + parts + " in bands");
    }
    return true;
}

// A small second hand (Well) is told when a hand lies over it
(:test)
function testClassicSmallSeconds(logger as Logger) as Boolean {
    if (Face.WELL.size() == 0) {
        return true;
    }
    Test.assertMessage(Well.under(180.0) && Well.under(197.0) && Well.under(163.0), "a hand near six lies over it");
    Test.assertMessage(!Well.under(0.0) && !Well.under(90.0) && !Well.under(270.0), "one elsewhere doesn't");
    var reach = Math.toDegrees(Math.asin((Face.WELL[1] + 0.02) / Face.WELL[0])).toFloat();
    Test.assertMessage(!Well.under(180.0 - 60.0) && Well.under(180.0 - reach) && Well.under(180.0 + reach), "to where it can touch: " + reach);
    Test.assertMessage(Face.WELL[0] + Face.WELL[1] < 0.45, "it lies inside the minutes");
    return true;
}

// White is drawn: with a full alpha it would be -1, the transparent colour
(:test)
function testClassicWhiteIsDrawn(logger as Logger) as Boolean {
    Test.assertMessage(Light.full(0xFFFFFF) != Graphics.COLOR_TRANSPARENT, "white is not the transparent colour");
    Test.assertMessage(Light.full(0x000000) == Light.OPAQUE, "black is all there");
    return true;
}

// The settings, their ranges, and the looks
(:test)
function testClassicSettings(logger as Logger) as Boolean {
    ClassicTest.fresh();
    Test.assertEqualMessage(Looks.paper().finish, 0, "a new face opens on its first dial");
    Application.Properties.setValue(Looks.COLOUR, 1);
    Looks.changedOnPhone();
    Test.assertEqualMessage(Looks.paper().finish, 1, "the dial chosen on the phone");
    Application.Properties.setValue(Looks.COLOUR, 99);
    Test.assertEqualMessage(Looks.number(Looks.COLOUR, Face.FINISHES), 0, "a number there is no dial for is the first");
    for (var i = 0; i < Lib.Look.MODES; i++) {
        Lib.Look.take(i);
        var paper = Looks.paper();
        Test.assertMessage(paper.finish >= -1 && paper.finish < Face.FINISHES, "look " + i + " has a dial or none");
        Test.assertMessage(paper.marks.size() > 1 && paper.hands.size() > 1 && paper.pin.size() > 1, "and metals");
        Test.assertMessage(!Looks.title().equals(""), "and a name");
    }
    Test.assertEqualMessage(Face.NAMES.size(), Face.FINISHES, "a name for each dial");
    ClassicTest.fresh();
    return true;
}

// The face drawn in every state: each dial and look, at times when the hands
// cross, cover each other and stand alone; the name up; standby
(:test)
function testClassicDrawsEveryState(logger as Logger) as Boolean {
    ClassicTest.fresh();
    var dc = ClassicTest.screen();
    var view = new ClassicView();
    view.onLayout(dc);
    view.setAwake(true);
    var times = [[10, 9, 36000], [12, 0, 0], [6, 33, 18000], [1, 5, 5400], [23, 59, 59900]] as Array<Array<Number> >;
    for (var i = 0; i < Face.FINISHES; i++) {
        view.setPaper(Face.paper(i), Seconds.SWEEP);
        ClassicTest.settle(view, dc);
        Test.assertMessage(view.finished(), "dial " + i + "'s picture is in");
        for (var j = 0; j < times.size(); j++) {
            view.setTime(times[j][0], times[j][1], times[j][2]);
            view.onUpdate(dc);
        }
    }
    for (var i = 0; i < Lib.Look.MODES; i++) {
        Lib.Look.take(i);
        view.reloadSettings();
        ClassicTest.settle(view, dc);
        Lib.Look.changedAt = System.getTimer();
        view.onUpdate(dc);
        Lib.Look.changedAt = null;
        view.setAwake(false);
        view.onUpdate(dc);
        view.setAwake(true);
    }
    view.setPaper(Face.paper(0), Seconds.OFF);
    ClassicTest.settle(view, dc);
    ClassicTest.fresh();
    return true;
}

// The graphics pool full: the face still draws, and comes back when there is room
(:test)
function testNoRoomInThePool(logger as Logger) as Boolean {
    ClassicTest.fresh();
    var dc = ClassicTest.screen();
    var view = new ClassicView();
    view.onLayout(dc);
    view.setAwake(true);
    var full = Lib.Pool.fill();
    view.onUpdate(dc);
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(full.size() > 0, "the pool was filled");
    view.setAwake(false);
    view.onUpdate(dc);
    view.onUpdate(dc);
    full = [] as Array<Object>;
    ClassicTest.fresh();
    return true;
}
