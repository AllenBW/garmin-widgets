import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Weather;

module Lib {

    // The owner's everyday readings, shared by the Today and Strata faces:
    // heart rate, outside temperature, distance walked today, the weather's
    // rain, humidity and wind, steps, the watch's battery, alarms, the
    // date. Text comes back as "--" when the watch has nothing yet.
    (:daily)
    module Daily {

        // The live heart rate, else the newest sample the watch logged (one
        // every minute or two at rest), else null.
        function heartRateBpm() as Number? {
            var info = Activity.getActivityInfo();
            var hr = (info != null) ? info.currentHeartRate : null;
            if (hr == null && (ActivityMonitor has :getHeartRateHistory)) {
                var sample = ActivityMonitor.getHeartRateHistory(1, true).next();
                var bpm = (sample != null) ? sample.heartRate : null;
                if (bpm != null && bpm != ActivityMonitor.INVALID_HR_SAMPLE) {
                    hr = bpm;
                }
            }
            return hr;
        }

        function heartRate() as String {
            var hr = heartRateBpm();
            return (hr != null) ? hr.toString() : "--";
        }

        // The heart rate over the last `window` seconds in `bins` equal
        // slices, oldest first: the mean of the logged samples in each
        // slice, or null where there are none. The newest slice takes the
        // live reading when the log has nothing there yet. No face draws it
        // now and only a test asks for it, so it is in development builds
        // alone: the store's (release) builds carry none of its 400 bytes.
        (:debug)
        function heartRateTrace(bins as Number, window as Number) as Array<Number?> {
            var sums = [] as Array<Number>;
            var counts = [] as Array<Number>;
            for (var b = 0; b < bins; b++) {
                sums.add(0);
                counts.add(0);
            }
            if (ActivityMonitor has :getHeartRateHistory) {
                var now = Time.now().value();
                var iterator = ActivityMonitor.getHeartRateHistory(new Time.Duration(window), true);
                var sample = iterator.next();
                while (sample != null) {
                    var bpm = sample.heartRate;
                    var when = sample.when;
                    if (bpm != null && bpm != ActivityMonitor.INVALID_HR_SAMPLE && when != null) {
                        var ago = now - when.value();
                        if (ago >= 0 && ago < window) {
                            var b = bins - 1 - (ago * bins / window);
                            sums[b] += bpm;
                            counts[b] += 1;
                        }
                    }
                    sample = iterator.next();
                }
            }
            var trace = [] as Array<Number?>;
            for (var b = 0; b < bins; b++) {
                trace.add(counts[b] > 0 ? sums[b] / counts[b] : null);
            }
            if (trace[bins - 1] == null) {
                var info = Activity.getActivityInfo();
                var live = (info != null) ? info.currentHeartRate : null;
                if (live != null) {
                    trace[bins - 1] = live;
                }
            }
            return trace;
        }

        const STALE = 3 * 3600;   // seconds: the phone's weather older than this is not shown as now

        // The phone's weather as last synced, or null when there is none or
        // it is STALE old: the watch keeps the last it was sent for as long
        // as the phone is away, and a reading of it is a reading of then.
        // Each of the weather's readings here is from it, so none is shown
        // beside another's dashes (Lib.Slots.conditions keeps the same age)
        function conditions() as Weather.CurrentConditions? {
            var c = (Toybox has :Weather) ? Weather.getCurrentConditions() : null;
            if (c == null) {
                return null;
            }
            var seen = c.observationTime;
            return (seen == null || !stale(seen.value(), Time.now().value())) ? c : null;
        }

        // Whether weather observed at `seen` is STALE old at `now`, both
        // seconds since 1970
        function stale(seen as Number, now as Number) as Boolean {
            return now - seen >= STALE;
        }

        // The outside temperature from the phone's weather, in Celsius;
        // null until the phone has synced, and once that is hours old
        function temperatureCelsius() as Float? {
            var cc = conditions();
            var celsius = (cc != null) ? cc.temperature : null;
            return (celsius != null) ? celsius.toFloat() : null;
        }

