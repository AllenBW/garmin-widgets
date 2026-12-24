import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// Rings, after the store face the owner picked. Three thick rings run up
// the left side from a common lower edge just left of six o'clock, each
// ending a little short of the one outside it near one o'clock. Each fills
// clockwise from its lower end in its colour over a track of the same hue,
// dimmed: steps against the step goal outside, floors against the floors
// goal in the middle (a segment per floor), Body Battery inside. Each
// ring's number is written along its own circle past its lower end, in its
// colour, after an icon: the miles walked, or the steps if the settings
// say so (StepRing; a star once the step goal is met), the floors, the
// Body Battery. Down the right side, right-aligned
// with an icon after each: the moon, the heart rate, the date (an alarm
// clock when alarms are set), the time in 24-hour form and the theme's
// colour, the next sunrise or sunset, the outside temperature.
//
// Holding the time steps through the looks (Lib.Look): the colours set,
// high visibility (fluorescent rings, the time orange, the text pure
// white), low light (ember and cream), and the day's colour set; the date
// shows the look's name for a moment.
//
// Always-on: the rings' fills as hairlines in a quarter of their colour,
// the hollow time, the date and the sun event, dim, shifted each minute.
class RingsView extends WatchUi.WatchFace {

    private const WHITE = 0xF2F2F2;
    private const TIME = -1;             // the time's press target: the looks
    private const DIM = 0x5A5A5A;
    private const AMBER = 0xFFB020;
    private const ORANGE = 0xFF7A3D;
    private const YELLOW = 0xFFD83D;

    // Ring geometry, fractions of the width: radius and the clockwise-from-
    // 12 angle each ring ends at near the top. The lower ends line up on a
    // vertical a little left of the centre.
    private const RADII = [0.455, 0.375, 0.295] as Array<Float>;
    private const TOPS = [38.0, 30.0, 20.0] as Array<Float>;
    private const LOWER_X = 0.07;
    private const RING_WIDTH = 0.062;
    private const TRACK = 0.36;          // a track's brightness against its ring
    private const SEGMENT_GAP = 4.0;     // degrees between floor segments

    // The right column
    private const VALUE_X = 0.80;
    private const ICON_X = 0.862;
    private const TIME_RIGHT = 0.905;
    private const ROWS = [0.205, 0.285, 0.36, 0.5, 0.645, 0.725] as Array<Float>;   // moon, HR, date, time, sun, temperature

    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
    private var _theme as Array<Number> = Themes.colors(Themes.SUNSET);
    private var _look as Number = Lib.Look.YOURS;
    private var _day as Number = 0;                // the day it was read on: a new day, a new daily look
    private var _white as Number = WHITE;   // the column's text and icons
    private var _stepCount as Boolean = false;   // the outer ring's number: steps, not distance

    // Words sized for the wrist (Lib.Fmt.wordFont): the column's rows and
    // the rings' numbers, a fraction of the screen as laid out for the
    // fēnix 8, grown on a smaller screen to at most MOST, where a row's
    // capitals still leave a quarter of the rows' pitch (0.075 h) between
    // them, and the rings' numbers a quarter of the rings' (0.08 w)
    private const ROW = 0.088;
    private const RING = 0.085;
    private const MOST = 0.11;
    private const SMALL = 0.055;
    private const SMALL_MOST = 0.075;

    private var _timeFont as FontType = Graphics.FONT_NUMBER_MILD;
    private var _rowFont as FontType = Graphics.FONT_TINY;
    private var _rowFloor as FontType = Graphics.FONT_TINY;
    private var _rowPlain as FontType = Graphics.FONT_TINY;   // the rows as laid out for the fēnix 8, ungrown: a fit's last resort
    private var _dateFont as FontType = Graphics.FONT_TINY;   // the date's row, fitted to its room
    private var _dateText as String = "";                     // the words it was fitted to
    private var _dateRoom as Number = 0;                      // from the inner ring to the column's edge
    private var _ringFont as Graphics.VectorFont? = null;   // the numbers along the rings
    private var _ringPlain as Graphics.VectorFont? = null;  // the same, ungrown (null where nothing grew)
    private var _bodyFont as Graphics.VectorFont? = null;   // the inner ring's number, fitted with the temperature
    private var _tempFont as FontType = Graphics.FONT_TINY; // the temperature's row, fitted beside it
    private var _corner as Array<String> = ["", ""] as Array<String>;   // [Body Battery, temperature] they were fitted to
    private var _smallFont as FontType = Graphics.FONT_XTINY;

