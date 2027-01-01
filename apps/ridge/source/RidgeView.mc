import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Ridge: the time, and under it the sky over the land, on black. The Sun
// stands where it really is (Lib.SunPath: as high as it is, in a frame as
// tall as the year's highest noon here and as wide as its widest sunrise),
// under the time and never touching it, and trails a chevron that says
// whether it climbs or sinks; its day's arc is dotted, the part done faint.
// At night the Moon stands in its place with its actual phase and lean
// (Lib.MoonPath), over a few stars. The land is four flat layers of scenery
// (Land, generated), the far one palest, in the wearer's set by day and in
// the hour's own colours at dawn, in the golden hour, at dusk and at night
// (Scene.landColours); in front of them the mountain is the height you have
// been today, from the watch's elevation history (Climb), with a dot at its
// end where you are now. The words live in the scene: your height over the
// dot, the day's high point on the mountain, the time until the Sun's next
// rising or setting beside its arc; under the mountain the readings
// (Lib.Readings, through Extras).
//
// Everything is drawn from shapes, straight on the screen, at every update:
// no picture (one as wide as the screen was 130 ms to decode on the fēnix 8,
// at every start) and no kept bitmap (each 20 ms to make and as much to
// copy). What is slow to work out is worked out once and kept: the layers'
// outlines at the layout, the mountain's when the climb changes, the Sun
// once a minute, the words' places when one of those moves; the day's arc
// once a day and the climb once a quarter of an hour, both kept in Storage
// so that a start (every return from a glance or an app) has them at once.
//
// Standby (always-on): the time's outline, the mountain's line and a
// hairline ring for the Sun, shifted each minute (Lib.Aod), about 3 % of
// the screen lit (designs/preview_ridge.py --check).
//
// The public fields are what Extras may read (Extras.mc).
class RidgeView extends WatchUi.WatchFace {

    private const SAMPLES = 60;                // history samples read an update
    // In the watch's own face editor the watch draws the face only when the
    // wearer does something there, and a frame the face asks for does not
    // come (a fēnix 8, 2026-12-31). So there a frame does the work that is
    // spread over the updates at once (work), EDIT_WORK pieces of it at
    // most. The climb as kept or begun to be read, the mountain laid and the
    // day's arc in its four quarters are seven, and with the climb and the
    // arc kept, as a start has them within a quarter of an hour of the
    // last, there are none. The rest are for a history to read: twelve
    // pieces are some 700 samples of it in one frame, about 70,000 bytecodes
    // of the 240,000 the watchdog allows a frame (a sample's code is 250
    // bytes, a hundred or so bytecodes). A longer history is read on at the
    // wearer's next move, the mountain as it was until then.
    private const EDIT_WORK = 12;

    // The layout, set in onLayout
    var w as Number = 454;
    var h as Number = 454;
    var labelEm as Float = 0.0;                // the readings' line's em, px, and a hold's look name's
    var labelFace as Number = Lib.Ink.CONDENSED_BOLD;
    var labelFont as FontType = Graphics.FONT_XTINY;

    // The state an update draws
    var standby as Boolean = false;
    var shiftX as Number = 0;                  // standby's shift this minute
    var shiftY as Number = 0;
    var colours as Array<Number> = Land.SETS[0];   // the set: the land's deep and pale colours, the crest, the time (Sets)
    var hour as Number = 10;
    var minute as Number = 37;
    var is24 as Boolean = true;
    var sun as Lib.SunNow? = null;             // null until a location is known
    var moon as Lib.MoonNow? = null;           // at night, awake

    private var _timeFont as FontType = Graphics.FONT_NUMBER_THAI_HOT;
    private var _readFont as FontType = Graphics.FONT_XTINY;
    private var _readEm as Float = 26.0;       // its em, px: READ_EM grown (Lib.Readings.wordEm)
    private var _readFloor as FontType = Graphics.FONT_XTINY;   // the same words at the fēnix 8's pixels, where that is
    private var _readFloorEm as Float = 26.0;  // less: the Sun's count where the grown one runs out of room
    private var _countRoom as Float = 0.0;     // the widest the count may be at its place beside the arc, px
    private var _peakFont as FontType = Graphics.FONT_XTINY;
    private var _peakEm as Float = 22.0;
    // the high point's smaller sizes, each made the first time it is tried:
    // at the fēnix 8's pixels, and as it was before words were sized for the wrist
    private var _peakLess as Array<FontType?> = [null, null] as Array<FontType?>;
    private var _layers as Array<Array<Graphics.Point2D> > = [] as Array<Array<Graphics.Point2D> >;   // the scenery's outlines, far to near
    private var _xs as Array<Number> = [] as Array<Number>;
    private var _tops as Array<Number> = [] as Array<Number>;    // the mountain's line, px: its upper edge
    private var _bots as Array<Number> = [] as Array<Number>;    // and its lower
    private var _under as Array<Array<Graphics.Point2D> > = [] as Array<Array<Graphics.Point2D> >;   // everything under an edge, in two halves
    private var _edge as Array<Number>? = null;   // the edge the polygons stand at now: _tops or _bots
    private var _land as Array<Number> = [0, 0, 0, 0, 0, 0] as Array<Number>;   // the four layers' colours, the mountain's, its crest's

    // The words in the scene, placed when the Sun, the climb or the settings move
    private var _wordsDue as Boolean = true;
    private var _titled as Boolean = false;    // whether a hold's look name stood at the last update
    private var _here as Array? = null;        // your height now: [text, its right edge, its top, its box]
    private var _peak as Array? = null;        // the day's high point: [text, its middle, its top, its font, its em]
    private var _count as Array? = null;       // the Sun's count: [text, whether it rises, its left edge, the text's top, its box, its font, its em]

    // The moment
    private var _now as Number = 0;
    private var _dayStart as Number = 0;
    private var _zone as Number? = null;       // seconds east of UTC, where the watch's own clock isn't the one (samples, tests)
    private var _lat as Float = 0.0;
    private var _lon as Float = 0.0;
    private var _located as Boolean = false;
    private var _feet as Boolean = true;       // heights in feet, as the watch is set
    private var _skyKey as Number = -1;
    (:live)
    private var _placeKey as Number = -1;

    // The day's arc
    private var _arcX as Array<Float> = [] as Array<Float>;
    private var _arcY as Array<Float> = [] as Array<Float>;
    private var _arcFrom as Number = 0;
    private var _arcTo as Number = 0;
    private var _arcDay as Number = -1;
    private var _arcPlace as Number = 0;
    private var _arcPolar as Boolean = false;
    private var _arcShown as Boolean = false;

    // The day's climb
    private var _trace as Climb.Trace? = null;
    private var _controls as Array<Float>? = null;
    private var _nearDue as Boolean = false;
    private var _climbKey as Number = -1;

