// Installed by designs/gen_garden.py from designs/garden/mc/Terrarium.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// The terrarium: a glass with the six plants in a cross-section of soil,
// their roots deeper as the day adds up, pebbles under the earth; by
// evening a few stars in the glass. Bed has the rest.
class Plot extends Bed {

    // The glass: a hairline inside the bezel, a highlight top left
    const GLASS_AT = [0.48, 0.44, 0.42] as Array<Float>;          // each arc's radius
    const GLASS_INK = [0x384C4E, 0x789696, 0x506868] as Array<Number>;

    function initialize() {
        Bed.initialize();
        // fractions of the width (designs/preview_garden.py, L["terrarium"])
        _timeY = @TIME_Y@;
        _digits = @DIGITS@;
        _dateY = @DATE_Y@;
        _dateEm = @DATE_EM@;
        _bold = false;
    }

    // The ground and the glass, on black
    protected function ground(dc as Dc, at as Dictionary<String, Array>) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var depth = Lib.Garden.resting(_stage);
        var soil = at["soil"] as Array<Number>;
        var earth = picture(Plants.ground(_region, depth));          // null where the pool had no room (Bed.picture)
        if (earth != null) {
            dc.drawBitmap(0, soil[0], earth);
        }
        var pebbles = picture(Plants.pebbles());
        if (pebbles != null) {
            dc.drawBitmap(0, soil[2], pebbles);
        }
        var c = _w / 2;
        for (var i = 0; i < GLASS_AT.size(); i++) {
            dc.setColor(GLASS_INK[i], Graphics.COLOR_TRANSPARENT);
            var pen = ((i == 1) ? 2 : 1) * _w / 454;
            dc.setPenWidth((pen < 1) ? 1 : pen);
            var r = (GLASS_AT[i] * _w).toNumber();
            if (i == 0) {
                dc.drawCircle(c, c, r);
            } else if (i == 1) {
                dc.drawArc(c, c, r, Graphics.ARC_CLOCKWISE, 160, 115);
            } else {
                dc.drawArc(c, c, r, Graphics.ARC_CLOCKWISE, 154, 132);
            }
        }
        dc.setPenWidth(1);
        if (_night) {
            var stars = at["stars"] as Array<Number>;
            dc.setColor(STAR, Graphics.COLOR_TRANSPARENT);
            for (var i = 0; i + 1 < stars.size(); i += 2) {
                dc.drawPoint(stars[i], stars[i + 1]);
            }
        }
    }

    // Standby: the line of earth the plants stand on
    protected function restingGround(dc as Dc, at as Dictionary<String, Array>, ox as Number, oy as Number) as Void {
        var soil = (at["soil"] as Array<Number>)[0];
        dc.setColor(BED_INK, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(_w / 10 + ox, soil + oy, _w * 9 / 10 + ox, soil + oy);
    }

    // and the glass's highlight
    protected function restingFrame(dc as Dc, ox as Number, oy as Number) as Void {
        var c = _w / 2;
        dc.setColor(GLASS_INK[0], Graphics.COLOR_TRANSPARENT);
        dc.drawArc(c + ox, c + oy, (GLASS_AT[0] * _w).toNumber(), Graphics.ARC_CLOCKWISE, 160, 115);
    }
}
