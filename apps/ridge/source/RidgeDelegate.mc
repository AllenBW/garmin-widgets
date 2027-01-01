import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. Extras is asked first (a
// face built on this one may take a hold on one of its own things);
// otherwise a hold steps to the next look (Lib.Look), its name standing
// where the Sun's label is for a moment.
class RidgeDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as RidgeView;

    function initialize(view as RidgeView) {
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

    // The editor changed the colour set or a reading, or was left
    // (committed or not): the set wins over the phone app's settings until
    // they are next changed (Sets.chosen); of the readings, only the slots
    // the editor changed (Picks), so a colour alone leaves them as they were
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Extras.byEditor = true;                // only the editor asks this
        Sets.changedInEditor();
        _view.reloadSettings();
        Extras.editorEdited();
        WatchUi.requestUpdate();
    }

    // In the editor: a tap on the row selects the reading's slot
    function onTap(clickEvent as WatchUi.ClickEvent) as Boolean {
        Extras.byEditor = true;                // only the editor asks this
        var xy = clickEvent.getCoordinates();
        var slot = Extras.slotAt(xy[0], xy[1]);
        if (slot == null || !(self has :setSelectedComplication)) {
            return false;
        }
        setSelectedComplication(slot as Number);
        return true;
    }

    // In the editor: the mark of the reading being changed (Lib.Mark), its
    // room in the row or on the line under it, an empty one's too
    function getComplicationDrawable(complication as WatchFaceConfig.ComplicationRef) as WatchUi.Drawable or WatchUi.ComplicationDrawableRef or Null {
        Extras.byEditor = true;                // only the editor asks this
        var slot = complication.uniqueIdentifier;
        return (slot != null && slot >= 1 && slot <= Lib.Readings.SLOTS) ? Lib.Mark.of(Lib.Readings.room(slot)) : null;
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Ridge: power budget exceeded");
    }
}
