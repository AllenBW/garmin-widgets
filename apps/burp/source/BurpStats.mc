import Toybox.Lang;

// What the log says about the feeds: which breast is next, whether she is
// cluster feeding, the day's totals, how long a started bottle is good.
// Pure arithmetic on entries (BurpSession's fields), fed by the tests.
module BurpStats {

    const CLUSTER = 60 * 60;     // feeds that start within an hour of each other are one cluster ("as often as every hour", CDC)
    const FORMULA_GOOD = 60 * 60;        // formula: "within one hour from when feeding begins" (CDC)
    const BREAST_GOOD = 2 * 60 * 60;     // breast milk: "use the leftover milk within 2 hours" (CDC); counted from the first sip, the careful reading
    const ML_PER_OZ = 30;        // the sources' own rounding (2 to 3 oz is 60 to 90 ml)

    // The breast to begin on after the feeds in `entries` (newest first):
    // the one she had less of last time, and with nothing between them the
    // one that feed did not begin on ("the breast that wasn't emptied as
    // much", Cleveland Clinic; "switch which breast you start on", AAP).
    // -1 when no feed at the breast is among them.
    function nextSide(entries as Array<Array<Number>>) as Number {
        return nextFrom(entries)[0];
    }

    // The same, with the start of the feed it was worked out from (0 for
    // none), so that two watches can tell whose answer is the newer:
    // [side, start]
    function nextFrom(entries as Array<Array<Number>>) as [Number, Number] {
        for (var i = 0; i < entries.size(); i++) {
            var e = entries[i];
            var left = e[BurpSession.LEFT];
            var right = e[BurpSession.RIGHT];
            if (e[BurpSession.FIRST] == BurpSession.GONE || left + right == 0) {
                continue;
            }
            var side = (e[BurpSession.FIRST] == SIDE_LEFT) ? SIDE_RIGHT : SIDE_LEFT;
            if (left != right) {
                side = (left < right) ? SIDE_LEFT : SIDE_RIGHT;
            }
            return [side, e[BurpSession.START]];
        }
        return [-1, 0];
    }

    // Whether a feed begun on `side` at `now` carries on the logged feed
    // `entry` rather than being a feed of its own:
    //  - a bottle within TOPUP of a feed at the breast is its top-up (warming
    //    milk, a burp and a nappy can take a while);
    //  - otherwise within `gap` of its end, unless it already had both
    //    breasts: a cluster feed is a new feed, and "since fed" counts from it
    const TOPUP = 30 * 60;

    function carries(entry as Array<Number>, side as Number, now as Number, gap as Number) as Boolean {
        var since = now - entry[BurpSession.END];
        if (entry[BurpSession.FIRST] == BurpSession.GONE || since < 0) {
            return false;
        }
        var breast = entry[BurpSession.LEFT] + entry[BurpSession.RIGHT] > 0;
        if (side == SIDE_BOTTLE && breast && entry[BurpSession.BOTTLE] == 0 && since < TOPUP) {
            return true;
        }
        var both = entry[BurpSession.LEFT] > 0 && entry[BurpSession.RIGHT] > 0;
        return since < gap && !both;
    }

    // The feed `entry` ended `seconds` sooner than it was saved (she fell
    // asleep, the watch was left running): the end moves back, and the time
    // comes off what she had last (a bottle, else the breast it did not
    // begin on, else the one it did), never below nothing or before the start
    function trim(entry as Array<Number>, seconds as Number) as Array<Number> {
        var out = entry.slice(0, null);
        var room = out[BurpSession.END] - out[BurpSession.START] - 60;
        if (seconds > room) {
            seconds = (room > 0) ? room : 0;
        }
        out[BurpSession.END] -= seconds;
        var first = out[BurpSession.FIRST];
        // a bottle, then the breast it did not begin on, then the one it did (either breast, for a feed begun on a bottle)
        var order = (first == SIDE_BOTTLE) ? [SIDE_BOTTLE, SIDE_RIGHT, SIDE_LEFT] as Array<Number>
                                           : [SIDE_BOTTLE, (first == SIDE_LEFT) ? SIDE_RIGHT : SIDE_LEFT, first] as Array<Number>;
        for (var i = 0; i < order.size() && seconds > 0; i++) {
            var k = BurpSession.LEFT + order[i];
            if (order[i] < 0 || order[i] > SIDE_BOTTLE) {
                continue;
            }
            var take = (out[k] < seconds) ? out[k] : seconds;
            out[k] -= take;
            seconds -= take;
        }
        return out;
    }

    // How many feeds the newest one's cluster holds, itself counted:
    // `starts` newest first, each within CLUSTER of the one before it
    function cluster(starts as Array<Number>) as Number {
        var n = (starts.size() > 0) ? 1 : 0;
        for (var i = 1; i < starts.size(); i++) {
            if (starts[i - 1] - starts[i] > CLUSTER) {
                break;
            }
            n += 1;
        }
        return n;
    }

    // The feeds that began in [from, to): how many, the seconds at each
    // breast and on bottles, and the millilitres given from bottles
    // [feeds, left, right, bottle, ml]
    function day(entries as Array<Array<Number>>, from as Number, to as Number) as Array<Number> {
        var out = [0, 0, 0, 0, 0] as Array<Number>;
        for (var i = 0; i < entries.size(); i++) {
            var e = entries[i];
            if (e[BurpSession.FIRST] == BurpSession.GONE || e[BurpSession.START] < from || e[BurpSession.START] >= to) {
                continue;
            }
            out[0] += 1;
            out[1] += e[BurpSession.LEFT];
            out[2] += e[BurpSession.RIGHT];
            out[3] += e[BurpSession.BOTTLE];
            if (e[BurpSession.AMOUNT] > 0) {
                out[4] += e[BurpSession.AMOUNT];
            }
        }
        return out;
    }

    // How long a bottle of `milk` is good from its first sip, 0 when not known
    function goodFor(milk as Number) as Number {
        if (milk == BurpSession.MILK_FORMULA) {
            return FORMULA_GOOD;
        }
        return (milk == BurpSession.MILK_BREAST) ? BREAST_GOOD : 0;
    }

    // What the last bottle held, among `entries` (newest first): what this
    // one most likely holds too, MILK_NONE when none said
    function lastMilk(entries as Array<Array<Number>>) as Number {
        for (var i = 0; i < entries.size(); i++) {
            var m = entries[i][BurpSession.MILK];
            if (m != BurpSession.MILK_NONE) {
                return m;
            }
        }
        return BurpSession.MILK_NONE;
    }

    // When what is left in this feed's bottle should be thrown away, or 0
    // when nothing was kept or what it held was not said
    function goodUntil(entry as Array<Number>) as Number {
        if (entry[BurpSession.KEPT] == 0 || entry[BurpSession.SIP] == 0) {
            return 0;
        }
        var milk = entry[BurpSession.MILK];
        if (milk == BurpSession.MILK_FORMULA) {
            return entry[BurpSession.SIP] + FORMULA_GOOD;
        }
        return (milk == BurpSession.MILK_BREAST) ? entry[BurpSession.SIP] + BREAST_GOOD : 0;
    }

    // An amount as the watch shows it: "90 ml", "3 oz", "3.5 oz"
    function amount(ml as Number, ounces as Boolean) as String {
        return BurpText.amount(ml, ounces);
    }
}
