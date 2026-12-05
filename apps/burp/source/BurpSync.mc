import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Time;

// Two watches feed her, so every feed goes to the family's Google Sheet
// (the Apps Script web app in apps/burp/sheet/), through the phone or
// Wi-Fi, and the sheet answers with the family's newest feed and which
// breast is next, so that either watch shows what the other logged.
//
// One request carries up to BATCH feeds whose time has come (a row each,
// written once however often it arrives: the sheet keys a row by watch and
// feed number, so a feed changed, carried on or deleted is the same
// request again) and this watch's status (its newest feed, or the one in
// progress). With neither to send it still asks, for the answer.
//
// Runs in the foreground (when the app opens, and a little after every
// change) and in the background service (every SYNC_MINUTES).
(:background)
class BurpSender {

    static const BATCH = 10;
    static const SETTLE = 15;           // seconds: an ended feed's undo window, and a little
    static const SYNC_MINUTES = 15;

    private var _done as Method(ok as Boolean) as Void or Null;
    private var _pairs as Array<Number> = [] as Array<Number>;   // what this request carries, for when it is confirmed
    private var _status as String = "";

    function initialize(done as Method(ok as Boolean) as Void or Null) {
        _done = done;
    }

    static function text(key as String) as String {
        var v = null;
        try {
            v = Properties.getValue(key);
        } catch (e) {
            // an older install without this setting
        }
        return (v instanceof String) ? v : "";
    }

    // The sheet's link, or "" when none is set
    static function url() as String {
        var link = text("SheetUrl");
        return (link.find("https://") == 0) ? link : "";
    }

    // Start a request; false when there is nowhere to send it
    function send() as Boolean {
        var link = url();
        if (link.length() == 0) {
            return false;
        }
        var now = Time.now().value();
        var due = BurpStore.due(now, BATCH);
        var lines = "";
        for (var i = 0; i + 1 < due.size(); i += 2) {
            var line = BurpStore.line(due[i]);
            if (line != null) {
                lines += line + "\n";
            }
        }
        _pairs = due;
        _status = BurpStore.status(now);
        var params = {"id" => BurpStore.id(), "who" => clean(text("Who")), "s" => _status, "e" => lines} as Dictionary<Object, Object>;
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

    // A name may hold anything typed on the phone; keep it to a short line
    private function clean(name as String) as String {
        var out = "";
        var chars = name.toCharArray();
        for (var i = 0; i < chars.size() && i < 20; i++) {
            var ch = chars[i];
            out += (ch == '|' || ch == '\n' || ch == '\r') ? " " : ch.toString();
        }
        return out;
    }

    function onResponse(code as Number, data as Dictionary or String or Null) as Void {
        var ok = false;
        if (code == 200 && data instanceof Dictionary && data["ok"] instanceof Boolean && data["ok"]) {
            ok = true;
            BurpStore.sent(_pairs);
            Storage.setValue(BurpStore.SAID, _status);
            var family = data["family"];
            if (family instanceof Dictionary) {
                BurpStore.heard(family);
            }
        }
        var done = _done;
        if (done != null) {
            done.invoke(ok);
        }
    }

    // True when the sheet has not heard this watch's news: a feed whose
    // time has come, or a status it was not told
    static function news(now as Number) as Boolean {
        if (url().length() == 0) {
            return false;
        }
        var said = Storage.getValue(BurpStore.SAID);
        return BurpStore.due(now, 1).size() > 0 || !BurpStore.status(now).equals((said instanceof String) ? said : "");
    }
}
