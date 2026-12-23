import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// Sends the entries the sheet hasn't confirmed to the owner's Google Sheet
// (the Apps Script web app in apps/tally/sheet/), BATCH at a time, through
// the phone or Wi-Fi. The script answers with the number of the next entry
// it wants, so a batch that arrives twice is written once. Once the sheet
// has every entry, changes made in the History list go the same way.
//
// Runs in the app (as soon as a tap's undo window closes, and when it
// opens) and in the background service (every SYNC_MINUTES while
// anything is waiting).
(:background)
class TallySender {

    static const BATCH = 25;
    static const SETTLE = 15;           // seconds: the background's wait, past the app's undo window (TallyView.UNDO)
    static const SYNC_MINUTES = 15;

    private var _done as Method(ok as Boolean) as Void or Null;
    private var _edits as Array? = null;    // the changes this request carries, as they went

    function initialize(done as Method(ok as Boolean) as Void or Null) {
        _done = done;
    }

    static function url() as String {
        var url = Properties.getValue("SheetUrl");
        return (url instanceof String) ? url : "";
    }

    // Entries logged before this may go to the sheet, or null for none
    // yet. The app knows when its undo window closes (`undoUntil`, a time
    // passed or 0 once it has): it sends nothing while the window is open
    // and everything once it has closed. The background service can't
    // know (`undoUntil` null), so it waits SETTLE seconds from the tap, and
    // an entry is never sent while it can still be taken back.
    static function cutoff(now as Number, undoUntil as Number?) as Number? {
        if (undoUntil == null) {
            return now - SETTLE;
        }
        return (now < undoUntil) ? null : now + 1;
    }

    // Start sending what was logged before `before`; false when there is
    // nothing to send or nowhere to send it
    function send(before as Number) as Boolean {
        var link = url();
        if (link.find("https://") != 0) {
            return false;
        }
        var params = {"id" => TallyLog.installId()} as Dictionary<Object, Object>;
        var batch = TallyLog.unsent(BATCH, before);
        var lines = "";
        if (batch != null) {
            for (var i = 0; i < batch[1].size(); i++) {
                lines += batch[1][i].toString() + "|" + clean(batch[2][i]) + "\n";
            }
            params["from"] = batch[0].toString();
        } else if (TallyLog.sent() == TallyLog.count() && TallyLog.edits().size() > 0) {
            // changes: "<number>|<time>|<name>", the name empty for deleted
            var queue = TallyLog.edits();
            var k = 0;
            while (k + 2 < queue.size() && k < BATCH * 3) {
                lines += (queue[k] as Number).toString() + "|" + (queue[k + 1] as Number).toString() + "|" + clean(queue[k + 2] as String) + "\n";
                k += 3;
            }
            _edits = queue.slice(0, k);
            params["op"] = "edit";
        } else {
            return false;
        }
        params["e"] = lines;
        try {
            Communications.makeWebRequest(link, params,
                {:method => Communications.HTTP_REQUEST_METHOD_GET,
                 :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON},
                method(:onResponse));
        } catch (e) {
            return false;
        }
        return true;
    }

    // A name may hold anything typed on the phone; the line format can't
    // hold a bar or a line break
    private function clean(name as String) as String {
        var out = "";
        var chars = name.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            var ch = chars[i];
            out += (ch == '|' || ch == '\n' || ch == '\r') ? " " : ch.toString();
        }
        return out;
    }

    function onResponse(code as Number, data as Dictionary or String or Null) as Void {
        var ok = false;
        if (code == 200 && data instanceof Dictionary) {
            var next = data["next"];
            if (next instanceof Number || next instanceof Float || next instanceof Long) {
                TallyLog.confirm(next.toNumber());
                ok = true;
            }
            // the changes it applied, the first `edited` of those that went
            // (the queue may have changed since they went)
            var edited = data["edited"];
            var went = _edits;
            if ((edited instanceof Number || edited instanceof Float || edited instanceof Long) && went != null) {
                TallyLog.confirmEdits(applied(went, edited.toNumber()));
                ok = true;
            }
        }
        var done = _done;
        if (done != null) {
            done.invoke(ok);
        }
    }

    // Of the changes that went ([number, time, name, ...]), the first `n`,
    // which the sheet says it applied
    static function applied(went as Array, n as Number) as Array {
        var k = n * 3;
        return (k >= went.size()) ? went : went.slice(0, (k > 0) ? k : 0);
    }

    // Wake the background service while entries wait for the sheet, and not otherwise
    static function schedule() as Void {
        if (!(Toybox has :Background)) {
            return;
        }
        try {
            var waiting = (TallyLog.sent() < TallyLog.count() || TallyLog.edits().size() > 0) && url().find("https://") == 0;
            var registered = Background.getTemporalEventRegisteredTime() != null;
            if (waiting && !registered) {
                Background.registerForTemporalEvent(new Time.Duration(SYNC_MINUTES * 60));
            } else if (!waiting && registered) {
                Background.deleteTemporalEvent();
            }
        } catch (e) {
            // the next start tries again
        }
    }
}

// The background service: send one batch, and stop waking once the sheet has everything
(:background)
class TallyService extends System.ServiceDelegate {

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        if (!new TallySender(method(:done)).send(TallySender.cutoff(Time.now().value(), null) as Number)) {
            done(false);
        }
    }

    function done(ok as Boolean) as Void {
        TallySender.schedule();
        Background.exit(ok);
    }
}