    private var _look as Number = Lib.Look.YOURS;
    private var _day as Number = 0;
    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
    private var _fixed as Boolean = false;     // the tests set the moment, the look and the climb
    private var _fixedLook as Boolean = false;
    private var _clockLabel as Boolean = false;   // the Sun's count as its clock time
    private var _fixedClimb as Boolean = false;

    // What turning on costs, for the watch's log: from the start or a wake
    // to the first lit frame and to the face settled, and any slow frame
    // between (the heavy parts' shares of it)
    const SLOW = 100;
    private var _onSince as Number = -1;            // when the face started or woke; -1 once settled
    private var _onWhy as String = "start";
    private var _onFrames as Number = 0;
    private var _onSlowest as Number = 0;          // the slowest frame since the start or the wake, ms
    private var _skyTook as Number = 0;
    private var _landTook as Number = 0;
    private var _wordsTook as Number = 0;
    private var _readTook as Number = 0;
    private var _layoutTook as Array<Number> = [] as Array<Number>;   // onLayout's: the fonts, the layers, the climb kept, the mountain, the settings, the readings
    private var _skyParts as Array<Number> = [0, 0, 0] as Array<Number>;   // the sky's: the Sun, the Moon, the arc kept

    function initialize() {
        _onSince = System.getTimer();
        WatchFace.initialize();
        _burnIn = Lib.Aod.required();
        if (standbyShot()) {
            _awake = false;
            _burnIn = true;
        }
    }

    // Standby can't be driven in the simulator: sample-standby.jungle
    // builds a face that stays in it, for the capture
    (:awakeshot)
    private function standbyShot() as Boolean {
        return false;
    }

    (:standbyshot)
    private function standbyShot() as Boolean {
        return true;
    }

    function onLayout(dc as Dc) as Void {
        var since = System.getTimer();
        w = dc.getWidth();
        h = dc.getHeight();
        // words sized for the wrist: the fēnix 8's ems, grown on a smaller
        // screen to their room (Lib.Size.grow), the count's floor made only
        // where it is less
        labelFace = Lib.Ink.resolve(Lib.Ink.CONDENSED_BOLD);
        labelEm = Lib.Readings.wordEm(w, Scene.LABEL_EM * w, Lib.Readings.LINE_MOST * w);
        labelFont = Lib.Ink.wordFont(labelFace, w, Scene.LABEL_EM * w, Lib.Readings.LINE_MOST * w, Graphics.FONT_XTINY);
        _readEm = Lib.Readings.wordEm(w, Scene.READ_EM * w, Scene.READ_MOST * w);
        _readFont = Lib.Ink.wordFont(labelFace, w, Scene.READ_EM * w, Scene.READ_MOST * w, Graphics.FONT_XTINY);
        var read = Scene.READ_EM * w;
        var least = (w < 454) ? read * 454.0 / w : read;   // as Lib.Ink.wordFloor works it out
        _readFloorEm = (least < _readEm) ? least : _readEm;
        _readFloor = (_readFloorEm < _readEm)
            ? Lib.Ink.wordFloor(labelFace, w, Scene.READ_EM * w, Scene.READ_MOST * w, Graphics.FONT_XTINY) : _readFont;
        // the count stands COUNT_X from the middle, under it: its half is
        // the screen's half-width at its foot, less that and a margin
        _countRoom = Lib.Size.chord(w, h, (Scene.COUNT_Y * w + Lib.Ink.height(labelFace, _readEm) / 2.0).toNumber(), Scene.COUNT_MARGIN)
                     - 2.0 * Scene.COUNT_X * w;
        _peakEm = Lib.Readings.wordEm(w, Scene.PEAK_EM * w, Scene.PEAK_MOST * w);
        _peakFont = Lib.Ink.wordFont(labelFace, w, Scene.PEAK_EM * w, Scene.PEAK_MOST * w, Graphics.FONT_XTINY);
        _peakLess = [null, null] as Array<FontType?>;
        _timeFont = WatchUi.loadResource(Rez.Fonts.Time) as WatchUi.FontResource;
        var fontsTook = System.getTimer() - since;
        since = System.getTimer();
        // the scenery, one polygon a layer, and the mountain's places across,
        // as the generator made them for this width (gen_terrain.ridge_shapes):
        // one load, no points made here
        var shapes = WatchUi.loadResource(Rez.JsonData.Shapes) as Dictionary;
        _layers = shapes["layers"] as Array<Array<Graphics.Point2D> >;
        _xs = shapes["xs"] as Array<Number>;
        var layersTook = System.getTimer() - since;
        since = System.getTimer();
        var kept = false;
        if (!_fixedClimb && _controls == null) {   // the climb as kept this quarter of an hour, before the land is first drawn
            _climbKey = Time.now().value() / 900;
            kept = climbKept();
            if (!kept) {
                _climbKey = -1;
            }
        }
        var climbTook = System.getTimer() - since;
        since = System.getTimer();
        if (!kept || _nearDue) {                   // the mountain kept with it is this screen's: nothing to make
            _tops = [] as Array<Number>;
            mountain();
            _nearDue = false;
            if (kept) {
                keepClimb();
            }
        }
        var mountainTook = System.getTimer() - since;
        _arcDay = -1;
        _skyKey = -1;
        since = System.getTimer();
        if (!_fixedLook) {
            reloadSettings();
        }
        var settingsTook = System.getTimer() - since;
        Lib.Icons.setWidth(w);
        since = System.getTimer();
        Extras.layout(self, w);
        _layoutTook = [fontsTook, layersTook, climbTook, mountainTook, settingsTook, System.getTimer() - since] as Array<Number>;
    }

    function onEnterSleep() as Void {
        _awake = false;
        WatchUi.requestUpdate();
    }

    // First thing: the wake's first frame takes the watch's settings as held
    // (Lib.Device), not asked again (170 ms and more after a pause); standby's
    // minutes do too, the display in low power
    function onExitSleep() as Void {
        Lib.Device.woke();
        Extras.byEditor = false;               // a wake is the wrist again
        _awake = true;
        _onSince = System.getTimer();
        _onWhy = "wake";
        _onFrames = 0;
        _onSlowest = 0;
        WatchUi.requestUpdate();
    }

    // The look and the colour set, from the hold, the phone app, the menu
    // on the watch or the editor
    function reloadSettings() as Void {
        _fixedLook = false;
        _clockLabel = Sets.property("SunLabel") == 1;
        _look = Lib.Look.mode();
        _day = Lib.Look.today();
        var sets = Sets.all();
        var chosen = Sets.both(sets.size());
        colours = Sets.withTime(Sets.colours(_look, chosen[0], _day, sets), _look, chosen[1]);
        tint();
        _wordsDue = true;
    }

    // The words are placed again at the next update (a reading chosen or dropped)
    function invalidate() as Void {
        _wordsDue = true;
    }

    // A fraction of the width as a pen: whole pixels, at least one
    function pen(frac as Float) as Number {
        var p = (frac * w + 0.5).toNumber();
        return (p < 1) ? 1 : p;
    }

    // ------------------------------------------------------------ readings

