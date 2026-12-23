import Toybox.Application;
import Toybox.Background;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// The menus: the feed's (BACK during a feed), the app's (MENU between
// feeds), the history, and what a bottle held
module BurpMenus {

    // During a feed. Done is first, and nothing here is one press from
    // losing the feed: Discard is last and says what it does.
    function feed(view as BurpView) as Void {
        var menu = BurpList.menu("Feed");
        menu.addItem(BurpList.item("Done", "Save this feed", :done));
        if (view.session().phase == PHASE_FEED) {
            menu.addItem(BurpList.item("Pause", "A nappy, a cuddle", :pause));
            menu.addItem(BurpList.item("Began 1 min earlier", "She was already feeding", :early1));
            menu.addItem(BurpList.item("Began 5 min earlier", null, :early5));
        }
        // a launched app does not time out on these watches: the way to
        // leave it with the feed still timing (the review, 2026-11-30)
        menu.addItem(BurpList.item("Leave", "It keeps timing; reminders come", :leave));
        menu.addItem(BurpList.item("Discard", "Started by mistake", :discard));
        WatchUi.pushView(menu, new BurpMenuDelegate(view), WatchUi.SLIDE_UP);
        // a cheek resting on the screen opens this menu: it closes itself
        // before a second brush can choose Done
        BurpMenuTimeout.start(menu);
    }

    // Between feeds
    function main(view as BurpView) as Void {
        var menu = BurpList.menu("Burp");
        menu.addItem(BurpList.item("Pump", "Not a feed: kept apart", :pump));
        menu.addItem(BurpList.item("History", null, :history));
        menu.addItem(BurpList.item("Left side", BurpSettings.sideLabel("LeftTime"), :leftTime));
        menu.addItem(BurpList.item("Right side", BurpSettings.sideLabel("RightTime"), :rightTime));
        menu.addItem(BurpList.item("Burp for", BurpSettings.burpTryLabel(), :burpTry));
        menu.addItem(BurpList.item("Burp cue", BurpSettings.burpEveryLabel(), :burpEvery));
        menu.addItem(BurpList.item("Pause with", BurpSettings.pauseTapLabel(), :pauseTap));
        menu.addItem(BurpList.item("Upright", BurpSettings.uprightLabel(), :upright));
        menu.addItem(BurpList.item("Feed reminder", BurpSettings.feedEveryLabel(), :feedEvery));
        menu.addItem(BurpList.item("Night colours", BurpSettings.nightLabel(), :night));
        menu.addItem(BurpList.item("Test the alert", "In 1 min, with the app closed", :alert));
        menu.addItem(BurpList.item("What's new", "Version " + Lib.News.label(Lib.News.version()), Lib.News.ITEM));
        WatchUi.pushView(menu, new BurpMenuDelegate(view), WatchUi.SLIDE_UP);
    }

    // "L 12 · R 8", "Bottle 16 · 90 ml": a feed in a line
    function line(entry as Array<Number>) as String {
        var parts = [] as Array<String>;
        var first = entry[BurpSession.FIRST];
        var order = (first == SIDE_RIGHT) ? [SIDE_RIGHT, SIDE_LEFT, SIDE_BOTTLE] : [SIDE_LEFT, SIDE_RIGHT, SIDE_BOTTLE];
        for (var i = 0; i < order.size(); i++) {
            var seconds = entry[BurpSession.LEFT + order[i]];
            if (seconds > 0) {
                var name = (order[i] == SIDE_BOTTLE) ? "Bottle" : ((order[i] == SIDE_LEFT) ? "L" : "R");
                parts.add(name + " " + ((seconds + 30) / 60).toString());
            }
        }
        if (first == SIDE_BOTTLE && entry[BurpSession.BOTTLE] == 0) {
            parts.add("Bottle");    // added afterwards: no minutes
        }
        if (entry[BurpSession.AMOUNT] > 0) {
            parts.add(BurpStats.amount(entry[BurpSession.AMOUNT], BurpSettings.ounces()));
        }
        var out = "";
        for (var k = 0; k < parts.size(); k++) {
            out += ((k > 0) ? " · " : "") + parts[k];
        }
        return out;
    }

