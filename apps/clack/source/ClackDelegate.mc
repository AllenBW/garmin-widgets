import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// The watch face editor's edits: the view (the layout and the digits' face)
// is a style there, the leaves' plastic the accent colour and the digits'
// ink the data colour; each edit redraws. A press and hold on the face
// steps to the next look (Lib.Look).
class ClackDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as ClackView;
    private var _colours as Array<Number>? = null;   // the plastic and the ink at the editor's last event

    function initialize(view as ClackView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    // The editor changed the view or a colour: it wins over the phone
    // app's settings until they are next changed.
    // A choice shows as it is made: the frame the editor then gives is the
    // face whole (Lib.Editor: the watch draws the face there only as the
    // wearer moves), and a plastic or an ink chosen there is your look's, so
    // with another look on, where neither is drawn, your look goes on. Only
    // when one of them moved: the editor's first event, as its pages open,
    // moves nothing.
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Editor.asked();
        ClackSettings.changedInEditor();
        var s = ClackSettings.read();
        var was = _colours;
        _colours = [s[1], s[2]] as Array<Number>;
        if (was != null && (was[0] != s[1] || was[1] != s[2]) && Lib.Look.mode() != Lib.Look.YOURS) {
            Lib.Look.take(Lib.Look.YOURS);
        }
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // A press and hold on the face: the next look, its name shown for a
    // moment where the date is
    function onPress(clickEvent as ClickEvent) as Boolean {
        Lib.Look.next();
        _view.reloadSettings();
        WatchUi.requestUpdate();
        return true;
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Clack: power budget exceeded");
    }
}
