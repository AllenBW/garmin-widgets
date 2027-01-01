import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.UserProfile;
import Toybox.WatchUi;

// Vessel: the digits are the gauges. The hours (in the data colour) stand
// over the minutes (in the accent), set left of the axis, each pair drawn
// as a glass that fills from the bottom to a reading: the hours to the
// first slot (the weather by default: the temperature between today's low
// and high), the minutes to the second (the heart rate, from resting to
// the maximum). Each reading's number sits on its waterline, to the right
// of the glass, marked by a small triangle pointing at it. The date in
// spaced capitals over the time, a third reading under it in spaced
// capitals (by default the next sunrise or sunset: a small rising or
// setting sun and the time, never the word), nothing else; the accent is
// the minutes' alone. A reading with no range fills its glass, unmarked.
//
// Everything is set in the watch face editor or the phone app's settings
// (Lib.Config): the typeface, the accent (any colour), the data colour,
// the three readings (any complication), and the bedside clock. After
// sunset the colours soften. Holding the time steps through the looks
// (Lib.Look): those settings, high visibility and low light (the readings,
// date and foot larger), and the day's persona; the date shows the look's
// name for a moment.
//
// Standby (always-on): the glasses empty to a single waterline drawn
// across each digit, the outlines and the readings dim, shifted each
// minute; about 7 % of the screen lit (designs/preview_vessel.py). During
// the watch's sleep hours, a bedside clock: the outlined time alone in a
// dim ember red, and a bell while an alarm is set.
class VesselView extends WatchUi.WatchFace {

    // The layout, as fractions of the screen: the same numbers as
    // designs/preview_vessel.py
    private const DIGITS = 0.285;                // each row's digit height
    private const AOD_DIGITS = 0.270;
    private const ROW_GAP = 0.040;               // between the hours' and the minutes' ink
    private const INK_RIGHT = 0.639;             // the time's ink right edge
    private const MID = 0.485;                   // the stack's centre, a touch over the screen's
    private const AXIS = 0.430;                  // the date's and the foot's centre: the glasses' axis
    private const MARK_GAP = 0.026;              // from the glass to its waterline mark's tip
    private const MARK_W = 0.018;                // the mark: a small triangle pointing at the glass
    private const MARK_H = 0.022;
    private const VALUE_X = 0.036;               // from the mark's tip to the reading
    private const VALUE_EM = 0.070;
    private const BIG_VALUE_EM = 0.100;          // in high visibility and low light
    private const AOD_VALUE_EM = 0.060;
    // The most a reading's em grows to on a smaller screen (Lib.Size): the
    // two glasses' numbers at their closest (0.088 apart) keep 0.015 of the
    // screen between their digits
    private const VALUE_MOST = 0.100;
    private const UNIT = 0.70;                   // a unit's size, of the value's
    private const ICON = 0.040;
    private const COUNT_SIZES = [0.86, 0.70] as Array<Float>;   // a count to the sun's own sizes, of the reading's
    private const BIG_ICON = 0.054;
    private const FULL = 0.96;                   // a glass this full is full
    private const DATE_Y = 0.112;
    private const DATE_EM = 0.050;               // the date's and the foot's
    private const BIG_DATE_EM = 0.064;
    private const DATE_MOST = 0.090;             // the most they grow to: clear of the glasses
    private const CAPS = 0.72;                   // Roboto Condensed's capitals' and digits' ink, in its em
    private const DATE = 0.85;                   // their share of the data colour
    private const AOD_DATE = 0.55;
    private const TRACK = 0.007;                 // the spaced capitals' letter spacing
    private const EDGE = 0.015;                  // the least room between the date or foot and the screen's edge
    private const FOOT_Y = 0.870;
    private const FOOT_SUN = 0.95;               // the foot's small sun, in the foot's em
    private const FOOT_SUN_GAP = 0.014;          // from it to the time
    private const BELL_GAP = 0.048;              // from the date's end to the alarm bell's centre
    private const EM_HEIGHT = 1.173;             // Roboto Condensed's height per em (Lib.Ink.HEIGHT)
    private const WORD_FACE = "RobotoCondensedBold";   // the words' face, or the nearest the watch has (Lib.Fmt.faces)
    private const NIGHT = 0.85;                  // the colours after sunset

    enum Style { BIONIC, CONDENSED, RAJDHANI }
    // A word's sizes, in the order a line that runs out of room tries them:
    // grown for the wrist, the fēnix 8's pixels, the plain fraction (the
    // size it had before words were sized for the wrist)
    enum Tier { GROWN, FLOOR, PLAIN }
    private const FACES = [Lib.Ink.BIONIC_BOLD, Lib.Ink.CONDENSED_BOLD, Lib.Ink.BIONIC_MEDIUM] as Array<Number>;
    private const DEFAULTS = [
        Complications.COMPLICATION_TYPE_CURRENT_WEATHER, Complications.COMPLICATION_TYPE_HEART_RATE,
        Complications.COMPLICATION_TYPE_SUNRISE      // the next sunrise or sunset
    ] as Array<Complications.Type>;
    const SLOTS = 3;
    private const TOLD = "Told";                   // in storage: the editor's telling's own notes (Lib.Editor.tell)
    // Each persona's typeface (Lib.Config.PERSONAS)
    private const STYLES = [BIONIC, CONDENSED, BIONIC, CONDENSED, BIONIC, CONDENSED, BIONIC] as Array<Number>;

