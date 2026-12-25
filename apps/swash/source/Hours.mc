// Installed by designs/gen_opus.py from designs/opus/mc/Hours.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Lang;
import Toybox.System;

// Which light it is now, for the colouring that goes with the day: the low
// sun's round sunrise and sunset, the high sun's between them, the night's.
// The Sun is the watch's own (Lib.Sun), asked for once the time is lit and
// kept in storage for the next start, whose first frame is then in the right
// light. Until a watch has said, the day is half past six to half past six.
module Hours {

    const LIGHTS = [1, 2, 3] as Array<Number>;     // the colourings of the low sun, the high sun and the night
    const KEY = "Sun";
    const TWILIGHT = 35;                 // minutes before sunrise and after sunset that are not yet night
    const LOW = 75;                      // and after sunrise and before sunset that the sun is low
    const AGAIN = 180;                   // minutes before the watch is asked again,
    const SOON = 10;                     // or when it had no answer

    var rise as Number = 390;
    var set as Number = 1110;
    (:live)
    var held as Boolean = false;         // storage has been read
    (:sample)
    var held as Boolean = true;          // a sample page's day is always the one above, whatever a run before it kept
    var askedAt as Number = -1;          // the minute of the day the watch was last asked,
    var wait as Number = 180;            // and how many before it is again: soon, if it had no answer

    (:live)
    function minute() as Number {
        var clock = System.getClockTime();
        return clock.hour * 60 + clock.min;
    }

    // The sample builds' page has its own hour
    (:sample)
    function minute() as Number {
        return (Sample.PAGE[0] as Number) * 60 + (Sample.PAGE[1] as Number);
    }

    // 0 the low sun, 1 the high sun, 2 the night
    function part(now as Number, up as Number, down as Number) as Number {
        if (now < up - TWILIGHT || now >= down + TWILIGHT) {
            return 2;
        }
        if (now < up + LOW || now >= down - LOW) {
            return 0;
        }
        return 1;
    }

    function colouring() as Number {
        if (!held) {
            held = true;
            var kept = Application.Storage.getValue(KEY);
            if (kept instanceof Number) {
                take(kept / 1440, kept % 1440);
            }
        }
        return LIGHTS[part(minute(), rise, set)];
    }

    // A day's sunrise and sunset, in minutes; false where they make no day
    function take(up as Number, down as Number) as Boolean {
        if (up < 0 || down <= up || down >= 1440) {
            return false;
        }
        rise = up;
        set = down;
        return true;
    }

    // A summer's sunset past midnight, far north, is said as the small hours of a day: this one's last minute
    function late(up as Number, down as Number) as Number {
        return (down <= up || down >= 1440) ? 1439 : down;
    }

    // Whether the watch is to be asked for its sunrise and sunset
    (:live)
    function due() as Boolean {
        return askedAt < 0 || (minute() - askedAt).abs() >= wait;
    }

    (:sample)
    function due() as Boolean {
        return false;
    }

    function ask() as Void {
        askedAt = minute();
        var sun = Lib.Sun.today();
        var up = sun[0];
        var down = sun[1];
        wait = (up == null || down == null) ? SOON : AGAIN;
        if (up == null || down == null) {
            return;
        }
        var was = rise * 1440 + set;
        if (take(up / 60, late(up / 60, down / 60)) && was != rise * 1440 + set) {
            Application.Storage.setValue(KEY, rise * 1440 + set);
        }
    }
}
