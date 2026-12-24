import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// The graphics pool full before the face is made: every bitmap is refused,
// and a picture or a font drawn from its reference would end the app, out of
// reach of a try (Lib.Pool). A start, the always-on view and a wake are each
// drawn without; given the room back, the face is drawn again
(:test)
function testNoRoomInThePool(logger as Logger) as Boolean {
    var set = System.getDeviceSettings();
    var ref = Graphics.createBufferedBitmap({:width => set.screenWidth, :height => set.screenHeight});
    var dc = (ref.get() as BufferedBitmap).getDc();
    var held = Lib.Pool.fill();
    logger.debug("the pool filled by " + held.size() / 2 + " bitmaps");
    var view = ((Application.getApp() as AppBase).getInitialView() as Array)[0] as WatchUi.WatchFace;
    view.onLayout(dc);
    view.onShow();
    for (var i = 0; i < 6; i++) {
        view.onUpdate(dc);
    }
    view.onEnterSleep();
    view.onUpdate(dc);
    view.onUpdate(dc);
    view.onExitSleep();
    for (var i = 0; i < 6; i++) {
        view.onUpdate(dc);
    }
    held = [] as Array<Object>;
    Lib.Pool.refusedAt = null;
    for (var i = 0; i < 4; i++) {
        view.onUpdate(dc);
    }
    view.onHide();
    return true;
}

// The pool with a little more room each time, from none to enough for the
// whole face: wherever there is room for the six pictures drawn as they are,
// the face finds a way to draw them (a buffer made with no room left for a
// picture beside it had a hole in it, and the plain time came back for good)
(:test)
function testSomeRoomInThePool(logger as Logger) as Boolean {
    var set = System.getDeviceSettings();
    var ref = Graphics.createBufferedBitmap({:width => set.screenWidth, :height => set.screenHeight});
    var dc = (ref.get() as BufferedBitmap).getDc();
    var view = new ContourView();
    view.onLayout(dc);
    view.setAwake(true);
    view.release();
    var held = Lib.Pool.fill();
    var ways = "";
    var levels = 0;
    while (held.size() > 0 && levels < 60) {
        var free = 0;
        while (held.size() > 0 && free < 12000) {
            var b = held[held.size() - 1] as BufferedBitmap;
            free += b.getWidth() * b.getHeight() * 2;
            b = null;
            held = held.slice(0, held.size() - 2);
        }
        view.setAwake(levels % 2 == 0);                 // the always-on view at every other step
        view.useWay(ContourView.PLAIN);
        Lib.Pool.refusedAt = null;
        view.onUpdate(dc);
        var fits = Lib.Pool.refusedAt == null;
        view.useWay(ContourView.PICTURES);
        Lib.Pool.refusedAt = null;
        view.onUpdate(dc);
        view.onUpdate(dc);
        var drawn = Lib.Pool.refusedAt == null;
        ways += (fits ? "" : "-") + (drawn ? view.way().toString() : "x") + (view.hasBitmap() ? "b" : "") + " ";
        Test.assertMessage(drawn || !fits, "room for the six as they are, and the face is drawn: " + ways);
        levels++;
        if (drawn && levels % 2 == 1 && view.way() == ContourView.PICTURES) {     // awake
            break;
        }
    }
    logger.debug("the ways by the room: " + ways);
    held = [] as Array<Object>;
    Lib.Pool.refusedAt = null;
    view.setAwake(true);
    view.useWay(ContourView.PICTURES);
    view.release();
    return true;
}
