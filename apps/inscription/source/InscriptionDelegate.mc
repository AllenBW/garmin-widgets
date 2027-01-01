import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. Holding on a reading round
// the rim opens the widget of whatever complication it shows, other apps'
// included, holding on the date opens the calendar, and holding on the
// time steps to the next look (Lib.Look). In the watch face editor, a tap
// on a reading picks its slot, and each edit redraws.
class InscriptionDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as InscriptionView;

    function initialize(view as InscriptionView) {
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
        var id = _view.targetAt(xy[0], xy[1]);
        if (id == null) {
            return false;
        }
        try {
            Complications.exitTo(id);
            return true;
        } catch (e) {
            return false;   // no widget for this on this watch
        }
    }

    // In the editor: the mark of the reading being changed (Lib.Mark), its
    // room on the face
    function getComplicationDrawable(complication as WatchFaceConfig.ComplicationRef) as WatchUi.Drawable or WatchUi.ComplicationDrawableRef or Null {
        var slot = complication.uniqueIdentifier;
        var room = (slot != null) ? _view.slotRoom(slot) : null;
        return (room != null) ? Lib.Mark.of(room) : null;
    }

    // The editor changed the style, a colour or a reading: it wins over the
    // phone app's settings until they are next changed
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Config.changedInEditor();
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // In the editor: a tap on a reading selects that slot
    function onTap(clickEvent as ClickEvent) as Boolean {
        var xy = clickEvent.getCoordinates();
        var slot = _view.slotAt(xy[0], xy[1]);
        if (slot == null) {
            return false;
        }
        setSelectedComplication(slot);
        return true;
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Inscription: power budget exceeded");
    }
}
