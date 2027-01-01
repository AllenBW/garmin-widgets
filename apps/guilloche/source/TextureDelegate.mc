// Installed by designs/gen_texture.py from designs/texture/mc/TextureDelegate.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. A hold flutters the texture
// and lands it in the next colouring, and after the colourings in the
// next look (Looks), wherever on the face it is; a hold on something the face
// shows besides the time is that thing's (pressed). The phone app's list,
// the menu on the watch, the watch face editor and the hold all write the
// same settings, so whichever was used last is what the face shows. In the
// editor a tap on a reading's place picks its slot (a face with readings).
// What only the editor asks of a face says the editor has it (Lib.Editor),
// and each frame is then the face whole (TextureView.edited).
class TextureDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as TextureView;

    function initialize(view as TextureView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        var at = clickEvent.getCoordinates();
        if (!_view.pressed(at[0], at[1])) {
            _view.press(at[0], at[1]);
        }
        WatchUi.requestUpdate();
        return true;
    }

    // The editor's style is a colouring
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Editor.asked();
        _view.changedInEditor();
        WatchUi.requestUpdate();
    }

    // In the watch face editor: a tap on a reading's place selects its slot,
    // found as a hold finds it (slotAt: none on a face without readings). The
    // watches without the editor have no setSelectedComplication (the Forerunner
    // 265 and 965, Venu 3, epix 2, MARQ 2 and others: their api.debug.xml), so
    // it is asked for first.
    function onTap(clickEvent as ClickEvent) as Boolean {
        Lib.Editor.asked();
        var at = clickEvent.getCoordinates();
        var slot = _view.slotAt(at[0], at[1]);
        if (slot == null || !(self has :setSelectedComplication)) {
            return false;
        }
        setSelectedComplication(slot as Number);
        return true;
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Guilloché: power budget exceeded");
    }
}
