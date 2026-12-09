import Toybox.Lang;

// Where a planet's letter goes. Up and right of its dot, as it always has,
// unless that would put it under the Moon or the Sun, the time's backing,
// another planet or its letter, a compass point, or off the screen; then the
// first of five other places round the dot that is clear. A few comparisons
// a place, worked out once a minute, nothing per pixel. Pure arithmetic, so
// the tests can feed it.
module Labels {

    // The places, in the order they are tried: up right (where the letter
    // has always been), up left, down right, down left, above, below
    const PLACES = 6;
    const NONE = -1;     // nowhere clear: the first place, outlined over what is there
    const HIDDEN = -2;   // the planet is behind the time's backing: no letter

    // The letter's box in place `place` for a dot at (x, y) on a screen `w`
    // wide, with a label font `fh` high: [left, top, right, bottom]. The
    // letter is about 0.62 of the font's height wide and its capital about
    // 0.72 high (Roboto Condensed Bold; FONT_XTINY where that is missing).
    function box(place as Number, x as Number, y as Number, w as Number, fh as Number) as Array<Number> {
        var a = (w * 0.016).toNumber();          // the gap from the dot, as the letter has always had
        var lw = (fh * 0.62).toNumber();
        var hh = (fh * 0.36).toNumber();
        var lx;
        var ly = anchorY(place, y, w, fh);
        if (place == 0 || place == 2) {
            lx = x + a;
        } else if (place == 1 || place == 3) {
            lx = x - a - lw;
        } else {
            lx = x - lw / 2;
        }
        return [lx, ly - hh, lx + lw, ly + hh];
    }

    // Where the letter is drawn from: x with its justification (left for
    // the right-hand places, right for the left-hand ones, centred above
    // and below), y its vertical centre
    function anchorX(place as Number, x as Number, w as Number) as Number {
        var a = (w * 0.016).toNumber();
        if (place == 0 || place == 2) {
            return x + a;
        }
        if (place == 1 || place == 3) {
            return x - a;
        }
        return x;
    }

    function anchorY(place as Number, y as Number, w as Number, fh as Number) as Number {
        if (place <= 1) {
            return y - (w * 0.01).toNumber();
        }
        if (place <= 3) {
            return y + (w * 0.01).toNumber();
        }
        var gap = 4 + (fh * 0.36).toNumber();    // the dot (3 at most), a pixel, half the letter
        return (place == 4) ? y - gap : y + gap;
    }

    // The first place clear of every disc in `discs` (x, y, radius, one
    // after another) and every box in `boxes` (left, top, right, bottom),
    // and inside the round screen `w` across; NONE when no place is
    function place(x as Number, y as Number, w as Number, fh as Number,
                   discs as Array<Number>, boxes as Array<Number>) as Number {
        for (var p = 0; p < PLACES; p++) {
            if (clear(box(p, x, y, w, fh), w, discs, boxes)) {
                return p;
            }
        }
        return NONE;
    }

    function clear(b as Array<Number>, w as Number, discs as Array<Number>, boxes as Array<Number>) as Boolean {
        // inside the screen: the corner furthest from the centre
        var c = w / 2;
        var fx = ((b[0] - c).abs() > (b[2] - c).abs()) ? b[0] - c : b[2] - c;
        var fy = ((b[1] - c).abs() > (b[3] - c).abs()) ? b[1] - c : b[3] - c;
        if (fx * fx + fy * fy > (c - 1) * (c - 1)) {
            return false;
        }
        for (var k = 0; k + 2 < discs.size(); k += 3) {
            // the box's nearest point to the disc's centre
            var dx = discs[k] - ((discs[k] < b[0]) ? b[0] : ((discs[k] > b[2]) ? b[2] : discs[k]));
            var dy = discs[k + 1] - ((discs[k + 1] < b[1]) ? b[1] : ((discs[k + 1] > b[3]) ? b[3] : discs[k + 1]));
            var r = discs[k + 2];
            if (dx * dx + dy * dy < r * r) {
                return false;
            }
        }
        for (var k = 0; k + 3 < boxes.size(); k += 4) {
            if (b[0] < boxes[k + 2] && boxes[k] < b[2] && b[1] < boxes[k + 3] && boxes[k + 1] < b[3]) {
                return false;
            }
        }
        return true;
    }
}
