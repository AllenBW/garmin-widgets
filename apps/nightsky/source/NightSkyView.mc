import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Night Sky: the real sky over the watch. The bezel is the horizon, the
// centre is straight up, north at the top and east on the left, the way a
// sky looks when you lie back and look at it. Stars to magnitude 3.6 with
// the familiar constellation lines, the Moon with its phase, Venus, Mars,
// Jupiter and Saturn, and by day the Sun. All of it rotates with the
// sidereal clock, from the last known location, with no network.
//
// The colours are the sky's (Skies: the sky and the time colour chosen, or
// the look's; red light keeps the eyes dark-adapted), the first sky the
// face's own.
//
// Once a minute the sky is worked out and its stars placed, in a frame of
// their own; the frame after draws it, straight to the screen, and once it
// has stood a second it is kept in a full-screen bitmap, so a wake in the
// same minute, and every frame after, is that bitmap with the time and the
// date over it. A start's first frame is the horizon and the time alone; a
// wake's first is the sky as kept (a minute or two old at most: it has
// turned a degree), and the new sky follows.
//
// Always-on: the twenty brightest stars up right now as single dim dots,
// and the hollow time, shifted a few pixels each minute.
class NightSkyView extends WatchUi.WatchFace {

    private const DAY_ALTITUDE = -6.0;   // the Sun above this: daytime, stars dimmed
    private const AOD_STARS = 80;        // always-on looks only at the brightest 80 for its 20 dots
    private const AOD_DOTS = 20;
    // Stars placed a frame: in the frame that works out where the Sun, the
    // Moon and the planets are, and in a frame after, should there be more
    private const PLACE_FIRST = 345;
    private const PLACE = 345;
    // A kept sky this many minutes old still shows while the new one is
    // placed: it has turned a degree at most, a few pixels at the bezel
    private const STALE = 2;
    // The sky is kept once nothing has been worked out for this long (ms):
    // in the watch's next update of its own, never in a start's or a wake's
    // run of frames
    private const KEEP_AFTER = 1000;

    private var _awake as Boolean = true;
    private var _look as Number = Lib.Look.YOURS;
    private var _today as Number = 0;              // the day the daily look's sky is for
    private var _c as Array<Number> = Skies.SETS[0];   // the palette, a colour a place (Skies)
    private var _era as Number = 0;                // which palette: a new one draws the sky again
    private var _burnIn as Boolean = false;
    private var _lit as Boolean = false;           // a lit frame drawn since the start
    private var _woke as Boolean = false;          // the next lit frame is a wake's first
    private var _due as Boolean = true;            // more frames are due to bring the sky up to date
    private var _worked as Number = 0;             // System.getTimer() when the sky was last worked out, placed or recoloured
    private var _w as Number = 454;
    private var _h as Number = 454;

    private var _minute as Number = -1;            // the minute the sky below is worked out for
    private var _located as Boolean = true;        // known after the first working out; the date until then
    private var _lat as Float = 0.0;
    private var _lst as Double = 0.0d;
    private var _day as Boolean = false;
    private var _sun as [Float, Float] = [-90.0, 0.0];      // altitude, azimuth
    private var _moon as [Float, Float] = [-90.0, 0.0];
    private var _planets as Array<[Float, Float]> = [[-90.0, 0.0], [-90.0, 0.0], [-90.0, 0.0], [-90.0, 0.0]] as Array<[Float, Float]>;
    // Right ascension and declination, which change slowly: the Sun and
    // planets worked out once an hour, the Moon every ten minutes
    private var _radecHour as Number = -1;
    private var _moonSlot as Number = -1;
    private var _radec as Array<[Float, Float]> = new [6] as Array<[Float, Float]>;   // Sun, Moon, planets

