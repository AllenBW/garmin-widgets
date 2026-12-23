import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. Night Sky has nothing to open,
// so a hold anywhere steps to the next look (Lib.Look), its name standing
// in place of the date for a moment.
class NightSkyDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as NightSkyView;

    function initialize(view as NightSkyView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        Lib.Look.next();
        _view.reloadSettings();
        WatchUi.requestUpdate();
        return true;
    }

    // The editor changed the sky or the time colour: it wins over the phone
    // app's settings until they are next changed (Skies.chosen)
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Skies.changedInEditor();
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // The SDK calls this only when a partial update (onPartialUpdate) goes
    // over the power budget, on MIP watches: this face has none and its
    // watches offer none, so it is never called. The always-on frame is
    // timed by the face's own log (Lib.Timing), not here.
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Night Sky: power budget exceeded");
    }
}
