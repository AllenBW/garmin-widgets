import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Sensor;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// Where the two lines in the middle go so that the Sun never stands on them
module CompassReadout {

    // How far down the readout moves (up when negative) to keep clear of the
    // Sun: nothing when the Sun's disc, `r` pixels round (sx, sy), misses the
    // block that reaches from `top` to `bottom` and `half` either side of
    // `cx`; otherwise just far enough to clear it, the shorter way. `side` is
    // the way it went last (-1 up, 1 down, 0 neither): it is kept until the
    // other is shorter by more than `stay` pixels, and once the readout has
    // moved the Sun must be `aside` pixels past its left or right edge
    // before it goes back: a few degrees of a turning wrist take the Sun in
    // and out of that edge, and the edge itself moves with the heading's
    // words, so without the two margins the readout jumps to and fro
    function shift(top as Number, bottom as Number, cx as Number, half as Number,
                   sx as Number, sy as Number, r as Number, side as Number, stay as Number, aside as Number) as Number {
        if (side != 0) {
            half += aside;
        }
        if (sx + r <= cx - half || sx - r >= cx + half || sy + r <= top || sy - r >= bottom) {
            return 0;
        }
        var up = sy - r - bottom;   // negative: the block's foot just above the Sun
        var down = sy + r - top;    // positive: its head just below
        if (side < 0) {
            return (-up <= down + stay) ? up : down;
        }
        if (side > 0) {
            return (down <= -up + stay) ? down : up;
        }
        return (down <= -up) ? down : up;
    }
}

// The full app: a compass rose that turns so the direction you face is at
// the top, and inside it the sky seen from above: the horizon is the ring,
// straight up is the centre, and the sun's hourly positions run across it
// from the sunrise mark to the sunset mark. The heading is read four times
// a second while the view is on screen and smoothed so the rose glides.
class CompassView extends WatchUi.View {

    private const AMBER = 0xFFB020;
    private const ORANGE = 0xFF7A3D;
    private const PATH = 0x9A6A14;       // the hourly dots: amber, dimmed
    private const WHITE = 0xF2F2F2;
    private const GRAY = 0x8A8A8A;
    private const DIM = 0x5A5A5A;
    private const TICK = 0x3A3A3A;

    private const POLL_MS = 250;
    private const SMOOTHING = 0.5;       // how far towards each new reading per poll
    private const SETTLED = 1.0;         // degrees: smaller moves (a still wrist's noise) are not worth a redraw
    private const LABEL_EVERY = 3;       // hours between labelled dots

    private var _sky as SunSky?;
    private var _now as Number = 0;
    private var _heading as Float? = null;   // degrees clockwise from true north, smoothed; null: no compass
    private var _timer as Timer.Timer?;
    private var _headingFont as FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _lineFont as FontType = Graphics.FONT_XTINY;
    private var _letterFont as FontType = Graphics.FONT_SMALL;
    private var _labelFont as FontType = Graphics.FONT_XTINY;
    private var _side as Number = 0;         // which way the readout last moved off the Sun: -1 up, 1 down
    // the readout's block this frame, set by place(): its two lines' middles,
    // its top and bottom and its half width
    private var _headY as Number = 0;
    private var _lineY as Number = 0;
    private var _top as Number = 0;
    private var _bottom as Number = 0;
    private var _half as Number = 0;

    function initialize() {
        View.initialize();
    }