    (:live)
    private function read() as Void {
        var clock = System.getClockTime();
        hour = clock.hour;
        minute = clock.min;
        _now = Time.now().value();
        _dayStart = Time.today().value();
        if (_now / 60 != _placeKey) {          // the watch's settings and the place, once a minute
            // a start's first frame: as kept last time, asked afresh a frame after (Lib.Device.quick)
            var quick = (_placeKey == -1) ? Lib.Device.quick() : null;
            var where = null;
            if (quick != null) {
                is24 = quick[0] as Boolean;
                _feet = quick[1] as Boolean;
                where = Lib.Location.saved();
                _placeKey = -2;
                WatchUi.requestUpdate();
            } else {
                _placeKey = _now / 60;
                var settings = Lib.Device.settings();   // asked awake, as held in standby and a wake's first frame
                is24 = settings.is24Hour;
                _feet = settings.elevationUnits == System.UNIT_STATUTE;
                where = Lib.Location.get();
            }
            _located = where != null;
            if (where != null) {
                _lat = where[0];
                _lon = where[1];
            }
        }
    }

    (:live)
    private function climbTrace() as Climb.Trace? {
        var history = Climb.history();
        return (history != null) ? new Climb.Trace(history, null, null) : null;
    }

    // The sample moment (sample.jungle): Tuesday 15 December 2026 at 39.1 N
    // 77.6 W, five hours behind UTC, after a morning on the hill
    (:sample)
    private function read() as Void {
        var clock = sampleClock();
        hour = clock[0];
        minute = clock[1];
        is24 = true;
        _feet = true;
        _dayStart = 1797310800;
        _now = _dayStart + hour * 3600 + minute * 60;
        _zone = -18000;
        _lat = 39.1;
        _lon = -77.6;
        _located = true;
    }

    (:sample)
    private function climbTrace() as Climb.Trace? {
        var feet = [1180, 1182, 1180, 1185, 1183, 1190, 1240, 1330, 1420, 1396, 1310, 1262, 1240, 1236, 1241, 1239, 1240] as Array<Number>;
        var times = [] as Array<Number>;
        var metres = [] as Array<Float>;
        for (var i = 0; i < feet.size(); i++) {
            times.add(i * 3600);
            metres.add(feet[i] / 3.28084);
        }
        return new Climb.Trace(null, times, metres);
    }

    (:dayshot)
    private function sampleClock() as Array<Number> {
        return [10, 37] as Array<Number>;
    }

    (:nightshot)
    private function sampleClock() as Array<Number> {
        return [21, 5] as Array<Number>;
    }

    (:glowshot)
    private function sampleClock() as Array<Number> {
        return [16, 10] as Array<Number>;      // the golden hour
    }

    // For the tests: a moment at a place (zone: seconds east of UTC), or
    // nowhere known
    (:debug)
    function setMoment(now as Number, dayStart as Number, zone as Number, lat as Float, lon as Float, located as Boolean,
                       clock24 as Boolean) as Void {
        _fixed = true;
        _now = now;
        _dayStart = dayStart;
        _zone = zone;
        _lat = lat;
        _lon = lon;
        _located = located;
        is24 = clock24;
        var secs = (now - dayStart) % 86400;
        hour = secs / 3600;
        minute = (secs / 60) % 60;
        _skyKey = -1;
    }

    // For the readings (Extras): a reading of the Sun's next rising or
    // setting ([value, unit, share, label, 1 rises or -1 sets], as Lib.Slots
    // reads it) told as this face's count tells it: how long until it
    // ("6H 11M", NOW in the last minute), and which it is by this face's
    // reckoning; where the clock time is chosen, as it was
    function sunReading(r as Array) as Array {
        var s = sun;
        var next = (s != null) ? s.next : null;
        if (_clockLabel || s == null || next == null) {
            return r;
        }
        var secs = next - _now;
        return [(secs < 60) ? "NOW" : Scene.span(secs), "", r[2], null, s.nextIsRise ? 1 : -1];
    }

    // For the tests: the Sun's count as its clock time (true) or the count to it
    (:debug)
    function setClockLabel(clock as Boolean) as Void {
        _clockLabel = clock;
        _wordsDue = true;
    }

    // For the tests: awake or standby, as on an AMOLED watch
    (:debug)
    function setAwake(awake as Boolean) as Void {
        _awake = awake;
        _burnIn = true;
    }

    // For the tests: a look and a colour set, whatever is stored
    function setLook(look as Number, set as Number, day as Number) as Void {
        _fixedLook = true;
        _look = look;
        _day = day;
        colours = Sets.colours(look, set, day, Sets.all());
        tint();
    }

    // For the tests, after setLook: the time in one of Land.TIME_COLOURS
    // (1 on), or the set's own (0)
    (:debug)
    function setTimeColour(time as Number) as Void {
        colours = Sets.withTime(colours, _look, time);
    }

    // For the tests: the day's climb as samples (null: no history)
    (:debug)
    function setClimb(times as Array<Number>?, metres as Array<Float>?) as Void {
        _fixedClimb = true;
        _nearDue = false;
        _trace = (times != null && metres != null) ? new Climb.Trace(null, times, metres) : null;
        if (_trace == null) {
            _controls = null;
            _nearDue = true;
        }
    }

    // For the tests: heights in feet (true) or metres
    (:debug)
    function setFeet(feet as Boolean) as Void {
        _feet = feet;
        _wordsDue = true;
    }

    // For the tests: whether work is still spread over the updates to come
    // (the climb due to be read again counts: it is read at once)
    function busy() as Boolean {
        return _trace != null || _nearDue || (!standby && _arcShown && _arcX.size() <= Scene.ARC)
               || (!_fixedClimb && _now / 900 != _climbKey);
    }

    // For the tests: how much of the arc is made; the land's colours as
    // drawn; the words as placed
    (:debug)
    function arcPoints() as Number {
        return _arcX.size();
    }

    (:debug)
    function land() as Array<Number> {
        return _land;
    }

    (:debug)
    function here() as Array? {
        return _here;
    }

    (:debug)
    function peak() as Array? {
        return _peak;
    }

    (:debug)
    function count() as Array? {
        return _count;
    }

    // Between the tests' variants: everything placed again
    (:debug)
    function release() as Void {
        _wordsDue = true;
    }

    // ------------------------------------------------------------ the sky

