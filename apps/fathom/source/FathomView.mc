import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Fathom: the time under the sea. The light comes down through a rippled
// surface in eleven shafts from where it meets the surface (its bearing
// across the sky, Lib.SunPath's x), slanting at the angle water really bends
// it to (sin of the angle from straight down = cos(altitude) / 1.333, never
// more than 48.6 degrees), leaning away from the side the light is on,
// fading with depth and reaching deeper the higher the light stands; a glint
// lies on the surface over them (Water). The light is the Sun while it is
// up, amber and orange under 12 degrees, with a chevron over the glint that
// says whether it climbs or sinks; after sunset an orange glint where it went
// down; at night the Moon's, blue-grey and as strong as it is lit; then dark
// water. Below, the sea floor's three lines, the near one brightest, and the
// Sun's next rising or setting.
//
// Everything is drawn from shapes, straight on the screen, on every
// update: each shaft as Scene.BANDS quads of falling light, each as bright
// as the light at its middle depth, the glint as five ellipses, the
// surface and the floor's three lines as polygons, the time with its black
// edge. No pictures and no kept bitmaps: on the wrist the tinted pictures
// and two full-screen bitmaps made a start's second frame 640 ms, and the
// face visibly built itself in two steps (the owner, 2026-12-02: "really
// jarring that it rebuilds everything each time").
//
// Standby (always-on): the time's outline, the surface and the floor's near
// line as thin lines, shifted each minute (Lib.Aod), about 3 % of the
// screen lit (designs/preview_fathom.py --check).
//
// The public fields are what Extras may read (Extras.mc): Ridge's, and
// the surface's and the floor's places.
class FathomView extends WatchUi.WatchFace {

    // The layout, set in onLayout
    var w as Number = 454;
    var h as Number = 454;
    var rowY as Float = 0.0;                   // Ridge's row, for a face built on this one: 0.855 w (the near line may cross it)
    var labelY as Float = 0.0;                 // the readings' line's centre, px (Extras.layout)
    var labelEm as Float = 0.0;                // its em, px
    var labelFace as Number = Lib.Ink.CONDENSED_BOLD;
    var labelFont as FontType = Graphics.FONT_XTINY;
    var surfaceY as Number = 0;                // the surface's mean line, px
    var floorXs as Array<Number> = [] as Array<Number>;                      // the floor's places across, px
    var nearTops as Array<Number> = [] as Array<Number>;                     // its near line's upper edge there, px: far, middle, near

    // The state an update draws
    var standby as Boolean = false;
    var shiftX as Number = 0;                  // standby's shift this minute
    var shiftY as Number = 0;
    var colours as Array<Number> = Land.SETS[0];   // the surface, the floor far to near, the time (Sets)
    var hour as Number = 10;
    var minute as Number = 37;
    var is24 as Boolean = true;
    var sun as Lib.SunNow? = null;             // null until a location is known
    var moon as Lib.MoonNow? = null;           // at night, awake

    private var _timeFont as FontType = Graphics.FONT_NUMBER_THAI_HOT;
    private var _edge as Number = 3;
    // The shapes an awake update fills, as the generator made them for the
    // screen's width (resources-round-<w>x<w>/jsondata, gen_terrain.fathom_shapes):
    // loaded whole they are a few ms, where made point by point on the watch
    // they were some 0.25 ms a point, and built each frame most of a 300 ms
    // frame (2026-12-02). The light's bands change with it, so they are
    // kept as plain numbers and drawn as thick lines.
    private var _surfaceFill as Array<Array<Graphics.Point2D> > = [] as Array<Array<Graphics.Point2D> >;   // two strips
    private var _standbyEdge as Boolean = true;   // whether standby's lines come near the time (standbyEdge)
    private var _floorFill as Array<Array<Graphics.Point2D> > = [] as Array<Array<Graphics.Point2D> >;     // black under the far line: two halves
    private var _lineFill as Array<Array<Array<Graphics.Point2D> > > = [] as Array<Array<Array<Graphics.Point2D> > >;   // each line's two strips
    // the light's bands by step of water: x0, y0, x1, y1, pen, colour each, made once at the
    // layout and filled to _bandN numbers (nothing made while the light is worked out)
    private var _bands as Array<Array<Number> > = [[], [], [], []] as Array<Array<Number> >;
    private var _bandN as Array<Number> = [0, 0, 0, 0] as Array<Number>;
    // The water (round 6, the owner's A2): four flat steps of depth under the surface, as
    // Ridge's land is in layers, each a little darker; the surface's skin, its underside and
    // the crests that catch the sky's light. Their colours are worked out from the set's
    // surface colour (water()) when the colours change.
    private var _steps as Array<Array<Graphics.Point2D> > = [] as Array<Array<Graphics.Point2D> >;
    private var _under as Array<Array<Graphics.Point2D> > = [] as Array<Array<Graphics.Point2D> >;
    private var _crests as Array<Array<Number> > = [] as Array<Array<Number> >;
    private var _water as Array<Number> = [0, 0, 0, 0] as Array<Number>;
    private var _skin as Number = 0;
    private var _underside as Number = 0;
    private var _crest as Number = 0;
    private var _waterOf as Number = -1;       // the surface colour the water was worked out from
    private var _paints as Number = 0;         // for the tests: how often the light was worked out anew

