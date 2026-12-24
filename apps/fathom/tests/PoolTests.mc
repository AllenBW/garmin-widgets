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
