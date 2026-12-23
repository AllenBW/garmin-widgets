import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// The full app: the sun on its arc between
// sunrise and sunset, then golden hour, blue hour and the moon.
class SunView extends WatchUi.View {

    private const AMBER = 0xFFB020;
    private const ORANGE = 0xFF7A3D;
    private const CYAN = 0x3EC6E0;
    private const WHITE = 0xF2F2F2;
    private const GRAY = 0x8A8A8A;
    private const DIM = 0x5A5A5A;

    private var _status as SunStatus?;
    private var _now as Number = 0;
    private var _phase as Float = 0.0;     // the moon's phase, 0..1, read with the status
    private var _timer as Timer.Timer?;    // a fresh reading each minute while the app is open
    private var _textFont as FontType = Graphics.FONT_XTINY;
    private var _rowFont as FontType = Graphics.FONT_XTINY;
    private var _rowBoldFont as FontType = Graphics.FONT_XTINY;
    // the rows' label and value fonts grown for the wrist, then at the fēnix
    // 8's pixels (the floor); fitRows picks one pair for the reading's words
    private var _rowFonts as Array<[FontType, FontType]> = [] as Array<[FontType, FontType]>;
    private var _rowsFit as Boolean = false;   // the pair was picked for this reading
    private var _brief as Boolean = false;     // the no-location row in fewer words

    function initialize() {
        View.initialize();
    }