    // Settings
    private var _style as Number = BIONIC;
    private var _accent as Number = 0xFFB020;
    private var _data as Number = 0xF2ECE2;
    private var _ids as Array<Complications.Id> = [] as Array<Complications.Id>;
    private var _kinds as Array<Number> = [] as Array<Number>;
    private var _bedside as Boolean = true;
    private var _look as Number = Lib.Look.YOURS;
    private var _day as Number = 0;                // the day it was read on: a new day, a new daily look
    private var _big as Boolean = false;         // high visibility or low light

    // Fonts. Words are sized for the wrist (Lib.Fmt.wordFont: larger on a
    // smaller screen, and for a wearer who asked for larger text), and a
    // line that runs out of room steps down to the fēnix 8's pixels
    // (wordFloor), then to the size the face drew before words were sized
    // for the wrist (the plain fraction): the first that fits; one font
    // where they are the same (the fēnix 8 itself). Each font's em is kept
    // beside it, as a fraction of the screen, for what is placed or sized
    // by it.
    private var _w as Number = 454;
    private var _em as Float = 0.0;
    private var _face as Number = Lib.Ink.BIONIC_BOLD;   // the time's face as drawn: the style's, or the nearest the watch has
    private var _aodEm as Float = 0.0;
    private var _timeFont as FontType = Graphics.FONT_NUMBER_HOT;
    private var _aodTimeFont as FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _valueFonts as Array<FontType> = [Graphics.FONT_SMALL] as Array<FontType>;
    private var _valueEms as Array<Float> = [VALUE_EM] as Array<Float>;
    private var _unitFonts as Array<FontType> = [Graphics.FONT_XTINY] as Array<FontType>;   // at UNIT of each value font
    private var _aodValueFont as FontType = Graphics.FONT_TINY;
    private var _aodUnitFont as FontType = Graphics.FONT_XTINY;
    // The date's and the foot's, largest first: the look's sizes, and in a
    // larger look the usual size's after them, for a long line
    private var _dateFonts as Array<FontType> = [Graphics.FONT_XTINY] as Array<FontType>;
    private var _dateEms as Array<Float> = [DATE_EM] as Array<Float>;
    // Grown here (a smaller screen, a larger text size): then each is
    // measured at its line's edge nearer the rim
    private var _dateEdge as Boolean = false;
    private var _aodDateFonts as Array<FontType> = [Graphics.FONT_XTINY] as Array<FontType>;   // standby's, ungrown
    private var _aodDateEms as Array<Float> = [DATE_EM] as Array<Float>;
    // Where each of standby's is in _dateFonts (-1 where it is not): the
    // sizes the line had awake before words were sized for the wrist
    private var _aodDateAt as Array<Number> = [0] as Array<Number>;
    // Each glass's reading's font (an index into _valueFonts) and the
    // date's and the foot's (into _dateFonts), fitted when what they show
    // changes
    private var _steps as Array<Number> = [0, 0] as Array<Number>;
    // A count to the sun in a glass names its minutes ("4h44m"), a
    // character more than any reading had: its own sizes under the
    // readings', with their ems, and each glass's count as last fitted
    // (countFit)
    private var _countFonts as Array<FontType> = [] as Array<FontType>;
    private var _countEms as Array<Float> = [] as Array<Float>;
    private var _countFits as Array<Array?> = [null, null] as Array<Array?>;
    private var _refit as Boolean = true;        // the readings changed: fit the glasses' again
    private var _dateText as String? = null;     // the date and the foot as last fitted
    private var _dateStep as Number = 0;
    private var _footText as String? = null;
    private var _footStep as Number = 0;

    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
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
    private var _readings as Array<Lib.Slots.Reading> = [] as Array<Lib.Slots.Reading>;
    private var _alarms as Number = 0;
    private var _night as Boolean = false;
    private var _asleep as Boolean = false;      // within the watch's sleep hours

    // Press targets, [slot (0-based, SLOTS for the date, TIME + the row for
    // a digit pair: its glass's slot in the editor, the looks to a hold), x,
    // y, half width, half height]
    private const TIME = 10;
    private var _targets as Array<Array<Number>> = [] as Array<Array<Number>>;

    // How quickly the face lights, for the watch's log
    private var _log as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _log = new Lib.Timing.Log("Vessel");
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

