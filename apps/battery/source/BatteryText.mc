import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

// The words on the glance and the app, in one place so both say the same
// thing. Lib.Fmt is glance-safe, so both can use it.
(:glance)
module BatteryText {

    // "CHARGING 64%" on the charger, else `idle`
    function title(s as BatterySummary, idle as String) as String {
        return s.charging ? "CHARGING " + s.level.toString() + "%" : idle;
    }

    // "6d 4h left", or the watch's own estimate while the log fills up; on
    // the charger "42m to full"
    function headline(s as BatterySummary) as String {
        if (s.charging) {
            if (s.full) {
                return "Full";
            }
            if (splits(s)) {
                return countdown(s) + " to full";
            }
            return "Charging";
        }
        var hours = s.hoursLeft;
        if (hours != null) {
            return Lib.Fmt.duration(hours) + " left";
        }
        var days = s.watchDays;
        if (days != null) {
            return "~" + days.format("%d") + "d left";
        }
        return s.level.toString() + "%";
    }

    // "charge by Sun 2 Nov", or what is still missing; on the charger
    // "full at 14:32"
    function chargeLine(s as BatterySummary) as String {
        if (s.charging) {
            var fullAt = s.fullAt;
            if (s.full) {
                return lastsLine(s);
            }
            if (fullAt != null) {
                return "full at " + Lib.Fmt.clockAt(fullAt);
            }
            return "timing the charge";
        }
        var by = s.chargeBy;
        if (by != null) {
            return "charge by " + Lib.Fmt.shortDate(by);
        }
        return "watch estimate, logging day 1";
    }

    // Whether the headline can be told in two lines, the time alone above
    // and toFullLine under it: on the charger with a time to full
    function splits(s as BatterySummary) as Boolean {
        return s.charging && !s.full && s.toFull != null;
    }

    // "1h 07m": the time to full alone, where "1h 07m to full" is too wide
    function countdown(s as BatterySummary) as String {
        var toFull = s.toFull as Number;
        return Lib.Fmt.countdown((toFull < 60) ? 60 : toFull);
    }

    // "to full at 14:32": the line under countdown, so the two read on
    function toFullLine(s as BatterySummary) as String {
        var fullAt = s.fullAt;
        return (fullAt != null) ? "to full at " + Lib.Fmt.clockAt(fullAt) : "to full";
    }

    // chargeLine where a glance row is too narrow for it: the first day's
    // (274 px on the Venu 4 41 mm, 176 on the Forerunner 955), or a long date
    // on the narrowest (140 px on the Forerunner 255S)
    function shortLine(s as BatterySummary) as String {
        if (s.charging) {
            return chargeLine(s);
        }
        var by = s.chargeBy;
        return (by != null) ? "by " + Lib.Fmt.shortDate(by) : "watch estimate";
    }

    // "lasts 5d 19h": what the charge so far is good for at the recent pace
    function lastsLine(s as BatterySummary) as String {
        var hours = s.hoursLeft;
        return (hours != null) ? "lasts " + Lib.Fmt.duration(hours) : "";
    }

    // "+82% an hour": the charger's speed at this level; nothing when full,
    // as a full battery gains nothing
    function speedLine(s as BatterySummary) as String {
        var perHour = s.perHour;
        return (perHour != null && !s.full) ? "+" + perHour.format("%.0f") + "% an hour" : "";
    }

    // "pace -11%/day"
    function paceLine(s as BatterySummary) as String {
        var pace = s.pace;
        if (pace == null) {
            return "no full day yet";
        }
        return "pace -" + pace.format("%.0f") + "%/day";
    }

    // "Wed -19% · 2h activity": the heavy day, when there is one
    function heavyLine(s as BatterySummary, heavy as Number?, heavyHours as Float) as String {
        var drain = (heavy != null) ? s.drains[heavy] : null;
        if (heavy == null || drain == null) {
            return "";
        }
        var text = dayName(s.dayStarts[heavy]) + " -" + drain.format("%.0f") + "%";
        if (heavyHours >= 0.5) {
            text += " · " + Lib.Fmt.duration(heavyHours) + " activity";
        }
        return text;
    }

    function dayName(dayStart as Number) as String {
        var info = Gregorian.info(new Time.Moment(dayStart + 43200), Time.FORMAT_MEDIUM);
        return info.day_of_week.toString();
    }
}