    // The Sun (and at night the Moon) for this minute, and whether the
    // day's arc must be made again
    private function sky() as Void {
        _wordsDue = true;
        if (!_located) {
            sun = null;
            moon = null;
            _arcShown = false;
            tint();
            return;
        }
        var since = System.getTimer();
        var s = Lib.SunPath.at(_lat, _lon, _now, _dayStart);
        sun = s;
        var lap = System.getTimer();
        _skyParts[0] = lap - since;
        moon = (s.phase == Lib.SunPath.NIGHT && !standby) ? Lib.MoonPath.seen(_lat, _lon, _now, s.alt, s.az) : null;
        since = System.getTimer();
        _skyParts[1] = since - lap;
        var place = (_lat * 20.0).toNumber() * 10000 + (_lon * 20.0).toNumber();   // about 5 km
        if (_dayStart != _arcDay || place != _arcPlace) {
            _arcDay = _dayStart;
            _arcPlace = place;
            var today = Lib.SunPath.today();   // worked out (or read as kept) by SunPath.at just now
            var rise = today[0];
            var set = today[1];
            _arcPolar = rise == null || set == null;
            _arcFrom = (rise != null && set != null) ? rise : _dayStart;      // the midnight Sun's arc is the whole day
            _arcTo = (rise != null && set != null) ? set : _dayStart + 86400;
            _arcX = [] as Array<Float>;
            _arcY = [] as Array<Float>;
            arcKept();
        }
        _skyParts[2] = System.getTimer() - since;
        _arcShown = s.phase != Lib.SunPath.NIGHT && (!_arcPolar || s.alt > Lib.Solar.RISE_SET);   // the night is the Moon's
        if (!standby) {                        // standby draws none of the land's colours; the wake works the sky out again
            tint();
        }
    }

    // The land's colours: what the hour makes of the set (high visibility
    // and low light keep theirs at every hour)
    private function tint() as Void {
        var s = sun;
        var m = moon;
        _land = Scene.landColours(colours[Sets.DEEP], colours[Sets.PALE], colours[Sets.CREST], (s != null) ? s.alt : null,
                                  s != null && s.climbing, m != null && m.alt > 0.0,
                                  !(Lib.Look.bright(_look) || _look == Lib.Look.LOW));
    }

    // The next quarter of the day's arc: each point is the Sun's place at
    // a moment, so they are made a few an update
    private function arcSlice() as Void {
        var s = sun;
        var n = _arcX.size();
        if (s == null) {
            return;
        }
        var first = (n == 0) ? 0 : n - 1;
        var last = first + Scene.ARC_SLICE;
        if (last > Scene.ARC) {
            last = Scene.ARC;
        }
        var span = (_arcTo - _arcFrom).toLong();
        var points = Lib.SunPath.path(_lat, _lon, _arcFrom + (span * first / Scene.ARC).toNumber(),
                                      _arcFrom + (span * last / Scene.ARC).toNumber(), last - first, s.north);
        for (var j = (n == 0) ? 0 : 1; j < points.size(); j++) {
            _arcX.add(Scene.placeX(points[j][0]) * w);
            _arcY.add(Scene.placeY(points[j][1]) * w);
        }
        if (_arcX.size() > Scene.ARC) {        // whole: kept for the day, its key and its places one record (one read)
            Application.Storage.setValue("Arc", [_arcDay, _arcPlace, w, frame(), _arcX, _arcY] as Array<Application.Storage.ValueType>);
        }
    }

    // Today's arc as kept, if it is this day's, this place's, this
    // screen's and this sky's frame's: a start then has it at once (its 49
    // places of the Sun are most of a second on the watch)
    private function arcKept() as Void {
        var kept = Application.Storage.getValue("Arc");
        var n = Scene.ARC + 1;
        if (!(kept instanceof Array) || kept.size() != 6) {
            return;
        }
        var k = kept as Array;
        if (k[0] == _arcDay && k[1] == _arcPlace && k[2] == w && k[3] == frame()
            && k[4] instanceof Array && (k[4] as Array).size() == n && k[5] instanceof Array && (k[5] as Array).size() == n) {
            _arcX = k[4] as Array<Float>;
            _arcY = k[5] as Array<Float>;
        }
    }

    // The sky's frame on the screen, as one number for the arc's key
    private function frame() as Number {
        return (Scene.SKY_TOP * 1000.0 + 0.5).toNumber() * 1000 + (Scene.HORIZON * 1000.0 + 0.5).toNumber();
    }

    // ------------------------------------------------------------ the land

    // The mountain from the day's climb: its line's two edges in pixel rows
    // (its pen thick across the line, so thicker down the screen where it
    // slopes) and everything under each as polygons; nothing done where it
    // lies as it lay (the climb read again a quarter of an hour on)
    private function mountain() as Void {
        var line = Climb.near(_controls);
        var p = pen(Scene.CREST_PEN).toFloat();
        var tops = [] as Array<Number>;
        var bots = [] as Array<Number>;
        var n = line.size();
        var step = 2.0 * Land.UNIT / (n - 1);
        var k = w / Land.UNIT.toFloat();
        var oldTops = _tops;
        var oldBots = _bots;
        var same = oldTops.size() == n;
        for (var i = 0; i < n; i++) {
            var slope = (line[(i < n - 1) ? i + 1 : i] - line[(i > 0) ? i - 1 : i]) / ((i > 0 && i < n - 1) ? step : step / 2.0);
            var thick = p * Math.sqrt(1.0 + slope * slope);
            var top = (line[i] * k - thick / 2.0 + 0.5).toNumber();
            var whole = (thick + 0.5).toNumber();
            var bot = top + ((whole < 1) ? 1 : whole);
            same = same && oldTops[i] == top && oldBots[i] == bot;
            tops.add(top);
            bots.add(bot);
        }
        if (same) {
            return;
        }
        _tops = tops;
        _bots = bots;
        lay();
        _wordsDue = true;
    }

    // The mountain's polygons made again from its edges, the old ones let go
    // first (old and new at once ran a wake out of memory, 2026-12-10). One
    // pair serves both edges: the crest's and the body's places across are
    // the same, so the pair is set to the upper edge to draw the crest and
    // to the lower for the body (shape), some 100 numbers written a frame
    // where a second pair held 100 points, 5 KB, of a face's 128
    private function lay() as Void {
        _under = [] as Array<Array<Graphics.Point2D> >;
        _under = under(_tops);
        _edge = _tops;
    }

    // The pair's heights set to an edge's (the places across are the pair's own)
    private function shape(edge as Array<Number>) as Void {
        if (edge == _edge) {
            return;
        }
        _edge = edge;
        var n = edge.size();
        for (var half = 0; half < 2; half++) {
            var from = (half == 0) ? 0 : n / 2 - 1;
            var to = (half == 0) ? n / 2 : n - 1;
            var points = _under[half];
            for (var i = from; i <= to; i++) {
                points[i - from][1] = edge[i];
            }
        }
    }

    // Everything under an edge, to the bottom of the screen: two polygons,
    // a watch taking 64 points in one
    private function under(edge as Array<Number>) as Array<Array<Graphics.Point2D> > {
        var n = edge.size();
        var xs = _xs;
        var foot = h;
        var out = [] as Array<Array<Graphics.Point2D> >;
        for (var half = 0; half < 2; half++) {
            var from = (half == 0) ? 0 : n / 2 - 1;
            var to = (half == 0) ? n / 2 : n - 1;
            var points = [] as Array<Graphics.Point2D>;
            for (var i = from; i <= to; i++) {
                points.add([xs[i], edge[i]]);
            }
            points.add([xs[to] + half, foot]);
            points.add([xs[from], foot]);
            out.add(points);
        }
        return out;
    }