    function onLayout(dc as Dc) as Void {
        var h = dc.getHeight();
        _headingFont = Lib.Fmt.vectorFont("RobotoCondensedBold", (h * 0.10).toNumber(), Graphics.FONT_NUMBER_MEDIUM);
        // Words sized for the wrist (Lib.Size): grown on a smaller screen and
        // for a larger text size, to no more than their room: the two lines
        // in the middle 0.09 of the screen apart, the letters between the
        // ring and the ticks, the hour labels beside their dots. The longest
        // line, "rises 12:58 at 108°", takes 60 % of the ring's width at most.
        _lineFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, 0.042, 0.06, Graphics.FONT_XTINY);
        _letterFont = Lib.Fmt.wordFont("RobotoCondensedBold", h, 0.06, 0.085, Graphics.FONT_SMALL);
        _labelFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, 0.035, 0.05, Graphics.FONT_XTINY);
    }

    function onShow() as Void {
        refresh();
        if (Toybox has :Sensor) {
            Sensor.enableSensorEvents(method(:onSensor));
        }
        var timer = new Timer.Timer();
        timer.start(method(:onTick), POLL_MS, true);
        _timer = timer;
    }

    function onHide() as Void {
        var timer = _timer;
        if (timer != null) {
            timer.stop();
            _timer = null;
        }
        if (Toybox has :Sensor) {
            Sensor.enableSensorEvents(null);
        }
    }

    // The 1 Hz sensor event, and the faster poll in between
    function onSensor(info as Sensor.Info) as Void {
        if (setHeading(info.heading)) {
            WatchUi.requestUpdate();
        }
    }

    function onTick() as Void {
        var moved = false;
        if (Toybox has :Sensor) {
            moved = setHeading(Sensor.getInfo().heading);
        }
        if (moved || refresh()) {
            WatchUi.requestUpdate();
        }
    }

    // Take a compass reading in radians (null when the watch has none).
    // True when the rose needs redrawing.
    function setHeading(radians as Float?) as Boolean {
        var fixed = sampleHeading();
        if (fixed != null) {   // the sample build: a still rose
            var was = _heading;
            _heading = fixed;
            return was == null || (was as Float) != fixed;
        }
        var current = _heading;
        if (radians == null) {
            _heading = null;
            return current != null;
        }
        var target = CompassModel.headingDegrees(radians);
        if (current == null) {
            _heading = target;
            return true;
        }
        if (CompassModel.angleDiff(current, target).abs() < SETTLED) {
            return false;
        }
        _heading = CompassModel.smooth(current, target, SMOOTHING);
        return true;
    }

    // The sun maths once a minute; true when it was redone
    function refresh() as Boolean {
        var now = Time.now().value();
        if (_sky != null && now - _now < 60) {
            return false;
        }
        _now = now;
        _sky = CompassModel.status(now);
        sample();
        return true;
    }

    // A sky to draw in place of the one overhead, kept for a minute (the tests)
    function see(sky as SunSky) as Void {
        _sky = sky;
        _now = Time.now().value();
    }

    // The readout's block as last drawn: its top, its bottom, its half width
    // and the middle of its first line (the tests)
    function readout() as [Number, Number, Number, Number] {
        return [_top, _bottom, _half, _headY];
    }

    // Where the Sun's disc is drawn for a sky, at the heading now held (the tests)
    function sunAt(s as SunSky, w as Number, h as Number) as [Number, Number] {
        var heading = _heading;
        return project(s.up ? s.alt : 0.0, s.az, heading != null ? heading : 0.0, w / 2, h / 2, (w * 0.32).toNumber());
    }

    // The sky the store screenshot shows (sample.jungle); nothing in a normal build
    (:live)
    private function sample() as Void {
    }

    (:live)
    private function sampleHeading() as Float? {
        return null;
    }

    // Saturday 31 October 2026, 14:38 EDT, at 39.1 N 77.6 W, facing north
    (:sample, :shotday)
    private function sample() as Void {
        _sky = CompassModel.statusAt(39.1, -77.6, 1793471880);
    }

    // The same place at the summer solstice's noon, Sunday 21 June 2026,
    // 13:10 EDT: the Sun 74 degrees up, so in the middle of the rose, where
    // the heading and the next sun event are written (sample-noon.jungle)
    (:sample, :shotnoon)
    private function sample() as Void {
        _sky = CompassModel.statusAt(39.1, -77.6, 1782061800);
    }

    (:sample)
    private function sampleHeading() as Float? {
        return 0.0;
    }

    function onUpdate(dc as Dc) as Void {
        if (_sky == null) {
            refresh();
        }
        var s = _sky as SunSky;
        var w = dc.getWidth();
        var h = dc.getHeight();
        var heading = _heading;
        var turn = (heading != null) ? heading : 0.0;   // no compass: north up

        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        drawRose(dc, w, h, turn);
        place(dc, s, w, h, heading, turn);
        drawSky(dc, s, w, h, turn);
        drawCentre(dc, s, w, h, heading);
        drawIndex(dc, w, h);
    }

    // Ticks every 10 degrees round the rim, longer every 30, and the four
    // letters inside them, all turned so `turn` degrees is at the top
    private function drawRose(dc as Dc, w as Number, h as Number, turn as Float) as Void {
        var cx = w / 2;
        var cy = h / 2;
        var outer = w * 0.49;
        for (var deg = 0; deg < 360; deg += 10) {
            var major = (deg % 30 == 0);
            var a = Math.toRadians(deg - turn);
            var inner = major ? w * 0.43 : w * 0.455;
            dc.setPenWidth(major ? 3 : 2);
            dc.setColor(major ? GRAY : TICK, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(cx + (inner * Math.sin(a)).toNumber(), cy - (inner * Math.cos(a)).toNumber(),
                        cx + (outer * Math.sin(a)).toNumber(), cy - (outer * Math.cos(a)).toNumber());
        }
        var letters = ["N", "E", "S", "W"];
        var r = w * 0.385;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        for (var i = 0; i < 4; i++) {
            var a = Math.toRadians(i * 90 - turn);
            dc.setColor((i == 0) ? AMBER : WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx + (r * Math.sin(a)).toNumber(), cy - (r * Math.cos(a)).toNumber(), _letterFont, letters[i], center);
        }
    }

    // The horizon ring, the hourly sun positions with every third hour
    // labelled, the sunrise and sunset marks, and the sun itself: in the
    // dome when it is up, hollow on the ring at its bearing when it is down
    private function drawSky(dc as Dc, s as SunSky, w as Number, h as Number, turn as Float) as Void {
        var cx = w / 2;
        var cy = h / 2;
        var ring = (w * 0.32).toNumber();
        dc.setPenWidth(1);
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, ring);
        if (!s.located) {
            return;
        }

        var sun = project(s.up ? s.alt : 0.0, s.az, turn, cx, cy, ring);
        var dotR = (w * 0.009).toNumber();
        var labelGap = (w * 0.03).toNumber() + dotR;
        var underSun = (w * 0.05).toNumber();
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var hours = s.hours;
        for (var i = 0; i < hours.size(); i++) {
            var hour = hours[i][0];
            var p = project(hours[i][1], hours[i][2], turn, cx, cy, ring);
            dc.setColor(PATH, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(p[0], p[1], dotR);
            if (hour % LABEL_EVERY != 0) {
                continue;
            }
            // The label sits away from the centre, or towards it when the
            // dot is near the horizon, and is left out while the sun is on it
            var dx = p[0] - cx;
            var dy = p[1] - cy;
            var dist = Math.sqrt(dx * dx + dy * dy).toFloat();
            if (dist < 1.0 || ((p[0] - sun[0]).abs() < underSun && (p[1] - sun[1]).abs() < underSun)) {
                continue;
            }
            var away = (dist < ring * 0.6) ? labelGap : -labelGap;
            var lx = p[0] + (dx / dist * away).toNumber();
            var ly = p[1] + (dy / dist * away).toNumber();
            // nor where the readout is written: half a label would be left
            if ((lx - cx).abs() < _half + labelGap && ly > _top - labelGap && ly < _bottom + labelGap) {
                continue;
            }
            dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(lx, ly, _labelFont, CompassText.hourLabel(hour), center);
        }

        var mark = (w * 0.024).toNumber();
        var riseAz = s.riseAz;
        if (riseAz != null) {
            var p = project(0.0, riseAz, turn, cx, cy, ring);
            drawTriangle(dc, p[0], p[1], mark, true, AMBER);
        }
        var setAz = s.setAz;
        if (setAz != null) {
            var p = project(0.0, setAz, turn, cx, cy, ring);
            drawTriangle(dc, p[0], p[1], mark, false, ORANGE);
        }

        if (s.up) {
            // A hairline out to the horizon makes the bearing easy to read off the ticks
            var edge = project(0.0, s.az, turn, cx, cy, ring);
            dc.setPenWidth(1);
            dc.setColor(PATH, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(sun[0], sun[1], edge[0], edge[1]);
            dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(sun[0], sun[1], (w * 0.035).toNumber());
        } else {
            dc.setPenWidth(2);
            dc.setColor(PATH, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(sun[0], sun[1], (w * 0.025).toNumber());
        }
    }

    // The words in the middle: the heading, or that there is no compass
    private function headText(heading as Float?) as String {
        return heading != null ? CompassText.degrees(heading) + " " + CompassModel.cardinal(heading) : "no compass";
    }

    // Where the readout goes this frame. It rests on the middle of the rose,
    // which is where the Sun stands when it is high: at a summer noon, and
    // for hours of every day in the tropics. So when the Sun's disc would
    // touch the two lines they move up or down, just clear of it
    // (CompassReadout.shift). The Sun is the reading; the words give way.
    // Called each frame by onUpdate (and by the tests).
    function place(dc as Dc, s as SunSky, w as Number, h as Number, heading as Float?, turn as Float) as Void {
        var cx = w / 2;
        var cy = h / 2;
        var headFont = heading != null ? _headingFont : _lineFont;
        var headH = dc.getFontHeight(headFont);
        var lineH = dc.getFontHeight(_lineFont);
        var headW = dc.getTextWidthInPixels(headText(heading), headFont);
        var lineW = dc.getTextWidthInPixels(CompassText.nextLine(s), _lineFont);
        _headY = cy - (h * 0.035).toNumber();
        _lineY = cy + (h * 0.055).toNumber();
        _top = _headY - headH * 2 / 5;
        _bottom = _lineY + lineH * 2 / 5;
        _half = (headW > lineW ? headW : lineW) / 2 + (w * 0.015).toNumber();
        var move = 0;
        if (s.located && s.up) {
            var ring = (w * 0.32).toNumber();
            var sun = project(s.alt, s.az, turn, cx, cy, ring);
            var r = (w * 0.035).toNumber() + (w * 0.012).toNumber();
            move = CompassReadout.shift(_top, _bottom, cx, _half, sun[0], sun[1], r, _side,
                                        (h * 0.03).toNumber(), (w * 0.06).toNumber());
        }
        _side = move < 0 ? -1 : (move > 0 ? 1 : 0);
        _headY += move;
        _lineY += move;
        _top += move;
        _bottom += move;
    }

    // The heading, and the next sun event under it, each on a black patch
    // its own size so that no dot of the path and no hairline runs through
    // the letters
    private function drawCentre(dc as Dc, s as SunSky, w as Number, h as Number, heading as Float?) as Void {
        var cx = w / 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var headFont = heading != null ? _headingFont : _lineFont;
        var head = headText(heading);
        var line = CompassText.nextLine(s);
        var pad = (w * 0.012).toNumber();
        var headW = dc.getTextWidthInPixels(head, headFont) / 2 + pad;
        var lineW = dc.getTextWidthInPixels(line, _lineFont) / 2 + pad;
        var mid = (_headY + _lineY) / 2;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.fillRectangle(cx - headW, _top, headW * 2, mid - _top);
        dc.fillRectangle(cx - lineW, mid, lineW * 2, _bottom - mid);
        dc.setColor(heading != null ? WHITE : GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, _headY, headFont, head, center);
        dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, _lineY, _lineFont, line, center);
    }

    // The fixed mark at the top of the screen: the direction you face
    private function drawIndex(dc as Dc, w as Number, h as Number) as Void {
        var cx = w / 2;
        var cy = h / 2;
        var top = cy - (w * 0.49).toNumber();
        var tip = cy - (w * 0.44).toNumber();
        var half = (w * 0.025).toNumber();
        dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[cx, tip], [cx - half, top], [cx + half, top]] as Array<Graphics.Point2D>);
    }

    // The sky seen from above: the horizon at `ring` pixels from the
    // centre, straight up at the centre, bearings clockwise from the top
    // once the rose has turned by `turn` degrees. Below the horizon lands
    // on the ring.
    function project(alt as Float, az as Float, turn as Float, cx as Number, cy as Number, ring as Number) as [Number, Number] {
        var d = (alt > 0.0) ? (90.0 - alt) / 90.0 * ring : ring.toFloat();
        var a = Math.toRadians(az - turn);
        return [cx + (d * Math.sin(a)).toNumber(), cy - (d * Math.cos(a)).toNumber()];
    }

    // An up or down triangle `size` wide, centred on (x, y)
    private function drawTriangle(dc as Dc, x as Number, y as Number, size as Number, up as Boolean, color as ColorType) as Void {
        var half = size / 2;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (up) {
            dc.fillPolygon([[x, y - half], [x - half, y + half], [x + half, y + half]] as Array<Graphics.Point2D>);
        } else {
            dc.fillPolygon([[x, y + half], [x - half, y - half], [x + half, y - half]] as Array<Graphics.Point2D>);
        }
    }
}
