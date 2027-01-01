import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. Night Sky has nothing to open,
// so a hold anywhere steps to the next look (Lib.Look), its name standing
// in place of the date for a moment.
class NightSkyDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as NightSkyView;
    private var _held as String? = null;         // the editor's sky and time colour at its last event

    function initialize(view as NightSkyView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        Lib.Look.next();
        _view.reloadSettings();
        WatchUi.requestUpdate();
        return true;
    }

    // The editor changed the sky or the time colour: it wins over the phone
    // app's settings until they are next changed (Skies.chosen). What is
    // chosen there shows as it is chosen: the frame the editor then gives is
    // the face whole (NightSkyView), and the two are the wearer's own look's,
    // where another look draws its own in their place, so with another look
    // on the wearer's own goes on. Only when one of them moved: the editor's
    // first event, sent as its pages open, moves none
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Editor.asked();                 // the watch draws the face there only as the wearer moves: each frame whole
        Skies.changedInEditor();
        var now = held();
        var was = _held;
        _held = now;
        if (was != null && now != null && !was.equals(now) && Lib.Look.mode() != Lib.Look.YOURS) {
            Lib.Look.take(Lib.Look.YOURS);
        }
        _view.reloadSettings();
        WatchUi.requestUpdate();
    }

    // The editor's sky and its time colour as it holds them now, in a word
    // to tell a move by; null on a watch with no such editor
    private function held() as String? {
        var s = (Application has :WatchFaceConfig) ? WatchFaceConfig.getSettings(null) : null;
        if (s == null) {
            return null;
        }
        var accent = s.accentColor;
        return "" + s.styleId + "/" + ((accent != null) ? accent.color : null);
    }

    // The SDK calls this only when a partial update (onPartialUpdate) goes
    // over the power budget, on MIP watches: this face has none and its
    // watches offer none, so it is never called. The always-on frame is
    // timed by the face's own log (Lib.Timing), not here.
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Night Sky: power budget exceeded");
    }
}