    // The work that is spread over updates, one piece an update while
    // awake: reading the history, laying the mountain, the arc
    private function work() as Void {
        var trace = _trace;
        if (trace != null) {
            if (trace.step(SAMPLES)) {
                _controls = trace.any() ? trace.controls : null;
                _trace = null;
                _nearDue = true;
            }
        } else if (_nearDue) {
            _nearDue = false;
            mountain();
            keepClimb();                       // with the mountain made of it, for a start
            _wordsDue = true;                  // the height may have changed where the line has not
        } else if (!standby && _arcShown && _arcX.size() <= Scene.ARC) {
            arcSlice();
        } else if (!_fixedClimb && _now / 900 != _climbKey) {   // the climb again every quarter of an hour
            _climbKey = _now / 900;
            if (!climbKept()) {
                _trace = climbTrace();
            }
        }
    }

    // The climb as read this quarter of an hour, kept for a start with the
    // mountain's two edges made of it ([the quarter, its controls or null,
    // the screen's width, the edges]): reading the history again is seconds
    // of updates on the watch, and laying the mountain out of the climb half
    // of the 70 ms a start spent on it (2026-12-02); one record, one read.
    // Not the polygons too: the watch packs a record whole to write it, and
    // that many points were past a face's memory.
    private function keepClimb() as Void {
        if (_fixedClimb) {
            return;
        }
        Application.Storage.setValue("Climb", [_climbKey, _controls, w, _tops, _bots] as Array<Application.Storage.ValueType>);
    }

    // The climb kept for this quarter of an hour, and the mountain made of
    // it where it was made for this screen (else the mountain is due)
    private function climbKept() as Boolean {
        var kept = Application.Storage.getValue("Climb");
        if (!(kept instanceof Array) || kept.size() != 5 || !(kept[0] instanceof Number) || (kept[0] as Number) != _climbKey) {
            return false;                      // another quarter of an hour's, or an older record
        }
        var c = kept[1];
        if (c != null && (!(c instanceof Array) || c.size() != Climb.CONTROLS)) {
            return false;
        }
        _controls = c as Array<Float>?;
        if (kept[2] instanceof Number && (kept[2] as Number) == w) {
            _tops = kept[3] as Array<Number>;
            _bots = kept[4] as Array<Number>;
            lay();
            _nearDue = false;
            _wordsDue = true;
        } else {
            _nearDue = true;
        }
        return true;
    }

    // ------------------------------------------------------------ the words

    // A height in metres as the watch reads heights: "1,240", in feet or metres
    private function height(metres as Float) as String {
        return Lib.Fmt.thousands(Math.round(_feet ? metres * 3.28084 : metres).toNumber());
    }

    // Where the scene's words go, worked out when the Sun, the climb or the
    // settings move (designs/preview_ridge.py: height_label, sun_count, and
    // the high point in words()). Words stay in the land: the sky is the
    // Sun's, its arc's and its count's.
    private function placeWords(dc as Dc) as Void {
        _wordsDue = false;
        _here = null;
        _peak = null;
        _count = null;
        var xs = _xs;                          // locals: a member read is ten times a local's on the watch
        var tops = _tops;
        var n = tops.size();
        var c = _controls;
        var hx = xs[Land.NEAR_TO].toFloat();
        var hy = (tops[Land.NEAR_TO] + _bots[Land.NEAR_TO]) / 2.0;
        var hereBox = null;
        if (c != null && c.size() == Climb.CONTROLS) {
            // your height now, over the dot: right-aligned with it and clear of the line
            var text = height(c[Climb.CONTROLS - 1]) + (_feet ? " FT" : " M");
            var em = _readEm;
            var tw = dc.getTextWidthInPixels(text, _readFont);
            var ch = Lib.Ink.height(labelFace, em);
            var right = hx + Scene.DOT_R * w;
            var least = hy - Scene.DOT_R * w;
            for (var i = from(xs, right - tw - 4); i < n && xs[i] <= right; i++) {
                if (tops[i] < least) {
                    least = tops[i].toFloat();
                }
            }
            var y = least - 0.014 * w - ch / 2.0;
            if (y - ch / 2.0 < (Scene.HORIZON + 0.012) * w) {
                // the dot stands too high for that to stay under the horizon:
                // on the mountain's flank, under the line, left of the dot
                right = hx - (Scene.DOT_R + 0.022) * w;
                var most = 0;
                for (var i = from(xs, right - tw - 4); i < n && xs[i] <= right + 4; i++) {
                    if (tops[i] > most) {
                        most = tops[i];
                    }
                }
                y = most + pen(Scene.CREST_PEN) + 0.016 * w + ch / 2.0;
            }
            hereBox = [(right - tw).toFloat(), (y - ch / 2.0).toFloat(), right.toFloat(), (y + ch / 2.0).toFloat()] as Array<Float>;
            _here = [text, right.toNumber(), Lib.Ink.top(labelFace, _readFont, y, em), hereBox];
            // the day's high point, on the mountain under its summit, where
            // the mountain is wide enough for it above the readings; not when
            // you stand on it, nor on a day without a climb
            var lo = c[0];
            var hi = c[0];
            for (var i = 1; i < c.size(); i++) {
                lo = (c[i] < lo) ? c[i] : lo;
                hi = (c[i] > hi) ? c[i] : hi;
            }
            var pk = 0;
            for (var i = 1; i < n; i++) {
                pk = (tops[i] < tops[pk]) ? i : pk;
            }
            if (hi - lo >= Climb.LEAST && hi - c[Climb.CONTROLS - 1] >= Climb.LEAST / 3.0 && pk > Land.NEAR_FROM && pk < Land.NEAR_TO - 4) {
                var high = height(hi);
                var thick = pen(Scene.CREST_PEN);
                var gap = w / (n - 1.0);
                // The first of its sizes that has room there: grown, at the
                // fēnix 8's pixels, then the size it had before words were
                // sized for the wrist. A wider word reaches further down the
                // slopes beside the summit and is pushed lower by them, and
                // a taller one ends lower still: on 390 px the sample day's
                // "1,420", grown to 26 px, ended 4 px into the room kept
                // over the readings and was left out, where it had always
                // stood; at the fēnix 8's 22.7 px it ends 3 px clear of it.
                // So it is left out only where it was then.
                var last = 0.0;
                for (var k = 0; k < 3 && _peak == null; k++) {
                    var pem = peakEm(k);
                    if (k > 0 && pem >= last) {
                        continue;                  // no smaller than the last tried
                    }
                    last = pem;
                    var pf = peakFont(k);
                    var pw = dc.getTextWidthInPixels(high, pf);
                    var ph = Lib.Ink.height(labelFace, pem);
                    var left = xs[pk] - pw / 2.0 - 0.012 * w;
                    var rightmost = xs[pk] + pw / 2.0 + 0.012 * w;
                    var top = tops[pk] + thick + 0.012 * w;
                    for (var i = from(xs, left - gap); i < n && xs[i] <= rightmost + gap; i++) {   // under the line all the way across it, and a point's width more
                        if (tops[i] + thick + 0.008 * w > top) {
                            top = tops[i] + thick + 0.008 * w;
                        }
                    }
                    var pbox = [(xs[pk] - pw / 2.0).toFloat(), top.toFloat(), (xs[pk] + pw / 2.0).toFloat(), (top + ph).toFloat()] as Array<Float>;
                    // and inside the round screen at its foot: a five-figure
                    // height under a summit near the left end, pushed down
                    // by the slopes beside it, could run past the glass.
                    // Not asked of the size it had, which stands where it
                    // always stood (on the fēnix 8 at the default text size
                    // that is its only size)
                    var reach = Lib.Size.chord(w, h, (top + ph).toNumber(), 0.0) / 2.0;
                    var had = pem <= Scene.PEAK_EM * w;
                    if (top + ph < (Lib.Readings.ROW_Y - 0.045) * w && !Scene.hits(pbox, hereBox, 0.01 * w)
                        && (had || (xs[pk] - w / 2.0).abs() + pw / 2.0 <= reach)) {
                        _peak = [high, xs[pk], Lib.Ink.top(labelFace, pf, top + ph / 2.0, pem), pf, pem];
                    }
                }
            }
        }
        // the Sun's count, beside its arc on the side of its next rising or
        // setting (it sets on the right, facing south); on the other side
        // where the Sun, the Moon or your height stands there
        var s = sun;
        var words = sunCount();
        var box = null;
        if (words != null && s != null && Extras.sunIsOwn() && !Lib.Look.shown()) {
            var em = _readEm;
            var font = _readFont;
            var icon = em * Scene.ICON;
            var total = icon + em * Scene.ICON_GAP + dc.getTextWidthInPixels(words, font);
            if (total > _countRoom && _readFloorEm < em) {
                // grown, it runs out of room beside the arc: at the fēnix
                // 8's pixels (a smaller screen only; the least it may be)
                em = _readFloorEm;
                font = _readFloor;
                icon = em * Scene.ICON;
                total = icon + em * Scene.ICON_GAP + dc.getTextWidthInPixels(words, font);
            }
            var ch = Lib.Ink.height(labelFace, em);
            var tall = (ch > icon) ? ch : icon;
            var side = (s.nextIsRise ? -1 : 1) * (s.north ? -1 : 1);
            var stand = bodyBox(s);
            var x0 = 0.0;
            for (var attempt = 0; attempt < 2; attempt++) {
                x0 = (0.5 + side * Scene.COUNT_X) * w - total / 2.0;
                box = [x0.toFloat(), (Scene.COUNT_Y * w - tall / 2.0).toFloat(), (x0 + total).toFloat(),
                       (Scene.COUNT_Y * w + tall / 2.0).toFloat()] as Array<Float>;
                if (!((stand != null && Scene.hits(box, stand, 0.012 * w)) || (hereBox != null && Scene.hits(box, hereBox, 0.012 * w)))) {
                    break;
                }
                side = -side;
            }
            _count = [words, s.nextIsRise, x0, Lib.Ink.top(labelFace, font, Scene.COUNT_Y * w, em), box, font, em];
        }
        Lib.Readings.own((box != null) ? [box[0].toNumber(), box[1].toNumber(), box[2].toNumber(), box[3].toNumber()] as Array<Number> : null);
    }

