import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;

module Lib {

    // The Sun at one moment, as a face draws it
    (:sunpath)
    class SunNow {
        var alt as Float = 0.0;          // degrees above the horizon
        var az as Float = 0.0;           // degrees clockwise from true north
        var climbing as Boolean = false; // higher in two minutes than now
        var phase as Number = 0;         // SunPath.DAY, LOW, GLOW or NIGHT
        var north as Boolean = false;    // the picture faces north (see SunPath.facesNorth)
        var x as Float = 0.0;            // across the sky: -1 the left edge, 0 the Sun's noon, 1 the right
        var y as Float = 0.0;            // up the sky: 0 the horizon, 1 the year's highest noon
        var nextIsRise as Boolean = false;
        var next as Number? = null;      // Unix seconds of the next sunrise or sunset; null where there is none

        function initialize() {
        }
    }

    // The Sun in a picture of the sky, for faces that show it where it
    // really is: a frame as tall as the highest the Sun ever stands at this
    // latitude and as wide as the year's widest sunrise, so a December sun
    // stays low and narrow and a June one fills it. Pure arithmetic on
    // Lib.Solar (link :solar too); designs/terrain/sky.py is the same in
    // Python, for the previews and the tests' reference values.
    (:sunpath)
    module SunPath {

        const DAY = 0;      // above LOW_SUN degrees
        const LOW = 1;      // up, and low enough to go orange
        const GLOW = 2;     // down, in civil twilight: the afterglow or the dawn
        const NIGHT = 3;

        const LOW_SUN = 12.0;
        const TWILIGHT = -6.0;
        const TILT = 23.44;     // the Sun's furthest declination
        const MARGIN = 4.0;     // degrees of sky past the year's widest sunrise

        // The highest the Sun ever stands at this latitude: the top of the sky
        function top(lat as Float) as Float {
            var t = 90.0 - lat.abs() + TILT;
            return (t > 90.0) ? 90.0 : t;
        }

        // Half the width of the sky, in degrees of bearing either side of
        // the Sun's noon: the year's widest sunrise and a margin, and all
        // the way round where the Sun can circle the sky
        function span(lat as Float) as Float {
            var cosLat = Math.cos(Math.toRadians(lat));
            if (cosLat < 0.000001) {
                return 180.0;
            }
            var c = Math.sin(Math.toRadians(TILT)) / cosLat;
            if (c >= 1.0) {
                return 180.0;
            }
            var s = 180.0 - Math.toDegrees(Math.acos(c)) + MARGIN;
            return ((s > 180.0) ? 180.0 : s).toFloat();
        }

        // The picture faces the Sun's noon: south where the Sun passes
        // south of overhead on the day beginning at dayStart, north where it
        // passes north. Outside the tropics that is always towards the
        // equator; inside, it turns on the days the Sun is overhead.
        function facesNorth(lat as Float, dayStart as Number) as Boolean {
            return Solar.position(Solar.century(dayStart + 43200))[0] > lat;
        }

        // Where a bearing lies across the sky: -1 the left edge, 0 the
        // Sun's noon, 1 the right. East is on the left facing south and on
        // the right facing north. Beyond the edges for a bearing behind you.
        function across(az as Float, lat as Float, north as Boolean) as Float {
            var rel = Solar.norm360(az - (north ? 0.0 : 180.0) + 180.0) - 180.0;
            return (rel / span(lat)).toFloat();
        }

        function phase(alt as Float) as Number {
            if (alt > LOW_SUN) {
                return DAY;
            } else if (alt > Solar.RISE_SET) {
                return LOW;
            } else if (alt > TWILIGHT) {
                return GLOW;
            }
            return NIGHT;
        }

        // The day's events, worked out once a day and place, not every
        // minute: on the fēnix 8 the crossings were 110 ms of every minute's
        // sky (designs/terrain/STARTUP.md). Kept in Storage too (KEPT), so a
        // start, which begins with nothing, reads them (a Storage read is 5
        // to 12 ms) rather than paying the 110 again: a start is every
        // return from a glance (the wrist, 2026-12-02)
        var _day as Number = -1;
        var _dayLat as Float = 0.0;
        var _dayLon as Float = 0.0;
        var _rise as Number? = null;
        var _set as Number? = null;
        var _tomorrow as Number? = null;
        var _tomorrowDone as Boolean = false;
        var _north as Boolean = false;

