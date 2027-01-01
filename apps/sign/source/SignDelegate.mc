import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. A hold steps to the next look
// (Lib.Look), its name standing where the date is for a moment.
class SignDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as SignView;
    private var _tubes as Array<Number>? = null;    // the three tubes at the editor's last event

    function initialize(view as SignView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        Lib.Look.next();
        _view.reloadSettings();
        WatchUi.requestUpdate();
        return true;
    }

    // The editor changed a tube: it wins over the phone app's settings until
    // they are next changed (Lib.Neon.chosen). A choice shows as it is made:
    // the watch draws the face there only as the wearer moves, so the frame
    // that follows is the face whole (Lib.Editor), and a tube chosen there is
    // one of the face's own look's, so with another look on, where none of
    // it would show, that look goes on.
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Editor.asked();
        Lib.Neon.changedInEditor();
        // the tubes now, beside those at its last event (its first, as its pages open, moves none)
        var tubes = Lib.Neon.chosen();
        var was = _tubes;
        _tubes = tubes;
        if (was != null && (was[0] != tubes[0] || was[1] != tubes[1] || was[2] != tubes[2]) && Lib.Look.mode() != Lib.Look.YOURS) {
            Lib.Look.take(Lib.Look.YOURS);
        }
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Sign: power budget exceeded");
    }
}
