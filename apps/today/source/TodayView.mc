import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Today: the owner's list, top to bottom, and nothing else (the readings
// come from Lib.Daily, shared with the Strata face). Alarms when any
// are set, the next sun event (sunrise until it has happened, then sunset),
// the date, the time in 24-hour form, heart rate / outside temperature /
// distance walked today, and the moon with its phase. No settings. Every
// position is a fraction of the screen size.
//
// Always-on: the next sun event, the hollow time and the date, all dim and
// shifted a few pixels each minute (Lib.Aod). Well under 10 % of pixels lit.
//
// System font heights at 454 px (getFontHeight): XTINY 37, TINY 47,
// SMALL 53, NUMBER_MEDIUM 153 ("10:08" is 264 px wide).
class TodayView extends WatchUi.WatchFace {

    // Palette
    private const WHITE = 0xF2F2F2;
    private const GRAY = 0x8A8A8A;
    private const DIM = 0x5A5A5A;
    private const AMBER = 0xFFB020;
    private const ORANGE = 0xFF7A3D;
    private const RED = 0xFF4D4D;

    // The sun icon's size, a share of its line's font height: as tall as the
    // digits (Lib.Icons.sun is `s` tall, its arrow's tip to its horizon's foot;
    // 22 px beside 22 px digits at 454)
    private const SUN_ICON = 0.64;

    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;

    // Words sized for the wrist (Lib.Fmt.wordFont): each a fraction of the
    // screen as laid out for the fēnix 8, grown on a smaller screen to at
    // most the room its line has (the _MOST, a fraction of h)
    private const LABEL = 0.048;
    private const LABEL_MOST = 0.065;
    private const VALUE = 0.1;
    private const VALUE_MOST = 0.135;
    private const LINE = 0.075;
    private const LINE_MOST = 0.102;
    private const SMALL = 0.062;
    private const SMALL_MOST = 0.084;
    private const COLUMN = 0.24;     // a column's room: the columns' pitch (0.26 w) less a gap
    private const SUN_Y = 0.17;
    private const MOON_Y = 0.865;
    private const NO_SUN = "NO SUN TIMES YET";

    // Vector fonts (system fallbacks): column labels, column values, the
    // sun line, and the small text beside the moon and the alarm mark; the
    // values, the line without sun times and the moon's phase are fitted
    // to their room
    private var _labelFont as FontType = Graphics.FONT_XTINY;
    private var _valueFont as FontType = Graphics.FONT_SMALL;
    private var _valueFloor as FontType = Graphics.FONT_SMALL;
    private var _valueFit as FontType = Graphics.FONT_SMALL;
    private var _values as Array<String> = ["", "", ""] as Array<String>;   // the values it was fitted to
    private var _lineFont as FontType = Graphics.FONT_TINY;
    private var _noSunFont as FontType = Graphics.FONT_TINY;
    private var _smallFont as FontType = Graphics.FONT_XTINY;
    private var _smallFloor as FontType = Graphics.FONT_XTINY;
    private var _moonFont as FontType = Graphics.FONT_XTINY;
    private var _moonName as String = "";   // the phase it was fitted to
    private var _moonRoom as Number = 0;

    // Read when the minute changes, not on every redraw (the heart rate is live)
    private var _minute as Number = -1;
    private var _sun as [Boolean, Number]? = null;   // [isSunrise, secondsSinceMidnight]
    private var _date as String = "";
    private var _temperature as String = "--";
    private var _distance as String = "--";
    private var _alarms as Number = 0;
    private var _phase as Float = 0.0;

    // Press targets, [complication type, x, y, half width, half height]
    private var _targets as Array<Array<Number>> = [] as Array<Array<Number>>;

