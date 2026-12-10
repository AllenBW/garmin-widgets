import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Map: the time is the summit of a trail map, north up. Its contours are
// lit from the real light's bearing, as Tanaka lit his: bright and heavier
// on the slopes that face it, faint on those that face away (Light). The
// Sun lights it while it is above -6 degrees, amber, orange when low; then
// the Moon, blue-grey and as strong as it is lit; then the land is dim.
// The Sun itself is a small dot in a band at the rim, at its true bearing,
// on the bezel at the horizon and further in the higher it stands, with a
// chevron following it round that says whether it climbs or sinks; at
// night the Moon stands there in its actual phase and lean. The next
// sunrise or sunset is printed in a contour near the bottom, as a map
// prints an elevation.
//
// The land is one picture whose colours are classes of pixel (Land,
// generated), held as a paletted bitmap (Relief) and relit once a minute by
// handing it a new palette: nothing is redrawn. An update is that bitmap,
// the time, the label and the Sun's dot and chevron, about twenty calls.
//
// Standby (always-on): the time's outline, one index contour of the land
// (the same bitmap with a palette that is black but for it) and a hairline
// ring where the Sun is, shifted each minute (Lib.Aod), about 2 % of the
// screen lit (designs/preview_map.py --check).
//
// The public fields are what Extras may read (ExtrasFree.mc).
class MapView extends WatchUi.WatchFace {

    // The layout, set in onLayout
    var w as Number = 454;
    var h as Number = 454;
    var labelX as Float = 0.0;                 // the Sun's label's middle, px, in its break in the land
    var labelY as Float = 0.0;
    var labelAngle as Float = 0.0;             // its baseline, degrees anticlockwise from 3 o'clock
    var labelEm as Float = 0.0;                // its em, px
    var labelFace as Number = Lib.Ink.CONDENSED_BOLD;
    var labelFont as FontType = Graphics.FONT_XTINY;

    // The state an update draws
    var standby as Boolean = false;
    var shiftX as Number = 0;                  // standby's shift this minute
    var shiftY as Number = 0;
    var colours as Array<Number> = Land.SETS[0];   // ink, time, label (Sets)
    var hour as Number = 10;
    var minute as Number = 37;
    var is24 as Boolean = true;
    var sun as Lib.SunNow? = null;             // null until a location is known
    var moon as Lib.MoonNow? = null;           // at night, awake
    var light as Array? = null;                // what lights the land (Light.of): [bearing, strength, colour], or null

    private var _timeFont as FontType = Graphics.FONT_NUMBER_THAI_HOT;
    private var _relief as Relief? = null;
    private var _least as Number = Relief.FROM_PICTURE;
    private var _palette as Array<Number> = new Array<Number>[Land.COLOURS];
    private var _relit as Boolean = false;     // the land has this minute's palette
    private var _landOk as Boolean = false;    // and it took it
    private var _later as Float = 0.0;         // the Sun's bearing in two minutes: which way round it goes
    // A start's or a wake's first frame is the land and the time (the time
    // lit first): the land as it was last lit awake (unlit at a start), and
    // the sky, the light, the label and the Sun's dot worked out and drawn
    // from the next frame. The sky and the relight are a third of a frame
    // that also makes the land.
    private var _late as Boolean = true;
    private var _lastLight as Array? = null;   // the light the land was last lit in awake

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

