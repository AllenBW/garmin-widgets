import Toybox.Lang;

// The one line of words on the face, kept pure so it can be tested. A
// sunrise or sunset is never spelt out (the owner's rule for every face): it
// is a small rising or setting sun (Lib.Icons.sun) beside the number only.
module DaylightText {

    const NO_ICON = 0;
    const RISE = 1;        // a rising sun before the text
    const SET = 2;         // a setting sun before the text

    // [the icon, the text]: "7h 33m of light left" during the day, the rising
    // sun and "9h 12m" until sunrise at night, and where the sun doesn't rise
    // or set today, that sun and "--:--", a time that isn't (a lone "--" set as one short dash).
    // Times are seconds since local midnight; tomorrowRise is Unix seconds.
    // polarDay: the sun never sets today. A part of a minute counts as one,
    // as Lib.Sun.left has it: the two counts stand on the face together.
    function light(now as Number, rise as Number?, set as Number?, tomorrowRise as Number?,
                   dayStart as Number, located as Boolean, polarDay as Boolean) as [Number, String] {
        if (rise != null && now < rise) {
            return [RISE, Lib.Fmt.countdown(rise - now + 59)];
        }
        if (set != null && now < set) {
            return [NO_ICON, Lib.Fmt.countdown(set - now + 59) + " of light left"];
        }
        if (tomorrowRise != null) {
            return [RISE, Lib.Fmt.countdown(tomorrowRise - (dayStart + now) + 59)];
        }
        if (!located) {
            return [NO_ICON, "no location yet"];
        }
        return polarDay ? [SET, "--:--"] : [RISE, "--:--"];
    }

    // The sunrise to count down to, in seconds since midnight: today's, and
    // once it is over tomorrow's, but not before that time of day has gone
    // by too (in autumn it is a minute or more later, and would be counted
    // to today: "1m" just after the Sun came up): until then a whole day,
    // "24h00m", so the count never runs low and jumps back up
    function nextRise(now as Number, rise as Number?, tomorrowRise as Number?, dayStart as Number) as Number? {
        if (rise == null || now < rise || tomorrowRise == null) {
            return rise;
        }
        var at = tomorrowRise - dayStart - 86400;
        return (now >= at) ? at : now;
    }
}
