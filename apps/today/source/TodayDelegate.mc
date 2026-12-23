import Toybox.Complications;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. Holding on the sun line, the
// date or one of the three columns opens the native widget for it.
class TodayDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as TodayView;

    function initialize(view as TodayView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        if (!(Toybox has :Complications)) {
            return false;
        }
        var xy = clickEvent.getCoordinates();
        var type = _view.targetAt(xy[0], xy[1]);
        if (type == null) {
            return false;
        }
        try {
            Complications.exitTo(new Complications.Id(type));
            return true;
        } catch (e instanceof Lang.InvalidValueException) {
            return false;   // no widget for this on this watch
        }
    }

    // The SDK calls this only when a partial update (onPartialUpdate) goes
    // over the power budget, on MIP watches: this face has none and its
    // watches offer none, so it is never called, and nothing here times
    // the always-on frame.
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Today: power budget exceeded");
    }
}