    // Screen position of the catalogue's first `_placed` stars this minute,
    // -1 when below the horizon (the rest not yet placed), and how many of
    // those are up
    private var _sx as Array<Number> = new [Stars.COUNT] as Array<Number>;
    private var _sy as Array<Number> = new [Stars.COUNT] as Array<Number>;
    private var _placed as Number = 0;
    private var _up as Number = 0;
    // Where each size of star ends in the catalogue (brightest first): the
    // last index + 1 of magnitude 0.5, 1.5, 2.5 and 3.0 or brighter
    private var _bands as Array<Number> = [0, 0, 0, 0] as Array<Number>;

    // The sky as kept: everything but the time, its backing and the date,
    // in a full-screen bitmap from the graphics pool, for the minute and
    // the palette it was drawn for
    private var _canvas as Graphics.BufferedBitmap? = null;
    private var _pool as Boolean = true;           // false: no room for it, the sky drawn straight to the screen
    private var _keptMinute as Number = -1;
    private var _keptEra as Number = -1;

    // The words, as fractions of the screen's height as laid out for the
    // fēnix 8, grown for the wrist on a smaller screen (Lib.Size: 35 % on
    // 390 and 360 px, 19 % on 416) to no more than the room each has: the
    // date under the time, kept inside the time's black backing (DATE_MOST),
    // and the compass points' and the planets' letters (LETTER), which
    // Labels places by the font's height, so a grown letter keeps clear too
    private const DATE = 0.046;
    private const DATE_MOST = 0.062;
    private const LETTER = 0.036;
    private const LETTER_MOST = 0.05;
    private var _dateFont as FontType = Graphics.FONT_XTINY;
    private var _labelFont as FontType = Graphics.FONT_XTINY;
    private var _labelH as Number = 16;        // its height, for where a planet's letter fits

    // The planets on the screen and where each one's letter goes (Labels),
    // worked out once a minute: -1 for a planet below the horizon
    private var _letterMinute as Number = -1;
    private var _px as Array<Number> = [-1, -1, -1, -1] as Array<Number>;
    private var _py as Array<Number> = [0, 0, 0, 0] as Array<Number>;
    private var _letterAt as Array<Number> = [-1, -1, -1, -1] as Array<Number>;

