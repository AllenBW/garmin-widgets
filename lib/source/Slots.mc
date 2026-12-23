import Toybox.Activity;
import Toybox.Application;
import Toybox.ActivityMonitor;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.Math;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.UserProfile;
import Toybox.Weather;

module Lib {

    // What a reading slot shows. The watch face editor lets each of the
    // slots hold any complication on the watch, other apps' included; the
    // Garmin ones the faces know get their own icon, number and bar, read from
    // the watch's own APIs where they are steadier than the complication, and
    // anything else shows its short label, its value as it comes (in the
    // watch's units where the complication says what its value is in) and
    // the bar its declared range gives. Uses Daily, Fmt and Sun, so a
    // face links those too.
    (:slots)
    module Slots {

        typedef Reading as [String, String, Float?, String?, Number];

        // Whether a Steps slot shows the distance walked today instead
        // ("3.4" and "MI" or "KM", the bar still the steps against their
        // goal, a hold still opening the steps): each face's StepsAs
        // setting, set by the face as it reads its settings (a Rings
        // reviewer's ask, 2026-12-04; the owner: every face that shows
        // steps gets the choice)
        var distance as Boolean = false;

        // `distance` from the face's StepsAs property (1: the distance), as
        // the face reads its settings; a face without it keeps the steps
        function readStepsAs() as Void {
            var v = null;
            try {
                v = Application.Properties.getValue("StepsAs");
            } catch (e) {
                v = null;
            }
            distance = (v instanceof Number) && v == 1;
        }

        const TREND_WINDOW = 3 * 3600;   // seconds of barometer history the trend looks at
        const TREND = 100.0;             // pascals over the window that make a trend: 1 hPa
        const CLIMB = 10.0;              // metres: more than this in the window, no trend
        const STALE = 3 * 3600;          // seconds: the phone's weather older than this is not shown as now

        enum Kind {
            HEART, STEPS, BATTERY, BODY, STRESS, TEMPERATURE, CALORIES, FLOORS, INTENSITY,
            ALTITUDE, PULSE_OX, BREATH, SUN, NOTIFICATIONS, RECOVERY, VO2, SLEEP, PRESSURE,
            CALENDAR, OTHER
        }

        // The kind for a complication type; OTHER for third-party ones and the
        // Garmin types there is no icon for
        function kindOf(type as Complications.Type?) as Number {
            if (type == null) {
                return OTHER;
            }
            // an API 6.0.2 value: the API 5 watches (Venu 3, Forerunner 265,
            // epix 2) have no symbol for it, so it can't be a case below
            if ((Complications has :COMPLICATION_TYPE_SLEEP_SCORE) && type == Complications.COMPLICATION_TYPE_SLEEP_SCORE) {
                return SLEEP;
            }
            switch (type as Complications.Type) {
                case Complications.COMPLICATION_TYPE_HEART_RATE:          return HEART;
                case Complications.COMPLICATION_TYPE_STEPS:               return STEPS;
                case Complications.COMPLICATION_TYPE_BATTERY:             return BATTERY;
                case Complications.COMPLICATION_TYPE_BODY_BATTERY:        return BODY;
                case Complications.COMPLICATION_TYPE_STRESS:              return STRESS;
                case Complications.COMPLICATION_TYPE_CURRENT_TEMPERATURE:
                case Complications.COMPLICATION_TYPE_CURRENT_WEATHER:     return TEMPERATURE;
                case Complications.COMPLICATION_TYPE_CALORIES:            return CALORIES;
                case Complications.COMPLICATION_TYPE_FLOORS_CLIMBED:      return FLOORS;
                case Complications.COMPLICATION_TYPE_INTENSITY_MINUTES:   return INTENSITY;
                case Complications.COMPLICATION_TYPE_ALTITUDE:            return ALTITUDE;
                case Complications.COMPLICATION_TYPE_PULSE_OX:            return PULSE_OX;
                case Complications.COMPLICATION_TYPE_RESPIRATION_RATE:    return BREATH;
                case Complications.COMPLICATION_TYPE_SUNRISE:
                case Complications.COMPLICATION_TYPE_SUNSET:              return SUN;
                case Complications.COMPLICATION_TYPE_NOTIFICATION_COUNT:  return NOTIFICATIONS;
                case Complications.COMPLICATION_TYPE_RECOVERY_TIME:       return RECOVERY;
                case Complications.COMPLICATION_TYPE_VO2MAX_RUN:
                case Complications.COMPLICATION_TYPE_VO2MAX_BIKE:         return VO2;
                case Complications.COMPLICATION_TYPE_SEA_LEVEL_PRESSURE:  return PRESSURE;
                case Complications.COMPLICATION_TYPE_CALENDAR_EVENTS:     return CALENDAR;
            }
            return OTHER;
        }