    // The reading slot (1 to 3) at (x, y), for the editor's taps, or null
    function slotAt(x as Number, y as Number) as Number? {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if ((t[0] < SLOTS || t[0] >= TIME) && (x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
                return (t[0] >= TIME) ? t[0] - TIME + 1 : t[0] + 1;
            }
        }
        return null;
    }

    // The room of reading `slot` (1 to 3) as the face last drew it, [x, y,
    // wide, high], for the editor's mark of the reading being changed
    // (Lib.Mark); null where it is not drawn (standby)
    function slotRoom(slot as Number) as Array<Number>? {
        var room = null;
        for (var i = 0; slot >= 1 && slot <= SLOTS && i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] == slot - 1 || (room == null && t[0] == TIME + slot - 1)) {
                room = [t[1] - t[3], t[2] - t[4], 2 * t[3], 2 * t[4]] as Array<Number>;
            }
        }
        return room;
    }

    // Whether (x, y) is on the time, where a hold steps to the next look
    function timeAt(x as Number, y as Number) as Boolean {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] >= TIME && (x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
                return true;
            }
        }
        return false;
    }

    // The complication a press and hold at (x, y) opens: a glass's or the
    // foot's reading (the weather for the temperature), or the calendar
    // from the date
    function targetAt(x as Number, y as Number) as Complications.Id? {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] < TIME && (x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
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
    }

    private function makeFonts() as Void {
        var face = Lib.Ink.resolve(FACES[_style]);   // the nearest face a watch without this one has
        _face = face;                                 // and measured with the same face as drawn (Lib.Ink.resolve)
        _em = Lib.Ink.em(face, _w * DIGITS);
        _aodEm = Lib.Ink.em(face, _w * AOD_DIGITS);
        _timeFont = Lib.Ink.font(face, _em, Graphics.FONT_NUMBER_HOT);
        _aodTimeFont = Lib.Ink.font(face, _aodEm, Graphics.FONT_NUMBER_MEDIUM);
        var g = Lib.Size.grow(_w);
        var value = _big ? BIG_VALUE_EM : VALUE_EM;
        var fonts = [] as Array<FontType>;
        var ems = [] as Array<Float>;
        var sizes = [] as Array<Number>;
        var tiers = [] as Array<Number>;
        words(fonts, ems, sizes, tiers, value, VALUE_MOST, g, Graphics.FONT_SMALL);
        var units = [] as Array<FontType>;
        for (var k = 0; k < tiers.size(); k++) {
            units.add(tierFont(tiers[k], value * UNIT * EM_HEIGHT, VALUE_MOST * UNIT * EM_HEIGHT, Graphics.FONT_XTINY));
        }
        _valueFonts = fonts;
        _valueEms = ems;
        _unitFonts = units;
        // the count's own: two sizes under the reading's plain one, at the
        // second of which a count with its minutes named is a little
        // narrower than the four characters it was
        _countFonts = [] as Array<FontType>;
        _countEms = [] as Array<Float>;
        for (var k = 0; k < COUNT_SIZES.size(); k++) {
            var em = value * COUNT_SIZES[k];
            _countFonts.add(Lib.Fmt.standbyFont(WORD_FACE, _w, em * EM_HEIGHT, Graphics.FONT_XTINY));
            _countEms.add(em);
        }
        // standby's: the plain fraction, ungrown (its share of lit pixels);
        // the unit the awake one of that size where there is one
        _aodValueFont = Lib.Fmt.standbyFont(WORD_FACE, _w, AOD_VALUE_EM * EM_HEIGHT, Graphics.FONT_TINY);
        var last = tiers.size() - 1;
        _aodUnitFont = (tiers[last] == PLAIN) ? units[last]
                       : standby(value * UNIT, VALUE_MOST * UNIT, g, units[0], Graphics.FONT_XTINY);
        var date = _big ? BIG_DATE_EM : DATE_EM;
        fonts = [] as Array<FontType>;
        ems = [] as Array<Float>;
        sizes = [] as Array<Number>;
        tiers = [] as Array<Number>;
        var plain = words(fonts, ems, sizes, tiers, date, DATE_MOST, g, Graphics.FONT_XTINY);
        var aodFonts = [(plain >= 0) ? fonts[plain] : Lib.Fmt.standbyFont(WORD_FACE, _w, date * EM_HEIGHT, Graphics.FONT_XTINY)]
                       as Array<FontType>;
        var aodEms = [date] as Array<Float>;
        var aodAt = [plain] as Array<Number>;
        var edge = plain != 0;                   // the look's grown is not its plain fraction
        if (_big) {
            plain = words(fonts, ems, sizes, tiers, DATE_EM, DATE_MOST, g, Graphics.FONT_XTINY);
            aodFonts.add((plain >= 0) ? fonts[plain] : Lib.Fmt.standbyFont(WORD_FACE, _w, DATE_EM * EM_HEIGHT, Graphics.FONT_XTINY));
            aodEms.add(DATE_EM);
            aodAt.add(plain);
        }
        _dateFonts = fonts;
        _dateEms = ems;
        _dateEdge = edge;
        _aodDateFonts = aodFonts;
        _aodDateEms = aodEms;
        _aodDateAt = aodAt;
        _refit = true;
        _dateText = null;
        _footText = null;
    }

    // A word's fonts at `em` (Roboto Condensed's em, a fraction of the
    // screen), largest first, added to `fonts` with their ems to `ems`,
    // their pixel sizes to `sizes` and their tiers to `tiers`: grown for
    // the wrist by `g` (Lib.Size.grow) to no more than `most`, the fēnix
    // 8's pixels, and the plain fraction, each only where it is smaller than
    // the last one there (on the fēnix 8 the three are one). Returns the
    // index of the plain fraction's font, or -1 where it was not added (a
    // wearer who asked for smaller text, a larger look's size before it).
    private function words(fonts as Array<FontType>, ems as Array<Float>, sizes as Array<Number>, tiers as Array<Number>,
                           em as Float, most as Float, g as Float, fallback as FontType) as Number {
        var frac = em * EM_HEIGHT;
        var room = most * EM_HEIGHT;
        var e = em * g;
        var px = [Lib.Size.wordSize(_w, frac, room, g), Lib.Size.floorSize(_w, frac), (_w * frac).toNumber()] as Array<Number>;
        var at = [(e > most) ? most : e, (_w < 454) ? em * 454.0 / _w : em, em] as Array<Float>;
        var first = sizes.size();
        for (var t = 0; t < 3; t++) {                   // GROWN, FLOOR, PLAIN
            var n = sizes.size();
            if (n > 0 && px[t] >= sizes[n - 1]) {
                continue;
            }
            fonts.add(tierFont(t, frac, room, fallback));
            ems.add(at[t]);
            sizes.add(px[t]);
            tiers.add(t);
        }
        for (var k = first; k < sizes.size(); k++) {
            if (sizes[k] == px[PLAIN]) {
                return k;
            }
        }
        return -1;
    }

    // A word's font in Roboto Condensed (or the nearest the watch has),
    // `frac` of the screen, at the tier `t`
    private function tierFont(t as Number, frac as Float, room as Float, fallback as FontType) as FontType {
        if (t == GROWN) {
            return Lib.Fmt.wordFont(WORD_FACE, _w, frac, room, fallback);
        }
        if (t == FLOOR) {
            return Lib.Fmt.wordFloor(WORD_FACE, _w, frac, room, fallback);
        }
        return Lib.Fmt.standbyFont(WORD_FACE, _w, frac, fallback);   // the plain fraction, as before
    }

    // Standby's font for a word at `em`: the plain fraction, ungrown (the
    // share of lit pixels its preview counted), or `awake`, that word's font
    // for the wrist, where they are the same size (the fēnix 8), so that no
    // second font is made there
    private function standby(em as Float, most as Float, g as Float, awake as FontType, fallback as FontType) as FontType {
        var frac = em * EM_HEIGHT;
        if ((_w * frac).toNumber() == Lib.Size.wordSize(_w, frac, most * EM_HEIGHT, g)) {
            return awake;
        }
        return Lib.Fmt.standbyFont(WORD_FACE, _w, frac, fallback);
    }

    // ------------------------------------------------------------ state

    function refresh() as Void {
        var clock = System.getClockTime();
        if (clock.min == _minute) {
            return;
        }
        _minute = clock.min;
        var hour = clock.hour;
        var settings = Lib.Device.settings();
        if (!settings.is24Hour) {
            hour = hour % 12;
            hour = (hour == 0) ? 12 : hour;
        }
        _hours = settings.is24Hour ? hour.format("%02d") : hour.toString();
        _minutes = clock.min.format("%02d");
        var info = Time.Gregorian.info(Time.now(), Time.FORMAT_LONG);
        _date = (info.day_of_week + " " + info.day).toUpper();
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
        _refit = true;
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
        _date = "SATURDAY 31";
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
        _refit = true;
    }

    // Each glass's count to the sun as last fitted awake, null where its
    // reading is none (countFit; the tests')
    function countFits() as Array<Array?> {
        return _countFits;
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
    // (Lib.Device.woke: 27 ms a call on the fēnix 8, 170 to 190 after a
    // pause), but in the first frame after them (onUpdate)
    function onExitSleep() as Void {
        Lib.Device.woke();
        _wokeAt = System.getTimer();
        _awake = true;
        _log.wake();
        _minute = -1;
        WatchUi.requestUpdate();
    }

    // ------------------------------------------------------------ drawing

    function onUpdate(dc as Dc) as Void {
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _day) {
            reloadSettings();                  // past midnight: the new day's look
        }
        var started = System.getTimer();
        var woke = _wokeAt;
        if (woke != null && _awake && (started - woke >= Lib.Device.WAKE || started < woke)) {
            _wokeAt = null;                        // past a wake's first frames: the readings
            _minute = -1;                          // again, the watch's settings asked afresh
        }
        refresh();
        _log.part = System.getTimer() - started;   // the readings: the face's costly part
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
        } else {
            draw(dc, 0, 0, false);
            _log.frame(started, true);
        }
    }

    // Awake (thin false) or standby (thin true), shifted by (ox, oy)
    private function draw(dc as Dc, ox as Number, oy as Number, thin as Boolean) as Void {
        var w = _w;
        var h = dc.getHeight();
        var dim = _night ? NIGHT : 1.0;
        var data = Lib.Config.scale(_data, dim);
        var accent = Lib.Config.scale(_accent, dim);
        var face = _face;
        var em = thin ? _aodEm : _em;
        var font = thin ? _aodTimeFont : _timeFont;
        var digits = Lib.Ink.height(face, em);
        var gap = h * ROW_GAP;
        var right = w * INK_RIGHT + ox;
        var mids = [h * MID - digits / 2 - gap / 2 + oy, h * MID + digits / 2 + gap / 2 + oy] as Array<Float>;
        var texts = [_hours, _minutes] as Array<String>;
        var colors = [data, accent] as Array<Number>;
        var quiet = Lib.Config.scale(data, Lib.Config.quiet(_look));
        for (var row = 0; row < 2; row++) {
            var text = texts[row];
            var color = colors[row];
            var x = right + Lib.Ink.right(face, text, em) - dc.getTextWidthInPixels(text, font);
            var y = Lib.Ink.top(face, font, mids[row], em);
            var bottom = mids[row] + digits / 2;
            var reading = (row < _readings.size()) ? _readings[row] : null;
            var frac = (reading != null) ? reading[2] : null;
            var gauge = frac != null;            // a reading with no range fills its glass, unmarked
            var level = bottom - digits * ((frac == null || frac >= FULL) ? 1.0 : frac);
            var ink = dc.getTextWidthInPixels(text, font) - Lib.Ink.left(face, text, em) - Lib.Ink.right(face, text, em);
            if (thin) {
                outline(dc, x, y, font, text, Lib.Config.scale(color, 0.8), 1, Graphics.COLOR_BLACK);
                // the waterline across the glass
                dc.setClip(0, level.toNumber() - 1, w, 3);
                dc.setColor(Lib.Config.scale(color, 0.8), Graphics.COLOR_TRANSPARENT);
                dc.drawText(x, y, font, text, Graphics.TEXT_JUSTIFY_LEFT);
                dc.clearClip();
            } else {
                // the empty part an outline, the filled part the same strokes
                // filled in (no black between them for the fill's edge to show)
                var line = (_style == RAJDHANI || w < 440) ? 2 : 3;
                var cut = level.toNumber();
                dc.setClip(0, 0, w, cut);
                outline(dc, x, y, font, text, color, line, Graphics.COLOR_BLACK);
                dc.setClip(0, cut, w, h - cut);
                outline(dc, x, y, font, text, color, line, color);
                dc.clearClip();
                _targets.add([TIME + row, (right - ink / 2).toNumber(), mids[row].toNumber(), (ink / 2).toNumber(), (digits / 2).toNumber()]);
            }
            if (reading != null) {
                // keep the number inside its glass's band, clear of the other one;
                // with no range it sits at the glass's middle
                var at = gauge ? level : mids[row];
                var room = w * 0.024;
                at = (at < mids[row] - digits / 2 + room) ? mids[row] - digits / 2 + room : at;
                at = (at > bottom - room) ? bottom - room : at;
                drawWaterline(dc, row, right + w * MARK_GAP, at, gauge, reading, _kinds[row], color, quiet, thin);
            }
        }
        // the date and the foot in the data colour, a little quieter: the accent is the minutes'
        var dateColor = Lib.Config.scale(data, thin ? AOD_DATE : (_big ? 1.0 : DATE));
        var date = (!thin && Lib.Look.shown()) ? Lib.Look.title(_look, Lib.Config.NAMES) : _date;
        var step = 0;
        if (thin) {
            step = lineFont(dc, h * DATE_Y, date, false, true);
        } else {
            if (_dateText == null || !date.equals(_dateText)) {     // fitted when it changes, not each frame
                _dateStep = lineFont(dc, h * DATE_Y, date, false, false);
                _dateText = date;
            }
            step = _dateStep;
        }
        var dateWidth = spaced(dc, w * AXIS + ox, h * DATE_Y + oy, (thin ? _aodDateFonts : _dateFonts)[step], date, dateColor);
        if (_alarms > 0) {
            Lib.Icons.bell(dc, w * AXIS + ox + dateWidth / 2 + w * BELL_GAP, h * DATE_Y + oy, w * 0.036, dateColor);
        }
        if (!thin) {
            _targets.add([SLOTS, (w * AXIS).toNumber(), (h * DATE_Y).toNumber(), (dateWidth / 2).toNumber(), (w * 0.04).toNumber()]);
            if (_readings.size() > 2) {
                drawFoot(dc, w * AXIS, h * FOOT_Y, _readings[2], _kinds[2], dateColor);
            }
            _refit = false;
        }
    }

    // A glass's reading: a small triangle pointing at the glass from its
    // waterline (kept inside the glass's band, `at`; left out when the
    // reading has no range), then the number and its icon
    private function drawWaterline(dc as Dc, row as Number, x as Float, at as Float, gauge as Boolean,
                                   reading as Lib.Slots.Reading, kind as Number, color as Number, quiet as Number,
                                   thin as Boolean) as Void {
        var w = _w;
        var c = thin ? Lib.Config.scale(color, 0.55) : color;
        if (gauge) {
            dc.setColor(Lib.Config.scale(c, 0.7), Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[x, at], [x + w * MARK_W, at - w * MARK_H / 2], [x + w * MARK_W, at + w * MARK_H / 2]]
                           as Array<Graphics.Point2D>);
        }
        var vx = x + w * VALUE_X;
        var k = 0;                                // awake, the value's font as fitted to its line
        var counted = isCount(reading[0]);
        if (!thin) {
            if (_refit) {
                _steps[row] = counted ? 0 : valueFont(dc, vx, at, reading);
                _countFits[row] = counted ? countFit(dc, vx, at, reading[0], false) : null;
            }
            k = _steps[row];
        }
        var font = thin ? _aodValueFont : _valueFonts[k];
        var unit = thin ? _aodUnitFont : _unitFonts[k];
        var em = thin ? AOD_VALUE_EM : _valueEms[k];
        var text = reading[0];
        var fit = !counted ? null : (thin ? countFit(dc, vx, at, text, true) : _countFits[row]);
        if (fit != null) {
            font = fit[0] as FontType;
            em = fit[1] as Float;
            text = fit[2] as String;
        }
        // the digits' ink top in the face drawn: Roboto Condensed, or what the watch has in its place (a different height per em, so a different em for the same :size)
        var res = Lib.Ink.resolve(Lib.Ink.CONDENSED_BOLD);
        var top = at - Graphics.getFontAscent(font) + Lib.Ink.TOP[res] * w * em
                  * Lib.Ink.HEIGHT[Lib.Ink.CONDENSED_BOLD] / Lib.Ink.HEIGHT[res] / 2000.0;
        dc.setColor(c, Graphics.COLOR_TRANSPARENT);
        dc.drawText(vx, top, font, text, Graphics.TEXT_JUSTIFY_LEFT);
        var end = vx + dc.getTextWidthInPixels(text, font);
        if (!reading[1].equals("")) {
            dc.drawText(end + 1, top + Graphics.getFontAscent(font) - Graphics.getFontAscent(unit), unit, reading[1],
                        Graphics.TEXT_JUSTIFY_LEFT);
            end += dc.getTextWidthInPixels(reading[1], unit) + 1;
        }
        var label = reading[3];
        var s = w * (_big ? BIG_ICON : ICON) * (thin ? 0.85 : 1.0);
        var ic = thin ? Lib.Config.scale(quiet, 0.7) : quiet;
        if (label != null) {
            dc.setColor(ic, Graphics.COLOR_TRANSPARENT);
            dc.drawText(end + w * 0.012, at, unit, label, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        } else {
            Lib.Icons.draw(dc, kind, end + w * 0.012 + s / 2, at, s, ic, _night, reading[4], Lib.Daily.watchBattery());
        }
        if (!thin) {
            _targets.add([row, (x + w * 0.09).toNumber(), at.toNumber(), (w * 0.09).toNumber(), (w * 0.035).toNumber()]);
        }
    }

    // A count to the sun with its hours, "4h44m" or "10h07m" (Lib.Sun.left)
    private function isCount(text as String) as Boolean {
        var n = text.length();
        var h = text.find("h");
        return (n == 5 || n == 6) && h != null && h == n - 4 && "m".equals(text.substring(n - 1, n));
    }

    // A glass's count to the sun, [its font, its em, as it is written, where
    // it ends with its icon, the most it may, where four characters ended]:
    // the first of the reading's sizes, then of its own under them, at which
    // it ends inside the round screen as valueFont has a reading end; a
    // count of ten hours and more that has none is its hours alone ("10h",
    // never its minutes unnamed) at the first size that has; and where
    // nothing has, at its smallest, where a count under ten hours ends no
    // further out than the four characters it was did.
    private function countFit(dc as Dc, vx as Float, at as Float, text as String, thin as Boolean) as Array {
        var w = _w;
        var h = dc.getHeight();
        var fonts = [] as Array<FontType>;
        var ems = [] as Array<Float>;
        if (thin) {
            fonts.add(_aodValueFont);
            ems.add(AOD_VALUE_EM);
        } else {
            fonts.addAll(_valueFonts);
            ems.addAll(_valueEms);
        }
        var least = ems[ems.size() - 1];
        for (var k = 0; k < _countFonts.size(); k++) {
            if (_countEms[k] < least) {
                fonts.add(_countFonts[k]);
                ems.add(_countEms[k]);
            }
        }
        var after = w * 0.012 + w * (_big ? BIG_ICON : ICON) * (thin ? 0.85 : 1.0);
        var was = vx + dc.getTextWidthInPixels("0h00", thin ? _aodValueFont : _valueFonts[_valueFonts.size() - 1]) + after;
        var cut = text.find("h");
        var tries = [text] as Array<String>;
        if (text.length() > 5 && cut != null) {
            tries.add(text.substring(0, cut + 1) as String);
        }
        var n = fonts.size();
        var right = 0.0;
        var end = 0.0;
        for (var t = 0; t < tries.size(); t++) {
            for (var k = 0; k < n; k++) {
                var half = w * ems[k] * CAPS / 2;
                var edge = (at < h / 2) ? at - half : at + half;
                right = w / 2 + Lib.Size.chord(w, h, edge.toNumber(), EDGE) / 2.0;
                end = vx + dc.getTextWidthInPixels(tries[t], fonts[k]) + after;
                if (end <= right) {
                    return [fonts[k], ems[k], tries[t], end, right, was];
                }
            }
        }
        return [fonts[n - 1], ems[n - 1], tries[tries.size() - 1], end, right, was];
    }

    // A glass's reading's font, an index into _valueFonts: the first whose
    // line (the value from vx, its unit, and its icon or its app's label)
    // ends inside the round screen at its edge nearer the rim, EDGE clear of
    // it (grown, the fēnix 8's pixels, the size it had before), else the
    // last, as it was before: never shorter, its unit kept. No measuring
    // where there is only the one (the fēnix 8).
    private function valueFont(dc as Dc, vx as Float, at as Float, reading as Lib.Slots.Reading) as Number {
        var last = _valueFonts.size() - 1;
        var w = _w;
        var h = dc.getHeight();
        var label = reading[3];
        for (var k = 0; k < last; k++) {
            var half = w * _valueEms[k] * CAPS / 2;
            var edge = (at < h / 2) ? at - half : at + half;
            var right = w / 2 + Lib.Size.chord(w, h, edge.toNumber(), EDGE) / 2;
            var unit = _unitFonts[k];
            var end = vx + dc.getTextWidthInPixels(reading[0], _valueFonts[k]) + w * 0.012
                      + ((label != null) ? dc.getTextWidthInPixels(label, unit) : w * (_big ? BIG_ICON : ICON));
            if (!reading[1].equals("")) {
                end += dc.getTextWidthInPixels(reading[1], unit) + 1;
            }
            if (end <= right) {
                return k;
            }
        }
        return last;
    }

    // The third reading in spaced capitals with its word: "81% BATTERY",
    // "72 BPM", another app's label before its value; the sun alone has an
    // icon, a small rising or setting sun before the count ("4h44m"), never
    // the word (the owner, 2026-11-29)
    private function drawFoot(dc as Dc, cx as Float, y as Float, reading as Lib.Slots.Reading, kind as Number,
                              color as Number) as Void {
        var w = _w;
        var value = reading[0] + reading[1];
        var word = Lib.Slots.word(kind, reading, false);
        var text = value;
        if (kind == Lib.Slots.OTHER || kind == Lib.Slots.VO2) {
            text = word.equals("") ? value : word + " " + value;
        } else if (!word.equals("")) {
            text = value + " " + word;
        }
        var sun = kind == Lib.Slots.SUN;
        if (_footText == null || !text.equals(_footText)) {    // fitted when it changes, not each frame
            _footStep = lineFont(dc, y, text, sun, false);
            _footText = text;
        }
        var face = _dateFonts[_footStep];
        var s = w * _dateEms[_footStep] * FOOT_SUN;            // the icon in the foot's em, as its words are
        var room = sun ? s * 1.04 + w * FOOT_SUN_GAP : 0.0;   // the icon's horizon, end to end, and the gap after it
        var width = spacedWidth(dc, face, text);
        if (sun) {
            var left = cx - (room + width) / 2;
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            Lib.Icons.sun(dc, left + s * 0.52, y, s, reading[4] > 0);
            spaced(dc, left + room + width / 2, y, face, text, color);
            width += room;
        } else {
            spaced(dc, cx, y, face, text, color);
        }
        _targets.add([2, cx.toNumber(), y.toNumber(), (width / 2 + w * 0.02).toNumber(), (w * 0.035).toNumber()]);
    }

    // The bedside clock: the outlined time alone in ember red, a bell while
    // an alarm is set
    private function drawBedside(dc as Dc, ox as Number, oy as Number) as Void {
        var w = _w;
        var h = dc.getHeight();
        var face = _face;
        var digits = Lib.Ink.height(face, _aodEm);
        var gap = h * ROW_GAP;
        var right = w * INK_RIGHT + ox;
        var mids = [h * MID - digits / 2 - gap / 2 + oy, h * MID + digits / 2 + gap / 2 + oy] as Array<Float>;
        var texts = [_hours, _minutes] as Array<String>;
        for (var row = 0; row < 2; row++) {
            var text = texts[row];
            var x = right + Lib.Ink.right(face, text, _aodEm) - dc.getTextWidthInPixels(text, _aodTimeFont);
            outline(dc, x, Lib.Ink.top(face, _aodTimeFont, mids[row], _aodEm), _aodTimeFont, text, Lib.Config.BEDSIDE, 1,
                    Graphics.COLOR_BLACK);
        }
        if (_alarms > 0) {
            Lib.Icons.bell(dc, w * AXIS + ox, h * DATE_Y + oy, w * 0.036, Lib.Config.BEDSIDE);
        }
    }

    // The date's or the foot's font at height y (the line's middle), an index
    // into _dateFonts (_aodDateFonts in standby, thin): the first whose line
    // (and, for the sun, its icon in that font's em) keeps EDGE inside the
    // round screen's edge on the left (the line is centred on the glasses'
    // axis, left of the screen's centre: "HI-VIS ORANGE" lost its H, the
    // story captures of 2026-12-09), else the last, as it was before. Awake
    // where words are grown (_dateEdge: a smaller screen, a larger text
    // size) each font is measured at the line's edge nearer the rim, the
    // capitals' corner the rim cuts first, and steps down from grown to the
    // fēnix 8's pixels to the size it had before ("WEDNESDAY 30" on the
    // Forerunner 265S), never past it: the size standby's fonts pick, which
    // is the old way (a larger look's "SATURDAY 31" stays at its own size
    // on the 390 and 360 px watches, as it was, not the usual size).
    // Elsewhere (the fēnix 8, standby) at its middle, as before, where a
    // larger look's line steps down to the usual size this way and the
    // usual look's never does. No measuring where there is only the one.
    private function lineFont(dc as Dc, y as Float, text as String, sun as Boolean, thin as Boolean) as Number {
        var fonts = thin ? _aodDateFonts : _dateFonts;
        var ems = thin ? _aodDateEms : _dateEms;
        var last = fonts.size() - 1;
        var edge = !thin && _dateEdge;
        if (edge) {
            var was = _aodDateAt[lineFont(dc, y, text, sun, true)];
            last = (was >= 0) ? was : last;
        }
        var r = _w / 2.0;
        var lift = (y < r) ? -1.0 : 1.0;
        for (var i = 0; i < last; i++) {
            var em = ems[i];
            var d = r - (edge ? y + lift * _w * em * CAPS / 2 : y);
            var room = Math.sqrt(r * r - d * d) - (r - _w * AXIS) - _w * EDGE;
            var extra = sun ? _w * em * FOOT_SUN * 1.04 + _w * FOOT_SUN_GAP : 0.0;
            if ((spacedWidth(dc, fonts[i], text) + extra) / 2 <= room) {
                return i;
            }
        }
        return last;
    }

    // Text in capitals with letter spacing, centred on (cx, y); returns its width
    private function spaced(dc as Dc, cx as Float, y as Float, font as FontType, text as String, color as Number) as Float {
        var width = spacedWidth(dc, font, text);
        var x = cx - width / 2;
        var track = _w * TRACK;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var chars = text.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            var ch = chars[i].toString();
            dc.drawText(x, y, font, ch, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            x += dc.getTextWidthInPixels(ch, font) + track;
        }
        return width;
    }

    private function spacedWidth(dc as Dc, font as FontType, text as String) as Float {
        var n = text.length();
        return dc.getTextWidthInPixels(text, font) + _w * TRACK * ((n > 1) ? n - 1 : 0);
    }

    // `text` as an outline `line` px wide: the text drawn round its own
    // position in the colour, then in `inside` (black, or the colour for a
    // filled glass) over the middle
    private function outline(dc as Dc, x as Float, y as Float, font as FontType, text as String, color as Number,
                             line as Number, inside as Number) as Void {
        var left = Graphics.TEXT_JUSTIFY_LEFT;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x - line, y, font, text, left);
        dc.drawText(x + line, y, font, text, left);
        dc.drawText(x, y - line, font, text, left);
        dc.drawText(x, y + line, font, text, left);
        if (line > 1) {
            var d = (line * 0.7).toNumber();
            dc.drawText(x - d, y - d, font, text, left);
            dc.drawText(x + d, y - d, font, text, left);
            dc.drawText(x - d, y + d, font, text, left);
            dc.drawText(x + d, y + d, font, text, left);
        }
        dc.setColor(inside, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, text, left);
    }
}
