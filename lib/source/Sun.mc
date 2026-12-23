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
            var now = clock.hour * 3600 + clock.min * 60;
            var rise = times[0];
            var set = times[1];
            if (rise != null && now < rise) {
                return [true, rise];
            }
            if (set != null && now < set) {
                return [false, set];
            }
            if (rise != null) {
                return [true, rise];
            }
            return null;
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
