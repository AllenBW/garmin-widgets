import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.UserProfile;
import Toybox.WatchUi;

// Overlap: the hours as landscape, the minutes as the subject. The hours
// are enormous and quiet (the data colour at under a third of its
// brightness, warmed by a little of the accent), high and left of centre
// so the bezel crops both digits; the minutes stand bright in the accent,
// low right, in front of them, the hours knocked out round them. Low
// left, the date in spaced capitals and two readings under it (the next
// sunrise or sunset and the weather's temperature by default).
// Nothing else. The hours always have two digits (12-hour time too):
// they are the backdrop, and a lone 9's tail would read as a minus.
//
// Everything is set in the watch face editor or the phone app's settings
// (Lib.Config): the typeface, the accent (any colour), the data colour,
// the two readings (any complication), and the bedside clock. After
// sunset the minutes and the text soften; the hours stay as they are.
// Holding the time steps through the looks (Lib.Look): those settings,
// high visibility and low light (the first reading alone, it and the date
// larger), and the day's persona; the date shows the look's name for a
// moment.
//
// Standby (always-on): the same composition in thin outlines, the
// knock-out kept, the date dim, no readings, shifted each minute; about 7 % of the
// screen lit (designs/preview_overlap.py). During the watch's sleep
// hours, a bedside clock: the outlines alone in a dim ember red, and a
// bell while an alarm is set.
class OverlapView extends WatchUi.WatchFace {

    // The layout, as fractions of the screen: the same numbers as
    // designs/preview_overlap.py
    private const HOURS_DIGITS = 0.70;           // the hours' digit height
    private const HOURS_X = 0.47;                // the hours' ink centre
    private const HOURS_Y = 0.40;
    private const MINUTES_DIGITS = 0.26;
    private const MINUTES_RIGHT = 0.857;         // the minutes' ink right edge
    private const MINUTES_Y = 0.700;
    private const GAP = 0.016;                   // the hours knocked out this far above and left of the minutes' ink
    private const WINDOW = 0.458;                // and from here rightward at most, so no hour leaves a sliver
                                                 // (designs/preview_overlap.py --check)
    private const HOURS_DATA = 0.30;             // the hours: this much of the data colour
    private const HOURS_ACCENT = 0.12;           // plus this much of the accent
    private const AOD_HOURS = 0.45;              // their outline's share of the data colour, in standby
    private const AOD_MINUTES = 0.85;
    private const LEFT = 0.180;                  // the date's and the readings' left edge
    private const DATE_Y = 0.790;
    private const DATE_EM = 0.050;
    private const TRACK = 0.008;                 // the date's letter spacing
    private const BELL_X = 0.150;                // the alarm bell's centre, left of the date
    private const BELL = 0.030;
    private const READING_Y = 0.855;
    private const READING_EM = 0.046;
    private const SMALL_EM = 0.040;              // the readings when they still don't fit
    // In high visibility and low light: the first reading alone, larger,
    // the date larger, the hours a little brighter
    private const BIG_READING_EM = 0.072;
    private const BIG_SMALL_EM = 0.066;
    private const BIG_DATE_EM = 0.068;
    private const BIG_ICON = 0.058;
    private const BIG_HOURS_DATA = 0.42;
    private const READING_DIM = 0.92;            // the readings' share of the data colour
    private const READING_RIGHT = 0.500;         // the readings never run past this,
    private const BIG_READING_RIGHT = 0.560;
    private const READING_CLEAR = 0.020;         // nor closer than this to the minutes' ink
    private const ICON = 0.036;
    private const ICON_GAP = 0.010;              // from an icon to its value
    private const READING_GAP = 0.024;           // between the two readings (the sun and the temperature fit with icons)
    // The count to the sun names its minutes ("4h44m"), a character more
    // than any other value: where the reading beside it would have no room
    // at the readings' smallest size, the count alone is a size under it,
    // its icon this near it
    private const COUNT_EM = 0.035;
    private const COUNT_GAP = 0.006;
    // and where that is still a pixel too wide (the Venu 4 41 mm at :44, two
    // thirds of one), the two stand this near each other: the last fit
    // before the reading beside the count goes
    private const NEAR_GAP = 0.016;
    private const EM_HEIGHT = 1.173;             // Roboto Condensed's height per em (Lib.Ink.HEIGHT)
    private const WORD_FACE = "RobotoCondensedBold";   // the words' face, or the nearest the watch has (Lib.Fmt.faces)
    // The most the date's and the readings' ems grow to on a smaller screen
    // (Lib.Size), or their own where larger: the two lines are 0.065 of the
    // screen apart, and at this keep 0.014 between their ink, as the high
    // visibility look does on the fēnix 8
    private const LINE_MOST = 0.070;
    private const NIGHT = 0.85;                  // the colours after sunset (not the hours)

