import Toybox.Lang;
import Toybox.Math;

module Lib {

    // Words sized for the wrist, not the screen: how much larger words are
    // drawn on this watch, the pixel size that gives, the least they may be,
    // and the room a line has on a round screen. Lib.Fmt.wordFont and
    // wordFloor, Lib.Ink.wordFont and wordFloor make the fonts from it.
    // For a full-screen view (a face, an app's page), never a glance: Garmin
    // sizes the glance's strip itself, and FONT_GLANCE is its word size.
    (:size, :glance)
    module Size {

        // The round AMOLED watches all have about 326 pixels to the inch
        // (the SDK's device files: 325 to 327 from 360 to 454 px; the fēnix 9
        // Pro 51 mm 310), so a size taken as a fraction of the screen is a
        // physically smaller word on a smaller watch, while its edges still
        // have room: on a Venu 4 41 mm words came out "incredibly small and
        // very difficult to see" (2026-12-19). The same pixels would be the
        // same size (454 / h); words grow by the square of it, at most 35 %,
        // to use the room a smaller watch has to spare: 19 % on 416 px, 35 %
        // on 390 and 360, none at 454 and over. That is past what equal
        // pixels need (9 %, 16 % and 26 %) and past what Garmin's own fonts
        // do (they shrink with the screen); the least a word may be is
        // floorSize, the fēnix 8's pixels.
        function screenGrow(h as Number) as Float {
            if (h >= 454) {
                return 1.0;
            }
            var g = (454.0 / h) * (454.0 / h);
            return (g > 1.35) ? 1.35 : g;
        }

        // How much larger words are drawn in a full-screen view `h` pixels
        // tall: screenGrow on an AMOLED watch (one that asks for burn-in
        // protection; the MIP watches Battery lists are 200 ppi, where a
        // pixel is larger, and are left as they were), times the wearer's
        // own text size (Lib.Device.textScale, on every watch, the fēnix 8
        // too; what a watch's default is, Garmin does not say: read it on
        // the wrist). Both from Lib.Device's kept flags, so no asking the
        // watch (27 ms) before a face's first frame, but for the first start
        // after an install or this update, which asks once. A face makes its
        // fonts in onLayout, so a changed text size shows at its next layout
        // or start.
        function grow(h as Number) as Float {
            var g = Lib.Device.flag(Lib.Device.BURN_IN) ? screenGrow(h) : 1.0;
            return g * Lib.Device.textScale();
        }

        // The pixel size of a word font: `frac` of `h` grown by `g`, but to no
        // more than `most` of `h`, the room its line has (a pitch, a band).
        // The room wins over the floor: a word whose room is less than the
        // fēnix 8's pixels is the review's to look at.
        function wordSize(h as Number, frac as Float, most as Float, g as Float) as Number {
            var f = frac * g;
            return (h * ((f > most) ? most : f)).toNumber();
        }

        // The least a word may be: the pixels it has on the fēnix 8 (`frac`
        // of 454), or `frac` of a larger screen. Fmt.wordFloor and
        // Ink.wordFloor take it, but never past the word's own size.
        function floorSize(h as Number, frac as Float) as Number {
            return (frac * ((h > 454) ? h : 454)).toNumber();
        }

        // The width of the round screen at height `y`, less `margin` (a
        // fraction of the width) at each side: the room a centred line has
        // there. Take `y` at the line's edge nearer the rim (its top above
        // the middle, its bottom below), not its centre, which overstates
        // the room. 0 above the top or below the bottom.
        function chord(w as Number, h as Number, y as Number, margin as Float) as Number {
            var r = w / 2;
            var dy = y - h / 2;
            var half = (dy.abs() >= r) ? 0 : Math.sqrt((r * r - dy * dy).toFloat()).toNumber();
            var room = 2 * half - 2 * (w * margin).toNumber();
            return (room > 0) ? room : 0;
        }
    }
}
