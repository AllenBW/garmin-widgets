import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. Holding on a tape's centre
// reading opens its widget, and holding on the time steps to the next look
// (Lib.Look). Anywhere else, nothing.
class TickerDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as TickerView;
    private var _chosen as Array<Number>? = null;    // the palette and the time colour at the editor's last event

    function initialize(view as TickerView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        var xy = clickEvent.getCoordinates();
        if (_view.onTime(xy[0], xy[1])) {
            Lib.Look.next();
            _view.reloadSettings();
            WatchUi.requestUpdate();
            return true;
        }
        var type = _view.targetAt(xy[0], xy[1]);
        if (type == null) {
            return false;
        }
        if (!(Toybox has :Complications)) {
            return false;
        }
        try {
            Complications.exitTo(new Complications.Id(type));
            return true;
        } catch (e) {
            return false;   // no widget for this on this watch
        }
    }

    // The editor changed the palette or the time colour: it wins over the
    // phone app's settings until they are next changed (Lib.Config.read).
    // A choice shows as it is made: the frame the editor then gives is the
    // face whole (Lib.Editor: the watch draws the face there only as the
    // wearer moves), and a palette or a time colour chosen there is your
    // look's, so with another look on, where neither is drawn, your look goes
    // on. Only when one of them moved: the editor's first event, as its
    // pages open, moves nothing.
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Editor.asked();
        Lib.Config.changedInEditor();
        var s = Lib.Config.read(Lib.Numbers.PALETTES.size(), [] as Array<Complications.Type>);
        var was = _chosen;
        _chosen = [s[0], s[2]] as Array<Number>;
        if (was != null && (was[0] != s[0] || was[1] != s[2]) && Lib.Look.mode() != Lib.Look.YOURS) {
            Lib.Look.take(Lib.Look.YOURS);
        }
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Ticker: power budget exceeded");
    }
}