    // The em, px, of the high point's size `k`: 0 grown (a smaller screen, a
    // larger text size), 1 at the fēnix 8's pixels where that is less, 2 as
    // it was before words were sized for the wrist, PEAK_EM of this screen
    private function peakEm(k as Number) as Float {
        var e = Scene.PEAK_EM * w;
        if (k == 0) {
            return _peakEm;
        }
        if (k == 2) {
            return e;
        }
        var least = (w < 454) ? e * 454.0 / w : e;   // as Lib.Ink.wordFloor works it out
        return (least < _peakEm) ? least : _peakEm;
    }

    // Its font: the smaller two are made the first time they are tried (the
    // word's floor; for the size it had, held to that size)
    private function peakFont(k as Number) as FontType {
        if (k == 0) {
            return _peakFont;
        }
        var f = _peakLess[k - 1];
        if (f == null) {
            var e = Scene.PEAK_EM * w;
            var made = Lib.Ink.wordFloor(labelFace, w, e, (k == 1) ? Scene.PEAK_MOST * w : e, Graphics.FONT_XTINY);
            _peakLess[k - 1] = made;
            return made;
        }
        return f;
    }

    // The first of the places across (in order, left to right) at or right of
    // x: a scan of the places in a span starts there, not at the left edge
    // (the same places found, a few steps where it was 97 a scan)
    private function from(xs as Array<Number>, x as Numeric) as Number {
        var n = xs.size();
        var i = (x * (n - 1) / w).toNumber() - 3;     // the places are w / (n - 1) apart, to two px
        i = (i < 0) ? 0 : ((i > n - 1) ? n - 1 : i);
        while (i > 0 && xs[i - 1] >= x) {
            i--;
        }
        while (i < n && xs[i] < x) {
            i++;
        }
        return i;
    }

    // Where the Sun or the Moon stands with the chevron beside it, px: the
    // count keeps clear of it; null with neither up
    private function bodyBox(s as Lib.SunNow) as Array<Float>? {
        var b = body(s);
        if (b == null) {
            return null;
        }
        var r = b[2] + 0.030 * w;
        return [(b[0] - r - 0.06 * w).toFloat(), (b[1] - r).toFloat(), (b[0] + r + 0.06 * w).toFloat(), (b[1] + r).toFloat()] as Array<Float>;
    }

    // The Sun, or at night the Moon held to the frame where it is higher or
    // wider than the Sun ever is (and its larger disc under the time): its
    // centre and radius, px; null with neither up
    private function body(s as Lib.SunNow) as Array<Float>? {
        if (s.alt > Lib.Solar.RISE_SET) {
            return [(Scene.placeX(s.x) * w).toFloat(), (Scene.placeY(s.y) * w).toFloat(), (Scene.SUN_R * w).toFloat()] as Array<Float>;
        }
        var m = moon;
        if (m == null || m.alt <= 0.0) {
            return null;
        }
        var x = Lib.SunPath.across(m.az, _lat, s.north);
        x = (x < -1.0) ? -1.0 : ((x > 1.0) ? 1.0 : x);
        var y = m.alt / Lib.SunPath.top(_lat);
        var most = Scene.moonTop();
        y = (y > most) ? most : y;
        return [(Scene.placeX(x.toFloat()) * w).toFloat(), (Scene.placeY(y.toFloat()) * w).toFloat(), (Scene.MOON_R * w).toFloat()] as Array<Float>;
    }