        // What a slot shows now: [value, unit (small, after it, or ""), bulbs
        // lit 0..1 or null for none, the label in place of an icon or null,
        // which way: 1 for a sunrise and a rising barometer, -1 for a sunset
        // and a falling one, else 0]
        function read(kind as Number, id as Complications.Id) as Reading {
            switch (kind) {
                case HEART: {
                    var hr = Lib.Daily.heartRateBpm();
                    return [dashes(hr), "", heartFraction(hr), null, 0];
                }
                case STEPS: {
                    var info = monitor();
                    var steps = info.steps;
                    var goal = info.stepGoal;
                    var cm = info.distance;
                    // In wheelchair mode the steps and their goal are zeroes
                    // and the pushes hold the day's count and goal instead
                    // (the SDK); only the watches with that mode (the Venu 3
                    // and 4, the vívoactive 6) have the pushes
                    if ((info has :pushes) && (info has :pushGoal) && (info has :pushDistance)
                        && wheeled(steps, goal, info.pushes, info.pushGoal)) {
                        steps = info.pushes;
                        goal = info.pushGoal;
                        if (cm == null || cm == 0) {
                            cm = info.pushDistance;
                        }
                    }
                    var bar = fraction(steps, goal);
                    if (distance) {
                        return [(cm != null) ? Lib.Fmt.distanceValue(cm) : "--", Lib.Fmt.distanceUnit().toUpper(), bar, null, 0];
                    }
                    return [dashes(steps), "", bar, null, 0];
                }
                case BATTERY: {
                    var level = Lib.Daily.watchBattery();
                    return [level.toString(), "%", fraction(level, 100), null, 0];
                }
                case BODY: {
                    var body = bodyBattery(id);
                    return [dashes(body), "", fraction(body, 100), null, 0];
                }
                case STRESS: {
                    var info = monitor();
                    var stress = (info has :stressScore) ? info.stressScore : null;
                    if (stress == null) {
                        stress = number(id);
                    }
                    return [dashes(stress), "", fraction(stress, 100), null, 0];
                }
                case TEMPERATURE:
                    return temperature();
                case CALORIES:
                    return [dashes(monitor().calories), "", null, null, 0];
                case FLOORS: {
                    var info = monitor();
                    var floors = (info has :floorsClimbed) ? info.floorsClimbed : null;
                    var goal = (info has :floorsClimbedGoal) ? info.floorsClimbedGoal : null;
                    return [dashes(floors), "", fraction(floors, goal), null, 0];
                }
                case INTENSITY: {
                    var info = monitor();
                    var week = (info has :activeMinutesWeek) ? info.activeMinutesWeek : null;
                    var total = (week != null) ? week.total : null;
                    var goal = (info has :activeMinutesWeekGoal) ? info.activeMinutesWeekGoal : null;
                    return [dashes(total), "", fraction(total, goal), null, 0];
                }
                case ALTITUDE:
                    return altitude();
                case PULSE_OX: {
                    var spo2 = number(id);
                    return [dashes(spo2), (spo2 != null) ? "%" : "", fraction(spo2, 100), null, 0];
                }
                case BREATH: {
                    var info = monitor();
                    var rate = (info has :respirationRate) ? info.respirationRate : null;
                    return [dashes((rate != null) ? rate : number(id)), "", null, null, 0];
                }
                case SUN:
                    return sun();
                case NOTIFICATIONS:
                    return [Device.settings().notificationCount.toString(), "", null, null, 0];
                case RECOVERY: {
                    // a field the Venu 3 has no symbol for: `has`, or a crash;
                    // there the slot's own complication, which counts minutes
                    var info = monitor();
                    var hours = (info has :timeToRecovery) ? info.timeToRecovery : hoursOf(number(id));
                    return [dashes(hours), (hours != null) ? "H" : "", null, null, 0];
                }
                case PRESSURE:
                    return pressure(id);
                case SLEEP: {
                    var score = number(id);
                    return [dashes(score), "", fraction(score, 100), null, 0];
                }
            }
            if (kind == VO2) {
                var vo2 = other(id, false);
                vo2[3] = "VO2";
                return vo2;
            }
            return other(id, kind == OTHER);
        }

