// Installed by designs/gen_garden.py from designs/garden/mc/GardenDelegate.mc; change it there, never in an app.
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. A hold steps to the next
// look (Lib.Look), its name standing in the date's place for a moment,
// unless the garden takes it for something of its own under the finger
// (Bed.pressed: nothing, in a face with no readings). In the watch face
// editor each edit redraws.
class GardenDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as GardenView;

    function initialize(view as GardenView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        var at = clickEvent.getCoordinates();
        if (_view.bed().pressed(at[0], at[1])) {
            return true;
        }
        Lib.Look.next();
        _view.reloadSettings();
        WatchUi.requestUpdate();
        return true;
    }

    // The editor changed the region or the time's colour, or was left: what
    // it changed is its until the phone app's settings next change it
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Garden.changedInEditor();
        _view.bed().editorChanged();
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Terrarium: power budget exceeded");
    }
}
