import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

module Lib {

    // What an update brought, said on the watch: the watch has no list of
    // versions and the store says nothing when an app updates, so the app
    // tells you itself. Its version and its lines are the app's own strings
    // (resources/strings/release.xml: Version and WhatsNew), which are also
    // the version and What's New the store is given, so the watch, the
    // store and the source say the same. The first open of a version not
    // seen before shows them once; the app's menu shows them any time.
    // A first install shows nothing: there is nothing to compare with.
    (:news)
    module News {

        const KEY = "lib.news.seen";

        // The version as the watch shows it. A development build (anything
        // but the store's -r package, scripts/package.sh) says so, since its
        // number is the one the next upload will have, not one that is out.
        (:debug)
        function label(version as String) as String {
            return version + " dev";
        }

        (:release)
        function label(version as String) as String {
            return version;
        }

        // True when this version's lines are still to be shown: the app has
        // been opened before (`used`: it has data of its own, or a version
        // seen) and not since this version arrived. A first install records
        // the version and shows nothing.
        function due(version as String, used as Boolean) as Boolean {
            var seen = null;
            try {
                seen = Application.Storage.getValue(KEY);
            } catch (e) {
            }
            if (seen == null && !used) {
                mark(version);
                return false;
            }
            return !version.equals(seen);
        }

        function mark(version as String) as Void {
            try {
                Application.Storage.setValue(KEY, version);
            } catch (e) {
            }
        }

        // The app's own: its name, version and lines as its string ids
        // (loaded when wanted) and its colour, given once by getInitialView
        var _name as ResourceId? = null;
        var _version as ResourceId? = null;
        var _lines as ResourceId? = null;
        var _accent as Number = Graphics.COLOR_WHITE;

        function set(name as ResourceId, version as ResourceId, lines as ResourceId, accent as Number) as Void {
            _name = name;
            _version = version;
            _lines = lines;
            _accent = accent;
        }

        function version() as String {
            return WatchUi.loadResource(_version as ResourceId) as String;
        }

        function lines() as String {
            return WatchUi.loadResource(_lines as ResourceId) as String;
        }

        // The first view for getInitialView: the lines when they are due,
        // going on to the app's own view, else the app's own view
        function first(used as Boolean, app as [WatchUi.Views, WatchUi.InputDelegates]) as [WatchUi.Views, WatchUi.InputDelegates] {
            var v = version();
            if (!due(v, used)) {
                return app;
            }
            mark(v);
            return [new View(), new Delegate(app)];
        }

        // The same lines any time: any button goes back
        function show() as Void {
            WatchUi.pushView(new View(), new Delegate(null), WatchUi.SLIDE_UP);
        }

        // The app's menus carry this item; their delegates hand every
        // choice to picked() first
        const ITEM = :libNews;

        function item() as WatchUi.MenuItem {
            return new WatchUi.MenuItem("What's new", "version " + label(version()), ITEM, null);
        }

        // The item chosen: the menu goes and the lines come up in its place
        function picked(id as Object?) as Boolean {
            if (id != ITEM) {
                return false;
            }
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            show();
            return true;
        }

        // For an app with no menu of its own: MENU (a hold on the Venu 4
        // and vivoactive 6) shows the lines; everything else is the app's
        class Opener extends WatchUi.BehaviorDelegate {

            function initialize() {
                BehaviorDelegate.initialize();
            }

            function onMenu() as Boolean {
                show();
                return true;
            }
        }

        // The app's name small at the top, "What's new" in the app's
        // colour, the lines in the middle of the round in the largest font
        // that holds them whole, and the version at the foot
        class View extends WatchUi.View {

            private var _name as String;
            private var _version as String;
            private var _lines as String;
            private var _accent as Number;

            function initialize() {
                View.initialize();
                _name = WatchUi.loadResource(News._name as ResourceId) as String;
                _version = News.version();
                _lines = News.lines();
                _accent = News._accent;
            }

            function onUpdate(dc as Dc) as Void {
                var w = dc.getWidth();
                var h = dc.getHeight();
                var cx = w / 2;
                var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
                dc.clear();
                dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, (h * 0.17).toNumber(), Graphics.FONT_XTINY, _name, centre);
                dc.drawText(cx, (h * 0.85).toNumber(), Graphics.FONT_XTINY, label(_version), centre);
                dc.setColor(_accent, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, (h * 0.27).toNumber(), Graphics.FONT_MEDIUM, "What's new", centre);
                // a box that stays inside the round: 76 % wide, from a third
                // of the way down to near four fifths
                var bw = (w * 0.76).toNumber();
                var bh = (h * 0.46).toNumber();
                var fonts = [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY] as Array<Graphics.FontDefinition>;
                var font = Graphics.FONT_XTINY;
                // fitTextToArea cuts with an ellipsis even when asked not to
                // (seen in the 9.3 simulator), so a cut means the next size down
                var text = null;
                for (var i = 0; i < fonts.size(); i++) {
                    font = fonts[i];
                    text = Graphics.fitTextToArea(_lines, font, bw, bh, true);
                    if (text != null && text.find("…") == null && text.find("...") == null) {
                        break;
                    }
                }
                if (text == null) {
                    text = "";
                }
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, (h * 0.555).toNumber(), font, text, centre);
            }
        }

        // Any button or touch: on to the app (`next`), or back where the
        // menu was (null)
        class Delegate extends WatchUi.BehaviorDelegate {

            private var _next as [WatchUi.Views, WatchUi.InputDelegates]?;

            function initialize(next as [WatchUi.Views, WatchUi.InputDelegates]?) {
                BehaviorDelegate.initialize();
                _next = next;
            }

            function done() as Boolean {
                var next = _next;
                if (next == null) {
                    WatchUi.popView(WatchUi.SLIDE_DOWN);
                } else {
                    _next = null;
                    WatchUi.switchToView(next[0], next[1], WatchUi.SLIDE_LEFT);
                }
                return true;
            }

            function onKey(evt as WatchUi.KeyEvent) as Boolean {
                return done();
            }

            function onBack() as Boolean {
                return done();
            }

            function onTap(evt as WatchUi.ClickEvent) as Boolean {
                return done();
            }
        }
    }
}
