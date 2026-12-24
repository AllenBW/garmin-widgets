import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Weather;

// What a slot on the Field face can show. The numbers are the values stored
// in the Slot1..Slot3 properties (resources/settings/settings.xml).
module Slots {

    const HEART_RATE = 0;
    const STEPS = 1;
    const BODY_BATTERY = 2;
    const CALORIES = 3;
    const FLOORS = 4;
    const DISTANCE = 5;
    const STRESS = 6;
    const SUNRISE = 7;
    const SUNSET = 8;
    const CALENDAR = 9;
    const RECOVERY = 10;
    const SLEEP = 11;
    const HIGH_LOW = 12;

    const STALE = 3 * 3600;     // seconds: the phone's weather older than this is not shown as now

    // The words over a slot's value; "" for a sunrise or sunset, which has a
    // rising or setting sun drawn there instead (sunIcon), never the word
    function label(kind as Number) as String {
        switch (kind) {
            case HEART_RATE:   return "HR";
            case STEPS:        return "STEPS";
            case BODY_BATTERY: return "BODY BATT";
            case CALORIES:     return "KCAL";
            case FLOORS:       return "FLOORS";
            case DISTANCE:     return "DIST";
            case STRESS:       return "STRESS";
            case CALENDAR:     return "NEXT EVENT";
            case RECOVERY:     return "RECOVERY";
            case SLEEP:        return "SLEEP";
            case HIGH_LOW:     return "HI / LO";
        }
        return "";
    }

    // 1 for a sunrise and -1 for a sunset, whose label is Lib.Icons.sun
    // rising or setting; 0 for every other kind, which has words
    function sunIcon(kind as Number) as Number {
        return (kind == SUNRISE) ? 1 : (kind == SUNSET) ? -1 : 0;
    }

    function color(kind as Number) as ColorType {
        switch (kind) {
            case HEART_RATE:   return 0xFF4D4D;
            case BODY_BATTERY: return 0x46D18A;
            case STRESS:       return 0xFF7A3D;
            case SUNRISE:      return 0xFFB020;
            case SUNSET:       return 0xFF7A3D;
        }
        return 0xF2F2F2;
    }

    // Current value as display text, "--" when the watch has nothing yet.
    function value(kind as Number) as String {
        switch (kind) {
            case HEART_RATE:   return heartRate();
            case STEPS:        return steps();
            case BODY_BATTERY: return newestSample(:getBodyBatteryHistory);
            case CALORIES:     return calories();
            case FLOORS:       return floors();
            case DISTANCE:     return distance();
            case STRESS:       return newestSample(:getStressHistory);
            case SUNRISE:      return sunTime(0);
            case SUNSET:       return sunTime(1);
            case CALENDAR:     return complicationText(Complications.COMPLICATION_TYPE_CALENDAR_EVENTS);
            case RECOVERY:     return recovery();
            case SLEEP:        return complicationText(sleepType());
            case HIGH_LOW:     return highLow();
        }
        return "--";
    }

    // The native complication a press-and-hold on the slot should open, or
    // null when there is no matching widget (distance).
    function complicationType(kind as Number) as Complications.Type? {
        switch (kind) {
            case HEART_RATE:   return Complications.COMPLICATION_TYPE_HEART_RATE;
            case STEPS:        return Complications.COMPLICATION_TYPE_STEPS;
            case BODY_BATTERY: return Complications.COMPLICATION_TYPE_BODY_BATTERY;
            case CALORIES:     return Complications.COMPLICATION_TYPE_CALORIES;
            case FLOORS:       return Complications.COMPLICATION_TYPE_FLOORS_CLIMBED;
            case STRESS:       return Complications.COMPLICATION_TYPE_STRESS;
            case SUNRISE:      return Complications.COMPLICATION_TYPE_SUNRISE;
            case SUNSET:       return Complications.COMPLICATION_TYPE_SUNSET;
            case CALENDAR:     return Complications.COMPLICATION_TYPE_CALENDAR_EVENTS;
            case RECOVERY:     return Complications.COMPLICATION_TYPE_RECOVERY_TIME;
            case SLEEP:        return sleepType();
            case HIGH_LOW:     return Complications.COMPLICATION_TYPE_HIGH_LOW_TEMPERATURE;
        }
        return null;
    }

    // The sleep score complication, or null on the API 5 watches (Venu 3,
    // Forerunner 265, epix 2), which have no symbol for this 6.0.2 value
    function sleepType() as Complications.Type? {
        if (Complications has :COMPLICATION_TYPE_SLEEP_SCORE) {
            return Complications.COMPLICATION_TYPE_SLEEP_SCORE;
        }
        return null;
    }

    // ------------------------------------------------------------- sources

    function heartRate() as String {
        var info = Activity.getActivityInfo();
        var hr = (info != null) ? info.currentHeartRate : null;
        return (hr != null) ? hr.toString() : "--";
    }

