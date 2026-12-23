import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;

// The settings from the phone (resources/settings), each with its default
// when a value is missing or odd. Shared by the glance and the app.
(:glance)
module SaunaSettings {

    function number(key as String, fallback as Number) as Number {
        try {
            var v = Properties.getValue(key);
            if (v instanceof Number) {
                return v;
            }
            if (v instanceof Float) {
                return v.toNumber();
            }
        } catch (e) {
        }
        return fallback;
    }

    function bool(key as String, fallback as Boolean) as Boolean {
        try {
            var v = Properties.getValue(key);
            if (v instanceof Boolean) {
                return v;
            }
        } catch (e) {
        }
        return fallback;
    }

    function clamp(v as Number, lo as Number, hi as Number) as Number {
        return v < lo ? lo : (v > hi ? hi : v);
    }

    // The watch's unit by default (2), as Lib.Device keeps the watch's
    // settings; 0 is Fahrenheit, 1 Celsius
    function applyUnit() as Void {
        var unit = number("TempUnit", 2);
        if (unit == 2) {
            SaunaText.fahrenheit = Lib.Device.settings().temperatureUnits != System.UNIT_METRIC;
        } else {
            SaunaText.fahrenheit = unit == 0;
        }
    }

    function meditation() as Boolean {
        return number("ActivityType", 0) == 0;
    }

    // The thermometer notices the door: going in and going out, each on its own
    function autoIn() as Boolean {
        return bool("AutoIn", true);
    }

    function autoOut() as Boolean {
        return bool("AutoOut", true);
    }

    // Tenths: 10 is the plan's rate as is, 6 more eager, 15 more relaxed
    function sensitivity() as Float {
        return clamp(number("DoorSensitivity", 10), 3, 30) / 10.0;
    }

    // Degrees C on the watch's own thermometer; 0 is off
    function hotTemp() as Float {
        var v = number("HotWatch", 50);
        return (v == 0 ? 0 : clamp(v, 40, 80)).toFloat();
    }

    // The heart-rate coaching rules, each with its own switch (applied by the view)
    function coachHrHigh() as Boolean {
        return bool("CoachHrHigh", true);
    }

    function coachRecovery() as Boolean {
        return bool("CoachRecovery", true);
    }

    function recoveryHr() as Number {
        return clamp(number("RecoveryHr", 110), 80, 160);
    }

    function coachStand() as Boolean {
        return bool("CoachStand", true);
    }

    function logHrv() as Boolean {
        return bool("LogHrv", true);
    }

    // The heart-rate ceiling: the setting, or 180 minus the profile's age, or
    // the top of Garmin's zone 4 for this user, or off when none is known
    function ceiling() as Number {
        var v = number("HrCeiling", 0);
        if (v > 0) {
            return clamp(v, 100, 220);
        }
        if (!(Toybox has :UserProfile)) {
            return 0;
        }
        try {
            var profile = UserProfile.getProfile();
            var born = profile.birthYear;
            if (born != null && born > 1900) {
                var year = Gregorian.info(Time.now(), Time.FORMAT_SHORT).year;
                var age = year - born;
                if (age >= 10 && age <= 100) {
                    return 180 - age;
                }
            }
            var zones = UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_GENERIC);
            if (zones.size() >= 5 && zones[4] > 100) {
                return zones[4];
            }
        } catch (e) {
        }
        return 0;
    }

    // The plan for one kind, from its group of settings (minutes on the phone, seconds here)
    function plan(kind as Number) as SaunaPlan {
        var p = new SaunaPlan(kind);
        var k = kind == KIND_STEAM ? "Steam" : "Sauna";
        p.roundTarget = clamp(number(k + "Round", p.roundTarget / 60), 0, 60) * 60;
        p.roundMax = clamp(number(k + "Max", p.roundMax / 60), 0, 90) * 60;
        p.breakTarget = clamp(number(k + "Break", p.breakTarget / 60), 0, 60) * 60;
        p.rounds = clamp(number(k + "Rounds", p.rounds), 1, 12);
        p.heatCap = clamp(number(k + "Cap", p.heatCap / 60), 0, 180) * 60;
        p.weekSessions = clamp(number(k + "WeekSessions", p.weekSessions), 1, 14);
        p.weekMinutes = clamp(number(k + "WeekMinutes", p.weekMinutes), 1, 600);
        return p;
    }
}