        const KEPT = "SunDay";       // [dayStart, lat, lon, rise, set, tomorrow's rise, whether that is worked out, facing north]

        function events(lat as Float, lon as Float, dayStart as Number) as Void {
            if (dayStart == _day && lat == _dayLat && lon == _dayLon) {
                return;
            }
            _day = dayStart;
            _dayLat = lat;
            _dayLon = lon;
            var kept = null;
            try {
                kept = Application.Storage.getValue(KEPT);
            } catch (e) {
            }
            if (kept instanceof Array && kept.size() >= 7 && kept[0] instanceof Number && (kept[0] as Number) == dayStart
                && kept[1] instanceof Float && (kept[1] as Float) == lat && kept[2] instanceof Float && (kept[2] as Float) == lon) {
                _rise = kept[3] as Number?;
                _set = kept[4] as Number?;
                _tomorrow = kept[5] as Number?;
                _tomorrowDone = (kept[6] instanceof Boolean) && (kept[6] as Boolean);
                // the way the picture faces, kept with the day (a record from
                // before it was kept: worked out, as it was every start, the
                // Sun's place a second time at a few ms on the watch)
                _north = (kept.size() == 8 && kept[7] instanceof Boolean) ? kept[7] as Boolean : facesNorth(lat, dayStart);
                return;
            }
            _north = facesNorth(lat, dayStart);
            var today = Solar.crossings(lat, lon, dayStart, Solar.RISE_SET);
            _rise = today[0];
            _set = today[1];
            _tomorrow = null;
            _tomorrowDone = false;
            keep();
        }

        // The day's events as they are now, for the next start
        function keep() as Void {
            try {
                Application.Storage.setValue(KEPT, [_day, _dayLat, _dayLon, _rise, _set, _tomorrow, _tomorrowDone, _north]
                                                   as Array<Application.Storage.ValueType>);
            } catch (e) {
            }
        }

        // Today's rising and setting as worked out by `at` (null where the
        // Sun does neither): [rise, set], Unix seconds
        function today() as [Number?, Number?] {
            return [_rise, _set];
        }

        // Everything about the Sun at a Unix time, on the local day
        // beginning at dayStart
        function at(lat as Float, lon as Float, unix as Number, dayStart as Number) as SunNow {
            events(lat, lon, dayStart);
            var s = new SunNow();
            var p = Solar.altAz(lat, lon, unix);
            s.alt = p[0];
            s.az = p[1];
            var rise = _rise;
            var set = _set;
            if (rise != null && set != null) {
                // climbing until solar noon, halfway between its rising and
                // its setting (to a minute), so the turn comes at solar noon,
                // not clock noon, without working the Sun out twice
                s.climbing = unix < rise + (set - rise) / 2;
            } else {
                s.climbing = Solar.elevation(lat, lon, unix + 120) > s.alt;   // polar day or night: two minutes on
            }
            s.phase = phase(s.alt);
            s.north = _north;
            s.x = across(s.az, lat, s.north);
            s.y = s.alt / top(lat);
            if (rise != null && set != null) {   // else polar day or night: no next event
                if (unix < set - 86400) {
                    s.next = set - 86400;        // far north in June: yesterday's Sun, still up, sets after midnight (to a minute)
                    s.climbing = false;
                } else if (unix < rise) {
                    s.nextIsRise = true;
                    s.next = rise;
                } else if (unix < set) {
                    s.next = set;
                } else {
                    if (!_tomorrowDone) {
                        _tomorrow = Solar.crossings(lat, lon, dayStart + 86400, Solar.RISE_SET)[0];
                        _tomorrowDone = true;
                        keep();
                    }
                    s.nextIsRise = true;
                    s.next = _tomorrow;
                }
            }
            return s;
        }

        // n + 1 points of the Sun's way from one Unix time to another, as
        // [x, y] in the sky's frame, for the day's arc. Each point costs one
        // Solar.altAz: make them once a day, not every update.
        function path(lat as Float, lon as Float, from as Number, to as Number, n as Number, north as Boolean) as Array<[Float, Float]> {
            var out = [] as Array<[Float, Float]>;
            var high = top(lat);
            for (var i = 0; i <= n; i++) {
                var p = Solar.altAz(lat, lon, from + ((to - from).toLong() * i / n).toNumber());
                out.add([across(p[1], lat, north), p[0] / high]);
            }
            return out;
        }
    }
}