    function onLayout(dc as Dc) as Void {
        var h = dc.getHeight();
        // Words sized for the wrist (Lib.Size): grown on a smaller screen and
        // for a larger text size, to no more than their room: the title and
        // the times clear of the arc and the horizon, the rows within their
        // pitch (0.075 of the screen)
        _textFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, 0.044, 0.065, Graphics.FONT_XTINY);
        _rowFonts = [
            [Lib.Fmt.wordFont("RobotoCondensedRegular", h, 0.048, 0.07, Graphics.FONT_XTINY),
             Lib.Fmt.wordFont("RobotoCondensedBold", h, 0.048, 0.07, Graphics.FONT_XTINY)],
            [Lib.Fmt.wordFloor("RobotoCondensedRegular", h, 0.048, 0.07, Graphics.FONT_XTINY),
             Lib.Fmt.wordFloor("RobotoCondensedBold", h, 0.048, 0.07, Graphics.FONT_XTINY)]
        ] as Array<[FontType, FontType]>;
        _rowFont = _rowFonts[0][0];
        _rowBoldFont = _rowFonts[0][1];
        _rowsFit = false;
    }

    function onShow() as Void {
        load();
        var timer = new Timer.Timer();
        timer.start(method(:tick), 60000, true);
        _timer = timer;
    }

    function onHide() as Void {
        var timer = _timer;
        if (timer != null) {
            timer.stop();
            _timer = null;
        }
    }

    // Each minute the app stays open: the Sun moves on, and a golden or blue
    // hour may begin or end
    function tick() as Void {
        load();
        WatchUi.requestUpdate();
    }

    // The status and the Moon's actual phase (Lib.MoonPath, from where the
    // Moon and the Sun are: within a point of an almanac's share lit, where
    // Lib.Moon's mean month can be most of a day out)
    private function load() as Void {
        _now = Time.now().value();
        _status = SunModel.status(_now);
        _phase = Lib.MoonPath.phase(_now);
        sample();
        _rowsFit = false;
    }

    // The readings the store screenshot shows (sample.jungle); nothing in a normal build
    (:live)
    private function sample() as Void {
    }

    // Saturday 31 October 2026, 14:38 EDT, at 39.1 N 77.6 W, the moon waning gibbous
    (:sample)
    private function sample() as Void {
        _now = 1793471880;
        _status = SunModel.statusAt(39.1, -77.6, _now);
        _phase = Lib.MoonPath.phase(_now);
    }

    function onUpdate(dc as Dc) as Void {
        if (_status == null) {
            load();
        }
        var s = _status as SunStatus;
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.154).toNumber(), _textFont, "SUN & MOON", center);

        drawArc(dc, s, w, h);

        // Rows: golden hour, blue hour, moon
        var rowY = (h * 0.696).toNumber();
        var rowStep = (h * 0.075).toNumber();
        var labelX = (w * 0.242).toNumber();
        var valueX = (w * 0.758).toNumber();
        if (!_rowsFit) {
            fitRows(dc, s, valueX - labelX);
        }
        var rows = rowsOf(s, _brief);
        for (var i = 0; i < rows.size(); i++) {
            var y = rowY + i * rowStep;
            dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(labelX, y, _rowFont, rows[i][0] as String, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(rows[i][2] as Number, Graphics.COLOR_TRANSPARENT);
            dc.drawText(valueX, y, _rowBoldFont, rows[i][1] as String, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
        // as it looks from where you are: south of the equator the lit side
        // is the other one, which is how the opposite phase is drawn
        var moonR = (w * 0.024).toNumber();
        var drawn = (s.located && s.lat < 0.0) ? 1.0 - _phase : _phase;
        Lib.Moon.draw(dc, valueX + moonR + (w * 0.02).toNumber(), rowY + 2 * rowStep, moonR, drawn, WHITE, DIM);
    }

    // Golden hour, blue hour and the moon, the first two saying what is
    // missing before there is a location: [label, value, colour] each.
    // `brief`: "Sync phone", where "Sync the phone" has no room.
    private function rowsOf(s as SunStatus, brief as Boolean) as Array<Array> {
        var rows = [
            [s.goldenNow ? "Golden hour ends" : "Golden hour", windowEnd(s.goldenAt, s.goldenNow), ORANGE],
            [s.blueNow ? "Blue hour ends" : "Blue hour", windowEnd(s.blueAt, s.blueNow), CYAN],
            ["Moon", moonText(), WHITE]
        ] as Array<Array>;
        if (s.today == null) {
            rows[0] = ["Location", "none yet", GRAY];
            rows[1] = [brief ? "Sync phone" : "Sync the phone", "or use GPS", GRAY];
        }
        return rows;
    }

    // The rows' fonts for this reading's words, once a reading rather than
    // every update: grown for the wrist where every row's label and value
    // fit between the columns with a gap, else the fēnix 8's pixels, the
    // no-location row in fewer words where even those have no room
    private function fitRows(dc as Dc, s as SunStatus, span as Number) as Void {
        var gap = (dc.getWidth() * 0.02).toNumber();
        _rowsFit = true;
        if (_rowFonts.size() == 0) {
            return;                         // before a layout: the fonts as they are
        }
        for (var b = 0; b < 2; b++) {
            if (b == 1 && s.today != null) {
                break;                      // only the no-location row has fewer words
            }
            var rows = rowsOf(s, b == 1);
            for (var i = 0; i < _rowFonts.size(); i++) {
                var f = _rowFonts[i];
                var fits = true;
                for (var k = 0; fits && k < rows.size(); k++) {
                    fits = dc.getTextWidthInPixels(rows[k][0] as String, f[0]) + gap
                         + dc.getTextWidthInPixels(rows[k][1] as String, f[1]) <= span;
                }
                if (fits) {
                    _rowFont = f[0];
                    _rowBoldFont = f[1];
                    _brief = (b == 1);
                    return;
                }
            }
        }
        var last = _rowFonts[_rowFonts.size() - 1];
        _rowFont = last[0];
        _rowBoldFont = last[1];
        _brief = (s.today == null);
    }

    // A golden or blue hour's next start, or its end while in it; "all day"
    // in one that doesn't end in the two days worked out (near the poles)
    private function windowEnd(at as Number?, now as Boolean) as String {
        if (at != null) {
            return Lib.Fmt.clockAt(at);
        }
        return now ? "all day" : "--";
    }

    // The horizon, a dotted half-ellipse from sunrise to sunset, the sun on
    // it (below the line when it is down), and the two times at the ends
    private function drawArc(dc as Dc, s as SunStatus, w as Number, h as Number) as Void {
        var cx = w / 2;
        var horizonY = (h * 0.55).toNumber();
        var rx = w * 0.346;
        var ry = h * 0.286;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setPenWidth(2);
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawLine((w * 0.088).toNumber(), horizonY, (w * 0.912).toNumber(), horizonY);

        dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
        for (var deg = 0; deg <= 180; deg += 5) {
            var a = Math.toRadians(deg);
            dc.fillCircle(cx + (rx * Math.cos(a)).toNumber(), horizonY - (ry * Math.sin(a)).toNumber(), 2);
        }

        var today = s.today;
        var rise = (today != null) ? today.rise : null;
        var set = (today != null) ? today.set : null;
        var sunR = (w * 0.035).toNumber();
        var timesY = horizonY + (h * 0.053).toNumber();
        var riseText = (rise != null) ? Lib.Fmt.clockAt(rise) : "--";
        var setText = (set != null) ? Lib.Fmt.clockAt(set) : "--";
        if (rise != null && set != null && set > rise) {
            var t = (_now - rise).toFloat() / (set - rise);
            if (t >= 0.0 && t <= 1.0) {
                var a = Math.PI * (1.0 - t);
                dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(cx + (rx * Math.cos(a)).toNumber(), horizonY - (ry * Math.sin(a)).toNumber(), sunR);
            } else {
                // Night: a dim sun under the horizon, on the side it went down
                // or will come up: level with that side's time and inside it,
                // clear of its figures
                var r = sunR / 2;
                var label = (t < 0.0) ? riseText : setText;
                var off = (rx - dc.getTextWidthInPixels(label, _textFont) / 2 - w * 0.015 - r).toNumber();
                dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle((t < 0.0) ? cx - off : cx + off, timesY, r);
            }
        }

        dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx - rx.toNumber(), timesY, _textFont, riseText, center);
        dc.drawText(cx + rx.toNumber(), timesY, _textFont, setText, center);
    }

    // "Waxing 78%", "Full", "New"
    private function moonText() as String {
        var phase = _phase;
        var lit = (Lib.Moon.illumination(phase) * 100 + 0.5).toNumber();
        if (lit >= 99) {
            return "Full";
        }
        if (lit <= 1) {
            return "New";
        }
        return (phase < 0.5 ? "Waxing " : "Waning ") + lit.toString() + "%";
    }
}
