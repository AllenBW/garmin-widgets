import Toybox.Application;
import Toybox.Lang;
import Toybox.Time;

// Every finished feed, kept in the object store. Feeds are numbered from 0
// in the order they ended. They live in chunks of CHUNK, each a flat array
// of BurpSession's WIDTH numbers per feed, and the newest KEEP chunks stay
// on the watch (about three weeks at ten feeds a day); the sheet keeps
// everything. A deleted feed keeps its number, with FIRST set to GONE.
//
// Beside the log: the feed in progress (NOW) so it outlives the app, and
// what the glance and the background service read (BurpStore).
module BurpLog {

    const WIDTH = 11;           // BurpSession.WIDTH: an enum's count cannot size a const
    const CHUNK = 40;
    const KEEP = 5;             // 200 feeds on the watch

    const COUNT = "count";      // feeds ever logged: the next feed's number
    const NOW = "now";          // BurpSession.save() while a feed is open
    const CARRIED = "carried";  // the logged feed the open one carries on, in case that is discarded
    const AHEAD = 6;            // cues left for the service
    const LOOK = 16;            // latest() reads this many more by number, then keeps the newest by start (a bottle added afterwards)

    function count() as Number {
        var n = Storage.getValue(COUNT);
        return (n instanceof Number) ? n : 0;
    }

    // The oldest feed still on the watch
    function first() as Number {
        var c = (count() - 1) / CHUNK - KEEP + 1;
        return (c > 0) ? c * CHUNK : 0;
    }

    function chunk(c as Number) as Array<Number> {
        var v = Storage.getValue("c" + c);
        return (v instanceof Array) ? v as Array<Number> : [] as Array<Number>;
    }

    // Log a finished feed; returns its number
    function add(entry as Array<Number>) as Number {
        var n = count();
        var c = n / CHUNK;
        var items = (n % CHUNK == 0) ? [] as Array<Number> : chunk(c);
        items.addAll(entry);
        Storage.setValue("c" + c, items as Array<Storage.ValueType>);
        Storage.setValue(COUNT, n + 1);
        if (c - KEEP >= 0) {
            Storage.deleteValue("c" + (c - KEEP));
        }
        return n;
    }

    // Take back the newest feed and return it (to carry it on, or because
    // it was ended by mistake); null when there is none
    function undo() as Array<Number>? {
        var n = count();
        if (n == 0 || n <= first()) {
            return null;
        }
        n -= 1;
        var c = n / CHUNK;
        var items = chunk(c);
        var i = (n % CHUNK) * WIDTH;
        if (i + WIDTH > items.size()) {
            return null;
        }
        var entry = items.slice(i, i + WIDTH);
        if (i == 0) {
            Storage.deleteValue("c" + c);
        } else {
            Storage.setValue("c" + c, items.slice(0, i) as Array<Storage.ValueType>);
        }
        Storage.setValue(COUNT, n);
        return entry;
    }

    // Feed `n`, deleted or not; null when it isn't on the watch
    function entry(n as Number) as Array<Number>? {
        if (n < first() || n >= count()) {
            return null;
        }
        var items = chunk(n / CHUNK);
        var i = (n % CHUNK) * WIDTH;
        return (i + WIDTH <= items.size()) ? items.slice(i, i + WIDTH) : null;
    }

    // Rewrite feed `n`: a time put right, a bottle's amount, or FIRST set
    // to GONE to delete it
    function change(n as Number, entry as Array<Number>) as Void {
        if (n < first() || n >= count() || entry.size() != WIDTH) {
            return;
        }
        var c = n / CHUNK;
        var items = chunk(c);
        var i = (n % CHUNK) * WIDTH;
        if (i + WIDTH > items.size()) {
            return;
        }
        for (var k = 0; k < WIDTH; k++) {
            items[i + k] = entry[k];
        }
        Storage.setValue("c" + c, items as Array<Storage.ValueType>);
    }

    // Up to `max` feeds still on the watch, newest first, deleted ones left
    // out: [their numbers, their entries]
    function latest(max as Number) as [Array<Number>, Array<Array<Number>>] {
        var numbers = [] as Array<Number>;
        var entries = [] as Array<Array<Number>>;
        var c = -1;
        var items = [] as Array<Number>;
        var seen = 0;
        for (var n = count() - 1; n >= first() && seen < max + LOOK; n--) {
            seen += 1;
            if (n / CHUNK != c) {
                c = n / CHUNK;
                items = chunk(c);
            }
            var i = (n % CHUNK) * WIDTH;
            if (i + WIDTH <= items.size() && items[i + BurpSession.FIRST] != BurpSession.GONE) {
                // newest first by when it began: a bottle added afterwards sits in its place
                var e = items.slice(i, i + WIDTH);
                var k = entries.size();
                while (k > 0 && entries[k - 1][BurpSession.START] < e[BurpSession.START]) {
                    k -= 1;
                }
                numbers = numbers.slice(0, k).add(n).addAll(numbers.slice(k, null));
                entries = entries.slice(0, k).add(e).addAll(entries.slice(k, null));
            }
        }
        if (numbers.size() > max) {
            numbers = numbers.slice(0, max);
            entries = entries.slice(0, max);
        }
        return [numbers, entries];
    }