    enum Style { BIONIC, CONDENSED, RAJDHANI }
    // A word's sizes, in the order a line that runs out of room tries them:
    // grown for the wrist, the fēnix 8's pixels, the plain fraction (the
    // size it had before words were sized for the wrist)
    enum Tier { GROWN, FLOOR, PLAIN }
    private const FACES = [Lib.Ink.BIONIC_BOLD, Lib.Ink.CONDENSED_BOLD, Lib.Ink.BIONIC_MEDIUM] as Array<Number>;
    // How much higher the knock-out's top sits (thousandths of the width)
    // for the hours' second digit, 0 to 9, per style: a 3's or 5's lower
    // stroke would otherwise be cut into a loose dash, and a 0 into an
    // arch that reads "n" (designs/preview_overlap.py --check)
    private const RAISE = [
        [20, 0, 0, 37, 0, 30, 0, 0, 0, 0] as Array<Number>,
        [20, 0, 0, 4, 0, 6, 0, 0, 0, 0] as Array<Number>,
        [20, 0, 0, 25, 0, 18, 0, 0, 0, 0] as Array<Number>
    ] as Array<Array<Number>>;
    // The top-left corner kept clear of the hours (x then y, thousandths of
    // the width) for their first digit, 0 to 2, per style: Bionic's 2
    // leaves its top terminal cut loose by the bezel
    private const CORNER = [
        [0, 0, 0, 0, 92, 295] as Array<Number>,
        [0, 0, 0, 0, 0, 0] as Array<Number>,
        [0, 0, 0, 0, 0, 0] as Array<Number>
    ] as Array<Array<Number>>;
    private const DEFAULTS = [
        Complications.COMPLICATION_TYPE_SUNRISE, Complications.COMPLICATION_TYPE_CURRENT_WEATHER
    ] as Array<Complications.Type>;
    const SLOTS = 2;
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
    private var _readingEm as Float = READING_EM;
    private var _smallEm as Float = SMALL_EM;
    private var _icon as Float = ICON;

    // Fonts
    private var _w as Number = 454;
    private var _hoursEm as Float = 0.0;
    private var _face as Number = Lib.Ink.BIONIC_BOLD;   // the time's face as drawn: the style's, or the nearest the watch has
    private var _minutesEm as Float = 0.0;
    private var _hoursFont as FontType = Graphics.FONT_NUMBER_HOT;
    private var _minutesFont as FontType = Graphics.FONT_NUMBER_HOT;
    private var _widest as Float = 0.0;          // the ink of the widest minutes in it (widestMinutes); 0: not measured
    // Words are sized for the wrist (Lib.Fmt.wordFont: larger on a smaller
    // screen, and for a wearer who asked for larger text), and a line that
    // runs out of room steps down to the fēnix 8's pixels (wordFloor), then
    // to the size the face drew before words were sized for the wrist (the
    // plain fraction): the first that fits; one font where they are the
    // same (the fēnix 8)
    private var _dateFonts as Array<FontType> = [Graphics.FONT_XTINY] as Array<FontType>;
    private var _aodDateFont as FontType = Graphics.FONT_XTINY;    // standby's, ungrown
    // The readings' fonts: the reading's sizes, largest first, then the
    // smaller one's, with their ems (fractions of the screen), another
    // app's short label's font (3 characters or fewer) and the unit's (and
    // a longer label's) at each
    private var _valueFonts as Array<FontType> = [Graphics.FONT_XTINY] as Array<FontType>;
    private var _valueEms as Array<Float> = [READING_EM] as Array<Float>;
    private var _labelFonts as Array<FontType> = [Graphics.FONT_XTINY] as Array<FontType>;
    private var _unitFonts as Array<FontType> = [Graphics.FONT_XTINY] as Array<FontType>;
    // The readings' fits, tried in turn until one fits: [all the readings
    // (1) or the first alone (0), with their units (1) or not (0), the font
    // (an index into _valueFonts), a count to the sun's font (the same, or
    // its own, a size under)]
    private var _fits as Array<Array<Number>> = [[0, 0, 0, 0] as Array<Number>] as Array<Array<Number>>;
    // The date's font (an index into _dateFonts) and the readings' fit
    // (an index into _fits), fitted when what they show changes
    private var _refit as Boolean = true;
    private var _dateText as String? = null;
    private var _dateStep as Number = 0;
    private var _fit as Number = 0;
    private var _rowEnd as Float = 0.0;          // where the readings last drawn end, and their cap
    private var _rowCap as Float = 0.0;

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

