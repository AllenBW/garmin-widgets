// Installed by designs/gen_garden.py from designs/garden/mc/Wreath.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

// The wreath: the day's six plants twice round the screen, rooted in a
// ring of earth and grown in towards the time. Each is one upright picture
// turned about its root as it is set down (drawBitmap2's :transform, its
// cell of the sheet by :bitmapX and the rest); standby's outlines are
// baked turned, because a line a pixel wide does not survive the watch's
// turning it: a place's row of them over the row of the place across the
// ring (the same plant) in one picture. Bed has the rest.
class Plot extends Bed {

    const QUARTER = [0, 2, 1] as Array<Number>;      // a quarter's three plants: the small ones first, the big one in front

    protected var _held as Array<WatchUi.BitmapResource?> = [null, null, null, null, null, null] as Array<WatchUi.BitmapResource?>;
    protected var _xf as Graphics.AffineTransform? = null;

    function initialize() {
        Bed.initialize();
        // fractions of the width (designs/preview_garden.py, L["wreath"])
        _timeY = @TIME_Y@;
        _digits = @DIGITS@;
        _dateY = @DATE_Y@;
        _dateEm = @DATE_EM@;
        // the date inside the ring, about half the width (as wide as the
        // time): a long one (a look's name) on the fēnix 8's pixels past it
        _dateMargin = 0.225;
        _bold = true;
        _spots = 12;
    }

    // The ground, three frames of two pictures, two of two quarters, the
    // visitors, and standby's lines in two frames of two pictures
    function full() as Number {
        return 9;
    }

    protected function part(at as Dictionary<String, Array>, step as Number) as Void {
        var scene = _scene;
        if (scene == null) {
            return;
        }
        var dc = scene.getDc();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        if (step == 0) {
            ground(dc, at);
        } else if (step <= 3) {
            hold(at, 2 * (step - 1));
            hold(at, 2 * (step - 1) + 1);
        } else if (step <= 5) {
            quarter(dc, at, 2 * (step - 4));
            quarter(dc, at, 2 * (step - 4) + 1);
        } else if (step == 6) {
            _p = null;                   // the plants are down
            company(dc, at);
            for (var i = 0; i < _held.size(); i++) {
                _held[i] = null;             // set down: the bitmap has them now
            }
        } else {
            var from = 2 * (step - 7);
            holdLines(at, from, from + 2);
        }
    }

    // The earth the plants root in, on black: a ring, or beds of it
    protected function ground(dc as Dc, at as Dictionary<String, Array>) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var ring = at["ring"] as Array<Number>;
        var beds = at["beds"] as Array<Number>;
        var c = _w / 2;
        dc.setColor(ring[2], Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(ring[1]);
        if (beds.size() == 0) {
            dc.drawCircle(c, c, ring[0]);
        }
        for (var i = 0; i + 1 < beds.size(); i += 2) {
            dc.drawArc(c, c, ring[0], Graphics.ARC_CLOCKWISE, beds[i], beds[i + 1]);
        }
        dc.setPenWidth(1);
    }

    // One of the day's six pictures, held until it is set down
    protected function hold(at as Dictionary<String, Array>, i as Number) as Void {
        if (i >= _line.size()) {
            return;
        }
        var s = spotOf(at, i);
        _held[i] = picture(Plants.pictures(_region, s[3])[s[2] * Plants.SHEETS.size() + sheetOf(Plants.SHEETS, _stage)]);
    }

    // A quarter's three plants, each turned about its root
    protected function quarter(dc as Dc, at as Dictionary<String, Array>, q as Number) as Void {
        var xf = _xf;
        if (xf == null) {
            xf = new Graphics.AffineTransform();
            _xf = xf;
        }
        var table = cells();
        var first = Plants.SHEETS[sheetOf(Plants.SHEETS, _stage)];
        for (var n = 0; n < QUARTER.size(); n++) {
            var spot = 3 * q + QUARTER[n];
            var p = _held[spot % _held.size()];
            if (p == null) {
                continue;
            }
            var s = spotOf(at, spot);
            var base = (s[3] * Plants.SIZES + s[2]) * Lib.Garden.STAGES;
            var c = cell(table, base + first, base + _stage);
            // :bitmapX leaves the cell where it lies in the whole sheet (the transform is of the
            // sheet, and only the cell of it is drawn), so the cell is moved back by its place there
            xf.setToRotation(Math.toRadians(s[4]).toFloat());
            xf.translate((c[3] - c[0]).toFloat(), c[4].toFloat());
            dc.drawBitmap2(s[0], s[1], p, {:bitmapX => c[0], :bitmapY => 0, :bitmapWidth => c[1], :bitmapHeight => c[2],
                                           :filterMode => Graphics.FILTER_MODE_BILINEAR, :transform => xf});
        }
    }

    // Standby's outlines: of the twelve places the ones it keeps, each
    // baked as it stands. A place in the first half of them shares its
    // pictures with the place across the ring, whose row is under its own:
    // the pictures of pairs `from` up to `to`.
    protected function holdLines(at as Dictionary<String, Array>, from as Number, to as Number) as Void {
        var k = Lib.Garden.resting(_stage);
        var n = sheetOf(Plants.LINES, k);
        var first = Plants.LINES[n];
        var last = (n + 1 < Plants.LINES.size()) ? Plants.LINES[n + 1] : Lib.Garden.GROWTH;
        var table = lines();             // many: held for these two parts, and let go
        var keep = at["keep"] as Array<Number>;
        var half = keep.size() / 2;
        for (var pair = from; pair < to && pair < half; pair++) {
            var sheet = null;
            var under = 0;       // how far down the sheet the lower row begins
            for (var row = 0; row < 2; row++) {
                var slot = pair + row * half;
                if (slot >= _lines.size()) {
                    continue;
                }
                if (_line.size() == 0) {
                    _lines[slot] = null;
                    continue;
                }
                var s = spotOf(at, keep[slot]);
                if (sheet == null) {
                    sheet = picture(Plants.outlines(_region, s[3])[pair * Plants.LINES.size() + n]);
                }
                var base = (s[3] * keep.size() + slot) * Lib.Garden.GROWTH;
                var c = cell(table, base + first, base + k);
                _lines[slot] = sheet;
                _linesAt[2 * slot] = s[0] + c[3];
                _linesAt[2 * slot + 1] = s[1] + c[4];
                _cut[4 * slot] = c[0];
                _cut[4 * slot + 1] = under;
                _cut[4 * slot + 2] = c[1];
                _cut[4 * slot + 3] = c[2];
                if (row == 0) {
                    for (var j = first; j < last; j++) {         // the upper row is as tall as its tallest cell
                        var h = table[2 * (base + j) + 1] & 2047;
                        under = (h > under) ? h : under;
                    }
                    under += Plants.GAP;
                }
            }
        }
    }

    // Standby: a short line of earth under each outline (an outline on nothing reads as debris)
    protected function restingGround(dc as Dc, at as Dictionary<String, Array>, ox as Number, oy as Number) as Void {
        var ring = at["ring"] as Array<Number>;
        var rest = at["rest"] as Array<Number>;
        var c = _w / 2;
        dc.setColor(BED_INK, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i + 1 < rest.size(); i += 2) {
            dc.drawArc(c + ox, c + oy, ring[3], Graphics.ARC_CLOCKWISE, rest[i], rest[i + 1]);
        }
    }
}
