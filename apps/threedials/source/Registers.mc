// Installed by designs/gen_classic.py from designs/classic/faces/threedials/Registers.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;

// Three Dials' three small dials, under the big hands: the pulse on the
// left, 0 to 200, its hard end red; the watch's own battery on the right, its
// last fifth red; and below, the day's steps with a red mark at the goal, or
// the distance walked, a mark for each kilometer or mile. Each has the
// picture of what it measures in the gap of its scale. The scales are in the
// dial's picture; the hands and those pictures are drawn here.
//
// A scale runs from 120 degrees left of the top to 120 right of it. A hand
// with nothing to show, or past its scale, stands at its end.
module Under {

    const STEPS_AS = "StepsAs";                // the setting: 0 steps, 1 the distance walked
    const PLACES = [[-0.205, 0.0], [0.205, 0.0], [0.0, 0.205]] as Array<Array<Float> >;
    const ROUND = 0.106;
    const FULL = [200.0, 100.0, 1.0] as Array<Float>;          // the pulse's scale, the battery's, the goal's
    const MILES = 10.0;                        // the distance's: ten marks, kilometers or miles
    const HAND = [-0.024, 0.0050, 0.0, 0.0036, 0.080, 0.0012] as Array<Float>;
    const HIGH = 0.0070;                       // over its floor: under the hour hand
    const PICTURE = 0.066;                     // how far below its middle
    const FLOOR = 0x0B0C0E;
    const INK = 0xECEEF1;
    const RED = 0xE24A2C;
    const STALE = 10500;                       // ms: read again when drawn again, or after this
    const BOLT = [0.25, -1.05, -0.62, 0.16, -0.06, 0.16, -0.25, 1.05, 0.62, -0.16, 0.06, -0.16] as Array<Float>;
    const SHOE = [-1.0, 0.55, -1.0, -0.40, -0.62, -0.62, -0.40, -0.30, -0.05, -0.42, 0.10, -0.12, 0.62, 0.06, 1.02, 0.26, 1.05, 0.55] as Array<Float>;

    var _readAt as Number = 0;
    var _times as Number = 0;
    var _walked as Boolean = false;            // walked(), as parts() last read it: the store takes 5 ms to ask

    // Changes when they have not been read for a while: with no second hand
    // the view would draw itself again only each minute
    function key() as Number {
        var gone = System.getTimer() - _readAt;
        if (gone < 0 || gone > STALE) {
            _times++;
            _readAt = System.getTimer();
        }
        return _times;
    }

    function walked() as Boolean {
        return Looks.number(STEPS_AS, 2) == 1;
    }

    // What the three hands show, each a part of its scale
    (:live)
    function parts() as Array<Float> {
        _readAt = System.getTimer();
        var last = null as Numeric?;
        var full = FULL[2];
        _walked = walked();
        if (_walked) {
            var cm = Lib.Daily.distanceCm();
            if (cm != null) {
                last = Lib.Fmt.distanceUnit().equals("km") ? cm / 100000.0 : cm / 160934.4;
            }
            full = MILES;
        } else {
            var goal = Lib.Daily.stepGoal();
            last = Lib.Daily.steps();
            full = (goal != null && goal > 0) ? goal.toFloat() : 10000.0;
        }
        return [part(Lib.Daily.heartRateBpm(), FULL[0]), part(Lib.Daily.watchBattery(), FULL[1]), part(last, full)] as Array<Float>;
    }

    // The sample pages: 72 beats, 80 %, 6,800 of 10,000 steps
    (:sample)
    function parts() as Array<Float> {
        return [part(72, FULL[0]), part(80, FULL[1]), part(0.68, FULL[2])] as Array<Float>;
    }

    function part(value as Numeric?, full as Float) as Float {
        if (value == null || value <= 0) {
            return 0.0;
        }
        var p = (value / full).toFloat();
        return (p > 1.0) ? 1.0 : p;
    }

    function angle(part as Float) as Float {
        return 240.0 + 240.0 * part;           // 120 left of the top, a turn on
    }

