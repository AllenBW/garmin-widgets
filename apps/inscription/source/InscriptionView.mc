import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.UserProfile;
import Toybox.WatchUi;

// Inscription: a coin. The time struck large in the middle, the hours (in
// the data colour) over the minutes (in the accent), and round the rim, in
// spaced capitals like a coin's legend, the date across the top in the
// accent and the five readings in the data colour: one at nine o'clock
// (the weather's temperature by default), one at three (the barometer),
// three along the bottom reading left to right (heart rate, steps, the
// next sunrise or sunset), each its value and the word that names it ("72
// BPM", "8412 STEPS"), the value brighter than its word; the sun is a small
// sun rising or setting before its time, never the word. A beaded rim sets
// the field off from the legend. No other icons and no gauges but the
// barometer's arrow, up, down or level with its trend. With the Pridi
// typeface the legend is set in Pridi too.
//
// Everything is set in the watch face editor or the phone app's settings
// (Lib.Config): the typeface, the accent (any colour), the data colour,
// the five readings (any complication), and the bedside clock. After
// sunset the colours soften. Holding the time steps through the looks
// (Lib.Look): those settings, high visibility and low light (the legend
// larger), and the day's persona; the date shows the look's name for a
// moment.
//
// Standby (always-on): the time outlined, the date and the bottom legend
// dim, shifted each minute (designs/preview_inscription.py). During the
// watch's sleep hours, a bedside clock: the outlined time alone in a dim
// ember red, and a bell while an alarm is set.
class InscriptionView extends WatchUi.WatchFace {

    // A run of legend text: [text, colour, letter spacing, gap before it,
    // the gap a space inside it makes (0 for the font's own)] (px)
    typedef Run as [String, Number, Float, Float, Float];

    // The layout, as fractions of the screen: the same numbers as
    // designs/preview_inscription.py
    private const DIGITS = 0.250;                // each row's digit height
    private const AOD_DIGITS = 0.235;
    private const ROW_GAP = 0.035;               // between the hours' and the minutes' ink
    private const LEGEND_EM = 0.046;
    private const BIG_LEGEND_EM = 0.058;         // in high visibility and low light
    private const AOD_LEGEND_EM = 0.040;         // a little smaller in standby, to stay under 10 % lit
    private const RADIUS = 0.425;                // the legend's middle, from the centre
    private const VALUE_TRACK = 0.006;           // letter spacing in a value
    private const WORD_TRACK = 0.008;            // in a word and the date
    private const TIGHT_TRACK = 0.004;           // in a word, when the legend would not fit
    private const WORD_GAP = 0.022;              // between a value and its word
    // between the words of a name ("BODY BATT"), on top of the letter spacing
    // either side of it: at 0.013 it was hardly more than the gap between two
    // letters, and the two words read as one, BODYBATT
    private const WORD_SPACE = 0.022;
    private const SEPARATOR_GAP = 0.024;         // either side of the dot between bottom readings
    private const TIGHT_GAP = 0.0145;            // and when the bottom would not fit
    private const BEADS = 72;                    // the beaded rim: a dot every 5°
    private const BEAD_RADIUS = 0.372;
    private const BEAD_SIZE = 0.9;               // px, on the 454 px screen
    private const BEAD = 0.30;                   // the beads' share of the data colour
    private const VALUE = 1.0;                   // the values' share of the data colour
    private const WORD = 0.78;                   // the words'
    private const AOD_VALUE = 0.60;
    private const AOD_WORD = 0.45;
    private const ARROW = 0.040;                 // the barometer's arrow
    private const ARROW_GAP = 0.010;             // from the reading to it
    // The sun before the next sunrise or sunset (Lib.Icons.sun's shape, set
    // round the rim like the text): its size and the room it takes along the
    // rim, in the legend's em, so it keeps to the text in every look and
    // typeface, and the gap from it to the time, in px on the 454 px screen
    private const SUN = 1.0;
    private const SUN_ROOM = 1.1;
    private const SUN_GAP = 0.012;
    private const AOD_DATE = 0.6;
    private const BELL_Y = 0.165;                // the alarm bell, at twelve inside the beads
    private const BELL = 0.026;
    private const NIGHT = 0.85;                  // the colours after sunset
    // The arcs the legend may fill, in degrees, so its items never run into
    // each other: the date 100° round twelve (else its short form), each
    // side 40° round three or nine o'clock, the bottom 124° round six. Too
    // long, the words and dots close up first; then, longest item first,
    // a long word gives way to its short one and a short one to none. The
    // sides start at the short word.
    private const DATE_SPAN = 100.0;
    private const SIDE_SPAN = 40.0;
    private const BOTTOM_SPAN = 124.0;
    enum Level { LONG, SHORT, BARE }
    // Stand-ins in a run for the barometer's arrow, by its trend
    private const RISING = "↗";
    private const STEADY = "→";
    private const FALLING = "↘";
    // and for the sun, rising, setting, or neither known (no location yet)
    private const SUNRISE = "⇧";
    private const SUNSET = "⇩";
    private const SUN_ONLY = "⇳";