        // The activity monitor's day as asked for at most once in
        // MONITOR_KEEP ms: each asking is 2.7 ms on the fēnix 8, however
        // often it is asked, and a face reads several slots at once (six on
        // some), each of which asked afresh
        const MONITOR_KEEP = 1000;
        var _monitor as ActivityMonitor.Info? = null;
        var _monitorAt as Number = 0;

        function monitor() as ActivityMonitor.Info {
            var now = System.getTimer();
            var held = _monitor;
            if (held == null || now - _monitorAt > MONITOR_KEEP || now < _monitorAt) {
                held = ActivityMonitor.getInfo();
                _monitor = held;
                _monitorAt = now;
            }
            return held;
        }

        // Whether the day's count is the pushes (wheelchair mode): the steps
        // and their goal zeroes, and the pushes or their goal counted
        function wheeled(steps as Number?, goal as Number?, pushes as Number?, pushGoal as Number?) as Boolean {
            return (steps == null || steps == 0) && (goal == null || goal == 0)
                && ((pushes != null && pushes > 0) || (pushGoal != null && pushGoal > 0));
        }

        // Minutes left to recover as the whole hours a slot shows, rounded
        // up (a minute left is an hour to go), or null
        function hoursOf(minutes as Number?) as Number? {
            if (minutes == null) {
                return null;
            }
            return (minutes > 0) ? (minutes + 59) / 60 : 0;
        }

        // A reading's value as a face that spells only the value spells it:
        // the value, and for the distance its unit after it ("3.4 MI"), which
        // nothing else would say (the Neon Pros' tubes)
        function shown(kind as Number, reading as Reading) as String {
            return (kind == STEPS && distance && reading[1].length() > 0) ? reading[0] + " " + reading[1] : reading[0];
        }

        // A sample build's Steps reading: `steps` and `bar` as the face's
        // sample has them, or 3.4 MI (or 5.5 KM) when the slot shows the
        // distance, so the captures show the choice as the watch would
        function sampleSteps(steps as String, bar as Float) as Reading {
            if (distance) {
                var metric = Lib.Fmt.distanceUnit().equals("km");
                return [metric ? "5.5" : "3.4", metric ? "KM" : "MI", bar, null, 0];
            }
            return [steps, "", bar, null, 0];
        }