    // The three dials in lines
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        var looks = paper.finish < 0;
        var ink = looks ? paper.ink : INK;
        var us = [] as Array<[Float, Float]>;
        for (var i = 0; i <= 10; i++) {
            us.add(Geo.along(angle(i / 10.0)));
        }
        for (var j = 0; j < 3; j++) {
            var x = c + PLACES[j][0] * w;
            var y = c + PLACES[j][1] * w;
            Light.ink(dc, looks ? 0x000000 : FLOOR);
            dc.fillCircle(x, y, ROUND * w);
            if (j < 2) {
                pen(dc, looks ? paper.second : RED);
                dc.setPenWidth(0.0130 * w);
                dc.drawArc(x, y, 0.0905 * w, Graphics.ARC_CLOCKWISE, (j == 0) ? 18 : 210, (j == 0) ? 330 : 162);
            }
            pen(dc, ink);
            dc.setPenWidth(2);
            dc.drawCircle(x, y, ROUND * w);
            for (var i = 0; i <= 10; i++) {
                var from = ((i % 5 == 0) ? 0.074 : 0.082) * w;
                var to = 0.097 * w;
                dc.drawLine(x + from * us[i][0], y + from * us[i][1], x + to * us[i][0], y + to * us[i][1]);
            }
        }
        dc.setPenWidth(1);
    }

    function pen(dc as Dc, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (dc has :setStroke) {
            dc.setStroke(Light.full(color));
        }
    }

    function draw(dc as Dc, c as Float, w as Float, hour as Number, minute as Number, paper as Paper, pictured as Boolean) as Void {
        var looks = paper.finish < 0;
        var ink = looks ? Looks.figures(paper) : INK;
        var at = parts();
        for (var j = 0; j < 3; j++) {
            var x = c + PLACES[j][0] * w;
            var y = c + PLACES[j][1] * w;
            picture(dc, j, x, y + PICTURE * w, w, ink, looks ? paper.second : RED);
            var u = Geo.along(angle(at[j]));
            if (paper.depth) {
                Light.line(dc, x + Light.SX * HIGH * w, y + Light.SY * HIGH * w, u, HAND[0] * w, HAND[4] * w, 0.0024 * w, 60);
            }
            Light.ink(dc, ink);
            dc.fillPolygon(Geo.turned(HAND, u, x, y, w, 0.0));
            dc.fillCircle(x, y, 0.0120 * w);
            Light.ink(dc, looks ? 0x000000 : FLOOR);
            dc.fillCircle(x, y, 0.0045 * w);
        }
    }

    // What dial `j` measures: a heart, a bolt, a shoe or a place on a map; and the steps' goal
    function picture(dc as Dc, j as Number, x as Float, y as Float, w as Float, ink as Number, goal as Number) as Void {
        if (j == 2 && !_walked) {
            Light.ink(dc, goal);
            dc.fillPolygon(Geo.turned([0.073, 0.0006, 0.098, 0.0125] as Array<Float>, Geo.along(120.0), x, y - PICTURE * w, w, 0.0));
        }
        Light.ink(dc, ink);
        var s = 0.0205 * w;
        if (j == 0) {
            dc.fillCircle(x - 0.46 * s, y - 0.32 * s, 0.52 * s);
            dc.fillCircle(x + 0.46 * s, y - 0.32 * s, 0.52 * s);
            dc.fillPolygon([[x - 0.90 * s, y - 0.04 * s], [x, y - 0.40 * s], [x + 0.90 * s, y - 0.04 * s], [x, y + 0.98 * s]] as Array<Graphics.Point2D>);
        } else if (j == 1) {
            shape(dc, BOLT, x, y, 0.024 * w);
        } else if (_walked) {
            dc.fillCircle(x, y - 0.36 * s, 0.66 * s);
            dc.fillPolygon([[x - 0.60 * s, y - 0.10 * s], [x + 0.60 * s, y - 0.10 * s], [x, y + 1.05 * s]] as Array<Graphics.Point2D>);
            Light.ink(dc, FLOOR);
            dc.fillCircle(x, y - 0.36 * s, 0.26 * s);
        } else {
            shape(dc, SHOE, x, y, s);
            dc.fillRectangle(x - s, y + 0.70 * s, 2.05 * s, 0.24 * s);
        }
    }

    function shape(dc as Dc, o as Array<Float>, x as Float, y as Float, s as Float) as Void {
        var out = [] as Array<Graphics.Point2D>;
        for (var i = 0; i < o.size(); i += 2) {
            out.add([x + o[i] * s, y + o[i + 1] * s]);
        }
        dc.fillPolygon(out);
    }

    // Standby: three thin rings and their hands
    function standby(dc as Dc, x as Float, y as Float, w as Float, hour as Number, minute as Number, paper as Paper) as Void {
        var at = parts();
        for (var j = 0; j < 3; j++) {
            var px = x + PLACES[j][0] * w;
            var py = y + PLACES[j][1] * w;
            pen(dc, Light.mix(0x000000, paper.line, 0.36));
            dc.drawCircle(px, py, 0.097 * w);
            picture(dc, j, px, py + PICTURE * w, w, Light.mix(0x000000, paper.line, 0.45), Light.mix(0x000000, RED, 0.45));
            Light.ink(dc, Light.mix(0x000000, paper.line, 0.72));
            dc.fillPolygon(Geo.turned([0.0, 0.0030, 0.080, 0.0022] as Array<Float>, Geo.along(angle(at[j])), px, py, w, 0.0));
        }
    }
}