    // The feed in progress, or null
    function now() as Array<Number>? {
        var v = Storage.getValue(NOW);
        return (v instanceof Array) ? v as Array<Number> : null;
    }

    // Put the feed in progress in the store, after every change to it:
    // for the app's next start, the glance and the background service
    function keep(session as BurpSession) as Void {
        if (session.phase == PHASE_IDLE) {
            Storage.deleteValue(NOW);
            Storage.deleteValue(BurpStore.LIVE);
            Storage.deleteValue(BurpStore.CUES);
            return;
        }
        var side = session.side;
        var had = session.fed[SIDE_LEFT] + session.fed[SIDE_RIGHT] + session.fed[SIDE_BOTTLE];
        // when the feed ends by itself if nobody touches the watch, and the
        // moment it will be said to have ended: a break running out ends it
        // where the feeding stopped, an unanswered "Still feeding?" where it
        // was asked; found however many cues come first
        var cues = session.upcoming(AHEAD);
        var n = cues.size() - BurpStore.CUE_WIDTH;
        if (n >= 0 && (cues[n + 1] == CUE_BREAK_OVER || cues[n + 1] == CUE_UNANSWERED)) {
            cues = cues.slice(0, n);    // the service has nothing to say about it
        }
        var ends = 0x7FFFFFFF;
        var endAt = session.since;
        var end = session.ending();
        if (end != null) {
            ends = end[0];
            endAt = (end[1] == CUE_UNANSWERED) ? end[0] - session.plan.gap : session.since;
        }
        // the next breast if this feed ended now, for the glance and the
        // other watch once it has ended by itself
        var entries = [session.sofar(endAt)] as Array<Array<Number>>;
        entries.addAll(latest(6)[1]);
        var next = BurpStats.nextFrom(entries);
        Storage.setValue(NOW, session.save() as Array<Storage.ValueType>);
        Storage.setValue(BurpStore.LIVE, [session.phase, side, session.since, session.fed[side], had, session.start, ends,
                                          session.burping ? 1 : 0, endAt, next[0], next[1]] as Array<Storage.ValueType>);
        if (cues.size() > 0) {
            Storage.setValue(BurpStore.CUES, cues as Array<Storage.ValueType>);
        } else {
            Storage.deleteValue(BurpStore.CUES);
        }
    }

    // The glance's line, rebuilt from the newest feeds after every change
    function summarize() as Void {
        var entries = latest(12)[1];
        if (entries.size() == 0) {
            Storage.deleteValue(BurpStore.LAST);
            return;
        }
        var starts = [] as Array<Number>;
        for (var i = 0; i < entries.size(); i++) {
            starts.add(entries[i][BurpSession.START]);
        }
        var next = BurpStats.nextFrom(entries);
        // what is left in a bottle stays good on its own clock, whatever feed
        // came after it: the soonest still to come is the one to say
        var good = 0;
        var now = Time.now().value();
        for (var i = 0; i < entries.size(); i++) {
            var g = BurpStats.goodUntil(entries[i]);
            if (g > now && (good == 0 || g < good)) {
                good = g;
            }
        }
        Storage.setValue(BurpStore.LAST, [starts[0], entries[0][BurpSession.END], next[0], BurpStats.cluster(starts),
                                good, next[1], entries[0][BurpSession.AMOUNT]] as Array<Storage.ValueType>);
    }

    function clear() as Void {
        for (var c = 0; c <= count() / CHUNK; c++) {
            Storage.deleteValue("c" + c);
        }
        Storage.deleteValue(COUNT);
        Storage.deleteValue(NOW);
        Storage.deleteValue(CARRIED);
        Storage.deleteValue(BurpStore.LAST);
        Storage.deleteValue(BurpStore.LIVE);
        Storage.deleteValue(BurpStore.CUES);
        Storage.deleteValue(BurpStore.OUTBOX);
        Storage.deleteValue(BurpStore.FAMILY);
        Storage.deleteValue(BurpStore.SAID);
    }
}
