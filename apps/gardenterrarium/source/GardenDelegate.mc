// Installed by designs/gen_garden.py from designs/garden/mc/GardenDelegate.mc; change it there, never in an app.
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. A hold steps to the next
// look (Lib.Look), its name standing in the date's place for a moment,
// unless the garden takes it for something of its own under the finger
// (Bed.pressed: nothing, in a face with no readings). In the watch face
// editor a tap on a reading picks its slot, and each edit shows as it is
// made: whatever the editor asks here tells the face the editor has it
// (Lib.Editor), and the frame it then gives is the face whole.
class GardenDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as GardenView;
    private var _met as Boolean = false;          // the editor has sent its first event, the one that moves nothing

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
    // it changed is its until the phone app's settings next change it. A
    // colour chosen there is one the wearer's own look shows (the other looks
    // have the time in colours of their own), so with another look on, where
    // the choice would not be seen, the wearer's own goes on: only when a
    // colour moved, which the editor's first event, sent as its pages open
    // with nothing chosen, does not
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Editor.asked();                  // the watch draws the face there only as the wearer moves: each frame whole
        var bed = _view.bed();
        var inks = bed.inks();               // the colours as they were shown
        Lib.Garden.changedInEditor();
        bed.editorChanged();
        _view.reloadSettings();
        if (_met && bed.inks() != inks) {
            bed.yours();
        }
        _met = true;
        WatchUi.requestUpdate();
    }

    // In the editor: a tap on a reading selects its slot (Bed.slotAt: none
    // in a face with no readings)
    function onTap(clickEvent as ClickEvent) as Boolean {
        var at = clickEvent.getCoordinates();
        var slot = _view.bed().slotAt(at[0], at[1]);
        if (slot == null) {
            return false;
        }
        Lib.Editor.asked();
        setSelectedComplication(slot);
        return true;
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Terrarium: power budget exceeded");
    }
}
