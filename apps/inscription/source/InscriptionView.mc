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
    // The most the legend's em grows to on a smaller screen (Lib.Size): its
    // capitals stay a good way clear of the beads and the rim
    private const LEGEND_MOST = 0.080;
    // The least arc, in degrees, between a side's reading and the date or the
    // bottom: where the legend grown for the wrist comes closer, even at its
    // shortest words, it is set at the fēnix 8's pixels instead. (The arcs
    // below leave 8° between a side and the bottom at their fullest, and the
    // high visibility look on the fēnix 8 runs the barometer to 7°.)
    private const SPACE = 6.0;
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
    private const TOLD = "Told";                   // in storage: the editor's telling's own notes (Lib.Editor.tell)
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
    private var _day as Number = 0;                // the day it was read on: a new day, a new daily look
    private var _big as Boolean = false;         // high visibility or low light

    // Fonts
    private var _w as Number = 454;
    private var _em as Float = 0.0;
    private var _aodEm as Float = 0.0;
    private var _face as Number = Lib.Ink.PRIDI;   // the time's face as drawn: the style's, or the nearest the watch has
    private var _timeFont as FontType = Graphics.FONT_NUMBER_HOT;
    private var _aodTimeFont as FontType = Graphics.FONT_NUMBER_MEDIUM;
    // The legend's fonts awake: sized for the wrist (Lib.Ink.wordFont: larger
    // on a smaller screen, and for a wearer who asked for larger text), then,
    // where those are smaller, the fēnix 8's pixels (wordFloor), for a legend
    // that would crowd itself round the rim; one where they are the same (the
    // fēnix 8). Their ems, px.
    private var _legendFonts as Array<FontType> = [Graphics.FONT_XTINY] as Array<FontType>;
    private var _legendEms as Array<Float> = [0.0] as Array<Float>;
    private var _step as Number = 0;                            // the one awake's legend is set in
    private var _aodLegendFont as FontType = Graphics.FONT_XTINY;   // standby's, ungrown
    private var _legend as FontType = Graphics.FONT_XTINY;     // the one this draw uses
    private var _legendEm as Float = 0.0;                       // and its em, px
    // Each legend character's width, by font (awake's, its floor's, standby's), measured
    // once: the legend is set a character at a time and fitted by trying
    // its readings' long and short words, so each draw asked again for the
    // same few widths dozens of times
    private var _widths as Dictionary<String, Float> = {} as Dictionary<String, Float>;
    private var _floorWidths as Dictionary<String, Float> = {} as Dictionary<String, Float>;
    private var _aodWidths as Dictionary<String, Float> = {} as Dictionary<String, Float>;
    private var _known as Dictionary<String, Float> = _widths;   // the one this draw uses
    // The beaded rim's dots, worked out once: x, y about the centre
    private var _beads as Array<Float> = [] as Array<Float>;

    // Awake, the legend (the date and the five readings) is kept in a
    // full-screen bitmap from the graphics pool, and set again only when
    // what it shows changes: into a second one, a few characters a frame,
    // the two swapped when it is whole. Set round the rim a character at a
    // time it was a few hundred ms of the watch's time, every update. The
    // beads, the time and the bell are drawn straight to the screen. (Full
    // screen, because the simulator sets radial text in a smaller bitmap
    // with less ink, and the store's pictures are the simulator's.)
    // The parts, and where each is centred
    enum Part { DATE, BOTTOM, LEFT, RIGHT }
    private const PARTS = 4;
    private const CENTRES = [0.0, 180.0, 270.0, 90.0] as Array<Float>;
    // Characters set a frame, fewer in the first, which also lays the
    // legend out: about a ms each on the watch, so the legend of some 60 is
    // whole in four frames, each under 300 ms on the fēnix 8
    private const FIRST = 10;
    private const CHARS = 24;
    // A part laid out: its runs, its length along the rim, and along the
    // bottom its three items and the gap either side of their dots
    typedef Laid as [Array<Run>, Float, Array<Array<Run>>?, Float];
    private var _canvases as Array<Graphics.BufferedBitmap?> = [null, null] as Array<Graphics.BufferedBitmap?>;   // shown, being set
    private var _pool as Boolean = true;         // false: no room for them, all drawn straight to the screen
    private var _keys as Array<String> = ["", "", "", ""] as Array<String>;   // what each part should show
    private var _stale as Boolean = true;        // the keys to be worked out again
    private var _shows as Array<String> = ["", "", "", ""] as Array<String>;   // what the shown bitmap shows ("": nothing)
    private var _rim as Array<Array<Number>> = [] as Array<Array<Number>>;   // and its press targets
    private var _setting as Array<String>? = null;   // what the other is being set to show
    private var _laid as Array<Laid> = [] as Array<Laid>;   // its parts, laid out
    private var _set as Number = 0;              // the characters set in it so far
    private var _era as Number = 0;              // the settings and the fonts it is set with: the shown one stays up until the next is set
    // This draw's colours: the data, the accent, the values, the words, the date
    private var _paint as Array<Number> = [0, 0, 0, 0, 0] as Array<Number>;
    private var _thin as Boolean = false;        // this draw is standby's
    private var _named as Boolean = false;       // the look's name in the date's place

    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
    private var _lit as Boolean = false;         // a lit frame drawn since the start
    private var _woke as Boolean = false;        // the next lit frame is a wake's first
    // When the face last woke, until the readings are read again past
    // Lib.Device.WAKE: a wake's first frames take the watch's settings (the
    // format, the alarms, a notification count) as last asked, and the first
    // frame after them asks afresh
    private var _wokeAt as Number? = null;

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
        _day = Lib.Look.today();
        var s = Lib.Config.look(Lib.Config.readNamed(FACES.size(), DEFAULTS), look, STYLES);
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
        _era += 1;
        _setting = null;
        _stale = true;
    }

    // The watch face editor is told which reading is in each place, so that
    // its page of readings names what the face shows there (a slot that
    // takes any reading is the battery there until it is set, whatever the
    // phone's list has in that place). At once in a start the editor began,
    // after each of its edits and each change on the phone, and otherwise
    // once a start, when the face is first left or dims: never in a start's
    // first frames. Nothing is taken from the phone's list by it
    function tell() as Void {
        Lib.Config.tell(_ids, TOLD);
    }

    // The tests: the type of the reading in each place
    (:debug)
    function shows() as Array<Number> {
        var out = [] as Array<Number>;
        for (var n = 0; n < _ids.size(); n++) {
            out.add(_ids[n].getType() as Number);
        }
        return out;
    }

    // Follow the readings, so other apps' keep coming: the callback first
    // (the SDK: register it before subscribing), then each subscription in
    // its own try, so one this watch lacks (Sleep Score before API 6.0.2, an
    // app since removed) costs only itself
    private function subscribe() as Void {
        if (!(Toybox has :Complications)) {
            return;
        }
        try {
            Complications.registerComplicationChangeCallback(method(:onComplicationChanged));
        } catch (e) {
            // no callback: the readings are still read once a minute
        }
        try {
            Complications.unsubscribeFromAllUpdates();
        } catch (e) {
            // nothing to let go of
        }
        for (var n = 0; n < _ids.size(); n++) {
            try {
                Complications.subscribeToUpdates(_ids[n]);
            } catch (e) {
                // a complication this watch doesn't have: it shows "--"
            }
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

    // The room of reading `slot` (1 to 5) as the face last drew it, [x, y,
    // wide, high], for the editor's mark of the reading being changed
    // (Lib.Mark); null where it is not drawn (standby)
    function slotRoom(slot as Number) as Array<Number>? {
        var room = null;
        for (var i = 0; slot >= 1 && slot <= SLOTS && i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] == slot - 1) {
                room = [t[1] - t[3], t[2] - t[4], 2 * t[3], 2 * t[4]] as Array<Number>;
            }
        }
        return room;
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
        _era += 1;
        _setting = null;
        _stale = true;
    }

    private function makeFonts() as Void {
        var face = Lib.Ink.resolve(FACES[_style]);   // the nearest face a watch without this one has
        _face = face;                                 // and measured with the same face as drawn
        _em = Lib.Ink.em(face, _w * DIGITS);
        _aodEm = Lib.Ink.em(face, _w * AOD_DIGITS);
        _timeFont = Lib.Ink.font(face, _em, Graphics.FONT_NUMBER_HOT);
        _aodTimeFont = Lib.Ink.font(face, _aodEm, Graphics.FONT_NUMBER_MEDIUM);
        var legend = Lib.Ink.resolve((_style == PRIDI) ? Lib.Ink.PRIDI : Lib.Ink.CONDENSED_BOLD);
        var em = _w * (_big ? BIG_LEGEND_EM : LEGEND_EM);
        var most = _w * LEGEND_MOST;
        var grown = em * Lib.Size.grow(_w);
        grown = (grown > most) ? most : grown;
        var least = (_w < 454) ? em * 454.0 / _w : em;
        var height = Lib.Ink.HEIGHT[legend];
        _legendFonts = [Lib.Ink.wordFont(legend, _w, em, most, Graphics.FONT_XTINY)] as Array<FontType>;
        _legendEms = [grown] as Array<Float>;
        if ((least * height / 1000.0).toNumber() < (grown * height / 1000.0).toNumber()) {
            _legendFonts.add(Lib.Ink.wordFloor(legend, _w, em, most, Graphics.FONT_XTINY));
            _legendEms.add(least);
        }
        _step = 0;
        _aodLegendFont = Lib.Ink.standbyFont(legend, _w * AOD_LEGEND_EM, Graphics.FONT_XTINY);
        _widths = {} as Dictionary<String, Float>;
        _floorWidths = {} as Dictionary<String, Float>;
        _aodWidths = {} as Dictionary<String, Float>;
    }

    // ------------------------------------------------------------ state

    function refresh() as Void {
        var clock = System.getClockTime();
        if (clock.min == _minute) {
            return;
        }
        _minute = clock.min;
        setTime(clock, Lib.Device.settings());   // getDeviceSettings is 27 ms a call on the fēnix 8: once for all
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
        _stale = true;
    }

    private function setTime(clock as System.ClockTime, settings as System.DeviceSettings) as Void {
        var hour = clock.hour;
        if (!settings.is24Hour) {
            hour = hour % 12;
            hour = (hour == 0) ? 12 : hour;
        }
        _hours = settings.is24Hour ? hour.format("%02d") : hour.toString();
        _minutes = clock.min.format("%02d");
    }

    // A wake's first frame: the time alone brought up to date, by the
    // watch's settings as last asked for (asking again takes the fēnix 8
    // 170 ms and more as it wakes); the rest in the frame after, and all of
    // it again with the settings asked afresh once past the wake's first
    // frames (onUpdate)
    private function refreshTime() as Void {
        setTime(System.getClockTime(), Lib.Device.last());
        _minute = -1;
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
            Lib.Slots.SUN => ["4h44m", "", 0.62, null, -1], Lib.Slots.PRESSURE => ["1013", "HPA", null, null, 1],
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
        _stale = true;
    }

    function setAwake(awake as Boolean) as Void {
        _awake = awake;
        _burnIn = true;
    }

    function onEnterSleep() as Void {
        _awake = false;
        if (Lib.Whose.untold) {
            tell();                    // once a start, when no frame waits for it
        }
        WatchUi.requestUpdate();
    }

    // Left for something else, the editor perhaps: it names the readings shown
    function onHide() as Void {
        if (Lib.Whose.untold) {
            tell();
        }
    }

    // A wake: the watch's settings are not asked in its first frames
    // (Lib.Device.woke), but in the first frame after them (onUpdate)
    function onExitSleep() as Void {
        Lib.Device.woke();
        Lib.Editor.woke();
        _wokeAt = System.getTimer();
        _awake = true;
        _woke = true;
        _minute = -1;
        _timing.wake();
        WatchUi.requestUpdate();
    }

    // ------------------------------------------------------------ drawing

    function onUpdate(dc as Dc) as Void {
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _day) {
            reloadSettings();                  // past midnight: the new day's look
        }
        var started = System.getTimer();
        var at = _wokeAt;
        if (at != null && _awake && (started - at >= Lib.Device.WAKE || started < at)) {
            _wokeAt = null;                        // past a wake's first frames: the readings
            _minute = -1;                          // again, the watch's settings asked afresh
        }
        // In the watch's own face editor a frame comes only when the wearer
        // does something there, and one asked for does not: a frame there is
        // the face whole, no time alone first and the legend set to its last
        // character (set), so what is chosen is what is seen
        var whole = Lib.Editor.on;
        var woke = _woke && _lit && !whole;
        _woke = false;
        if (woke) {
            refreshTime();
        } else {
            refresh();
        }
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
            _timing.standby(started);
        } else if (!_lit && !whole) {
            // A start's first frame: the time alone, the legend and the
            // beads from the next
            _lit = true;
            drawTime(dc, _w / 2.0, dc.getHeight() / 2.0, false, Lib.Config.scale(_data, _night ? NIGHT : 1.0),
                     Lib.Config.scale(_accent, _night ? NIGHT : 1.0));
            WatchUi.requestUpdate();
            _timing.frame(started, false);
        } else {
            _lit = true;
            _timing.frame(started, drawAwake(dc, woke));
        }
    }

    // Awake: the legend from the kept bitmap (set again a few characters a
    // frame where it changed; not in a wake's first frame), then the beads,
    // the time and the bell. Whether nothing more is due.
    private function drawAwake(dc as Dc, woke as Boolean) as Boolean {
        var w = _w;
        var h = dc.getHeight();
        var cx = w / 2.0;
        var cy = h / 2.0;
        paints(false);
        var rim = System.getTimer();
        var due = _pool ? set(dc, cx, cy, !woke) : false;
        if (!_pool) {
            draw(dc, 0, 0, false);      // no room in the graphics pool: all of it straight to the screen, as before
            return true;
        }
        var shown = _canvases[0];
        if (shown != null && !_shows[0].equals("")) {
            dc.drawBitmap(0, 0, shown);
            _targets.addAll(_rim);
        }
        var data = _paint[0];
        var accent = _paint[1];
        drawBeads(dc, cx, cy, Lib.Config.scale(data, BEAD));
        drawTime(dc, cx, cy, false, data, accent);
        if (_alarms > 0) {
            Lib.Icons.bell(dc, cx, h * BELL_Y, w * BELL, Lib.Config.scale(accent, 0.7));
        }
        _timing.part = System.getTimer() - rim;
        if (due) {
            WatchUi.requestUpdate();
        }
        return !due;
    }

    // Standby (thin true), or awake with no room for the bitmaps:
    // everything straight to the screen, shifted by (ox, oy)
    private function draw(dc as Dc, ox as Number, oy as Number, thin as Boolean) as Void {
        var w = _w;
        var h = dc.getHeight();
        var cx = w / 2.0 + ox;
        var cy = h / 2.0 + oy;
        paints(thin);
        var data = _paint[0];
        var accent = _paint[1];
        if (!thin) {
            drawBeads(dc, cx, cy, Lib.Config.scale(data, BEAD));
        }
        drawTime(dc, cx, cy, thin, thin ? Lib.Config.scale(data, 0.8) : data, thin ? Lib.Config.scale(accent, 0.8) : accent);
        var parts = thin ? [DATE, BOTTOM] : [DATE, LEFT, RIGHT, BOTTOM];
        var all = thin ? null : layAll(dc);
        for (var i = 0; i < parts.size(); i++) {
            var p = parts[i];
            var laid = (all != null) ? all[p] : lay(dc, p);
            legend(dc, cx, cy, laid[0], CENTRES[p], p == BOTTOM, 0, 9999, laid[1]);
            if (!thin) {
                aim(dc, p, laid, cx, cy, _targets);
            }
            if (p == DATE && _alarms > 0) {
                Lib.Icons.bell(dc, cx, h * BELL_Y + oy, w * BELL, Lib.Config.scale(accent, 0.7));
            }
        }
    }

    // This draw's colours, legend font and its widths, awake or in standby
    private function paints(thin as Boolean) as Void {
        var dim = _night ? NIGHT : 1.0;
        var data = Lib.Config.scale(_data, dim);
        var accent = Lib.Config.scale(_accent, dim);
        _paint = [data, accent, Lib.Config.scale(data, thin ? AOD_VALUE : VALUE),
                  Lib.Config.scale(data, thin ? AOD_WORD : (_big ? Lib.Config.quiet(_look) : WORD)),
                  thin ? Lib.Config.scale(accent, AOD_DATE) : accent] as Array<Number>;
        _thin = thin;
        legendFont(thin);
    }

    // The legend's font, its em and its widths: standby's, or awake's at _step
    private function legendFont(thin as Boolean) as Void {
        var step = (_step < _legendFonts.size()) ? _step : 0;
        _legend = thin ? _aodLegendFont : _legendFonts[step];
        _legendEm = thin ? _w * AOD_LEGEND_EM : _legendEms[step];
        _known = thin ? _aodWidths : ((step == 0) ? _widths : _floorWidths);
    }

    // Every part laid out awake, in Part's order: at the size for the wrist,
    // or, where a side's reading then comes within SPACE of the date or the
    // bottom round the rim (each at its shortest words), all of it at the
    // fēnix 8's pixels, one size round the coin. The one size, and no second
    // try, where there is only the one (the fēnix 8).
    private function layAll(dc as Dc) as Array<Laid> {
        _step = 0;
        legendFont(false);
        var laid = [lay(dc, DATE), lay(dc, BOTTOM), lay(dc, LEFT), lay(dc, RIGHT)] as Array<Laid>;
        if (_legendFonts.size() > 1 && crowded(laid)) {
            _step = 1;
            legendFont(false);
            laid = [lay(dc, DATE), lay(dc, BOTTOM), lay(dc, LEFT), lay(dc, RIGHT)] as Array<Laid>;
        }
        return laid;
    }

    // Whether a side's reading, as laid out, comes within SPACE degrees of
    // the date or the bottom round the rim
    private function crowded(laid as Array<Laid>) as Boolean {
        var room = Math.toRadians(90.0 - SPACE) * _w * RADIUS * 2;   // two halves, along the rim
        for (var p = LEFT; p <= RIGHT; p++) {
            var side = laid[p][1];
            if (side > 0.0 && (side + laid[DATE][1] > room || side + laid[BOTTOM][1] > room)) {
                return true;
            }
        }
        return false;
    }

    // Bring the legend's bitmap up to what it should show: where it shows
    // something else, set the other one afresh (the bitmaps made, the parts
    // laid out and FIRST characters set in the first frame, CHARS a
    // frame after, each frame asking for the next) and swap them when it is
    // whole. Whether more is due. A wake's first frame does none of it: the
    // frame after reads everything afresh. In the watch's own face editor,
    // where the frame after does not come, every character in this one.
    private function set(dc as Dc, cx as Float, cy as Float, work as Boolean) as Boolean {
        if (!work) {
            return true;
        }
        var named = _named;
        dateText(false);
        if (_stale || _named != named) {
            _stale = false;
            _keys = [keyOf(DATE), keyOf(BOTTOM), keyOf(LEFT), keyOf(RIGHT)] as Array<String>;
        }
        var keys = _keys;
        var setting = _setting;
        if (setting == null || !same(keys, setting)) {
            if (same(keys, _shows)) {
                _setting = null;         // as shown (what changed has changed back)
                return false;
            }
            // Begin: the bitmaps (made once), the other wiped, every part laid out
            if (!canvases(dc)) {
                return false;
            }
            var b = (_canvases[1] as Graphics.BufferedBitmap).getDc();
            b.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            b.clear();
            _laid = layAll(dc);          // and the size it is set at (_step), kept till it is whole
            _setting = keys;
            setting = keys;
            _set = 0;
        }
        // The next characters, the parts one after another
        var b = (_canvases[1] as Graphics.BufferedBitmap).getDc();
        if (b has :setAntiAlias) {
            b.setAntiAlias(true);
        }
        var from = _set;
        var to = Lib.Editor.on ? 9999 : from + ((from == 0) ? FIRST : CHARS);
        var past = 0;                    // the characters of the parts before
        for (var p = 0; p < PARTS; p++) {
            var laid = _laid[p];
            var runs = laid[0];
            var count = 0;
            for (var i = 0; i < runs.size(); i++) {
                count += runs[i][0].length();
            }
            if (from < past + count && to > past) {
                legend(b, cx, cy, runs, CENTRES[p], p == BOTTOM, from - past, to - past, laid[1]);
            }
            past += count;
        }
        _set = to;
        if (to < past) {
            return true;
        }
        // Whole: shown, with its press targets
        var shown = _canvases[0];
        _canvases[0] = _canvases[1];
        _canvases[1] = shown;
        var targets = [] as Array<Array<Number>>;
        for (var p = 0; p < PARTS; p++) {
            aim(dc, p, _laid[p], cx, cy, targets);
        }
        _rim = targets;
        _shows = setting;
        _setting = null;
        _laid = [] as Array<Laid>;
        return false;
    }

    // The tests: whether the legend shown is the one asked for, nothing of
    // it left to work out or to set (with no room for its bitmaps it is
    // drawn straight to the screen, whole)
    (:debug)
    function legendShown() as Boolean {
        return !_pool || (!_stale && _setting == null && same(_keys, _shows));
    }

    // Whether two parts' keys are the same throughout
    private function same(a as Array<String>, b as Array<String>) as Boolean {
        for (var p = 0; p < PARTS; p++) {
            if (!a[p].equals(b[p])) {
                return false;
            }
        }
        return true;
    }

    // The two full-screen bitmaps, from the graphics pool, made once and
    // held (the pool purges one nothing holds). They have the watch's 16
    // bits a pixel (it refuses more), as its screen has: the simulator's
    // screen has more, so there the text's smoothed edges come out up to
    // 10/255 off what it drew straight to the screen. False where there is
    // no room: then the legend is drawn straight to the screen.
    private function canvases(dc as Dc) as Boolean {
        for (var i = 0; i < 2; i++) {
            if (_canvases[i] != null) {
                continue;
            }
            var bitmap = null;
            try {
                bitmap = Graphics.createBufferedBitmap({:width => dc.getWidth(), :height => dc.getHeight()}).get() as Graphics.BufferedBitmap?;
            } catch (e) {
                bitmap = null;
            }
            if (bitmap == null) {
                _pool = false;
                _canvases = [null, null] as Array<Graphics.BufferedBitmap?>;
                return false;
            }
            _canvases[i] = bitmap;
        }
        return true;
    }

    // What part `p` shows, as a key to tell when it changes
    private function keyOf(p as Number) as String {
        if (p == DATE) {
            return dateText(false) + "/" + _paint[4] + "/" + _era;
        }
        var key = _paint[2] + "/" + _paint[3];
        var from = (p == BOTTOM) ? 2 : p - LEFT;
        var to = (p == BOTTOM) ? _readings.size() : from + 1;
        for (var n = from; n < to && n < _readings.size(); n++) {
            var r = _readings[n];
            key += "|" + _kinds[n] + "/" + r[0] + "/" + r[1] + "/" + r[3] + "/" + r[4];
        }
        return key;
    }

    // The date's text: the look's name for a moment after a hold (_named), else the date
    private function dateText(thin as Boolean) as String {
        var named = !thin && Lib.Look.shown();
        _named = named;
        return named ? Lib.Look.title(_look, Lib.Config.NAMES) : _date;
    }

    // Part `p` laid out in this draw's colours and font
    private function lay(dc as Dc, p as Number) as Laid {
        var w = _w;
        var r = w * RADIUS;
        var value = _paint[2];
        var word = _paint[3];
        if (p == DATE) {
            // the date across the top, its short form if the long one is too long
            var dateColor = _paint[4];
            var text = dateText(_thin);
            var date = [[text, dateColor, w * WORD_TRACK, 0.0, 0.0]] as Array<Run>;
            if (!_named && runsLength(dc, date) > Math.toRadians(DATE_SPAN) * r) {
                date = [[_shortDate, dateColor, w * WORD_TRACK, 0.0, 0.0]] as Array<Run>;
            }
            return [date, runsLength(dc, date), null, 0.0] as Laid;
        }
        if (p != BOTTOM) {
            // a reading at nine o'clock or at three
            var n = p - LEFT;
            if (n >= _readings.size()) {
                return [[] as Array<Run>, 0.0, null, 0.0] as Laid;
            }
            var side = (Math.toRadians(SIDE_SPAN) * r).toFloat();
            var runs = item(n, SHORT, false, value, word);
            if (runsLength(dc, runs) > side) {
                runs = item(n, SHORT, true, value, word);
            }
            if (runsLength(dc, runs) > side) {
                runs = item(n, BARE, true, value, word);
            }
            return [runs, runsLength(dc, runs), null, 0.0] as Laid;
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
        return [runs, runsLength(dc, runs), items, gap] as Laid;
    }

    // Part `p`'s press targets, as laid round (cx, cy), added to `targets`
    private function aim(dc as Dc, p as Number, laid as Laid, cx as Float, cy as Float, targets as Array<Array<Number>>) as Void {
        var total = laid[1];
        if (laid[0].size() == 0) {
            return;
        }
        if (p != BOTTOM) {
            target(targets, (p == DATE) ? SLOTS : p - LEFT, cx, cy, CENTRES[p], total);
            return;
        }
        // each bottom reading's, where it falls along the rim
        var r = _w * RADIUS;
        var items = laid[2] as Array<Array<Run>>;
        var dot = glyph(dc, "·") + 2 * laid[3];
        var start = 0.0;
        for (var k = 0; k < items.size(); k++) {
            var size = runsLength(dc, items[k]);
            var middle = start + size / 2 - total / 2;
            target(targets, k + 2, cx, cy, (180.0 - Math.toDegrees(middle / r)).toFloat(), size);
            start += size + dot;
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
        var face = _face;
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
    private function advance(dc as Dc, ch as String, run as Run) as Float {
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
                total += advance(dc, chars[j].toString(), run);
            }
            total += (chars.size() > 1) ? run[2] * (chars.size() - 1) : 0.0;
        }
        return total;
    }

    // Runs of text round the rim, `total` px long (runsLength), centred on
    // `angle` (degrees clockwise from twelve o'clock, as on a dial); of
    // their characters, counted through all the runs, only `from` to `to`
    // (not included) are drawn, each where it falls in the whole. Along the
    // top and sides they read clockwise with their tops outward; along the
    // bottom (bottom true) left to right with their tops toward the centre.
    // Drawn a character at a time, since drawRadialText has no letter spacing.
    private function legend(dc as Dc, cx as Float, cy as Float, runs as Array<Run>, angle as Float, bottom as Boolean,
                            from as Number, to as Number, total as Float) as Void {
        var font = _legend;
        var r = _w * RADIUS;
        var sign = bottom ? -1.0 : 1.0;
        var radial = (dc has :drawRadialText) && (font instanceof Graphics.VectorFont);
        var justify = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var pos = -total / 2;
        var k = 0;                      // the characters so far
        for (var i = 0; i < runs.size() && k < to; i++) {
            var run = runs[i];
            var chars = run[0].toCharArray();
            pos += (i > 0) ? run[3] : 0.0;
            dc.setColor(run[1], Graphics.COLOR_TRANSPARENT);
            for (var j = 0; j < chars.size(); j++) {
                var ch = chars[j].toString();
                var cw = advance(dc, ch, run);
                var a = angle + sign * Math.toDegrees((pos + cw / 2.0) / r);
                pos += cw + ((j < chars.size() - 1) ? run[2] : 0.0);
                k++;
                if (k <= from || k > to || ch.equals(" ")) {     // else only its place counted, as when it is drawn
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
    }

    // Lib.Icons.sun's shape (the sun half risen on its horizon under an
    // arrow, up for sunrise (`way` 1), down for sunset (-1), none when
    // neither is known (0)), `s` tall and centred on (x, y), turned to follow
    // text set round the rim: (ax, ay) the text's forward direction on the
    // screen and (ux, uy) its up, as in Lib.Icons.trend. In the colour set.
    // The same proportions as Lib.Icons.sun (its SUN_ constants), filled
    // shapes with the arrow at least 2 px clear of the sun; only the pixel
    // snapping is left out, as the shape is turned. (A stroked chevron ran
    // into the sun at the legend's size: an X, or a small aeroplane, beside
    // the time: the buyer's-eye review, 2026-12-09.)
    private function sun(dc as Dc, x as Float, y as Float, s as Float, way as Number,
                         ax as Float, ay as Float, ux as Float, uy as Float) as Void {
        var t = s * Lib.Icons.SUN_LINE;
        t = (t < 2.0) ? 2.0 : t;
        var hy = s * 0.5 - t;                    // the horizon's top, down from the centre
        var r = s * Lib.Icons.SUN_R;
        var dome = Lib.Icons.DOME;
        var points = [] as Array<Graphics.Point2D>;
        for (var i = 0; i < 22; i += 2) {
            points.add(bent(x, y, r * dome[i], hy - r * dome[i + 1], ax, ay, ux, uy));
        }
        dc.fillPolygon(points);
        var half = s * 0.52;
        dc.fillPolygon([bent(x, y, -half, hy, ax, ay, ux, uy), bent(x, y, half, hy, ax, ay, ux, uy),
                        bent(x, y, half, hy + t, ax, ay, ux, uy), bent(x, y, -half, hy + t, ax, ay, ux, uy)]
                       as Array<Graphics.Point2D>);
        if (way == 0) {
            return;
        }
        var gap = s * Lib.Icons.SUN_GAP;
        var top = -s * 0.5;
        var low = hy - r - ((gap < 2.0) ? 2.0 : gap);   // the arrow's foot
        var head = (low - top) * Lib.Icons.SUN_HEAD;
        var wing = s * Lib.Icons.SUN_WING;
        var tip = (way > 0) ? top : low;                 // the head's point, its base, and the shaft's far end
        var back = (way > 0) ? top + head : low - head;
        var tail = (way > 0) ? low : top;
        dc.fillPolygon([bent(x, y, 0.0, tip, ax, ay, ux, uy), bent(x, y, wing, back, ax, ay, ux, uy),
                        bent(x, y, -wing, back, ax, ay, ux, uy)] as Array<Graphics.Point2D>);
        var neck = back + ((way > 0) ? -0.5 : 0.5);      // into the head, so no seam shows
        dc.fillPolygon([bent(x, y, -t / 2, neck, ax, ay, ux, uy), bent(x, y, t / 2, neck, ax, ay, ux, uy),
                        bent(x, y, t / 2, tail, ax, ay, ux, uy), bent(x, y, -t / 2, tail, ax, ay, ux, uy)]
                       as Array<Graphics.Point2D>);
    }

    // A point of the upright sun, `across` and `down` from its centre, on the screen
    private function bent(x as Float, y as Float, across as Float, down as Float,
                          ax as Float, ay as Float, ux as Float, uy as Float) as Graphics.Point2D {
        return [x + across * ax - down * ux, y + across * ay - down * uy] as Graphics.Point2D;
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
    private function target(targets as Array<Array<Number>>, slot as Number, cx as Float, cy as Float, angle as Float,
                            length as Float) as Void {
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
        targets.add([slot, ((x0 + x1) / 2).toNumber(), ((y0 + y1) / 2).toNumber(), ((x1 - x0) / 2 + pad).toNumber(),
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