    // The light this minute, in the steps the scene is painted at
    private var _lit as Boolean = false;       // shafts
    private var _tint as Number = 0;           // the light's colour at its strength (the glint's)
    private var _colour as Number = 0;         // its colour
    private var _strength as Float = 0.0;
    private var _entry as Number = 0;          // where it comes in, px
    private var _slant as Number = 0;          // degrees from straight down, + to the right going down
    private var _reach as Number = 0;          // hundredths of the width
    private var _glow as Number = 0;           // the afterglow's glint colour, 0 none
    private var _key as Array<Number> = [] as Array<Number>;

    // The moment
    private var _now as Number = 0;
    private var _dayStart as Number = 0;
    private var _zone as Number? = null;       // seconds east of UTC, where the watch's own clock isn't the one (samples, tests)
    private var _lat as Float = 0.0;
    private var _lon as Float = 0.0;
    private var _located as Boolean = false;
    private var _skyKey as Number = -1;
    (:live)
    private var _placeKey as Number = -1;

    private var _look as Number = Lib.Look.YOURS;
    private var _day as Number = 0;
    private var _names as Array<String> = Land.NAMES;
    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
    private var _fixed as Boolean = false;     // the tests set the moment and the look
    private var _fixedLook as Boolean = false;
    private var _clockLabel as Boolean = false;   // the Sun's label as its clock time, not the count to it

    // What turning on costs, for the watch's log (GARMIN/Apps/LOGS): a start
    // or a wake draws the whole face in its first frame. In a development
    // build only, with all that fills them (turnedOn, lap, timed): this face
    // has some 8 KB of its memory to spare, and the store's build no use for them
    (:debug) private var _onSince as Number = -1;  // when the face started or woke; -1 once settled
    (:debug) private var _onWhy as String = "start";
    (:debug) private var _onFrames as Number = 0;
    (:debug) private var _onSlowest as Number = 0;     // the slowest frame since the start or the wake, ms
    (:debug) private var _lapAt as Number = 0;
    // ms: onLayout's font, settings and readings; a frame's sky, water, time with its edge, chevron and words
    (:debug) private var _laps as Array<Number> = [0, 0, 0, 0, 0, 0, 0, 0] as Array<Number>;

    private var _readFont as FontType = Graphics.FONT_XTINY;   // the Sun's count
    private var _readEm as Float = 26.0;           // its em, px: READ_EM grown (Lib.Readings.wordEm)
    private var _readFloor as FontType = Graphics.FONT_XTINY;  // the count at the fēnix 8's pixels, where that is less
    private var _readFloorEm as Float = 26.0;
    private var _countReach as Float = 200.0;      // the farthest the count may reach from the middle at its top, px
    private var _countLift as Float = 0.0;         // the count raised by this, px, its foot where it stands on the fēnix 8
    private var _countText as String = "";
    private var _countWidth as Number = 0;
    private var _countFont as FontType = Graphics.FONT_XTINY;  // the count's text as set: its font and em
    private var _countEm as Float = 26.0;

    function initialize() {
        WatchFace.initialize();
        turnedOn("start");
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
        w = dc.getWidth();
        h = dc.getHeight();
        rowY = Scene.ROW_Y * w;
        labelY = Scene.LABEL_Y * w;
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
        _countReach = countReach(_readEm);
        _countLift = 0.0;
        _countText = "";
        lap(-1);
        _timeFont = WatchUi.loadResource(Rez.Fonts.Time) as WatchUi.FontResource;
        lap(0);
        _edge = pen(Scene.EDGE);
        surfaceY = (Scene.SURFACE * w + 0.5).toNumber();
        // the surface and the floor, as the generator made them for this
        // width (gen_terrain.fathom_shapes): one load, no points made here
        var shapes = WatchUi.loadResource(Rez.JsonData.Shapes) as Dictionary;
        var water = WatchUi.loadResource(Rez.JsonData.Water) as Dictionary;   // a record of its own: one over 8 KB is too big
        _surfaceFill = water["surface"] as Array<Array<Graphics.Point2D> >;
        _floorFill = shapes["black"] as Array<Array<Graphics.Point2D> >;
        _lineFill = shapes["lines"] as Array<Array<Array<Graphics.Point2D> > >;
        floorXs = shapes["xs"] as Array<Number>;
        nearTops = shapes["near"] as Array<Number>;
        _steps = water["steps"] as Array<Array<Graphics.Point2D> >;
        _under = water["under"] as Array<Array<Graphics.Point2D> >;
        _crests = water["crests"] as Array<Array<Number> >;
        _standbyEdge = standbyEdge();
        _waterOf = -1;
        var per = Scene.STEP_BANDS;            // a step holds its bands of each shaft; the last step one more, under the floor
        var shafts = Land.SHAFT_AT.size() * 6;
        _bands = [new Array<Number>[per[0] * shafts], new Array<Number>[per[1] * shafts], new Array<Number>[per[2] * shafts],
                  new Array<Number>[(per[3] + 1) * shafts]] as Array<Array<Number> >;
        _bandN = [0, 0, 0, 0] as Array<Number>;
        _skyKey = -1;
        _key = [] as Array<Number>;
        lap(-1);
        if (!_fixedLook) {
            reloadSettings();
        }
        lap(1);
        Lib.Icons.setWidth(w);
        lap(-1);
        Extras.layout(self, w);
        lap(2);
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
        _awake = true;
        turnedOn("wake");
        WatchUi.requestUpdate();
    }