        // The word that names a reading when it is set as text, after its
        // value ("72 BPM", "8412 STEPS"); `short` gives a shorter whole
        // word, or a familiar one, for a tight spot ("81% BATT", "64 BODY"),
        // never a cryptic abbreviation. "" where the unit says it
        // ("5280FT"), and "" for the sun: a sunrise or sunset is a small
        // rising or setting sun (Lib.Icons.sun) beside the time, never the
        // word (the owner, 2026-11-29). Other apps' readings use their label.
        function word(kind as Number, reading as Reading, short as Boolean) as String {
            var words = null;
            switch (kind) {
                case HEART:         words = ["BPM", "BPM"]; break;
                case STEPS:         words = distance ? ["", ""] : ["STEPS", "STEPS"]; break;   // the distance: its unit says it
                case BATTERY:       words = ["BATTERY", "BATT"]; break;
                case BODY:          words = ["BODY BATT", "BODY"]; break;
                case STRESS:        words = ["STRESS", "STRESS"]; break;
                case TEMPERATURE:   words = ["TEMP", "TEMP"]; break;
                case CALORIES:      words = ["CAL", "CAL"]; break;
                case FLOORS:        words = ["FLOORS", "FLOORS"]; break;
                case INTENSITY:     words = ["ACTIVE MIN", "MIN"]; break;
                case PULSE_OX:      words = ["SPO2", "SPO2"]; break;
                case BREATH:        words = ["BRPM", "BRPM"]; break;
                case SUN:           words = ["", ""]; break;
                case NOTIFICATIONS: words = ["ALERTS", "ALERTS"]; break;
                case RECOVERY:      words = ["RECOVERY", "REST"]; break;
                case SLEEP:         words = ["SLEEP", "SLEEP"]; break;
                case CALENDAR:      words = ["NEXT", "NEXT"]; break;
            }
            if (words != null) {
                return words[short ? 1 : 0];
            }
            var label = reading[3];
            return (label != null) ? label : "";
        }

        // The complication a press and hold on a slot opens: the weather
        // for the temperature, else the slot's own
        function opens(kind as Number, id as Complications.Id) as Complications.Id {
            return (kind == TEMPERATURE) ? new Complications.Id(Complications.COMPLICATION_TYPE_CURRENT_WEATHER) : id;
        }

        // value / goal, capped at 1; null when either is missing
        function fraction(value as Numeric?, goal as Numeric?) as Float? {
            if (value == null || goal == null || goal <= 0) {
                return null;
            }
            var f = value.toFloat() / goal.toFloat();
            return (f < 0.0) ? 0.0 : ((f > 1.0) ? 1.0 : f);
        }

        function dashes(n as Number?) as String {
            return (n != null) ? n.toString() : "--";
        }

        // Where `value` sits between `low` and `high`, 0..1, or null
        function between(value as Numeric?, low as Numeric?, high as Numeric?) as Float? {
            if (value == null || low == null || high == null || high <= low) {
                return null;
            }
            return fraction(value - low, high - low);
        }

        // A complication's value as text, as it comes: whole numbers plain,
        // fractions to one place, text cut to six characters
        function text(value as Object?) as String {
            if (value == null) {
                return "--";
            }
            if (value instanceof Float || value instanceof Double) {
                var f = value.toFloat();
                return (f.abs() >= 100.0) ? Math.round(f).toNumber().toString() : f.format("%.1f");
            }
            var s = value.toString();
            return (s.length() > 6) ? s.substring(0, 6) as String : s;
        }

        // A label cut to four capitals ("GLU"), or null
        function label(s as String?) as String? {
            if (s == null || s.length() == 0) {
                return null;
            }
            s = s.toUpper();
            return (s.length() > 4) ? s.substring(0, 4) as String : s;
        }

        // ------------------------------------------------------------- readers

        function complication(id as Complications.Id) as Complications.Complication? {
            if (!(Toybox has :Complications)) {
                return null;
            }
            try {
                return Complications.getComplication(id);
            } catch (e) {
                return null;
            }
        }

        // The complication's value as a whole number, or null
        function number(id as Complications.Id) as Number? {
            var c = complication(id);
            var value = (c != null) ? c.value : null;
            if (value instanceof Number) {
                return value;
            }
            if (value instanceof Float || value instanceof Double || value instanceof Long) {
                return Math.round(value.toFloat()).toNumber();
            }
            return null;
        }