    // What turning on costs, for the watch's log: from the start or a wake
    // to the first lit frame and to the face settled (the land made and
    // lit), and any slow frame between (the heavy parts' shares of it)
    const SLOW = 100;
    private var _onSince as Number = -1;            // when the face started or woke; -1 once settled
    private var _onWhy as String = "start";
    private var _onFrames as Number = 0;
    private var _onSlowest as Number = 0;          // the slowest frame since the start or the wake, ms
    private var _skyTook as Number = 0;
    private var _makeTook as Number = 0;
    private var _lightTook as Number = 0;
    private var _paletteTook as Number = 0;
    private var _readTook as Number = 0;
    private var _loadTook as Number = 0;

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
        labelX = (Land.LABEL_X * w).toFloat();
        labelY = (Land.LABEL_Y * w).toFloat();
        labelAngle = Land.LABEL_ANGLE.toFloat();
        labelEm = (Scene.LABEL_EM * w).toFloat();
        labelFace = Lib.Ink.resolve(Lib.Ink.CONDENSED_BOLD);
        labelFont = Lib.Ink.font(labelFace, labelEm, Graphics.FONT_XTINY);
        Lib.Icons.setWidth(w);                 // the sun icon's line weights
        var since = System.getTimer();
        _timeFont = WatchUi.loadResource(Rez.Fonts.Time) as WatchUi.FontResource;
        _loadTook += System.getTimer() - since;
        _relief = null;
        _relit = false;
        _skyKey = -1;
        if (!_fixedLook) {
            reloadSettings();
        }
        Extras.layout(self, w);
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
        _late = true;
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
        colours = Sets.withTime(Sets.colours(_look, Sets.chosen(sets.size()), _day, sets), _look, Sets.timeChosen());
        _relit = false;
    }

    // The land is relit at the next update
    function invalidate() as Void {
        _relit = false;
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
        is24 = System.getDeviceSettings().is24Hour;
        _now = Time.now().value();
        _dayStart = Time.today().value();
        if (_now / 60 != _placeKey) {          // the place, once a minute
            _placeKey = _now / 60;
            var where = Lib.Location.get();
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

    // The Sun's label: how long until its next rising or setting (the
    // default), or its time on the clock, the number only (a rising or
    // setting sun is drawn beside it: sun.nextIsRise); null with no next one
    function sunLabel() as String? {
        var s = sun;
        var next = (s != null) ? s.next : null;
        if (s == null || next == null) {
            return null;
        }
        var zone = _zone;
        return _clockLabel ? ((zone != null) ? Scene.clock(next + zone, is24) : Lib.Fmt.clockAt(next))
                           : Scene.countdown(next - _now);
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
    function setLook(look as Number, set as Number, day as Number) as Void {
        _fixedLook = true;
        _look = look;
        _day = day;
        _names = Sets.names();
        colours = Sets.colours(look, set, day, Sets.all());
        _relit = false;
    }

    // For the tests, after setLook: the time in one of Land.TIME_COLOURS
    // (1 on), or the set's own (0)
    function setTimeColour(time as Number) as Void {
        colours = Sets.withTime(colours, _look, time);
        _relit = false;
    }

    // For the tests: make the land from this way on (Relief.FROM_PICTURE,
    // DRAWN_IN, or NONE for a pool with no room), at the next update
    function useLand(least as Number) as Void {
        _least = least;
        _relief = null;
        _relit = false;
    }

    // For the tests: how the land was made (Relief's), or -1 before it was,
    // and whether it took this minute's palette
    function landHow() as Number {
        var relief = _relief;
        return (relief != null) ? relief.how : -1;
    }

    function landLit() as Boolean {
        return _landOk;
    }

    // Let go of the bitmap (a new layout, or the tests between variants)
    function release() as Void {
        _relief = null;
        _relit = false;
    }

    // ------------------------------------------------------------ the sky and the light

    // The Sun (and at night the Moon) for this minute, and what lights the land
    private function sky() as Void {
        if (!_located) {
            sun = null;
            moon = null;
            light = null;
            return;
        }
        var s = Lib.SunPath.at(_lat, _lon, _now, _dayStart);
        sun = s;
        moon = (s.phase == Lib.SunPath.NIGHT && !standby) ? Lib.MoonPath.seen(_lat, _lon, _now, s.alt, s.az) : null;
        _later = s.az;
        if (!standby && s.alt > Lib.Solar.RISE_SET) {
            _later = Lib.Solar.altAz(_lat, _lon, _now + 120)[1];
        }
        light = standby ? null : Light.of(s, moon);
    }

    // The land's bitmap, made if it isn't and given this minute's palette
    // if it hasn't been; null where there is none
    private function land() as Graphics.BufferedBitmap? {
        var relief = _relief;
        if (relief == null || (relief.how == Relief.NONE && !_relit)) {   // no room: tried again each minute
            var since = System.getTimer();
            relief = new Relief(w, _least);
            _makeTook += System.getTimer() - since;
            _relief = relief;
            _relit = false;
        }
        if (!_relit) {
            var since = System.getTimer();
            if (standby) {
                Light.standby(_palette, colours[Sets.INK]);
            } else {
                var lit = _late ? _lastLight : light;
                Light.palette(_palette, lit, colours[Sets.INK]);
                _lastLight = lit;
            }
            var lit = System.getTimer();
            _lightTook += lit - since;
            _landOk = relief.relight(_palette);
            _paletteTook += System.getTimer() - lit;
            _relit = true;
        }
        return _landOk ? relief.bitmap() : null;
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
        var first = _late && !standby;
        if (first) {                           // the sky on the next frame
            _skyKey = -1;
            if (was != standby) {              // out of standby's palette
                _relit = false;
            }
        } else if (_now / 60 != _skyKey || was != standby) {
            var since = System.getTimer();
            _skyKey = _now / 60;
            sky();
            _relit = false;
            _skyTook += System.getTimer() - since;
        }
        var bitmap = land();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        var text = Scene.clock(hour * 3600 + minute * 60, is24);
        if (standby) {
            drawStandby(dc, text, bitmap);
            timed(started, false);
            return;
        }
        shiftX = 0;
        shiftY = 0;
        if (bitmap != null) {
            dc.drawBitmap(0, 0, bitmap);
        } else {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
        }
        var since = System.getTimer();
        if (!first) {
            Extras.draw(dc, self, sun);
        }
        _readTook += System.getTimer() - since;
        dc.setColor(colours[Sets.TIME], Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, (Land.TIME_Y * w).toNumber(), _timeFont, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        if (first) {
            _late = false;
            WatchUi.requestUpdate();
        } else {
            drawLabel(dc);
            drawSky(dc);
        }
        timed(started, first);
    }

    // For the tests: whether the face is still turning on (a start or a
    // wake not yet settled)
    function settling() as Boolean {
        return _onSince >= 0;
    }

    // The watch's log (GARMIN/Apps/LOGS): how long the face took to turn on
    (:debug)
    private function timed(started as Number, first as Boolean) as Void {
        if (_onSince < 0) {
            zero();
            return;
        }
        var now = System.getTimer();
        var took = now - started;
        if (_onFrames == 0 || took >= SLOW) {
            Lib.Timing.say("Map: " + _onWhy + " +" + (started - _onSince) + " ms: a frame of " + took + " ms, the sky " + _skyTook
                           + ", the land made " + _makeTook + ", its light " + _lightTook + ", setPalette " + _paletteTook
                           + ", readings " + _readTook + ", loads " + _loadTook);
        }
        _onFrames++;
        _onSlowest = (took > _onSlowest) ? took : _onSlowest;
        zero();
        if (_relit && !first) {
            Lib.Timing.say("Map: " + _onWhy + ": settled in " + (now - _onSince) + " ms, " + _onFrames + " frames" + ", the slowest " + _onSlowest + " ms");
            _onSince = -1;
        }
    }

    (:release)
    private function timed(started as Number, first as Boolean) as Void {
    }

    // The heavy parts' shares, from the next frame
    private function zero() as Void {
        _skyTook = 0;
        _makeTook = 0;
        _lightTook = 0;
        _paletteTook = 0;
        _readTook = 0;
        _loadTook = 0;
    }

    // The next sunrise or sunset printed in its contour, or for a moment
    // after a hold the look's name
    private function drawLabel(dc as Dc) as Void {
        if (Extras.label(dc, self)) {          // a face built on this one drew this line itself
            return;
        }
        var text = null;
        var colour = colours[Sets.LABEL];
        var s = sun;
        if (Lib.Look.shown()) {
            text = Lib.Look.title(_look, _names);
            colour = colours[Sets.TIME];
            s = null;
        } else {
            text = sunLabel();
        }
        if (text == null) {
            return;
        }
        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        var font = labelFont;
        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var angled = (dc has :drawAngledText) && (font instanceof Graphics.VectorFont);
        var x = labelX;
        var y = labelY;
        if (s != null) {
            // a rising or setting sun before the number, the pair centred on
            // the label's middle along its baseline
            var icon = (Scene.SUN_ICON * labelEm).toFloat();
            var gap = (Scene.SUN_GAP * w).toFloat();
            var textW = dc.getTextWidthInPixels(text, font);
            var half = (icon * 1.04 + gap + textW) / 2.0;   // 1.04: the icon's horizon, end to end
            var a = angled ? Math.toRadians(labelAngle) : 0.0;
            var ax = Math.cos(a).toFloat();
            var ay = -Math.sin(a).toFloat();
            var along = icon * 0.52 - half;
            var lift = (Scene.SUN_LIFT * labelEm).toFloat();   // up from the baseline, (ay, -ax), to the capitals' middle
            Lib.Icons.sun(dc, x + ax * along + ay * lift, y + ay * along - ax * lift, icon, s.nextIsRise);
            along = half - textW / 2.0;
            x += ax * along;
            y += ay * along;
        }
        if (angled) {
            dc.drawAngledText(x, y, font as Graphics.VectorFont, text, just, labelAngle);
        } else {
            dc.drawText(x, y, font, text, just);
        }
    }

    // The Sun in its band with its chevron, or at night the Moon
    private function drawSky(dc as Dc) as Void {
        var s = sun;
        if (s == null) {
            return;
        }
        if (s.alt > Lib.Solar.RISE_SET) {
            var r = Scene.bandR(s.alt, _lat);
            var x = Scene.onMapX(r, s.az) * w;
            var y = Scene.onMapY(r, s.az) * w;
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x, y, (Scene.SUN_R + Scene.SUN_EDGE) * w);
            dc.setColor(Scene.sunColour(s.alt), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x, y, Scene.SUN_R * w);
            var turn = Scene.chevronAz(s.az, _later);
            drawChevron(dc, Scene.onMapX(r, turn) * w, Scene.onMapY(r, turn) * w, s.climbing);
            return;
        }
        var m = moon;
        if (m == null || m.alt <= 0.0) {
            return;
        }
        var r = Scene.bandR(m.alt, _lat);
        var cx = Scene.onMapX(r, m.az) * w;
        var cy = Scene.onMapY(r, m.az) * w;
        var mr = (Scene.MOON_R * w).toFloat();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, mr + Scene.MOON_EDGE * w);
        var lit = Scene.moon(cx, cy, mr, m.phase, m.tilt);
        if (lit != null) {
            dc.setColor(Scene.MOON, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(lit);
        }
        dc.setColor(Scene.MOON_RIM, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawCircle(cx, cy, mr);
    }

    // Climbing or sinking, behind the Sun on its way round: black under it,
    // so it reads over anything
    private function drawChevron(dc as Dc, cx as Float, cy as Float, climbing as Boolean) as Void {
        var k = climbing ? -1 : 1;
        var half = Scene.CHEVRON * w;
        var ends = cy - k * Scene.CHEVRON_ENDS * w;
        var tip = cy + k * Scene.CHEVRON_TIP * w;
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

    // Standby: one index contour of the land, a hairline ring where the Sun
    // is and the time's outline, all shifted this minute
    private function drawStandby(dc as Dc, text as String, bitmap as Graphics.BufferedBitmap?) as Void {
        var off = Lib.Aod.offset(minute, pen(Scene.SHIFT));
        shiftX = off[0];
        shiftY = off[1];
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (bitmap != null) {
            dc.drawBitmap(shiftX, shiftY, bitmap);
        }
        var s = sun;
        if (s != null && s.alt > Lib.Solar.RISE_SET) {
            var r = Scene.bandR(s.alt, _lat);
            dc.setColor(Scene.RING, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(1);
            dc.drawCircle(Scene.onMapX(r, s.az) * w + shiftX, Scene.onMapY(r, s.az) * w + shiftY, Scene.SUN_R * w);
        }
        Extras.draw(dc, self, s);
        Lib.Aod.drawHollowText(dc, w / 2 + shiftX, (Land.TIME_Y * w).toNumber() + shiftY, _timeFont, text,
                               Light.scale(colours[Sets.TIME], Scene.STANDBY_INK), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