    // How quickly the face lights, for the watch's log
    private var _log as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _log = new Lib.Timing.Log("Night Sky");
        _burnIn = Lib.Aod.required();
        var limits = [5, 15, 25, 30] as Array<Number>;
        for (var b = 0; b < 4; b++) {
            _bands[b] = after(limits[b]);
        }
        reloadSettings();
    }

    // The first star in the catalogue fainter than magnitude `limit` x 10
    private function after(limit as Number) as Number {
        var mag = Stars.MAG;
        var lo = 0;
        var hi = Stars.COUNT;
        while (lo < hi) {
            var mid = (lo + hi) / 2;
            if (mag[mid] <= limit) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        return lo;
    }

    // The look and its colours, at a start and when a setting or the look changes
    function reloadSettings() as Void {
        _look = Lib.Look.mode();
        _today = Lib.Look.today();
        _c = Skies.colors(_look);
        _era += 1;
        _worked = System.getTimer();
    }

    // The tests: a palette drawn as it is, every sky, look and time colour
    function setColors(colors as Array<Number>) as Void {
        _c = colors;
        _era += 1;
        _worked = System.getTimer();
    }

    // The tests: the sky kept as it would be a second after it was drawn
    function keepNow() as Void {
        _worked -= KEEP_AFTER;
    }

    function setAwake(awake as Boolean) as Void {
        _awake = awake;
    }

    // The tests: whether more frames are due before the sky is up to date
    function due() as Boolean {
        return _due;
    }

    function onLayout(dc as Dc) as Void {
        var h = dc.getHeight();
        _w = dc.getWidth();
        _h = h;
        _dateFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, DATE, DATE_MOST, Graphics.FONT_XTINY);
        _labelFont = Lib.Fmt.wordFont("RobotoCondensedBold", h, LETTER, LETTER_MOST, Graphics.FONT_XTINY);
        _labelH = dc.getFontHeight(_labelFont);
        _letterMinute = -1;
        _keptMinute = -1;
        _canvas = null;
        _minute = -1;
    }

    function onUpdate(dc as Dc) as Void {
        var started = System.getTimer();
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _today) {
            reloadSettings();     // a new day, a new sky
        }
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (!_awake && _burnIn) {
            standby();
            drawAlwaysOn(dc);
            _log.standby(started);
            return;
        }
        // In the watch's own face editor a frame comes only when the wearer
        // does something there, and one asked for does not: a frame there is
        // the face whole, the sky worked out, every star placed and all of
        // it drawn, so what is chosen is what is seen
        var whole = Lib.Editor.on;
        var lit = _lit;
        var woke = _woke && lit && !whole;
        _lit = true;
        _woke = false;
        var nowUnix = sampleTime(Time.now().value());
        var minute = nowUnix / 60;
        var worked = false;
        if (!lit && !whole) {
            worked = true;              // a start's first frame: the horizon and the time alone
        } else if (!woke) {             // (a wake's first: the sky as kept, nothing worked out)
            var t = System.getTimer();
            worked = work(nowUnix);
            if (!_awake || whole) {
                while (work(nowUnix)) {
                    // asleep on a watch with no always-on rules, or in the editor: no frames follow, so all at once
                }
                worked = false;
            }
            if (!worked) {
                keep(minute);
            }
            _log.part = System.getTimer() - t;   // the sky worked out, placed or kept: the face's costly part
        }
        var due = worked || !ready(minute);
        _due = due;
        drawSky(dc, minute, worked);
        drawTime(dc);
        if (due) {
            WatchUi.requestUpdate();
        }
        _log.frame(started, !due);
    }

    function onEnterSleep() as Void {
        _awake = false;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        Lib.Device.woke();     // the watch's settings, asked in the wake's first frame, answer as held
        Lib.Editor.woke();
        _awake = true;
        _woke = true;
        _log.wake();
        WatchUi.requestUpdate();
    }

    // ----------------------------------------------------------------- sky

    // Where the Sun, the Moon and the planets are at `nowUnix`, from the
    // last known location; the stars are placed afresh after it
    private function workOut(nowUnix as Number) as Void {
        var minute = nowUnix / 60;
        _minute = minute;
        _placed = 0;
        _up = 0;
        var where = sampleWhere(Lib.Location.get());
        _located = (where != null);
        if (where == null) {
            return;
        }
        _lat = where[0];
        var now = nowUnix;
        _lst = Lib.Sky.lst(now, where[1]);
        if (minute / 60 != _radecHour) {
            _radecHour = minute / 60;
            _radec[0] = Lib.Sky.sun(now);
            for (var p = 0; p < 4; p++) {
                _radec[2 + p] = Lib.Sky.planet(p, now);
            }
        }
        if (minute / 10 != _moonSlot) {
            _moonSlot = minute / 10;
            _radec[1] = Lib.Sky.moon(now);
        }
        var sun = _radec[0];
        _sun = Lib.Sky.altAz(sun[0], sun[1], _lat, _lst);
        _day = _sun[0] > DAY_ALTITUDE;
        var moon = _radec[1];
        _moon = Lib.Sky.altAz(moon[0], moon[1], _lat, _lst);
        for (var p = 0; p < 4; p++) {
            var radec = _radec[2 + p];
            _planets[p] = Lib.Sky.altAz(radec[0], radec[1], _lat, _lst);
        }
    }

    // Whether the sky is ready to draw at `minute`: worked out for it and
    // every star placed
    private function ready(minute as Number) as Boolean {
        return minute == _minute && (!_located || _placed >= Stars.COUNT);
    }

    // Whether the kept bitmap is the sky at `minute`, in these colours
    private function kept(minute as Number) as Boolean {
        return _canvas != null && _keptMinute == minute && _keptEra == _era;
    }

    // One frame's share of working the sky out: where everything is at a
    // new minute and the first stars placed, or the next stars. Whether it
    // did any: such a frame draws the sky it had, and the next the new one.
    private function work(nowUnix as Number) as Boolean {
        var minute = nowUnix / 60;
        var share = PLACE;
        if (minute != _minute) {
            workOut(nowUnix);
            share = PLACE_FIRST;
        } else if (!_located || _placed >= Stars.COUNT) {
            return false;
        }
        if (_located) {
            var to = _placed + share;
            placeStars((to < Stars.COUNT) ? to : Stars.COUNT, Stars.COUNT + 1);
        }
        _worked = System.getTimer();
        return true;
    }

    // The sky ready and drawn straight to the screen for a second: kept in
    // the bitmap (made the first time), which every frame after shows
    private function keep(minute as Number) as Void {
        if (!_located || !ready(minute) || kept(minute) || System.getTimer() - _worked < KEEP_AFTER) {
            return;
        }
        var t = System.getTimer();
        var canvas = canvas();
        if (canvas == null) {
            return;                     // no room in the graphics pool: drawn straight to the screen
        }
        var b = canvas.getDc();
        b.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        b.clear();
        paint(b);
        _keptMinute = minute;
        _keptEra = _era;
        noteKept(System.getTimer() - t);
    }

    // The log: what keeping the sky took (a frame after the start or the
    // wake has settled, which the frames' own lines do not cover)
    (:debug)
    private function noteKept(ms as Number) as Void {
        _log.note("Night Sky: the sky kept in " + ms + " ms");
    }

    (:release)
    private function noteKept(ms as Number) as Void {
    }

    // The full-screen bitmap, from the graphics pool, made once and held (the
    // pool purges one nothing holds). It has the watch's 16 bits a pixel, as
    // its screen has: the simulator's screen has more, so there the smoothed
    // edges come out a few levels off what it drew straight to the screen.
    // Null where there is no room: then the sky is drawn straight to the
    // screen, as it always was.
    private function canvas() as Graphics.BufferedBitmap? {
        if (_canvas == null && _pool) {
            var bitmap = null;
            try {
                bitmap = Graphics.createBufferedBitmap({:width => _w, :height => _h}).get() as Graphics.BufferedBitmap?;
            } catch (e) {
                bitmap = null;
            }
            _canvas = bitmap;
            _pool = (bitmap != null);
        }
        return _canvas;
    }

    // Always-on: worked out for the minute, and the brightest stars placed
    // until twenty are up (the frames after a wake place the rest)
    private function standby() as Void {
        var nowUnix = sampleTime(Time.now().value());
        if (nowUnix / 60 != _minute) {
            workOut(nowUnix);
        }
        if (_located) {
            placeStars(AOD_STARS, AOD_DOTS);
        }
    }

    // Screen positions for the stars from `_placed` on, up to `to` or until
    // `need` of them are up, whichever comes first (unshifted: the always-on
    // view adds its offset). The same maths as Lib.Sky.altAz, inlined with
    // the declinations' sines and cosines from the catalogue and no
    // allocation per star, everything it reads in locals: this runs for
    // hundreds of stars every minute.
    private function placeStars(to as Number, need as Number) as Void {
        var i = _placed;
        var up = _up;
        if (i >= to || up >= need) {
            return;
        }
        var w = _w;
        var cx = w / 2;
        var cy = _h / 2;
        var scale = horizonRadius(w) / 90.0;
        var lst = _lst.toFloat();
        var latR = Math.toRadians(_lat);
        var sinLat = Math.sin(latR).toFloat();
        var cosLat = Math.cos(latR).toFloat();
        var ra = Stars.RA;
        var sinDec = Stars.SIN_DEC;
        var cosDec = Stars.COS_DEC;
        var sx = _sx;
        var sy = _sy;
        var pi = Math.PI;
        while (i < to && up < need) {
            var hR = Math.toRadians(lst - ra[i] / 10.0);
            var cosH = Math.cos(hR).toFloat();
            var sd = sinDec[i];
            var cd = cosDec[i];
            var sinAlt = sd * sinLat + cd * cosLat * cosH;
            if (sinAlt <= 0.0) {
                sx[i] = -1;
            } else {
                if (sinAlt > 1.0) {
                    sinAlt = 1.0;
                }
                var alt = Math.toDegrees(Math.asin(sinAlt)).toFloat();
                var azR = Math.atan2(Math.sin(hR), cosH * sinLat - (sd / cd) * cosLat).toFloat() + pi;
                var d = (90.0 - alt) * scale;
                sx[i] = (cx - d * Math.sin(azR)).toNumber();
                sy[i] = (cy - d * Math.cos(azR)).toNumber();
                up++;
            }
            i++;
        }
        _placed = i;
        _up = up;
    }

    function horizonRadius(w as Number) as Float {
        return w * 0.47;
    }

    // Straight up at the centre, the horizon on the bezel, north at the top,
    // east on the left (looking up, not down at a map)
    function project(alt as Float, az as Float, cx as Number, cy as Number, r as Float) as [Number, Number] {
        var d = r * (90.0 - alt) / 90.0;
        var a = Math.toRadians(az);
        return [(cx - d * Math.sin(a)).toNumber(), (cy - d * Math.cos(a)).toNumber()];
    }

    // --------------------------------------------------------------- active

    // The sky behind the time: as kept, or drawn here once every star is
    // placed and a frame has passed since (`worked`: this frame placed
    // some); until then the kept sky when it is at most STALE minutes old,
    // or the horizon and the compass points alone
    private function drawSky(dc as Dc, minute as Number, worked as Boolean) as Void {
        if (!_located) {
            drawHorizon(dc);
            return;
        }
        if (ready(minute)) {
            if (kept(minute)) {
                dc.drawBitmap(0, 0, _canvas as Graphics.BufferedBitmap);
                return;
            }
            if (!worked) {
                paint(dc);
                return;
            }
        }
        var canvas = _canvas;
        if (canvas != null && _keptMinute >= 0 && (minute - _keptMinute).abs() <= STALE) {
            dc.drawBitmap(0, 0, canvas);
            return;
        }
        drawHorizon(dc);
    }

    // Horizon and the compass points
    private function drawHorizon(dc as Dc) as Void {
        var w = _w;
        var cx = w / 2;
        var cy = _h / 2;
        var r = horizonRadius(w);
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setPenWidth(1);
        dc.setColor(_c[Skies.HORIZON], Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, r);
        var inset = (w * 0.04).toNumber();
        dc.drawText(cx, cy - r.toNumber() + inset, _labelFont, "N", center);
        dc.drawText(cx, cy + r.toNumber() - inset, _labelFont, "S", center);
        dc.drawText(cx - r.toNumber() + inset, cy, _labelFont, "E", center);
        dc.drawText(cx + r.toNumber() - inset, cy, _labelFont, "W", center);
    }

    // The whole sky as placed this minute, into the kept bitmap (or the
    // screen): the horizon, the lines, the stars, the planets, the Moon and
    // the Sun, and the planets' letters
    private function paint(dc as Dc) as Void {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        drawHorizon(dc);
        if (!_located) {
            return;
        }
        var w = _w;
        var h = _h;
        var cx = w / 2;
        var cy = h / 2;
        var r = horizonRadius(w);
        var c = _c;
        // The time's black backing, which the planets' letters keep clear of
        var boxW = (w * 0.62).toNumber();
        var boxH = (h * 0.28).toNumber();
        var inset = (w * 0.04).toNumber();
        var m = (_moon[0] > -2.0) ? project(_moon[0], _moon[1], cx, cy, r) : null;
        var s = (_sun[0] > -1.0) ? project(_sun[0], _sun[1], cx, cy, r) : null;
        if (_letterMinute != _minute) {
            _letterMinute = _minute;
            placeLetters(cx, cy, r, w, boxW, boxH, inset, m, s);
        }
        drawLines(dc);
        drawStars(dc);
        drawPlanets(dc);
        if (m != null) {
            Lib.Moon.draw(dc, m[0], m[1], (w * 0.028).toNumber(), moonPhase(), c[Skies.MOON], c[Skies.HORIZON]);
        }
        if (s != null) {
            dc.setColor(c[Skies.SUN], Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(s[0], s[1], (w * 0.03).toNumber());
        }
        drawLetters(dc, w);
    }

    // The time on its backing, the date under it
    private function drawTime(dc as Dc) as Void {
        var w = _w;
        var h = _h;
        var cx = w / 2;
        var cy = h / 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var c = _c;
        var boxW = (w * 0.62).toNumber();
        var boxH = (h * 0.28).toNumber();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(cx - boxW / 2, cy - boxH / 2, boxW, boxH, (w * 0.03).toNumber());
        dc.setColor(c[Skies.TIME], Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy - (h * 0.02).toNumber(), Graphics.FONT_NUMBER_MEDIUM, timeString(), center);
        dc.setColor(c[Skies.TEXT], Graphics.COLOR_TRANSPARENT);
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var date = dateText(Lang.format("$1$ $2$ $3$", [info.day_of_week, info.day, info.month]).toUpper());
        // for a moment after a hold, the look's name in place of the date
        dc.drawText(cx, cy + (h * 0.105).toNumber(), _dateFont,
            Lib.Look.shown() ? Skies.title(_look) : (_located ? date : "no location yet"), center);
    }

    private function drawLines(dc as Dc) as Void {
        dc.setPenWidth(1);
        dc.setColor(_c[Skies.LINE], Graphics.COLOR_TRANSPARENT);
        var lines = Stars.LINES;
        var n = lines.size();
        var sx = _sx;
        var sy = _sy;
        for (var k = 0; k + 1 < n; k += 2) {
            var a = lines[k];
            var b = lines[k + 1];
            var ax = sx[a];
            var bx = sx[b];
            if (ax >= 0 && bx >= 0) {
                dc.drawLine(ax, sy[a], bx, sy[b]);
            }
        }
    }

    // Brighter stars are bigger and whiter; by day everything is dim. The
    // dots are drawn without anti-aliasing: hundreds of them, and at this
    // size it makes no visible difference. The catalogue is brightest
    // first, so each size is a run of it, drawn in its colour in turn.
    private function drawStars(dc as Dc) as Void {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(false);
        }
        var c = _c;
        var bands = _bands;
        if (_day) {
            dc.setColor(c[Skies.STAR4], Graphics.COLOR_TRANSPARENT);
            dots(dc, 0, bands[1], 1);
            dots(dc, bands[1], Stars.COUNT, 0);
        } else {
            dc.setColor(c[Skies.STAR1], Graphics.COLOR_TRANSPARENT);
            dots(dc, 0, bands[0], 4);
            dots(dc, bands[0], bands[1], 3);
            dc.setColor(c[Skies.STAR2], Graphics.COLOR_TRANSPARENT);
            dots(dc, bands[1], bands[2], 2);
            dc.setColor(c[Skies.STAR3], Graphics.COLOR_TRANSPARENT);
            dots(dc, bands[2], bands[3], 1);
            dots(dc, bands[3], Stars.COUNT, 0);
        }
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
    }

    // The stars from..to that are up, as discs of radius r (0: a point)
    private function dots(dc as Dc, from as Number, to as Number, r as Number) as Void {
        var sx = _sx;
        var sy = _sy;
        for (var i = from; i < to; i++) {
            var x = sx[i];
            if (x < 0) {
                continue;
            }
            if (r > 0) {
                dc.fillCircle(x, sy[i], r);
            } else {
                dc.drawPoint(x, sy[i]);
            }
        }
    }

    // Each planet's place on the screen and its letter's (Labels): clear of
    // the Moon, the Sun, the time's backing, the compass points and the
    // other planets and their letters, Venus's letter placed first
    private function placeLetters(cx as Number, cy as Number, r as Float, w as Number, boxW as Number, boxH as Number,
                                  inset as Number, m as [Number, Number]?, s as [Number, Number]?) as Void {
        var discs = [] as Array<Number>;
        if (m != null) {
            discs.addAll([m[0], m[1], (w * 0.028).toNumber() + 2]);
        }
        if (s != null) {
            discs.addAll([s[0], s[1], (w * 0.03).toNumber() + 2]);
        }
        for (var p = 0; p < 4; p++) {
            _letterAt[p] = Labels.NONE;
            _px[p] = -1;
            var altAz = _planets[p];
            if (altAz[0] > 0.0) {
                var pt = project(altAz[0], altAz[1], cx, cy, r);
                _px[p] = pt[0];
                _py[p] = pt[1];
                discs.addAll([pt[0], pt[1], 4]);   // its dot (its own letter's places keep clear of it)
            }
        }
        // the backing, then the compass points, each a capital's box as Labels.box sizes one
        var hw = (_labelH * 0.31).toNumber();
        var hh = (_labelH * 0.36).toNumber();
        var ri = r.toNumber() - inset;
        var boxes = [cx - boxW / 2, cy - boxH / 2, cx + boxW / 2, cy + boxH / 2,
                     cx - hw, cy - ri - hh, cx + hw, cy - ri + hh,
                     cx - hw, cy + ri - hh, cx + hw, cy + ri + hh,
                     cx - ri - hw, cy - hh, cx - ri + hw, cy + hh,
                     cx + ri - hw, cy - hh, cx + ri + hw, cy + hh] as Array<Number>;
        for (var p = 0; p < 4; p++) {
            if (_px[p] < 0) {
                continue;
            }
            if ((_px[p] - cx).abs() < boxW / 2 - 1 && (_py[p] - cy).abs() < boxH / 2 - 1) {
                _letterAt[p] = Labels.HIDDEN;   // most of its dot behind the time: nothing to name
                continue;
            }
            var at = Labels.place(_px[p], _py[p], w, _labelH, discs, boxes);
            _letterAt[p] = at;
            boxes.addAll(Labels.box((at == Labels.NONE) ? 0 : at, _px[p], _py[p], w, _labelH));
        }
    }

    // Venus, Mars, Jupiter, Saturn, each with a letter (drawLetters) so they
    // are not taken for stars
    private function drawPlanets(dc as Dc) as Void {
        var c = _c;
        var colors = [c[Skies.VENUS], c[Skies.MARS], c[Skies.JUPITER], c[Skies.SATURN]];
        var sizes = [3, 2, 3, 2];
        for (var p = 0; p < 4; p++) {
            if (_px[p] < 0) {
                continue;
            }
            dc.setColor(_day ? c[Skies.STAR3] : colors[p], Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(_px[p], _py[p], sizes[p]);
        }
    }

    // The letters, after the Moon and the Sun: each where Labels found it
    // clear, or, with nowhere clear, in its usual place outlined in black
    // over whatever is there
    private function drawLetters(dc as Dc, w as Number) as Void {
        var letters = ["V", "M", "J", "S"];
        for (var p = 0; p < 4; p++) {
            var at = _letterAt[p];
            if (_px[p] < 0 || at == Labels.HIDDEN) {
                continue;
            }
            var place = (at == Labels.NONE) ? 0 : at;
            var x = Labels.anchorX(place, _px[p], w);
            var y = Labels.anchorY(place, _py[p], w, _labelH);
            var how = ((place >= 4) ? Graphics.TEXT_JUSTIFY_CENTER
                : ((place % 2 == 0) ? Graphics.TEXT_JUSTIFY_LEFT : Graphics.TEXT_JUSTIFY_RIGHT)) | Graphics.TEXT_JUSTIFY_VCENTER;
            if (at == Labels.NONE) {
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
                dc.drawText(x - 1, y, _labelFont, letters[p], how);
                dc.drawText(x + 1, y, _labelFont, letters[p], how);
                dc.drawText(x, y - 1, _labelFont, letters[p], how);
                dc.drawText(x, y + 1, _labelFont, letters[p], how);
            }
            dc.setColor(_c[Skies.HORIZON], Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, _labelFont, letters[p], how);
        }
    }

    // ------------------------------------------------------------ always-on

    private function drawAlwaysOn(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var clock = System.getClockTime();
        var off = Lib.Aod.offset(clock.min, (w * 0.013).toNumber());
        var cx = w / 2 + off[0];
        var cy = h / 2 + off[1];

        // The brightest stars up right now, as single dim dots (the catalogue
        // is brightest first)
        dc.setColor(_c[Skies.FAINT], Graphics.COLOR_TRANSPARENT);
        var drawn = 0;
        var placed = _located ? _placed : 0;
        for (var i = 0; i < AOD_STARS && i < placed && drawn < AOD_DOTS; i++) {
            if (_sx[i] >= 0) {
                dc.drawPoint(_sx[i] + off[0], _sy[i] + off[1]);
                drawn++;
            }
        }

        Lib.Aod.drawHollowText(dc, cx, cy, Graphics.FONT_NUMBER_MEDIUM, timeString(), Skies.standby(_c[Skies.TIME]),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ------------------------------------------------------------- the tests

    // The first `count` stars placed for `unix` at (lat, lon), as the face
    // places them, and star i's place: [x, y], x -1 when below the horizon
    function placeAt(unix as Number, lat as Float, lon as Float, count as Number) as Void {
        _lat = lat;
        _lst = Lib.Sky.lst(unix, lon);
        _placed = 0;
        _up = 0;
        placeStars(count, Stars.COUNT + 1);
    }

    function starAt(i as Number) as [Number, Number] {
        return [_sx[i], _sy[i]];
    }

    private function timeString() as String {
        return Lib.Fmt.clock(clockSeconds());
    }

    // ------------------------------------------------------------- samples
    // The live moment, place, moon and clock, or in a sample build
    // (sample.jungle) a fixed sky: Friday 31 October 2026, 21:05 at
    // 39.1 N 77.6 W, so the screenshot is the same every time

    (:live)
    private function sampleTime(now as Number) as Number {
        return now;
    }

    (:sample)
    private function sampleTime(now as Number) as Number {
        return 1793495100;   // 2026-10-31 21:05 EDT
    }

    (:live)
    private function sampleWhere(where as [Float, Float]?) as [Float, Float]? {
        return where;
    }

    (:sample)
    private function sampleWhere(where as [Float, Float]?) as [Float, Float]? {
        return [39.1, -77.6] as [Float, Float];
    }

    (:live)
    private function moonPhase() as Float {
        return Lib.Moon.phase();
    }

    (:sample)
    private function moonPhase() as Float {
        return Lib.Moon.phaseAt(1793495100);
    }

    (:live)
    private function dateText(live as String) as String {
        return live;
    }

    (:sample)
    private function dateText(live as String) as String {
        return "FRI 31 OCT";
    }

    (:live)
    private function clockSeconds() as Number {
        var clock = System.getClockTime();
        return clock.hour * 3600 + clock.min * 60;
    }

    (:sample)
    private function clockSeconds() as Number {
        return 21 * 3600 + 5 * 60;
    }
}
