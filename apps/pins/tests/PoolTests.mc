// Installed by designs/gen_texture.py from designs/texture/mc/PoolTests.mc; change it there, never in an app.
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

// With no room in the graphics pool, and with too little, a start, a digit
// that changes, a press and hold, the always-on view and a wake are drawn
// without what was refused, the time in the watch's own numerals where one of
// its pictures was, and nothing stops the face. With the room back a start
// has its bitmap again.
(:test)
function testTextureNoRoomInThePool(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    TextureTest.fresh();
    var wide = dc.getWidth();
    for (var room = 0; room <= 12; room += 2) {
        var held = FullPool.fill(room);
        if (room == 0) {
            Test.assertMessage(!FullPool.has16(wide, wide) && !FullPool.has16(24, 24), "the pool refuses a bitmap");
        }
        var view = new TextureView();
        view.onLayout(dc);
        view.setAwake(true);
        view.show(12, 38, false, 0);
        for (var i = 0; i < 8; i++) {
            view.onUpdate(dc);
        }
        logger.debug("room for " + room + ": " + (view.plain() ? "without its bitmap" : "with its bitmap"));
        if (room == 0) {
            Test.assertMessage(view.plain(), "and the face was refused its own");
        }
        view.setMoving(true);
        view.show(12, 39, false, 0);
        for (var i = 0; i < 6; i++) {
            view.onUpdate(dc);
        }
        view.press(wide / 2, wide / 2);
        TextureTest.settle(view, dc);
        view.onUpdate(dc);
        view.setAwake(false);
        view.onUpdate(dc);
        view.onUpdate(dc);
        view.setAwake(true);
        view.onExitSleep();
        view.show(9, 7, true, 1);
        for (var i = 0; i < 6; i++) {
            view.onUpdate(dc);
        }
        view.commit();
        view.onHide();
        TextureTest.fresh();
        view = null;
        held = [] as Array<Object>;
    }
    var again = new TextureView();
    again.onLayout(dc);
    again.setAwake(true);
    again.show(12, 38, false, 0);
    for (var i = 0; i < 4; i++) {
        again.onUpdate(dc);
    }
    Test.assertMessage(!again.plain() && !again.owing(), "with room again, a start has its bitmap");
    again.onHide();
    TextureTest.fresh();
    return true;
}
