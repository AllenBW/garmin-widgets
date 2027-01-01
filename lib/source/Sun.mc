import Toybox.Activity;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Weather;

module Lib {

    // Today's sunrise and sunset. The watch's own figures come from the
    // sunrise/sunset complications (the app needs the ComplicationSubscriber
    // permission); the Weather module with the last known location is the
    // fallback. That location is the weather's point or the activity's,
    // which the watch gives only an app with the Positioning permission:
    // without it the fallback finds no place, and a watch with no sunrise
    // of its own has none here either. Times are seconds since local
    // midnight, like the complications.
    (:sun)
    module Sun {

        const STALE = 3 * 3600;   // seconds: the weather's point older than this gives way to the activity's

        // [sunrise, sunset]; either can be null when the watch has no data.
        function today() as [Number?, Number?] {
            var rise = fromComplication(Complications.COMPLICATION_TYPE_SUNRISE);
            var set = fromComplication(Complications.COMPLICATION_TYPE_SUNSET);
            if (rise == null || set == null) {
                var location = lastLocation();
                if (location != null) {
                    var now = Time.now();
                    if (rise == null) {
                        rise = secondsOf(Weather.getSunrise(location, now));
                    }
                    if (set == null) {
                        set = secondsOf(Weather.getSunset(location, now));
                    }
                }
            }
            return [rise, set];
        }

        // The next event from now: [isSunrise, secondsSinceMidnight], or null.
        // After sunset it points at sunrise again (tomorrow's is within a
        // minute or two of today's).
        function next(times as [Number?, Number?]) as [Boolean, Number]? {
            var clock = System.getClockTime();
            return after(times, clock.hour * 3600 + clock.min * 60);
        }

        // The same from `now`, seconds since midnight: whichever of the two
        // comes first round the clock. Far north in June the Sun sets after
        // midnight (Reykjavik, 20 June: rise 2:55, set 0:03), and taken as a
        // day that ends before midnight its next event was sunrise all day.
        function after(times as [Number?, Number?], now as Number) as [Boolean, Number]? {
            var rise = times[0];
            var set = times[1];
            if (rise != null && (set == null || until(rise, now) <= until(set, now))) {
                return [true, rise % 86400];
            }
            if (set != null && (rise != null || now < set)) {
                return [false, set % 86400];
            }
            return null;
        }

        // Seconds from `now` to the next time of day `at`, one to a whole day
        function until(at as Number, now as Number) as Number {
            var left = (at - now) % 86400;
            return (left <= 0) ? left + 86400 : left;
        }

        // How long from `now` to the next time of day `at`, as a face shows a
        // sunrise or a sunset: "4h44m", or "45m" under an hour, a part of a
        // minute counted as one; never the time it happens. The minutes are
        // named: "4h44" beside a sun read as a time of day, 4:44. The widest
        // is six characters, "10h07m"
        function left(at as Number, now as Number) as String {
            var minutes = (until(at, now) + 59) / 60;
            return (minutes < 60) ? minutes + "m" : (minutes / 60) + "h" + (minutes % 60).format("%02d") + "m";
        }

        // Where a time of day sits on a 24-hour dial with noon at the top and
        // midnight at the bottom: degrees clockwise from 12 o'clock.
        function dialDegrees(secondsSinceMidnight as Number) as Float {
            var deg = secondsSinceMidnight * 360.0 / 86400.0 + 180.0;
            return (deg >= 360.0) ? deg - 360.0 : deg;
        }

        function fromComplication(type as Complications.Type) as Number? {
            if (!(Toybox has :Complications)) {
                return null;
            }
            try {
                var complication = Complications.getComplication(new Complications.Id(type));
                var value = complication.value;
                return (value instanceof Number) ? value : null;
            } catch (e) {
                return null;
            }
        }

        // The weather's point, unless it is STALE old (the phone away while
        // the watch travelled) and the activity has a location of its own;
        // else the activity's location
        function lastLocation() as Position.Location? {
            var weather = null;
            if (Toybox has :Weather) {
                var conditions = Weather.getCurrentConditions();
                if (conditions != null) {
                    weather = conditions.observationLocationPosition;
                    var seen = conditions.observationTime;
                    if (weather != null && (seen == null || Time.now().value() - seen.value() < STALE)) {
                        return weather;
                    }
                }
            }
            var info = Activity.getActivityInfo();
            var here = (info != null) ? info.currentLocation : null;
            return (here != null) ? here : weather;
        }

        function secondsOf(moment as Time.Moment?) as Number? {
            if (moment == null) {
                return null;
            }
            var local = Gregorian.info(moment, Time.FORMAT_SHORT);
            return local.hour * 3600 + local.min * 60;
        }
    }
}
