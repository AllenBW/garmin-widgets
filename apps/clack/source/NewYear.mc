import Toybox.Lang;

// Midnight, Clack's New Year: pure arithmetic fed
// by ClackView and the tests. On 31 December the date line counts down to
// midnight ("2H12 TO 2027", in the last hour "34 MIN TO 2027"); at midnight,
// or on the first wake in the first hour of 1 January, the leaves roll to the
// new year's digits for about a minute and then back to the time. Minutes are
// minutes of the day, 0 to 1439; months and days are numbers (1 to 12, 1 to 31).
module NewYear {

    const MINUTES = 1440;
    const FIRST_HOUR = 60;                       // the year rolls only on a wake before 01:00 on 1 January
    const SETTLE = 30;                           // seconds: a year that would show for less goes on through the next minute

    // The days the face looks at the date of each minute it rolls to: the
    // 30th (its last minute rolls into the 31st), the 31st and the 1st
    function season(month as Number, day as Number) as Boolean {
        return (month == 12 && day >= 30) || (month == 1 && day == 1);
    }

    // The 31st, when the date line counts down
    function eve(month as Number, day as Number) as Boolean {
        return month == 12 && day == 31;
    }

    // The time to midnight from minute m of the 31st: "2H12", or in the last
    // hour "34 MIN"; whole minutes, so 21:48 is 2H12 and 23:59 is 1 MIN
    function count(minute as Number) as String {
        var left = MINUTES - (((minute % MINUTES) + MINUTES) % MINUTES);
        if (left < 60) {
            return left + " MIN";
        }
        return (left / 60) + "H" + (left % 60).format("%02d");
    }

    // The date line under the leaves on the 31st: "2H12 TO 2027"
    function caption(minute as Number, year as Number) as String {
        return count(minute) + " TO " + year;
    }

    // The zoomed view prints the date line on the minute tens leaf's lower
    // flap, too narrow for it in one line (the units leaf's caption would sit
    // on the bezel): the count over "TO 2027"
    function flap(minute as Number, year as Number) as String {
        return count(minute) + "\nTO " + year;
    }

    // Whether a step of the leaves to minute m starts the new year: on the
    // 31st only the next minute's push into midnight (armed: it lands on the
    // stroke of 00:00); on the 1st any step in the first hour, which is the
    // first wake or update after midnight. `month` and `day` are today's.
    function due(month as Number, day as Number, minute as Number, armed as Boolean) as Boolean {
        if (eve(month, day)) {
            return armed && minute == 0;
        }
        return month == 1 && day == 1 && minute >= 0 && minute < FIRST_HOUR;
    }

    // The last minute the year holds from a wake at minute m with `left`
    // seconds of it to go: through this minute, or the next as well when less
    // than half of this one is left, so the year shows for about a minute and
    // goes back to the time on a minute's boundary, as the minutes roll
    function last(minute as Number, left as Float) as Number {
        return (left < SETTLE) ? minute + 1 : minute;
    }

    // The leaves' digits for a year
    function digits(year as Number) as Array<String> {
        var c = year.format("%04d").toCharArray();
        return [c[0].toString(), c[1].toString(), c[2].toString(), c[3].toString()] as Array<String>;
    }
}