        // A complication shown as it comes: its value (in the watch's units
        // where it says what it is in: converted), its range as the bar, and
        // for OTHER its short label in place of an icon
        function other(id as Complications.Id, labelled as Boolean) as Reading {
            var c = complication(id);
            if (c == null) {
                return ["--", "", null, labelled ? "?" : null, 0];
            }
            var bar = null;
            var ranges = c.ranges;
            var value = c.value;
            if (ranges != null && ranges.size() >= 2 && (value instanceof Number || value instanceof Float)) {
                bar = between(value, ranges[0], ranges[ranges.size() - 1]);
            }
            var name = label(c.shortLabel);
            if (name == null) {
                name = label(c.longLabel);
            }
            var tag = labelled ? ((name != null) ? name : "?") : null;
            var unit = c.unit;
            var shown = (value instanceof Number || value instanceof Float || value instanceof Double || value instanceof Long)
                ? converted(id.getType(), unit, value as Numeric) : null;
            if (shown != null) {
                return [shown[0], shown[1], bar, tag, 0];
            }
            return [text(value), (unit instanceof String && unit.length() <= 3) ? unit : "", bar, tag, 0];
        }

        // A complication's number in the watch's units, [value, unit], or
        // null to show it as it comes. A value given with one of
        // Complications' units is in metres, metres a second, degrees
        // Celsius or grams, and it is the face's to convert it to the
        // watch's settings (the SDK); some of Garmin's own come in one with
        // no unit given: the weekly distances in metres, the race
        // predictions in seconds and their paces in metres a second. A unit
        // given as text means the value is as it is to be shown.
        function converted(type as Complications.Type, unit as Object?, value as Numeric) as [String, String]? {
            if (unit instanceof String) {
                return null;
            }
            var v = value.toFloat();
            // the race predictions (the 5K to the marathon) are four types
            // in a row, and their paces the four after them
            if (type >= Complications.COMPLICATION_TYPE_RACE_PREDICTOR_5K && type <= Complications.COMPLICATION_TYPE_RACE_PREDICTOR_MARATHON) {
                return [race(Math.round(v).toNumber()), ""];
            }
            if (type >= Complications.COMPLICATION_TYPE_RACE_PACE_PREDICTOR_5K && type <= Complications.COMPLICATION_TYPE_RACE_PACE_PREDICTOR_MARATHON) {
                // the time a kilometre or a mile takes, as the watch is set
                return [(v > 0.0) ? race(Math.round((Device.flag(Device.DISTANCE_METRIC) ? 1000.0 : 1609.344) / v).toNumber()) : "--", ""];
            }
            if (type == Complications.COMPLICATION_TYPE_WEEKLY_RUN_DISTANCE || type == Complications.COMPLICATION_TYPE_WEEKLY_BIKE_DISTANCE) {
                unit = Complications.UNIT_DISTANCE;
            }
            if (unit == Complications.UNIT_DISTANCE) {
                return [Lib.Fmt.distanceValue(Math.round(v * 100.0).toNumber()), Lib.Fmt.distanceUnit().toUpper()];
            }
            if (unit == Complications.UNIT_ELEVATION || unit == Complications.UNIT_HEIGHT) {
                var feet = Device.flag(Device.FEET);   // the same setting as altitude
                return [text(feet ? v * 3.28084 : v), feet ? "FT" : "M"];
            }
            if (unit == Complications.UNIT_SPEED) {
                var metric = Device.flag(Device.DISTANCE_METRIC);
                return [text(v * (metric ? 3.6 : 2.23694)), metric ? "KM/H" : "MPH"];
            }
            if (unit == Complications.UNIT_TEMPERATURE) {
                return [Lib.Fmt.temperatureValue(v) + "°", ""];
            }
            if (unit == Complications.UNIT_WEIGHT) {
                var kg = Device.settings().weightUnits == System.UNIT_METRIC;
                return [text(kg ? v / 1000.0 : v / 453.59237), ""];
            }
            return null;
        }

        // Seconds as a race's time: "25:34", or "3:45:12" from an hour
        function race(seconds as Number) as String {
            var s = (seconds < 0) ? 0 : seconds;
            var hours = s / 3600;
            var tail = ((s / 60) % 60).format((hours > 0) ? "%02d" : "%d") + ":" + (s % 60).format("%02d");
            return (hours > 0) ? hours.toString() + ":" + tail : tail;
        }

