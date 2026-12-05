import Toybox.Application;
import Toybox.Lang;

// Pumping, kept apart from the feeds: a session pumped is not a feed, so
// it never touches "since fed", the next breast or a cluster. The newest
// KEEP sessions stay on the watch as one flat array of WIDTH numbers each
// [number, start, end, sides, ml]; the sheet keeps everything. The one in
// progress is NOW, [start, sides], so it outlives the app.
//
// Loaded by the background service too (the sheet's round sends them).
(:glance, :background)
module BurpPumps {

    const LEFT = 0;
    const RIGHT = 1;
    const BOTH = 2;

    const WIDTH = 5;
    const KEEP = 60;
    const LOG = "pumps";
    const COUNT = "pumpCount";
    const NOW = "pumpNow";

    // Freshly expressed milk: "up to 4 hours" at room temperature, "up to
    // 4 days" in the fridge (CDC, Breast Milk Storage and Preparation)
    const ROOM = 4 * 3600;

    function log() as Array<Number> {
        var v = Storage.getValue(LOG);
        return (v instanceof Array) ? v as Array<Number> : [] as Array<Number>;
    }

    function count() as Number {
        var n = Storage.getValue(COUNT);
        return (n instanceof Number) ? n : 0;
    }

    // The session in progress, [start, sides], or null
    function now() as Array<Number>? {
        var v = Storage.getValue(NOW);
        return (v instanceof Array) ? v as Array<Number> : null;
    }

    function begin(start as Number, sides as Number) as Void {
        Storage.setValue(NOW, [start, sides] as Array<Storage.ValueType>);
    }

    // The session in progress is over: logged with its millilitres (-1 when
    // not given); returns its number, or -1 when none was running
    function end(at as Number, ml as Number) as Number {
        var running = now();
        Storage.deleteValue(NOW);
        if (running == null) {
            return -1;
        }
        return add(running[0], (at > running[0]) ? at : running[0], running[1], ml);
    }

    function discard() as Void {
        Storage.deleteValue(NOW);
    }

    function add(start as Number, end as Number, sides as Number, ml as Number) as Number {
        var n = count();
        var items = log();
        items.addAll([n, start, end, sides, ml] as Array<Number>);
        if (items.size() > KEEP * WIDTH) {
            items = items.slice(items.size() - KEEP * WIDTH, null);
        }
        Storage.setValue(LOG, items as Array<Storage.ValueType>);
        Storage.setValue(COUNT, n + 1);
        return n;
    }

    // Session `n` as [number, start, end, sides, ml], or null when it is
    // no longer on the watch
    function entry(n as Number) as Array<Number>? {
        var items = log();
        for (var i = items.size() - WIDTH; i >= 0; i -= WIDTH) {
            if (items[i] == n) {
                return items.slice(i, i + WIDTH);
            }
        }
        return null;
    }

    function change(n as Number, entry as Array<Number>) as Void {
        var items = log();
        for (var i = items.size() - WIDTH; i >= 0; i -= WIDTH) {
            if (items[i] == n) {
                for (var k = 1; k < WIDTH; k++) {
                    items[i + k] = entry[k];
                }
                Storage.setValue(LOG, items as Array<Storage.ValueType>);
                return;
            }
        }
    }

    // Millilitres pumped in sessions that began in [from, to), and how many sessions
    function sum(from as Number, to as Number) as [Number, Number] {
        var items = log();
        var ml = 0;
        var n = 0;
        for (var i = 0; i + WIDTH <= items.size(); i += WIDTH) {
            if (items[i + 1] >= from && items[i + 1] < to) {
                n += 1;
                ml += (items[i + 4] > 0) ? items[i + 4] : 0;
            }
        }
        return [n, ml];
    }

    // Session `n` as the sheet takes it: "P|n|start|end|sides|ml"
    function line(n as Number) as String? {
        var e = entry(n);
        if (e == null) {
            return null;
        }
        return "P|" + e[0] + "|" + e[1] + "|" + e[2] + "|" + e[3] + "|" + e[4];
    }

    function clear() as Void {
        Storage.deleteValue(LOG);
        Storage.deleteValue(COUNT);
        Storage.deleteValue(NOW);
    }
}
