import Toybox.Activity;
import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Daylight: the shape of the day at a glance. A 24 h dial with noon at the
// top: night in navy, daylight in amber, golden hours in orange, a hand at
// the current time. Centre: light left, the time, sunrise and sunset,
// altitude and the pressure trend. Every position is a fraction of the
// screen size.
//
// The colours are the sky's (Skies: the sky and the time colour chosen, or
// the look's), the first sky the face's own.
//
// Always-on: four cardinal ticks, a hollow sun marker, hollow time and the
// next sun event (a rising or setting sun and its time), shifted a few
// pixels each minute. Well under 10 % lit.
class DaylightView extends WatchUi.WatchFace {

    private const PRESSURE_WINDOW = 3 * 3600;   // seconds
    private const PRESSURE_TREND = 100.0;       // pascals over the window: 1 hPa
    private const CLIMB = 10.0;                 // metres: more than this in the window, no trend
    private const TREND_EVERY = 10;             // minutes between reads of the window's history

    // Lib.Icons.sun's size, s (it fills s from the arrow's end to the
    // horizon's foot), set to the digits' height beside it: the sunrise and
    // sunset row's and the light line's as fractions of the screen's height
    // (their fonts are 0.053 and 0.046 of it), always-on's of XTINY's height
    private const SUN_TIMES = 0.034;
    private const SUN_LIGHT = 0.029;
    private const SUN_STANDBY = 0.57;

    private var _awake as Boolean = true;
    private var _look as Number = Lib.Look.YOURS;
    private var _day as Number = 0;                // the day the daily look's sky is for
    private var _c as Array<Number> = Skies.SETS[0];   // the palette, a colour a place (Skies)
    private var _burnIn as Boolean = false;
    private var _minute as Number = -1;

    // Today's sun as seconds since local midnight (null: unknown or never)
    private const KEPT = "DaySun";   // the day's sun as last worked out: [the key, then the fields below]
    private var _started as Boolean = false;       // a start's first frame drawn
    private var _sunKnown as Boolean = true;       // false on a first frame with nothing kept for today
    private var _dayStart as Number = 0;
    private var _located as Boolean = false;
    private var _sunKey as String = "";            // the day and place the sun times are for
    private var _polarDay as Boolean = false;      // located, and the sun never sets today
    private var _rise as Number? = null;
    private var _set as Number? = null;
    private var _goldenMorningStart as Number? = null;
    private var _goldenMorningEnd as Number? = null;
    private var _goldenEveningStart as Number? = null;
    private var _goldenEveningEnd as Number? = null;
    private var _tomorrowRise as Number? = null;   // Unix seconds

    private var _altitude as String = "";
    private var _pressure as String = "";
    private var _noSeaLevel as Boolean = false;    // the watch has no sea-level pressure complication
    private var _trend as Number = 0;              // -1 falling, 0 steady, 1 rising
    // The trend's four history iterators are read every TREND_EVERY
    // minutes, not each minute and wake
    private var _trendMinute as Number = -TREND_EVERY;   // Unix minutes of the last read
    var trendReads as Number = 0;                        // how often (the tests)

    // The words, as fractions of the screen's height as laid out for the
    // fēnix 8, grown for the wrist on a smaller screen (Lib.Size: 35 % on
    // 390 and 360 px, 19 % on 416) to no more than the room each has (_MOST):
    // the light line and the altitude and pressure (SMALL), the sunrise and
    // sunset times (TIMES) and the dial's 0 / 6 / 12 / 18 inside the ring
    // (DIAL, kept clear of the ring's inner edge)
    private const SMALL = 0.046;
    private const SMALL_MOST = 0.063;
    private const TIMES = 0.053;
    private const TIMES_MOST = 0.072;
    private const DIAL = 0.044;
    private const DIAL_MOST = 0.06;
    private const LIGHT_Y = 0.37;                  // the light line's centre, as laid out for the fēnix 8