    // The look and the colour set, from the hold, the phone app, the menu
    // on the watch or the editor
    function reloadSettings() as Void {
        _fixedLook = false;
        _clockLabel = Sets.property("SunLabel") == 1;
        _look = Lib.Look.mode();
        _day = Lib.Look.today();
        _names = Sets.names();
        var sets = Sets.all();
        var chosen = Sets.both(sets.size());
        colours = Sets.colours(_look, chosen[0], _day, sets, chosen[1]);
    }

    // Every update draws the whole face: nothing is kept to throw away
    function invalidate() as Void {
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
                where = Lib.Location.saved();
                _placeKey = -2;
                WatchUi.requestUpdate();
            } else {
                _placeKey = _now / 60;
                is24 = Lib.Device.settings().is24Hour;   // 27 ms a call on the fēnix 8: asked awake, as held in standby and a wake's first frame
                where = Lib.Location.get();
            }
            _located = where != null;
            if (where != null) {
                _lat = where[0];
                _lon = where[1];
            }
        }
    }

    // The sample moment (sample.jungle): Tuesday 15 December 2026 at 39.1 N
    // 77.6 W, five hours behind UTC
    (:sample)
    private function read() as Void {
        var clock = sampleClock();
        hour = clock[0];
        minute = clock[1];
        is24 = true;
        _dayStart = 1797310800;
        _now = _dayStart + hour * 3600 + minute * 60;
        _zone = -18000;
        _lat = 39.1;
        _lon = -77.6;
        _located = true;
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
        return [17, 5] as Array<Number>;
    }

    // The afternoon, the light leaning the other way from the morning's (for
    // the store's image of the day)
    (:afternoonshot)
    private function sampleClock() as Array<Number> {
        return [14, 30] as Array<Number>;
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
    // setting ([value, unit, share, label, 1 rises or -1 sets], as
    // Lib.Slots reads it) told as this face's own line tells it: where it
    // counts (the default), how long until it ("6H 11M", NOW in the last
    // minute), and which it is by this face's reckoning; else as it was
    function sunReading(r as Array) as Array {
        var s = sun;
        var next = (s != null) ? s.next : null;
        if (_clockLabel || s == null || next == null) {
            return r;
        }
        var secs = next - _now;
        return [(secs < 60) ? "NOW" : Scene.span(secs), "", r[2], null, s.nextIsRise ? 1 : -1];
    }

    // The count beside the small sun: how long until its next rising or
    // setting ("6H 11M", NOW in the last minute), or that time on the clock;
    // null with no next one. Never in words (the owner, 2026-11-29).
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

    // For the tests: the Sun's label as its clock time (true) or the count to it
    (:debug)
    function setClockLabel(clock as Boolean) as Void {
        _clockLabel = clock;
    }

    // For the tests: awake or standby, as on an AMOLED watch
    (:debug)
    function setAwake(awake as Boolean) as Void {
        _awake = awake;
        _burnIn = true;
    }

    // For the tests: a look and a colour set, whatever is stored
    (:debug)
    function setLook(look as Number, set as Number, day as Number, time as Number) as Void {
        _fixedLook = true;
        _look = look;
        _day = day;
        _names = Sets.names();
        colours = Sets.colours(look, set, day, Sets.all(), time);
    }

    // For the tests: the light in its steps ([shafts 1 or 0, the glint's
    // colour, entry px, slant degrees, reach in hundredths, the afterglow's
    // colour]) and how often it was worked out anew
    (:debug)
    function light() as Array<Number> {
        return [_lit ? 1 : 0, _tint, _entry, _slant, _reach, _glow] as Array<Number>;
    }

    (:debug)
    function paints() as Number {
        return _paints;
    }

    // Nothing is held between updates; kept for the hooks and the tests
    function release() as Void {
    }

    // ------------------------------------------------------------ the sky

    // The Sun (and at night the Moon) for this minute, and the light in
    // the steps the scene is painted at: a new scene only when one moves
    private function sky() as Void {
        _lit = false;
        _glow = 0;
        if (!_located) {
            sun = null;
            moon = null;
        } else {
            var s = Lib.SunPath.at(_lat, _lon, _now, _dayStart);
            sun = s;
            moon = (s.phase == Lib.SunPath.NIGHT && !standby) ? Lib.MoonPath.seen(_lat, _lon, _now, s.alt, s.az) : null;
            if (!standby) {
                var l = Water.light(s, moon, _lat);
                if (l != null) {
                    var alt = l[2] as Float;
                    _lit = true;
                    _colour = l[0] as Number;
                    _strength = l[1] as Float;
                    _tint = Sets.scale(_colour, _strength);
                    _entry = (Water.entry(l[3] as Float) * w + 0.5).toNumber();
                    _slant = Water.degrees(Water.lean(alt, l[4] as Float));
                    _reach = (Water.reach(alt) * 100.0 + 0.5).toNumber();
                } else if (s.phase == Lib.SunPath.GLOW) {   // the afterglow: a glint where it went down, or will come up
                    _entry = (Water.entry(s.x) * w + 0.5).toNumber();
                    _glow = Sets.scale(Scene.GLOW, Scene.GLINT_GLOW * Scene.glow(s.alt));
                }
            }
        }
        if (standby) {                         // the scene stays as it was last seen, for the wake's first frame
            return;
        }
        var key = [_lit ? _colour : -1, _lit ? _tint : -1, _entry, _slant, _reach, _glow] as Array<Number>;
        var same = _key.size() == key.size();
        for (var i = 0; same && i < key.size(); i++) {
            same = _key[i] == key[i];
        }
        if (!same) {
            _key = key;
            _paints += 1;
            shafts();
        }
    }

    // ------------------------------------------------------------ the floor

    // ------------------------------------------------------------ the light

    // The eleven shafts, each in bands of falling light, each step's bands
    // clipped to that step's depth, so a slanted band's square ends do not
    // cross into the next step in the wrong colour
    private function drawShafts(dc as Dc) as Void {
        var all = _bands;
        var each = (Scene.STEP_FLOOR - Scene.SURFACE) * w / all.size();
        var top = Scene.SURFACE * w;
        for (var k = 0; k < all.size(); k++) {
            var b = all[k];
            var n = _bandN[k];
            if (n == 0) {
                continue;
            }
            var y0 = (k == 0) ? 0 : (top + k * each + 0.5).toNumber();
            var y1 = (k == all.size() - 1) ? h : (top + (k + 1) * each + 0.5).toNumber();
            dc.setClip(0, y0, w, y1 - y0);
            for (var i = 0; i < n; i += 6) {
                dc.setColor(b[i + 5], Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(b[i + 4]);
                dc.drawLine(b[i], b[i + 1], b[i + 2], b[i + 3]);
            }
        }
        dc.clearClip();
        dc.setPenWidth(1);
    }

    // The bands of the light as it is now (sky, when it moves a step):
    // Scene.BANDS a shaft, left to right, each a line down its middle as
    // wide as the band is at its middle depth
    private function shafts() as Void {
        water(false);                          // the water's colours first: the light is added to them (then worked out here, once)
        var counts = _bandN;
        for (var q = 0; q < counts.size(); q++) {
            counts[q] = 0;
        }
        if (!_lit) {
            return;
        }
        // locals and plain arithmetic: a read of a member or a module, or a
        // call, is ten to twenty times a local's on the watch
        var reach = _reach / 100.0 * w;
        var ln = Math.tan(Math.toRadians(_slant)).toFloat();
        var spread = Land.SHAFT_SPREAD / 100.0 / 0.75 / w;
        var k = w / Land.UNIT.toFloat();
        var top = surfaceY + 0.5;
        var at = Land.SHAFT_AT;
        var wides = Land.SHAFT_WIDE;
        var inks = Land.SHAFT_INK;
        var colour = _colour;
        var light = _strength * Water.LIGHT / 255.0 * Scene.LIGHT_IN_WATER;
        var cr = ((colour >> 16) & 0xFF) * light;
        var cg = ((colour >> 8) & 0xFF) * light;
        var cb = (colour & 0xFF) * light;
        var entry = _entry + 0.5;
        // Bands that end where the steps of water do (Scene.STEP_BANDS a step: two in the
        // brighter steps, one in the deeper), so no band crosses from one step's colour to the
        // next (the round-6 sea, 2026-12-05: cut at the steps, the bands were 121 lines and a
        // start 338 ms on the wrist), and one more under the last step's floor; each as bright
        // as the light at its middle, e^(-depth / reach), added to the colour of its step
        var waterInk = _water;
        var steps = waterInk.size();
        var per = Scene.STEP_BANDS;
        var each = (Scene.STEP_FLOOR - Scene.SURFACE) * w / steps;
        var stepTop = Scene.SURFACE * w;
        var deepest = Scene.BAND * Scene.BAND_LEVELS.size() * reach;   // as deep as the light goes
        var bands = _bands;
        for (var i = 0; i < at.size(); i++) {
            var x0 = entry + at[i] * k;
            var whole = wides[i] * k;
            var ink = inks[i];
            var r = cr * ink;
            var g = cg * ink;
            var bl = cb * ink;
            var s = 0;
            var j = 0;
            while (s < steps) {
                var part = each / per[s];
                var a = stepTop + s * each + j * part - top;
                var b = (s == steps - 1 && j == per[s]) ? deepest : a + part;   // the band under the floor
                a = (a < 0) ? 0.0 : a;
                b = (b > deepest) ? deepest : b;
                var faint = false;
                if (b - a >= 1.0) {
                    var mid = (a + b) / 2.0;
                    var lv = Math.pow(Math.E, -mid / reach);
                    var lr = (r * lv).toNumber();
                    var lg = (g * lv).toNumber();
                    var lb = (bl * lv).toNumber();
                    faint = lr < 3 && lg < 3 && lb < 3;
                    if (!faint) {
                        var under = waterInk[s];
                        var rr = ((under >> 16) & 0xFF) + lr;
                        var gg = ((under >> 8) & 0xFF) + lg;
                        var bb = (under & 0xFF) + lb;
                        var wide = whole * (1.0 + spread * mid);
                        var out = bands[s];
                        var o = counts[s];
                        out[o] = (x0 + ln * a).toNumber();
                        out[o + 1] = (top + a).toNumber();
                        out[o + 2] = (x0 + ln * b).toNumber();
                        out[o + 3] = (top + b).toNumber();
                        out[o + 4] = (wide < 1.0) ? 1 : (wide + 0.5).toNumber();
                        out[o + 5] = (((rr > 255) ? 255 : rr) << 16) | (((gg > 255) ? 255 : gg) << 8) | ((bb > 255) ? 255 : bb);
                        counts[s] = o + 6;
                    }
                }
                if (faint || a >= deepest) {
                    break;                     // too faint to see or past the light's depth, and the rest more so
                }
                j++;
                if (j >= per[s] + ((s == steps - 1) ? 1 : 0)) {
                    s++;
                    j = 0;
                }
            }
        }
    }

    // A colour `k` of the way to another
    private function mix(a as Number, b as Number, k as Float) as Number {
        var out = 0;
        for (var sh = 16; sh >= 0; sh -= 8) {
            var x = (a >> sh) & 0xFF;
            var y = (b >> sh) & 0xFF;
            out = out | ((x + (y - x) * k + 0.5).toNumber() << sh);
        }
        return out;
    }

    // A colour with another added to it, each channel no brighter than white
    private function add(a as Number, b as Number, k as Float) as Number {
        var out = 0;
        for (var sh = 16; sh >= 0; sh -= 8) {
            var v = ((a >> sh) & 0xFF) + (((b >> sh) & 0xFF) * k).toNumber();
            out = out | (((v > 255) ? 255 : v) << sh);
        }
        return out;
    }

    // The water's colours from the set's surface colour: teal under the
    // surface (the light still in the water) to near black at the floor
    // (designs/fathom/ocean.py, "steps"), and the surface's
    // `light`: the light worked out again with them where they changed (not
    // from shafts(), which works it out next: at a start it was worked out
    // twice, the whole light, some 1.5 ms in the simulator, 2026-12-10)
    private function water(light as Boolean) as Void {
        var surface = colours[Sets.FAR];
        if (surface == _waterOf) {
            return;
        }
        _waterOf = surface;
        var shallow = mix(surface, Scene.WATER_LIGHT, Scene.WATER_SHARE);
        var count = _water.size();
        for (var i = 0; i < count; i++) {
            _water[i] = mix(shallow, Scene.WATER_DEEP, Math.pow(i / (count - 0.6), 0.9).toFloat());
        }
        _skin = mix(surface, 0xFFFFFF, 0.25);
        _underside = mix(surface, 0x000000, 0.45);
        _crest = mix(_skin, 0xFFFFFF, 0.4);
        if (light) {
            shafts();                          // the light is drawn as the water it falls through, brightened
        }
    }

    // The glint on the surface: five steps of the same light
    private function drawGlint(dc as Dc, tint as Number) as Void {
        var levels = [0.12, 0.30, 0.50, 0.70, 0.90] as Array<Float>;
        var reach = [1.456, 1.097, 0.833, 0.597, 0.325] as Array<Float>;   // sqrt(-ln level)
        var base = _water[0];
        for (var i = 0; i < levels.size(); i++) {
            dc.setColor(add(base, tint, levels[i]), Graphics.COLOR_TRANSPARENT);   // the light added to the water
            dc.fillEllipse(_entry, surfaceY, 0.16 * reach[i] * w, 0.012 * reach[i] * w);
        }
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
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        var text = Scene.clock(hour * 3600 + minute * 60, is24);
        if (standby) {                         // standby draws nothing of the sky: it is worked out again at the wake
            drawStandby(dc, text);
            return;
        }
        shiftX = 0;
        shiftY = 0;
        lap(-1);
        if (_now / 60 != _skyKey || was != standby) {
            _skyKey = _now / 60;
            sky();
        }
        lap(3);
        drawScene(dc, text);
        drawChevron(dc);
        lap(6);
        drawWords(dc);
        lap(7);
        timed(started);
    }

    // The whole face but the words, straight on the screen
    private function drawScene(dc as Dc, text as String) as Void {
        paint(dc);
        lap(4);
        drawTime(dc, w / 2, (Scene.TIME_Y * w).toNumber(), text, colours[Sets.TIME], _edge);
        lap(5);
    }

    // A start or a wake begins (for timed)
    (:debug)
    private function turnedOn(why as String) as Void {
        _onSince = System.getTimer();
        _onWhy = why;
        _onFrames = 0;
        _onSlowest = 0;
    }

    (:release)
    private function turnedOn(why as String) as Void {
    }

    // The time since the last lap is share `i` of _laps; -1 begins one
    (:debug)
    private function lap(i as Number) as Void {
        var now = System.getTimer();
        if (i >= 0) {
            _laps[i] = now - _lapAt;
        }
        _lapAt = now;
    }

    (:release)
    private function lap(i as Number) as Void {
    }

    // The watch's log: how long the face took to turn on, its first frame
    // and when it settled (everything drawn)
    (:debug)
    private function timed(started as Number) as Void {
        if (_onSince < 0) {
            return;
        }
        var now = System.getTimer();
        var took = now - started;
        if (_onFrames == 0 || took >= 100) {     // a frame worth a line of its own
            Lib.Timing.say("Fathom: " + _onWhy + " +" + (started - _onSince) + " ms: a frame of " + took + " ms, the sky " + _laps[3]
                           + ", the scene " + (_laps[4] + _laps[5] + _laps[6]) + " (the time " + _laps[5] + "), the words " + _laps[7]
                           + ((_onFrames == 0 && _onWhy.equals("start")) ? "; before it the font " + _laps[0] + ", the settings " + _laps[1]
                                                         + ", the readings " + _laps[2] : ""));
        }
        _onFrames++;
        _onSlowest = (took > _onSlowest) ? took : _onSlowest;
        Lib.Timing.say("Fathom: " + _onWhy + ": settled in " + (now - _onSince) + " ms, " + _onFrames + " frames" + ", the slowest " + _onSlowest + " ms");
        _onSince = -1;
    }

    (:release)
    private function timed(started as Number) as Void {
    }

    // For the tests: a start or a wake is still under way
    (:debug)
    function turningOn() as Boolean {
        return _onSince >= 0;
    }

    // The water and the floor: the shafts, the glint, the surface, then the
    // floor's lines from far to near, each laying black over the light below it
    private function paint(dc as Dc) as Void {
        for (var k = 0; k < 8; k++) {
            paintStage(dc, k);
        }
    }

    // One stage of the scene, in the order painting it at once has them
    private function paintStage(dc as Dc, k as Number) as Void {
        if (k == 0) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            water(true);
            dc.setColor(_water[0], Graphics.COLOR_TRANSPARENT);   // the water's top step, under the wave; black above it
            dc.fillPolygon(_steps[0]);
            var each = (Scene.STEP_FLOOR - Scene.SURFACE) * w / _water.size();
            for (var i = 1; i < _water.size(); i++) {       // and the flat steps deeper, the rows drawShafts clips to
                var y = (Scene.SURFACE * w + i * each + 0.5).toNumber();
                dc.setColor(_water[i], Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(0, y, w, h - y);
            }
            if (!_lit && _glow != 0) {
                drawGlint(dc, _glow);
            }
        } else if (k == 1 && _lit) {
            drawShafts(dc);
        } else if (k == 3 && _lit) {
            drawGlint(dc, _tint);
        } else if (k == 4) {                   // the surface from below: its underside, its skin, the crests lit
            dc.setColor(_underside, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(_under[0]);
            dc.fillPolygon(_under[1]);
            dc.setColor(_skin, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(_surfaceFill[0]);
            dc.fillPolygon(_surfaceFill[1]);
            dc.setColor(_crest, Graphics.COLOR_TRANSPARENT);
            var cw = Scene.CREST_W * w;
            var ch = Scene.CREST_H * w;
            for (var i = 0; i < _crests.size(); i++) {
                dc.fillEllipse(_crests[i][0], _crests[i][1], cw, ch);
            }
        } else if (k >= 5) {
            var r = k - 5;
            if (r == 0) {                      // black under the far line: the light goes no deeper
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
                dc.fillPolygon(_floorFill[0]);
                dc.fillPolygon(_floorFill[1]);
            }
            var strips = _lineFill[r];
            dc.setColor(colours[r + 1], Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(strips[0]);
            dc.fillPolygon(strips[1]);
        }
    }

    // The time's font, or the watch's own numerals while the graphics pool
    // has no room for it
    private function timeFont() as FontType {
        var font = Lib.Pool.font(_timeFont);
        return (font != null) ? font : Graphics.FONT_NUMBER_THAI_HOT;
    }

    // The time, with a black edge so that the light may pass behind it
    private function drawTime(dc as Dc, x as Number, y as Number, text as String, colour as Number, edge as Number) as Void {
        timePasses(dc, x, y, text, colour, edge, 0, 9);
    }

    // The time's passes `from` to before `to`: 0 to 7 its black edge, 8 the
    // time in its colour (drawn in that order, whichever frames they fall in)
    private function timePasses(dc as Dc, x as Number, y as Number, text as String, colour as Number, edge as Number,
                                from as Number, to as Number) as Void {
        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var d = (edge * 0.7071 + 0.5).toNumber();
        var dx = [edge, -edge, 0, 0, d, d, -d, -d] as Array<Number>;
        var dy = [0, 0, edge, -edge, d, -d, d, -d] as Array<Number>;
        var font = timeFont();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        for (var i = from; i < to && i < 8; i++) {
            dc.drawText(x + dx[i], y + dy[i], font, text, just);
        }
        if (to > 8 && colour != Graphics.COLOR_BLACK) {
            dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, font, text, just);
        }
    }

    // Climbing or sinking: over the glint, above the surface, where the
    // Sun's light comes in; black under it, so it reads over the glint
    private function drawChevron(dc as Dc) as Void {
        var s = sun;
        if (s == null || s.alt <= Lib.Solar.RISE_SET) {
            return;
        }
        var cx = Water.entry(s.x) * w;
        var cy = Scene.CHEVRON_Y * w;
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

    // Where the chevron stands, px: its centre's x, or null with the Sun down
    private function chevronX() as Float? {
        var s = sun;
        return (s == null || s.alt <= Lib.Solar.RISE_SET) ? null : (Water.entry(s.x) * w).toFloat();
    }

    // Where the Sun's count stands over the surface, px: its left edge, for
    // a count `total` wide. On the side of the Sun's next rising or setting
    // (it sets on the right, facing south), Scene.COUNT_X from the middle;
    // on the other side where the chevron stands there.
    function countLeft(total as Float, rises as Boolean, north as Boolean, chevron as Float?) as Float {
        var side = (rises ? -1 : 1) * (north ? -1 : 1);
        var x0 = inside((0.5 + side * Scene.COUNT_X) * w - total / 2.0, total);
        var clear = (Scene.CHEVRON + Scene.COUNT_CLEAR) * w;
        if (chevron != null && chevron + clear > x0 && chevron - clear < x0 + total) {
            x0 = inside((0.5 - side * Scene.COUNT_X) * w - total / 2.0, total);
        }
        return x0.toFloat();
    }

    // How far a count in em `em` px is raised, px: half what it grew, so that
    // its foot stays where it stands on the fēnix 8 (READ_EM of the width),
    // over the surface's crests, which a grown count's foot came within a
    // pixel of, or onto, on 390 and 360 px; it grows up, towards the rim,
    // where countReach() has it. None on the fēnix 8, nor for a smaller text size.
    private function countLift(em as Float) as Float {
        var up = (Lib.Ink.height(labelFace, em) - Lib.Ink.height(labelFace, Scene.READ_EM * w)) / 2.0;
        return (up > 0.0) ? up : 0.0;
    }

    // The farthest a count in em `em` px may reach from the middle, px: the
    // round screen's half-width at its top (raised by countLift), less COUNT_MARGIN
    private function countReach(em as Float) as Float {
        return Lib.Size.chord(w, h, (Scene.COUNT_Y * w - countLift(em) - Lib.Ink.height(labelFace, em) / 2.0).toNumber(), Scene.COUNT_MARGIN) / 2.0;
    }

    // A count's left edge `x0`, moved in where, `total` wide, it would reach
    // past the round screen at its top (on a smaller screen, where even the
    // fēnix 8's pixels are too wide there; never on the fēnix 8)
    private function inside(x0 as Float, total as Float) as Float {
        var middle = w / 2.0;
        if (x0 + total > middle + _countReach) {
            x0 = middle + _countReach - total;
        }
        if (x0 < middle - _countReach) {
            x0 = middle - _countReach;
        }
        return x0;
    }

    // The words: the Sun's count beside the chevron, over the surface (a
    // small rising or setting sun and the time until it, or its time on
    // the clock), while the third reading is the Sun; under the floor the
    // readings' row, and a third reading other than the Sun as the line
    // under it; or for a moment after a hold the look's name, alone where
    // the row stands
    private function drawWords(dc as Dc) as Void {
        if (Lib.Look.shown()) {
            Lib.Readings.own(null);
            dc.setColor(colours[Sets.TIME], Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, Lib.Ink.top(labelFace, labelFont, Lib.Readings.ROW_ALONE_Y * w, labelEm), labelFont,
                        Lib.Look.title(_look, _names), Graphics.TEXT_JUSTIFY_CENTER);
            return;
        }
        var s = sun;
        var count = sunCount();
        if (count != null && s != null && Extras.sunIsOwn()) {
            if (!count.equals(_countText)) {
                _countText = count;
                _countFont = _readFont;
                _countEm = _readEm;
                _countReach = countReach(_readEm);
                _countWidth = dc.getTextWidthInPixels(count, _readFont);
                if (_readFloorEm < _readEm && _readEm * (Scene.ICON + Scene.ICON_GAP) + _countWidth > 2.0 * (_countReach - Scene.COUNT_X * w)) {
                    // grown, it would reach past the screen at its place: at
                    // the fēnix 8's pixels (a smaller screen only), and moved
                    // in by countLeft if even that does
                    _countFont = _readFloor;
                    _countEm = _readFloorEm;
                    _countReach = countReach(_readFloorEm);
                    _countWidth = dc.getTextWidthInPixels(count, _readFloor);
                }
                _countLift = countLift(_countEm);
            }
            var em = _countEm;
            var icon = em * Scene.ICON;
            var total = icon + em * Scene.ICON_GAP + _countWidth;
            var x0 = countLeft(total.toFloat(), s.nextIsRise, s.north, chevronX());
            var cy = Scene.COUNT_Y * w - _countLift;
            var half = Lib.Ink.height(labelFace, em) / 2.0;
            dc.setColor(Scene.AMBER, Graphics.COLOR_TRANSPARENT);
            Lib.Icons.sun(dc, (x0 + icon / 2.0).toFloat(), (cy - em * Scene.ICON_LIFT).toFloat(), icon.toFloat(), s.nextIsRise);
            dc.drawText(x0 + icon + em * Scene.ICON_GAP, Lib.Ink.top(labelFace, _countFont, cy, em), _countFont, count, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setPenWidth(1);
            Lib.Readings.own([x0.toNumber(), (cy - half).toNumber(), (x0 + total).toNumber(), (cy + half).toNumber()] as Array<Number>);
        } else {
            Lib.Readings.own(null);
        }
        Extras.draw(dc, self, sun);
        Extras.label(dc, self);
    }

    // Whether standby's thin lines come near the time: its black edge (eight
    // passes of the numerals, a ninth of a frame's time) cuts them where they
    // pass behind it, and is black on black where none does. The lines and
    // the time shift together, so the clearance is this screen's.
    private function standbyEdge() as Boolean {
        var half = Graphics.getFontHeight(timeFont()) / 2 + 2 + 2;   // the numerals' cell, the edge's 2 px, a pixel's smoothing and one more
        var y = (Scene.TIME_Y * w).toNumber();
        var low = 0;
        for (var hh = 0; hh < _surfaceFill.size(); hh++) {          // the surface's line: each strip's first half
            var strip = _surfaceFill[hh];
            for (var k = 0; k < strip.size() / 2; k++) {
                low = (strip[k][1] > low) ? strip[k][1] : low;
            }
        }
        var high = h;
        for (var k = 0; k < nearTops.size(); k++) {
            high = (nearTops[k] < high) ? nearTops[k] : high;
        }
        return low >= y - half || high <= y + half;
    }

    // Standby: the time's outline, the surface and the floor's near line as
    // thin lines, all shifted this minute
    private function drawStandby(dc as Dc, text as String) as Void {
        var off = Lib.Aod.offset(minute, pen(Scene.SHIFT));
        shiftX = off[0];
        shiftY = off[1];
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setPenWidth(1);
        dc.setColor(Sets.scale(colours[Sets.FAR], Scene.STANDBY_SURFACE), Graphics.COLOR_TRANSPARENT);
        for (var h = 0; h < 2; h++) {                // a pixel's line along the surface's top: each strip's first half
            var strip = _surfaceFill[h];
            for (var k = 1; k < strip.size() / 2; k++) {
                dc.drawLine(strip[k - 1][0] + shiftX, strip[k - 1][1] + shiftY, strip[k][0] + shiftX, strip[k][1] + shiftY);
            }
        }
        dc.setColor(Sets.scale(colours[Sets.NEAR], Scene.STANDBY_LAND), Graphics.COLOR_TRANSPARENT);
        var xs = floorXs;
        var tops = nearTops;
        for (var k = 1; k < xs.size(); k++) {        // and along the near line's top
            dc.drawLine(xs[k - 1] + shiftX, tops[k - 1] + shiftY, xs[k] + shiftX, tops[k] + shiftY);
        }
        Extras.draw(dc, self, sun);
        var x = w / 2 + shiftX;
        var y = (Scene.TIME_Y * w).toNumber() + shiftY;
        if (_standbyEdge) {
            drawTime(dc, x, y, text, Graphics.COLOR_BLACK, 2);
        }
        Lib.Aod.drawHollowText(dc, x, y, timeFont(), text, Sets.scale(colours[Sets.TIME], Scene.STANDBY_INK),
                               Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
