import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Input for the Field face. Watch faces only get one gesture: a press and
// hold (onPress). Holding on a slot opens the native widget for its data,
// and holding on the time steps to the next look (Lib.Look).
class FieldDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as FieldView;

    function initialize(view as FieldView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        var xy = clickEvent.getCoordinates();
        if (_view.timeAt(xy[0], xy[1])) {
            Lib.Look.next();
            _view.reloadSettings();
            WatchUi.requestUpdate();
            return true;
        }
        if (!(Toybox has :Complications)) {
            return false;
        }
        var kind = _view.slotAt(xy[0], xy[1]);
        if (kind == null) {
            return false;
        }
        var type = Slots.complicationType(kind);
        if (type == null) {
            return false;
        }
        try {
            Complications.exitTo(new Complications.Id(type));
            return true;
        } catch (e instanceof Lang.InvalidValueException) {
            // No app registered for this complication on this watch
            return false;
        }
    }

    // The watch face editor changed the ring or the accent: it wins over the
    // phone app's settings until they are next changed (Choices.editor)
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Config.changedInEditor();
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // The SDK calls this only when a partial update (onPartialUpdate) goes
    // over the power budget, on MIP watches: this face has none and its
    // watches offer none, so it is never called. The always-on frame is
    // timed by the face's own log (Lib.Timing), not here.
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Field: power budget exceeded");
    }
}