    // Today's [steps, their goal, centimetres walked]; in wheelchair mode
    // (the Venu 3 and 4, the vívoactive 6) the watch gives zeroes for the
    // first two and holds the day's count, goal and distance as the pushes'
    // (as Lib.Daily, which this face does not link)
    function day() as [Number?, Number?, Number?] {
        var info = ActivityMonitor.getInfo();
        var steps = info.steps;
        var goal = info.stepGoal;
        var cm = info.distance;
        if ((steps == null || steps == 0) && (goal == null || goal == 0)
            && (info has :pushes) && (info has :pushGoal) && (info has :pushDistance)) {
            var pushes = info.pushes;
            var target = info.pushGoal;
            if ((pushes != null && pushes > 0) || (target != null && target > 0)) {
                steps = pushes;
                goal = target;
                cm = (cm == null || cm == 0) ? info.pushDistance : cm;
            }
        }
        return [steps, goal, cm];
    }

    function steps() as String {
        var steps = day()[0];
        return (steps != null) ? Lib.Fmt.thousands(steps) : "--";
    }

    function calories() as String {
        var kcal = ActivityMonitor.getInfo().calories;
        return (kcal != null) ? Lib.Fmt.thousands(kcal) : "--";
    }

    function floors() as String {
        var info = ActivityMonitor.getInfo();
        var floors = (info has :floorsClimbed) ? info.floorsClimbed : null;   // not every watch has the field
        return (floors != null) ? floors.toString() : "--";
    }

    function distance() as String {
        var cm = day()[2];
        return (cm != null) ? Lib.Fmt.distance(cm) : "--";
    }

    // Today's [sunrise, sunset] in seconds since midnight, from the watch's
    // own two complications; either is null when the watch has none. Not
    // Lib.Sun.today(): its fallback works them out from the weather's place,
    // which a watch gives only to an app with the Positioning permission.
    // Field asks for none, so that fallback never found a place here, and
    // a face in use does not start asking where its wearer is for it.
    function sunTimes() as [Number?, Number?] {
        return [Lib.Sun.fromComplication(Complications.COMPLICATION_TYPE_SUNRISE),
                Lib.Sun.fromComplication(Complications.COMPLICATION_TYPE_SUNSET)];
    }

    // How long until the sunrise (index 0) or the sunset (index 1)
    function sunTime(index as Number) as String {
        var clock = System.getClockTime();
        return sunText(sunTimes()[index], clock.hour * 3600 + clock.min * 60);
    }

    // How long from `now` to a sunrise or sunset (seconds since midnight), "--" for none
    function sunText(seconds as Number?, now as Number) as String {
        return (seconds != null) ? Lib.Sun.left(seconds, now) : "--";
    }

    // Hours until recovered from the last activity, "0h" when recovered.
    function recovery() as String {
        var info = ActivityMonitor.getInfo();
        var hours = (info has :timeToRecovery) ? info.timeToRecovery : null;
        return (hours != null) ? hours.toString() + "h" : "--";
    }

    // Today's forecast high and low, "18/9°": not when the phone's weather
    // it came with is STALE old, when its first day may be a day gone
    function highLow() as String {
        if (!(Toybox has :Weather) || !(Weather has :getDailyForecast) || stale(Weather.getCurrentConditions())) {
            return "--";
        }
        var days = Weather.getDailyForecast();
        if (days == null || days.size() == 0) {
            return "--";
        }
        var high = days[0].highTemperature;
        var low = days[0].lowTemperature;
        if (high == null || low == null) {
            return "--";
        }
        return Lib.Fmt.temperatureValue(high) + "/" + Lib.Fmt.temperature(low);
    }

    // Whether the phone's weather is STALE old: the watch keeps the last it
    // was sent for as long as the phone is away, and a reading of it is a
    // reading of then. Weather that says no time is taken as now.
    function stale(conditions as Weather.CurrentConditions?) as Boolean {
        var seen = (conditions != null) ? conditions.observationTime : null;
        return seen != null && Time.now().value() - seen.value() >= STALE;
    }

    // A complication's value as text (a Number or a String), or "--".
    function complicationText(type as Complications.Type?) as String {
        if (type == null || !(Toybox has :Complications)) {
            return "--";
        }
        try {
            var value = Complications.getComplication(new Complications.Id(type as Complications.Type)).value;
            if (value instanceof Number || value instanceof String) {
                return value.toString();
            }
        } catch (e) {
            // not available on this watch
        }
        return "--";
    }

    // Newest sample of a SensorHistory series (Body Battery, stress), 0-100.
    function newestSample(getter as Symbol) as String {
        if (!(Toybox has :SensorHistory) || !(Toybox.SensorHistory has getter)) {
            return "--";
        }
        var options = {:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST};
        var iterator = null;
        if (getter == :getBodyBatteryHistory) {
            iterator = SensorHistory.getBodyBatteryHistory(options);
        } else if (getter == :getStressHistory) {
            iterator = SensorHistory.getStressHistory(options);
        }
        if (iterator == null) {
            return "--";
        }
        var sample = iterator.next();
        if (sample == null || sample.data == null) {
            return "--";
        }
        return (sample.data as Numeric).toNumber().toString();
    }
}