    private var _smallFont as FontType = Graphics.FONT_XTINY;
    private var _timesFont as FontType = Graphics.FONT_XTINY;
    private var _labelFont as FontType = Graphics.FONT_XTINY;
    // How much the light line and the times grew, for the sun beside each,
    // which is set to their digits' height, and for the pressure's trend
    // triangle (that line is in the light line's font); and the light
    // line's centre, raised by as much as it grew so that it keeps clear
    // of the time
    private var _smallGrow as Float = 1.0;
    private var _timesGrow as Float = 1.0;
    private var _lightY as Number = 0;
    private var _ticks as Array<Number> = [] as Array<Number>;   // x1, y1, x2, y2 per hour, from onLayout

    // How quickly the face lights, for the watch's log
    private var _log as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _log = new Lib.Timing.Log("Daylight");
        _burnIn = Lib.Aod.required();
        reloadSettings();
    }

    // The look and its colours, at a start and when a setting or the look changes
    function reloadSettings() as Void {
        _look = Lib.Look.mode();
        _day = Lib.Look.today();
        _c = Skies.colors(_look);
    }

    // The tests: a palette drawn as it is, every sky, look and time colour
    function setColors(colors as Array<Number>) as Void {
        _c = colors;
    }

    function setAwake(awake as Boolean) as Void {
        _awake = awake;
    }

    function onLayout(dc as Dc) as Void {
        var h = dc.getHeight();
        _smallFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, SMALL, SMALL_MOST, Graphics.FONT_XTINY);
        _timesFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, TIMES, TIMES_MOST, Graphics.FONT_XTINY);
        _labelFont = Lib.Fmt.wordFont("RobotoCondensedBold", h, DIAL, DIAL_MOST, Graphics.FONT_XTINY);
        // The light line keeps its foot where it was, just over the time's
        // digits, and grows upwards: none of it on the fēnix 8, where the
        // grown and the plain sizes are the same
        var g = Lib.Size.grow(h);
        var small = Lib.Size.wordSize(h, SMALL, SMALL_MOST, g);
        var plain = (h * SMALL).toNumber();
        _smallGrow = (plain > 0) ? small.toFloat() / plain : 1.0;
        _lightY = (h * LIGHT_Y).toNumber() - (small - plain + 1) / 2;
        plain = (h * TIMES).toNumber();
        _timesGrow = (plain > 0) ? Lib.Size.wordSize(h, TIMES, TIMES_MOST, g).toFloat() / plain : 1.0;
        // The hour ticks never move: their ends are worked out once
        var w = dc.getWidth();
        Lib.Icons.setWidth(w);                   // the sun icon's line weights
        var cx = w / 2;
        var cy = h / 2;
        _ticks = [] as Array<Number>;
        for (var hour = 0; hour < 24; hour++) {
            var deg = Lib.Sun.dialDegrees(hour * 3600);
            var inner = Lib.Arcs.point(cx, cy, w * ((hour % 6 == 0) ? 0.458 : 0.471), deg);
            var outer = Lib.Arcs.point(cx, cy, w * 0.493, deg);
            _ticks.addAll([inner[0].toNumber(), inner[1].toNumber(), outer[0].toNumber(), outer[1].toNumber()]);
        }
    }

    function onUpdate(dc as Dc) as Void {
        var started = System.getTimer();
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _day) {
            reloadSettings();     // a new day, a new sky
        }
        if (_started) {
            refresh();
        } else {
            // A start's first frame draws the time and the dial from what
            // was kept, and works nothing out: the place, the sun maths,
            // the barometer's history and the watch's settings come in the
            // frame after, which the face asks for at once
            _started = true;
            quick();
            if (Lib.Editor.on) {
                // a start the watch's face editor made: there the frame
                // asked for does not come until the wearer does something,
                // so this one is the face whole
                refresh();
            }
            WatchUi.requestUpdate();
        }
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
        Lib.Device.woke();     // the wake's first frame takes the elevation unit as held
        Lib.Editor.woke();
        _awake = true;
        _log.wake();
        _minute = -1;   // fresh altitude and pressure on the wrist turn
        WatchUi.requestUpdate();
    }

    // ----------------------------------------------------------------- data

    // Altitude and pressure once a minute; the sun maths once a day (and
    // again when the place changes), from the last known location, or the
    // watch's own sunrise/sunset when there has never been one.
    function refresh() as Void {
        var clock = System.getClockTime();
        var now = Time.now().value();
        if (now / 60 == _minute) {
            return;
        }
        _minute = now / 60;
        _dayStart = now - (clock.hour * 3600 + clock.min * 60 + clock.sec);
        refreshSun();
        refreshEnvironment();
        sample();
    }

    // The first frame's sun: today's as kept by the last start that worked
    // it out (one Storage read), or none for this one frame
    private function quick() as Void {
        var clock = System.getClockTime();
        _dayStart = Time.now().value() - (clock.hour * 3600 + clock.min * 60 + clock.sec);
        var kept = null;
        try {
            kept = Application.Storage.getValue(KEPT);
        } catch (e) {
            kept = null;
        }
        _sunKnown = kept instanceof Array && kept.size() == 10 && kept[0] instanceof String
            && (kept[0] as String).find(dayKey() + "|") == 0;
        if (_sunKnown) {
            var k = kept as Array;
            _sunKey = k[0] as String;
            _rise = k[1] as Number?;
            _set = k[2] as Number?;
            _goldenMorningStart = k[3] as Number?;
            _goldenMorningEnd = k[4] as Number?;
            _goldenEveningStart = k[5] as Number?;
            _goldenEveningEnd = k[6] as Number?;
            _tomorrowRise = k[7] as Number?;
            var located = k[8];
            var polar = k[9];
            _located = (located instanceof Boolean) ? located : false;
            _polarDay = (polar instanceof Boolean) ? polar : false;
        }
        sample();
    }

    // Today, as the sun's key begins: the local midnight in whole minutes,
    // so a second's difference between the clock and the time reads the same
    private function dayKey() as String {
        return ((_dayStart + 30) / 60).toString();
    }

    // The readings of the store screenshot: a late-October day at 39 N,
    // sunrise 7:12, sunset 19:22, golden hours either side, 1,240 ft, a
    // steady barometer; the sample build (sample.jungle) swaps them in
    (:live)
    private function sample() as Void {
    }

    (:sample)
    private function sample() as Void {
        _sunKnown = true;
        _located = true;
        _polarDay = false;
        _rise = 7 * 3600 + 12 * 60;
        _set = 19 * 3600 + 22 * 60;
        _goldenMorningStart = 6 * 3600 + 48 * 60;
        _goldenMorningEnd = 8 * 3600 + 4 * 60;
        _goldenEveningStart = 18 * 3600 + 30 * 60;
        _goldenEveningEnd = 19 * 3600 + 46 * 60;
        _tomorrowRise = _dayStart + 86400 + 7 * 3600 + 13 * 60;
        _altitude = "1,240 ft";
        _pressure = "1013 hPa";
        _trend = 0;
    }

    // The time of day the hand and the time show, read at draw time
    (:live)
    private function nowSeconds() as Number {
        var clock = System.getClockTime();
        return clock.hour * 3600 + clock.min * 60;
    }

    (:sample)
    private function nowSeconds() as Number {
        return 14 * 3600 + 38 * 60;
    }

    private function refreshSun() as Void {
        var where = Lib.Location.get();
        var key = dayKey() + "|" + ((where != null) ? where[0].format("%.2f") + where[1].format("%.2f") : "");
        _sunKnown = true;
        if (key.equals(_sunKey)) {
            return;
        }
        _sunKey = key;
        _located = (where != null);
        _polarDay = false;
        if (where != null) {
            var today = Lib.Solar.day(where[0], where[1], _dayStart);
            _rise = sinceMidnight(today.rise);
            _set = sinceMidnight(today.set);
            if (_rise == null && _set == null) {
                _polarDay = Lib.Solar.elevation(where[0], where[1], _dayStart + 43200) > Lib.Solar.RISE_SET;
            }
            _goldenMorningStart = sinceMidnight(today.goldenMorningStart);
            _goldenMorningEnd = sinceMidnight(today.goldenMorningEnd);
            _goldenEveningStart = sinceMidnight(today.goldenEveningStart);
            _goldenEveningEnd = sinceMidnight(today.goldenEveningEnd);
            _tomorrowRise = Lib.Solar.day(where[0], where[1], _dayStart + 86400).rise;
        } else {
            var times = Lib.Sun.today();
            _rise = times[0];
            _set = times[1];
            _goldenMorningStart = null;
            _goldenMorningEnd = null;
            _goldenEveningStart = null;
            _goldenEveningEnd = null;
            var rise = _rise;
            _tomorrowRise = (rise != null) ? _dayStart + 86400 + rise : null;
        }
        // kept for the next start's first frame, once a day and place
        try {
            Application.Storage.setValue(KEPT, [key, _rise, _set, _goldenMorningStart, _goldenMorningEnd, _goldenEveningStart,
                                                _goldenEveningEnd, _tomorrowRise, _located, _polarDay] as Array<Application.Storage.ValueType>);
        } catch (e) {
        }
    }

    private function sinceMidnight(unix as Number?) as Number? {
        return (unix == null) ? null : unix - _dayStart;
    }

    private function refreshEnvironment() as Void {
        var info = Activity.getActivityInfo();
        var altitude = (info != null) ? info.altitude : null;
        if (altitude != null) {
            var metric = Lib.Device.settings().elevationUnits == System.UNIT_METRIC;
            _altitude = metric
                ? Lib.Fmt.thousands(Math.round(altitude).toNumber()) + " m"
                : Lib.Fmt.thousands(Math.round(altitude * 3.28084).toNumber()) + " ft";
        } else {
            _altitude = "";
        }
        // the vívoactive 6 has no barometer, and its Activity.Info neither
        // field: read without `has` there they stopped the face (2026-12-19).
        // Sea-level pressure only: the local (ambient) pressure is another
        // reading, some 160 hPa lower at 1,500 m, and under the same hPa it
        // would jump when the sea-level one came back; where Activity has
        // none, the watch's own sea-level reading, else none at all
        var pressure = (info != null && info has :meanSeaLevelPressure) ? info.meanSeaLevelPressure : null;
        if (pressure == null) {
            pressure = seaLevel();
        }
        _pressure = (pressure != null) ? (pressure / 100.0 + 0.5).toNumber().toString() + " hPa" : "";
        if (_minute - _trendMinute >= TREND_EVERY || _minute < _trendMinute) {
            _trendMinute = _minute;
            _trend = pressureTrend();
            trendReads++;
        }
    }

    // The watch's sea-level pressure complication in pascals, or null; one
    // the watch doesn't have is not asked again (_noSeaLevel)
    private function seaLevel() as Float? {
        if (_noSeaLevel || !(Toybox has :Complications)) {
            return null;
        }
        try {
            var v = Complications.getComplication(new Complications.Id(Complications.COMPLICATION_TYPE_SEA_LEVEL_PRESSURE)).value;
            if (v instanceof Number || v instanceof Float) {
                return (v > 2000) ? v.toFloat() : v * 100.0;   // pascals (the SDK); under 2000 it can only be hPa
            }
        } catch (e instanceof Complications.ComplicationNotFoundException) {
            _noSeaLevel = true;
        } catch (e) {
        }
        return null;
    }

    // The barometer over the last few hours: newest against oldest sample.
    // Climbing or descending moves the pressure too (about 12 Pa a metre),
    // so the trend is left out when the altitude changed in the window.
    private function pressureTrend() as Number {
        if (!(Toybox has :SensorHistory) || !(Toybox.SensorHistory has :getPressureHistory)) {
            return 0;
        }
        var pressure = ends(SensorHistory.getPressureHistory({:period => new Time.Duration(PRESSURE_WINDOW), :order => SensorHistory.ORDER_NEWEST_FIRST}),
                            SensorHistory.getPressureHistory({:period => new Time.Duration(PRESSURE_WINDOW), :order => SensorHistory.ORDER_OLDEST_FIRST}));
        if (pressure == null) {
            return 0;
        }
        if (Toybox.SensorHistory has :getElevationHistory) {
            var climb = ends(SensorHistory.getElevationHistory({:period => new Time.Duration(PRESSURE_WINDOW), :order => SensorHistory.ORDER_NEWEST_FIRST}),
                             SensorHistory.getElevationHistory({:period => new Time.Duration(PRESSURE_WINDOW), :order => SensorHistory.ORDER_OLDEST_FIRST}));
            if (climb != null && climb.abs() > CLIMB) {
                return 0;
            }
        }
        if (pressure >= PRESSURE_TREND) {
            return 1;
        }
        if (pressure <= -PRESSURE_TREND) {
            return -1;
        }
        return 0;
    }

    // Newest minus oldest sample, reading only from each end, or null
    private function ends(newestFirst as SensorHistory.SensorHistoryIterator, oldestFirst as SensorHistory.SensorHistoryIterator) as Float? {
        var newest = first(newestFirst);
        var oldest = first(oldestFirst);
        return (newest != null && oldest != null) ? newest - oldest : null;
    }

    // The first sample with data, giving up after a few empty ones
    private function first(iterator as SensorHistory.SensorHistoryIterator) as Float? {
        for (var i = 0; i < 5; i++) {
            var sample = iterator.next();
            if (sample == null) {
                return null;
            }
            var data = sample.data;
            if (data != null) {
                return (data as Numeric).toFloat();
            }
        }
        return null;
    }

    // --------------------------------------------------------------- active

    private function drawActive(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var ringR = w * 0.432;
        var ringW = (w * 0.057).toNumber();

        // Night, then the day band, then the golden hours on top
        var c = _c;
        dc.setColor(_polarDay ? c[Skies.DAY] : c[Skies.NIGHT], Graphics.COLOR_TRANSPARENT);
        Lib.Arcs.drawClockwise(dc, cx, cy, ringR, 0, 360, ringW);
        drawSpan(dc, cx, cy, ringR, ringW, _rise, _set, c[Skies.DAY]);
        drawSpan(dc, cx, cy, ringR, ringW, _goldenMorningStart, _goldenMorningEnd, c[Skies.GOLDEN]);
        drawSpan(dc, cx, cy, ringR, ringW, _goldenEveningStart, _goldenEveningEnd, c[Skies.GOLDEN]);

        // Hour ticks outside the ring, 0 / 6 / 12 / 18 labelled inside it
        dc.setColor(c[Skies.TICK], Graphics.COLOR_TRANSPARENT);
        for (var hour = 0; hour < 24 && 4 * hour + 3 < _ticks.size(); hour++) {
            var t = 4 * hour;
            dc.setPenWidth((hour % 6 == 0) ? 3 : 2);
            dc.drawLine(_ticks[t], _ticks[t + 1], _ticks[t + 2], _ticks[t + 3]);
        }
        dc.setColor(c[Skies.LABEL], Graphics.COLOR_TRANSPARENT);
        var labels = ["0", "6", "12", "18"];
        for (var i = 0; i < 4; i++) {
            var p = Lib.Arcs.point(cx, cy, w * 0.366, Lib.Sun.dialDegrees(i * 6 * 3600));
            dc.drawText(p[0], p[1], _labelFont, labels[i], center);
        }

        // The sun hand: a short line and a dot on the ring at the current time
        var nowSecs = nowSeconds();
        var deg = Lib.Sun.dialDegrees(nowSecs);
        var tip = Lib.Arcs.point(cx, cy, ringR, deg);
        var base = Lib.Arcs.point(cx, cy, w * 0.33, deg);
        dc.setPenWidth(4);
        dc.setColor(c[Skies.TIME], Graphics.COLOR_TRANSPARENT);
        dc.drawLine(base[0], base[1], tip[0], tip[1]);
        var dotR = (w * 0.033).toNumber();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(tip[0], tip[1], dotR + 3);
        dc.setColor(c[Skies.TIME], Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(tip[0], tip[1], dotR);

        // Centre stack; for a moment after a hold, the look's name in place
        // of the light left
        dc.setColor(c[Skies.DAY], Graphics.COLOR_TRANSPARENT);
        if (Lib.Look.shown()) {
            dc.drawText(cx, _lightY, _smallFont, Skies.title(_look), center);
        } else if (_sunKnown) {
            drawLight(dc, cx, _lightY, h,
                      DaylightText.light(nowSecs, _rise, _set, _tomorrowRise, _dayStart, _located, _polarDay));
        }
        dc.setColor(c[Skies.TIME], Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.489).toNumber(), Graphics.FONT_NUMBER_MEDIUM, Lib.Fmt.clock(nowSecs), center);
        if (_sunKnown) {
            drawSunTimes(dc, cx, (h * 0.612).toNumber(), w, _timesFont, c[Skies.TEXT], c[Skies.DAY], c[Skies.GOLDEN]);
        }
        drawEnvironment(dc, cx, (h * 0.692).toNumber(), w);
    }

    // The light line: its words, or a rising or setting sun (Lib.Icons.sun)
    // beside the number only, never "sunrise" spelt out; the pair centred on cx
    private function drawLight(dc as Dc, cx as Number, y as Number, h as Number, line as [Number, String]) as Void {
        var text = line[1];
        if (line[0] == DaylightText.NO_ICON) {
            dc.drawText(cx, y, _smallFont, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var s = h * SUN_LIGHT * _smallGrow;     // grown with the line's digits
        var iconW = s * 1.04;                    // Lib.Icons.sun's horizon, end to end
        var gap = h * 0.014;
        var x = cx - (iconW + gap + dc.getTextWidthInPixels(text, _smallFont)) / 2.0;
        Lib.Icons.sun(dc, x + iconW / 2.0, y.toFloat(), s, line[0] == DaylightText.RISE);
        dc.drawText(x + iconW + gap, y, _smallFont, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // A band on the ring between two times of day (seconds since midnight)
    private function drawSpan(dc as Dc, cx as Number, cy as Number, r as Float, width as Number,
                              from as Number?, to as Number?, color as ColorType) as Void {
        if (from == null || to == null || to <= from) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        Lib.Arcs.drawClockwise(dc, cx, cy, r, Lib.Sun.dialDegrees(from), (to - from) * 360.0 / 86400.0, width);
    }

    // "(rising sun) 16h35m   (setting sun) 4h44m": Lib.Icons.sun beside how long
    // until each, the rising one in the day's colour and the setting one in the
    // golden hour's, the row centred on cx
    private function drawSunTimes(dc as Dc, cx as Number, y as Number, w as Number, font as FontType,
                                  textColor as ColorType, riseColor as ColorType, setColor as ColorType) as Void {
        var now = nowSeconds();
        var rise = DaylightText.nextRise(now, _rise, _tomorrowRise, _dayStart);
        var set = _set;
        if (rise == null && set == null) {
            return;
        }
        var s = dc.getHeight() * SUN_TIMES * _timesGrow;   // grown with the times
        var gap = (w * 0.015).toNumber();
        var between = (w * 0.06).toNumber();
        var riseText = (rise != null) ? Lib.Sun.left(rise, now) : "--";
        var setText = (set != null) ? Lib.Sun.left(set, now) : "--";
        var riseW = sunWidth(s) + gap + dc.getTextWidthInPixels(riseText, font);
        var setW = sunWidth(s) + gap + dc.getTextWidthInPixels(setText, font);
        var x = cx - (riseW + between + setW) / 2;
        drawSunTime(dc, x, y, true, riseText, s, gap, font, riseColor, textColor);
        drawSunTime(dc, x + riseW + between, y, false, setText, s, gap, font, setColor, textColor);
    }

    // Lib.Icons.sun's width at size s: its horizon, end to end
    private function sunWidth(s as Float) as Number {
        return Math.ceil(s * 1.04).toNumber();
    }

    // A rising or setting sun (Lib.Icons.sun, size s, never the word) and
    // the time, left-aligned at x and centred on y
    private function drawSunTime(dc as Dc, x as Number, y as Number, isRise as Boolean, text as String,
                                 s as Float, gap as Number, font as FontType,
                                 iconColor as ColorType, textColor as ColorType) as Void {
        var iw = sunWidth(s);
        dc.setColor(iconColor, Graphics.COLOR_TRANSPARENT);
        Lib.Icons.sun(dc, x + iw / 2.0, y.toFloat(), s, isRise);
        dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + iw + gap, y, font, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // "1,240 m   1012 hPa" with a trend triangle after the pressure
    private function drawEnvironment(dc as Dc, cx as Number, y as Number, w as Number) as Void {
        var parts = [] as Array<String>;
        if (_altitude.length() > 0) {
            parts.add(_altitude);
        }
        if (_pressure.length() > 0) {
            parts.add(_pressure);
        }
        if (parts.size() == 0) {
            return;
        }
        var text = (parts.size() == 2) ? parts[0] + "   " + parts[1] : parts[0];
        var tri = (_trend != 0 && _pressure.length() > 0) ? (w * 0.02 * _smallGrow).toNumber() : 0;   // grown with the line
        var gap = (tri > 0) ? (w * 0.012).toNumber() : 0;
        var textW = dc.getTextWidthInPixels(text, _smallFont);
        var x = cx - (textW + gap + tri) / 2;
        dc.setColor(_c[Skies.QUIET], Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _smallFont, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        if (tri > 0) {
            drawTriangle(dc, x + textW + gap, y, tri, _trend > 0, _c[Skies.QUIET]);
        }
    }

    // An up or down triangle `size` wide, left-aligned at x, centred on y
    private function drawTriangle(dc as Dc, x as Number, y as Number, size as Number, up as Boolean, color as ColorType) as Void {
        var half = size / 2;
        var mx = x + half;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (up) {
            dc.fillPolygon([[mx, y - half], [mx - half, y + half], [mx + half, y + half]] as Array<Graphics.Point2D>);
        } else {
            dc.fillPolygon([[mx, y + half], [mx - half, y - half], [mx + half, y - half]] as Array<Graphics.Point2D>);
        }
    }

    // ------------------------------------------------------------ always-on

    private function drawAlwaysOn(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var clock = System.getClockTime();
        var off = Lib.Aod.offset(clock.min, (w * 0.013).toNumber());
        var cx = w / 2 + off[0];
        var cy = h / 2 + off[1];

        // Four cardinal ticks
        var faint = _c[Skies.FAINT];
        var time = Skies.standby(_c[Skies.TIME]);
        dc.setPenWidth(2);
        dc.setColor(faint, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 4; i++) {
            var deg = i * 90;
            var inner = Lib.Arcs.point(cx, cy, w * 0.454, deg);
            var outer = Lib.Arcs.point(cx, cy, w * 0.489, deg);
            dc.drawLine(inner[0], inner[1], outer[0], outer[1]);
        }

        // Hollow sun marker on the ring
        var nowSecs = nowSeconds();
        var sun = Lib.Arcs.point(cx, cy, w * 0.432, Lib.Sun.dialDegrees(nowSecs));
        dc.setColor(time, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(sun[0], sun[1], (w * 0.026).toNumber());

        // Hollow time
        Lib.Aod.drawHollowText(dc, cx, (h * 0.498).toNumber() + off[1], Graphics.FONT_NUMBER_MEDIUM, Lib.Fmt.clock(nowSecs), time, center);

        // Next sun event; after sunset, tomorrow's sunrise
        var next = Lib.Sun.next([_rise, _set]);
        var tomorrow = _tomorrowRise;
        var set = _set;
        if (next != null && next[0] && set != null && nowSecs >= set && tomorrow != null) {
            next = [true, tomorrow - _dayStart - 86400];
        }
        if (next != null) {
            var s = dc.getFontHeight(Graphics.FONT_XTINY) * SUN_STANDBY;
            var gap = (w * 0.015).toNumber();
            var text = Lib.Sun.left(next[1], nowSecs);
            var x = cx - (sunWidth(s) + gap + dc.getTextWidthInPixels(text, Graphics.FONT_XTINY)) / 2;
            var y = (h * 0.62).toNumber() + off[1];
            drawSunTime(dc, x, y, next[0], text, s, gap, Graphics.FONT_XTINY, faint, faint);
        }
    }
}