    // How quickly the face lights, for the watch's log
    private var _log as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _log = new Lib.Timing.Log("Today");
        _burnIn = Lib.Aod.required();
    }

    function onLayout(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        Lib.Icons.setWidth(w);                   // the sun icon's line weights
        _labelFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, LABEL, LABEL_MOST, Graphics.FONT_XTINY);
        _valueFont = Lib.Fmt.wordFont("RobotoCondensedBold", h, VALUE, VALUE_MOST, Graphics.FONT_SMALL);
        _valueFit = _valueFont;
        _values = ["", "", ""] as Array<String>;
        _lineFont = Lib.Fmt.wordFont("RobotoCondensedBold", h, LINE, LINE_MOST, Graphics.FONT_TINY);
        _smallFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, SMALL, SMALL_MOST, Graphics.FONT_XTINY);
        _moonFont = _smallFont;
        _moonName = "";
        _moonRoom = Lib.Size.chord(w, h, (h * MOON_Y).toNumber() + dc.getFontHeight(_smallFont) / 2, 0.02)
            - 2 * (w * 0.035).toNumber() - (w * 0.025).toNumber();

        // Where no word grew (the fēnix 8 at the default text size) each is
        // its own least and there is nothing to fit
        _valueFloor = _valueFont;
        _smallFloor = _smallFont;
        _noSunFont = _lineFont;
        if (Lib.Size.grow(h) <= 1.0) {
            return;
        }
        _valueFloor = Lib.Fmt.wordFloor("RobotoCondensedBold", h, VALUE, VALUE_MOST, Graphics.FONT_SMALL);
        _smallFloor = Lib.Fmt.wordFloor("RobotoCondensedRegular", h, SMALL, SMALL_MOST, Graphics.FONT_XTINY);

        // The words that could run out of room near the rim, measured at
        // the line's edge nearer it: the line without sun times (fixed, so
        // fitted here) and the moon's phase beside its disc (when it changes)
        _noSunFont = Lib.Fmt.fitFont(dc, NO_SUN,
            [_lineFont, Lib.Fmt.wordFloor("RobotoCondensedBold", h, LINE, LINE_MOST, Graphics.FONT_TINY)] as Array<FontType>,
            Lib.Size.chord(w, h, (h * SUN_Y).toNumber() - dc.getFontHeight(_lineFont) / 2, 0.03));
    }

    // The once-a-minute readings
    function refresh() as Void {
        var minute = System.getClockTime().min;
        if (minute == _minute) {
            return;
        }
        _minute = minute;
        _sun = Lib.Sun.next(Lib.Sun.today());
        _date = Lib.Daily.date();
        _temperature = Lib.Daily.temperature();
        _distance = Lib.Daily.distance();
        _alarms = Lib.Daily.alarms();
        _phase = Lib.Moon.phase();
        sample();
    }

    // The readings of the store screenshot (designs/preview sample day);
    // the sample build (sample.jungle) swaps these in for the live ones
    (:live)
    private function sample() as Void {
    }

    (:sample)
    private function sample() as Void {
        _sun = [false, 19 * 3600 + 22 * 60] as [Boolean, Number];
        _date = "FRI OCT 31";
        _temperature = "46°F";
        _distance = "3.4";
        _alarms = 1;
        _phase = 0.62;
    }

    // The live heart rate and the distance unit are read at draw time
    (:live)
    private function heartRate() as String {
        return Lib.Daily.heartRate();
    }

    (:sample)
    private function heartRate() as String {
        return "72";
    }

    (:live)
    private function distanceLabel() as String {
        return Lib.Daily.distanceLabel();
    }

    (:sample)
    private function distanceLabel() as String {
        return "MILES";
    }

    function onUpdate(dc as Dc) as Void {
        var started = System.getTimer();
        refresh();
        _log.part = System.getTimer() - started;   // the readings: the face's costly part
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (!_awake && _burnIn) {
            drawAlwaysOn(dc);
        } else {
            drawActive(dc);
            _log.frame(started, true);
        }
    }

    function onEnterSleep() as Void {
        _awake = false;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        Lib.Device.woke();     // the wake's first frame takes the alarm count as held
        _awake = true;
        _log.wake();
        _minute = -1;   // re-read everything on the next draw
        WatchUi.requestUpdate();
    }

    // The native widget to open for a press at (x, y), or null
    function targetAt(x as Number, y as Number) as Complications.Type? {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if ((x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
                return t[0] as Complications.Type;
            }
        }
        return null;
    }

    // ---------------------------------------------------------------- active

    private function drawActive(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var targets = [] as Array<Array<Number>>;

        // Alarms, only when any are set
        if (_alarms > 0) {
            drawAlarms(dc, cx, (h * 0.085).toNumber(), w, _alarms, GRAY);
        }

        // The next sun event: sunrise until it has happened, then sunset
        var sunY = (h * SUN_Y).toNumber();
        var sun = _sun;
        if (sun != null) {
            drawSunLine(dc, cx, sunY, w, sun[0], Lib.Sun.left(sun[1], nowSeconds()), _lineFont, sun[0] ? AMBER : ORANGE, WHITE);
            var type = sun[0] ? Complications.COMPLICATION_TYPE_SUNRISE : Complications.COMPLICATION_TYPE_SUNSET;
            targets.add([type as Number, cx, sunY, (w * 0.3).toNumber(), (h * 0.05).toNumber()]);
        } else {
            dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, sunY, _noSunFont, NO_SUN, center);
        }

        // Date: weekday, month, day of the month
        var dateY = (h * 0.265).toNumber();
        dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, dateY, Graphics.FONT_TINY, _date, center);
        targets.add([Complications.COMPLICATION_TYPE_CALENDAR_EVENTS as Number, cx, dateY, (w * 0.25).toNumber(), (h * 0.045).toNumber()]);

        // Time, 24-hour
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.455).toNumber(), Graphics.FONT_NUMBER_MEDIUM, timeString(), center);

        // Three columns, label over value: heart rate, outside temperature,
        // distance walked today (the unit is the label)
        var columns = [
            [Complications.COMPLICATION_TYPE_HEART_RATE, "HR", heartRate(), RED],
            [Complications.COMPLICATION_TYPE_CURRENT_TEMPERATURE, "OUTSIDE", _temperature, WHITE],
            [Complications.COMPLICATION_TYPE_STEPS, distanceLabel(), _distance, WHITE]
        ];
        var xs = [w * 0.24, w * 0.5, w * 0.76];
        var labelY = (h * 0.655).toNumber();
        var valueY = (h * 0.735).toNumber();
        var valueFont = valuesFont(dc, [columns[0][2], columns[1][2], columns[2][2]] as Array<String>, (w * COLUMN).toNumber());
        for (var i = 0; i < 3; i++) {
            var x = xs[i].toNumber();
            dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, labelY, _labelFont, columns[i][1] as String, center);
            dc.setColor(columns[i][3] as Number, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, valueY, valueFont, columns[i][2] as String, center);
            targets.add([columns[i][0] as Number, x, (labelY + valueY) / 2, (w * 0.12).toNumber(), (h * 0.09).toNumber()]);
        }

        // The moon and the name of its phase
        drawMoon(dc, cx, (h * MOON_Y).toNumber(), w);
        _targets = targets;
    }

    // The values' font: the grown one, or its least where a value would run
    // past its column (all three alike); measured only when a value changes,
    // and never where they are one size (the heart rate changes often)
    private function valuesFont(dc as Dc, values as Array<String>, room as Number) as FontType {
        if (_valueFloor == _valueFont) {
            return _valueFont;
        }
        var same = true;
        for (var i = 0; i < values.size(); i++) {
            same = same && values[i].equals(_values[i]);
        }
        if (!same) {
            _values = values;
            _valueFit = _valueFont;
            for (var i = 0; i < values.size(); i++) {
                if (dc.getTextWidthInPixels(values[i], _valueFont) > room) {
                    _valueFit = _valueFloor;
                }
            }
        }
        return _valueFit;
    }

    // A rising or setting sun (Lib.Icons.sun, never the word) in `color`
    // beside the time in `textColor`, the pair centred on (cx, y), the icon
    // about as tall as the digits
    private function drawSunLine(dc as Dc, cx as Number, y as Number, w as Number, isRise as Boolean,
                                 time as String, font as FontType, color as ColorType, textColor as ColorType) as Void {
        var s = dc.getFontHeight(font) * SUN_ICON;
        var iconW = s * 1.04;                    // Lib.Icons.sun's horizon, end to end
        var gap = w * 0.02;
        var x = cx - (iconW + gap + dc.getTextWidthInPixels(time, font)) / 2.0;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        Lib.Icons.sun(dc, x + iconW / 2.0, y.toFloat(), s, isRise);
        dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + iconW + gap, y, font, time, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // An alarm clock (a dial with two hands and two bells) and the number of
    // alarms set, centred on (cx, y). Public so the tests can draw it: the
    // simulator never has an alarm set.
    function drawAlarms(dc as Dc, cx as Number, y as Number, w as Number, count as Number, color as ColorType) as Void {
        var r = (w * 0.02).toNumber();
        var gap = (w * 0.015).toNumber();
        var text = count.toString();
        var textW = dc.getTextWidthInPixels(text, _smallFont);
        var x = cx - (2 * r + gap + textW) / 2 + r;   // the dial's centre
        var d = (r * 0.75).toNumber();
        dc.setPenWidth(2);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(x, y, r);
        dc.drawLine(x, y, x, y - r + 3);               // hand to 12
        dc.drawLine(x, y, x + r - 3, y);               // hand to 3
        dc.drawLine(x - d, y - d, x - d - 3, y - d - 3);   // bell at 10:30
        dc.drawLine(x + d, y - d, x + d + 3, y - d - 3);   // bell at 1:30
        dc.drawText(x + r + gap, y, _smallFont, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawMoon(dc as Dc, cx as Number, y as Number, w as Number) as Void {
        var r = (w * 0.035).toNumber();
        var gap = (w * 0.025).toNumber();
        var name = Lib.Moon.name(_phase);
        if (!name.equals(_moonName)) {   // fitted when the phase changes, not every frame
            _moonName = name;
            _moonFont = Lib.Fmt.fitFont(dc, name, [_smallFont, _smallFloor] as Array<FontType>, _moonRoom);
        }
        var textW = dc.getTextWidthInPixels(name, _moonFont);
        var x = cx - (2 * r + gap + textW) / 2;
        Lib.Moon.draw(dc, x + r, y, r, _phase, WHITE, DIM);
        dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + 2 * r + gap, y, _moonFont, name, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ------------------------------------------------------------- always-on

    private function drawAlwaysOn(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        // Walk a 5x5 grid of offsets, one step per minute (±12 px at 454)
        var off = Lib.Aod.offset(System.getClockTime().min, (w * 0.013).toNumber());
        var cx = w / 2 + off[0];

        // The next sun event, dim
        var sun = _sun;
        if (sun != null) {
            drawSunLine(dc, cx, (h * 0.28).toNumber() + off[1], w, sun[0], Lib.Sun.left(sun[1], nowSeconds()), Graphics.FONT_XTINY, DIM, DIM);
        }

        // Hollow time: only the glyph outlines are lit
        Lib.Aod.drawHollowText(dc, cx, (h * 0.485).toNumber() + off[1],
            Graphics.FONT_NUMBER_MEDIUM, timeString(), GRAY, center);

        // The date, dim
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.70).toNumber() + off[1], Graphics.FONT_XTINY, _date, center);

        _targets = [] as Array<Array<Number>>;
    }

    // ---------------------------------------------------------------- shared

    private function timeString() as String {
        return Lib.Fmt.clock24(nowSeconds());
    }

    (:live)
    private function nowSeconds() as Number {
        var clock = System.getClockTime();
        return clock.hour * 3600 + clock.min * 60;
    }

    (:sample)
    private function nowSeconds() as Number {
        return 14 * 3600 + 38 * 60;
    }
}
