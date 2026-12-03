import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// The land as a paletted bitmap whose palette is the light (Light.palette):
// relit with setPalette, never redrawn. Made straight from the picture,
// which keeps the picture's own 241 colours; where a watch will not (no
// palette, or another size of one), the picture is drawn into a bitmap of
// its own colours, colour for colour, as Contour's colour sets are; where
// the graphics pool has no room for either, there is no land until it has.
// The bitmap itself is held, not only its reference: the pool purges a
// bitmap nothing holds.
class Relief {

    static const FROM_PICTURE = 0;
    static const DRAWN_IN = 1;
    static const NONE = 2;

    var how as Number = NONE;
    private var _ref as Graphics.BufferedBitmapReference? = null;
    private var _bitmap as Graphics.BufferedBitmap? = null;

    // `least`: the first way to try (the tests start further down the list)
    function initialize(w as Number, least as Number) {
        var picture = WatchUi.loadResource(Rez.Drawables.Land) as WatchUi.BitmapResource;
        if (least <= FROM_PICTURE) {
            try {
                var ref = Graphics.createBufferedBitmap({:bitmapResource => picture});
                var bitmap = ref.get() as Graphics.BufferedBitmap?;
                var palette = (bitmap != null) ? bitmap.getPalette() : null;
                if (bitmap != null && palette != null && palette.size() == Land.COLOURS) {
                    _ref = ref;
                    _bitmap = bitmap;
                    how = FROM_PICTURE;
                }
            } catch (e) {
                _bitmap = null;
            }
        }
        if (_bitmap == null && least <= DRAWN_IN) {
            try {
                var canon = new Array<Number>[Land.COLOURS];
                for (var i = 0; i < Land.COLOURS; i++) {
                    canon[i] = Light.canon(i);
                }
                // A bitmap made from the picture shares its palette with
                // the picture (simulator, 2026-11-26): one relit earlier
                // leaves the picture in that light, and it no longer draws
                // into a bitmap of its own colours. Put them back first.
                try {
                    var shared = Graphics.createBufferedBitmap({:bitmapResource => picture}).get() as Graphics.BufferedBitmap?;
                    var had = (shared != null) ? shared.getPalette() : null;
                    if (shared != null && had != null && had.size() == Land.COLOURS) {
                        shared.setPalette(canon);
                    }
                } catch (e) {
                }
                var ref = Graphics.createBufferedBitmap({:width => w, :height => w, :palette => canon, :colorDepth => 8});
                var bitmap = ref.get() as Graphics.BufferedBitmap?;
                if (bitmap != null) {
                    bitmap.getDc().drawBitmap(0, 0, picture);
                    _ref = ref;
                    _bitmap = bitmap;
                    how = DRAWN_IN;
                }
            } catch (e) {
                Lib.Timing.say("Map: the land not drawn in: " + e.getErrorMessage());
                _bitmap = null;
            }
        }
        Lib.Timing.say("Map: the land " + ["from the picture", "drawn in", "not made"][how]);
    }

    // Give the land these colours, a class each; false where it cannot
    function relight(palette as Array<Number>) as Boolean {
        var bitmap = _bitmap;
        if (bitmap == null) {
            return false;
        }
        try {
            bitmap.setPalette(palette);
        } catch (e) {
            return false;
        }
        return true;
    }

    function bitmap() as Graphics.BufferedBitmap? {
        return (_ref != null) ? _bitmap : null;
    }
}