        // The outside temperature in the watch's unit, "52°F" or "11°C"
        function temperature() as String {
            var celsius = temperatureCelsius();
            return (celsius != null) ? Lib.Fmt.temperatureWithUnit(celsius) : "--";
        }

        // Distance walked today in centimetres, or null; in wheelchair mode
        // the distance pushed (steps(), below)
        function distanceCm() as Number? {
            var info = ActivityMonitor.getInfo();
            var cm = info.distance;
            if ((cm == null || cm == 0) && (info has :pushes) && (info has :pushGoal) && (info has :pushDistance)
                && wheeled(info.steps, info.stepGoal, info.pushes, info.pushGoal)) {
                cm = info.pushDistance;
            }
            return cm;
        }

        // Distance walked today, "2.3"; the unit is the label
        function distance() as String {
            var cm = distanceCm();
            return (cm != null) ? Lib.Fmt.distanceValue(cm) : "--";
        }

        function distanceLabel() as String {
            return Lib.Fmt.distanceUnit().equals("km") ? "KM" : "MILES";
        }

        // The phone's weather now: chance of rain and relative humidity in
        // percent, wind in metres a second; null until the phone has synced,
        // and once that is hours old
        function rainChance() as Number? {
            var cc = conditions();
            return (cc != null) ? cc.precipitationChance : null;
        }

        function humidity() as Number? {
            var cc = conditions();
            return (cc != null) ? cc.relativeHumidity : null;
        }

        function windSpeed() as Float? {
            var cc = conditions();
            var speed = (cc != null) ? cc.windSpeed : null;
            return (speed != null) ? speed.toFloat() : null;
        }

        // Wind in the watch's distance unit: [value, "mph" or "km/h"], or
        // ["--", unit] with no weather yet, or only hours old
        function wind() as [String, String] {
            var metric = Lib.Fmt.distanceUnit().equals("km");
            var unit = metric ? "km/h" : "mph";
            var speed = windSpeed();
            if (speed == null) {
                return ["--", unit];
            }
            return [Math.round(speed * (metric ? 3.6 : 2.23694)).toNumber().toString(), unit];
        }

        // Steps today, or null. In wheelchair mode the steps and their goal
        // are zeroes and the pushes hold the day's count instead (the SDK),
        // as a Steps reading of Lib.Slots shows them; only the watches with
        // that mode (the Venu 3 and 4, the vívoactive 6) have the pushes
        function steps() as Number? {
            var info = ActivityMonitor.getInfo();
            var count = info.steps;
            if ((info has :pushes) && (info has :pushGoal) && wheeled(count, info.stepGoal, info.pushes, info.pushGoal)) {
                count = info.pushes;
            }
            return count;
        }

        // The goal the day's count is against: the steps', or the pushes'
        function stepGoal() as Number? {
            var info = ActivityMonitor.getInfo();
            var goal = info.stepGoal;
            if ((info has :pushes) && (info has :pushGoal) && wheeled(info.steps, goal, info.pushes, info.pushGoal)) {
                goal = info.pushGoal;
            }
            return goal;
        }

        // Whether the day's count is the pushes (wheelchair mode): the steps
        // and their goal zeroes, and the pushes or their goal counted. The
        // same test as Lib.Slots.wheeled, here too because a face with these
        // readings may link no slots
        function wheeled(steps as Number?, goal as Number?, pushes as Number?, pushGoal as Number?) as Boolean {
            return (steps == null || steps == 0) && (goal == null || goal == 0)
                && ((pushes != null && pushes > 0) || (pushGoal != null && pushGoal > 0));
        }

        // The watch's own battery, 0 to 100
        function watchBattery() as Number {
            return Math.round(System.getSystemStats().battery).toNumber();
        }

        // How many alarms are set. The watch tells apps the count only,
        // never the times.
        function alarms() as Number {
            var settings = Device.settings();
            return (settings has :alarmCount) ? settings.alarmCount : 0;
        }

        // "WED OCT 29"
        function date() as String {
            var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
            return Lang.format("$1$ $2$ $3$", [info.day_of_week, info.month, info.day]).toUpper();
        }
    }
}
