// Installed by designs/gen_classic.py from designs/classic/mc/ClassicDelegate.mc; change it there, never in an app.
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. A hold anywhere steps to the
// next look (Looks.next), its name on the dial for a moment, under the hands.
class ClassicDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as ClassicView;

    function initialize(view as ClassicView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        Lib.Look.next();
        _view.reloadSettings();
        WatchUi.requestUpdate();
        return true;
    }

    // The editor changed the dial: it wins over the phone app's settings
    // until they are next changed (Lib.Whose)
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Whose.changedInEditor();
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say(Face.NAME + ": power budget exceeded");
    }
}
