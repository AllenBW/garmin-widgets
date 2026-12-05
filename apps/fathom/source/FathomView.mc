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
    private var _floorFill as Array<Array<Graphics.Point2D> > = [] as Array<Array<Graphics.Point2D> >;     // black under the far line: two halves
    private var _lineFill as Array<Array<Array<Graphics.Point2D> > > = [] as Array<Array<Array<Graphics.Point2D> > >;   // each line's two strips
    private var _bands as Array<Number> = [] as Array<Number>;   // the light's bands: x0, y0, x1, y1, pen, colour each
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
    // or a wake draws the whole face in its first frame
    private var _onSince as Number = -1;       // when the face started or woke; -1 once settled
    private var _onWhy as String = "start";
    private var _onFrames as Number = 0;
    private var _onSlowest as Number = 0;          // the slowest frame since the start or the wake, ms
    private var _skyTook as Number = 0;            // this frame's shares
    private var _sceneTook as Number = 0;
    private var _wordsTook as Number = 0;
    private var _timeTook as Number = 0;            // of the scene's, the time with its edge
    private var _layoutTook as Array<Number> = [] as Array<Number>;   // onLayout's: the font, the settings, the readings

    private var _readFont as FontType = Graphics.FONT_XTINY;   // the Sun's count
    private var _countText as String = "";
    private var _countWidth as Number = 0;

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
        w = dc.getWidth();
        h = dc.getHeight();
        rowY = Scene.ROW_Y * w;
        labelY = Scene.LABEL_Y * w;
        labelEm = Scene.LABEL_EM * w;
        labelFace = Lib.Ink.resolve(Lib.Ink.CONDENSED_BOLD);
        labelFont = Lib.Ink.font(labelFace, labelEm, Graphics.FONT_XTINY);
        _readFont = Lib.Ink.font(labelFace, Scene.READ_EM * w, Graphics.FONT_XTINY);
        _countText = "";
        var since = System.getTimer();
        _timeFont = WatchUi.loadResource(Rez.Fonts.Time) as WatchUi.FontResource;
        var fontTook = System.getTimer() - since;
        _edge = pen(Scene.EDGE);
        surfaceY = (Scene.SURFACE * w + 0.5).toNumber();
        // the surface and the floor, as the generator made them for this
        // width (gen_terrain.fathom_shapes): one load, no points made here
        var shapes = WatchUi.loadResource(Rez.JsonData.Shapes) as Dictionary;
        _surfaceFill = shapes["surface"] as Array<Array<Graphics.Point2D> >;
        _floorFill = shapes["black"] as Array<Array<Graphics.Point2D> >;
        _lineFill = shapes["lines"] as Array<Array<Array<Graphics.Point2D> > >;
        floorXs = shapes["xs"] as Array<Number>;
        nearTops = shapes["near"] as Array<Number>;
        _bands = [] as Array<Number>;
        _skyKey = -1;
        _key = [] as Array<Number>;
        since = System.getTimer();
        if (!_fixedLook) {
            reloadSettings();
        }
        var settingsTook = System.getTimer() - since;
        Lib.Icons.setWidth(w);
        since = System.getTimer();
        Extras.layout(self, w);
        _layoutTook = [fontTook, settingsTook, System.getTimer() - since] as Array<Number>;
    }

    function onEnterSleep() as Void {
        _awake = false;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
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
                is24 = Lib.Device.settings().is24Hour;   // getDeviceSettings is 27 ms a call on the fēnix 8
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
    function setClockLabel(clock as Boolean) as Void {
        _clockLabel = clock;
    }

    // For the tests: awake or standby, as on an AMOLED watch
    function setAwake(awake as Boolean) as Void {
        _awake = awake;
        _burnIn = true;
    }

    // For the tests: a look and a colour set, whatever is stored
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
    function light() as Array<Number> {
        return [_lit ? 1 : 0, _tint, _entry, _slant, _reach, _glow] as Array<Number>;
    }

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
            moon = (s.phase == Lib.SunPath.NIGHT && !standby) ? Lib.MoonPath.at(_lat, _lon, _now) : null;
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

    // The eleven shafts: each as Scene.BANDS quads, each as bright as the
    // light at its middle depth, widening a little as they fall
    private function drawShafts(dc as Dc, from as Number, to as Number) as Void {
        var b = _bands;
        var per = Scene.BAND_LEVELS.size() * 6;
        var last = (to * per < b.size()) ? to * per : b.size();
        for (var i = from * per; i < last; i += 6) {
            dc.setColor(b[i + 5], Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(b[i + 4]);
            dc.drawLine(b[i], b[i + 1], b[i + 2], b[i + 3]);
        }
        dc.setPenWidth(1);
    }

    // The bands of the light as it is now (sky, when it moves a step):
    // Scene.BANDS a shaft, left to right, each a line down its middle as
    // wide as the band is at its middle depth
    private function shafts() as Void {
        _bands = [] as Array<Number>;
        if (!_lit) {
            return;
        }
        // locals and plain arithmetic: a read of a member or a module, or a
        // call, is ten to twenty times a local's on the watch, and this is
        // 88 bands at every step the light moves
        var reach = _reach / 100.0 * w;
        var ln = Math.tan(Math.toRadians(_slant)).toFloat();
        var spread = Land.SHAFT_SPREAD / 100.0 / 0.75 / w;
        var k = w / Land.UNIT.toFloat();
        var levels = Scene.BAND_LEVELS;
        var count = levels.size();
        var band = Scene.BAND * reach;
        var top = surfaceY + 0.5;
        var at = Land.SHAFT_AT;
        var wides = Land.SHAFT_WIDE;
        var inks = Land.SHAFT_INK;
        var colour = _colour;
        var light = _strength * Water.LIGHT / 255.0;
        var cr = ((colour >> 16) & 0xFF) * light;
        var cg = ((colour >> 8) & 0xFF) * light;
        var cb = (colour & 0xFF) * light;
        var entry = _entry + 0.5;
        var out = new Array<Number>[at.size() * count * 6];
        var o = 0;
        for (var i = 0; i < at.size(); i++) {
            var x0 = entry + at[i] * k;
            var whole = wides[i] * k;
            var ink = inks[i];
            var r = cr * ink;
            var g = cg * ink;
            var bl = cb * ink;
            for (var j = 0; j < count; j++) {
                var a = j * band;
                var lv = levels[j];
                var wide = whole * (1.0 + spread * (a + band / 2.0));
                var rr = (r * lv).toNumber();
                var gg = (g * lv).toNumber();
                var bb = (bl * lv).toNumber();
                out[o] = (x0 + ln * a).toNumber();
                out[o + 1] = (top + a).toNumber();
                out[o + 2] = (x0 + ln * (a + band)).toNumber();
                out[o + 3] = (top + a + band).toNumber();
                out[o + 4] = (wide < 1.0) ? 1 : (wide + 0.5).toNumber();
                out[o + 5] = (((rr > 255) ? 255 : rr) << 16) | (((gg > 255) ? 255 : gg) << 8) | ((bb > 255) ? 255 : bb);
                o += 6;
            }
        }
        _bands = out;
    }

    // The glint on the surface: five steps of the same light
    private function drawGlint(dc as Dc, tint as Number) as Void {
        var levels = [0.12, 0.30, 0.50, 0.70, 0.90] as Array<Float>;
        var reach = [1.456, 1.097, 0.833, 0.597, 0.325] as Array<Float>;   // sqrt(-ln level)
        for (var i = 0; i < levels.size(); i++) {
            dc.setColor(Sets.scale(tint, levels[i]), Graphics.COLOR_TRANSPARENT);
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
        if (standby) {
            if (_now / 60 != _skyKey || was != standby) {
                _skyKey = _now / 60;
                sky();
            }
            drawStandby(dc, text);
            return;
        }
        shiftX = 0;
        shiftY = 0;
        var since = System.getTimer();
        if (_now / 60 != _skyKey || was != standby) {
            _skyKey = _now / 60;
            sky();
        }
        _skyTook = System.getTimer() - since;
        since = System.getTimer();
        drawScene(dc, text);
        drawChevron(dc);
        _sceneTook = System.getTimer() - since;
        since = System.getTimer();
        drawWords(dc);
        _wordsTook = System.getTimer() - since;
        timed(started);
    }

    // The whole face but the words, straight on the screen
    private function drawScene(dc as Dc, text as String) as Void {
        paint(dc);
        var since = System.getTimer();
        drawTime(dc, w / 2, (Scene.TIME_Y * w).toNumber(), text, colours[Sets.TIME], _edge);
        _timeTook = System.getTimer() - since;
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
            Lib.Timing.say("Fathom: " + _onWhy + " +" + (started - _onSince) + " ms: a frame of " + took + " ms, the sky " + _skyTook
                           + ", the scene " + _sceneTook + " (the time " + _timeTook + "), the words " + _wordsTook
                           + ((_layoutTook.size() > 0) ? "; before it the font " + _layoutTook[0] + ", the settings " + _layoutTook[1]
                                                         + ", the readings " + _layoutTook[2] : ""));
            _layoutTook = [] as Array<Number>;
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
        var n = Land.SHAFT_AT.size();
        if (k == 0) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            if (!_lit && _glow != 0) {
                drawGlint(dc, _glow);
            }
        } else if (k == 1 && _lit) {
            drawShafts(dc, 0, n / 2);
        } else if (k == 2 && _lit) {
            drawShafts(dc, n / 2, n);
        } else if (k == 3 && _lit) {
            drawGlint(dc, _tint);
        } else if (k == 4) {
            dc.setColor(colours[Sets.FAR], Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(_surfaceFill[0]);
            dc.fillPolygon(_surfaceFill[1]);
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
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        for (var i = from; i < to && i < 8; i++) {
            dc.drawText(x + dx[i], y + dy[i], _timeFont, text, just);
        }
        if (to > 8 && colour != Graphics.COLOR_BLACK) {
            dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, _timeFont, text, just);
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
        var x0 = (0.5 + side * Scene.COUNT_X) * w - total / 2.0;
        var clear = (Scene.CHEVRON + Scene.COUNT_CLEAR) * w;
        if (chevron != null && chevron + clear > x0 && chevron - clear < x0 + total) {
            x0 = (0.5 - side * Scene.COUNT_X) * w - total / 2.0;
        }
        return x0.toFloat();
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
                _countWidth = dc.getTextWidthInPixels(count, _readFont);
            }
            var em = Scene.READ_EM * w;
            var icon = em * Scene.ICON;
            var total = icon + em * Scene.ICON_GAP + _countWidth;
            var x0 = countLeft(total.toFloat(), s.nextIsRise, s.north, chevronX());
            var cy = Scene.COUNT_Y * w;
            var half = Lib.Ink.height(labelFace, em) / 2.0;
            dc.setColor(Scene.AMBER, Graphics.COLOR_TRANSPARENT);
            Lib.Icons.sun(dc, (x0 + icon / 2.0).toFloat(), cy.toFloat(), icon.toFloat(), s.nextIsRise);
            dc.drawText(x0 + icon + em * Scene.ICON_GAP, Lib.Ink.top(labelFace, _readFont, cy, em), _readFont, count, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setPenWidth(1);
            Lib.Readings.own([x0.toNumber(), (cy - half).toNumber(), (x0 + total).toNumber(), (cy + half).toNumber()] as Array<Number>);
        } else {
            Lib.Readings.own(null);
        }
        Extras.draw(dc, self, sun);
        Extras.label(dc, self);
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
        drawTime(dc, x, y, text, Graphics.COLOR_BLACK, 2);
        Lib.Aod.drawHollowText(dc, x, y, _timeFont, text, Sets.scale(colours[Sets.TIME], Scene.STANDBY_INK),
                               Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
