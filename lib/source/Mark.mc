import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

module Lib {

    // What a face gives the watch face editor for a reading that can be
    // changed there (WatchFaceDelegate.getComplicationDrawable): a white
    // outline round the reading's room, which the editor shows over the face
    // while that reading is the one being changed, with the room as its
    // bounding box where the watch takes one. A face that gives nothing has
    // nothing marked: the editor's list of readings then points at no place
    // on the face, and the wearer can't tell which reading a row of the list
    // is (Neon Sign Pro on a fēnix 8, 2026-12-31).
    //
    //     function getComplicationDrawable(complication) {
    //         var room = _view.slotRoom(complication.uniqueIdentifier);
    //         return (room != null) ? Lib.Mark.of(room) : null;
    //     }
    //
    // A room is [x, y, wide, high] in pixels, where the reading is drawn,
    // an empty one's too: an empty slot is the one most in need of a mark.
    // Made only when the editor asks, so it costs a face nothing while it
    // tells the time.
    (:mark)
    module Mark {

        class Outline extends WatchUi.Drawable {

            function initialize(room as Array<Number>) {
                Drawable.initialize({:locX => room[0], :locY => room[1], :width => room[2], :height => room[3]});
            }

            // The editor's Dc has the screen's origin, as the room has
            function draw(dc as Dc) as Void {
                var w = width;
                var h = height;
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(3);
                dc.drawRoundedRectangle(locX + 1, locY + 1, w - 2, h - 2, ((w < h) ? w : h) / 3);
                dc.setPenWidth(1);
            }
        }

        // The mark of a reading whose room is [x, y, wide, high]
        function of(room as Array<Number>) as WatchUi.Drawable or WatchUi.ComplicationDrawableRef {
            var mark = new Outline(room);
            if (!(WatchUi has :ComplicationDrawableRef)) {
                return mark;
            }
            var box = new Graphics.BoundingBox();
            box.addRectangle(room[0], room[1], room[2], room[3]);
            return new WatchUi.ComplicationDrawableRef({:drawable => mark, :boundingBox => box});
        }

        // The room of a reading bent round the rim of a screen `w` wide:
        // `half` degrees either side of `deg` (clockwise from twelve), from
        // `inner` of the width out from the middle to the edge of the glass
        (:markrim)
        function rim(w as Number, deg as Float, half as Float, inner as Float) as Array<Number> {
            var c = w / 2.0;
            var x0 = c;
            var y0 = c;
            var x1 = c;
            var y1 = c;
            var first = true;
            for (var a = deg - half; a < deg + half + 15.0; a += 15.0) {      // along the run, its far end last
                var at = Math.toRadians((a < deg + half) ? a : deg + half);
                for (var e = 0; e < 2; e++) {
                    var r = (e == 0) ? inner * w : c;
                    var x = c + r * Math.sin(at);
                    var y = c - r * Math.cos(at);
                    if (first || x < x0) { x0 = x; }
                    if (first || x > x1) { x1 = x; }
                    if (first || y < y0) { y0 = y; }
                    if (first || y > y1) { y1 = y; }
                    first = false;
                }
            }
            var left = (x0 < 0.0) ? 0 : x0.toNumber();
            var top = (y0 < 0.0) ? 0 : y0.toNumber();
            var right = (x1 > w) ? w : x1.toNumber() + 1;
            var bottom = (y1 > w) ? w : y1.toNumber() + 1;
            return [left, top, right - left, bottom - top] as Array<Number>;
        }
    }
}