    // "7 feeds · L 62 · R 48 · 90 ml": a day's sums (BurpStats.day) in a line
    function sums(day as Array<Number>) as String {
        if (day[0] == 0) {
            return "No feeds";
        }
        var out = day[0].toString() + ((day[0] == 1) ? " feed" : " feeds");
        if (day[1] > 0) {
            out += " · L " + ((day[1] + 30) / 60).toString();
        }
        if (day[2] > 0) {
            out += " · R " + ((day[2] + 30) / 60).toString();
        }
        if (day[4] > 0) {
            out += " · " + BurpStats.amount(day[4], BurpSettings.ounces());
        } else if (day[3] > 0) {
            out += " · bottle " + ((day[3] + 30) / 60).toString();
        }
        return out;
    }

    function history(view as BurpView) as Void {
        var latest = BurpLog.latest(24);
        var menu = BurpList.menu("History");
        var now = Time.now().value();
        // today and yesterday first, from local midnight
        var midnight = Time.today().value();
        var all = BurpLog.latest(40)[1];
        menu.addItem(BurpList.item("Add a bottle", "Given while nobody wore a watch", :add));
        menu.addItem(BurpList.item("Today", sums(BurpStats.day(all, midnight, now + 1)), :today));
        var family = BurpStore.numbers(BurpStore.TODAY);
        if (family != null && family.size() >= 4 && family[3] == BurpMenus.dayNumber(now)) {
            menu.addItem(BurpList.item("Both watches today", familySums(family), :family));
        }
        var pumped = BurpPumps.sum(midnight, now + 1);
        if (pumped[0] > 0 || BurpPumps.count() > 0) {
            menu.addItem(BurpList.item("Pumping", (pumped[0] > 0) ? "Today " + pumpSums(pumped) : "None today", :pumps));
        }
        menu.addItem(BurpList.item("Yesterday", sums(BurpStats.day(all, midnight - 86400, midnight)), :yesterday));
        for (var i = 0; i < latest[0].size(); i++) {
            var entry = latest[1][i];
            var when = Lib.Fmt.clockAt(entry[BurpSession.START]);
            if (now - entry[BurpSession.START] > 20 * 3600) {
                when += " · " + BurpText.span(now - entry[BurpSession.START]) + " ago";
            }
            menu.addItem(BurpList.item(when, line(entry), latest[0][i]));
        }
        if (latest[0].size() == 0) {
            menu.addItem(BurpList.item("No feeds yet", null, :none));
        }
        WatchUi.pushView(menu, new BurpHistoryDelegate(view), WatchUi.SLIDE_LEFT);
    }

    // "8 feeds · 330 ml given · 240 ml pumped": the sheet's count of today, both watches
    function familySums(day as Array<Number>) as String {
        var ounces = BurpSettings.ounces();
        var out = day[0].toString() + ((day[0] == 1) ? " feed" : " feeds");
        if (day[1] > 0) {
            out += " · " + BurpStats.amount(day[1], ounces) + " given";
        }
        if (day[2] > 0) {
            out += " · " + BurpStats.amount(day[2], ounces) + " pumped";
        }
        return out;
    }

    // "2 · 240 ml"
    function pumpSums(sum as [Number, Number]) as String {
        return sum[0].toString() + ((sum[1] > 0) ? " · " + BurpStats.amount(sum[1], BurpSettings.ounces()) : "");
    }

    // A local day as the sheet writes it: yyyymmdd
    function dayNumber(unix as Number) as Number {
        var info = Time.Gregorian.info(new Time.Moment(unix), Time.FORMAT_SHORT);
        return (info.year as Number) * 10000 + (info.month as Number) * 100 + (info.day as Number);
    }

    // Pumping: which side or sides
    function pump() as Void {
        var menu = BurpList.menu("Pump");
        menu.addItem(BurpList.item("Both sides", null, :both));
        menu.addItem(BurpList.item("Left", null, :left));
        menu.addItem(BurpList.item("Right", null, :right));
        WatchUi.switchToView(menu, new BurpPumpStartDelegate(), WatchUi.SLIDE_LEFT);
    }