    // Read when the minute changes; the heart rate is live
    private var _minute as Number = -1;
    private var _sun as [Boolean, Number]? = null;
    private var _date as String = "";
    private var _temperature as String = "--";
    private var _distance as String = "--";
    private var _steps as Number? = null;
    private var _stepGoal as Number? = null;
    private var _floors as Number? = null;
    private var _floorGoal as Number? = null;
    private var _body as Number? = null;
    private var _alarms as Number = 0;
    private var _phase as Float = 0.0;

    // Press targets, [complication type, x, y, half width, half height];
    // the rings are hit by radius and angle instead
    private var _targets as Array<Array<Number>> = [] as Array<Array<Number>>;

    // How quickly the face lights, for the watch's log
    private var _log as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _log = new Lib.Timing.Log("Rings");
        _burnIn = Lib.Aod.required();
        reloadSettings();
    }

    // The theme from the fēnix 8's watch face editor (its style) or the
    // Theme property (the phone app, the watch's menu, the simulator),
    // whichever was changed last (Choices.editor)
    function reloadSettings() as Void {
        var theme = Choices.number(Choices.editor(), "Theme", Themes.SUNSET);
        theme = (theme >= 0 && theme < Themes.BLAZE) ? theme : Themes.SUNSET;
        _look = Lib.Look.mode();
        _day = Lib.Look.today();
        if (_look == Lib.Look.BRIGHT) {
            theme = Themes.BRIGHT;
        } else if (_look == Lib.Look.BRIGHT_BLUE) {
            theme = Themes.BRIGHT_BLUE;
        } else if (_look == Lib.Look.BRIGHT_GREEN) {
            theme = Themes.BRIGHT_GREEN;
        } else if (_look == Lib.Look.LOW) {
            theme = Themes.LOW;
        } else if (_look == Lib.Look.DAILY) {
            theme = Themes.PERSONAS[Lib.Look.day(Themes.PERSONAS.size())];
        }
        _theme = Themes.colors(theme);
        _stepCount = Choices.number({} as Dictionary<String, Number>, "StepRing", 0) == 1;
        _white = Lib.Look.bright(_look) ? Lib.Look.WHITE : ((_look == Lib.Look.LOW) ? Lib.Look.CREAM : WHITE);
    }

    // The colours, [outer, middle, inner, time], as drawn (the tests)
    function colors() as Array<Number> {
        return _theme;
    }

    // Whether (x, y) is on the time, where a hold steps to the next look
    function timeAt(x as Number, y as Number) as Boolean {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] == TIME && (x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
                return true;
            }
        }
        return false;
    }

    function onLayout(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        _timeFont = Lib.Fmt.vectorFont("BionicBold", (w * 0.3).toNumber(), Graphics.FONT_NUMBER_MEDIUM);
        _rowFont = Lib.Fmt.wordFont("BionicBold", h, ROW, MOST, Graphics.FONT_TINY);
        _smallFont = Lib.Fmt.wordFont("RobotoCondensedBold", h, SMALL, SMALL_MOST, Graphics.FONT_XTINY);
        var ring = Lib.Fmt.wordFont("BionicBold", h, RING, MOST, Graphics.FONT_TINY);
        _ringFont = (ring instanceof Graphics.VectorFont) ? ring : null;
        _bodyFont = _ringFont;
        _tempFont = _rowFont;
        _corner = ["", ""] as Array<String>;

        // Where words grew, the least each row may be, and the rows and the
        // rings' numbers as laid out for the fēnix 8 (their size before
        // words grew), for where even the least would collide: the date
        // with the inner ring, the temperature with the Body Battery's
        // number. Where nothing grew there is nothing to fit.
        _rowFloor = _rowFont;
        _rowPlain = _rowFont;
        _ringPlain = null;
        if (Lib.Size.grow(h) > 1.0) {
            _rowFloor = Lib.Fmt.wordFloor("BionicBold", h, ROW, MOST, Graphics.FONT_TINY);
            _rowPlain = Lib.Fmt.wordFont("BionicBold", h, ROW, ROW, Graphics.FONT_TINY);
            var plain = Lib.Fmt.wordFont("BionicBold", h, RING, RING, Graphics.FONT_TINY);
            _ringPlain = (plain instanceof Graphics.VectorFont && _ringFont != null) ? plain : null;
        }

        // The date's row runs left towards the inner ring, inside it, and is
        // nearest the ring's inner edge at the row's top: its room is from
        // there, less a gap, to the column's edge
        _dateFont = _rowFont;
        _dateText = "";
        var dy = h / 2 - ((h * ROWS[2]).toNumber() - dc.getFontHeight(_rowFont) / 2);
        var inner = w * (RADII[2] - RING_WIDTH / 2);
        var edge = w / 2 - ((dy < inner) ? Math.sqrt(inner * inner - dy * dy) : 0.0);
        _dateRoom = ((w * VALUE_X).toNumber() - edge - w * 0.03).toNumber();
    }

    // The temperature's row and the Body Battery's number, which runs along
    // the inner ring's circle from six o'clock up into the row's corner on
    // a smaller watch (by its width and size): the temperature in the
    // largest of the rows' fonts that clears it, else the number as laid
    // out for the fēnix 8 too. Measured when either changes, not every frame.
    private function fitCorner(dc as Dc, w as Number, h as Number, body as String, temp as String, row as Number) as Void {
        if (body.equals(_corner[0]) && temp.equals(_corner[1])) {
            return;
        }
        _corner = [body, temp] as Array<String>;
        _bodyFont = _ringFont;
        _tempFont = _rowFont;
        var plain = _ringPlain;
        if (plain == null) {   // nothing grew: as laid out
            return;
        }
        var fonts = [_rowFont, _rowFloor, _rowPlain] as Array<FontType>;
        var base = row - dc.getFontHeight(_rowFont) / 2 + Graphics.getFontAscent(_rowFont);   // the row's foot, at its largest
        var right = (w * VALUE_X).toNumber() - (w * 0.015).toNumber();
        var room = right - reach(dc, w, h, _ringFont as Graphics.VectorFont, body, base);
        _tempFont = Lib.Fmt.fitFont(dc, temp, fonts, room);
        if (dc.getTextWidthInPixels(temp, _tempFont) > room) {
            _bodyFont = plain;
            _tempFont = Lib.Fmt.fitFont(dc, temp, fonts, right - reach(dc, w, h, plain, body, base));
        }
    }

    // How far right the inner ring's number in `font` reaches at or above
    // `base` (a row's foot below the middle): it is centred on the ring's
    // circle, its feet outward, starting w * 0.045 past six o'clock
    // (drawRingLabel) and rising towards three. 0 where it stays below.
    private function reach(dc as Dc, w as Number, h as Number, font as Graphics.VectorFont, text as String, base as Number) as Number {
        var r = w * RADII[2];
        var fh = dc.getFontHeight(font);
        var feet = r - fh / 2.0 + Graphics.getFontAscent(font);
        var tops = feet - fh * 0.5;   // Bionic's digits are half its height
        var a = (w * 0.045 + dc.getTextWidthInPixels(text, font)) / r;   // its end, radians past six o'clock
        var below = (base - h / 2).toFloat();
        var c = Math.cos(a);
        if (a < Math.PI / 2 && tops * c > below) {
            return 0;
        }
        var rho = (a < Math.PI / 2 && feet * c > below) ? below / c : feet;
        return (w / 2 + rho * Math.sin(a)).toNumber();
    }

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
        var steps = Goals.steps();
        _steps = steps[0];
        _stepGoal = steps[1];
        var floors = Goals.floors();
        _floors = floors[0];
        _floorGoal = floors[1];
        _body = Goals.bodyBattery();
        _alarms = Lib.Daily.alarms();
        _phase = Lib.Moon.phase();
        sample();
    }

    // Nothing, or in a sample build (sample.jungle) the readings the store
    // screenshot shows in place of the live ones
    (:live)
    private function sample() as Void {
    }

    (:sample)
    private function sample() as Void {
        _sun = [false, 19 * 3600 + 22 * 60] as [Boolean, Number];
        _date = "FRI OCT 31";
        _temperature = Lib.Fmt.temperatureWithUnit(7.8);
        _distance = Lib.Fmt.distanceValue(547177);   // 3.4 mi
        _steps = 6214;
        _stepGoal = 8000;
        _floors = 8;
        _floorGoal = 10;
        _body = 82;
        _alarms = 1;
        _phase = 0.62;
    }

    // For the tests: show these goal values until the next read is due
    function setGoals(steps as Number?, stepGoal as Number?, floors as Number?, floorGoal as Number?, body as Number?) as Void {
        _steps = steps;
        _stepGoal = stepGoal;
        _floors = floors;
        _floorGoal = floorGoal;
        _body = body;
        _minute = System.getClockTime().min;
    }

    function onUpdate(dc as Dc) as Void {
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _day) {
            reloadSettings();                  // past midnight: the new day's look
        }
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
        _minute = -1;
        WatchUi.requestUpdate();
    }

    // Where ring i starts, clockwise from 12: its lower end
    function lowerAngle(i as Number) as Float {
        return 180.0 + Math.toDegrees(Math.asin(LOWER_X / RADII[i])).toFloat();
    }

    // How far ring i sweeps, clockwise, to its upper end
    function span(i as Number) as Float {
        return 360.0 + TOPS[i] - lowerAngle(i);
    }

    // The native widget to open for a press at (x, y): a ring by its radius
    // and angle, else a row of the column, else null
    function targetAt(x as Number, y as Number) as Complications.Type? {
        if (_targets.size() == 0) {
            return null;
        }
        var settings = Lib.Device.settings();
        var w = settings.screenWidth;
        var dx = x - w / 2.0;
        var dy = y - settings.screenHeight / 2.0;
        var r = Math.sqrt(dx * dx + dy * dy) / w;
        var deg = Math.toDegrees(Math.atan2(dx, -dy));   // clockwise from 12
        if (deg < 0) {
            deg += 360;
        }
        var types = [Complications.COMPLICATION_TYPE_STEPS, Complications.COMPLICATION_TYPE_FLOORS_CLIMBED, Complications.COMPLICATION_TYPE_BODY_BATTERY];
        for (var i = 0; i < 3; i++) {
            var along = deg - lowerAngle(i);
            if (along < 0) {
                along += 360;
            }
            if ((r - RADII[i]).abs() <= RING_WIDTH * 0.8 && along <= span(i)) {
                return types[i];
            }
        }
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] != TIME && (x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
                return t[0] as Complications.Type;
            }
        }
        return null;
    }

    // The outer ring's number: the steps ("6,214") or the distance ("3.4 MI")
    function outerLabel() as String {
        if (_stepCount) {
            return (_steps != null) ? Lib.Fmt.thousands(_steps as Number) : "--";
        }
        return _distance + " " + Lib.Fmt.distanceUnit().toUpper();
    }

    // ---------------------------------------------------------------- active

    private function drawActive(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;
        var right = Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER;
        var targets = [] as Array<Array<Number>>;
        var width = (w * RING_WIDTH).toNumber();

        // The rings and their numbers
        drawRing(dc, cx, cy, w, 0, Goals.fraction(_steps, _stepGoal), width);
        drawSegments(dc, cx, cy, w, 1, _floors, _floorGoal, width);
        drawRing(dc, cx, cy, w, 2, Goals.fraction(_body, 100), width);
        var rows = [] as Array<Number>;
        for (var i = 0; i < ROWS.size(); i++) {
            rows.add((h * ROWS[i]).toNumber());
        }
        var body = (_body != null) ? (_body as Number).toString() : "--";
        fitCorner(dc, w, h, body, _temperature, rows[5]);
        var goalMet = _steps != null && _stepGoal != null && (_stepGoal as Number) > 0 && (_steps as Number) >= (_stepGoal as Number);
        drawRingLabel(dc, cx, cy, w, 0, outerLabel(), goalMet ? :star : :feet, _ringFont);
        drawRingLabel(dc, cx, cy, w, 1, (_floors != null) ? (_floors as Number).toString() : "--", :stairs, _ringFont);
        drawRingLabel(dc, cx, cy, w, 2, body, :bolt, _bodyFont);

        // The right column
        var valueX = (w * VALUE_X).toNumber();
        var iconX = (w * ICON_X).toNumber();
        var icon = (w * 0.052).toNumber();

        Lib.Moon.draw(dc, iconX, rows[0], (w * 0.032).toNumber(), _phase, _white, DIM);

        dc.setColor(_white, Graphics.COLOR_TRANSPARENT);
        dc.drawText(valueX, rows[1], _rowFont, heartRate(), right);
        drawHeart(dc, iconX, rows[1], icon, _white);
        targets.add([Complications.COMPLICATION_TYPE_HEART_RATE as Number, valueX - (w * 0.06).toNumber(), rows[1], (w * 0.14).toNumber(), (h * 0.035).toNumber()]);

        dc.setColor(_white, Graphics.COLOR_TRANSPARENT);
        var date = Lib.Look.shown() ? Lib.Look.title(_look, Themes.NAMES) : _date;
        if (!date.equals(_dateText)) {   // fitted when the words change, not every frame
            _dateText = date;
            _dateFont = Lib.Fmt.fitFont(dc, date, [_rowFont, _rowFloor, _rowPlain] as Array<FontType>, _dateRoom);
        }
        dc.drawText(valueX, rows[2], _dateFont, date, right);
        if (_alarms > 0) {
            drawAlarm(dc, iconX, rows[2], icon, _alarms, _white);
        }
        targets.add([Complications.COMPLICATION_TYPE_CALENDAR_EVENTS as Number, valueX - (w * 0.15).toNumber(), rows[2], (w * 0.18).toNumber(), (h * 0.03).toNumber()]);

        dc.setColor(_theme[3], Graphics.COLOR_TRANSPARENT);
        dc.drawText((w * TIME_RIGHT).toNumber(), rows[3], _timeFont, timeString(), right);
        targets.add([TIME, (w * 0.71).toNumber(), rows[3], (w * 0.2).toNumber(), (h * 0.07).toNumber()]);

        var sun = _sun;
        dc.setColor(_white, Graphics.COLOR_TRANSPARENT);
        if (sun != null) {
            dc.drawText(valueX, rows[4], _rowFont, Lib.Sun.left(sun[1], clockSeconds()), right);
            drawSunIcon(dc, iconX, rows[4], icon, sun[0]);
            var type = sun[0] ? Complications.COMPLICATION_TYPE_SUNRISE : Complications.COMPLICATION_TYPE_SUNSET;
            targets.add([type as Number, valueX - (w * 0.06).toNumber(), rows[4], (w * 0.14).toNumber(), (h * 0.035).toNumber()]);
        } else {
            dc.drawText(valueX, rows[4], _rowFont, "--", right);
        }

        dc.setColor(_white, Graphics.COLOR_TRANSPARENT);
        dc.drawText(valueX, rows[5], _tempFont, _temperature, right);
        drawThermometer(dc, iconX, rows[5], icon, _white);
        targets.add([Complications.COMPLICATION_TYPE_CURRENT_TEMPERATURE as Number, valueX - (w * 0.06).toNumber(), rows[5], (w * 0.14).toNumber(), (h * 0.035).toNumber()]);

        _targets = targets;
    }

    // Ring i: the dim track over its whole sweep, then `fraction` of it lit
    // from the lower end, round ends on both
    private function drawRing(dc as Dc, cx as Number, cy as Number, w as Number, i as Number, fraction as Float, width as Number) as Void {
        var r = w * RADII[i];
        var color = _theme[i];
        var start = lowerAngle(i);
        var sweep = span(i);
        arc(dc, cx, cy, r, start, sweep, width, Themes.shade(color, TRACK));
        if (fraction > 0.0) {
            arc(dc, cx, cy, r, start, sweep * fraction, width, color);
        }
    }

    // The floors ring: a segment per floor of the goal, the climbed ones
    // lit from the lower end; a plain ring with no goal or a huge one
    private function drawSegments(dc as Dc, cx as Number, cy as Number, w as Number, i as Number,
                                  climbed as Number?, goal as Number?, width as Number) as Void {
        if (goal == null || goal <= 0 || goal > 30) {
            drawRing(dc, cx, cy, w, i, Goals.fraction(climbed, goal), width);
            return;
        }
        var r = w * RADII[i];
        var color = _theme[i];
        var track = Themes.shade(color, TRACK);
        // Square-ended segments with gaps between, round ends on the ring's two ends
        var start = lowerAngle(i);
        var each = span(i) / goal;
        var done = (climbed != null) ? climbed : 0;
        for (var s = 0; s < goal; s++) {
            var from = start + s * each + ((s == 0) ? 0.0 : SEGMENT_GAP / 2);
            var to = start + (s + 1) * each - ((s == goal - 1) ? 0.0 : SEGMENT_GAP / 2);
            dc.setColor(s < done ? color : track, Graphics.COLOR_TRANSPARENT);
            Lib.Arcs.drawClockwise(dc, cx, cy, r, from, to - from, width);
        }
        var a = Lib.Arcs.point(cx, cy, r, start);
        var b = Lib.Arcs.point(cx, cy, r, start + span(i));
        dc.setColor(done > 0 ? color : track, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(a[0], a[1], width / 2);
        dc.setColor(done >= goal ? color : track, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(b[0], b[1], width / 2);
    }

    // An arc with round ends, clockwise from startDeg (clockwise from 12)
    private function arc(dc as Dc, cx as Number, cy as Number, r as Float, startDeg as Float, sweep as Float, width as Number, color as Number) as Void {
        if (sweep <= 0.0) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        Lib.Arcs.drawClockwise(dc, cx, cy, r, startDeg, sweep, width);
        var a = Lib.Arcs.point(cx, cy, r, startDeg);
        var b = Lib.Arcs.point(cx, cy, r, startDeg + sweep);
        dc.fillCircle(a[0], a[1], width / 2);
        dc.fillCircle(b[0], b[1], width / 2);
    }

    // Ring i's number: an icon straight below the centre on the ring's
    // circle, then the text along the circle towards three o'clock
    private function drawRingLabel(dc as Dc, cx as Number, cy as Number, w as Number, i as Number, text as String, icon as Symbol,
                                   font as Graphics.VectorFont?) as Void {
        var r = w * RADII[i];
        var color = _theme[i];
        var size = (w * 0.052).toNumber();
        var at = Lib.Arcs.point(cx, cy, r, 180);
        drawIcon(dc, at[0].toNumber(), at[1].toNumber(), size, icon, (icon == :star) ? YELLOW : color);

        // The text starts this far round from the icon
        var startDeg = 180.0 - Math.toDegrees((w * 0.045) / r).toFloat();
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (font != null && (dc has :drawRadialText)) {
            dc.drawRadialText(cx, cy, font, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER,
                Lib.Arcs.toDc(startDeg), r, Graphics.RADIAL_TEXT_DIRECTION_COUNTER_CLOCKWISE);
        } else {
            var p = Lib.Arcs.point(cx, cy, r, startDeg);
            dc.drawText(p[0], p[1], _smallFont, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // ---------------------------------------------------------------- glyphs

    private function drawIcon(dc as Dc, x as Number, y as Number, size as Number, icon as Symbol, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (icon == :star) {
            drawStar(dc, x, y, size / 2 + 1, color);
        } else if (icon == :feet) {
            var rx = size * 0.16;
            var ry = size * 0.3;
            dc.fillEllipse(x - size * 0.2, y + size * 0.12, rx, ry);
            dc.fillEllipse(x + size * 0.2, y - size * 0.08, rx, ry);
            dc.fillCircle(x - size * 0.2, y - size * 0.3, size * 0.11);
            dc.fillCircle(x + size * 0.2, y - size * 0.5, size * 0.11);
        } else if (icon == :stairs) {
            var s = size / 3;
            var x0 = x - size / 2;
            var y0 = y + size / 2;
            dc.fillPolygon([[x0, y0], [x0, y0 - s], [x0 + s, y0 - s], [x0 + s, y0 - 2 * s], [x0 + 2 * s, y0 - 2 * s],
                [x0 + 2 * s, y0 - 3 * s], [x0 + 3 * s, y0 - 3 * s], [x0 + 3 * s, y0]] as Array<Graphics.Point2D>);
        } else if (icon == :bolt) {
            var hs = size / 2;
            dc.fillPolygon([[x + hs * 0.3, y - hs], [x - hs * 0.55, y + hs * 0.15], [x - hs * 0.05, y + hs * 0.15],
                [x - hs * 0.3, y + hs], [x + hs * 0.55, y - hs * 0.15], [x + hs * 0.05, y - hs * 0.15]] as Array<Graphics.Point2D>);
        }
    }

    private function drawHeart(dc as Dc, x as Number, y as Number, size as Number, color as Number) as Void {
        var r = size * 0.27;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x - r, y - r * 0.6, r);
        dc.fillCircle(x + r, y - r * 0.6, r);
        dc.fillPolygon([[x - 2 * r + 0.5, y - r * 0.2], [x + 2 * r - 0.5, y - r * 0.2], [x, y + size * 0.5]] as Array<Graphics.Point2D>);
    }

    // The sun on a horizon line with an arrow: up for sunrise, down for sunset
    private function drawSunIcon(dc as Dc, x as Number, y as Number, size as Number, rise as Boolean) as Void {
        var half = size / 2;
        dc.setColor(rise ? AMBER : ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y - 2, half * 0.5);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x - half, y - 1, size, half + 2);
        dc.setColor(_white, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x - half, y - 1, size, 2);
        var a = y + 3;
        var b = y + half + 2;
        if (rise) {
            dc.fillPolygon([[x, a], [x - half * 0.45, b], [x + half * 0.45, b]] as Array<Graphics.Point2D>);
        } else {
            dc.fillPolygon([[x, b], [x - half * 0.45, a], [x + half * 0.45, a]] as Array<Graphics.Point2D>);
        }
    }

    private function drawThermometer(dc as Dc, x as Number, y as Number, size as Number, color as Number) as Void {
        var tube = (size * 0.3).toNumber();
        var bulb = (size * 0.25).toNumber();
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(x - tube / 2, y - size / 2, tube, size * 0.75, tube / 2);
        dc.fillCircle(x, y + size / 2 - bulb, bulb);
        dc.fillRectangle(x - 1, y - size * 0.15, 2, size * 0.45);
    }

    private function drawStar(dc as Dc, x as Number, y as Number, r as Number, color as Number) as Void {
        var points = [] as Array<Graphics.Point2D>;
        for (var i = 0; i < 10; i++) {
            var a = Math.PI * i / 5 - Math.PI / 2;
            var rr = (i % 2 == 0) ? r : r * 0.45;
            points.add([x + rr * Math.cos(a), y + rr * Math.sin(a)] as Graphics.Point2D);
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(points);
    }

    // An alarm clock and, past one, the count beside it
    private function drawAlarm(dc as Dc, x as Number, y as Number, size as Number, count as Number, color as Number) as Void {
        var r = (size * 0.4).toNumber();
        var d = (r * 0.75).toNumber();
        dc.setPenWidth(2);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(x, y, r);
        dc.drawLine(x, y, x, y - r + 3);
        dc.drawLine(x, y, x + r - 3, y);
        dc.drawLine(x - d, y - d, x - d - 3, y - d - 3);
        dc.drawLine(x + d, y - d, x + d + 3, y - d - 3);
        if (count > 1) {
            dc.drawText(x + r + 3, y, _smallFont, count.toString(), Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // ------------------------------------------------------------- always-on

    private function drawAlwaysOn(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var right = Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER;
        var off = Lib.Aod.offset(System.getClockTime().min, (w * 0.013).toNumber());
        var cx = w / 2 + off[0];
        var cy = h / 2 + off[1];

        // The fills as hairlines, a quarter of their colour
        var fills = [Goals.fraction(_steps, _stepGoal), Goals.fraction(_floors, _floorGoal), Goals.fraction(_body, 100)];
        for (var i = 0; i < 3; i++) {
            if (fills[i] > 0.0) {
                dc.setColor(Lib.Aod.dim(_theme[i]), Graphics.COLOR_TRANSPARENT);
                Lib.Arcs.drawClockwise(dc, cx, cy, w * RADII[i], lowerAngle(i), span(i) * fills[i], 2);
            }
        }

        var valueX = (w * VALUE_X).toNumber() + off[0];
        Lib.Aod.drawHollowText(dc, (w * TIME_RIGHT).toNumber() + off[0], (h * ROWS[3]).toNumber() + off[1], _timeFont, timeString(), Themes.shade(_theme[3], 0.6), right);
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(valueX, (h * ROWS[2]).toNumber() + off[1], Graphics.FONT_XTINY, _date, right);
        var sun = _sun;
        if (sun != null) {
            dc.drawText(valueX, (h * ROWS[4]).toNumber() + off[1], Graphics.FONT_XTINY, Lib.Sun.left(sun[1], clockSeconds()), right);
        }
        _targets = [] as Array<Array<Number>>;
    }

    // ---------------------------------------------------------------- shared

    private function timeString() as String {
        return Lib.Fmt.clock24(clockSeconds());
    }

    // The live heart rate and clock, or in a sample build 72 and 14:38
    (:live)
    private function heartRate() as String {
        return Lib.Daily.heartRate();
    }

    (:sample)
    private function heartRate() as String {
        return "72";
    }

    (:live)
    private function clockSeconds() as Number {
        var clock = System.getClockTime();
        return clock.hour * 3600 + clock.min * 60;
    }

    (:sample)
    private function clockSeconds() as Number {
        return 14 * 3600 + 38 * 60;
    }
}
