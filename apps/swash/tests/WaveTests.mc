// Installed by designs/gen_opus.py from designs/opus/mc/WaveTests.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Lang;
import Toybox.Test;
import Toybox.WatchUi;

// A wave: in from out of sight to its top, out again to where the hour has the sea, and no jump on the way
(:test)
function testWaveFront(logger as Logger) as Boolean {
    var tops = [WaveView.WHOLE, WaveView.HALF] as Array<Float>;
    for (var i = 0; i < tops.size(); i++) {
        var to = WaveView.tide(38);
        var was = WaveView.AWAY;
        for (var t = 0; t <= WaveView.LASTS; t += 20) {
            var f = (t < WaveView.UP) ? WaveView.front(t, tops[i]) : WaveView.back(t, tops[i], to);
            Test.assertMessage((f - was).abs() < 0.05, "no jump at " + t + ": " + was + " to " + f);
            Test.assertMessage(t > WaveView.UP || f >= was - 0.0001, "it only comes in, at " + t);
            Test.assertMessage(t <= WaveView.UP || f <= was + 0.0001, "and only goes out, at " + t);
            was = f;
        }
        Test.assertMessage((was - to).abs() < 0.001, "and lies where the hour has it: " + was);
    }
    var last = 0.0;
    for (var t = 0; t <= WaveView.LAPS; t += 20) {
        var f = WaveView.swell(t);
        Test.assertMessage((f - last).abs() < 0.01 && f >= 0.0 && f <= WaveView.SWELL + 0.001, "a swell is small and has no jump, at " + t);
        last = f;
    }
    Test.assertMessage(last.abs() < 0.001, "and ends at rest: " + last);
    return true;
}

// The tide: in through the hour, from under the minutes' row to over it, and never on the hours' row at rest
(:test)
function testWaveTide(logger as Logger) as Boolean {
    var was = 0.0;
    for (var m = 0; m < 60; m++) {
        var f = WaveView.tide(m);
        Test.assertMessage(f > was, "higher each minute: " + m);
        was = f;
    }
    var w = TextureTest.screen().getWidth();
    var boxes = Face.boxes(w);
    Test.assertMessage((1.0 - was) * w < boxes[5] + 0.12 * w, "over the minutes' row by the end");
    Test.assertMessage((1.0 - was) * w > boxes[1] + 0.25 * w, "and under the hours'");
    Test.assertMessage(WaveView.HALF > WaveView.HIGH, "a minute's wave comes higher than the tide");
    return true;
}

// The sand: all of it as under water beneath the highest wave, and as the tide has it when the wave has gone and it has dried
(:test)
function testWavePalette(logger as Logger) as Boolean {
    var view = new WaveView();
    var dry = WatchUi.loadResource(Face.rest(1)) as Array<Number>;
    var soaks = WatchUi.loadResource(Face.lifts(1)) as Array<Array<Number> >;
    var to = dry.slice(0, null);
    for (var t = WaveView.UP; t <= WaveView.LASTS; t += 50) {
        view.paint(to, dry, soaks, WaveView.back(t, WaveView.WHOLE, WaveView.AWAY), t, WaveView.LASTS, t == WaveView.UP);
        if (t == WaveView.UP + 50) {
            for (var i = Face.GROUND; i < Face.FIGURE + Face.GROUPS * Face.GROUP; i++) {
                Test.assertMessage(to[i] == soaks[1][i], "all under water at its top: " + i);
            }
        }
    }
    Test.assertMessage(TextureTest.same(to, dry), "dry when it has gone");
    return true;
}

// A view with the sea in, at a time. In a module that is (:test) whole, as TextureTest is: a build without the tests has neither
(:test)
module WaveTest {
    function at(hour as Number, minute as Number, twelve as Boolean) as WaveView {
        Application.Properties.setValue(TextureView.MOTION, 1);
        var dc = TextureTest.screen();
        var view = new WaveView();
        view.onLayout(dc);
        view.setAwake(true);
        view.show(hour, minute, twelve, 1);
        for (var i = 0; i < 200 && (!view.afloat() || view.washing()); i++) {
            view.onUpdate(dc);
        }
        return view;
    }
}

// A start: the sea comes in to where the hour has it, and stops; and a wake's swells begin and end
(:test)
function testWaveOnAWake(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = WaveTest.at(12, 38, false);
    Test.assertMessage(view.afloat() && !view.washing(), "the sea is in, and still");
    Test.assertMessage((view.level() - WaveView.tide(38)).abs() < 0.001, "where the hour has it: " + view.level());
    view.wash();
    var n = 0;
    while (view.washing() && n < 200) {
        view.onUpdate(dc);
        n++;
    }
    Test.assertMessage(n > 10 && n < 200, "a wake's swells end: " + n);
    Test.assertMessage((view.level() - WaveView.tide(38)).abs() < 0.001, "and it lies where it lay");
    TextureTest.fresh();
    return !view.plain();
}

