import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Contour: the time as high ground on a topographic map. Contour lines are
// isolines of the distance from the digits plus a fixed low-frequency
// terrain noise, so they wander like real ground and merge between the
// digits, and the digits stand solid on the summit. Sunlit, the set it
// begins with, lights the map from where the Sun really is (Light): the
// slopes facing it take its colour and their index contours grow heavier,
// those turned away darken, and the Sun rides the rim at its bearing; at
// night the Moon does. In the other sets every fifth line is an index
// contour in the set's accent and the rest grey, fading outward. The Sun's
// count is a label in the map's head, two readings stand under the map
// (Lib.Readings), and a third in the Sun's place is the line under them.
//
// A distance field is far beyond a watch face's budget, so the map is made
// offline (designs/gen_contour.py): the time sits in fixed slots with the
// colon on the centre line, and every hour's half of the map (left) and
// every minute's (right) is made per screen width, awake and standby, to
// join on the centre line whatever the time. A half is three bitmaps: a
// strip for its tens digit left of its cut, a strip for its units digit
// right of it (most of the ground belongs to the nearer digit alone, so the
// halves share these), and the half's own patch over them, opaque across
// the box where the strips are wrong (a clear pixel drawn into a paletted
// buffer came out black on the fēnix 8, where the simulator skipped it).
// A minute loads its patch and units strip.
//
// The colours (Palettes, Theme, Light): awake, a pixel is not a colour but
// a class (which way its ground faces, and how strong a line it is), and a
// set or a light is a palette of the classes' colours. Three ways, the
// first a watch allows: each of the six bitmaps is given the palette and
// drawn (PICTURES: nothing is copied or redrawn); or the six are drawn once
// into a buffer of the classes' own colours, which is then given the
// palette (BUFFER); or, with no room in the pool, the six are drawn as they
// are, which is Topo (PLAIN).
//
// Standby (always-on): the digits' outline and the first index contour,
// shifted each minute (Lib.Aod), 3.1 to 4.1 % of the screen lit at every
// size (designs/preview_contour.py --check), in every set.
class ContourView extends WatchUi.WatchFace {

    // The layout, as fractions of the width: the same names as
    // designs/preview_contour.py (the map's are in designs/gen_contour.py)
    private const READ_Y = 0.800;              // the reading's digits' ink centre
    private const READ_EM = 0.050;             // Roboto Condensed Regular
    private const READ_TRACK = 0.006;
    private const CLEAR_X = 0.016;             // the lines broken round the label, beyond its ink
    private const CLEAR_Y = 0.012;
    private const CLEAR_R = 0.008;
    private const SHIFT = 0.005;               // standby's minute shift, a step
    private const RIM = 0.474;                 // Sunlit: the Sun's (or the Moon's) dot on the rim at its bearing, north up
    private const BODY_R = 0.019;
    private const BODY_EDGE = 0.0066;          // the black ring round it
    private const BODY_CLEAR = 0.012;          // and how near a third reading's line it may come
    private const COUNT_Y = 0.150;             // the Sun's count: a label in the map's head, the lines broken round it
    private const COUNT_EM = 0.058;            // Roboto Condensed Bold, as the readings' row
    private const ICON = 0.70;                 // its small sun, in its em: as tall as the digits draw (Lib.Icons.sun is `s` tall,
    private const ICON_LIFT = 0.02;            // its arrow's tip to its horizon's foot), and lifted to their rows (measured at 360 to 454)
    private const ICON_GAP = 0.25;