    // During a pump: Done, or Discard (asked)
    function pumpMenu() as Void {
        var menu = BurpList.menu("Pumping");
        menu.addItem(BurpList.item("Done", "Save it, and how much", :done));
        menu.addItem(BurpList.item("Leave", "It keeps timing", :leave));
        menu.addItem(BurpList.item("Discard", "Started by mistake", :discard));
        WatchUi.pushView(menu, new BurpPumpMenuDelegate(), WatchUi.SLIDE_UP);
    }

    // The last pumping sessions; one chosen is its amount to put right
    function pumps() as Void {
        var menu = BurpList.menu("Pumping");
        var items = BurpPumps.log();
        var now = Time.now().value();
        var ounces = BurpSettings.ounces();
        for (var i = items.size() - BurpPumps.WIDTH; i >= 0 && items.size() - i <= 12 * BurpPumps.WIDTH; i -= BurpPumps.WIDTH) {
            var when = Lib.Fmt.clockAt(items[i + 1]);
            if (now - items[i + 1] > 20 * 3600) {
                when += " · " + BurpText.span(now - items[i + 1]) + " ago";
            }
            var sides = (items[i + 3] == BurpPumps.BOTH) ? "Both" : ((items[i + 3] == BurpPumps.LEFT) ? "Left" : "Right");
            var what = sides + " " + ((items[i + 2] - items[i + 1] + 30) / 60).toString() + " min"
                     + ((items[i + 4] > 0) ? " · " + BurpStats.amount(items[i + 4], ounces) : "");
            // still good out of the fridge?
            if (now < items[i + 2] + BurpPumps.ROOM) {
                what += " · out until " + Lib.Fmt.clockAt(items[i + 2] + BurpPumps.ROOM);
            }
            menu.addItem(BurpList.item(when, what, -1 - items[i]));
        }
        if (items.size() == 0) {
            menu.addItem(BurpList.item("None yet", null, :none));
        }
        WatchUi.pushView(menu, new BurpPumpsDelegate(), WatchUi.SLIDE_LEFT);
    }

    // A bottle given while nobody wore a watch: when
    function addBottle() as Void {
        var menu = BurpList.menu("Given");
        var agos = [15, 30, 60, 90, 120, 150, 180, 240, 300, 360] as Array<Number>;
        var now = Time.now().value();
        for (var i = 0; i < agos.size(); i++) {
            var at = now - agos[i] * 60;
            menu.addItem(BurpList.item(Lib.Fmt.clockAt(at), BurpText.span(agos[i] * 60) + " ago", agos[i]));
        }
        WatchUi.pushView(menu, new BurpAddDelegate(), WatchUi.SLIDE_LEFT);
    }

    // What to do with feed `n`
    function entry(view as BurpView, n as Number) as Void {
        var menu = BurpList.menu("Feed");
        var e = BurpLog.entry(n);
        if (e != null && (e[BurpSession.BOTTLE] > 0 || e[BurpSession.FIRST] == SIDE_BOTTLE)) {
            var said = (e[BurpSession.AMOUNT] > 0) ? BurpStats.amount(e[BurpSession.AMOUNT], BurpSettings.ounces()) : "Not given";
            menu.addItem(BurpList.item("Amount", said, :amount));
        }
        menu.addItem(BurpList.item("Began 5 min earlier", null, :earlier));
        menu.addItem(BurpList.item("Began 5 min later", null, :later));
        menu.addItem(BurpList.item("Ended 5 min earlier", "She had stopped; the watch had not", :ended));
        menu.addItem(BurpList.item("Delete", "Take it out of the log", :delete));
        WatchUi.pushView(menu, new BurpEntryDelegate(view, n), WatchUi.SLIDE_LEFT);
    }

    // What the bottle held and whether any is left (for the milk's clock)
    function milk(n as Number) as Void {
        var menu = BurpList.menu("In the bottle");
        menu.addItem(BurpList.item("Breast milk", "All gone", :breast));
        menu.addItem(BurpList.item("Breast milk", "Some left", :breastKept));
        menu.addItem(BurpList.item("Formula", "All gone", :formula));
        menu.addItem(BurpList.item("Formula", "Some left", :formulaKept));
        WatchUi.switchToView(menu, new BurpMilkDelegate(n), WatchUi.SLIDE_LEFT);
    }
}

class BurpMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _view as BurpView;

    function initialize(view as BurpView) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    // BACK from Burp's menu between feeds leaves the app: BACK, BACK is the
    // way out, as it is in the watch's own apps. (The feed's menu shares
    // this delegate, and only closes: the feed is still on.)
    function onBack() as Void {
        if (_view.session().phase == PHASE_IDLE) {
            System.exit();
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (Lib.News.picked(id)) {
            return;
        }
        if (id == :history) {
            BurpMenus.history(_view);
            return;
        }
        if (id == :pump) {
            BurpMenus.pump();
            return;
        }
        if (id == :burpTry) {
            BurpSettings.step("BurpSeconds", BurpSettings.BURP_SECONDS, 120);
            item.setSubLabel(BurpSettings.burpTryLabel());
            _view.reload();
            return;
        }
        if (id == :leftTime || id == :rightTime) {
            var key = (id == :leftTime) ? "LeftTime" : "RightTime";
            BurpSettings.step(key, BurpSettings.SIDE_TIMES, 0);
            item.setSubLabel(BurpSettings.sideLabel(key));
            _view.reload();
            return;
        }
        if (id == :upright) {
            BurpSettings.step("Upright", BurpSettings.UPRIGHT, 0);
            item.setSubLabel(BurpSettings.uprightLabel());
            _view.reload();
            return;
        }
        if (id == :feedEvery) {
            BurpSettings.step("FeedEvery", BurpSettings.FEED_EVERY, 0);
            item.setSubLabel(BurpSettings.feedEveryLabel());
            _view.reload();     // the ring towards it, and the service's waking for it
            return;
        }
        if (id == :night) {
            BurpSettings.step("Night", BurpSettings.NIGHT, 0);
            item.setSubLabel(BurpSettings.nightLabel());
            _view.reload();
            return;
        }
        if (id == :pauseTap) {
            Properties.setValue("PauseTap", (BurpSettings.minutes("PauseTap", 0) == 1) ? 0 : 1);
            item.setSubLabel(BurpSettings.pauseTapLabel());
            return;
        }
        if (id == :burpEvery) {
            BurpSettings.step("BurpEvery", BurpSettings.BURP_EVERY, 0);
            item.setSubLabel(BurpSettings.burpEveryLabel());
            _view.reload();
            return;
        }
        if (id == :alert) {
            test();
            return;
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :done) {
            _view.end(true);
        } else if (id == :pause) {
            _view.pause();
        } else if (id == :early1) {
            _view.earlier(1);
        } else if (id == :early5) {
            _view.earlier(5);
        } else if (id == :leave) {
            System.exit();      // the feed is in the store; the service says its cues
        } else if (id == :discard) {
            // the one thing here that loses a feed: asked, never one brush away
            WatchUi.pushView(new WatchUi.Confirmation("Discard this feed?"), new BurpDiscardDelegate(_view), WatchUi.SLIDE_UP);
        }
    }

    // The cue's whole path on the wrist: a made-up cue a minute from now,
    // and the app closed so that the service is the one to say it. Does it
    // buzz in sleep mode? Only the watch can tell.
    private function test() as Void {
        var now = Time.now().value();
        Storage.setValue(BurpStore.CUES, [now + 60, CUE_BURP_TRIED, SIDE_LEFT, 0] as Array<Application.Storage.ValueType>);
        Storage.deleteValue(BurpStore.OPEN);
        if (Toybox has :Background) {
            BurpService.wake(now + 60, now);
        }
        System.exit();
    }
}

class BurpHistoryDelegate extends WatchUi.Menu2InputDelegate {

    private var _view as BurpView;

    function initialize(view as BurpView) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id instanceof Number) {
            BurpMenus.entry(_view, id);
        } else if (id == :add) {
            BurpMenus.addBottle();
        } else if (id == :pumps) {
            BurpMenus.pumps();
        }
    }
}

class BurpPumpStartDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        BurpPumps.begin(Time.now().value(), (id == :left) ? BurpPumps.LEFT : ((id == :right) ? BurpPumps.RIGHT : BurpPumps.BOTH));
        WatchUi.switchToView(new BurpPumpView(), new BurpPumpDelegate(), WatchUi.SLIDE_LEFT);
    }
}

class BurpPumpMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :done) {
            BurpPumpView.done();
        } else if (id == :leave) {
            System.exit();      // the session is in the store
        } else if (id == :discard) {
            WatchUi.pushView(new WatchUi.Confirmation("Discard this pumping?"), new BurpPumpDiscardDelegate(), WatchUi.SLIDE_UP);
        }
    }
}

class BurpPumpDiscardDelegate extends WatchUi.ConfirmationDelegate {

    function initialize() {
        ConfirmationDelegate.initialize();
    }

    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            BurpPumps.discard();
            WatchUi.popView(WatchUi.SLIDE_DOWN);     // the pump screen under the confirmation
        }
        return true;
    }
}

class BurpPumpsDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id instanceof Number) {
            WatchUi.pushView(new BurpAmountView(id), new BurpAmountDelegate(id), WatchUi.SLIDE_UP);
        }
    }
}

// A bottle given at a chosen time, no minutes (nobody timed it): logged,
// then how much and what was in it
class BurpAddDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var ago = item.getId();
        if (!(ago instanceof Number)) {
            return;
        }
        var at = Time.now().value() - ago * 60;
        var n = BurpLog.add([at, at, SIDE_BOTTLE, 0, 0, 0, 0, BurpSession.UNKNOWN, BurpSession.MILK_NONE, at, 0] as Array<Number>);
        BurpLog.summarize();
        BurpStore.queue(n, Time.now().value());
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        WatchUi.pushView(new BurpAmountView(n), new BurpAmountDelegate(n), WatchUi.SLIDE_UP);
    }
}

class BurpEntryDelegate extends WatchUi.Menu2InputDelegate {

    private var _view as BurpView;
    private var _n as Number;

    function initialize(view as BurpView, n as Number) {
        Menu2InputDelegate.initialize();
        _view = view;
        _n = n;
    }

    // The feed is changed in the log; back to a fresh history list
    function onSelect(item as WatchUi.MenuItem) as Void {
        var entry = BurpLog.entry(_n);
        var id = item.getId();
        if (id == :amount) {
            WatchUi.pushView(new BurpAmountView(_n), new BurpAmountDelegate(_n), WatchUi.SLIDE_UP);
            return;
        }
        if (entry != null) {
            if (id == :delete) {
                entry[BurpSession.FIRST] = BurpSession.GONE;
            } else if (id == :ended) {
                entry = BurpStats.trim(entry, 300);
            } else {
                var by = (id == :earlier) ? -300 : 300;
                // a feed cannot begin after it ended
                if (entry[BurpSession.START] + by < entry[BurpSession.END]) {
                    entry[BurpSession.START] += by;
                }
            }
            BurpLog.change(_n, entry);
            BurpLog.summarize();
            BurpStore.queue(_n, Time.now().value());
        }
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        _view.reload();
        BurpMenus.history(_view);
    }
}

class BurpMilkDelegate extends WatchUi.Menu2InputDelegate {

    private var _n as Number;

