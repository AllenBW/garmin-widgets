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
    // polarDay: the sun never sets today.
    function light(now as Number, rise as Number?, set as Number?, tomorrowRise as Number?,
                   dayStart as Number, located as Boolean, polarDay as Boolean) as [Number, String] {
        if (rise != null && now < rise) {
            return [RISE, Lib.Fmt.countdown(rise - now)];
        }
        if (set != null && now < set) {
            return [NO_ICON, Lib.Fmt.countdown(set - now) + " of light left"];
        }
        if (tomorrowRise != null) {
            return [RISE, Lib.Fmt.countdown(tomorrowRise - (dayStart + now))];
        }
        if (!located) {
            return [NO_ICON, "no location yet"];
        }
        return polarDay ? [SET, "--:--"] : [RISE, "--:--"];
    }
}
