import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// The graphics pool as another face or an activity's map may leave it
(:test)
module FullPool {

    // Filled with bitmaps, from large to small, till none can be made; then
    // `room` of the large ones let go. It stays so while what this gives is held.
    function fill(room as Number) as Array<Object> {
        var held = [] as Array<Object>;
        var sides = [240, 80, 24, 8] as Array<Number>;
        var large = 0;
        for (var i = 0; i < sides.size(); i++) {
            try {
                for (var n = 0; n < 150; n++) {
                    var ref = Graphics.createBufferedBitmap({:width => sides[i], :height => sides[i]});
                    var b = ref.get();
                    if (b == null) {
                        break;
                    }
                    held.add([ref, b]);
                }
            } catch (e) {
            }
            if (i == 0) {
                large = held.size();
            }
        }
        return held.slice((room < large) ? room : large, null);
    }

    // Whether the pool has a bitmap this size left in it
    function has16(wide as Number, high as Number) as Boolean {
        try {
            var ref = Graphics.createBufferedBitmap({:width => wide, :height => high, :colorDepth => 16});
            return ref.get() != null;
        } catch (e) {
        }
        return false;
    }
}

// With no room in the graphics pool for the layers' bitmap a start, the
// always-on view and a wake are drawn all the same, the layers straight to the
// screen, and the pool is not asked again each frame. With the room back a
// start fills its bitmap, some layers a frame.
(:test)
function testStrataNoRoomInThePool(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var wide = settings.screenWidth;
    var dc = (Graphics.createBufferedBitmap({:width => wide, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    var held = FullPool.fill(0);
    Test.assertMessage(!FullPool.has16(wide, wide) && !FullPool.has16(24, 24), "the pool refuses a bitmap");
    var view = new StrataView();
    view.onLayout(dc);
    view.onUpdate(dc);
    Test.assertMessage(!view.fieldReady(), "a start's first frame: the time alone");
    view.onUpdate(dc);
    Test.assertMessage(view.fieldReady(), "refused, and every layer drawn to the screen in that frame");
    Test.assertMessage(view.timeAt(wide / 2, (wide * 0.47).toNumber()), "with the time");
    view.onUpdate(dc);
    view.onEnterSleep();
    view.onUpdate(dc);
    view.onUpdate(dc);
    view.onExitSleep();
    view.onUpdate(dc);
    view.onUpdate(dc);
    held = [] as Array<Object>;
    var again = new StrataView();
    again.onLayout(dc);
    again.onUpdate(dc);
    again.onUpdate(dc);
    Test.assertMessage(!again.fieldReady(), "with room again, the layers a few a frame");
    for (var i = 0; i < 78 && !again.fieldReady(); i++) {
        again.onUpdate(dc);
    }
    Test.assertMessage(again.fieldReady(), "till all are in");
    return true;
}