    // Press targets, [slot (0-based, SLOTS for the date), x, y, half width, half height]
    private var _targets as Array<Array<Number>> = [] as Array<Array<Number>>;

    // How quickly the face lights, for the watch's log
    private var _log as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _log = new Lib.Timing.Log("Overlap");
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
        _readingEm = big ? BIG_READING_EM : READING_EM;
        _smallEm = big ? BIG_SMALL_EM : SMALL_EM;
        _icon = big ? BIG_ICON : ICON;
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
        if (restyled && _hoursEm > 0) {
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

    // The reading slot (1 or 2) at (x, y), for the editor's taps, or null
    function slotAt(x as Number, y as Number) as Number? {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] < SLOTS && (x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
                return t[0] + 1;
            }
        }
        return null;
    }

    // The room of reading `slot` (1 to 2) as the face last drew it, [x, y,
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

    // Whether (x, y) is on the time, where a hold steps to the next look:
    // anywhere awake but the date and the readings, the time being most of
    // the face
    function timeAt(x as Number, y as Number) as Boolean {
        return _targets.size() > 0 && slotAt(x, y) == null && targetAt(x, y) == null;
    }

    // The complication a press and hold at (x, y) opens: a reading's (the
    // weather for the temperature), or the calendar from the date
    function targetAt(x as Number, y as Number) as Complications.Id? {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if ((x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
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
        _hoursEm = Lib.Ink.em(face, _w * HOURS_DIGITS);
        _minutesEm = Lib.Ink.em(face, _w * MINUTES_DIGITS);
        _hoursFont = Lib.Ink.font(face, _hoursEm, Graphics.FONT_NUMBER_HOT);
        _minutesFont = Lib.Ink.font(face, _minutesEm, Graphics.FONT_NUMBER_HOT);
        _widest = 0.0;
        var g = Lib.Size.grow(_w);
        var date = _big ? BIG_DATE_EM : DATE_EM;
        var fonts = [] as Array<FontType>;
        var ems = [] as Array<Float>;
        var sizes = [] as Array<Number>;
        var tiers = [] as Array<Number>;
        var plain = words(fonts, ems, sizes, tiers, date, (date > LINE_MOST) ? date : LINE_MOST, g, 0);
        _dateFonts = fonts;
        // standby's: the plain fraction, ungrown (the share of lit pixels its
        // preview counted); the awake one of that size where there is one,
        // so that no second font is made
        _aodDateFont = (plain >= 0) ? fonts[plain] : Lib.Fmt.standbyFont(WORD_FACE, _w, date * EM_HEIGHT, Graphics.FONT_XTINY);
        // the readings: the reading's sizes, then the smaller one's
        fonts = [] as Array<FontType>;
        ems = [] as Array<Float>;
        sizes = [] as Array<Number>;
        tiers = [] as Array<Number>;
        var most = (_readingEm > LINE_MOST) ? _readingEm : LINE_MOST;
        words(fonts, ems, sizes, tiers, _readingEm, most, g, 0);
        var reading = fonts.size();
        var labels = [] as Array<FontType>;
        for (var k = 0; k < reading; k++) {
            labels.add(tierFont(tiers[k], _readingEm * 0.75 * EM_HEIGHT, most * 0.75 * EM_HEIGHT));
        }
        // the unit, and another app's longer label, at the reading's em
        // whatever the value's, at the value's tier
        var unit = _readingEm * 0.70 * EM_HEIGHT;
        var unitMost = most * 0.70 * EM_HEIGHT;
        var small = (_smallEm > LINE_MOST) ? _smallEm : LINE_MOST;
        words(fonts, ems, sizes, tiers, _smallEm, small, g, reading);
        var n = fonts.size();
        for (var k = reading; k < n; k++) {
            labels.add(tierFont(tiers[k], _smallEm * 0.75 * EM_HEIGHT, small * 0.75 * EM_HEIGHT));
        }
        var byTier = [null, null, null] as Array<FontType?>;
        var units = [] as Array<FontType>;
        for (var k = 0; k < n; k++) {
            var t = tiers[k];
            if (byTier[t] == null) {
                byTier[t] = tierFont(t, unit, unitMost);
            }
            units.add(byTier[t] as FontType);
        }
        // the count's own, each only where it is under the readings'
        // smallest (none in high visibility, whose one reading is there
        // to be large)
        if (!_big) {
            words(fonts, ems, sizes, tiers, COUNT_EM, LINE_MOST, g, reading);
        }
        _valueFonts = fonts;
        _valueEms = ems;
        _labelFonts = labels;
        _unitFonts = units;
        _fits = fits(sizes, reading, n);
        _refit = true;
        _dateText = null;
    }

    // A word's fonts at `em` (Roboto Condensed's, a fraction of the
    // screen), largest first, added to `fonts` with their ems to `ems`,
    // their pixel sizes to `sizes` and their tiers to `tiers`: grown for the
    // wrist by `g` (Lib.Size.grow) to no more than `most`, the fēnix 8's
    // pixels, and the plain fraction, each only where it is smaller than the
    // one before it from `from` on (on the fēnix 8 the three are one), and
    // the font of a size already made, from `fonts`. Returns the index of
    // the plain fraction's font, or -1 where it is larger than the rest (a
    // wearer who asked for smaller text).
    private function words(fonts as Array<FontType>, ems as Array<Float>, sizes as Array<Number>, tiers as Array<Number>,
                           em as Float, most as Float, g as Float, from as Number) as Number {
        var frac = em * EM_HEIGHT;
        var room = most * EM_HEIGHT;
        var e = em * g;
        var px = [Lib.Size.wordSize(_w, frac, room, g), Lib.Size.floorSize(_w, frac), (_w * frac).toNumber()] as Array<Number>;
        var at = [(e > most) ? most : e, (_w < 454) ? em * 454.0 / _w : em, em] as Array<Float>;
        var first = sizes.size();
        for (var t = 0; t < 3; t++) {                   // GROWN, FLOOR, PLAIN
            var n = sizes.size();
            if (n > from && px[t] >= sizes[n - 1]) {
                continue;
            }
            var made = -1;
            for (var k = 0; k < n && made < 0; k++) {
                made = (sizes[k] == px[t]) ? k : -1;
            }
            fonts.add((made >= 0) ? fonts[made] : tierFont(t, frac, room));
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
    private function tierFont(t as Number, frac as Float, room as Float) as FontType {
        if (t == GROWN) {
            return Lib.Fmt.wordFont(WORD_FACE, _w, frac, room, Graphics.FONT_XTINY);
        }
        if (t == FLOOR) {
            return Lib.Fmt.wordFloor(WORD_FACE, _w, frac, room, Graphics.FONT_XTINY);
        }
        return Lib.Fmt.standbyFont(WORD_FACE, _w, frac, Graphics.FONT_XTINY);   // the plain fraction, as before
    }

    // The readings' fits, in the order the face always tried them, each at
    // the sizes it has, largest first: all with their units at the
    // reading's size; all without, at the reading's or the smaller one's;
    // the first alone at the smaller one's. So a reading shows as it did
    // before words were sized for the wrist, no shorter and no fewer, only
    // larger where that fits. `sizes` are _valueFonts' pixel sizes, the
    // reading's to `reading`, the smaller one's to `n`, and after them the
    // sizes a count to the sun has of its own: before the first reading is
    // left alone, all of them at their smallest with the count a size
    // under, which is no fit at all where none of them is a count.
    private function fits(sizes as Array<Number>, reading as Number, n as Number) as Array<Array<Number>> {
        var rows = [] as Array<Array<Number>>;
        for (var k = 0; k < reading; k++) {
            rows.add([1, 1, k, k] as Array<Number>);
        }
        var i = 0;
        var j = reading;
        var last = 0;
        var least = 0;
        while (i < reading || j < n) {
            var k = (j >= n || (i < reading && sizes[i] >= sizes[j])) ? i : j;
            if (k == i) {
                i++;
            } else {
                j++;
            }
            if (last == 0 || sizes[k] < last) {
                rows.add([1, 0, k, k] as Array<Number>);
                last = sizes[k];
                least = k;
            }
        }
        for (var c = n; c < sizes.size(); c++) {
            rows.add([1, 0, least, c] as Array<Number>);
        }
        if (sizes.size() > n) {
            rows.add([1, 0, least, sizes.size() - 1, 1] as Array<Number>);     // and nearer each other (NEAR_GAP)
        }
        for (var k = reading; k < n; k++) {
            rows.add([0, 0, k, k] as Array<Number>);
        }
        return rows;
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
        _hours = hour.format("%02d");      // two digits always: the hours are the backdrop
        _minutes = clock.min.format("%02d");
        var info = Time.Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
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
        _date = "SAT 31";
        _alarms = 0;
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
            draw(dc, off[0], off[1], true);
        } else {
            draw(dc, 0, 0, false);
            _log.frame(started, true);
        }
    }

    // Awake (thin false) or standby and the bedside clock (thin true),
    // shifted by (ox, oy)
    private function draw(dc as Dc, ox as Number, oy as Number, thin as Boolean) as Void {
        var w = _w;
        var h = dc.getHeight();
        var face = _face;
        var dim = _night ? NIGHT : 1.0;
        var bedside = thin && _asleep;
        var hoursColor = mix(_data, thin ? AOD_HOURS : (_big ? BIG_HOURS_DATA : HOURS_DATA), _accent, HOURS_ACCENT);
        var minutesColor = Lib.Config.scale(_accent, (thin ? AOD_MINUTES : 1.0) * dim);
        if (bedside) {
            hoursColor = Lib.Config.scale(Lib.Config.BEDSIDE, 0.85);
            minutesColor = Lib.Config.BEDSIDE;
        }

        // Where the minutes' ink sits
        var mw = dc.getTextWidthInPixels(_minutes, _minutesFont);
        var ml = Lib.Ink.left(face, _minutes, _minutesEm);
        var mr = Lib.Ink.right(face, _minutes, _minutesEm);
        var mx = w * MINUTES_RIGHT + ox + mr - mw;
        var my = Lib.Ink.top(face, _minutesFont, h * MINUTES_Y + oy, _minutesEm);
        var inkLeft = mx + ml;
        var inkTop = h * MINUTES_Y + oy - Lib.Ink.height(face, _minutesEm) / 2;

        // The hours, centred on their ink, knocked out round the minutes:
        // drawn only above the minutes and left of them, a gap away
        var hw = dc.getTextWidthInPixels(_hours, _hoursFont);
        var hl = Lib.Ink.left(face, _hours, _hoursEm);
        var hr = Lib.Ink.right(face, _hours, _hoursEm);
        var hx = w * HOURS_X + ox - (hw - hl - hr) / 2 - hl;
        var hy = Lib.Ink.top(face, _hoursFont, h * HOURS_Y + oy, _hoursEm);
        var second = Lib.Ink.digit(_hours, 1);
        var clipY = (inkTop - w * GAP - ((second != null) ? RAISE[_style][second] * w / 1000.0 : 0.0)).toNumber();
        var clipX = ((inkLeft - w * GAP < w * WINDOW + ox) ? inkLeft - w * GAP : w * WINDOW + ox).toNumber();
        // less a corner where the bezel would cut a piece loose
        var first = Lib.Ink.digit(_hours, 0);
        var cornerX = (first != null && first <= 2) ? (CORNER[_style][first * 2] * w / 1000.0).toNumber() : 0;
        var cornerY = (first != null && first <= 2) ? (CORNER[_style][first * 2 + 1] * w / 1000.0).toNumber() : 0;
        for (var pass = 0; pass < 3; pass++) {
            if (pass == 0) {
                if (cornerY <= 0) {
                    continue;
                }
                dc.setClip(cornerX, 0, w - cornerX, (cornerY < clipY) ? cornerY : clipY);
            } else if (pass == 1) {
                if (cornerY >= clipY) {
                    continue;
                }
                dc.setClip(0, cornerY, w, clipY - cornerY);
            } else {
                dc.setClip(0, clipY, clipX, h - clipY);
            }
            if (thin) {
                outline(dc, hx, hy, _hoursFont, _hours, hoursColor, 1);
            } else {
                dc.setColor(hoursColor, Graphics.COLOR_TRANSPARENT);
                dc.drawText(hx, hy, _hoursFont, _hours, Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
        dc.clearClip();

        // The minutes in front
        if (thin) {
            outline(dc, mx, my, _minutesFont, _minutes, minutesColor, 1);
        } else {
            dc.setColor(minutesColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(mx, my, _minutesFont, _minutes, Graphics.TEXT_JUSTIFY_LEFT);
        }

        // The date, the alarm bell left of it, and the readings, low left,
        // never past `cap` (READING_RIGHT, or nearer the minutes when they are wide)
        var right = w * (_big ? BIG_READING_RIGHT : READING_RIGHT);
        var cap = (inkLeft - w * READING_CLEAR < right) ? inkLeft - w * READING_CLEAR : right;
        var dateColor = Lib.Config.scale(_accent, (thin ? 0.6 : 1.0) * dim);
        var dateWidth = 0.0;
        if (!bedside) {
            var date = (!thin && Lib.Look.shown()) ? Lib.Look.title(_look, Lib.Config.NAMES) : _date;
            var font = _aodDateFont;
            if (!thin) {
                if (_refit || _dateText == null || !date.equals(_dateText)) {   // fitted when it changes, not each frame
                    _dateStep = dateFont(dc, date, cap - w * LEFT);
                    _dateText = date;
                }
                font = _dateFonts[_dateStep];
            }
            dateWidth = spaced(dc, w * LEFT + ox, h * DATE_Y + oy, font, date, dateColor);
        }
        if (_alarms > 0 && bedside) {
            // no date: the bell just outside the minutes' top-left corner
            Lib.Icons.bell(dc, inkLeft - w * BELL * 0.75, inkTop - w * BELL * 0.75, w * BELL, Lib.Config.BEDSIDE);
        } else if (_alarms > 0) {
            Lib.Icons.bell(dc, w * BELL_X + ox, h * DATE_Y + oy, w * BELL, Lib.Config.scale(dateColor, 0.7));
        }
        if (thin) {
            return;
        }
        _targets.add([SLOTS, (w * LEFT + dateWidth / 2).toNumber(), (h * DATE_Y).toNumber(),
                      (dateWidth / 2 + w * 0.02).toNumber(), (w * 0.035).toNumber()]);
        drawReadings(dc, w * LEFT, h * READING_Y, cap, dim);
        _refit = false;
    }

    // The date's font, an index into _dateFonts: the first whose spaced
    // line is no wider than `room` (grown, the fēnix 8's pixels, the size
    // it had before), else the last, as it was before. No measuring where
    // there is only the one (the fēnix 8).
    private function dateFont(dc as Dc, text as String, room as Float) as Number {
        var n = text.length();
        var track = _w * TRACK * ((n > 1) ? n - 1 : 0);
        var fonts = _dateFonts;
        var last = fonts.size() - 1;
        for (var i = 0; i < last; i++) {
            if (dc.getTextWidthInPixels(text, fonts[i]) + track <= room) {
                return i;
            }
        }
        return last;
    }

    // The readings in a row from x, never past `cap`, by the first of
    // _fits that fits (worked out when the readings change), else the last
    // (the first alone at the size it had before, as it always was). Never
    // without their icons (or another app's label): they are a reading's
    // only cue. A count to the sun steps down a size before the reading
    // beside it goes, and one of ten hours and more is its hours alone
    // ("10h") where that is what keeps it (shorten).
    private function drawReadings(dc as Dc, x as Float, y as Float, cap as Float, dim as Float) as Void {
        var w = _w;
        var all = (_readings.size() < SLOTS) ? _readings.size() : SLOTS;
        all = (_big && all > 1) ? 1 : all;
        var rows = _fits;
        if (_refit) {
            if (all > 0) {
                shorten(dc, x, all);
            }
            _fit = fitRow(dc, cap - x, all);
        }
        var f = rows[_fit];
        var units = f[1] == 1;
        var count = (f[0] == 1) ? all : ((all > 0) ? 1 : 0);
        _rowEnd = x;
        _rowCap = cap;
        for (var n = 0; n < count; n++) {
            var end = drawReading(dc, x, y, _readings[n], _kinds[n], dim, units, f[2], f[3]);
            _targets.add([n, ((x + end) / 2).toNumber(), y.toNumber(), ((end - x) / 2 + w * 0.015).toNumber(),
                          (w * 0.035).toNumber()]);
            _rowEnd = end;
            x = end + w * ((f.size() > 4) ? NEAR_GAP : READING_GAP);
        }
    }

    // The first of _fits whose row is no wider than `room`, else the last
    private function fitRow(dc as Dc, room as Float, all as Number) as Number {
        var last = _fits.size() - 1;
        for (var fit = 0; fit < last; fit++) {
            if (rowWidth(dc, fit, all) <= room) {
                return fit;
            }
        }
        return last;
    }

    // How wide the readings are by the fit `fit` of _fits
    private function rowWidth(dc as Dc, fit as Number, all as Number) as Float {
        var f = _fits[fit];
        var count = (f[0] == 1) ? all : ((all > 0) ? 1 : 0);
        var near = f.size() > 4;
        var counted = false;
        var total = 0.0;
        for (var n = 0; n < count; n++) {
            counted = counted || isCount(_readings[n][0]);
            total += readingWidth(dc, _readings[n], f[1] == 1, f[2], f[3]) + ((n > 0) ? _w * (near ? NEAR_GAP : READING_GAP) : 0);
        }
        return (near && !counted) ? total + _w : total;     // nearer is for a count's row only: no fit without one
    }

    // A count of ten hours and more to its hours alone ("10h", never its
    // minutes unnamed), where the reading beside it keeps its place only
    // then, or where whole it has no room itself; left whole where the
    // reading beside it goes either way. Asked of the widest minutes, not
    // of the ones on the dial, so the count keeps its form from one minute
    // to the next.
    private function shorten(dc as Dc, x as Float, all as Number) as Void {
        var whole = _readings;
        var hours = [] as Array<Lib.Slots.Reading>;
        var any = false;
        for (var n = 0; n < whole.size(); n++) {
            var r = whole[n];
            var long = longCount(r[0]);
            var cut = r[0].find("h");
            hours.add((long && cut != null) ? [r[0].substring(0, cut + 1), r[1], r[2], r[3], r[4]] as Lib.Slots.Reading : r);
            any = any || long;
        }
        if (!any) {
            return;
        }
        var w = _w;
        var right = w * (_big ? BIG_READING_RIGHT : READING_RIGHT);
        var clear = w * MINUTES_RIGHT - widestMinutes(dc) - w * READING_CLEAR;
        var room = ((clear < right) ? clear : right) - x;
        if (all > 1 && _fits[fitRow(dc, room, all)][0] != 1) {
            _readings = hours;
            if (_fits[fitRow(dc, room, all)][0] == 1) {
                return;
            }
            _readings = whole;
        }
        if (rowWidth(dc, fitRow(dc, room, all), all) > room) {
            _readings = hours;
        }
    }

    // The ink of the widest minutes, "00" to "59", measured once for their font
    private function widestMinutes(dc as Dc) as Float {
        if (_widest > 0.0) {
            return _widest;
        }
        var tens = 0.0;
        var ones = 0.0;
        for (var d = 0; d < 10; d++) {
            var s = d.toString();
            var advance = dc.getTextWidthInPixels(s, _minutesFont);
            var a = advance - Lib.Ink.left(_face, s, _minutesEm);
            var b = advance - Lib.Ink.right(_face, s, _minutesEm);
            tens = (d < 6 && a > tens) ? a : tens;
            ones = (b > ones) ? b : ones;
        }
        _widest = tens + ones;
        return _widest;
    }

    // The first reading as it stands on the dial (the tests')
    function firstReading() as String {
        return (_readings.size() > 0) ? _readings[0][0] : "";
    }

    // Where the readings last drawn end, and the most they may (the tests')
    function rowEnds() as Array<Float> {
        return [_rowEnd, _rowCap] as Array<Float>;
    }

    // A count to the sun with its hours, "4h44m" or "10h07m" (Lib.Sun.left)
    private function isCount(text as String) as Boolean {
        var n = text.length();
        var h = text.find("h");
        return (n == 5 || n == 6) && h != null && h == n - 4 && "m".equals(text.substring(n - 1, n));
    }

    // One of ten hours and more, "10h07m"
    private function longCount(text as String) as Boolean {
        return text.length() == 6 && isCount(text);
    }

    // A long count is measured at its widest: the row stays as it is
    // through the hour. `c` is a count's font where `v` is the row's: its
    // own, a size under, brings its icon nearer too.
    private function readingWidth(dc as Dc, reading as Lib.Slots.Reading, units as Boolean, v as Number, c as Number) as Float {
        var w = _w;
        var own = c != v && isCount(reading[0]);
        var width = dc.getTextWidthInPixels(longCount(reading[0]) ? "00h00m" : reading[0], _valueFonts[own ? c : v]).toFloat();
        if (units && !reading[1].equals("")) {
            width += dc.getTextWidthInPixels(reading[1], _unitFonts[v]) + 1;
        }
        var label = reading[3];
        return width + ((label != null) ? dc.getTextWidthInPixels(label, labelFont(label, v)) : w * _icon)
               + w * (own ? COUNT_GAP : ICON_GAP);
    }

    // Another app's label: three characters or fewer at 0.75 of the value's
    // em, longer ones at the unit's size
    private function labelFont(label as String, v as Number) as FontType {
        if (label.length() > 3) {
            return _unitFonts[v];
        }
        return _labelFonts[v];
    }

    // A reading: its icon (or its app's label) then its value, from x;
    // returns where it ends. A count to the sun in its own font `c`, a
    // size under the row's `v`, stands on the row's line, its icon nearer.
    private function drawReading(dc as Dc, x as Float, y as Float, reading as Lib.Slots.Reading, kind as Number,
                                 dim as Float, units as Boolean, v as Number, c as Number) as Float {
        var w = _w;
        var s = w * _icon;
        var label = reading[3];
        var own = c != v && isCount(reading[0]);
        var quiet = Lib.Config.scale(_data, Lib.Config.quiet(_look) * dim);
        var vx = x;
        if (label != null) {
            dc.setColor(quiet, Graphics.COLOR_TRANSPARENT);
            var lf = labelFont(label, v);
            dc.drawText(x, y, lf, label, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            vx += dc.getTextWidthInPixels(label, lf) + w * ICON_GAP;
        } else {
            Lib.Icons.draw(dc, kind, x + s / 2, y, s, quiet, _night, reading[4], Lib.Daily.watchBattery());
            vx += s + w * (own ? COUNT_GAP : ICON_GAP);
        }
        // the value's digits centred on y
        var font = _valueFonts[v];
        var em = _valueEms[v];
        // the digits' ink top in the face drawn: Roboto Condensed, or what the watch has in its place (a different height per em, so a different em for the same :size)
        var res = Lib.Ink.resolve(Lib.Ink.CONDENSED_BOLD);
        var top = y - Graphics.getFontAscent(font) + Lib.Ink.TOP[res] * w * em * Lib.Ink.HEIGHT[Lib.Ink.CONDENSED_BOLD] / Lib.Ink.HEIGHT[res] / 2000.0;
        dc.setColor(Lib.Config.scale(_data, (_big ? 1.0 : READING_DIM) * dim), Graphics.COLOR_TRANSPARENT);
        if (own) {
            var under = _valueFonts[c];
            dc.drawText(vx, top + Graphics.getFontAscent(font) - Graphics.getFontAscent(under), under, reading[0], Graphics.TEXT_JUSTIFY_LEFT);
            return vx + dc.getTextWidthInPixels(reading[0], under);
        }
        dc.drawText(vx, top, font, reading[0], Graphics.TEXT_JUSTIFY_LEFT);
        var end = vx + dc.getTextWidthInPixels(reading[0], font);
        if (units && !reading[1].equals("")) {
            var unit = _unitFonts[v];
            dc.drawText(end + 1, top + Graphics.getFontAscent(font) - Graphics.getFontAscent(unit), unit,
                        reading[1], Graphics.TEXT_JUSTIFY_LEFT);
            end += dc.getTextWidthInPixels(reading[1], unit) + 1;
        }
        return end;
    }

    // a × fa + b × fb, channel by channel, capped at 255
    private function mix(a as Number, fa as Float, b as Number, fb as Float) as Number {
        var out = 0;
        for (var shift = 16; shift >= 0; shift -= 8) {
            var c = (((a >> shift) & 0xFF) * fa + ((b >> shift) & 0xFF) * fb).toNumber();
            out = out | (((c > 255) ? 255 : c) << shift);
        }
        return out;
    }

    // Text in capitals with letter spacing from (x, y), y its middle; returns its width
    private function spaced(dc as Dc, x as Float, y as Float, font as FontType, text as String, color as Number) as Float {
        var track = _w * TRACK;
        var start = x;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var chars = text.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            var ch = chars[i].toString();
            dc.drawText(x, y, font, ch, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            x += dc.getTextWidthInPixels(ch, font) + ((i < chars.size() - 1) ? track : 0);
        }
        return x - start;
    }

    // `text` as an outline `line` px wide: the text drawn round its own
    // position in the colour, then in black over the middle
    private function outline(dc as Dc, x as Float, y as Float, font as FontType, text as String, color as Number,
                             line as Number) as Void {
        var left = Graphics.TEXT_JUSTIFY_LEFT;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x - line, y, font, text, left);
        dc.drawText(x + line, y, font, text, left);
        dc.drawText(x, y - line, font, text, left);
        dc.drawText(x, y + line, font, text, left);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, text, left);
    }
}
