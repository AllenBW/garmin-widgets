import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

module Lib {

    // A picture or a font of the app's own, asked of the graphics pool
    // before it is drawn. loadResource gives a reference on every watch with
    // a graphics pool, and a reference drawn, or measured, while the pool
    // has no room for what it names ends the app with "Unhandled Exception",
    // in a try as well (the Forerunner 265S in the simulator, 2026-12-23: the
    // pool filled with bitmaps, then drawBitmap and drawText of a
    // reference; and a bitmap made from one, :bitmapResource). Only its
    // get() can be caught. So a face draws what these
    // give it, leaves out what they don't, and asks plain() first in
    // onUpdate: once something was refused, the time stands in the watch's
    // own numerals till the next try, a minute after.
    //
    // The always-on view gets one frame a minute and no other for asking, so
    // there a face asks plain() again when it has drawn: a refusal in that
    // frame is put right in it, and one from an earlier frame is let go of
    // first, the face drawn: it is the minute's one try.
    //
    //     var b = Lib.Pool.picture(_tile);
    //     if (b != null) { dc.drawBitmap(x, y, b); }
    //
    // What they give is held in the pool while it is referred to: keep it in
    // a local, for the drawing, or the pool can let go of nothing else.
    (:pool)
    module Pool {

        const RETRY = 55000;             // ms: under a minute
        const FRAME = 2000;              // ms: no longer ago than this, a refusal is this frame's own (always-on)
        var refusedAt as Number? = null;
        var told as Boolean = false;     // the plain time has stood for it, so the face has let go of its bitmaps

        // The picture itself, or null: the pool has no room for it now
        function picture(p as BitmapType?) as BitmapType? {
            if (p instanceof Graphics.ResourceReference) {
                p = held(p) as BitmapType?;
            }
            return p;
        }

        // The font itself, or null: the pool has no room for it now
        function font(f as FontType?) as FontType? {
            if (f instanceof Graphics.ResourceReference) {
                f = held(f) as FontType?;
            }
            return f;
        }

        function held(r as Graphics.ResourceReference) as Object? {
            var it = null as Object?;
            try {
                it = r.get() as Object?;
            } catch (e) {
                it = null;
            }
            if (it == null) {
                if (refusedAt == null) {
                    WatchUi.requestUpdate();     // this frame has a hole in it: the next is the plain time
                }
                refusedAt = System.getTimer();
                told = false;
            }
            return it;
        }

        // For the tests: the pool filled with bitmaps, from large to small,
        // till none can be made; it is full while what this gives is held
        (:debug)
        function fill() as Array<Object> {
            var held = [] as Array<Object>;
            var sides = [240, 80, 24, 8] as Array<Number>;
            for (var i = 0; i < sides.size(); i++) {
                try {
                    for (var n = 0; n < 150; n++) {
                        var ref = Graphics.createBufferedBitmap({:width => sides[i], :height => sides[i]});
                        var b = ref.get();
                        if (b == null) {
                            break;
                        }
                        held.add(ref);
                        held.add(b);
                    }
                } catch (e) {
                }
            }
            return held;
        }

        // First in onUpdate: whether something was refused less than RETRY
        // ago, and if so the time drawn in the watch's own numerals, which
        // take nothing of the pool. The face lets go of its bitmaps then
        // (there may be room for its pictures without them), and returns. A
        // refusal is over only once that has been: a bitmap composed in the
        // refused frame has a hole in it, and would be kept.
        // `asleep`: in the always-on view, dim, moved each minute. Links aod,
        // and is linked by poolplain as well, for the faces that ask it.
        (:poolplain)
        function plain(dc as Dc, asleep as Boolean) as Boolean {
            var at = refusedAt;
            if (at == null) {
                return false;
            }
            var ago = System.getTimer() - at;
            if (told && (ago < 0 || ago >= (asleep ? FRAME : RETRY))) {
                refusedAt = null;
                return false;
            }
            told = true;
            var clock = System.getClockTime();
            var hour = clock.hour;
            if (!Device.flag(Device.IS24)) {
                hour = (hour % 12 == 0) ? 12 : hour % 12;
            }
            var x = dc.getWidth() / 2;
            var y = dc.getHeight() / 2;
            if (asleep) {
                var off = Aod.offset(clock.min, 4);
                x += off[0];
                y += off[1];
            }
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            dc.setColor(asleep ? 0x555555 : 0xAAAAAA, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, Graphics.FONT_NUMBER_HOT, hour + ":" + clock.min.format("%02d"),
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return true;
        }
    }
}
