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
// Always-on: the twenty brightest stars up right now as single dim dots,
// and the hollow time, shifted a few pixels each minute.
class NightSkyView extends WatchUi.WatchFace {

    private const DAY_ALTITUDE = -6.0;   // the Sun above this: daytime, stars dimmed
    private const AOD_STARS = 80;        // always-on looks only at the brightest 80 for its 20 dots

    private var _awake as Boolean = true;
    private var _look as Number = Lib.Look.YOURS;
    private var _today as Number = 0;              // the day the daily look's sky is for
    private var _c as Array<Number> = Skies.SETS[0];   // the palette, a colour a place (Skies)
    private var _burnIn as Boolean = false;
    private var _minute as Number = -1;        // minute the sky was last placed
    private var _fullMinute as Number = -1;    // minute every star was placed (always-on does fewer)

    private var _located as Boolean = false;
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

    // Screen position of every catalogue star this minute, -1 when below the horizon
    private var _sx as Array<Number> = new [Stars.COUNT] as Array<Number>;
    private var _sy as Array<Number> = new [Stars.COUNT] as Array<Number>;
    // sin and cos of each star's declination, once
    private var _sinDec as Array<Float> = new [Stars.COUNT] as Array<Float>;
    private var _cosDec as Array<Float> = new [Stars.COUNT] as Array<Float>;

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
        for (var i = 0; i < Stars.COUNT; i++) {
            _sx[i] = -1;
            _sy[i] = -1;
            var decR = Math.toRadians(Stars.DEC[i] / 10.0);
            _sinDec[i] = Math.sin(decR).toFloat();
            _cosDec[i] = Math.cos(decR).toFloat();
        }
        reloadSettings();
    }

    // The look and its colours, at a start and when a setting or the look changes
    function reloadSettings() as Void {
        _look = Lib.Look.mode();
        _today = Lib.Look.today();
        _c = Skies.colors(_look);
    }

    // The tests: a palette drawn as it is, every sky, look and time colour
    function setColors(colors as Array<Number>) as Void {
        _c = colors;
    }

    function setAwake(awake as Boolean) as Void {
        _awake = awake;
    }

    function onLayout(dc as Dc) as Void {
        var h = dc.getHeight();
        _dateFont = Lib.Fmt.vectorFont("RobotoCondensedRegular", (h * 0.046).toNumber(), Graphics.FONT_XTINY);
        _labelFont = Lib.Fmt.vectorFont("RobotoCondensedBold", (h * 0.036).toNumber(), Graphics.FONT_XTINY);
        _labelH = dc.getFontHeight(_labelFont);
        _letterMinute = -1;
    }

    function onUpdate(dc as Dc) as Void {
        var started = System.getTimer();
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _today) {
            reloadSettings();     // a new day, a new sky
        }
        refresh(dc.getWidth(), dc.getHeight(), _awake || !_burnIn);
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (!_awake && _burnIn) {
            drawAlwaysOn(dc);
        } else {
            drawActive(dc);
            _log.frame(started, true);
        }
    }

    function onEnterSleep() as Void {
        _awake = false;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _awake = true;
        _log.wake();
        WatchUi.requestUpdate();
    }

    // ----------------------------------------------------------------- sky

    // Once a minute: where everything is, from the last known location.
    // `full` places every star; always-on only needs the brightest.
    function refresh(w as Number, h as Number, full as Boolean) as Void {
        var nowUnix = sampleTime(Time.now().value());
        var minute = nowUnix / 60;
        var sameMinute = (minute == _minute);
        if (sameMinute && (!full || _fullMinute == minute)) {
            return;
        }
        if (!sameMinute) {
            _minute = minute;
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
        if (!_located) {
            return;
        }
        var t = System.getTimer();
        placeStars(w, h, full ? Stars.COUNT : AOD_STARS);
        _log.part = System.getTimer() - t;   // the stars placed: the face's costly part
        if (full) {
            _fullMinute = minute;
        }
    }

    // Screen positions for the first `count` stars (unshifted: the always-on
    // view adds its offset). The same maths as Lib.Sky.altAz, inlined with
    // the declinations precomputed and no allocation per star, since this
    // runs for hundreds of stars every minute.
    private function placeStars(w as Number, h as Number, count as Number) as Void {
        var cx = w / 2;
        var cy = h / 2;
        var scale = horizonRadius(w) / 90.0;
        var lst = _lst.toFloat();
        var latR = Math.toRadians(_lat);
        var sinLat = Math.sin(latR).toFloat();
        var cosLat = Math.cos(latR).toFloat();
        for (var i = 0; i < Stars.COUNT; i++) {
            if (i >= count) {
                _sx[i] = -1;
                continue;
            }
            var hR = Math.toRadians(lst - Stars.RA[i] / 10.0);
            var cosH = Math.cos(hR).toFloat();
            var sinAlt = _sinDec[i] * sinLat + _cosDec[i] * cosLat * cosH;
            if (sinAlt <= 0.0) {
                _sx[i] = -1;
                continue;
            }
            if (sinAlt > 1.0) {
                sinAlt = 1.0;
            }
            var alt = Math.toDegrees(Math.asin(sinAlt)).toFloat();
            var azR = Math.atan2(Math.sin(hR), cosH * sinLat - (_sinDec[i] / _cosDec[i]) * cosLat).toFloat() + Math.PI;
            var d = (90.0 - alt) * scale;
            _sx[i] = (cx - d * Math.sin(azR)).toNumber();
            _sy[i] = (cy - d * Math.cos(azR)).toNumber();
        }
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

    private function drawActive(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;
        var r = horizonRadius(w);
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var c = _c;

        // Horizon and the compass points
        dc.setPenWidth(1);
        dc.setColor(c[Skies.HORIZON], Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, r);
        var inset = (w * 0.04).toNumber();
        dc.drawText(cx, cy - r.toNumber() + inset, _labelFont, "N", center);
        dc.drawText(cx, cy + r.toNumber() - inset, _labelFont, "S", center);
        dc.drawText(cx - r.toNumber() + inset, cy, _labelFont, "E", center);
        dc.drawText(cx + r.toNumber() - inset, cy, _labelFont, "W", center);

        // The time's black backing, which the planets' letters keep clear of
        var boxW = (w * 0.62).toNumber();
        var boxH = (h * 0.28).toNumber();

        if (_located) {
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
        for (var k = 0; k + 1 < lines.size(); k += 2) {
            var a = lines[k];
            var b = lines[k + 1];
            if (_sx[a] >= 0 && _sx[b] >= 0) {
                dc.drawLine(_sx[a], _sy[a], _sx[b], _sy[b]);
            }
        }
    }

    // Brighter stars are bigger and whiter; by day everything is dim. The
    // dots are drawn without anti-aliasing: hundreds of them, and at this
    // size it makes no visible difference.
    private function drawStars(dc as Dc) as Void {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(false);
        }
        var c = _c;
        for (var i = 0; i < Stars.COUNT; i++) {
            if (_sx[i] < 0) {
                continue;
            }
            var mag = Stars.MAG[i];
            if (_day) {
                dc.setColor(c[Skies.STAR4], Graphics.COLOR_TRANSPARENT);
                if (mag <= 15) {
                    dc.fillCircle(_sx[i], _sy[i], 1);
                } else {
                    dc.drawPoint(_sx[i], _sy[i]);
                }
            } else if (mag <= 5) {
                dc.setColor(c[Skies.STAR1], Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(_sx[i], _sy[i], 4);
            } else if (mag <= 15) {
                dc.setColor(c[Skies.STAR1], Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(_sx[i], _sy[i], 3);
            } else if (mag <= 25) {
                dc.setColor(c[Skies.STAR2], Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(_sx[i], _sy[i], 2);
            } else if (mag <= 30) {
                dc.setColor(c[Skies.STAR3], Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(_sx[i], _sy[i], 1);
            } else {
                dc.setColor(c[Skies.STAR3], Graphics.COLOR_TRANSPARENT);
                dc.drawPoint(_sx[i], _sy[i]);
            }
        }
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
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
        for (var i = 0; i < AOD_STARS && drawn < 20; i++) {
            if (_sx[i] >= 0) {
                dc.drawPoint(_sx[i] + off[0], _sy[i] + off[1]);
                drawn++;
            }
        }

        Lib.Aod.drawHollowText(dc, cx, cy, Graphics.FONT_NUMBER_MEDIUM, timeString(), Skies.standby(_c[Skies.TIME]),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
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
