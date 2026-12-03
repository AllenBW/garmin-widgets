import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. Extras is asked first (a
// face built on this one may take a hold on one of its own things);
// otherwise a hold steps to the next look (Lib.Look), its name printed in
// the label's contour for a moment.
class MapDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as MapView;

    function initialize(view as MapView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        var at = clickEvent.getCoordinates();
        if (!Extras.onHold(at[0], at[1])) {
            Lib.Look.next();
            _view.reloadSettings();
        }
        WatchUi.requestUpdate();
        return true;
    }

    // The editor changed the colour set: it wins over the phone app's
    // settings until they are next changed (Sets.chosen)
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Sets.changedInEditor();
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Map: power budget exceeded");
    }
}