    enum Style { PRIDI, BIONIC, CONDENSED, RAJDHANI }
    private const FACES = [Lib.Ink.PRIDI, Lib.Ink.BIONIC_BOLD, Lib.Ink.CONDENSED_BOLD, Lib.Ink.BIONIC_MEDIUM] as Array<Number>;
    private const DEFAULTS = [
        Complications.COMPLICATION_TYPE_CURRENT_WEATHER, Complications.COMPLICATION_TYPE_SEA_LEVEL_PRESSURE,
        Complications.COMPLICATION_TYPE_HEART_RATE, Complications.COMPLICATION_TYPE_STEPS,
        Complications.COMPLICATION_TYPE_SUNRISE      // the next sunrise or sunset
    ] as Array<Complications.Type>;
    const SLOTS = 5;
    // Each persona's typeface (Lib.Config.PERSONAS)
    private const STYLES = [PRIDI, BIONIC, CONDENSED, PRIDI, BIONIC, BIONIC, BIONIC] as Array<Number>;

    // Settings
    private var _style as Number = PRIDI;
    private var _accent as Number = 0xFFB020;
    private var _data as Number = 0xF2ECE2;
    private var _ids as Array<Complications.Id> = [] as Array<Complications.Id>;
    private var _kinds as Array<Number> = [] as Array<Number>;
    private var _bedside as Boolean = true;
    private var _look as Number = Lib.Look.YOURS;
    private var _big as Boolean = false;         // high visibility or low light

    // Fonts
    private var _w as Number = 454;
    private var _em as Float = 0.0;
    private var _aodEm as Float = 0.0;
    private var _timeFont as FontType = Graphics.FONT_NUMBER_HOT;
    private var _aodTimeFont as FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _legendFont as FontType = Graphics.FONT_XTINY;
    private var _aodLegendFont as FontType = Graphics.FONT_XTINY;
    private var _legend as FontType = Graphics.FONT_XTINY;     // the one this draw uses
    private var _legendEm as Float = 0.0;                       // and its em, px
    // Each legend character's width, by font (awake's, standby's), measured
    // once: the legend is set a character at a time and fitted by trying
    // its readings' long and short words, so each draw asked again for the
    // same few widths dozens of times
    private var _widths as Dictionary<String, Float> = {} as Dictionary<String, Float>;
    private var _aodWidths as Dictionary<String, Float> = {} as Dictionary<String, Float>;
    private var _known as Dictionary<String, Float> = _widths;   // the one this draw uses
    // The beaded rim's dots, worked out once: x, y about the centre
    private var _beads as Array<Float> = [] as Array<Float>;

    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
    private var _lit as Boolean = false;         // a lit frame drawn since the start

    // The once-a-minute state
    private var _minute as Number = -1;
    private var _hours as String = "";
    private var _minutes as String = "";
    private var _date as String = "";
    private var _shortDate as String = "";
    private var _readings as Array<Lib.Slots.Reading> = [] as Array<Lib.Slots.Reading>;
    private var _alarms as Number = 0;
    private var _night as Boolean = false;
    private var _asleep as Boolean = false;      // within the watch's sleep hours

    // Press targets, [slot (0-based, SLOTS for the date, TIME for the time), x, y, half width, half height]
    private const TIME = 10;
    private var _targets as Array<Array<Number>> = [] as Array<Array<Number>>;

