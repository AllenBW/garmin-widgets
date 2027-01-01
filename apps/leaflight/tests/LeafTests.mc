// Installed by designs/gen_opus.py from designs/opus/mc/LeafTests.mc; change it there, never in an app.
import Toybox.Lang;
import Toybox.Test;
import Toybox.WatchUi;

// The branch lives the year, the other way round in the south, and the breeze ends where it began
(:test)
function testLeafSeasons(logger as Logger) as Boolean {
    for (var m = 1; m <= 12; m++) {
        Test.assertEqualMessage(LeafView.season(m, false), m, "the north's month is its own");
        var s = LeafView.season(m, true);
        Test.assertMessage(s >= 1 && s <= 12 && (s - m).abs() == 6, "the south is six months round: " + m + " is " + s);
    }
    return true;
}

(:test)
function testLeafBreeze(logger as Logger) as Boolean {
    var most = 0.0;
    for (var t = 0; t <= LeafView.LASTS; t += 50) {
        var a = LeafView.bent(t).abs();
        most = (a > most) ? a : most;
    }
    Test.assertMessage(LeafView.bent(0) == 0.0 && LeafView.bent(LeafView.LASTS) == 0.0, "still at both ends");
    Test.assertMessage(most > 0.02 && most < 0.07, "it is seen, and it is a breeze: " + most);
    Test.assertMessage(LeafView.bent(LeafView.LASTS - 100).abs() < 0.001, "it dies away");
    var dc = TextureTest.screen();
    var view = new LeafView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, 1);
    view.onUpdate(dc);
    view.onUpdate(dc);
    view.blow();
    var n = 0;
    while (view.blowing() && n < 100) {
        view.onUpdate(dc);
        n++;
    }
    Test.assertMessage(n > 10 && n < 100, "the breeze runs and ends: " + n);
    return !view.plain();
}

// Each month's branch loads, and is drawn
(:test)
function testLeafPictures(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    for (var m = 1; m <= 12; m++) {
        logger.debug("month " + m);
        var branch = WatchUi.loadResource(LeafView.shadow(m)) as BitmapResource;
        Test.assertMessage(branch.getWidth() > dc.getWidth() / 5, "month " + m + "'s is a branch");
        dc.drawBitmap(0, 0, branch);
    }
    return true;
}

// In the watch's own face editor nothing moves, for none of its frames would come: the branch is hung in the first
// frame, and a breeze is over at once
(:test)
function testLeafStillInTheEditor(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    Lib.Editor.woke();
    var view = new LeafView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, 1);
    for (var i = 0; i < 4; i++) {
        view.onUpdate(dc);
    }
    view.blow();
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(view.blowing(), "on the wrist a breeze turns the branch");
    Lib.Editor.asked();
    view.onUpdate(dc);
    Test.assertMessage(!view.blowing(), "in the editor it hangs still");
    view.blow();
    view.onUpdate(dc);
    Test.assertMessage(!view.blowing(), "and no breeze begins");
    Lib.Editor.woke();
    return !view.plain();
}