    // The count beside the small sun: how long until its next rising or
    // setting ("6H 11M", NOW in the last minute), or that time on the clock;
    // null with no next one (no place known, or polar day or night)
    function sunCount() as String? {
        var s = sun;
        var next = (s != null) ? s.next : null;
        if (s == null || next == null) {
            return null;
        }
        if (_clockLabel) {
            var zone = _zone;
            return (zone != null) ? Scene.clock(next + zone, is24) : Lib.Fmt.clockAt(next);
        }
        var secs = next - _now;
        return (secs < 60) ? "NOW" : Scene.span(secs);
    }

    // ------------------------------------------------------------ drawing

    function onUpdate(dc as Dc) as Void {
        var started = System.getTimer();
        if (!_fixed) {
            read();
        }
        var was = standby;
        standby = !_awake && _burnIn;
        if (!_fixedLook && _look == Lib.Look.DAILY && Lib.Look.today() != _day) {
            reloadSettings();
        }
        var since = System.getTimer();
        if (_now / 60 != _skyKey || was != standby) {
            _skyKey = _now / 60;
            sky();
        } else {
            work();
        }
        if (Extras.byEditor && !standby) {     // the editor's frame: all of it now (EDIT_WORK)
            for (var n = 0; n < EDIT_WORK && busy(); n++) {
                work();
            }
        }
        _skyTook += System.getTimer() - since;
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        var text = Scene.clock(hour * 3600 + minute * 60, is24);
        if (standby) {
            drawStandby(dc, text);
            timed(started);
            return;
        }
        shiftX = 0;
        shiftY = 0;
        var shown = Lib.Look.shown();
        if (_wordsDue || shown != _titled) {
            _titled = shown;
            since = System.getTimer();
            placeWords(dc);
            _wordsTook += System.getTimer() - since;
        }
        since = System.getTimer();
        drawScene(dc, text);
        _landTook += System.getTimer() - since;
        since = System.getTimer();
        drawWords(dc);
        _wordsTook += System.getTimer() - since;
        since = System.getTimer();
        if (shown) {                           // a hold's look name, alone where the readings' row stands
            dc.setColor(colours[Sets.TIME], Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, Lib.Ink.top(labelFace, labelFont, Scene.ROW_ALONE_Y * w, labelEm), labelFont,
                        Lib.Look.title(_look, Sets.names()), Graphics.TEXT_JUSTIFY_CENTER);   // made here, only while shown: not kept
        } else {
            Extras.draw(dc, self, sun);
            Extras.label(dc, self);
        }
        _readTook += System.getTimer() - since;
        dc.setPenWidth(1);
        if (!_fixed && busy()) {               // the rest of the spread work, without waiting a second for it
            WatchUi.requestUpdate();
        }
        timed(started);
    }

    // For the tests: whether the face is still turning on (a start or a
    // wake not yet settled)
    (:debug)
    function settling() as Boolean {
        return _onSince >= 0;
    }

    // The watch's log (GARMIN/Apps/LOGS): how long the face took to turn on
    (:debug)
    private function timed(started as Number) as Void {
        if (_onSince < 0) {
            zero();
            return;
        }
        var now = System.getTimer();
        var took = now - started;
        if (_onFrames == 0 || took >= SLOW) {
            var l = _layoutTook;
            Lib.Timing.say("Ridge: " + _onWhy + " +" + (started - _onSince) + " ms: a frame of " + took + " ms, the sky "
                           + _skyTook + " (the Sun " + _skyParts[0] + ", the Moon " + _skyParts[1] + ", the arc kept " + _skyParts[2]
                           + "), the land " + _landTook + ", the words " + _wordsTook + ", readings " + _readTook
                           + ((l.size() == 6) ? "; before it the fonts " + l[0] + ", the layers " + l[1] + ", the climb kept " + l[2]
                                                + ", the mountain " + l[3] + ", the settings " + l[4] + ", the readings " + l[5] : ""));
            _layoutTook = [] as Array<Number>;
        }
        _onFrames++;
        _onSlowest = (took > _onSlowest) ? took : _onSlowest;
        zero();
        if (!busy()) {
            Lib.Timing.say("Ridge: " + _onWhy + ": settled in " + (now - _onSince) + " ms, " + _onFrames + " frames" + ", the slowest " + _onSlowest + " ms");
            _onSince = -1;
        }
    }

    (:release)
    private function timed(started as Number) as Void {
        _onSince = -1;
    }

    // The heavy parts' shares, from the next frame
    private function zero() as Void {
        _skyTook = 0;
        _landTook = 0;
        _wordsTook = 0;
        _readTook = 0;
    }

