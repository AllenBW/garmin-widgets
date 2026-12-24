// Installed by designs/gen_garden.py from designs/garden/mc/Landscape.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// The landscape: the region's scenery on a horizon, four plants on it and
// two big ones in front; the Sun goes round the screen through the day
// and the Moon takes the night the same way. Bed has the rest.
//
// The day is the watch's own, sunrise to sunset (the owner, 2026-12-15:
// the free face's Sun too, for the one permission it takes to read them).
class Plot extends Bed {

    const ARC_INK = 0x282624;            // the Sun's path
    const GLOW = 0x3C280E;
    const SUN = 0xFAC450;
    const MOON = 0xE2DEC8;
    const RESTING_SUN = 0x968C78;        // standby: the Sun's outline

    // Today's sunrise and sunset, minutes since midnight
    protected var _rise as Number = 360;
    protected var _set as Number = 1080;
    protected var _sunDay as Number = -1;            // the day they were read on; -1 not yet

    protected var _back as WatchUi.BitmapResource? = null;        // the scenery and the ground
    // The six plants' sheets, and each one's corner on the screen and cell in its sheet (x, y, x in the sheet, width, height)
    protected var _held as Array<WatchUi.BitmapResource?> = [null, null, null, null, null, null] as Array<WatchUi.BitmapResource?>;
    protected var _heldAt as Array<Number> = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] as Array<Number>;
    // The region's visitors' picture, and those out: [x, y, then the cell: x, y, width, height] each
    protected var _guests as WatchUi.BitmapResource? = null;
    protected var _guestsAt as Array<Array<Number> > = [] as Array<Array<Number> >;
    protected var _flies as Array<Number> = [] as Array<Number>;

    function initialize() {
        Bed.initialize();
        // fractions of the width (designs/preview_garden.py, L["landscape"])
        _timeY = @TIME_Y@;
        _digits = @DIGITS@;
        _dateY = @DATE_Y@;
        _dateEm = @DATE_EM@;
        _bold = true;
        _keeps = false;
    }

    // ------------------------------------------------------------ the Sun

    // Today's sunrise and sunset: the watch's own (Lib.Sun: its sunrise and
    // sunset complications, the one thing the free face asks the watch
    // for), read once a day; until the watch has them, the clock's six and
    // six, and it asks again each minute
    (:live)
    protected function sunTimes() as Void {
        var day = Lib.Garden.today();
        if (day != _sunDay && sunFrom(Lib.Sun.today())) {
            _sunDay = day;
        }
    }

    // The sample day's: a December one, 7:21 to 16:52
    (:sample)
    protected function sunTimes() as Void {
        _rise = 441;
        _set = 1012;
    }

    // A day's sunrise and sunset (seconds since midnight) taken as the
    // Sun's; false, and nothing changed, where the watch has not both
    function sunFrom(times as [Number?, Number?]) as Boolean {
        var rise = times[0];
        var set = times[1];
        if (rise == null || set == null || set == rise) {
            return false;
        }
        _rise = rise / 60;
        _set = set / 60 + ((set < rise) ? 1440 : 0);       // after midnight, far north in June: the next day's minutes
        return true;
    }

    protected function down(minute as Number) as Boolean {
        return !(minute >= _rise && minute < _set) && minute + 1440 >= _set;
    }

    // Evening here is the Sun's: from its setting to its rising
    function evening(clock as System.ClockTime) as Boolean {
        sunTimes();
        return down(clock.hour * 60 + clock.min);
    }

    // Where the Sun (by night the Moon) is now: up out of the horizon at
    // the left, at the top half way through, into the horizon at the right
    protected function sunAtNow(at as Dictionary<String, Array>, night as Boolean) as [Number, Number] {
        var sky = at["sky"] as Array<Number>;
        var minute = minuteNow();
        var day = _set - _rise;
        day = (day < 1) ? 1 : day;
        var part = 0.0;
        if (night) {
            var since = (minute - _set + 2880) % 1440;
            part = since.toFloat() / (1440 - day);
        } else {
            part = ((minute - _rise + 1440) % 1440).toFloat() / day;
        }
        part = (part < 0.0) ? 0.0 : ((part > 1.0) ? 1.0 : part);
        var under = Math.toRadians(sky[2] / 100.0);
        var a = (Math.PI + under) - part * (Math.PI + 2 * under);
        var c = _w / 2.0;
        return [Math.round(c + sky[0] * Math.cos(a)).toNumber(), Math.round(c - sky[0] * Math.sin(a)).toNumber()];
    }

    // ------------------------------------------------------------ the pictures

    // Part `step` of the garden: its pictures, held
    protected function part(at as Dictionary<String, Array>, step as Number) as Void {
        if (step == 0) {
            for (var i = 0; i < _held.size(); i++) {
                _held[i] = null;
            }
            _guests = null;
            _guestsAt = [] as Array<Array<Number> >;
            _flies = [] as Array<Number>;
            sunTimes();
            _back = picture(Plants.scenery(_region, _night ? 1 : 0));
        } else if (step <= Lib.Garden.SHOWN) {
            var spot = step - 1;
            if (spot < _line.size()) {
                var s = spotOf(at, spot);
                var n = sheetOf(Plants.SHEETS, _stage);
                var base = (s[3] * Plants.SIZES + s[2]) * Lib.Garden.STAGES;
                var c = cell(cells(), base + Plants.SHEETS[n], base + _stage);
                _held[spot] = picture(Plants.pictures(_region, s[3])[s[2] * Plants.SHEETS.size() + n]);
                _heldAt[5 * spot] = s[0] + c[3];
                _heldAt[5 * spot + 1] = s[1] + c[4];
                _heldAt[5 * spot + 2] = c[0];
                _heldAt[5 * spot + 3] = c[1];
                _heldAt[5 * spot + 4] = c[2];
            }
        } else if (step == Lib.Garden.SHOWN + 1) {
            _p = null;                   // the plants are held
            var who = guests(at);
            for (var i = 0; i < who.size(); i++) {
                var g = who[i];
                if (g.size() < 6) {
                    _flies.add(g[0]);
                    _flies.add(g[1]);
                } else {
                    if (_guests == null) {
                        _guests = picture(Plants.visitors(_region));
                    }
                    _guestsAt.add(g);
                }
            }
        } else {
            var from = 2 * (step - Lib.Garden.SHOWN - 2);
            holdLines(at, from, from + 2);
        }
    }

    // ------------------------------------------------------------ the drawing

    // The sky, then the garden as far as its pictures are held
    protected function backdrop(dc as Dc) as Void {
        var at = _at;
        var back = _back;
        if (at == null || back == null || _step == 0) {
            return;
        }
        var c = _w / 2;
        var sky = at["sky"] as Array<Number>;
        if (_night) {
            var stars = at["stars"] as Array<Number>;
            dc.setColor(STAR, Graphics.COLOR_TRANSPARENT);
            for (var i = 0; i + 1 < stars.size(); i += 2) {
                dc.drawPoint(stars[i], stars[i + 1]);
            }
        }
        dc.setPenWidth(1);
        dc.setColor(ARC_INK, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(c, c, sky[0], Graphics.ARC_CLOCKWISE, 180 + sky[2] / 100, 360 - sky[2] / 100);
        var sun = sunAtNow(at, _night);
        var r = sky[1];
        if (_night) {
            dc.setColor(MOON, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(sun[0], sun[1], r);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(sun[0] + r / 2, sun[1] - r / 5, r * 9 / 10);
        } else {
            dc.setColor(GLOW, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(sun[0], sun[1], r * 17 / 10);
            dc.setColor(SUN, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(sun[0], sun[1], r);
        }
        dc.drawBitmap(0, (at["hz"] as Array<Number>)[1], back);
        for (var spot = 0; spot < _held.size(); spot++) {
            var p = _held[spot];
            if (p != null) {
                stamp(dc, _heldAt[5 * spot], _heldAt[5 * spot + 1], p, _heldAt[5 * spot + 2], 0, _heldAt[5 * spot + 3], _heldAt[5 * spot + 4]);
            }
        }
        var guests = _guests;
        if (guests != null) {
            for (var i = 0; i < _guestsAt.size(); i++) {
                var g = _guestsAt[i];
                stamp(dc, g[0], g[1], guests, g[2], g[3], g[4], g[5]);
            }
        }
        for (var i = 0; i + 1 < _flies.size(); i += 2) {
            firefly(dc, _flies[i], _flies[i + 1]);
        }
    }

    // Standby: the horizon between the front plants, and a line of earth under each of those
    protected function restingGround(dc as Dc, at as Dictionary<String, Array>, ox as Number, oy as Number) as Void {
        var hz = at["hz"] as Array<Number>;
        var spots = at["spots"] as Array<Number>;
        dc.setColor(BED_INK, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(hz[2] + ox, hz[0] + oy, hz[3] + ox, hz[0] + oy);
        for (var spot = 4; spot < 6; spot++) {
            dc.drawLine(spots[4 * spot] - hz[4] + ox, spots[4 * spot + 1] + oy, spots[4 * spot] + hz[4] + ox, spots[4 * spot + 1] + oy);
        }
    }

    // and the Sun's outline, where it is now
    protected function restingFrame(dc as Dc, ox as Number, oy as Number) as Void {
        var at = _at;
        if (at == null) {
            return;
        }
        var sun = sunAtNow(at, down(minuteNow()));
        dc.setColor(RESTING_SUN, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(sun[0] + ox, sun[1] + oy, (at["sky"] as Array<Number>)[1]);
    }
}