    private var _w as Number = 454;
    private var _top as Number = 0;            // the layers' first row
    private var _hourCut as Number = 0;        // where the hours' half is cut, from its left edge
    private var _minuteCut as Number = 0;      // and the minutes', from the centre line
    private var _offsets as Array<Number> = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] as Array<Number>;   // the patches' places (Layers.offsets)
    private var _face as Number = Lib.Ink.CONDENSED_REGULAR;
    private var _font as FontType = Graphics.FONT_XTINY;
    private const LINE_EM = 0.064;             // the readings' bottom line (Lib.Readings), as every Terrain face's
    // Words sized for the wrist: the ems above on the fēnix 8, grown on a
    // smaller screen and for the wearer's text size (Lib.Size.grow) to no
    // more than these (the line's, Lib.Readings.LINE_MOST)
    private const READ_MOST = 0.070;           // a hold's look name: it grows up into the map, its foot where it was
    private const COUNT_MOST = 0.080;          // the Sun's count, in the middle of the map's head: room to spare
    private var _readEm as Float = 22.0;       // their ems as made, px
    private var _countEm as Float = 26.0;
    private var _lineEm as Float = 29.0;
    private var _labelLift as Float = 0.0;     // the look name raised by this, px, so that its foot stays clear of the row grown

    // The map's bitmaps in use and which they are: the hours' tens strip
    // (none for an hour alone), units strip and patch, then the minutes';
    // the six awake, then standby's six (each set held while the other is
    // drawn: a wake or a sleep then loads only what the minute changed, where
    // it loaded and decoded all six, some 60 ms on the watch, 2026-12-10)
    private const PARTS = 6;
    private const NONE = -2;                   // the key of a part that isn't drawn
    private var _parts as Array<BitmapResource?> = [null, null, null, null, null, null, null, null, null, null, null, null] as Array<BitmapResource?>;
    private var _keys as Array<Number> = [-1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1] as Array<Number>;
    // The ways to colour them (the comment above), and each part as a
    // bitmap of its own that takes a palette (PICTURES); the bitmaps
    // themselves are held, or the pool takes them back
    static const PICTURES = 0;
    static const BUFFER = 1;
    static const PLAIN = 2;
    private var _way as Number = PICTURES;
    private var _least as Number = PICTURES;   // for the tests: the first way tried
    private var _canon as Array<Number>? = null;   // the pictures' own colours (Palettes.canon), once they are needed
    private var _own as Array<Graphics.BufferedBitmap?> = [null, null, null, null, null, null, null, null, null, null, null, null] as Array<Graphics.BufferedBitmap?>;
    private var _ownRefs as Array<Graphics.BufferedBitmapReference?> = [null, null, null, null, null, null, null, null, null, null, null, null] as Array<Graphics.BufferedBitmapReference?>;

    // The colours: the look, the set it draws (Palettes), and for a set
    // other than Topo the map in that set's palette, awake and standby
    // (the bitmaps themselves are held, or the pool takes them back)
    private var _look as Number = Lib.Look.YOURS;
    private var _palette as Number = 0;
    private var _time as Number = 0;           // the time's colour (Theme.timeChosen): 0 the set's own
    private var _day as Number = 0;
    private var _title as String? = null;      // for the tests: a look's name held on
    private var _refs as Array<Graphics.BufferedBitmapReference?> = [null, null] as Array<Graphics.BufferedBitmapReference?>;
    private var _maps as Array<Graphics.BufferedBitmap?> = [null, null] as Array<Graphics.BufferedBitmap?>;
    private var _composed as Array<Number> = [-1, -1] as Array<Number>;   // what each set was last coloured as, awake and standby: the palette, the time's colour
    private var _litBy as Array? = null;       // and the light the Sunlit set was last coloured in (awake only)
    private var _failed as Array<Number?> = [null, null] as Array<Number?>;   // when the pool last had no room for each
    private var _drawn as Array<Boolean> = [false, false] as Array<Boolean>;    // whether each buffer holds this minute's map
    private const RETRY = 60000;               // a buffer the pool had no room for is tried again a minute on, not each frame

    // The readings
    private var _hour as Number = 10;
    private var _minute as Number = 37;
    private var _is24 as Boolean = false;
    private var _fixed as Boolean = false;     // the tests set them
    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;

    // The sky: the moment and the place, the Sun and at night the Moon,
    // and what lights the map (Light.of), worked out once a minute
    var sun as Lib.SunNow? = null;
    var moon as Lib.MoonNow? = null;
    private var _now as Number = 0;
    private var _dayStart as Number = 0;
    private var _lat as Float = 0.0;
    private var _lon as Float = 0.0;
    private var _located as Boolean = false;
    private var _placeKey as Number = -1;
    private var _skyKey as Number = -1;
    private var _light as Array? = null;
    private var _bold as Number = Lib.Ink.CONDENSED_BOLD;
    private var _countFont as FontType = Graphics.FONT_XTINY;
    private var _countText as String = "";
    private var _countWidth as Number = 0;

    // What turning on costs, for the watch's log: from the start or a wake
    // to the first lit frame and to the face settled (the six layers
    // loaded and, for a set other than Topo, the buffer drawn and given its
    // palette), and any slow frame between (the heavy parts' shares of it)
    const SLOW = 100;
    private var _onSince as Number = -1;            // when the face started or woke; -1 once settled
    private var _onWhy as String = "start";
    private var _onFrames as Number = 0;
    private var _onSlowest as Number = 0;          // the slowest frame since the start or the wake, ms
    private var _loadTook as Number = 0;
    private var _composeTook as Number = 0;
    private var _mapTook as Number = 0;
    private var _skyTook as Number = 0;
    private var _makeTook as Number = 0;       // the colours' shares: the bitmaps made from the pictures, the light worked out, the palettes handed over
    private var _lightTook as Number = 0;
    private var _handTook as Number = 0;
    private var _layoutTook as Array<Number> = [] as Array<Number>;   // onLayout's: the layers' places, the settings, the readings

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
        _w = dc.getWidth();
        _top = Layers.top(_w);
        _hourCut = Layers.hourCut(_w);
        _minuteCut = Layers.minuteCut(_w);
        _offsets = Layers.offsets(_w);
        _face = Lib.Ink.resolve(Lib.Ink.CONDENSED_REGULAR);
        _readEm = Lib.Readings.wordEm(_w, READ_EM * _w, READ_MOST * _w);
        _font = Lib.Ink.wordFont(_face, _w, READ_EM * _w, READ_MOST * _w, Graphics.FONT_XTINY);
        release();
        var placesTook = System.getTimer() - since;
        since = System.getTimer();
        reloadSettings();
        var settingsTook = System.getTimer() - since;
        since = System.getTimer();
        _bold = Lib.Ink.resolve(Lib.Ink.CONDENSED_BOLD);
        _countEm = Lib.Readings.wordEm(_w, COUNT_EM * _w, COUNT_MOST * _w);
        _countFont = Lib.Ink.wordFont(_bold, _w, COUNT_EM * _w, COUNT_MOST * _w, Graphics.FONT_XTINY);
        _countText = "";
        // the look name's foot where it stood on the fēnix 8, and as far
        // again as the row under it (with a reading on the line) grew: 0 there
        var row = Lib.Readings.EM * _w;
        _labelLift = (Lib.Ink.height(_face, _readEm) - Lib.Ink.height(_face, READ_EM * _w)) / 2.0
                     + (Lib.Ink.height(_bold, Lib.Readings.wordEm(_w, row, Lib.Readings.ROW_MOST * _w)) - Lib.Ink.height(_bold, row)) / 2.0;
        _lineEm = Lib.Readings.wordEm(_w, LINE_EM * _w, Lib.Readings.LINE_MOST * _w);
        Extras.layout(self, _w, _bold, Lib.Ink.wordFont(_bold, _w, LINE_EM * _w, Lib.Readings.LINE_MOST * _w, Graphics.FONT_XTINY), _lineEm);
        _layoutTook = [placesTook, settingsTook, System.getTimer() - since] as Array<Number>;
    }

    // The watch's face editor may be next: it is told the readings shown
    function onHide() as Void {
        if (Extras.untold) {
            Extras.tell();
        }
    }

    function onEnterSleep() as Void {
        if (Extras.untold) {
            Extras.tell();                     // once a start, when no frame waits for it
        }
        _awake = false;
        WatchUi.requestUpdate();
    }

    // First thing: the wake's first frame takes the watch's settings as held
    // (Lib.Device), not asked again (170 ms and more after a pause); standby's
    // minutes do too, the display in low power
    function onExitSleep() as Void {
        Lib.Device.woke();
        _awake = true;
        _onSince = System.getTimer();
        _onWhy = "wake";
        _onFrames = 0;
        _onSlowest = 0;
        WatchUi.requestUpdate();
    }

    // ------------------------------------------------------------ settings

    // The look and the map's colours, as set now: after a hold, a change in
    // the phone app, the watch's menu or the editor, and when the daily
    // look's day turns
    function reloadSettings() as Void {
        _look = Lib.Look.mode();
        _day = Lib.Look.today();
        var chosen = Theme.both(Palettes.SETS);
        _time = chosen[1];
        setPalette(Theme.palette(_look, chosen[0], _day));
    }

    // Draw in this palette (Palettes); the tests call it too
    function setPalette(palette as Number) as Void {
        _palette = palette;
        _composed = [-1, -1] as Array<Number>;
    }

    // For the tests: the time in one of Palettes.TIME_COLOURS (1 on), or
    // the set's own (0)
    function setTimeColour(time as Number) as Void {
        _time = time;
        setPalette(_palette);
    }

    // The time's colour drawn: the one chosen over the wearer's set and the
    // daily one; high visibility and low light keep their own (0)
    private function timeColour() as Number {
        return (_palette < Palettes.SETS) ? _time : 0;
    }

    // For the readings (Extras): standby, the minute of the day, and the
    // time's colour as drawn (the set's outline place, or the chosen colour)
    function standby() as Boolean {
        return !_awake && _burnIn;
    }

    function minuteOfDay() as Number {
        return _hour * 60 + _minute;
    }

    function ink() as Number {
        return Palettes.awakeTime(_palette, timeColour())[Palettes.AWAKE_AT];
    }

    // For the tests: a look's name held in the reading's place (null: none)
    function setTitle(title as String?) as Void {
        _title = title;
    }

    // ------------------------------------------------------------ readings

    private function refresh() as Void {
        if (_fixed) {
            return;
        }
        read();
    }

    (:live)
    private function read() as Void {
        var clock = System.getClockTime();
        _hour = clock.hour;
        _minute = clock.min;
        _now = Time.now().value();
        if (_now / 60 != _placeKey) {          // the watch's settings and the place, once a minute
            _dayStart = Time.today().value();
            // a start's first frame: as kept last time, asked afresh a frame after (Lib.Device.quick)
            var quick = (_placeKey == -1) ? Lib.Device.quick() : null;
            var where = null;
            if (quick != null) {
                _is24 = quick[0] as Boolean;
                where = Lib.Location.saved();
                _placeKey = -2;
                WatchUi.requestUpdate();
            } else {
                _placeKey = _now / 60;
                _is24 = Lib.Device.settings().is24Hour;   // 27 ms a call on the fēnix 8: asked awake, as held in standby and a wake's first frame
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
    // 77.6 W, five hours behind UTC; 10:37, or the evening or the night
    // (sample-low.jungle, sample-night.jungle)
    (:sample)
    private function read() as Void {
        var clock = sampleClock();
        _hour = clock[0];
        _minute = clock[1];
        _is24 = true;
        _dayStart = 1797310800;
        _now = _dayStart + _hour * 3600 + _minute * 60;
        _lat = 39.1;
        _lon = -77.6;
        _located = true;
    }

    (:dayshot)
    private function sampleClock() as Array<Number> {
        return [10, 37] as Array<Number>;
    }

    (:lowshot)
    private function sampleClock() as Array<Number> {
        return [16, 10] as Array<Number>;      // the Sun low in the south-west
    }

    (:nightshot)
    private function sampleClock() as Array<Number> {
        return [21, 5] as Array<Number>;       // the Moon up
    }

    // For the tests: a fixed time, nowhere known
    function setReadings(hour as Number, minute as Number, is24 as Boolean) as Void {
        _fixed = true;
        _hour = hour;
        _minute = minute;
        _is24 = is24;
        _located = false;
        _skyKey = -1;
    }

    // For the tests: a moment at a place (the clock's hour and minute with
    // it), or nowhere known
    function setMoment(now as Number, dayStart as Number, hour as Number, minute as Number, lat as Float, lon as Float,
                       located as Boolean) as Void {
        _fixed = true;
        _hour = hour;
        _minute = minute;
        _is24 = true;
        _now = now;
        _dayStart = dayStart;
        _lat = lat;
        _lon = lon;
        _located = located;
        _skyKey = -1;
    }

    // The Sun, the Moon by night, and what lights the map; once a minute,
    // awake (standby shows neither)
    private function sky() as Void {
        var key = _now / 60;
        if (key == _skyKey) {
            return;
        }
        _skyKey = key;
        if (!_located) {
            sun = null;
            moon = null;
            _light = null;
            return;
        }
        var s = Lib.SunPath.at(_lat, _lon, _now, _dayStart);
        sun = s;
        moon = (s.alt <= Lib.SunPath.TWILIGHT) ? Lib.MoonPath.seen(_lat, _lon, _now, s.alt, s.az) : null;
        _light = Light.of(s, moon);
    }

    // The Sun's count: how long until it next rises or sets ("6H 11M", NOW
    // in the last minute); null where it does neither, or nowhere is known
    function sunCount() as String? {
        var s = sun;
        var next = (s != null) ? s.next : null;
        if (next == null) {
            return null;
        }
        var m = (next - _now) / 60;
        return (m < 1) ? "NOW" : ((m >= 60) ? (m / 60) + "H " + (m % 60) + "M" : m + "M");
    }

    // For the tests: what lights the map now (Light.of)
    function light() as Array? {
        return _light;
    }

    // For the tests: awake or standby, as on an AMOLED watch
    function setAwake(awake as Boolean) as Void {
        _awake = awake;
        _burnIn = true;
    }

    // ------------------------------------------------------------ the map

    // Let go of the map (a new layout, or the tests between variants)
    function release() as Void {
        restore();
        for (var i = 0; i < 2 * PARTS; i++) {
            _parts[i] = null;
            _keys[i] = -1;
        }
        _way = _least;
        releaseMaps();
    }

    // A bitmap that took a palette let go, its own colours first: a bitmap
    // made from a picture shares the picture's palette, and the picture
    // keeps it when it is loaded again (the simulator, 2026-12-01: "Bitmap
    // source color cannot be found in the target palette" when one was then
    // drawn into a buffer of its own colours)
    private function letGo(i as Number) as Void {
        var b = _own[i];
        if (b != null) {
            try {
                if (_keys[i] >= 1000) {
                    b.setPalette(Palettes.standby(0));
                } else {
                    var canon = _canon;
                    if (canon == null) {
                        canon = Palettes.canon();
                        _canon = canon;
                    }
                    b.setPalette(canon);
                }
            } catch (e) {
            }
        }
        _own[i] = null;
        _ownRefs[i] = null;
    }

    private function restore() as Void {
        for (var i = 0; i < 2 * PARTS; i++) {
            letGo(i);
        }
    }

    // For the tests: the first way to try (PICTURES, BUFFER or PLAIN), and
    // the way in use
    function useWay(least as Number) as Void {
        _least = least;
        release();
    }

    function way() as Number {
        return _way;
    }

    private function releaseMaps() as Void {
        _maps = [null, null] as Array<Graphics.BufferedBitmap?>;
        _refs = [null, null] as Array<Graphics.BufferedBitmapReference?>;
        _failed = [null, null] as Array<Number?>;
        _drawn = [false, false] as Array<Boolean>;
        _composed = [-1, -1] as Array<Number>;
    }

    // For the tests: the buffers lost as if the pool had no room, whether
    // the awake one is held, and a minute on from their failing
    function dropBitmap() as Void {
        _maps = [null, null] as Array<Graphics.BufferedBitmap?>;
        _refs = [null, null] as Array<Graphics.BufferedBitmapReference?>;
        var now = System.getTimer();
        _failed = [now, now] as Array<Number?>;
        _drawn = [false, false] as Array<Boolean>;
        _composed = [-1, -1] as Array<Number>;
    }

    function hasBitmap() as Boolean {
        return _maps[0] != null;
    }

    function minuteOn() as Void {
        for (var i = 0; i < 2; i++) {
            var failed = _failed[i];
            if (failed != null) {
                _failed[i] = failed - RETRY;
            }
        }
    }

    // Whether part `i` must be loaded to be the one `key` names; the old
    // one is let go first, so no more than the six are ever held
    private function stale(i as Number, key as Number) as Boolean {
        if (_keys[i] == key && (_parts[i] != null || key == NONE)) {
            return false;
        }
        letGo(i);
        _parts[i] = null;
        _keys[i] = key;
        return true;
    }

    // The map's six bitmaps for the time, loaded when they change; whether
    // any did
    private function load(standby as Boolean) as Boolean {
        var s = standby ? 1000 : 0;
        var b = standby ? PARTS : 0;          // the set's first place
        var h = Spot.hour(_hour, _is24);
        var changed = false;
        if (stale(b + 0, h[1] ? NONE : s + h[0] / 10)) {
            if (!h[1]) {
                _parts[b + 0] = WatchUi.loadResource(Layers.hourTens(h[0] / 10, standby)) as BitmapResource;
            }
            changed = true;
        }
        if (stale(b + 1, s + h[0] % 10)) {
            _parts[b + 1] = WatchUi.loadResource(Layers.hourUnits(h[0] % 10, standby)) as BitmapResource;
            changed = true;
        }
        if (stale(b + 2, s + (h[1] ? 100 : 0) + h[0])) {
            _parts[b + 2] = WatchUi.loadResource(Layers.hourPatch(h[0], h[1], standby)) as BitmapResource;
            changed = true;
        }
        if (stale(b + 3, s + _minute / 10)) {
            _parts[b + 3] = WatchUi.loadResource(Layers.minuteTens(_minute / 10, standby)) as BitmapResource;
            changed = true;
        }
        if (stale(b + 4, s + _minute % 10)) {
            _parts[b + 4] = WatchUi.loadResource(Layers.minuteUnits(_minute % 10, standby)) as BitmapResource;
            changed = true;
        }
        if (stale(b + 5, s + _minute)) {
            _parts[b + 5] = WatchUi.loadResource(Layers.minutePatch(_minute, standby)) as BitmapResource;
            changed = true;
        }
        return changed;
    }

    // The six at (x, y): each half's strips side by side, its patch over
    // them at its kind's place; `own`: as the bitmaps that took the palette
    private function drawParts(dc as Dc, x as Number, y as Number, standby as Boolean, own as Boolean) as Void {
        var o = standby ? 6 : 0;
        var b = standby ? PARTS : 0;
        if (_parts[b] != null) {
            drawPart(dc, x, y, b, own);
        } else {
            o += 2;        // an hour alone
        }
        drawPart(dc, x + _hourCut, y, b + 1, own);
        drawPart(dc, x + _offsets[o], y + _offsets[o + 1], b + 2, own);
        x += _w / 2;
        o = standby ? 10 : 4;
        drawPart(dc, x, y, b + 3, own);
        drawPart(dc, x + _minuteCut, y, b + 4, own);
        drawPart(dc, x + _offsets[o], y + _offsets[o + 1], b + 5, own);
    }

    private function drawPart(dc as Dc, x as Number, y as Number, i as Number, own as Boolean) as Void {
        var b = own ? _own[i] : null;
        if (b != null) {
            dc.drawBitmap(x, y, b);
        } else {
            var part = Lib.Pool.picture(_parts[i]);
            if (part != null) {
                dc.drawBitmap(x, y, part);
            }
        }
    }

    // The classes' colours now (awake), or standby's eight: the set's, or
    // for Sunlit what the light makes of the lines' ink
    private function colours(standby as Boolean) as Array<Number> {
        var time = timeColour();
        if (standby) {
            return Palettes.standbyTime(_palette, time);
        }
        var set = Palettes.awakeTime(_palette, time);
        if (_palette == Palettes.LIT) {
            return Light.palette(_light, set[1], set, _w / 454.0);
        }
        return Palettes.spread(set, _w / 454.0);
    }

    // What the bitmaps are coloured as, and whether that has changed since
    // they last were (`fresh`: a part was loaded)
    private function recoloured(standby as Boolean, fresh as Boolean) as Boolean {
        var key = (_palette * 2 + (standby ? 1 : 0)) * 16 + timeColour();
        var lit = !standby && _palette == Palettes.LIT;
        var at = standby ? 1 : 0;
        if (!fresh && _composed[at] == key && (!lit || Light.same(_light, _litBy))) {
            return false;
        }
        _composed[at] = key;
        if (!standby) {
            _litBy = _light;
        }
        return true;
    }

    // PICTURES: each of the six as a bitmap of its own, made from its
    // picture when it is loaded, all given the palette when it changes.
    // False where a watch will not make one, or makes it with another size
    // of palette: the next way then.
    private function recolour(standby as Boolean, fresh as Boolean) as Boolean {
        var size = standby ? Palettes.STANDBY_COLOURS : Palettes.COLOURS;
        var since = System.getTimer();
        var from = standby ? PARTS : 0;
        var made = [false, false, false, false, false, false] as Array<Boolean>;
        var any = false;
        for (var i = from; i < from + PARTS; i++) {
            var part = _parts[i];
            if (part == null || _own[i] != null) {
                continue;
            }
            var picture = Lib.Pool.picture(part);       // a bitmap made from a reference with no room ends the app too
            if (picture == null) {
                return false;
            }
            made[i - from] = true;
            any = true;
            try {
                var ref = Graphics.createBufferedBitmap({:bitmapResource => picture as BitmapResource});
                var b = ref.get();
                var had = (b instanceof Graphics.BufferedBitmap) ? b.getPalette() : null;
                if (b instanceof Graphics.BufferedBitmap && had != null && had.size() == size) {
                    _ownRefs[i] = ref;
                    _own[i] = b;
                }
            } catch (e) {
            }
            if (_own[i] == null) {
                return false;
            }
        }
        _makeTook += System.getTimer() - since;
        // the colours changed: every bitmap takes them; else only those just
        // made (a new minute's two, where all six were given them again)
        var all = recoloured(standby, false);
        if (all || any) {
            since = System.getTimer();
            var palette = colours(standby);
            var lap = System.getTimer();
            _lightTook += lap - since;
            try {
                for (var i = from; i < from + PARTS; i++) {
                    var b = _own[i];
                    if (b != null && (all || made[i - from])) {
                        b.setPalette(palette);
                    }
                }
            } catch (e) {
                return false;
            }
            _handTook += System.getTimer() - lap;
        }
        return true;
    }

    // PICTURES would not do: the next way, the pictures in their own
    // colours again
    private function fallBack() as Void {
        restore();
        _way = BUFFER;
        _composed = [-1, -1] as Array<Number>;
        say("Contour: the six not coloured as pictures; a buffer");
    }

    (:debug)
    private function say(line as String) as Void {
        Lib.Timing.say(line);
    }

    (:release)
    private function say(line as String) as Void {
    }

    // BUFFER: the map in a buffer that has the classes' own colours, so the
    // bitmaps land in it class for class, then given the palette. Drawn
    // again only when the time or standby changed (`fresh`: a part was
    // loaded), given a palette again when the set or the light did. Null
    // when the pool has no room: the map is then drawn as it is.
    private function compose(standby as Boolean, fresh as Boolean) as Graphics.BufferedBitmap? {
        var i = standby ? 1 : 0;
        var canon = _canon;
        if (canon == null && !standby) {
            canon = Palettes.canon();
            _canon = canon;
        }
        var base = (standby || canon == null) ? Palettes.standby(0) : canon;
        var map = _maps[i];
        if (map == null) {
            var now = System.getTimer();
            var failed = _failed[i];
            if (failed != null && now - failed < RETRY) {
                return null;
            }
            var part = Lib.Pool.picture(_parts[i * PARTS + 1]);
            if (part == null) {
                return null;                // no room for the map's own pictures: the frame is the plain time's (Lib.Pool)
            }
            var tall = part.getHeight();
            part = null;                    // let go before the bitmap is made: it may need the room
            try {
                var ref = Graphics.createBufferedBitmap({:width => _w, :height => tall,
                                                         :palette => base, :colorDepth => 8});
                var b = ref.get();
                if (b instanceof Graphics.BufferedBitmap) {
                    map = b;
                    _refs[i] = ref;
                    _maps[i] = map;
                }
            } catch (e) {
                map = null;
            }
            _failed[i] = (map == null) ? now : null;
            if (map == null) {
                return null;
            }
            fresh = true;
        }
        var drawn = _drawn[i];
        if (fresh || !drawn) {
            var refusedAt = Lib.Pool.refusedAt;
            Lib.Pool.refusedAt = null;
            try {
                map.setPalette(base);
                var dc = map.getDc();
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
                dc.clear();
                drawParts(dc, 0, 0, standby, false);
            } catch (e) {
                // a picture that is not in its own colours (one coloured as
                // a picture before the pool ran short): drawn as they are
                _way = PLAIN;
                say("Contour: the six not drawn into a buffer; as they are");
                Lib.Pool.refusedAt = refusedAt;
                return null;
            }
            var hole = Lib.Pool.refusedAt != null;
            Lib.Pool.refusedAt = refusedAt;
            if (hole) {
                // room for the buffer but not for a picture beside it: let
                // go of, and the six drawn as they are, one at a time
                _maps[i] = null;
                _refs[i] = null;
                _drawn[i] = false;
                _failed[i] = System.getTimer();
                return null;
            }
            _drawn[i] = true;
            _drawn[1 - i] = false;
            fresh = true;
        }
        if (recoloured(standby, fresh)) {
            map.setPalette(colours(standby));
        }
        return map;
    }

    // ------------------------------------------------------------ drawing

    function onUpdate(dc as Dc) as Void {
        var started = System.getTimer();
        refresh();
        if (_look == Lib.Look.DAILY && !_fixed && Lib.Look.today() != _day) {
            reloadSettings();
        }
        if (Lib.Pool.plain(dc, !_awake && _burnIn)) {
            release();              // something of the face's had no room in the graphics pool: the time alone, for a minute
            return;
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        var standby = !_awake && _burnIn;
        var since = System.getTimer();
        if (!standby) {
            sky();
        }
        _skyTook += System.getTimer() - since;
        since = System.getTimer();
        var fresh = load(standby);
        _loadTook += System.getTimer() - since;
        since = System.getTimer();
        if (fresh) {
            _drawn = [false, false] as Array<Boolean>;
        }
        var refusedAt = Lib.Pool.refusedAt;
        if (_way == PICTURES && !recolour(standby, fresh)) {
            fallBack();
            fresh = true;
            Lib.Pool.refusedAt = refusedAt;     // a buffer, or the six as they are, may well have room: no plain time for this
        }
        var map = (_way == BUFFER) ? compose(standby, fresh) : null;
        _composeTook += System.getTimer() - since;
        var dx = 0;
        var dy = 0;
        if (standby) {
            var off = Lib.Aod.offset(_minute, pen(SHIFT));
            dx = off[0];
            dy = off[1];
        }
        since = System.getTimer();
        var coloured = _way == PICTURES || map != null;
        if (map != null) {
            dc.drawBitmap(dx, _top + dy, map);
        } else {
            drawParts(dc, dx, _top + dy, standby, _way == PICTURES);
        }
        _mapTook += System.getTimer() - since;
        var set = coloured ? _palette : 0;
        if (!standby) {
            drawCount(dc, set);
        }
        Lib.Readings.draw(dc);                 // awake only
        if (!standby) {
            var title = _title;
            if (title == null && Lib.Look.shown()) {
                title = Lib.Look.title(_look, Palettes.NAMES);
            }
            if (title != null) {                   // a hold's look name, at the map's foot
                drawLabel(dc, title, set);
            }
            Lib.Readings.line(dc);
            if (coloured) {
                drawBody(dc);
            }
        } else if (Lib.Pool.plain(dc, true)) {
            release();              // refused in this frame, the only one this minute: the time alone over it
        }
        timed(started);
    }

    // For the tests: whether the face is still turning on (a start or a
    // wake not yet settled)
    function settling() as Boolean {
        return _onSince >= 0;
    }

    // The watch's log (GARMIN/Apps/LOGS): how long the face took to turn on.
    // Everything is done on the first frame, so it settles there.
    (:debug)
    private function timed(started as Number) as Void {
        if (_onSince < 0) {
            zero();
            return;
        }
        var now = System.getTimer();
        var took = now - started;
        if (_onFrames == 0 || took >= SLOW) {
            Lib.Timing.say("Contour: " + _onWhy + " +" + (started - _onSince) + " ms: a frame of " + took + " ms, loads " + _loadTook
                           + ", the sky " + _skyTook + ", the colours " + _composeTook + " (made " + _makeTook + ", the light "
                           + _lightTook + ", handed over " + _handTook + "), the map drawn " + _mapTook
                           + ", the set " + _palette + ", way " + _way
                           + ((_layoutTook.size() == 3) ? "; before it the places " + _layoutTook[0] + ", the settings " + _layoutTook[1]
                                                          + ", the readings " + _layoutTook[2] : ""));
            _layoutTook = [] as Array<Number>;
        }
        _onFrames++;
        _onSlowest = (took > _onSlowest) ? took : _onSlowest;
        zero();
        Lib.Timing.say("Contour: " + _onWhy + ": settled in " + (now - _onSince) + " ms, " + _onFrames + " frames" + ", the slowest " + _onSlowest + " ms");
        _onSince = -1;
    }

    (:release)
    private function timed(started as Number) as Void {
    }

    // The heavy parts' shares, from the next frame
    private function zero() as Void {
        _loadTook = 0;
        _composeTook = 0;
        _mapTook = 0;
        _skyTook = 0;
        _makeTook = 0;
        _lightTook = 0;
        _handTook = 0;
    }

    // The Sun's count while the third reading is the Sun: a small rising or
    // setting sun and how long until it, centred in the map's head in the
    // set's accent, the lines broken round it as a map breaks them for a
    // label. The readings are told where it is (a hold there opens the
    // Sun's widget).
    private function drawCount(dc as Dc, set as Number) as Void {
        var s = sun;
        var text = sunCount();
        if (s == null || text == null || !Extras.sunIsOwn()) {
            Lib.Readings.own(null);
            return;
        }
        if (!text.equals(_countText)) {
            _countText = text;
            _countWidth = dc.getTextWidthInPixels(text, _countFont);
        }
        var w = _w.toFloat();
        var em = _countEm;
        var icon = em * ICON;
        var total = icon + em * ICON_GAP + _countWidth;
        var x0 = w / 2.0 - total / 2.0;
        var mid = COUNT_Y * w;
        var high = Lib.Ink.height(_bold, em);
        var half = ((high > icon) ? high : icon) / 2.0;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x0 - CLEAR_X * w, mid - half - CLEAR_Y * w, total + 2 * CLEAR_X * w, 2 * half + 2 * CLEAR_Y * w, CLEAR_R * w);
        dc.setColor(Palettes.ACCENT[set], Graphics.COLOR_TRANSPARENT);
        Lib.Icons.sun(dc, (x0 + icon / 2.0).toFloat(), (mid - em * ICON_LIFT).toFloat(), icon.toFloat(), s.nextIsRise);
        dc.drawText(x0 + icon + em * ICON_GAP, Lib.Ink.top(_bold, _countFont, mid, em), _countFont, text, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setPenWidth(1);
        Lib.Readings.own([(x0 - CLEAR_X * w).toNumber(), (mid - half - CLEAR_Y * w).toNumber(), (x0 + total + CLEAR_X * w).toNumber(),
                          (mid + half + CLEAR_Y * w).toNumber()] as Array<Number>);
    }

    // Whether the dot at (cx, cy) comes within BODY_CLEAR of the line under
    // the row, which reaches from `left` to `right`
    function bodyHits(cx as Float, cy as Float, left as Number, right as Number) as Boolean {
        var r = (BODY_R + BODY_EDGE + BODY_CLEAR) * _w;
        var half = _lineEm / 2.0;
        return cx + r > left && cx - r < right && cy + r > Lib.Readings.LINE_Y * _w - half && cy - r < Lib.Readings.LINE_Y * _w + half;
    }

    // Sunlit: what lights the map, on the rim at its bearing (north up):
    // the Sun in its own colour, the Moon pale; neither under the horizon,
    // nor where a third reading's line stands (the dot gives way to it)
    private function drawBody(dc as Dc) as Void {
        var lit = _light;
        if (_palette != Palettes.LIT || lit == null || (lit[4] as Number) < 0) {
            return;
        }
        var a = Math.toRadians(lit[0] as Float);
        var cx = (_w / 2.0 + Math.sin(a) * RIM * _w).toFloat();
        var cy = (_w / 2.0 - Math.cos(a) * RIM * _w).toFloat();
        var form = Lib.Readings.forms[Lib.Readings.LINE];
        if (form != Lib.Readings.NONE && form != Lib.Readings.OWN && bodyHits(cx, cy, Lib.Readings.lefts[Lib.Readings.LINE],
                                                                              Lib.Readings.rights[Lib.Readings.LINE])) {
            return;
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, (BODY_R + BODY_EDGE) * _w);
        dc.setColor(lit[4] as Number, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, BODY_R * _w);
    }

    private function pen(frac as Float) as Number {
        var p = (frac * _w + 0.5).toNumber();
        return (p < 1) ? 1 : p;
    }

    // After a hold the look's name, centred over the map's foot, the lines
    // broken round it as a map breaks them for a label, in the colours of
    // palette `set`.
    private function drawLabel(dc as Dc, text as String, set as Number) as Void {
        var chars = text.toCharArray();
        var n = chars.size();
        var widths = new Array<Number>[n];
        var textW = 0.0;
        for (var i = 0; i < n; i++) {
            widths[i] = dc.getTextWidthInPixels(chars[i].toString(), _font);
            textW += widths[i];
        }
        var w = _w.toFloat();
        var track = READ_TRACK * w;
        textW += track * (n - 1);
        var total = textW;
        var x0 = w / 2.0 - total / 2.0;
        var em = _readEm;
        var mid = READ_Y * w - _labelLift;
        var half = Lib.Ink.height(_face, em) / 2.0;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x0 - CLEAR_X * w, mid - half - CLEAR_Y * w, total + 2 * CLEAR_X * w,
                                2 * half + 2 * CLEAR_Y * w, CLEAR_R * w);

        var x = x0;
        var top = Lib.Ink.top(_face, _font, mid, em);
        dc.setColor(Palettes.READING[set], Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < n; i++) {
            dc.drawText(x, top, _font, chars[i].toString(), Graphics.TEXT_JUSTIFY_LEFT);
            x += widths[i] + track;
        }
    }
}