    function initialize(n as Number) {
        Menu2InputDelegate.initialize();
        _n = n;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var entry = BurpLog.entry(_n);
        var id = item.getId();
        if (entry != null) {
            entry[BurpSession.MILK] = (id == :formula || id == :formulaKept) ? BurpSession.MILK_FORMULA : BurpSession.MILK_BREAST;
            entry[BurpSession.KEPT] = (id == :breastKept || id == :formulaKept) ? 1 : 0;
            BurpLog.change(_n, entry);
            BurpLog.summarize();
            BurpStore.queue(_n, Time.now().value());
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

// How much she had from the bottle: the last amount to begin with, a step
// up or down a press or a touch, START to keep it, BACK to leave it unsaid
class BurpAmountView extends WatchUi.View {

    static const AMOUNT = "amount";     // the last amount given, in millilitres
    static const PUMPED = "pumped";     // the last amount pumped

    private var _ml as Number = 90;
    private var _ounces as Boolean = false;
    private var _title as String = "From the bottle";
    // made once, in onLayout (they were made again in every onUpdate,
    // three vector fonts a step): the title sized for the wrist
    // (Lib.Fmt.wordFont, to no more than TITLE_MOST, its line between the
    // rim and the +, where every title fits on every screen), the amount
    // filling its room, and the buttons' words, one size for the two, in
    // the first of their sizes (BurpView.sizes) at which each one's black
    // patch keeps inside its arc (Lib.Cues sets them just inside it), else
    // the size they had before: SKIP's patch already meets its arc on the
    // fēnix 8 at that size, and a larger SKIP runs further into it
    static const TITLE_MOST = 0.09;
    static const CUE_EM = 0.046;
    static const CUE_MOST = 0.06;
    private var _titleFont as FontType = Graphics.FONT_SMALL;
    private var _amountFont as FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _cueFont as FontType = Graphics.FONT_XTINY;

    // A feed that already has an amount (a top-up carried it on, or it is
    // put right from History) starts from it, as the total from bottles
    // A pumping session (n < 0: -1 - its number) starts from its own
    // amount, or the last pumped
    function initialize(n as Number) {
        View.initialize();
        var last = Storage.getValue((n < 0) ? PUMPED : AMOUNT);
        if (last instanceof Number && last > 0) {
            _ml = last;
        }
        if (n < 0) {
            _title = "Pumped";
            var pump = BurpPumps.entry(-1 - n);
            if (pump != null && pump[4] > 0) {
                _ml = pump[4];
            }
        } else {
            var entry = BurpLog.entry(n);
            if (entry != null && entry[BurpSession.AMOUNT] > 0) {
                _ml = entry[BurpSession.AMOUNT];
                _title = "In all, from bottles";
            }
        }
        _ounces = BurpSettings.ounces();
    }

    function ml() as Number {
        return _ml;
    }

    // Half an ounce, or ten millilitres
    function step(by as Number) as Void {
        var size = _ounces ? BurpStats.ML_PER_OZ / 2 : 10;
        var to = _ml + by * size;
        if (to >= size && to <= 400) {
            _ml = to;
        }
        WatchUi.requestUpdate();
    }

    function onLayout(dc as Dc) as Void {
        var h = dc.getHeight();
        _titleFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, 0.064, TITLE_MOST, Graphics.FONT_SMALL);
        _amountFont = Lib.Fmt.vectorFont("RobotoCondensedBold", (h * 0.2).toNumber(), Graphics.FONT_NUMBER_MEDIUM);
        var fonts = BurpView.fonts("RobotoCondensedRegular", h, CUE_EM, CUE_MOST, Graphics.FONT_XTINY);
        for (var i = 0; i < fonts.size(); i++) {
            _cueFont = fonts[i];
            if (inside(dc, Lib.Cues.START, "OK", _cueFont) && inside(dc, Lib.Cues.BACK, "SKIP", _cueFont)) {
                break;
            }
        }
    }

    // Whether Lib.Cues.draw's black patch round `word` keeps inside the
    // inner edge of its arc, both as it sets them: the patch a rounded
    // rectangle, its farthest point a corner's circle out from the middle
    private function inside(dc as Dc, angle as Number, word as String, font as FontType) as Boolean {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var r = ((w < h) ? w : h) / 2;
        var radius = r - (h * ((angle > 180) ? 0.09 : 0.07)).toNumber();
        var a = Math.toRadians(angle);
        var size = dc.getTextDimensions(word, font);
        var pad = (h * 0.012).toNumber() + 2;
        var x = (radius * Math.sin(a)).toNumber().abs() + size[0] / 2;
        var y = (radius * Math.cos(a)).toNumber().abs() + size[1] / 2 + 1 - pad;
        var arc = r - 3 - ((h * 0.014).toNumber() + 2) / 2;
        return Math.sqrt((x * x + y * y).toFloat()) + pad <= arc;
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(0x8A8A8A, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, (h * 0.2).toNumber(), _titleFont, _title, centre);
        dc.drawText(w / 2, (h * 0.32).toNumber(), Graphics.FONT_SMALL, "+", centre);
        dc.drawText(w / 2, (h * 0.68).toNumber(), Graphics.FONT_SMALL, "–", centre);
        dc.setColor(0xF2D9A0, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h / 2, _amountFont, BurpStats.amount(_ml, _ounces), centre);
        Lib.Cues.draw(dc, Lib.Cues.START, "OK", _cueFont, 0xF2F2F2, 0xF2F2F2);
        Lib.Cues.draw(dc, Lib.Cues.BACK, "SKIP", _cueFont, 0x8A8A8A, 0x8A8A8A);
    }
}

class BurpAmountDelegate extends WatchUi.BehaviorDelegate {

    private var _n as Number;

    function initialize(n as Number) {
        BehaviorDelegate.initialize();
        _n = n;
    }

    private function view() as BurpAmountView? {
        var v = WatchUi.getCurrentView()[0];
        return (v instanceof BurpAmountView) ? v : null;
    }

    function onPreviousPage() as Boolean {
        var v = view();
        if (v != null) {
            v.step(1);
        }
        return true;
    }

    function onNextPage() as Boolean {
        var v = view();
        if (v != null) {
            v.step(-1);
        }
        return true;
    }

    function onSelect() as Boolean {
        return false;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var key = evt.getKey();
        if (key == WatchUi.KEY_ENTER || key == WatchUi.KEY_START) {
            keep();
            return true;
        }
        return false;
    }

    // The upper half is more, the lower half less, the cue by START keeps it
    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var v = view();
        if (v == null) {
            return true;
        }
        var c = evt.getCoordinates();
        var h = BurpList.tall();
        var cue = Lib.Cues.at(c[0], c[1], BurpList.screen(), h);
        if (cue == Lib.Cues.TAP_START) {
            keep();
        } else if (cue == Lib.Cues.TAP_BACK) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);    // SKIP by touch too: BACK can hurt a sore thumb
        } else {
            v.step((c[1] < h / 2) ? 1 : -1);
        }
        return true;
    }

    private function keep() as Void {
        var v = view();
        if (_n < 0) {
            var pump = BurpPumps.entry(-1 - _n);
            if (v != null && pump != null) {
                pump[4] = v.ml();
                BurpPumps.change(-1 - _n, pump);
                BurpStore.queue(_n, Time.now().value());
                Storage.setValue(BurpAmountView.PUMPED, v.ml());
            }
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;
        }
        var entry = BurpLog.entry(_n);
        if (v != null && entry != null) {
            entry[BurpSession.AMOUNT] = v.ml();
            BurpLog.change(_n, entry);
            BurpLog.summarize();    // the newest feed's amount, for the other watch
            BurpStore.queue(_n, Time.now().value());
            Storage.setValue(BurpAmountView.AMOUNT, v.ml());
        }
        BurpMenus.milk(_n);
    }
}

class BurpDiscardDelegate extends WatchUi.ConfirmationDelegate {

    private var _view as BurpView;

    function initialize(view as BurpView) {
        ConfirmationDelegate.initialize();
        _view = view;
    }

    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            _view.discard();
        }
        return true;
    }
}

// Closes a menu left alone for SECONDS, if it is still the one on screen
// One timer for every feed menu, stopped and started again each time: a
// watch allows only a few timers, and a new one per opening ran out of
// them when BACK was pressed a few times (the review, 2026-11-30)
module BurpMenuTimeout {

    const SECONDS = 20;

    var _timer as Timer.Timer? = null;
    var _menu as WatchUi.Menu2? = null;

    function start(menu as WatchUi.Menu2) as Void {
        if (_timer == null) {
            _timer = new Timer.Timer();
        }
        var timer = _timer as Timer.Timer;
        timer.stop();
        _menu = menu;
        timer.start(new Lang.Method(BurpMenuTimeout, :close), SECONDS * 1000, false);
    }

    function close() as Void {
        var menu = _menu;
        _menu = null;
        if (menu != null && WatchUi.getCurrentView()[0] == menu) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }
}
