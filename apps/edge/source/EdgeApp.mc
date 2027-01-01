import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Edge: enormous numerals that are not drawn, only their edges lit in neon
// tube (designs/edge/DESIGN.md, design #58).
class EdgeApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    private var _view as EdgeView?;

    // The watch's own face editor says so when it is the one starting the face
    function onStart(state as Dictionary?) as Void {
        Lib.Editor.begun(state);
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new EdgeView();
        _view = view;
        return [view, new EdgeDelegate(view)];
    }

    // The settings on the watch itself, for every watch: the phone app's
    // list as a menu (Lib.WatchMenu, Choices)
    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        return Lib.WatchMenu.view(WatchUi.loadResource(Rez.Strings.AppName) as String, Choices.entries());
    }

    // A choice made in the phone app or the watch's settings menu wins over
    // the last hold and over the watch face editor
    function onSettingsChanged() as Void {
        Lib.Neon.changedOnPhone();
        var view = _view;
        if (view != null) {
            view.reloadSettings();
        }
        WatchUi.requestUpdate();
    }
}
