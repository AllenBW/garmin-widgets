import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Fathom: daylight through deep water (design #67), one of the Terrain
// faces.
class FathomApp extends Application.AppBase {

    private var _view as FathomView?;

    function initialize() {
        AppBase.initialize();
    }

    // The watch's own face editor says so when it is the one starting the
    // face: its first frame is then the face whole (Extras.layout)
    function onStart(state as Dictionary?) as Void {
        var by = (state != null) ? state[:launchedFromWatchFaceSettingsEditor] : null;
        Extras.byEditor = (by instanceof Boolean) ? (by as Boolean) : false;
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new FathomView();
        _view = view;
        return [view, new FathomDelegate(view)];
    }

    // The settings on the watch itself, for every watch: the phone app's
    // list as a menu (Lib.WatchMenu, Choices)
    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        var entries = Choices.entries();
        entries.addAll(ReadingChoices.entries());
        return Lib.WatchMenu.view(WatchUi.loadResource(Rez.Strings.AppName) as String, entries);
    }

    // A choice made in the phone app or the watch's settings menu wins over
    // the last hold and over the watch face editor; of the readings, only
    // the slots the phone changed (Lib.Picks)
    function onSettingsChanged() as Void {
        Sets.changedOnPhone();
        var view = _view;
        if (view != null) {
            view.reloadSettings();
        }
        Extras.phoneChanged();
        WatchUi.requestUpdate();
    }
}