        // How far the heart rate sits from resting towards the maximum. The
        // resting rate and the zones are kept for PROFILE_EVERY ms: they
        // change a day at a time, and the asking is two calls every reading
        const PROFILE_EVERY = 600000;
        var _profileAt as Number? = null;    // System.getTimer() at the last asking
        var _resting as Number = 40;
        var _most as Number? = null;

        function heartFraction(hr as Number?) as Float? {
            if (hr == null || !(Toybox has :UserProfile)) {
                return null;
            }
            var now = System.getTimer();
            var at = _profileAt;
            if (at == null || now - at < 0 || now - at >= PROFILE_EVERY) {
                var profile = UserProfile.getProfile();
                var resting = profile.restingHeartRate;
                var zones = UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_GENERIC);
                _resting = (resting != null && resting > 0) ? resting : 40;
                _most = (zones != null && zones.size() > 0) ? zones[zones.size() - 1] : null;
                _profileAt = now;
            }
            return between(hr, _resting, _most);
        }

        // The newest Body Battery sample, else the complication
        function bodyBattery(id as Complications.Id) as Number? {
            if ((Toybox has :SensorHistory) && (Toybox.SensorHistory has :getBodyBatteryHistory)) {
                var sample = SensorHistory.getBodyBatteryHistory({:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST}).next();
                if (sample != null && sample.data != null) {
                    return (sample.data as Numeric).toNumber();
                }
            }
            return number(id);
        }

        // The phone's weather as last synced, or null when there is none or
        // it is STALE old: the watch keeps the last it was sent for as long
        // as the phone is away, and a reading of it is a reading of then
        function conditions() as Weather.CurrentConditions? {
            var c = (Toybox has :Weather) ? Weather.getCurrentConditions() : null;
            if (c == null) {
                return null;
            }
            var seen = c.observationTime;
            return (seen == null || Time.now().value() - seen.value() < STALE) ? c : null;
        }

        // The temperature in the watch's unit with a degree sign; the bar is
        // where it sits between today's forecast low and high
        function temperature() as Reading {
            var cc = conditions();
            var now = (cc != null) ? cc.temperature : null;
            if (now == null) {
                return ["--", "", null, null, 0];
            }
            var today = cc as Weather.CurrentConditions;
            return [Lib.Fmt.temperatureValue(now) + "°", "", between(now, today.lowTemperature, today.highTemperature), null, 0];
        }

        // The next sunrise or sunset; the bar is how much of the day (or the
        // night) has gone by
        function sun() as Reading {
            var times = Lib.Sun.today();
            var next = Lib.Sun.next(times);
            if (next == null) {
                return ["--:--", "", null, null, 0];
            }
            var clock = System.getClockTime();
            var now = clock.hour * 3600 + clock.min * 60;
            var rise = times[0];
            var set = times[1];
            var bar = null;
            if (rise != null && set != null) {
                if (!next[0]) {
                    bar = between(now, rise, set);                       // the day so far
                } else {
                    var length = 86400 - (set - rise);                   // the night, across midnight
                    var gone = (now >= set) ? now - set : now + 86400 - set;
                    bar = fraction(gone, length);
                }
            }
            return [Lib.Fmt.clock(next[1]), "", bar, null, next[0] ? 1 : -1];
        }

        // Altitude in feet or metres as the watch is set
        function altitude() as Reading {
            var info = Activity.getActivityInfo();
            var metres = (info != null) ? info.altitude : null;
            if (metres == null && (Toybox has :SensorHistory) && (Toybox.SensorHistory has :getElevationHistory)) {
                var sample = SensorHistory.getElevationHistory({:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST}).next();
                metres = (sample != null && sample.data != null) ? (sample.data as Numeric).toFloat() : null;
            }
            var feet = Device.flag(Device.FEET);
            if (metres == null) {
                return ["--", "", null, null, 0];
            }
            return [Math.round(feet ? metres * 3.28084 : metres).toNumber().toString(), feet ? "FT" : "M", null, null, 0];
        }

