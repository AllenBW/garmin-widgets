import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Time;

// What the app leaves in the object store for the glance and the
// background service, which load neither the session nor the log: the
// feed in progress, the last one, the cues to come, and what is waiting
// for the sheet or has come back from it.
(:glance, :background)
module BurpStore {

    // The feed in progress: [phase, side, since, seconds had on that side
    // before this stretch, seconds had in all before it, the feed's start,
    // when it ends by itself if nobody touches the watch, 1 for a burp, the
    // moment it will then be said to have ended, the breast next if it
    // ended now and the start that comes from], deleted when idle
    const LIVE = "live";
    // The newest finished feed: [start, end, the breast that is next (-1
    // for none), feeds in its cluster, when what is left in its bottle
    // should be thrown away (0 for nothing kept), the start of the feed
    // the next breast was worked out from (0 for none), millilitres from
    // its bottle (-1 none or not given)]
    const LAST = "last";
    // What the service is to say with the app closed, soonest first:
    // [time, cue, side, minutes, time, cue, side, minutes, ...]
    const CUES = "cues";
    const CUE_WIDTH = 4;
    // When the app last said it was on screen: the service leaves the cues
    // to it for OPEN_FOR seconds after that
    const OPEN = "open";
    const OPEN_FOR = 6 * 60;

    // The log's shape (BurpLog's WIDTH and CHUNK, which the tests hold
    // equal), so that the service can read a feed without loading the log
    const WIDTH = 11;
    const CHUNK = 40;
    // Feeds waiting for the sheet, oldest first: [number, not before,
    // number, not before, ...]. A feed changed or deleted waits here again.
    const OUTBOX = "out";
    const OUT_MAX = 200;
    // What the sheet last said of the family: [the newest feed's start and
    // end (0 while it runs; both 0 when it is this watch's own), the next
    // breast, the start of the feed that came from, the newest feed's ml]
    const FAMILY = "family";
    // And of the family's day, both watches: [feeds, ml from bottles, ml
    // pumped, the local day (yyyymmdd) the sheet counted]
    const TODAY = "today";
    // When the upright time after the last feed ends (0 or absent: none)
    const UPRIGHT = "upright";
    const WHO = "who";          // whose watch that newest feed is on, "" for this one
    const SAID = "said";        // the status the sheet last had from this watch
    const ID = "id";            // this install, so the sheet can tell the watches apart

    function numbers(key as String) as Array<Number>? {
        var v = Storage.getValue(key);
        return (v instanceof Array) ? v as Array<Number> : null;
    }

    // This watch's own last feed, as LAST's numbers: the feed a break has
    // ended if the app has not been opened since to log it, else the log's
    function own(now as Number) as Array<Number>? {
        var live = numbers(LIVE);
        if (live != null && live.size() >= 9 && now >= live[6]) {
            // (an older build's LIVE has 9 numbers: no next breast in it)
            return [live[5], live[8], (live.size() >= 11) ? live[9] : -1, 1, 0, (live.size() >= 11) ? live[10] : 0, -1] as Array<Number>;
        }
        var last = numbers(LAST);
        return (last != null && last.size() >= 7) ? last : null;
    }

    // What to show between feeds: LAST's first six numbers, then 1 when
    // the feed is one another watch told the sheet of (who() says whose),
    // then its bottle's ml (-1 none). The next breast is the newest answer
    // either watch has. Null with no feed at all.
    function last(now as Number) as Array<Number>? {
        var mine = own(now);
        var out = (mine == null) ? null : mine.slice(0, 6).add(0).add(mine[6]);
        var family = numbers(FAMILY);
        if (family != null && family.size() >= 5) {
            if (family[0] > 0 && (out == null || family[0] > out[0])) {
                out = [family[0], family[1], (out == null) ? -1 : out[2], 1, 0, (out == null) ? 0 : out[5], 1, family[4]] as Array<Number>;
            }
            if (out != null && family[3] > out[5]) {
                out[2] = family[2];
                out[5] = family[3];
            }
        }
        return out;
    }

    function who() as String {
        var v = Storage.getValue(WHO);
        return (v instanceof String) ? v : "";
    }

    // The feed in progress, or null when there is none or its break has
    // run out
    function live(now as Number) as Array<Number>? {
        var live = numbers(LIVE);
        if (live == null || live.size() < 9 || now >= live[6]) {
            return null;
        }
        return live;
    }

    function id() as String {
        var id = Storage.getValue(ID);
        if (id instanceof String) {
            return id;
        }
        Math.srand(Time.now().value());
        id = "";
        for (var i = 0; i < 8; i++) {
            var k = Math.rand() % 16;
            id += "0123456789abcdef".substring(k, k + 1);
        }
        Storage.setValue(ID, id);
        return id;
    }

    // ---- for the sheet ----

