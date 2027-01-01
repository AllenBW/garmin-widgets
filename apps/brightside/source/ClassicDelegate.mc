// Installed by designs/gen_classic.py from designs/classic/mc/ClassicDelegate.mc; change it there, never in an app.
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. A hold anywhere steps to the
// next look (Looks.next), its name on the dial for a moment, under the hands.
class ClassicDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as ClassicView;
    private var _style as Number? = null;      // the editor's dial at its last event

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
    // until they are next changed (Lib.Whose). And a dial chosen there shows
    // as it is chosen: it is the wearer's own look's, so with another look on
    // (high visibility, low light, a dial each day), where no dial of the
    // editor's is drawn, that look goes on. Only when the editor's dial is
    // another than at its last event: its first, as it opens, moves none
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Editor.asked();
        Lib.Whose.changedInEditor();
        var style = Looks.style();
        var was = _style;
        _style = style;
        if (was != null && style != was && Lib.Look.mode() != Lib.Look.YOURS) {
            Lib.Look.take(Lib.Look.YOURS);
        }
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say(Face.NAME + ": power budget exceeded");
    }
}
