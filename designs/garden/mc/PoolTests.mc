// Installed by designs/gen_garden.py from designs/garden/mc/PoolTests.mc; change it there, never in an app.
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

// A garden that says what the pool refused it
(:test)
class PoolPlot extends @BED@ {

    function initialize() {
        @BED@.initialize();
    }

    // The bitmap the garden is kept in, where the layout keeps one
    function sceneless() as Boolean {
        return _keeps && _scene == null;
    }

    function pictureless() as Boolean {
        return _gap != null;
    }
}

// With no room in the graphics pool, and with too little, a start, the
// always-on view and a wake are drawn without what was refused, the time and
// the date among it all the while, and nothing stops the face. With the room
// back a start makes the whole garden.
(:test)
function testGardenNoRoomInThePool(logger as Logger) as Boolean {
    GardenTest.restore();
    var dc = GardenTest.screen();
    var wide = dc.getWidth();
    for (var room = 0; room <= 12; room++) {
        var held = FullPool.fill(room);
        if (room == 0) {
            Test.assertMessage(!FullPool.has16(wide, wide) && !FullPool.has16(24, 24), "the pool refuses a bitmap");
        }
        // the garden by itself, to see what it was refused
        var plot = new PoolPlot();
        plot.layout(dc);
        plot.pin("WED 30", 15600, 10000, 0, room % 2 == 1);
        plot.setClock("23:59");
        for (var i = 0; i < 14; i++) {
            if (!plot.complete()) {
                plot.make();                 // as the view asks for it
            }
            plot.draw(dc);
        }
        plot.drawStandby(dc, 0, 0);
        logger.debug("room for " + room + ": the garden's bitmap " + (plot.sceneless() ? "refused" : "as it should be") + ", its pictures " + (plot.pictureless() ? "refused" : "all there"));
        if (room == 0) {
            Test.assertMessage(plot.sceneless() || plot.pictureless(), "and the garden was refused");
        }
        plot = null;
        // the face, as the watch runs it
        var view = new GardenView();
        view.onLayout(dc);
        view.bed().pin("WED 30", 15600, 10000, 0, room % 2 == 1);
        for (var i = 0; i < 14; i++) {
            view.onUpdate(dc);
        }
        view.setAwake(false);
        view.onUpdate(dc);
        view.onUpdate(dc);
        view.setAwake(true);
        view.onExitSleep();
        view.bed().pin("THU 31", 4100, 10000, 1, room % 2 == 0);        // another garden: other pictures asked for
        for (var i = 0; i < 14; i++) {
            view.onUpdate(dc);
        }
        held = [] as Array<Object>;
    }
    var plot = new PoolPlot();
    plot.layout(dc);
    plot.pin("WED 30", 15600, 10000, 0, false);
    var frames = 0;
    while (plot.make() && frames < 20) {
        frames++;
    }
    plot.draw(dc);
    Test.assertMessage(plot.complete() && !plot.sceneless() && !plot.pictureless(), "with room again, the whole garden");
    GardenTest.restore();
    return true;
}
