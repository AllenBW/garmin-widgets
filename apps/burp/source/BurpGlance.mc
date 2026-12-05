import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// The glance row: how long since she was last fed and which breast is
// next, or the feed in progress. Read from what the app left in the store
// (BurpStore); the session and the log are not loaded here.
(:glance)
class BurpGlance extends WatchUi.GlanceView {

    private const CREAM = 0xF2D9A0;
    private const WHITE = 0xF2F2F2;
    private const GRAY = 0x8A8A8A;

    private var _bigFont as FontType = Graphics.FONT_MEDIUM;
    // Read once a showing, not on every update; the times are worked out
    // from them each update
    private var _read as Boolean = false;
    private var _live as Array<Number>? = null;
    private var _last as Array<Number>? = null;

    function initialize() {
        GlanceView.initialize();
    }

    function onShow() as Void {
        _read = false;
    }

    function onLayout(dc as Dc) as Void {
        _bigFont = Lib.Fmt.vectorFont("RobotoCondensedBold", (dc.getHeight() * 0.34).toNumber(), Graphics.FONT_MEDIUM);
    }

    // The two lines under the name: [the headline, the small line]
    static function lines(live as Array<Number>?, last as Array<Number>?, who as String, now as Number) as [String, String] {
        if (live != null) {
            var stretch = (now > live[2]) ? now - live[2] : 0;
            if (live[0] == PHASE_FEED) {
                return [BurpText.side(live[1]) + " " + BurpText.span(live[3] + stretch), "feeding " + BurpText.span(live[4] + stretch)];
            }
            return [(live[7] == 1) ? "Burping" : "Paused", "fed " + BurpText.span(live[4]) + " so far"];
        }
        if (last == null) {
            return ["No feeds yet", "Open to start one"];
        }
        var small = (last[2] >= 0) ? BurpText.side(last[2]) + " next" : "";
        if (last[6] == 1) {
            // the other watch's feed, as the sheet has it, and its bottle
            var whose = (who.length() > 0) ? who : "Other watch";
            if (last.size() >= 8 && last[7] > 0 && last[1] != 0) {
                whose += " · " + BurpText.amount(last[7], BurpText.ounces());
            }
            small = whose + ((last[1] == 0) ? " · feeding now" : ((small.length() > 0) ? " · " + small : ""));
        } else if (last[4] > now) {
            small = "Bottle good for " + BurpText.span(last[4] - now);
        } else if (last[3] > 1) {
            small += ((small.length() > 0) ? " · " : "") + last[3].toString() + " close together";
        }
        return ["Fed " + BurpText.span(now - last[0]) + " ago", small];
    }

    function onUpdate(dc as Dc) as Void {
        var now = Time.now().value();
        if (!_read) {
            _live = BurpStore.live(now);
            _last = BurpStore.last(now);
            _read = true;
        }
        var text = lines(_live, _last, BurpStore.who(), now);
        var pump = BurpPumps.now();
        if (pump != null && _live == null) {
            text = ["Pumping " + BurpText.span(now - pump[0]), (pump[1] == BurpPumps.BOTH) ? "Both sides" : ((pump[1] == BurpPumps.LEFT) ? "Left" : "Right")];
        }
        var w = dc.getWidth();
        var h = dc.getHeight();
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        // the small lines drop to the smaller system font where the row is narrow (274 px on the Venu 4 41 mm)
        var small = [Graphics.FONT_GLANCE, Graphics.FONT_XTINY] as Array<FontType>;
        // the top line sits where the round screen is narrowest: start it a little in
        var inset = (w * 0.06).toNumber();
        dc.setColor(CREAM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(inset, (h * 0.17).toNumber(), Lib.Fmt.fitFont(dc, "BURP", small, w - inset), "BURP", left);
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, (h * 0.5).toNumber(), _bigFont, text[0], left);
        dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, (h * 0.85).toNumber(), Lib.Fmt.fitFont(dc, text[1], small, w), text[1], left);
    }
}
