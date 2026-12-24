import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

module Lib {

    // A face's look: the settings as chosen (YOURS), looks for seeing it
    // easily (high visibility: white and a fluorescent colour, the readings
    // larger, in orange (BRIGHT), blue (BRIGHT_BLUE) or green
    // (BRIGHT_GREEN); LOW, low light: the same sizes in warm cream), and
    // DAILY, one of the face's personas, the next each day. Holding the time
    // steps through them in ORDER; the phone app's "Look" setting picks one
    // too, and whichever was changed last wins. Each face draws the looks
    // its own way; this keeps which one is on. The numbers are stored on
    // watches, so new looks take new numbers at the end.
    (:look)
    module Look {

        enum Mode { YOURS, BRIGHT, LOW, DAILY, BRIGHT_BLUE, BRIGHT_GREEN }
        const MODES = 6;
        const ORDER = [YOURS, BRIGHT, BRIGHT_BLUE, BRIGHT_GREEN, LOW, DAILY] as Array<Number>;
        const SHOWN = 2500;        // ms the look's name stands in for the date after a hold

        // The looks' colours
        const BLAZE = 0xFF6A13;    // fluorescent orange: high visibility's accent
        const VOLT = 0x5CFF2E;     // fluorescent green
        const FLARE = 0xD4FF1A;    // fluorescent yellow-green
        const ARC = 0x2EA8FF;      // electric blue
        const WHITE = 0xFFFFFF;
        const CREAM = 0xF0D2A8;    // low light's text
        const GLOW = 0xFF9A3C;     // and its accent

        const KEY = "Look";        // the phone's setting, and in storage the look on now
        const SEEN = "LookSeen";   // the phone's setting when last taken up

        var changedAt as Number? = null;

        // The property the watch's own menu is writing, while the app takes the
        // choice up (WatchMenu.choose), KEY for a look; else null. A pick there
        // is a choice even of what the list already stood at, which nothing
        // else shows.
        var picked as String? = null;

        // The look on now. The phone's setting is read beside it: one that is
        // not the look kept, nor what was last seen there, was chosen while
        // the face was not running (Connect IQ calls onSettingsChanged only
        // while it runs), and is taken up here, at the start that follows.
        function mode() as Number {
            var m = Application.Storage.getValue(KEY);
            var phone = null;
            try {
                phone = Application.Properties.getValue(KEY);
            } catch (e) {
                phone = null;                   // a face with no Look setting: the hold alone keeps it
            }
            if (!(m instanceof Number)) {
                m = phone;
            } else if (phone instanceof Number && phone != m) {
                m = apart(m, phone);
            }
            return (m instanceof Number && m >= 0 && m < MODES) ? m : YOURS;
        }

        // The look kept and the phone's setting differ: the phone's if it was
        // moved since last seen; else a hold's from before a hold moved the
        // phone's setting too (2026-11-27), moved now, so it is asked once
        function apart(kept as Number, phone as Number) as Number {
            var seen = Application.Storage.getValue(SEEN);
            if (phone == ((seen instanceof Number) ? seen : YOURS)) {
                take(kept);
                return kept;
            }
            Application.Storage.setValue(SEEN, phone);
            Application.Storage.setValue(KEY, phone);
            return phone;
        }

        // Any of the high visibility looks
        function bright(m as Number) as Boolean {
            return m == BRIGHT || m == BRIGHT_BLUE || m == BRIGHT_GREEN;
        }

        // A high visibility look's colour (orange for any other look)
        function blaze(m as Number) as Number {
            return (m == BRIGHT_BLUE) ? ARC : ((m == BRIGHT_GREEN) ? VOLT : BLAZE);
        }

        // A hold on the time: the next look, its name shown for a moment. The
        // phone's setting is moved to it too, so the phone shows the look that
        // is on, and choosing another there (even the one held away from) is
        // a change it takes up (2026-11-27: choosing Daily again after a hold
        // had moved on from it did nothing)
        function next() as Number {
            var m = ORDER[(ORDER.indexOf(mode()) + 1) % MODES];
            take(m);
            changedAt = System.getTimer();
            return m;
        }

        // The look `m` on now, as a hold or the watch's own settings menu
        // puts it on: the phone's setting moved to it too, and taken as seen
        function take(m as Number) as Void {
            Application.Storage.setValue(KEY, m);
            try {
                Application.Properties.setValue(KEY, m);
            } catch (e) {
                // a face with no Look setting: the hold alone keeps it
            }
            Application.Storage.setValue(SEEN, m);
        }

        // From onSettingsChanged: a new choice of look in the phone app wins
        // over the last hold; a change to another setting leaves it be
        function changedOnPhone() as Void {
            var phone = Application.Properties.getValue(KEY);
            var seen = Application.Storage.getValue(SEEN);
            if (phone instanceof Number && phone != ((seen instanceof Number) ? seen : YOURS)) {
                Application.Storage.setValue(SEEN, phone);
                Application.Storage.setValue(KEY, phone);
            }
        }

        // Whether the look's name is still showing after a hold
        function shown() as Boolean {
            var at = changedAt;
            return at != null && System.getTimer() - at < SHOWN;
        }

        // Today's persona of `count`, the next one each day
        function day(count as Number) as Number {
            return dayOf(today(), count);
        }

        // Days since 1970 to today's date where the wearer is, the daily
        // look's clock, Monday 9 November 2026 being 20766 the world over.
        // Not Time.today() / 86400: that is local midnight in UTC seconds,
        // which east of UTC falls on the day before.
        function today() as Number {
            var clock = System.getClockTime();
            return dayAt(Time.now().value(), clock.hour * 3600 + clock.min * 60 + clock.sec, clock.timeZoneOffset);
        }

        // The local date as days since 1970, from the UTC seconds `utc`, the
        // wall clock's seconds since midnight `wall` and the zone's offset
        // `zone`: the wall clock less the UTC day's seconds is the offset
        // give or take a whole day, and the zone says which (near enough:
        // whether it counts summer time or not, it is a day from the others)
        function dayAt(utc as Number, wall as Number, zone as Number) as Number {
            var day = utc / 86400;
            var off = wall - utc % 86400;
            if (off - zone > 43200) {
                return day - 1;
            }
            return (zone - off > 43200) ? day + 1 : day;
        }

        function dayOf(days as Number, count as Number) as Number {
            var p = days % count;
            return (p < 0) ? p + count : p;
        }

        // The look's name, in capitals: a persona's from `names`
        function title(m as Number, names as Array<String>) as String {
            if (m == BRIGHT) {
                return "HI-VIS ORANGE";
            }
            if (m == BRIGHT_BLUE) {
                return "HI-VIS BLUE";
            }
            if (m == BRIGHT_GREEN) {
                return "HI-VIS GREEN";
            }
            if (m == LOW) {
                return "LOW LIGHT";
            }
            if (m == DAILY) {
                return names[day(names.size())];
            }
            return "YOUR LOOK";
        }
    }
}
