import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

// What the glance and the app show for the current moment
(:glance)
class SunStatus {
    var located as Boolean = false;        // false: no position has ever been known
    var lat as Float = 0.0;                // where, when located: the Moon is drawn as seen from its hemisphere
    var up as Boolean = false;             // the sun is above the horizon now
    var today as Lib.SunDay? = null;
    var nextIsRise as Boolean = true;
    var nextEvent as Number? = null;       // the next sunrise or sunset, Unix seconds
    var goldenNow as Boolean = false;
    var goldenAt as Number? = null;        // start of the next golden hour, or its end while goldenNow
    var blueNow as Boolean = false;
    var blueAt as Number? = null;          // start of the next blue hour, or its end while blueNow

    function initialize() {
    }
}

(:glance)
module SunModel {

    // The status right now, from the last known location
    function status(now as Number) as SunStatus {
        var where = Lib.Location.get();
        if (where == null) {
            return new SunStatus();
        }
        return statusAt(where[0], where[1], now);
    }

    function statusAt(lat as Float, lon as Float, now as Number) as SunStatus {
        var s = new SunStatus();
        s.located = true;
        s.lat = lat;
        var dayStart = localDayStart(now);
        var today = Lib.Solar.day(lat, lon, dayStart);
        var tomorrow = Lib.Solar.day(lat, lon, dayStart + 86400);
        s.today = today;

        // The next sunrise when the Sun is down, the next sunset when it is
        // up. Each day's pair is worked out round its own solar noon, so near
        // the poles a sunset can fall after the next midnight (yesterday's,
        // before today's sunrise), and on the edge of the midnight sun a short
        // dip below the horizon can be missed by one day's sums and found by
        // the next day's (an unpaired sunrise): then the sunset before it is
        // found from the Sun's height.
        var elevation = Lib.Solar.elevation(lat, lon, now);
        s.up = elevation > Lib.Solar.RISE_SET;
        var yesterdaySet = Lib.Solar.crossings(lat, lon, dayStart - 86400, Lib.Solar.RISE_SET)[1];
        var rises = nextCrossing(now, [today.rise, tomorrow.rise] as Array<Number?>);
        var sets = nextCrossing(now, [yesterdaySet, today.set, tomorrow.set] as Array<Number?>);
        s.nextIsRise = !s.up;
        var next = s.up ? sets : rises;
        var other = s.up ? rises : sets;
        if (other != null && other - 60 > now && (next == null || other < next)) {
            var found = crossingBefore(lat, lon, now, other - 60, s.up);
            if (found != null) {
                next = found;
            }
        }
        // None found at all: on the night the midnight sun begins (the night's
        // short dip yesterday's sums, no sunrise in today's or tomorrow's) the
        // Sun can still be about to rise. Look an hour at a time for a day, so
        // a short peek at noon is not missed either; only near the poles
        for (var k = 1; k <= 24 && next == null; k++) {
            next = crossingBefore(lat, lon, now, now + k * 3600, s.up);
        }
        s.nextEvent = next;

        // Golden hour is the sun between -4 and +6 degrees, blue hour between
        // -6 and -4. Whether we are in one comes from the sun's height now, so
        // a far-north winter day that never climbs past +6 is golden all day.
        // Its end, or the next one's start, is the next crossing of a band edge.
        s.goldenNow = elevation >= Lib.Solar.GOLDEN_LOW && elevation < Lib.Solar.GOLDEN_HIGH;
        s.goldenAt = nextCrossing(now, [
            today.goldenMorningStart, today.goldenMorningEnd, today.goldenEveningStart, today.goldenEveningEnd,
            tomorrow.goldenMorningStart, tomorrow.goldenMorningEnd, tomorrow.goldenEveningStart, tomorrow.goldenEveningEnd
        ] as Array<Number?>);
        s.blueNow = elevation >= Lib.Solar.BLUE_LOW && elevation < Lib.Solar.GOLDEN_LOW;
        s.blueAt = nextCrossing(now, [
            today.blueMorningStart, today.goldenMorningStart, today.goldenEveningEnd, today.blueEveningEnd,
            tomorrow.blueMorningStart, tomorrow.goldenMorningStart, tomorrow.goldenEveningEnd, tomorrow.blueEveningEnd
        ] as Array<Number?>);
        return s;
    }

    // When the Sun first passes the horizon (up or down from `up`) between
    // `from` and `to`, where it is on the other side: halving the span to a
    // minute (about a dozen heights, and only on the edge of the midnight sun
    // or the polar night). Null when it is not on the other side at `to`.
    function crossingBefore(lat as Float, lon as Float, from as Number, to as Number, up as Boolean) as Number? {
        if ((Lib.Solar.elevation(lat, lon, to) > Lib.Solar.RISE_SET) == up) {
            return null;
        }
        var lo = from;
        var hi = to;
        while (hi - lo > 60) {
            var mid = lo + (hi - lo) / 2;
            if ((Lib.Solar.elevation(lat, lon, mid) > Lib.Solar.RISE_SET) == up) {
                lo = mid;
            } else {
                hi = mid;
            }
        }
        return hi;
    }

    // The earliest of `times` after now, skipping the ones that never happen
    function nextCrossing(now as Number, times as Array<Number?>) as Number? {
        var best = null;
        for (var i = 0; i < times.size(); i++) {
            var t = times[i];
            if (t != null && t > now && (best == null || t < best)) {
                best = t;
            }
        }
        return best;
    }

    // Local midnight before `now`, Unix seconds
    function localDayStart(now as Number) as Number {
        var info = Gregorian.info(new Time.Moment(now), Time.FORMAT_SHORT);
        return now - (info.hour * 3600 + info.min * 60 + info.sec);
    }
}