    // The scene: on black, the night's stars, the day's arc, the Sun or the
    // Moon, the land laid over them, the dot, the time and the chevron
    private function drawScene(dc as Dc, text as String) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var s = sun;
        var b = (s != null) ? body(s) : null;
        if (s != null) {
            if (s.phase == Lib.SunPath.NIGHT) {
                drawStars(dc, b);
            }
            if (_arcShown && _arcX.size() > Scene.ARC) {
                drawArc(dc);
            }
            if (s.alt > Lib.Solar.RISE_SET && b != null) {
                dc.setColor(Scene.sunColour(s.alt), Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(b[0], b[1], b[2]);
            } else if (b != null) {
                drawMoon(dc, s, b);
            }
        }
        var land = _land;
        for (var l = 0; l < _layers.size(); l++) {
            dc.setColor(land[l], Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(_layers[l]);
        }
        dc.setColor(land[5], Graphics.COLOR_TRANSPARENT);
        shape(_tops);
        var pair = _under;
        dc.fillPolygon(pair[0]);
        dc.fillPolygon(pair[1]);
        dc.setColor(land[4], Graphics.COLOR_TRANSPARENT);
        shape(_bots);
        dc.fillPolygon(pair[0]);
        dc.fillPolygon(pair[1]);
        var hx = _xs[Land.NEAR_TO];            // you are here: a dot on the line's end
        var hy = (_tops[Land.NEAR_TO] + _bots[Land.NEAR_TO]) / 2.0;
        var r = Scene.DOT_R * w;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(hx, hy, r + pen(Scene.DOT_EDGE));
        dc.setColor(land[5], Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(hx, hy, r);
        dc.setColor(colours[Sets.TIME], Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, (Scene.TIME_Y * w).toNumber(), timeFont(), text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        drawChevron(dc);
    }

    // A few fixed stars in the sky's band, none under the Moon
    private function drawStars(dc as Dc, b as Array<Float>?) as Void {
        var stars = Land.STARS;
        var unit = Land.UNIT;
        for (var i = 0; i < stars.size(); i += 4) {
            var x = stars[i] * w / unit;
            var y = stars[i + 1] * w / unit;
            if (b != null) {
                var dx = x - b[0];
                var dy = y - b[1];
                var clear = b[2] + 0.01 * w;
                if (dx * dx + dy * dy <= clear * clear) {
                    continue;
                }
            }
            var grey = stars[i + 2];
            var size = (stars[i + 3] * w / 454.0 + 0.5).toNumber();
            size = (size < 1) ? 1 : size;
            dc.setColor((grey << 16) | (grey << 8) | grey, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x, y, size, size);
        }
    }

    // The day's arc: a dash on the first half of each step, faint where the
    // Sun has been, broken round the Sun's count as a map's line round its label
    private function drawArc(dc as Dc) as Void {
        var n = _arcX.size();
        var low = Scene.placeY(-0.02) * w;
        var jump = 0.5 * Scene.HALF * w;
        var done = (_now - _arcFrom).toFloat() / (_arcTo - _arcFrom) * Scene.ARC - 0.5;
        var count = _count;
        var box = (count != null) ? count[4] as Array<Float> : null;
        var pad = 0.016 * w;
        dc.setPenWidth(pen(Scene.ARC_PEN));
        var ahead = false;
        var ax = _arcX;                        // locals: a member read is ten times a local's on the watch
        var ay = _arcY;
        dc.setColor(Scene.ARC_DONE, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < n - 1; i++) {
            if (!ahead && i > done) {
                ahead = true;
                dc.setColor(Scene.ARC_AHEAD, Graphics.COLOR_TRANSPARENT);
            }
            var x0 = ax[i];
            var y0 = ay[i];
            var x1 = ax[i + 1];
            var y1 = ay[i + 1];
            if (y0 < low && y1 < low && (x1 - x0).abs() < jump) {
                var mx = (x0 + x1) / 2.0;
                var my = (y0 + y1) / 2.0;
                if (box != null) {
                    var cx = (x0 + mx) / 2.0;      // the dash's middle
                    var cy = (y0 + my) / 2.0;
                    if (cx > box[0] - pad && cx < box[2] + pad && cy > box[1] - pad && cy < box[3] + pad) {
                        continue;
                    }
                }
                dc.drawLine(x0, y0, mx, my);
            }
        }
        dc.setPenWidth(1);
    }

    // The Moon at b: its lit part, and a dim rim round the rest
    private function drawMoon(dc as Dc, s as Lib.SunNow, b as Array<Float>) as Void {
        var m = moon;
        if (m == null) {
            return;
        }
        // bearings grow to the left when the picture faces north
        var lit = Scene.moon(b[0], b[1], b[2], m.phase, s.north ? -m.tilt : m.tilt);
        if (lit != null) {
            dc.setColor(Scene.MOON, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(lit);
        }
        dc.setColor(Scene.MOON_RIM, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawCircle(b[0], b[1], b[2]);
    }

    // Climbing or sinking, beside the Sun: black under it, so it reads
    // over anything
    private function drawChevron(dc as Dc) as Void {
        var s = sun;
        if (s == null || s.alt <= Lib.Solar.RISE_SET) {
            return;
        }
        var x = Scene.placeX(s.x);
        var y = Scene.placeY(s.y);
        var least = Scene.HORIZON - Scene.CHEVRON_MIN;
        var cx = Scene.chevronX(x, s.climbing) * w;
        var cy = ((y < least) ? y : least) * w;
        var k = s.climbing ? -1 : 1;
        var half = Scene.CHEVRON * w;
        var ends = cy - k * 0.009 * w;
        var tip = cy + k * 0.011 * w;
        for (var pass = 0; pass < 2; pass++) {
            var p = pen((pass == 0) ? 0.0154 : 0.0066);
            dc.setColor((pass == 0) ? Graphics.COLOR_BLACK : Scene.CHEVRON_INK, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(p);
            dc.drawLine(cx - half, ends, cx, tip);
            dc.drawLine(cx, tip, cx + half, ends);
            dc.fillCircle(cx, tip, p / 2.0);
        }
        dc.setPenWidth(1);
    }

    // The scene's words, as placed: your height, the day's high point, the
    // Sun's count with its small rising or setting sun
    private function drawWords(dc as Dc) as Void {
        var ink = colours[Sets.TIME];
        var here = _here;
        if (here != null) {
            dc.setColor(ink, Graphics.COLOR_TRANSPARENT);
            dc.drawText(here[1] as Number, here[2] as Numeric, _readFont, here[0] as String, Graphics.TEXT_JUSTIFY_RIGHT);
        }
        var peak = _peak;
        if (peak != null) {
            dc.setColor(Scene.scale(_land[5], Scene.PEAK_INK), Graphics.COLOR_TRANSPARENT);
            dc.drawText(peak[1] as Number, peak[2] as Numeric, peak[3] as FontType, peak[0] as String, Graphics.TEXT_JUSTIFY_CENTER);
        }
        var count = _count;
        if (count != null) {
            var em = count[6] as Float;
            var icon = em * Scene.ICON;
            var x0 = count[2] as Float;
            dc.setColor(Scene.AMBER, Graphics.COLOR_TRANSPARENT);
            Lib.Icons.sun(dc, x0 + icon / 2.0, Scene.COUNT_Y * w - em * Scene.ICON_LIFT, icon, count[1] as Boolean);
            dc.drawText(x0 + icon + em * Scene.ICON_GAP, count[3] as Numeric, count[5] as FontType, count[0] as String, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setPenWidth(1);
        }
    }

    // The time's font, or the watch's own numerals while the graphics pool
    // has no room for it
    private function timeFont() as FontType {
        var font = Lib.Pool.font(_timeFont);
        return (font != null) ? font : Graphics.FONT_NUMBER_THAI_HOT;
    }

    // Standby: the time's outline, the mountain's line and a hairline ring
    // where the Sun is, all shifted this minute
    private function drawStandby(dc as Dc, text as String) as Void {
        var off = Lib.Aod.offset(minute, pen(Scene.SHIFT));
        shiftX = off[0];
        shiftY = off[1];
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setPenWidth(1);
        var s = sun;
        if (s != null && s.alt > Lib.Solar.RISE_SET) {
            dc.setColor(Scene.ARC_AHEAD, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(Scene.placeX(s.x) * w + shiftX, Scene.placeY(s.y) * w + shiftY, Scene.SUN_R * w);
        }
        dc.setColor(Scene.scale(colours[Sets.CREST], Scene.STANDBY_LAND), Graphics.COLOR_TRANSPARENT);
        var xs = _xs;
        var tops = _tops;
        for (var i = 0; i + 2 < tops.size(); i += 2) {   // the line a pixel thick, every other point of it
            dc.drawLine(xs[i] + shiftX, tops[i] + shiftY, xs[i + 2] + shiftX, tops[i + 2] + shiftY);
        }
        Extras.draw(dc, self, s);
        Lib.Aod.drawHollowText(dc, w / 2 + shiftX, (Scene.TIME_Y * w).toNumber() + shiftY, timeFont(), text,
                               Scene.scale(colours[Sets.TIME], Scene.STANDBY_INK),
                               Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