    // How quickly the face lights: its part is the rim's legend
    private var _timing as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _timing = new Lib.Timing.Log("Inscription");
        _burnIn = Lib.Aod.required();
        reloadSettings();
    }

    // ------------------------------------------------------------ settings

    function reloadSettings() as Void {
        Lib.Slots.readStepsAs();   // a Steps reading as the steps or the distance walked
        var look = Lib.Look.mode();
        var s = Lib.Config.look(Lib.Config.read(FACES.size(), DEFAULTS), look, STYLES);
        var big = Lib.Look.bright(look) || look == Lib.Look.LOW;
        var restyled = s[0] != _style || big != _big;
        _look = look;
        _big = big;
        _style = s[0];
        _accent = s[1];
        _data = s[2];
        _ids = s[3];
        _bedside = s[4];
        var kinds = [] as Array<Number>;
        for (var n = 0; n < _ids.size(); n++) {
            kinds.add(Lib.Slots.kindOf(_ids[n].getType()));
        }
        _kinds = kinds;
        subscribe();
        if (restyled && _em > 0) {
            makeFonts();
        }
        _minute = -1;
    }

    // Follow the readings, so other apps' keep coming
    private function subscribe() as Void {
        if (!(Toybox has :Complications)) {
            return;
        }
        try {
            Complications.unsubscribeFromAllUpdates();
            for (var n = 0; n < _ids.size(); n++) {
                Complications.subscribeToUpdates(_ids[n]);
            }
            Complications.registerComplicationChangeCallback(method(:onComplicationChanged));
        } catch (e) {
            // a complication this watch doesn't have: it shows "--"
        }
    }

    function onComplicationChanged(id as Complications.Id) as Void {
        _minute = -1;
    }

    // The reading slot (1 to 5) at (x, y), for the editor's taps, or null
    function slotAt(x as Number, y as Number) as Number? {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] < SLOTS && (x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
                return t[0] + 1;
            }
        }
        return null;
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

    // The complication a press and hold at (x, y) opens: a reading's (the
    // weather for the temperature), or the calendar from the date
    function targetAt(x as Number, y as Number) as Complications.Id? {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] != TIME && (x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
                return (t[0] < SLOTS) ? Lib.Slots.opens(_kinds[t[0]], _ids[t[0]]) : new Complications.Id(Complications.COMPLICATION_TYPE_CALENDAR_EVENTS);
            }
        }
        return null;
    }

    // ------------------------------------------------------------ layout

    function onLayout(dc as Dc) as Void {
        _w = dc.getWidth();
        Lib.Icons.setWidth(_w);
        makeFonts();
        var r = _w * BEAD_RADIUS;
        var beads = [] as Array<Float>;
        for (var i = 0; i < BEADS; i++) {
            var a = Math.PI * 2 * i / BEADS;
            beads.add((r * Math.sin(a)).toFloat());
            beads.add((-r * Math.cos(a)).toFloat());
        }
        _beads = beads;
    }

    private function makeFonts() as Void {
        var face = Lib.Ink.resolve(FACES[_style]);   // the nearest face a watch without this one has
        _em = Lib.Ink.em(face, _w * DIGITS);
        _aodEm = Lib.Ink.em(face, _w * AOD_DIGITS);
        _timeFont = Lib.Ink.font(face, _em, Graphics.FONT_NUMBER_HOT);
        _aodTimeFont = Lib.Ink.font(face, _aodEm, Graphics.FONT_NUMBER_MEDIUM);
        var legend = Lib.Ink.resolve((_style == PRIDI) ? Lib.Ink.PRIDI : Lib.Ink.CONDENSED_BOLD);
        _legendFont = Lib.Ink.font(legend, _w * (_big ? BIG_LEGEND_EM : LEGEND_EM), Graphics.FONT_XTINY);
        _aodLegendFont = Lib.Ink.font(legend, _w * AOD_LEGEND_EM, Graphics.FONT_XTINY);
        _widths = {} as Dictionary<String, Float>;
        _aodWidths = {} as Dictionary<String, Float>;
    }

    // ------------------------------------------------------------ state

    function refresh() as Void {
        var clock = System.getClockTime();
        if (clock.min == _minute) {
            return;
        }
        _minute = clock.min;
        var hour = clock.hour;
        var settings = System.getDeviceSettings();
        if (!settings.is24Hour) {
            hour = hour % 12;
            hour = (hour == 0) ? 12 : hour;
        }
        _hours = settings.is24Hour ? hour.format("%02d") : hour.toString();
        _minutes = clock.min.format("%02d");
        var info = Time.Gregorian.info(Time.now(), Time.FORMAT_LONG);
        _date = (info.day_of_week + " · " + info.day + " " + info.month).toUpper();
        info = Time.Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        _shortDate = (info.day_of_week + " · " + info.day + " " + info.month).toUpper();
        var readings = [] as Array<Lib.Slots.Reading>;
        for (var n = 0; n < _ids.size(); n++) {
            readings.add(Lib.Slots.read(_kinds[n], _ids[n]));
        }
        _readings = readings;
        _alarms = Lib.Daily.alarms();
        var next = Lib.Sun.next(Lib.Sun.today());
        _night = next != null && next[0];
        _asleep = sleeping(clock.hour * 3600 + clock.min * 60);
        sample();
    }

    // Within the sleep hours set on the watch (and the bedside clock on)
    private function sleeping(now as Number) as Boolean {
        if (!_bedside || !(Toybox has :UserProfile)) {
            return false;
        }
        var profile = UserProfile.getProfile();
        var sleep = profile.sleepTime;
        var wake = profile.wakeTime;
        if (sleep == null || wake == null) {
            return false;
        }
        var from = sleep.value() % 86400;
        var to = wake.value() % 86400;
        return (from <= to) ? (now >= from && now < to) : (now >= from || now < to);
    }

    (:live)
    private function sample() as Void {
    }

    // The screenshots' readings (sample.jungle)
    (:sample)
    private function sample() as Void {
        _hours = "14";
        _minutes = "38";
        _date = "SATURDAY · 31 OCTOBER";
        _shortDate = "SAT · 31 OCT";
        _alarms = 1;
        _night = false;
        var samples = {
            Lib.Slots.HEART => ["72", "", 0.32, null, 0], Lib.Slots.STEPS => Lib.Slots.sampleSteps("8412", 0.84),
            Lib.Slots.BATTERY => ["81", "%", 0.81, null, 0], Lib.Slots.BODY => ["64", "", 0.64, null, 0],
            Lib.Slots.STRESS => ["28", "", 0.28, null, 0], Lib.Slots.TEMPERATURE => ["46°", "", 0.55, null, 0],
            Lib.Slots.SUN => ["19:22", "", 0.62, null, -1], Lib.Slots.PRESSURE => ["1013", "HPA", null, null, 1],
            Lib.Slots.OTHER => ["112", "", 0.45, "GLU", 0]
        } as Dictionary<Number, Lib.Slots.Reading>;
        var readings = [] as Array<Lib.Slots.Reading>;
        for (var n = 0; n < _kinds.size(); n++) {
            var r = samples[_kinds[n]];
            readings.add((r != null) ? r : ["--", "", null, null, 0] as Lib.Slots.Reading);
        }
        _readings = readings;
    }

    // For the tests: a fixed time, readings and status
    function setState(hours as String, minutes as String, readings as Array<Lib.Slots.Reading>, alarms as Number,
                      night as Boolean, asleep as Boolean) as Void {
        refresh();
        _hours = hours;
        _minutes = minutes;
        _readings = readings;
        _alarms = alarms;
        _night = night;
        _asleep = asleep;
    }

    function setAwake(awake as Boolean) as Void {
        _awake = awake;
        _burnIn = true;
    }

    function onEnterSleep() as Void {
        _awake = false;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _awake = true;
        _minute = -1;
        _timing.wake();
        WatchUi.requestUpdate();
    }

    // ------------------------------------------------------------ drawing

    function onUpdate(dc as Dc) as Void {
        var started = System.getTimer();
        refresh();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        _targets = [] as Array<Array<Number>>;
        if (!_awake && _burnIn) {
            var off = Lib.Aod.offset(System.getClockTime().min, (_w * 0.012).toNumber());
            if (_asleep) {
                drawBedside(dc, off[0], off[1]);
            } else {
                draw(dc, off[0], off[1], true);
            }
        } else if (!_lit) {
            // A start's first frame: the time alone, the legend and the
            // beads from the next
            _lit = true;
            drawTime(dc, _w / 2.0, dc.getHeight() / 2.0, false, Lib.Config.scale(_data, _night ? NIGHT : 1.0),
                     Lib.Config.scale(_accent, _night ? NIGHT : 1.0));
            WatchUi.requestUpdate();
            _timing.frame(started, false);
        } else {
            draw(dc, 0, 0, false);
            _timing.frame(started, true);
        }
    }

    // Awake (thin false) or standby (thin true), shifted by (ox, oy)
    private function draw(dc as Dc, ox as Number, oy as Number, thin as Boolean) as Void {
        var w = _w;
        var h = dc.getHeight();
        var cx = w / 2.0 + ox;
        var cy = h / 2.0 + oy;
        var r = w * RADIUS;
        var dim = _night ? NIGHT : 1.0;
        var data = Lib.Config.scale(_data, dim);
        var accent = Lib.Config.scale(_accent, dim);
        _legend = thin ? _aodLegendFont : _legendFont;
        _legendEm = _w * (thin ? AOD_LEGEND_EM : (_big ? BIG_LEGEND_EM : LEGEND_EM));
        _known = thin ? _aodWidths : _widths;
        if (!thin) {
            drawBeads(dc, cx, cy, Lib.Config.scale(data, BEAD));
        }
        drawTime(dc, cx, cy, thin, thin ? Lib.Config.scale(data, 0.8) : data, thin ? Lib.Config.scale(accent, 0.8) : accent);
        var rim = System.getTimer();

        // The date across the top (its short form if the long one is too
        // long), the alarm bell inside the beads at twelve
        var dateColor = thin ? Lib.Config.scale(accent, AOD_DATE) : accent;
        var named = !thin && Lib.Look.shown();
        var date = [[named ? Lib.Look.title(_look, Lib.Config.NAMES) : _date, dateColor, w * WORD_TRACK, 0.0, 0.0]] as Array<Run>;
        if (!named && runsLength(dc, date) > Math.toRadians(DATE_SPAN) * r) {
            date = [[_shortDate, dateColor, w * WORD_TRACK, 0.0, 0.0]] as Array<Run>;
        }
        var length = legend(dc, cx, cy, date, 0.0, false);
        if (_alarms > 0) {
            Lib.Icons.bell(dc, cx, h * BELL_Y + oy, w * BELL, Lib.Config.scale(accent, 0.7));
        }
        if (!thin) {
            target(SLOTS, cx, cy, 0.0, length);
        }

        // The readings: one at nine o'clock, one at three, three along the bottom
        var value = Lib.Config.scale(data, thin ? AOD_VALUE : VALUE);
        var word = Lib.Config.scale(data, thin ? AOD_WORD : (_big ? Lib.Config.quiet(_look) : WORD));
        if (!thin) {
            var side = (Math.toRadians(SIDE_SPAN) * r).toFloat();
            var angles = [270.0, 90.0] as Array<Float>;
            for (var n = 0; n < 2 && n < _readings.size(); n++) {
                var runs = item(n, SHORT, false, value, word);
                if (runsLength(dc, runs) > side) {
                    runs = item(n, SHORT, true, value, word);
                }
                if (runsLength(dc, runs) > side) {
                    runs = item(n, BARE, true, value, word);
                }
                target(n, cx, cy, angles[n], legend(dc, cx, cy, runs, angles[n], false));
            }
        }
        // Along the bottom: closed up, then the longest item steps down
        // first, until the three fit
        var levels = [LONG, LONG, LONG] as Array<Number>;
        var tight = false;
        var items = bottomItems(dc, levels, tight, value, word);
        var room = Math.toRadians(BOTTOM_SPAN) * r;
        if (bottomLength(dc, items, tight) > room) {
            tight = true;
            items = bottomItems(dc, levels, tight, value, word);
        }
        while (bottomLength(dc, items, tight) > room) {
            var longest = -1;
            var most = 0.0;
            for (var k = 0; k < items.size(); k++) {
                var size = runsLength(dc, items[k]);
                if (levels[k] < BARE && size > most) {
                    longest = k;
                    most = size;
                }
            }
            if (longest < 0) {
                break;
            }
            levels[longest] += 1;
            items = bottomItems(dc, levels, tight, value, word);
        }
        var runs = [] as Array<Run>;
        var gap = w * (tight ? TIGHT_GAP : SEPARATOR_GAP);
        for (var k = 0; k < items.size(); k++) {
            var first = items[k][0];
            if (k > 0) {
                runs.add(["·", word, 0.0, gap, 0.0]);
                runs.add([first[0], first[1], first[2], gap, first[4]]);
            } else {
                runs.add(first);
            }
            for (var i = 1; i < items[k].size(); i++) {
                runs.add(items[k][i]);
            }
        }
        var total = legend(dc, cx, cy, runs, 180.0, true);
        if (!thin) {
            // each bottom reading's press target, where it falls along the rim
            var dot = glyph(dc, "·") + 2 * gap;
            var start = 0.0;
            for (var k = 0; k < items.size(); k++) {
                var size = runsLength(dc, items[k]);
                var middle = start + size / 2 - total / 2;
                target(k + 2, cx, cy, (180.0 - Math.toDegrees(middle / r)).toFloat(), size);
                start += size + dot;
            }
            _timing.part = System.getTimer() - rim;
        }
    }

    // The beaded rim: a dot every 5°
    private function drawBeads(dc as Dc, cx as Float, cy as Float, color as Number) as Void {
        var size = BEAD_SIZE * _w / 454.0;
        var beads = _beads;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i + 1 < beads.size(); i += 2) {
            dc.fillCircle(cx + beads[i], cy + beads[i + 1], size);
        }
    }

    // The time, centred on its ink: the hours over the minutes, solid awake
    // and outlined in standby
    private function drawTime(dc as Dc, cx as Float, cy as Float, thin as Boolean, hourColor as Number, minuteColor as Number) as Void {
        var face = FACES[_style];
        var em = thin ? _aodEm : _em;
        var font = thin ? _aodTimeFont : _timeFont;
        var digits = Lib.Ink.height(face, em);
        var gap = dc.getHeight() * ROW_GAP;
        var texts = [_hours, _minutes] as Array<String>;
        var colors = [hourColor, minuteColor] as Array<Number>;
        for (var row = 0; row < 2; row++) {
            var text = texts[row];
            var mid = (row == 0) ? cy - digits / 2 - gap / 2 : cy + digits / 2 + gap / 2;
            var width = dc.getTextWidthInPixels(text, font);
            var left = Lib.Ink.left(face, text, em);
            var ink = width - left - Lib.Ink.right(face, text, em);
            var x = cx - ink / 2 - left;
            var y = Lib.Ink.top(face, font, mid, em);
            if (thin) {
                outline(dc, x, y, font, text, colors[row]);
            } else {
                dc.setColor(colors[row], Graphics.COLOR_TRANSPARENT);
                dc.drawText(x, y, font, text, Graphics.TEXT_JUSTIFY_LEFT);
                _targets.add([TIME, cx.toNumber(), mid.toNumber(), (ink / 2).toNumber(), (digits / 2 + gap / 2).toNumber()]);
            }
        }
    }

    // The bedside clock: the outlined time alone in ember red, a bell at
    // twelve while an alarm is set
    private function drawBedside(dc as Dc, ox as Number, oy as Number) as Void {
        var w = _w;
        var h = dc.getHeight();
        drawTime(dc, w / 2.0 + ox, h / 2.0 + oy, true, Lib.Config.BEDSIDE, Lib.Config.BEDSIDE);
        if (_alarms > 0) {
            Lib.Icons.bell(dc, w / 2.0 + ox, h * BELL_Y + oy, w * BELL, Lib.Config.BEDSIDE);
        }
    }

    // A reading as it is inscribed, as runs: its value, its unit set tight
    // against it, and (by `level`) the word that names it, closed up when
    // `tight`; the word first for another app's label, as Lib.Slots.word has
    // it. The sun has no word at any level: a small sun rising or setting
    // before its time. The barometer ends with its trend's arrow.
    private function item(n as Number, level as Number, tight as Boolean, value as Number, word as Number) as Array<Run> {
        var r = _readings[n];
        var kind = _kinds[n];
        var text = r[0].toUpper();
        var unit = r[1].toUpper();
        var last = (text.length() > 1) ? text.substring(text.length() - 1, text.length()) : null;
        if (unit.equals("") && last != null && last.equals("°")) {
            unit = "°";
            text = text.substring(0, text.length() - 1) as String;
        }
        var sun = kind == Lib.Slots.SUN;
        var name = (level < BARE && !sun) ? Lib.Slots.word(kind, r, level != LONG).toUpper() : "";
        var track = _w * (tight ? TIGHT_TRACK : WORD_TRACK);
        var first = !name.equals("") && (kind == Lib.Slots.OTHER || kind == Lib.Slots.VO2);
        var runs = [] as Array<Run>;
        if (first) {
            runs.add([name, word, track, 0.0, _w * WORD_SPACE]);
        }
        if (sun) {
            runs.add([(r[4] > 0) ? SUNRISE : ((r[4] < 0) ? SUNSET : SUN_ONLY), value, 0.0, 0.0, 0.0]);
        }
        runs.add([text, value, _w * VALUE_TRACK, first ? _w * WORD_GAP : (sun ? _w * SUN_GAP : 0.0), 0.0]);
        if (!unit.equals("")) {
            runs.add([unit, value, _w * VALUE_TRACK, 0.0, 0.0]);
        }
        if (!first && !name.equals("")) {
            runs.add([name, word, track, _w * WORD_GAP, _w * WORD_SPACE]);
        }
        if (kind == Lib.Slots.PRESSURE && !text.equals("--")) {
            runs.add([(r[4] > 0) ? RISING : ((r[4] < 0) ? FALLING : STEADY), value, 0.0, _w * ARROW_GAP, 0.0]);
        }
        return runs;
    }

    // The bottom three readings, left to right, each at its level
    private function bottomItems(dc as Dc, levels as Array<Number>, tight as Boolean, value as Number, word as Number) as Array<Array<Run>> {
        var items = [] as Array<Array<Run>>;
        for (var n = 2; n < _readings.size(); n++) {
            items.add(item(n, levels[n - 2], tight, value, word));
        }
        return items;
    }

    // Their length along the rim, with the dots between them
    private function bottomLength(dc as Dc, items as Array<Array<Run>>, tight as Boolean) as Float {
        var total = 0.0;
        for (var k = 0; k < items.size(); k++) {
            total += runsLength(dc, items[k]);
        }
        if (items.size() > 1) {
            total += (items.size() - 1) * (glyph(dc, "·") + 2 * _w * (tight ? TIGHT_GAP : SEPARATOR_GAP));
        }
        return total;
    }

    // A character's width in a run; a space set to make the run's own gap
    // between its neighbours, letter spacing included; the arrow's
    private function width(dc as Dc, ch as String, run as Run) as Float {
        if (run[4] > 0.0 && ch.equals(" ")) {
            return run[4] - 2 * run[2];
        }
        if (arrow(ch) != null) {
            return _w * ARROW;
        }
        if (ch.equals(SUNRISE) || ch.equals(SUNSET) || ch.equals(SUN_ONLY)) {
            return _legendEm * SUN_ROOM;
        }
        return glyph(dc, ch);
    }

    // A character's width in this draw's legend font, measured once
    private function glyph(dc as Dc, ch as String) as Float {
        var known = _known[ch];
        if (known == null) {
            known = dc.getTextWidthInPixels(ch, _legend).toFloat();
            _known[ch] = known;
        }
        return known;
    }

    // The length along the rim of runs as legend() sets them
    private function runsLength(dc as Dc, runs as Array<Run>) as Float {
        var total = 0.0;
        for (var i = 0; i < runs.size(); i++) {
            var run = runs[i];
            var chars = run[0].toCharArray();
            total += (i > 0) ? run[3] : 0.0;
            for (var j = 0; j < chars.size(); j++) {
                total += width(dc, chars[j].toString(), run);
            }
            total += (chars.size() > 1) ? run[2] * (chars.size() - 1) : 0.0;
        }
        return total;
    }

    // Runs of text round the rim, centred on `angle` (degrees clockwise
    // from twelve o'clock, as on a dial). Along the top and sides they read
    // clockwise with their tops outward; along the bottom (bottom true) left
    // to right with their tops toward the centre. Drawn a character at a
    // time, since drawRadialText has no letter spacing. Returns the length
    // along the rim, in px.
    private function legend(dc as Dc, cx as Float, cy as Float, runs as Array<Run>, angle as Float, bottom as Boolean) as Float {
        var font = _legend;
        var r = _w * RADIUS;
        var total = runsLength(dc, runs);
        var sign = bottom ? -1.0 : 1.0;
        var radial = (dc has :drawRadialText) && (font instanceof Graphics.VectorFont);
        var justify = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var pos = -total / 2;
        for (var i = 0; i < runs.size(); i++) {
            var run = runs[i];
            var chars = run[0].toCharArray();
            pos += (i > 0) ? run[3] : 0.0;
            dc.setColor(run[1], Graphics.COLOR_TRANSPARENT);
            for (var j = 0; j < chars.size(); j++) {
                var ch = chars[j].toString();
                var cw = width(dc, ch, run);
                var a = angle + sign * Math.toDegrees((pos + cw / 2.0) / r);
                pos += cw + ((j < chars.size() - 1) ? run[2] : 0.0);
                if (ch.equals(" ")) {
                    continue;
                }
                var way = arrow(ch);
                if (way != null) {
                    // drawn, set like the text round it: forward along the
                    // rim, up away from the centre (toward it along the bottom)
                    var t = Math.toRadians(a);
                    var sin = Math.sin(t).toFloat();
                    var cos = Math.cos(t).toFloat();
                    Lib.Icons.trend(dc, cx + r * sin, cy - r * cos, _w * ARROW, way, sign * cos, sign * sin, sign * sin, -sign * cos);
                    continue;
                }
                if (ch.equals(SUNRISE) || ch.equals(SUNSET) || ch.equals(SUN_ONLY)) {
                    // the sun, set like the text round it, as the arrow is
                    var t = Math.toRadians(a);
                    var sin = Math.sin(t).toFloat();
                    var cos = Math.cos(t).toFloat();
                    sun(dc, cx + r * sin, cy - r * cos, _legendEm * SUN, ch.equals(SUNRISE) ? 1 : (ch.equals(SUNSET) ? -1 : 0),
                        sign * cos, sign * sin, sign * sin, -sign * cos);
                    continue;
                }
                if (radial) {
                    // From the character's start, left-justified: centring
                    // uses drawRadialText's own glyph widths, narrower than
                    // getTextWidthInPixels'. And it draws at whole degrees
                    // only (3.4 px apart on the 454 px rim), so draw at the
                    // nearest whole degree round a centre moved by the
                    // difference.
                    var start = 90 - (a - sign * Math.toDegrees(cw / 2.0 / r));
                    var exact = Math.toRadians(start);
                    var whole = Math.round(start);
                    var q = Math.toRadians(whole);
                    dc.drawRadialText(cx + r * (Math.cos(exact) - Math.cos(q)), cy - r * (Math.sin(exact) - Math.sin(q)),
                                      font as Graphics.VectorFont, ch, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER,
                                      whole.toNumber(), r,
                                      bottom ? Graphics.RADIAL_TEXT_DIRECTION_COUNTER_CLOCKWISE : Graphics.RADIAL_TEXT_DIRECTION_CLOCKWISE);
                } else {
                    var rad = Math.toRadians(a);
                    dc.drawText(cx + r * Math.sin(rad), cy - r * Math.cos(rad), font, ch, justify);
                }
            }
        }
        return total;
    }

    // Lib.Icons.sun's shape (the sun half risen on its horizon under a
    // chevron, up for sunrise (`way` 1), down for sunset (-1), none when
    // neither is known (0)), `s` tall and centred on (x, y), turned to follow
    // text set round the rim: (ax, ay) the text's forward direction on the
    // screen and (ux, uy) its up, as in Lib.Icons.trend. In the colour set.
    // At the legend's size the house proportions ran together (the chevron's
    // tip 1.6 px off the sun: an X, or a small aeroplane, beside the time:
    // the buyer's-eye review, 2026-12-09), so here the sun is larger and the
    // chevron shorter and further off it.
    private function sun(dc as Dc, x as Float, y as Float, s as Float, way as Number,
                         ax as Float, ay as Float, ux as Float, uy as Float) as Void {
        // a point of the upright icon, (across, down) from its centre, on the screen
        var hy = s * 0.40;
        var rr = s * 0.36;
        var points = [] as Array<Graphics.Point2D>;
        for (var i = 0; i <= 10; i++) {
            var q = Math.PI * i / 10;
            var px = rr * Math.cos(q);
            var py = hy - rr * Math.sin(q);
            points.add([x + px * ax - py * ux, y + px * ay - py * uy] as Graphics.Point2D);
        }
        dc.fillPolygon(points);
        dc.setPenWidth(Lib.Icons.pen(2.5));
        dc.drawLine(x - s * 0.52 * ax - hy * ux, y - s * 0.52 * ay - hy * uy, x + s * 0.52 * ax - hy * ux, y + s * 0.52 * ay - hy * uy);
        if (way == 0) {
            dc.setPenWidth(1);
            return;
        }
        var k = s * 0.26;
        var near = hy - rr - s * 0.24;
        var far = near - s * 0.24;
        var wing = (way > 0) ? near : far;
        var tip = (way > 0) ? far : near;
        dc.setPenWidth(Lib.Icons.pen(3.0));
        dc.drawLine(x - k * ax - wing * ux, y - k * ay - wing * uy, x - tip * ux, y - tip * uy);
        dc.drawLine(x - tip * ux, y - tip * uy, x + k * ax - wing * ux, y + k * ay - wing * uy);
        dc.setPenWidth(1);
    }

    // The trend a stand-in for the barometer's arrow stands for, or null
    private function arrow(ch as String) as Number? {
        if (ch.equals(RISING)) {
            return 1;
        }
        if (ch.equals(FALLING)) {
            return -1;
        }
        return ch.equals(STEADY) ? 0 : null;
    }

    // A press target round a legend item `length` px long centred on
    // `angle`: the box round its ends and middle, padded
    private function target(slot as Number, cx as Float, cy as Float, angle as Float, length as Float) as Void {
        var r = _w * RADIUS;
        var half = Math.toDegrees(length / 2 / r);
        var x0 = 9999.0;
        var y0 = 9999.0;
        var x1 = -9999.0;
        var y1 = -9999.0;
        var angles = [angle - half, angle, angle + half] as Array<Float>;
        for (var i = 0; i < angles.size(); i++) {
            var rad = Math.toRadians(angles[i]);
            var x = cx + r * Math.sin(rad);
            var y = cy - r * Math.cos(rad);
            x0 = (x < x0) ? x : x0;
            x1 = (x > x1) ? x : x1;
            y0 = (y < y0) ? y : y0;
            y1 = (y > y1) ? y : y1;
        }
        var pad = _w * 0.035;
        _targets.add([slot, ((x0 + x1) / 2).toNumber(), ((y0 + y1) / 2).toNumber(), ((x1 - x0) / 2 + pad).toNumber(),
                      ((y1 - y0) / 2 + pad).toNumber()]);
    }

    // `text` as a 1 px outline: the text drawn round its own position in
    // the colour, then in black over the middle
    private function outline(dc as Dc, x as Float, y as Float, font as FontType, text as String, color as Number) as Void {
        var left = Graphics.TEXT_JUSTIFY_LEFT;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x - 1, y, font, text, left);
        dc.drawText(x + 1, y, font, text, left);
        dc.drawText(x, y - 1, font, text, left);
        dc.drawText(x, y + 1, font, text, left);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, text, left);
    }
}
