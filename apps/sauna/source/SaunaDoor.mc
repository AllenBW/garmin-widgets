import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.WatchUi;

// The door on the watch: noticing going in and going out, each on or off,
// and how big and steady a change must be. The same settings as the phone's
// (AutoIn, AutoOut, DoorSensitivity), written back so both agree; a running
// visit takes them at once.
module SaunaDoor {

    // DoorSensitivity in tenths, eager to relaxed (resources/settings)
    const LEVELS = [6, 10, 15, 22] as Array<Number>;
    const NAMES = ["Eager", "Normal", "Relaxed", "Very relaxed"] as Array<String>;

    // Which of LEVELS the setting is: the nearest, Normal when unset
    function level() as Number {
        var v = SaunaSettings.number("DoorSensitivity", 10);
        var best = 1;
        for (var i = 0; i < LEVELS.size(); i++) {
            if ((LEVELS[i] - v).abs() < (LEVELS[best] - v).abs()) {
                best = i;
            }
        }
        return best;
    }

    // "In and out · Normal", "Out only · Eager", "Off · you mark it"
    function summary() as String {
        var i = SaunaSettings.autoIn();
        var o = SaunaSettings.autoOut();
        if (!i && !o) {
            return "Off · you mark it";
        }
        return (i && o ? "In and out" : (i ? "In only" : "Out only")) + " · " + NAMES[level()];
    }

    function set(key as String, value as Number or Boolean) as Void {
        try {
            Properties.setValue(key, value);
        } catch (e) {
        }
    }

    // The menu; `parent` is the item that opened it, whose summary follows the changes
    function open(view as SaunaView, parent as WatchUi.MenuItem?) as Void {
        var menu = new WatchUi.Menu2({:title => "Door sensing"});
        menu.addItem(new WatchUi.ToggleMenuItem("Notice going in", "warming starts a round", :autoIn, SaunaSettings.autoIn(), null));
        menu.addItem(new WatchUi.ToggleMenuItem("Notice going out", "cooling ends a round", :autoOut, SaunaSettings.autoOut(), null));
        menu.addItem(new WatchUi.MenuItem("Sensitivity", NAMES[level()], :level, null));
        WatchUi.pushView(menu, new SaunaDoorDelegate(view, parent), WatchUi.SLIDE_LEFT);
    }
}

class SaunaDoorDelegate extends WatchUi.Menu2InputDelegate {

    private var _view as SaunaView;
    private var _parent as WatchUi.MenuItem?;

    function initialize(view as SaunaView, parent as WatchUi.MenuItem?) {
        Menu2InputDelegate.initialize();
        _view = view;
        _parent = parent;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :autoIn || id == :autoOut) {
            SaunaDoor.set(id == :autoIn ? "AutoIn" : "AutoOut", (item as WatchUi.ToggleMenuItem).isEnabled());
        } else if (id == :level) {
            // each press steps to the next, round from Very relaxed to Eager
            var next = (SaunaDoor.level() + 1) % SaunaDoor.LEVELS.size();
            SaunaDoor.set("DoorSensitivity", SaunaDoor.LEVELS[next]);
            item.setSubLabel(SaunaDoor.NAMES[next]);
        }
        _view.reloadSettings();
        var parent = _parent;
        if (parent != null) {
            parent.setSubLabel(SaunaDoor.summary());
        }
        WatchUi.requestUpdate();
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