    // Feed `n` as the sheet takes it: "n|start|end|first|left|right|
    // bottle|burps|ml|milk|sip|kept" (first -1 for a deleted feed), or null
    // when it is no longer on the watch. A pumping session waits in the
    // outbox as -1 - its number, and goes as BurpPumps.line.
    function line(n as Number) as String? {
        if (n < 0) {
            return BurpPumps.line(-1 - n);
        }
        var chunk = numbers("c" + (n / CHUNK));
        var i = (n % CHUNK) * WIDTH;
        if (n < 0 || chunk == null || i + WIDTH > chunk.size()) {
            return null;
        }
        var out = n.toString();
        for (var k = 0; k < WIDTH; k++) {
            out += "|" + chunk[i + k].toString();
        }
        return out;
    }

    // Feed `n` is for the sheet, from `notBefore` (an ended feed can still
    // be taken back for a few seconds). One that was waiting already
    // waits once.
    function queue(n as Number, notBefore as Number) as Void {
        var out = without(n);
        out.add(n);
        out.add(notBefore);
        if (out.size() > OUT_MAX * 2) {
            out = out.slice(out.size() - OUT_MAX * 2, null);
        }
        Storage.setValue(OUTBOX, out as Array<Storage.ValueType>);
    }

    // Feed `n` was taken back before it went
    function unqueue(n as Number) as Void {
        var out = without(n);
        if (out.size() > 0) {
            Storage.setValue(OUTBOX, out as Array<Storage.ValueType>);
        } else {
            Storage.deleteValue(OUTBOX);
        }
    }

    function without(n as Number) as Array<Number> {
        var out = [] as Array<Number>;
        var waiting = numbers(OUTBOX);
        if (waiting != null) {
            for (var i = 0; i + 1 < waiting.size(); i += 2) {
                if (waiting[i] != n) {
                    out.add(waiting[i]);
                    out.add(waiting[i + 1]);
                }
            }
        }
        return out;
    }

    // Up to `max` feeds whose time has come: [number, not before, ...]
    function due(now as Number, max as Number) as Array<Number> {
        var out = [] as Array<Number>;
        var waiting = numbers(OUTBOX);
        if (waiting != null) {
            for (var i = 0; i + 1 < waiting.size() && out.size() < max * 2; i += 2) {
                if (waiting[i + 1] <= now) {
                    out.add(waiting[i]);
                    out.add(waiting[i + 1]);
                }
            }
        }
        return out;
    }

    // The sheet has these (due's pairs): they wait no longer, unless one
    // was changed again while it went
    function sent(pairs as Array<Number>) as Void {
        var out = [] as Array<Number>;
        var waiting = numbers(OUTBOX);
        if (waiting == null) {
            return;
        }
        for (var i = 0; i + 1 < waiting.size(); i += 2) {
            var gone = false;
            for (var k = 0; k + 1 < pairs.size(); k += 2) {
                if (pairs[k] == waiting[i] && pairs[k + 1] == waiting[i + 1]) {
                    gone = true;
                    break;
                }
            }
            if (!gone) {
                out.add(waiting[i]);
                out.add(waiting[i + 1]);
            }
        }
        if (out.size() > 0) {
            Storage.setValue(OUTBOX, out as Array<Storage.ValueType>);
        } else {
            Storage.deleteValue(OUTBOX);
        }
    }

    // What this watch knows of its own feeds, for the other watch:
    // "start|end|next breast|the start of the feed that came from", the
    // end 0 while a feed runs; "" before the first feed
    function status(now as Number) as String {
        var mine = own(now);
        var open = live(now);
        if (mine == null && open == null) {
            return "";
        }
        var start = (open != null) ? open[5] : (mine as Array<Number>)[0];
        var end = (open != null) ? 0 : (mine as Array<Number>)[1];
        var last = numbers(LAST);
        var next = (mine != null) ? mine[2] : -1;      // a feed that ended by itself has its own answer
        var from = (mine != null) ? mine[5] : 0;
        var ml = (open == null && last != null && last.size() >= 7 && last[0] == start) ? last[6] : -1;
        return start.toString() + "|" + end.toString() + "|" + next.toString() + "|" + from.toString() + "|" + ml.toString();
    }

    function number(v as Object?) as Number {
        return (v instanceof Number || v instanceof Long || v instanceof Float || v instanceof Double) ? v.toNumber() : 0;
    }

    // What the sheet answered about the family: the newest feed any watch
    // has told it of ({"start", "end", "who", "mine"}) and the newest
    // answer to which breast is next ({"next", "from"})
    function heard(answer as Dictionary) as Void {
        var mine = answer["mine"] as Object?;
        var theirs = !(mine instanceof Boolean && mine);
        var who = answer["who"] as Object?;
        var next = answer["next"] as Object?;
        var ml = answer["ml"] as Object?;
        Storage.setValue(FAMILY, [theirs ? number(answer["start"] as Object?) : 0, theirs ? number(answer["end"] as Object?) : 0,
                                  (next == null) ? -1 : number(next), number(answer["from"] as Object?),
                                  (ml == null) ? -1 : number(ml)] as Array<Storage.ValueType>);
        Storage.setValue(WHO, (theirs && who instanceof String) ? who as String : "");
        var today = answer["today"] as Object?;
        if (today instanceof Dictionary) {
            Storage.setValue(TODAY, [number(today["feeds"] as Object?), number(today["ml"] as Object?),
                                     number(today["pumped"] as Object?), number(today["day"] as Object?)] as Array<Storage.ValueType>);
        }
    }
}