        // Sea-level pressure in inHg on a watch set to statute units, else hPa;
        // else whatever the complication says
        function pressure(id as Complications.Id) as Reading {
            var info = Activity.getActivityInfo();
            // not on the vívoactive 6 (no barometer): asked with `has`
            var pa = (info != null && info has :meanSeaLevelPressure) ? info.meanSeaLevelPressure : null;
            if (pa == null) {
                // the complication's value, in pascals (the simulator's) or hectopascals
                var c = complication(id);
                var v = (c != null) ? c.value : null;
                if (v instanceof Number || v instanceof Float) {
                    pa = (v > 2000) ? v : v * 100;
                }
            }
            if (pa == null) {
                return other(id, false);
            }
            var trend = pressureTrend();
            if (Device.flag(Device.FEET)) {   // the same setting as altitude
                return [(pa / 3386.39).format("%.2f"), "INHG", null, null, trend];
            }
            return [Math.round(pa / 100.0).toNumber().toString(), "HPA", null, null, trend];
        }

        // The trend is kept for ten minutes: it moves over hours, and each
        // read opens four history iterators, which a face would otherwise do
        // every minute and every wake
        const TREND_EVERY = 600000;
        var trendAt as Number? = null;      // System.getTimer() at the last read
        var trendKept as Number = 0;

        // The barometer over the last three hours, newest sample against
        // oldest: 1 rising, -1 falling, 0 steady (or not known), as last
        // read within TREND_EVERY
        function pressureTrend() as Number {
            var now = System.getTimer();
            var at = trendAt;
            if (at != null && now - at >= 0 && now - at < TREND_EVERY) {
                return trendKept;
            }
            trendKept = readTrend();
            trendAt = now;
            return trendKept;
        }

        // The same, read now. Climbing or descending moves the pressure too
        // (about 12 Pa a metre), so the trend is left out when the altitude
        // changed in the window.
        function readTrend() as Number {
            if (!(Toybox has :SensorHistory) || !(Toybox.SensorHistory has :getPressureHistory)) {
                return 0;
            }
            var window = new Time.Duration(TREND_WINDOW);
            var change = ends(SensorHistory.getPressureHistory({:period => window, :order => SensorHistory.ORDER_NEWEST_FIRST}),
                              SensorHistory.getPressureHistory({:period => window, :order => SensorHistory.ORDER_OLDEST_FIRST}));
            var climb = null;
            if (change != null && (Toybox.SensorHistory has :getElevationHistory)) {
                climb = ends(SensorHistory.getElevationHistory({:period => window, :order => SensorHistory.ORDER_NEWEST_FIRST}),
                             SensorHistory.getElevationHistory({:period => window, :order => SensorHistory.ORDER_OLDEST_FIRST}));
            }
            return trend(change, climb);
        }

        // The trend from the pressure's change (Pa) and the altitude's (m)
        // over the window
        function trend(change as Float?, climb as Float?) as Number {
            if (change == null || (climb != null && climb.abs() > CLIMB)) {
                return 0;
            }
            return (change >= TREND) ? 1 : ((change <= -TREND) ? -1 : 0);
        }

        // Newest minus oldest sample, reading only from each end, or null
        function ends(newestFirst as SensorHistory.SensorHistoryIterator,
                      oldestFirst as SensorHistory.SensorHistoryIterator) as Float? {
            var newest = first(newestFirst);
            var oldest = first(oldestFirst);
            return (newest != null && oldest != null) ? newest - oldest : null;
        }

        // The first sample with data, giving up after a few empty ones
        function first(iterator as SensorHistory.SensorHistoryIterator) as Float? {
            for (var i = 0; i < 5; i++) {
                var sample = iterator.next();
                if (sample == null) {
                    return null;
                }
                var data = sample.data;
                if (data != null) {
                    return (data as Numeric).toFloat();
                }
            }
            return null;
        }
    }
}