// A minute's wave, an hour's, and one that fills a place (9:59 to 10:00): each leaves the time that is, drawn whole, and the
// tide where it belongs
(:test)
function testWaveWrites(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var times = [[12, 38, 12, 39], [12, 59, 13, 0], [9, 59, 10, 0], [12, 59, 1, 0]] as Array<Array<Number> >;
    var view = WaveTest.at(12, 38, false);        // one face for all of them: each holds its pictures
    for (var i = 0; i < times.size(); i++) {
        var t = times[i];
        var twelve = i >= 2;
        view.show(t[0], t[1], twelve, 1);
        view.onUpdate(dc);
        view.onUpdate(dc);
        view.setMoving(true);
        view.show(t[2], t[3], twelve, 1);
        view.onUpdate(dc);
        Test.assertMessage(view.comingDown(), "a wave comes for " + t[2] + ":" + t[3]);
        for (var n = 0; n < 12 && view.comingDown(); n++) {
            view.onUpdate(dc);
        }
        view.setMoving(false);
        Test.assertMessage(!view.comingDown() && !view.plain() && !view.owing(), "and is gone");
        view.onUpdate(dc);
        Test.assertMessage((view.level() - WaveView.tide(t[3])).abs() < 0.001, "the tide is the new minute's: " + view.level());
        Test.assertMessage(view.wrote(), "what is in the bitmap is the time");
    }
    TextureTest.fresh();
    return true;
}

// With the setting off the sea is there at once, still, and where the hour has it
(:test)
function testWaveStill(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    Application.Properties.setValue(TextureView.MOTION, 0);
    var view = new WaveView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 50, false, 1);
    for (var i = 0; i < 14; i++) {
        view.onUpdate(dc);
        Test.assertMessage(!view.washing(), "nothing moves");
    }
    Test.assertMessage(view.afloat() && (view.level() - WaveView.tide(50)).abs() < 0.001, "the tide is in all the same");
    TextureTest.fresh();
    return true;
}

// Cut short: a minute in a hold's wave, a hold in a minute's, a sleep or a new colouring in either. The time is right as
// soon as it is over, the sea is where the hour has it, and nothing is left running.
(:test)
function testWaveCutShort(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = WaveTest.at(12, 38, false);
    for (var i = 0; i < 6; i++) {
        logger.debug("cut short, way " + i);
        view.show(12, 38, false, 1);
        view.onUpdate(dc);
        view.setMoving(i != 0);
        if (i == 0) {
            view.press(1, 1);                // the minute turns while a hold's wave runs
            view.onUpdate(dc);
            view.show(13, 0, false, view.look());
        } else {
            view.show(13, 0, false, 1);
            view.onUpdate(dc);
            view.onUpdate(dc);
            Test.assertMessage(view.comingDown(), "a wave runs");
        }
        if (i == 1) {
            view.press(1, 1);
        } else if (i == 2) {
            view.onEnterSleep();
            view.onExitSleep();
        } else if (i == 3) {
            view.reloadSettings();
        } else if (i == 4) {
            view.show(12, 59, false, 1);     // the clock put right
        } else if (i == 5) {
            view.onHide();
            view.onShow();
        }
        view.setMoving(false);
        for (var n = 0; n < 150 && (n < 3 || view.comingDown() || view.fluttering() || view.washing()); n++) {
            view.onUpdate(dc);
        }
        view.onUpdate(dc);
        Test.assertMessage(!view.comingDown() && !view.fluttering() && !view.washing(), "all of it ends");
        Test.assertMessage(view.wrote() && !view.owing() && !view.plain(), "the time is in the bitmap");
        Test.assertMessage((view.level() - WaveView.tide((i == 4) ? 59 : 0)).abs() < 0.001, "and the tide is the minute's: " + view.level());
    }
    TextureTest.fresh();
    return true;
}

// In the watch's own face editor nothing moves, for none of its frames would come: the sea is in where the hour has it
// in the first frame, where on the wrist its pictures come a frame each and it comes in over more; and a wake's swells
// are over at once
(:test)
function testWaveStillInTheEditor(logger as Logger) as Boolean {
    Application.Properties.setValue(TextureView.MOTION, 1);
    var dc = TextureTest.screen();
    Lib.Editor.woke();
    var view = new WaveView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, 1);
    view.onUpdate(dc);
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(!view.afloat(), "on the wrist the sea is not in for some frames");
    for (var i = 0; i < 40; i++) {
        view.onUpdate(dc);
    }
    Test.assertMessage(view.afloat() && (view.level() - WaveView.tide(38)).abs() < 0.001, "then it lies where the hour has it");
    var lies = view.level();
    view.wash();
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(view.washing(), "and a wake's swells run");
    Lib.Editor.asked();
    view.onUpdate(dc);
    Test.assertMessage(!view.washing() && view.level() == lies, "in the editor they are over at once, the sea where it lay");

    Lib.Editor.begun({:launchedFromWatchFaceSettingsEditor => true});
    view = new WaveView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, 1);
    view.onUpdate(dc);
    Test.assertMessage(view.afloat() && !view.washing(), "a start there: the sea is in in the first frame, and lies still");
    Test.assertMessage((view.level() - WaveView.tide(38)).abs() < 0.001, "where the hour has it: " + view.level());
    Lib.Editor.woke();
    TextureTest.fresh();
    return !view.plain();
}
