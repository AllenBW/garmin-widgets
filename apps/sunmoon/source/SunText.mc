import Toybox.Lang;

// The words on the glance and the app, so both say the same thing
(:glance)
module SunText {

    // "Sunset 17:41". With none to come near the poles: "No sunset today",
    // or "No sunrise tomorrow" once the last sunset before the polar night
    // has gone (that day did have its sunrise)
    function headline(s as SunStatus) as String {
        var next = s.nextEvent;
        if (next == null) {
            if (!s.located) {
                return "No location yet";
            }
            var today = s.today;
            var had = (today != null) && ((s.up ? today.set : today.rise) != null);
            return (s.up ? "No sunset " : "No sunrise ") + (had ? "tomorrow" : "today");
        }
        return (s.nextIsRise ? "Sunrise " : "Sunset ") + Lib.Fmt.clockAt(next);
    }

    // "golden hour in 6h 48m" / "golden, ends in 23m" / "golden hour all day"
    // (in it, with no end in the two days worked out: near the poles round
    // the equinoxes the Sun can stay between +6 and -4 degrees)
    function goldenLine(s as SunStatus, now as Number) as String {
        var at = s.goldenAt;
        if (at == null) {
            if (!s.located) {
                return "sync phone or use GPS";
            }
            return s.goldenNow ? "golden hour all day" : "no golden hour soon";
        }
        if (s.goldenNow) {
            return "golden, ends in " + Lib.Fmt.countdown(at - now);
        }
        return "golden hour in " + Lib.Fmt.countdown(at - now);
    }
}
